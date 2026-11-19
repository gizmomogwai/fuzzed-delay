/// Color conversions between the theme, Clay and raylib.
module ui.delay;

import delay : Color;
import native : NativeColor = Color;

Color withAlpha(Color color, float alpha)
{
    color.a = alpha;
    return color;
}

NativeColor rayColor(Color color)
{
    return NativeColor(cast(ubyte) color.r, cast(ubyte) color.g,
            cast(ubyte) color.b, cast(ubyte) color.a);
}
