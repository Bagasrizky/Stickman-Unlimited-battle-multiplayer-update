// Compatibility definitions for third-party static archives that reference
// desktop stdio globals. Android bionic exposes these names as macros, so
// undefine them in this translation unit before defining linkable symbols.
#include <cstdio>
#undef stdin
#undef stdout
#undef stderr

extern "C" {
FILE *stdin = nullptr;
FILE *stdout = nullptr;
FILE *stderr = nullptr;
}

__attribute__((constructor)) static void init_stdio_compat_streams() {
    stdin = std::fopen("/dev/null", "r");
    stdout = std::fopen("/dev/null", "w");
    stderr = std::fopen("/dev/null", "w");
}
