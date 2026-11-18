/// Theme and accent selection, independent of Clay and raylib so it can be unit tested.
module ui.theme;

import std.algorithm : sort;
import std.exception : enforce;
import std.format : format;
import std.math : pow;
import std.string : join;
import clay.types : Color;

struct Theme
{
    Color background;
    Color surface;
    Color surfaceRaised;
    Color foreground;
    Color secondary;
    Color muted;
    immutable(Color[string]) accentColors;
    string defaultAccent;

    Color accentColor(string name = null) const
    {
        const accentName = name.length == 0 ? defaultAccent : name;
        auto color = accentName in accentColors;
        enforce(color !is null, format!"Unknown accent '%s' for this theme (expected one of: %s)"(accentName,
                accentColors.keys.sort.join(", ")));
        return *color;
    }
}

enum Color AMBER = Color(0xf5, 0xb0, 0x2e, 255);
enum Color BRIGHT_BLUE = Color(0x4f, 0x8f, 0xf7, 255);
enum Color BRIGHT_GREEN = Color(0x3e, 0xc7, 0x6c, 255);
enum Color BRIGHT_ORANGE = Color(0xf9, 0x82, 0x3a, 255);
enum Color CHARCOAL = Color(0x2e, 0x2e, 0x36, 255);
enum Color CHARCOAL_GRAY = Color(0x4f, 0x4f, 0x4f, 255);
enum Color COOL_GRAY = Color(0xa1, 0xa1, 0xaa, 255);
enum Color CORAL = Color(0xff, 0x7f, 0x6e, 255);
enum Color DARK_COOL_CHARCOAL = Color(0x22, 0x22, 0x28, 255);
enum Color DARK_GRAY = Color(0x3f, 0x3f, 0x3f, 255);
enum Color DEEP_COOL_CHARCOAL = Color(0x16, 0x16, 0x1a, 255);
enum Color DIM_GRAY = Color(0x5f, 0x5f, 0x5f, 255);
enum Color DUSTY_ROSE = Color(0xcc, 0x93, 0x93, 255);
enum Color LAVENDER_GRAY = Color(0x80, 0x80, 0x8c, 255);
enum Color LAVENDER_WHITE = Color(0xec, 0xec, 0xf1, 255);
enum Color LIGHT_LAVENDER_GRAY = Color(0xb4, 0xb4, 0xbf, 255);
enum Color LIGHT_WARM_GRAY = Color(0xc3, 0xc3, 0xb3, 255);
enum Color PALE_CYAN = Color(0x8c, 0xd0, 0xd3, 255);
enum Color PALE_YELLOW = Color(0xf0, 0xdf, 0xaf, 255);
enum Color PEACH = Color(0xdf, 0xaf, 0x8f, 255);
enum Color ROSE = Color(0xf4, 0x5d, 0x7e, 255);
enum Color SAGE_GREEN = Color(0x7f, 0x9f, 0x7f, 255);
enum Color SOFT_MAGENTA = Color(0xdc, 0x8c, 0xc3, 255);
enum Color VIOLET = Color(0x8b, 0x7c, 0xf6, 255);
enum Color WARM_GRAY = Color(0xa3, 0xa3, 0x93, 255);
enum Color WARM_IVORY = Color(0xdc, 0xdc, 0xcc, 255);
enum Color PALE_BLUE = Color(0x94, 0xbf, 0xf3, 255);

// dfmt off
immutable Theme standard = {
    accentColors: [
            "neutral": COOL_GRAY,
            "violet": VIOLET,
            "blue": BRIGHT_BLUE,
            "green": BRIGHT_GREEN,
            "amber": AMBER,
            "orange": BRIGHT_ORANGE,
            "coral": CORAL,
            "rose": ROSE
    ],
    background: DEEP_COOL_CHARCOAL,
    defaultAccent: "violet",
    foreground: LAVENDER_WHITE,
    secondary: LIGHT_LAVENDER_GRAY,
    surface: DARK_COOL_CHARCOAL,
    surfaceRaised: CHARCOAL,
    muted: LAVENDER_GRAY,
};

immutable Theme zenburn = {
    accentColors: [
            "cyan": PALE_CYAN,
            "green": SAGE_GREEN,
            "magenta": SOFT_MAGENTA,
            "orange": PEACH,
            "red": DUSTY_ROSE,
            "yellow": PALE_YELLOW,
            "blue": PALE_BLUE
    ],
    background: DARK_GRAY,
    foreground: WARM_IVORY,
    muted: WARM_GRAY,
    secondary: LIGHT_WARM_GRAY,
    surface: CHARCOAL_GRAY,
    surfaceRaised: DIM_GRAY,
    defaultAccent: "yellow"
};
// dfmt on
immutable Theme[string] themes = ["default": standard, "zenburn": zenburn];

Theme theme(string name)
{
    auto selectedTheme = name in themes;
    enforce(selectedTheme !is null, format!"Unknown theme '%s' (expected one of: %s)"(name,
            themes.keys.sort.join(", ")));
    return *selectedTheme;
}

private double linearized(float channel)
{
    const value = channel / 255.0;
    return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4);
}

/// WCAG contrast ratio between two colors.
double contrastRatio(Color first, Color second)
{
    double luminance(Color color)
    {
        return 0.2126 * linearized(color.r) + 0.7152 * linearized(
                color.g) + 0.0722 * linearized(color.b);
    }

    const a = luminance(first);
    const b = luminance(second);
    return (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
}

/// Linear mix: `amount` 0 gives `from`, 1 gives `to`.
Color mix(Color from, Color to, double amount)
{
    float channel(float a, float b)
    {
        return a + (b - a) * amount;
    }

    return Color(channel(from.r, to.r), channel(from.g, to.g),
            channel(from.b, to.b), channel(from.a, to.a));
}
