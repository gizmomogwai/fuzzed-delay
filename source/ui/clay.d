/// Color conversions between the theme, Clay and raylib.
module ui.clay;

import clay : Color;
static import native;
Color withAlpha(Color color, float alpha)
{
    color.a = alpha;
    return color;
}

native.Color rayColor(Color color)
{
    return native.Color(cast(ubyte) color.r, cast(ubyte) color.g,
            cast(ubyte) color.b, cast(ubyte) color.a);
}
