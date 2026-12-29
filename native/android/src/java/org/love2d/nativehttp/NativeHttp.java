package org.love2d.nativehttp;

import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Map;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.Future;
import java.util.concurrent.FutureTask;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Bounded asynchronous HTTPS worker for the LÖVE native_http Lua module.
 * No Lua/JNI callbacks are ever made from worker threads.
 */
public final class NativeHttp {
    private static final int MAX_PENDING = 8;
    private static final int MAX_REQUEST_BYTES = 64 * 1024;
    private static final int MAX_RESPONSE_BYTES = 256 * 1024;
    private static final int CONNECT_TIMEOUT_MS = 10000;
    private static final int READ_TIMEOUT_MS = 15000;

    private static final ThreadPoolExecutor EXECUTOR = new ThreadPoolExecutor(
        2, 4, 30L, TimeUnit.SECONDS,
        new ArrayBlockingQueue<Runnable>(MAX_PENDING),
        runnable -> {
            Thread thread = new Thread(runnable, "love-native-http");
            thread.setDaemon(true);
            return thread;
        },
        new ThreadPoolExecutor.AbortPolicy()
    );
    private static final ConcurrentHashMap<Long, Future<?>> TASKS = new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<Long, HttpURLConnection> CONNECTIONS = new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<Long, Boolean> CANCELLED = new ConcurrentHashMap<>();
    private static final ConcurrentLinkedQueue<String> COMPLETIONS = new ConcurrentLinkedQueue<>();
    private static final AtomicBoolean CLOSED = new AtomicBoolean(false);

    private NativeHttp() {}

    public static synchronized boolean start(long id, String method, String urlText, String bodyJson) {
        if (CLOSED.get() || id < 1 || TASKS.containsKey(id)) return false;
        CANCELLED.remove(id);
        if (!("GET".equals(method) || "POST".equals(method))) return false;
        if (urlText == null) return false;
        if (bodyJson == null) bodyJson = "{}";
        if (!urlText.regionMatches(true, 0, "https://", 0, 8)) return false;
        if (bodyJson.getBytes(StandardCharsets.UTF_8).length > MAX_REQUEST_BYTES) return false;
        if (TASKS.size() + COMPLETIONS.size() >= MAX_PENDING) return false;

        try {
            JSONObject body = new JSONObject(bodyJson);
            FutureTask<Void> task = new FutureTask<Void>(() -> {
                execute(id, method, urlText, body);
                return null;
            }) {
                @Override public void run() {
                    try {
                        super.run();
                    } finally {
                        // A cancelled task that never entered execute() still
                        // needs to release its cancellation marker.
                        if (isCancelled()) CANCELLED.remove(id);
                    }
                }
            };
            TASKS.put(id, task);
            try {
                EXECUTOR.execute(task);
                return true;
            } catch (java.util.concurrent.RejectedExecutionException ex) {
                TASKS.remove(id, task);
                return false;
            }
        } catch (JSONException ex) {
            return false;
        }
    }

    private static void execute(long id, String method, String urlText, JSONObject body) {
        HttpURLConnection connection = null;
        try {
            URL url = new URL(urlText);
            if (!"https".equalsIgnoreCase(url.getProtocol())) {
                throw new IOException("https_required");
            }
            connection = (HttpURLConnection) url.openConnection();
            CONNECTIONS.put(id, connection);
            connection.setRequestMethod(method);
            connection.setConnectTimeout(CONNECT_TIMEOUT_MS);
            connection.setReadTimeout(READ_TIMEOUT_MS);
            connection.setUseCaches(false);
            connection.setInstanceFollowRedirects(false);
            connection.setRequestProperty("Accept", "application/json");
            if ("POST".equals(method)) {
                connection.setDoOutput(true);
                connection.setRequestProperty("Content-Type", "application/json; charset=utf-8");
                byte[] bytes = body.toString().getBytes(StandardCharsets.UTF_8);
                connection.setFixedLengthStreamingMode(bytes.length);
                try (OutputStream output = connection.getOutputStream()) {
                    output.write(bytes);
                }
            }
            int status = connection.getResponseCode();
            InputStream input = status >= 400 ? connection.getErrorStream() : connection.getInputStream();
            byte[] response = readBounded(input, MAX_RESPONSE_BYTES);
            JSONObject payload;
            try {
                payload = new JSONObject(new String(response, StandardCharsets.UTF_8));
            } catch (JSONException ex) {
                throw new IOException("invalid_json_response");
            }
            JSONObject event = new JSONObject();
            event.put("id", id);
            event.put("status", status);
            event.put("payload", payload);
            publishCompletion(id, event.toString());
        } catch (Exception ex) {
            JSONObject event = new JSONObject();
            try {
                event.put("id", id);
                event.put("status", 0);
                event.put("error", safeError(ex));
                publishCompletion(id, event.toString());
            } catch (JSONException ignored) { }
        } finally {
            if (connection != null) connection.disconnect();
            CONNECTIONS.remove(id);
            TASKS.remove(id);
        }
    }

    private static synchronized void publishCompletion(long id, String event) {
        if (!CLOSED.get() && !CANCELLED.containsKey(id)) COMPLETIONS.offer(event);
    }

    private static byte[] readBounded(InputStream input, int limit) throws IOException {
        if (input == null) return "{}".getBytes(StandardCharsets.UTF_8);
        try (InputStream in = input; ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[8192];
            int total = 0;
            int count;
            while ((count = in.read(buffer)) != -1) {
                total += count;
                if (total > limit) throw new IOException("response_too_large");
                out.write(buffer, 0, count);
            }
            return out.toByteArray();
        }
    }

    private static String safeError(Exception ex) {
        String message = ex.getMessage();
        if ("https_required".equals(message)
            || "response_too_large".equals(message)
            || "invalid_json_response".equals(message)) {
            return message;
        }
        // Never expose exception messages which may contain URLs or query data.
        return "network_error";
    }

    public static synchronized boolean cancel(long id) {
        Future<?> future = TASKS.remove(id);
        HttpURLConnection connection = CONNECTIONS.remove(id);
        if (future != null || connection != null) CANCELLED.put(id, Boolean.TRUE);
        if (connection != null) connection.disconnect();
        if (future != null) future.cancel(true);

        // Remove a completion that raced with cancellation.
        for (String encoded : COMPLETIONS) {
            try {
                if (new JSONObject(encoded).optLong("id", -1) == id) {
                    COMPLETIONS.remove(encoded);
                }
            } catch (JSONException ignored) { }
        }
        return future != null || connection != null;
    }

    /** Returns a JSON array of completion objects; called only by the Lua thread. */
    public static synchronized String poll() {
        ArrayList<String> events = new ArrayList<>();
        String item;
        while (events.size() < 32 && (item = COMPLETIONS.poll()) != null) {
            events.add(item);
        }
        org.json.JSONArray array = new org.json.JSONArray();
        for (String event : events) {
            try { array.put(new JSONObject(event)); }
            catch (JSONException ignored) { }
        }
        return array.toString();
    }

    public static synchronized void close() {
        if (!CLOSED.compareAndSet(false, true)) return;
        for (Map.Entry<Long, HttpURLConnection> entry : CONNECTIONS.entrySet()) {
            entry.getValue().disconnect();
        }
        CONNECTIONS.clear();
        for (Future<?> future : TASKS.values()) future.cancel(true);
        TASKS.clear();
        CANCELLED.clear();
        EXECUTOR.shutdownNow();
        COMPLETIONS.clear();
    }
}
