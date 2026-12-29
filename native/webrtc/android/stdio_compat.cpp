// Android NDK compatibility shim for static third-party archives that still
// reference the desktop stdio stream globals. Route console streams to /dev/null.
#include <cstdio>
extern "C" {
FILE *stdin = nullptr;
FILE *stdout = nullptr;
FILE *stderr = nullptr;
}
__attribute__((constructor)) static void init_stdio_compat_streams() {
    if (!stdin) stdin = std::fopen("/dev/null", "r");
    if (!stdout) stdout = std::fopen("/dev/null", "w");
    if (!stderr) stderr = std::fopen("/dev/null", "w");
}
