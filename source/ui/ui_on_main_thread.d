/// The toolkit's entry point: a raylib window laid out by Clay, with fonts, theme, accent and per-frame input.
module ui.ui_on_main_thread;

import clay : buildLayout, Color, debugModeEnabled, Dimensions, element, ElementDeclaration, ErrorType, growBoth, initialize,
    LayoutDirection, Padding, RenderCommand, RenderCommandType, setLayoutDimensions, setMeasureTextFunction,
    setPointerState, TextConfig, updateScrollContainers, Vector2;
import core.stdc.stdio : fprintf, stderr;
import native : BeginDrawing, BeginScissorMode, ClearBackground, CloseWindow, DrawRectangleRounded,
    DrawRectangleRoundedLinesEx, EndDrawing, EndScissorMode, FLAG_MSAA_4X_HINT, FLAG_WINDOW_UNDECORATED,
    GetCharPressed, GetFrameTime, GetKeyPressed, GetMousePosition, GetMouseWheelMoveV, GetScreenHeight,
    GetScreenWidth, InitWindow, IsKeyDown, IsKeyPressed, IsKeyPressedRepeat, IsMouseButtonDown,
    IsMouseButtonPressed, IsWindowReady, KEY_F12, KEY_LEFT_CONTROL, KEY_NULL, KEY_RIGHT_CONTROL, LOG_ERROR,
    MOUSE_BUTTON_LEFT, Rectangle, SetConfigFlags, SetExitKey, SetTargetFPS, SetTraceLogLevel,
    SetWindowFocused, NativeVector2 = Vector2, WindowShouldClose;
import std.algorithm : min;
import std.array : array;
import std.exception : enforce;
import std.file : read;
import std.math : round;
import std.range : chain, iota;
import std.string : toStringz;
import std.utf : encode;
import ui.clay : rayColor;
import ui.theme : Theme;
import ui.typeface : Typeface;

enum TextStyle : ushort
{
    body,
    small,
    hint,
}

/// Font sizes in pixels per em for each TextStyle, like CSS font-size (raylib sizes are line heights instead).
private immutable double[] pixelsPerEm = [16, 15, 13];

/// What the user did since the previous frame.
struct Input
{
    /// Text typed, as UTF-8.
    string typed;
    /// Key presses, including repeats of the keys passed to `UiOnMainThread.pollInput`.
    int[] keys;
    bool control;
    NativeVector2 wheel;
    NativeVector2 mouse;
    bool leftPressed;
}

/// A frame is `pollInput`, then `frame` with a delegate that declares the widgets.
///
/// Create and use it only on the main thread: raylib, GLFW and Cocoa need window, event and OpenGL calls
/// there, and Clay keeps its state per thread.
///
/// Clay computes bounds and hover only at the end of `frame`; while widgets are declared, hover and bounds queries
/// answer from the previous frame. Widgets rely on that, so give every interactive element a stable id.
final class UiOnMainThread
{
    Theme theme;
    Color accent;
    Input input;
    private Typeface[pixelsPerEm.length] typefaces;

    /// `fontPath` replaces the embedded Inter font when it is not null.
    this(string title, int width, int height, Theme theme, Color accent, string fontPath = null)
    {
        this.theme = theme;
        this.accent = accent;

        // A font may lack some requested codepoints; raylib warns about each font load otherwise.
        SetTraceLogLevel(LOG_ERROR);
        SetConfigFlags(FLAG_WINDOW_UNDECORATED | FLAG_MSAA_4X_HINT);
        InitWindow(width, height, title.toStringz);
        enforce(IsWindowReady(), "Could not create the raylib window");
        // The caller only gets something to close once the constructor returns.
        scope (failure)
        {
            close();
        }
        // A terminal-launched macOS process is not activated, so the window would stay behind others.
        SetWindowFocused();
        SetExitKey(KEY_NULL);
        SetTargetFPS(60);

        static immutable embeddedFont = cast(immutable(ubyte)[]) import("Inter-Regular.ttf");
        const fontData = fontPath is null ? embeddedFont : cast(const(ubyte)[]) read(fontPath);
        // Latin, general punctuation (…) and arrows (↑ ↓).
        auto codepoints = chain(iota(32, 0x250), iota(0x2010, 0x2030), iota(0x2190, 0x2194)).array;
        foreach (index, pixels; pixelsPerEm)
        {
            typefaces[index] = new Typeface(fontData, pixels, codepoints);
        }

        initialize(Dimensions(GetScreenWidth(), GetScreenHeight()),
                (ErrorType type, string message) {
            fprintf(stderr, "clay: %.*s\n", cast(int) message.length, message.ptr);
        });
        setMeasureTextFunction((const(char)[] text,
                ref const TextConfig config) => Dimensions(typefaces[config.fontId].measureWidth(text),
                typefaces[config.fontId].lineHeight));
    }

    void close()
    {
        foreach (typeface; typefaces)
        {
            if (typeface !is null)
            {
                typeface.release;
            }
        }
        CloseWindow();
    }

    bool isWindowOpen()
    {
        return !WindowShouldClose();
    }

    Typeface typeface(TextStyle style)
    {
        return typefaces[style];
    }

    /// Reads the keyboard, mouse and wheel into `input`. F12 toggles Clay's debug view.
    /// `repeatingKeys` are reported again while held down.
    void pollInput(const int[] repeatingKeys = null)
    {
        input = Input.init;
        for (auto codepoint = GetCharPressed(); codepoint != 0; codepoint = GetCharPressed())
        {
            char[4] buffer;
            const length = encode(buffer, cast(dchar) codepoint);
            input.typed ~= buffer[0 .. length];
        }
        // The key queue keeps taps shorter than a frame, which IsKeyPressed misses.
        for (auto key = GetKeyPressed(); key != 0; key = GetKeyPressed())
        {
            if (key == KEY_F12)
            {
                debugModeEnabled = !debugModeEnabled;
                continue;
            }
            input.keys ~= key;
        }
        foreach (key; repeatingKeys)
        {
            if (IsKeyPressedRepeat(key))
            {
                input.keys ~= key;
            }
        }
        input.control = IsKeyDown(KEY_LEFT_CONTROL) || IsKeyDown(KEY_RIGHT_CONTROL);
        input.wheel = GetMouseWheelMoveV();
        input.mouse = GetMousePosition();
        input.leftPressed = IsMouseButtonPressed(MOUSE_BUTTON_LEFT);
        setPointerState(Vector2(input.mouse.x, input.mouse.y),
                IsMouseButtonDown(MOUSE_BUTTON_LEFT));
        // Scrolls the panes of Clay's debug view under the pointer.
        updateScrollContainers(false, Vector2(input.wheel.x * 20,
                input.wheel.y * 20), GetFrameTime());
    }

    /// Lays out the root element, which fills the window and stacks what `build` declares, then draws it.
    void frame(scope void delegate() build)
    {
        setLayoutDimensions(Dimensions(GetScreenWidth(), GetScreenHeight()));
        ElementDeclaration root;
        root.layout.sizing = growBoth();
        root.layout.padding = Padding.all(16);
        root.layout.childGap = 10;
        root.layout.layoutDirection = LayoutDirection.topToBottom;
        root.backgroundColor = theme.background;
        auto commands = buildLayout({ element(root, build); });
        BeginDrawing();
        scope (exit)
        {
            EndDrawing();
        }
        render(commands);
    }

    private void render(RenderCommand[] commands)
    {
        static float roundness(Rectangle bounds, float radius)
        {
            return min(1.0f, 2 * radius / min(bounds.width, bounds.height));
        }

        ClearBackground(rayColor(theme.background));
        foreach (ref command; commands)
        {
            const box = command.boundingBox;
            const bounds = Rectangle(box.x, box.y, box.width, box.height);
            final switch (command.type)
            {
            case RenderCommandType.rectangle:
                const rectangle = command.rectangle;
                DrawRectangleRounded(bounds, roundness(bounds,
                        rectangle.cornerRadius.topLeft), 8, rayColor(rectangle.backgroundColor));
                break;
            case RenderCommandType.border:
                const border = command.border;
                DrawRectangleRoundedLinesEx(bounds, roundness(bounds,
                        border.cornerRadius.topLeft), 8, border.width.top, rayColor(border.color));
                break;
            case RenderCommandType.text:
                const data = command.text;
                typefaces[data.fontId].drawText(data.contents, box.x, box.y,
                        rayColor(data.textColor));
                break;
            case RenderCommandType.scissorStart:
                // raylib scissors do not nest; the layout has no nested clip elements.
                BeginScissorMode(cast(int) round(box.x), cast(int) round(box.y),
                        cast(int) round(box.width), cast(int) round(box.height));
                break;
            case RenderCommandType.scissorEnd:
                EndScissorMode();
                break;
            case RenderCommandType.none:
                break;
            }
        }
    }
}
