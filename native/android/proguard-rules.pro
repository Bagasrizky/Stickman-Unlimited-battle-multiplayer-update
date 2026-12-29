# Keep the Java helper called by name from native_http.cpp.
-keep class org.love2d.nativehttp.NativeHttp {
    public static boolean start(long, java.lang.String, java.lang.String, java.lang.String);
    public static java.lang.String poll();
    public static boolean cancel(long);
    public static void close();
}
