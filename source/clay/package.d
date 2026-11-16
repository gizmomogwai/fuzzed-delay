/++
 + A D rewrite of Clay 0.14 (https://github.com/nicbarker/clay, upstream commit e6cc36941ab2af5d81107617039d6f527a1c660b
 + "[bindings/odin] Update Odin bindings"), a 2D UI layout library.
 +
 + Altered source version: this is not the original C library. It keeps Clay's layout algorithm
 + and render commands, but uses D naming, slices, delegates and the GC, and drops the parts
 + this project does not use (transitions, images, custom elements, aspect ratio, overlay
 + colors, user data, external scroll handling, multiple contexts, hover callbacks, warnings).
 +
 + Declare a frame in the delegate passed to `buildLayout`; elements nest through delegates and
 + are closed by `scope (exit)`, so an exception cannot leave one open:
 + ---
 + auto commands = buildLayout({
 +     element(id("root"), ElementDeclaration(LayoutConfig(Sizing(grow(), grow()))), {
 +         text("Hello", TextConfig(Color(255, 255, 255, 255), 0, 16));
 +     });
 + });
 + foreach (command; commands) { ... }
 + ---
 +
 + Copyright (c) 2024 Nic Barker, zlib/libpng license:
 +
 + This software is provided 'as-is', without any express or implied warranty.
 + In no event will the authors be held liable for any damages arising from the
 + use of this software.
 +
 + Permission is granted to anyone to use this software for any purpose,
 + including commercial applications, and to alter it and redistribute it
 + freely, subject to the following restrictions:
 +
 +     1. The origin of this software must not be misrepresented; you must not
 +     claim that you wrote the original software. If you use this software in a
 +     product, an acknowledgment in the product documentation would be
 +     appreciated but is not required.
 +
 +     2. Altered source versions must be plainly marked as such, and must not
 +     be misrepresented as being the original software.
 +
 +     3. This notice may not be removed or altered from any source
 +     distribution.
 +/
module clay;

public import clay.layout;
public import clay.types;
