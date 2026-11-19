/// The public types of the Clay port: geometry, element configuration and render commands.
module delay.types;

struct Dimensions
{
    float width = 0;
    float height = 0;
}

struct Vector2
{
    float x = 0;
    float y = 0;
}

/// Conventionally 0-255; interpretation is up to the renderer.
struct Color
{
    float r = 0;
    float g = 0;
    float b = 0;
    float a = 0;
}

struct BoundingBox
{
    float x = 0;
    float y = 0;
    float width = 0;
    float height = 0;
}

struct ElementId
{
    /// The hash of the other fields; 0 means "no id".
    uint id;
    /// The index given to `id(label, index)`.
    uint offset;
    /// The hash of `label` alone.
    uint baseId;
    const(char)[] label;
}

struct CornerRadius
{
    float topLeft = 0;
    float topRight = 0;
    float bottomLeft = 0;
    float bottomRight = 0;

    static CornerRadius all(float radius)
    {
        return CornerRadius(radius, radius, radius, radius);
    }
}

enum LayoutDirection : ubyte
{
    leftToRight,
    topToBottom,
}

enum AlignX : ubyte
{
    left,
    right,
    center,
}

enum AlignY : ubyte
{
    top,
    bottom,
    center,
}

struct ChildAlignment
{
    AlignX x;
    AlignY y;
}

enum SizingType : ubyte
{
    fit,
    grow,
    percent,
    fixed,
}

struct SizingAxis
{
    /// Doubles as the fraction of the parent for `SizingType.percent`, as in clay.h.
    float min = 0;
    /// 0 means unbounded.
    float max = 0;
    SizingType type;
}

SizingAxis fit(float min = 0, float max = 0)
{
    return SizingAxis(min, max, SizingType.fit);
}

SizingAxis grow(float min = 0, float max = 0)
{
    return SizingAxis(min, max, SizingType.grow);
}

SizingAxis fixed(float size)
{
    return SizingAxis(size, size, SizingType.fixed);
}

/// `fraction` of the parent's size, between 0 and 1.
SizingAxis percent(float fraction)
{
    return SizingAxis(fraction, 0, SizingType.percent);
}

struct Sizing
{
    SizingAxis width;
    SizingAxis height;
}

/// Grows to fill the available space on both axes.
Sizing growBoth()
{
    return Sizing(grow(), grow());
}

struct Padding
{
    ushort left;
    ushort right;
    ushort top;
    ushort bottom;

    static Padding all(ushort padding)
    {
        return Padding(padding, padding, padding, padding);
    }
}

struct LayoutConfig
{
    Sizing sizing;
    Padding padding;
    ushort childGap;
    ChildAlignment childAlignment;
    LayoutDirection layoutDirection;
}

enum WrapMode : ubyte
{
    words,
    newlines,
    none,
}

enum TextAlignment : ubyte
{
    left,
    center,
    right,
}

struct TextConfig
{
    Color textColor;
    ushort fontId;
    ushort fontSize;
    ushort letterSpacing;
    /// 0 uses the measured height.
    ushort lineHeight;
    WrapMode wrapMode;
    TextAlignment textAlignment;
}

enum AttachPoint : ubyte
{
    leftTop,
    leftCenter,
    leftBottom,
    centerTop,
    centerCenter,
    centerBottom,
    rightTop,
    rightCenter,
    rightBottom,
}

struct AttachPoints
{
    AttachPoint element;
    AttachPoint parent;
}

enum PointerCaptureMode : ubyte
{
    capture,
    passthrough,
}

enum AttachTo : ubyte
{
    none,
    parent,
    elementWithId,
    root,
}

enum ClipTo : ubyte
{
    none,
    attachedParent,
}

/// An element floats above the layout when `attachTo` is not `AttachTo.none`.
struct FloatingConfig
{
    Vector2 offset;
    Dimensions expand;
    /// The element to attach to for `AttachTo.elementWithId`.
    uint parentId;
    short zIndex;
    AttachPoints attachPoints;
    PointerCaptureMode pointerCaptureMode;
    AttachTo attachTo;
    ClipTo clipTo;
}

struct ClipConfig
{
    bool horizontal;
    bool vertical;
    /// Pass `scrollOffset` to scroll the contents.
    Vector2 childOffset;
}

struct BorderWidth
{
    ushort left;
    ushort right;
    ushort top;
    ushort bottom;
    ushort betweenChildren;

    static BorderWidth outside(ushort width)
    {
        return BorderWidth(width, width, width, width, 0);
    }

    bool any() const
    {
        return betweenChildren > 0 || left > 0 || right > 0 || top > 0 || bottom > 0;
    }
}

struct BorderConfig
{
    Color color;
    BorderWidth width;
}

struct ElementDeclaration
{
    LayoutConfig layout;
    /// Draws a rectangle when the alpha is above 0.
    Color backgroundColor;
    CornerRadius cornerRadius;
    FloatingConfig floating;
    ClipConfig clip;
    BorderConfig border;
}

enum RenderCommandType : ubyte
{
    none,
    rectangle,
    border,
    text,
    scissorStart,
    scissorEnd,
}

struct RectangleData
{
    Color backgroundColor;
    CornerRadius cornerRadius;
}

struct TextData
{
    const(char)[] contents;
    Color textColor;
    ushort fontId;
    ushort fontSize;
    ushort letterSpacing;
    /// The height of the bounding box for this line of text.
    ushort lineHeight;
}

struct BorderData
{
    Color color;
    CornerRadius cornerRadius;
    BorderWidth width;
}

struct ClipData
{
    bool horizontal;
    bool vertical;
}

/// Sorted ascending by `zIndex`; `type` says which member of the union is set.
struct RenderCommand
{
    BoundingBox boundingBox;
    union
    {
        RectangleData rectangle;
        TextData text;
        BorderData border;
        ClipData clip;
    }

    uint id;
    short zIndex;
    RenderCommandType type;
}

enum PointerState : ubyte
{
    pressedThisFrame,
    pressed,
    releasedThisFrame,
    released,
}

struct PointerData
{
    Vector2 position;
    PointerState state;
}

struct ElementData
{
    /// Relative to the root of the layout.
    BoundingBox boundingBox;
    bool found;
}

enum ErrorType : ubyte
{
    elementsCapacityExceeded,
    duplicateId,
    floatingContainerParentNotFound,
    percentageOver1,
}

alias ErrorHandler = void delegate(ErrorType type, string message);
alias MeasureText = Dimensions delegate(const(char)[] text, ref const TextConfig config);
