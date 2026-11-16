// ImportC translation unit for raylib and stb_truetype: their APIs and the implementation of the
// header-only stb_truetype. Clay itself is ported to D (see source/clay.d).

// Nix's compiler wrapper turns on glibc's fortify headers, which use GCC builtins ImportC lacks.
#undef _FORTIFY_SOURCE

#include <raylib.h>

#define STB_TRUETYPE_IMPLEMENTATION
#include <stb/stb_truetype.h>
