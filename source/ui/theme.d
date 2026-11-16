/// Theme and accent selection, independent of Clay and raylib so it can be unit tested.
module ui.theme;

import std.algorithm : sort;
import std.exception : enforce;
import std.format : format;
import std.math : pow;
import std.string : join;

struct Rgb
{
    ubyte red;
    ubyte green;
    ubyte blue;
}

struct Theme
{
    Rgb background;
    Rgb surface;
    Rgb surfaceRaised;
    Rgb foreground;
    Rgb secondary;
    Rgb muted;
    immutable(Rgb[string]) accentColors;
    string defaultAccent;

    Rgb accentColor(string name = null) const
    {
        const accentName = name.length == 0 ? defaultAccent : name;
        auto color = accentName in accentColors;
        enforce(color !is null, format!"Unknown accent '%s' for this theme (expected one of: %s)"(accentName,
                accentColors.keys.sort.join(", ")));
        return *color;
    }
}

enum Rgb DEEP_COOL_CHARCOAL = Rgb(0x16, 0x16, 0x1a);
enum Rgb DARK_COOL_CHARCOAL = Rgb(0x22, 0x22, 0x28);
enum Rgb CHARCOAL = Rgb(0x2e, 0x2e, 0x36);
enum Rgb LAVENDER_WHITE = Rgb(0xec, 0xec, 0xf1);
enum Rgb LIGHT_LAVENDER_GRAY = Rgb(0xb4, 0xb4, 0xbf);
enum Rgb LAVENDER_GRAY = Rgb(0x80, 0x80, 0x8c);

enum Rgb COOL_GRAY = Rgb(0xa1, 0xa1, 0xaa);
enum Rgb VIOLET = Rgb(0x8b, 0x7c, 0xf6);
enum Rgb BRIGHT_BLUE = Rgb(0x4f, 0x8f, 0xf7);
enum Rgb BRIGHT_GREEN = Rgb(0x3e, 0xc7, 0x6c);
enum Rgb AMBER = Rgb(0xf5, 0xb0, 0x2e);
enum Rgb BRIGHT_ORANGE = Rgb(0xf9, 0x82, 0x3a);
enum Rgb CORAL = Rgb(0xff, 0x7f, 0x6e);
enum Rgb ROSE = Rgb(0xf4, 0x5d, 0x7e);

enum Rgb DARK_GRAY = Rgb(0x3f, 0x3f, 0x3f);
enum Rgb CHARCOAL_GRAY = Rgb(0x4f, 0x4f, 0x4f);
enum Rgb DIM_GRAY = Rgb(0x5f, 0x5f, 0x5f);
enum Rgb WARM_IVORY = Rgb(0xdc, 0xdc, 0xcc);
enum Rgb LIGHT_WARM_GRAY = Rgb(0xc3, 0xc3, 0xb3);
enum Rgb WARM_GRAY = Rgb(0xa3, 0xa3, 0x93);

enum Rgb PALE_YELLOW = Rgb(0xf0, 0xdf, 0xaf);
enum Rgb PALE_CYAN = Rgb(0x8c, 0xd0, 0xd3);
enum Rgb SAGE_GREEN = Rgb(0x7f, 0x9f, 0x7f);
enum Rgb PEACH = Rgb(0xdf, 0xaf, 0x8f);
enum Rgb DUSTY_ROSE = Rgb(0xcc, 0x93, 0x93);
enum Rgb SOFT_MAGENTA = Rgb(0xdc, 0x8c, 0xc3);
enum Rgb PALE_BLUE = Rgb(0x94, 0xbf, 0xf3);

immutable Theme standard = {
    background: DEEP_COOL_CHARCOAL, surface: DARK_COOL_CHARCOAL, surfaceRaised: CHARCOAL, foreground: LAVENDER_WHITE, secondary: LIGHT_LAVENDER_GRAY,
    muted: LAVENDER_GRAY, accentColors: [
            "neutral": COOL_GRAY, "violet": VIOLET, "blue": BRIGHT_BLUE,
            "green": BRIGHT_GREEN, "amber": AMBER, "orange": BRIGHT_ORANGE,
            "coral": CORAL, "rose": ROSE
    ], defaultAccent: "violet"
};

immutable Theme zenburn = {
    background: DARK_GRAY, surface: CHARCOAL_GRAY, surfaceRaised: DIM_GRAY,
    foreground: WARM_IVORY, secondary: LIGHT_WARM_GRAY,
    muted: WARM_GRAY, accentColors: [
            "yellow": PALE_YELLOW, "cyan": PALE_CYAN, "green": SAGE_GREEN,
            "orange": PEACH, "red": DUSTY_ROSE, "magenta": SOFT_MAGENTA,
            "blue": PALE_BLUE
    ], defaultAccent: "yellow"
};

immutable Theme[string] themes = ["default": standard, "zenburn": zenburn];

Theme theme(string name)
{
    auto selectedTheme = name in themes;
    enforce(selectedTheme !is null, format!"Unknown theme '%s' (expected one of: %s)"(name,
            themes.keys.sort.join(", ")));
    return *selectedTheme;
}

private double linearized(ubyte channel)
{
    const value = channel / 255.0;
    return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4);
}

/// WCAG contrast ratio between two colors.
double contrastRatio(Rgb first, Rgb second)
{
    double luminance(Rgb color)
    {
        return 0.2126 * linearized(color.red) + 0.7152 * linearized(
                color.green) + 0.0722 * linearized(color.blue);
    }

    const a = luminance(first);
    const b = luminance(second);
    return (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
}

/// Linear mix: `amount` 0 gives `from`, 1 gives `to`.
Rgb mix(Rgb from, Rgb to, double amount)
{
    ubyte channel(ubyte a, ubyte b)
    {
        return cast(ubyte)(a + (b - a) * amount + 0.5);
    }

    return Rgb(channel(from.red, to.red), channel(from.green, to.green),
            channel(from.blue, to.blue));
}
