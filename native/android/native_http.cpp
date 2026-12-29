#include <jni.h>
#include <SDL_system.h>
#include <lua.h>
#include <lauxlib.h>
#include <string>

namespace {
static jclass g_helper = nullptr;
static jmethodID g_start = nullptr;
static jmethodID g_poll = nullptr;
static jmethodID g_cancel = nullptr;
static jmethodID g_close = nullptr;

static void clearException(JNIEnv *env) {
    if (env->ExceptionCheck()) env->ExceptionClear();
}

static bool resolveHelper(JNIEnv **outEnv) {
    JNIEnv *env = static_cast<JNIEnv *>(SDL_AndroidGetJNIEnv());
    if (!env) return false;
    if (g_helper && g_start && g_poll && g_cancel && g_close) {
        *outEnv = env;
        return true;
    }

    jobject activity = static_cast<jobject>(SDL_AndroidGetActivity());
    if (!activity) return false;
    jclass activityClass = env->GetObjectClass(activity);
    jclass classClass = activityClass ? env->GetObjectClass(activityClass) : nullptr;
    jmethodID getClassLoader = classClass
        ? env->GetMethodID(classClass, "getClassLoader", "()Ljava/lang/ClassLoader;")
        : nullptr;
    jobject loader = getClassLoader ? env->CallObjectMethod(activityClass, getClassLoader) : nullptr;
    clearException(env);

    jclass loaderClass = loader ? env->GetObjectClass(loader) : nullptr;
    jmethodID loadClass = loaderClass
        ? env->GetMethodID(loaderClass, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;")
        : nullptr;
    jstring className = env->NewStringUTF("org.love2d.nativehttp.NativeHttp");
    jobject localClass = (loadClass && className)
        ? env->CallObjectMethod(loader, loadClass, className)
        : nullptr;
    clearException(env);

    if (localClass) {
        g_helper = static_cast<jclass>(env->NewGlobalRef(localClass));
        g_start = env->GetStaticMethodID(g_helper, "start",
            "(JLjava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z");
        g_poll = env->GetStaticMethodID(g_helper, "poll", "()Ljava/lang/String;");
        g_cancel = env->GetStaticMethodID(g_helper, "cancel", "(J)Z");
        g_close = env->GetStaticMethodID(g_helper, "close", "()V");
        if (env->ExceptionCheck()) {
            clearException(env);
            g_start = nullptr; g_poll = nullptr; g_cancel = nullptr; g_close = nullptr;
            env->DeleteGlobalRef(g_helper);
            g_helper = nullptr;
        }
    }

    if (className) env->DeleteLocalRef(className);
    if (localClass) env->DeleteLocalRef(localClass);
    if (loaderClass) env->DeleteLocalRef(loaderClass);
    if (loader) env->DeleteLocalRef(loader);
    if (classClass) env->DeleteLocalRef(classClass);
    if (activityClass) env->DeleteLocalRef(activityClass);
    env->DeleteLocalRef(activity);

    if (!g_helper || !g_start || !g_poll || !g_cancel || !g_close) return false;
    *outEnv = env;
    return true;
}

static int l_start(lua_State *L) {
    luaL_checktype(L, 1, LUA_TNUMBER);
    luaL_checktype(L, 2, LUA_TSTRING);
    luaL_checktype(L, 3, LUA_TSTRING);
    luaL_checktype(L, 4, LUA_TSTRING);
    const jlong id = static_cast<jlong>(lua_tointeger(L, 1));
    const char *method = lua_tostring(L, 2);
    const char *url = lua_tostring(L, 3);
    const char *body = lua_tostring(L, 4);

    if (id < 1 || (std::string(method) != "GET" && std::string(method) != "POST")) {
        lua_pushboolean(L, 0);
        lua_pushliteral(L, "invalid_request");
        return 2;
    }
    if (std::string(url).compare(0, 8, "https://") != 0) {
        lua_pushboolean(L, 0);
        lua_pushliteral(L, "https_required");
        return 2;
    }

    JNIEnv *env = nullptr;
    if (!resolveHelper(&env)) {
        lua_pushboolean(L, 0);
        lua_pushliteral(L, "jni_unavailable");
        return 2;
    }
    jstring jMethod = env->NewStringUTF(method);
    jstring jUrl = env->NewStringUTF(url);
    jstring jBody = env->NewStringUTF(body);
    if (!jMethod || !jUrl || !jBody) {
        clearException(env);
        if (jMethod) env->DeleteLocalRef(jMethod);
        if (jUrl) env->DeleteLocalRef(jUrl);
        if (jBody) env->DeleteLocalRef(jBody);
        lua_pushboolean(L, 0);
        lua_pushliteral(L, "jni_string_error");
        return 2;
    }
    jboolean accepted = env->CallStaticBooleanMethod(g_helper, g_start, id, jMethod, jUrl, jBody);
    bool failed = env->ExceptionCheck();
    clearException(env);
    env->DeleteLocalRef(jMethod);
    env->DeleteLocalRef(jUrl);
    env->DeleteLocalRef(jBody);

    lua_pushboolean(L, !failed && accepted == JNI_TRUE);
    if (failed || accepted != JNI_TRUE) lua_pushliteral(L, "native_request_rejected");
    else lua_pushnil(L);
    return 2;
}

static int l_poll(lua_State *L) {
    JNIEnv *env = nullptr;
    if (!resolveHelper(&env)) {
        lua_pushnil(L);
        lua_pushliteral(L, "jni_unavailable");
        return 2;
    }
    jstring result = static_cast<jstring>(env->CallStaticObjectMethod(g_helper, g_poll));
    if (env->ExceptionCheck() || !result) {
        clearException(env);
        if (result) env->DeleteLocalRef(result);
        lua_pushnil(L);
        lua_pushliteral(L, "native_poll_failed");
        return 2;
    }
    const char *utf = env->GetStringUTFChars(result, nullptr);
    if (!utf) {
        clearException(env);
        env->DeleteLocalRef(result);
        lua_pushnil(L);
        lua_pushliteral(L, "jni_string_error");
        return 2;
    }
    lua_pushstring(L, utf);
    env->ReleaseStringUTFChars(result, utf);
    env->DeleteLocalRef(result);
    return 1;
}

static int l_cancel(lua_State *L) {
    luaL_checktype(L, 1, LUA_TNUMBER);
    JNIEnv *env = nullptr;
    if (!resolveHelper(&env)) { lua_pushboolean(L, 0); return 1; }
    jboolean result = env->CallStaticBooleanMethod(g_helper, g_cancel,
        static_cast<jlong>(lua_tointeger(L, 1)));
    bool failed = env->ExceptionCheck();
    clearException(env);
    lua_pushboolean(L, !failed && result == JNI_TRUE);
    return 1;
}

static int l_close(lua_State *L) {
    (void)L;
    JNIEnv *env = nullptr;
    if (resolveHelper(&env)) {
        env->CallStaticVoidMethod(g_helper, g_close);
        clearException(env);
        if (g_helper) env->DeleteGlobalRef(g_helper);
    }
    g_helper = nullptr;
    g_start = nullptr; g_poll = nullptr; g_cancel = nullptr; g_close = nullptr;
    return 0;
}

static const luaL_Reg functions[] = {
    {"start", l_start},
    {"poll", l_poll},
    {"cancel", l_cancel},
    {"close", l_close},
    {nullptr, nullptr}
};
}

extern "C" int luaopen_native_http_c(lua_State *L) {
    luaL_register(L, "native_http_c", functions);
    return 1;
}
