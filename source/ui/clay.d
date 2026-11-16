/// Color conversions between the theme, Clay and raylib.
module ui.clay;

import clay : Color;
static import native;
import ui.theme : Rgb;

Color clayColor(Rgb color, ubyte alpha = 255)
{
    return Color(color.red, color.green, color.blue, alpha);
}

native.Color rayColor(Color color)
{
    return native.Color(cast(ubyte) color.r, cast(ubyte) color.g,
            cast(ubyte) color.b, cast(ubyte) color.a);
}
