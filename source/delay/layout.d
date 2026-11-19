/// The Clay layout engine: element declaration, sizing, positioning, pointer and scroll handling.
module delay.layout;

import delay.debugview : renderDebugView;
import delay.types : AlignX, AlignY, AttachTo, BorderData, BoundingBox, ClipConfig, ClipData, ClipTo, Color,
    Dimensions, ElementData, ElementDeclaration, ElementId, ErrorHandler,
    ErrorType, fixed, LayoutDirection, MeasureText, Padding,
    PointerCaptureMode, PointerData, PointerState, RectangleData, RenderCommand, RenderCommandType, Sizing,
    SizingAxis, SizingType, TextAlignment, TextConfig, TextData, Vector2, WrapMode;
import std.algorithm : SwapStrategy, any, max, min, sort;
import std.array : array;

// Public API -------------------------------------------------------------------

/// Prepares Clay for layouts of size `dimensions`; call once before the first frame.
void initialize(Dimensions dimensions, ErrorHandler errorHandler = null)
{
    context = Context.init;
    context.layoutDimensions = dimensions;
    context.errorHandler = errorHandler;
    // Pointers into layoutElements are kept for a whole frame, so the array must never move.
    context.layoutElements.reserve(maxElementCount);
}

void setMeasureTextFunction(MeasureText measureText)
{
    context.measureText = measureText;
}

void setLayoutDimensions(Dimensions dimensions)
{
    context.layoutDimensions = dimensions;
}

bool debugModeEnabled()
{
    return context.debugModeEnabled;
}

void debugModeEnabled(bool enabled)
{
    context.debugModeEnabled = enabled;
}

/// The id for `label`, hashed like `CLAY_ID` in clay.h.
ElementId id(const(char)[] label)
{
    uint hash = 0;
    foreach (character; label)
    {
        hash = mix(hash + cast(byte) character);
    }
    hash = finish(hash);
    return ElementId(hash + 1, 0, hash + 1, label);
}

/// The id for item `index` of `label`, hashed like `CLAY_IDI` in clay.h.
ElementId id(const(char)[] label, uint index)
{
    uint base = 0;
    foreach (character; label)
    {
        base = mix(base + cast(byte) character);
    }
    return ElementId(finish(mix(base + index)) + 1, index, finish(base) + 1, label);
}

/// Declares an element; `children` declares its contents.
void element(ElementId elementId, ElementDeclaration declaration,
        scope void delegate() children = null)
{
    openElement(elementId);
    scope (exit)
    {
        closeElement();
    }
    configureOpenElement(declaration);
    if (children)
    {
        children();
    }
}

/// ditto, with an id derived from the parent and the position.
void element(ElementDeclaration declaration, scope void delegate() children = null)
{
    openElement();
    scope (exit)
    {
        closeElement();
    }
    configureOpenElement(declaration);
    if (children)
    {
        children();
    }
}

/// Declares a text element. `contents` must stay alive until the render commands are drawn.
void text(const(char)[] contents, TextConfig config)
{
    if (!reserveElement())
    {
        return;
    }
    auto parent = openLayoutElement;
    auto measured = measureCached(contents, config);
    auto elementId = hashNumber(parent.childCount + parent.floatingChildrenCount, parent.id);
    auto textElement = appendElement(elementId);
    context.childrenBuffer ~= cast(int)(context.layoutElements.length - 1);
    const height = config.lineHeight > 0 ? config.lineHeight : measured.unwrappedDimensions.height;
    textElement.dimensions = Dimensions(measured.unwrappedDimensions.width, height);
    textElement.minDimensions = Dimensions(measured.minWidth, height);
    textElement.preferredDimensions = measured.unwrappedDimensions;
    textElement.text = contents;
    textElement.textConfig = config;
    textElement.isTextElement = true;
    parent.childCount++;
}

/// Feeds the pointer to Clay; call before `buildLayout`.
void setPointerState(Vector2 position, bool pointerDown)
{
    if (context.maxElementsExceeded)
    {
        return;
    }
    context.pointer.position = position;
    context.pointerOverIds.clear;
    foreach_reverse (root; context.treeRoots)
    {
        bool found = false;
        visitStack.clear;
        visitStack ~= Visit(root.layoutElementIndex);
        while (visitStack.length > 0)
        {
            if (visitStack[$ - 1].visited)
            {
                visitStack.pop;
                continue;
            }
            visitStack[$ - 1].visited = true;
            auto current = &context.layoutElements[visitStack[$ - 1].index];
            auto mapItem = item(current.id);
            if (mapItem.generation <= context.generation)
            {
                visitStack.pop;
                continue;
            }
            if (mapItem.boundingBox.contains(position) && (current.clipElementId == 0
                    || item(current.clipElementId).boundingBox.contains(position)))
            {
                context.pointerOverIds ~= mapItem.elementId;
                found = true;
            }
            foreach_reverse (childIndex; current.children)
            {
                visitStack ~= Visit(childIndex);
            }
        }
        const floating = context.layoutElements[root.layoutElementIndex].config.floating;
        if (found && floating.attachTo != AttachTo.none
                && floating.pointerCaptureMode == PointerCaptureMode.capture)
        {
            break;
        }
    }

    if (context.debugModeEnabled && context.pointer.state == PointerState.pressedThisFrame
            && pointerOver(id(debugViewCloseButton)))
    {
        context.debugModeEnabled = false;
    }

    with (PointerState) with (context.pointer)
    {
        if (pointerDown)
        {
            state = state == pressedThisFrame || state == pressed ? pressed : pressedThisFrame;
        }
        else
        {
            state = state == releasedThisFrame || state == released ? released : releasedThisFrame;
        }
    }
}

/// Applies wheel scrolling (`scrollDelta`), drag scrolling and momentum to the scroll containers.
void updateScrollContainers(bool enableDragScrolling, Vector2 scrollDelta, float deltaTime)
{
    const pointerActive = enableDragScrolling && (context.pointer.state == PointerState.pressed
            || context.pointer.state == PointerState.pressedThisFrame);
    const scrollOccurred = scrollDelta.x != 0 || scrollDelta.y != 0;
    ScrollData* target = null;
    for (size_t index = 0; index < context.scrollDatas.length; index++)
    {
        auto data = &context.scrollDatas[index];
        if (!data.openThisFrame)
        {
            // Like clay.h this skips the element swapped into `index` until the next frame.
            context.scrollDatas.removeSwapback(index);
            continue;
        }
        data.openThisFrame = false;
        foreach (xAxis; [true, false])
        {
            auto position = &data.scrollPosition.along(xAxis);
            auto momentum = &data.scrollMomentum.along(xAxis);
            if (!pointerActive && data.pointerScrollActive)
            {
                // Released: keep the drag going as momentum.
                const difference = *position - data.scrollOrigin.along(xAxis);
                if (difference < -10 || difference > 10)
                {
                    *momentum = difference / (data.momentumTime * 25);
                }
            }
            *position += *momentum;
            *momentum *= 0.95f;
            if ((*momentum > -0.1f && *momentum < 0.1f) || scrollOccurred)
            {
                *momentum = 0;
            }
            *position = min(max(*position,
                    -max(data.contentSize.along(xAxis) - data.layoutElement.dimensions.along(xAxis),
                    0)), 0);
        }
        if (!pointerActive && data.pointerScrollActive)
        {
            data.pointerScrollActive = false;
            data.pointerOrigin = Vector2(0, 0);
            data.scrollOrigin = Vector2(0, 0);
            data.momentumTime = 0;
        }
        if (context.pointerOverIds.any!(over => over.id == data.layoutElement.id))
        {
            target = data;
        }
    }
    if (!target)
    {
        return;
    }

    auto scrollElement = target.layoutElement;
    bool canScroll(bool xAxis)
    {
        return (xAxis ? scrollElement.config.clip.horizontal : scrollElement.config.clip.vertical)
            && target.contentSize.along(xAxis) > scrollElement.dimensions.along(xAxis);
    }

    float clampScroll(bool xAxis, float position, float visibleSize)
    {
        return max(min(position, 0), -(target.contentSize.along(xAxis) - visibleSize));
    }

    foreach (xAxis; [true, false])
    {
        if (canScroll(xAxis))
        {
            target.scrollPosition.along(xAxis) += scrollDelta.along(xAxis) * 10;
        }
    }
    if (pointerActive)
    {
        target.scrollMomentum = Vector2.init;
        if (!target.pointerScrollActive)
        {
            target.pointerOrigin = context.pointer.position;
            target.scrollOrigin = target.scrollPosition;
            target.pointerScrollActive = true;
        }
        else
        {
            auto visible = target.boundingBox.size;
            bool moved = false;
            foreach (xAxis; [true, false])
            {
                if (canScroll(xAxis))
                {
                    const old = target.scrollPosition.along(xAxis);
                    target.scrollPosition.along(xAxis) = clampScroll(xAxis,
                            target.scrollOrigin.along(xAxis) + (context.pointer.position.along(
                                xAxis) - target.pointerOrigin.along(xAxis)), visible.along(xAxis));
                    const delta = target.scrollPosition.along(xAxis) - old;
                    moved |= !(delta > -0.1f && delta < 0.1f);
                }
            }
            if (!moved && target.momentumTime > 0.15f)
            {
                target.momentumTime = 0;
                target.pointerOrigin = context.pointer.position;
                target.scrollOrigin = target.scrollPosition;
            }
            else
            {
                target.momentumTime += deltaTime;
            }
        }
    }
    foreach (xAxis; [true, false])
    {
        if (canScroll(xAxis))
        {
            target.scrollPosition.along(xAxis) = clampScroll(xAxis,
                    target.scrollPosition.along(xAxis), scrollElement.dimensions.along(xAxis));
        }
    }
}

/// Declares a frame with `declare`, inside a root element that fills the layout dimensions, and lays it out.
/// The render commands stay valid until the next call.
RenderCommand[] buildLayout(scope void delegate() declare)
{
    beginLayout();
    ElementDeclaration root;
    root.layout.sizing = rootSizing();
    element(id(rootContainer), root, declare);
    return endLayout();
}

private void beginLayout()
{
    with (context)
    {
        layoutElements.clear;
        layoutElementChildren.clear;
        childrenBuffer.clear;
        openElementStack.clear;
        openClipStack.clear;
        treeRoots.clear;
        wrappedTextLines.clear;
        renderCommands.clear;
        generation++;
        maxElementsExceeded = false;
    }
    // The bottom of the stack stands for the root's parent, so the root is not added as a child.
    context.openElementStack ~= 0;
    context.treeRoots ~= TreeRoot(0);
}

private Sizing rootSizing()
{
    auto dimensions = context.layoutDimensions;
    if (context.debugModeEnabled)
    {
        dimensions.width -= debugViewWidth;
    }
    return Sizing(fixed(dimensions.width), fixed(dimensions.height));
}

private RenderCommand[] endLayout()
{
    if (context.maxElementsExceeded)
    {
        addErrorText("Clay Error: Layout elements exceeded maxElementCount");
    }
    else
    {
        if (context.debugModeEnabled)
        {
            renderDebugView();
        }
        if (context.maxElementsExceeded)
        {
            addErrorText(
                    "Clay Error: Debug view caused layout element count to exceed maxElementCount");
        }
        else
        {
            calculateFinalLayout();
        }
    }

    foreach (key; context.elements.byKey.array)
    {
        if (context.elements[key].generation <= context.generation)
        {
            context.elements.remove(key);
        }
    }
    foreach (key; context.measureCache.byKey.array)
    {
        if (context.generation - context.measureCache[key].generation > 2)
        {
            context.measureCache.remove(key);
        }
    }
    return context.renderCommands;
}

/// True if the pointer was over the element in the last `setPointerState`.
bool pointerOver(ElementId elementId)
{
    return context.pointerOverIds.any!(over => over.id == elementId.id);
}

/// The bounding box of the element from the last layout.
ElementData elementData(ElementId elementId)
{
    if (auto found = elementId.id in context.elements)
    {
        return ElementData(found.boundingBox, true);
    }
    return ElementData.init;
}

/// The scroll position to pass as `ClipConfig.childOffset` of the element.
Vector2 scrollOffset(ElementId elementId)
{
    foreach (ref data; context.scrollDatas)
    {
        if (data.elementId == elementId.id)
        {
            return data.scrollPosition;
        }
    }
    return Vector2.init;
}

// Internals shared with the debug view ----------------------------------------------

package:

enum maxElementCount = 8192;
enum debugViewWidth = 400;
enum rootContainer = "Clay__RootContainer";
enum debugViewCloseButton = "Clay__DebugViewTopHeaderCloseButtonOuter";

struct WrappedTextLine
{
    Dimensions dimensions;
    const(char)[] line;
}

struct LayoutElement
{
    /// Indices into `Context.layoutElements`, set when the element closes.
    int[] children;
    /// The number of children while the element is open.
    ushort childCount;
    ushort floatingChildrenCount;
    Dimensions dimensions;
    Dimensions minDimensions;
    ElementDeclaration config;
    TextConfig textConfig;
    const(char)[] text;
    Dimensions preferredDimensions;
    WrappedTextLine[] wrappedLines;
    uint id;
    /// The clip element enclosing this element, 0 for none.
    uint clipElementId;
    bool isTextElement;
}

struct HashMapItem
{
    BoundingBox boundingBox;
    ElementId elementId;
    LayoutElement* layoutElement;
    /// `Context.generation + 1` of the frame that last declared the element.
    uint generation;
    bool collision;
    bool collapsed;
}

struct TreeRoot
{
    int layoutElementIndex;
    uint parentId;
    uint clipElementId;
    short zIndex;
}

struct ScrollData
{
    LayoutElement* layoutElement;
    BoundingBox boundingBox;
    Dimensions contentSize;
    Vector2 scrollOrigin;
    Vector2 pointerOrigin;
    Vector2 scrollMomentum;
    Vector2 scrollPosition;
    float momentumTime = 0;
    uint elementId;
    bool openThisFrame;
    bool pointerScrollActive;
}

struct MeasuredWord
{
    int startOffset;
    /// 0 marks a newline.
    int length;
    float width = 0;
}

struct MeasureKey
{
    string text;
    ushort fontId;
    ushort fontSize;
    ushort letterSpacing;
}

struct MeasureCacheItem
{
    Dimensions unwrappedDimensions;
    MeasuredWord[] words;
    float minWidth = 0;
    bool containsNewlines;
    uint generation;
}

struct Visit
{
    int index;
    bool visited;
}

struct TreeNode
{
    LayoutElement* layoutElement;
    Vector2 position;
    Vector2 nextChildOffset;
    bool visited;
}

struct Context
{
    Dimensions layoutDimensions;
    PointerData pointer = PointerData(Vector2.init, PointerState.released);
    uint generation;
    bool debugModeEnabled;
    bool maxElementsExceeded;
    uint debugSelectedElementId;
    ErrorHandler errorHandler;
    MeasureText measureText;

    LayoutElement[] layoutElements;
    int[] layoutElementChildren;
    int[] childrenBuffer;
    int[] openElementStack;
    uint[] openClipStack;
    TreeRoot[] treeRoots;
    WrappedTextLine[] wrappedTextLines;
    RenderCommand[] renderCommands;
    ElementId[] pointerOverIds;
    ScrollData[] scrollDatas;
    HashMapItem[uint] elements;
    MeasureCacheItem[MeasureKey] measureCache;
}

Context context;

// Scratch buffers, reused to avoid allocations.
private int[] bfs;
private int[] resizable;
private int[] textElements;
private Visit[] visitStack;
private TreeNode[] treeNodes;

void clear(T)(ref T[] array)
{
    array.length = 0;
    array.assumeSafeAppend;
}

void pop(T)(ref T[] array)
{
    array.length--;
    array.assumeSafeAppend;
}

ref inout(float) along(return ref inout Dimensions dimensions, bool xAxis)
{
    return xAxis ? dimensions.width : dimensions.height;
}

ref inout(float) along(return ref inout Vector2 vector, bool xAxis)
{
    return xAxis ? vector.x : vector.y;
}

Dimensions size(BoundingBox box)
{
    return Dimensions(box.width, box.height);
}

bool contains(BoundingBox box, Vector2 point)
{
    return point.x >= box.x && point.x <= box.x + box.width && point.y >= box.y
        && point.y <= box.y + box.height;
}

bool isOffscreen(BoundingBox box)
{
    return box.x > context.layoutDimensions.width
        || box.y > context.layoutDimensions.height || box.x + box.width < 0 || box.y + box.height
        < 0;
}

void reportError(ErrorType type, string message)
{
    if (context.errorHandler)
    {
        context.errorHandler(type, message);
    }
}

/// The hash map item of `elementId`, or a blank item if there is none.
HashMapItem* item(uint elementId)
{
    static HashMapItem blank;
    if (auto found = elementId in context.elements)
    {
        return found;
    }
    blank = HashMapItem.init;
    return &blank;
}

LayoutElement* openLayoutElement()
{
    return &context.layoutElements[context.openElementStack[$ - 1]];
}

void openElement()
{
    if (!reserveElement())
    {
        return;
    }
    auto parent = openLayoutElement;
    openElement(hashNumber(parent.childCount + parent.floatingChildrenCount, parent.id));
}

void openElement(ElementId elementId)
{
    if (!reserveElement())
    {
        return;
    }
    appendElement(elementId);
    context.openElementStack ~= cast(int)(context.layoutElements.length - 1);
}

void configureOpenElement(ElementDeclaration declaration)
{
    if (context.maxElementsExceeded)
    {
        return;
    }
    auto open = openLayoutElement;
    open.config = declaration;
    with (declaration.layout.sizing)
    {
        if ((width.type == SizingType.percent && width.min > 1)
                || (height.type == SizingType.percent && height.min > 1))
        {
            reportError(ErrorType.percentageOver1,
                    "An element was sized with percent() above 1; use a fraction between 0 and 1, e.g. 0.2 for 20%.");
        }
    }

    auto floating = &open.config.floating;
    if (floating.attachTo != AttachTo.none)
    {
        uint clipElementId = 0;
        final switch (floating.attachTo)
        {
        case AttachTo.none:
            break;
        case AttachTo.parent:
            floating.parentId = context.layoutElements[context.openElementStack[$ - 2]].id;
            clipElementId = context.openClipStack.length > 0 ? context.openClipStack[$ - 1] : 0;
            break;
        case AttachTo.elementWithId:
            if (auto parentItem = floating.parentId in context.elements)
            {
                clipElementId = parentItem.layoutElement.clipElementId;
            }
            else
            {
                reportError(ErrorType.floatingContainerParentNotFound,
                        "A floating element was declared with a parentId, but no element with that ID was found.");
            }
            break;
        case AttachTo.root:
            floating.parentId = id(rootContainer).id;
            break;
        }
        if (floating.clipTo == ClipTo.none)
        {
            clipElementId = 0;
        }
        open.clipElementId = clipElementId;
        context.openClipStack ~= clipElementId;
        context.treeRoots ~= TreeRoot(context.openElementStack[$ - 1],
                floating.parentId, clipElementId, floating.zIndex);
    }

    if (declaration.clip.horizontal || declaration.clip.vertical)
    {
        context.openClipStack ~= open.id;
        bool found = false;
        foreach (ref data; context.scrollDatas)
        {
            if (data.elementId == open.id)
            {
                data.layoutElement = open;
                data.openThisFrame = true;
                found = true;
            }
        }
        if (!found)
        {
            ScrollData data = {
                layoutElement: open, scrollOrigin: Vector2(-1, -1),
                elementId: open.id, openThisFrame: true
            };
            context.scrollDatas ~= data;
        }
    }
}

void closeElement()
{
    if (context.maxElementsExceeded)
    {
        return;
    }
    auto open = openLayoutElement;
    auto layout = &open.config.layout;
    const clipX = open.config.clip.horizontal;
    const clipY = open.config.clip.vertical;
    const floating = open.config.floating.attachTo != AttachTo.none;
    if (clipX || clipY || floating)
    {
        context.openClipStack.pop;
    }

    // Move the children from the buffer to their final place.
    const firstChild = context.layoutElementChildren.length;
    context.layoutElementChildren ~= context.childrenBuffer[$ - open.childCount .. $];
    context.childrenBuffer.length -= open.childCount;
    context.childrenBuffer.assumeSafeAppend;
    open.children = context.layoutElementChildren[firstChild .. $];

    // Fit the element around its children.
    const xAlong = layout.layoutDirection == LayoutDirection.leftToRight;
    bool[2] clip = [clipX, clipY];
    const paddingAlong = layout.padding.along(xAlong);
    const paddingAcross = layout.padding.along(!xAlong);
    open.dimensions.along(xAlong) = paddingAlong;
    open.minDimensions.along(xAlong) = paddingAlong;
    foreach (childIndex; open.children)
    {
        auto child = &context.layoutElements[childIndex];
        open.dimensions.along(xAlong) += child.dimensions.along(xAlong);
        open.dimensions.along(!xAlong) = max(open.dimensions.along(!xAlong),
                child.dimensions.along(!xAlong) + paddingAcross);
        // Clip containers can shrink and hide their contents.
        if (!clip[!xAlong])
        {
            open.minDimensions.along(xAlong) += child.minDimensions.along(xAlong);
        }
        if (!clip[xAlong])
        {
            open.minDimensions.along(!xAlong) = max(open.minDimensions.along(!xAlong),
                    child.minDimensions.along(!xAlong) + paddingAcross);
        }
    }
    const childGap = cast(float)(max(cast(int) open.children.length - 1, 0) * layout.childGap);
    open.dimensions.along(xAlong) += childGap;
    if (!clip[!xAlong])
    {
        open.minDimensions.along(xAlong) += childGap;
    }

    foreach (xAxis; [true, false])
    {
        auto sizing = xAxis ? &layout.sizing.width : &layout.sizing.height;
        if (sizing.type == SizingType.percent)
        {
            open.dimensions.along(xAxis) = 0;
            continue;
        }
        if (sizing.max <= 0)
        {
            sizing.max = float.max;
        }
        open.dimensions.along(xAxis) = (*sizing).clamp(open.dimensions.along(xAxis));
        open.minDimensions.along(xAxis) = (*sizing).clamp(open.minDimensions.along(xAxis));
    }

    const closingIndex = context.openElementStack[$ - 1];
    context.openElementStack.pop;
    if (context.openElementStack.length > 1)
    {
        auto parent = openLayoutElement;
        if (floating)
        {
            parent.floatingChildrenCount++;
            return;
        }
        parent.childCount++;
        context.childrenBuffer ~= closingIndex;
    }
}

private:

uint mix(uint hash)
{
    hash += hash << 10;
    return hash ^ (hash >> 6);
}

uint finish(uint hash)
{
    hash += hash << 3;
    hash ^= hash >> 11;
    return hash + (hash << 15);
}

/// The id of child `offset` of the element `seed`.
ElementId hashNumber(uint offset, uint seed)
{
    return ElementId(finish(mix(seed + offset + 48)) + 1, offset, seed);
}

float along(Padding padding, bool xAxis)
{
    return xAxis ? padding.left + padding.right : padding.top + padding.bottom;
}

float clamp(SizingAxis sizing, float value)
{
    return min(max(value, sizing.min), sizing.max);
}

SizingAxis sizing(const LayoutElement* layoutElement, bool xAxis)
{
    if (layoutElement.isTextElement)
    {
        return SizingAxis.init;
    }
    return xAxis ? layoutElement.config.layout.sizing.width
        : layoutElement.config.layout.sizing.height;
}

bool floatEqual(float left, float right)
{
    const difference = left - right;
    return difference < 0.01f && difference > -0.01f;
}

bool reserveElement()
{
    if (context.maxElementsExceeded || context.layoutElements.length == maxElementCount - 1)
    {
        context.maxElementsExceeded = true;
        return false;
    }
    return true;
}

LayoutElement* appendElement(ElementId elementId)
{
    LayoutElement layoutElement = {
        id: elementId.id, clipElementId: context.openClipStack.length > 0
            ? context.openClipStack[$ - 1] : 0
    };
    context.layoutElements ~= layoutElement;
    auto appended = &context.layoutElements[$ - 1];
    addHashMapItem(elementId, appended);
    return appended;
}

void addHashMapItem(ElementId elementId, LayoutElement* layoutElement)
{
    auto existing = elementId.id in context.elements;
    if (!existing)
    {
        context.elements[elementId.id] = HashMapItem(BoundingBox.init,
                elementId, layoutElement, context.generation + 1);
        return;
    }
    if (existing.generation <= context.generation)
    {
        // Declared in an earlier frame: the same element again.
        existing.elementId = elementId;
        existing.generation = context.generation + 1;
        existing.layoutElement = layoutElement;
        existing.collision = false;
        return;
    }
    reportError(ErrorType.duplicateId,
            "An element with this ID was already previously declared during this layout.");
    if (context.debugModeEnabled)
    {
        existing.collision = true;
    }
}

MeasureCacheItem* measureCached(const(char)[] text, ref const TextConfig config)
{
    auto key = MeasureKey(cast(string) text, config.fontId, config.fontSize, config.letterSpacing);
    if (auto cached = key in context.measureCache)
    {
        cached.generation = context.generation;
        return cached;
    }

    MeasureCacheItem measured = {generation: context.generation};
    float lineWidth = 0;
    float measuredWidth = 0;
    float measuredHeight = 0;
    const spaceWidth = context.measureText(" ", config).width;
    int start = 0;
    foreach (end, character; text)
    {
        if (character != ' ' && character != '\n')
        {
            continue;
        }
        const length = cast(int) end - start;
        Dimensions dimensions;
        if (length > 0)
        {
            dimensions = context.measureText(text[start .. end], config);
        }
        measured.minWidth = max(dimensions.width, measured.minWidth);
        measuredHeight = max(measuredHeight, dimensions.height);
        if (character == ' ')
        {
            dimensions.width += spaceWidth;
            measured.words ~= MeasuredWord(start, length + 1, dimensions.width);
            lineWidth += dimensions.width;
        }
        else
        {
            if (length > 0)
            {
                measured.words ~= MeasuredWord(start, length, dimensions.width);
            }
            measured.words ~= MeasuredWord(cast(int) end + 1, 0, 0);
            lineWidth += dimensions.width;
            measuredWidth = max(lineWidth, measuredWidth);
            measured.containsNewlines = true;
            lineWidth = 0;
        }
        start = cast(int) end + 1;
    }
    if (start < text.length)
    {
        const dimensions = context.measureText(text[start .. $], config);
        measured.words ~= MeasuredWord(start, cast(int)(text.length - start), dimensions.width);
        lineWidth += dimensions.width;
        measuredHeight = max(measuredHeight, dimensions.height);
        measured.minWidth = max(dimensions.width, measured.minWidth);
    }
    measured.unwrappedDimensions = Dimensions(max(lineWidth,
            measuredWidth) - config.letterSpacing, measuredHeight);

    key.text = text.idup;
    context.measureCache[key] = measured;
    return key in context.measureCache;
}

void addErrorText(string message)
{
    auto box = BoundingBox(context.layoutDimensions.width / 2 - 59 * 4,
            context.layoutDimensions.height / 2, 0, 0);
    command(RenderCommandType.text, box, 0).text = TextData(message, Color(255, 0, 0, 255), 0, 16);
}

ref RenderCommand command(RenderCommandType type, BoundingBox boundingBox,
        uint commandId, short zIndex = 0)
{
    RenderCommand renderCommand;
    renderCommand.type = type;
    renderCommand.boundingBox = boundingBox;
    renderCommand.id = commandId;
    renderCommand.zIndex = zIndex;
    context.renderCommands ~= renderCommand;
    return context.renderCommands[$ - 1];
}

/// Distributes the free space of every container among its children along one axis.
void sizeContainersAlongAxis(bool xAxis)
{
    foreach (root; context.treeRoots)
    {
        bfs.clear;
        auto rootElement = &context.layoutElements[root.layoutElementIndex];
        bfs ~= root.layoutElementIndex;

        // Size floating containers to their parents.
        if (rootElement.config.floating.attachTo != AttachTo.none)
        {
            if (auto parentItem = rootElement.config.floating.parentId in context.elements)
            {
                foreach (axis; [true, false])
                {
                    const axisSizing = rootElement.sizing(axis);
                    const parentSize = parentItem.layoutElement.dimensions.along(axis);
                    if (axisSizing.type == SizingType.grow)
                    {
                        rootElement.dimensions.along(axis) = parentSize;
                    }
                    else if (axisSizing.type == SizingType.percent)
                    {
                        rootElement.dimensions.along(axis) = parentSize * axisSizing.min;
                    }
                }
            }
        }
        foreach (axis; [true, false])
        {
            const axisSizing = rootElement.sizing(axis);
            if (axisSizing.type != SizingType.percent)
            {
                rootElement.dimensions.along(axis) = axisSizing.clamp(
                        rootElement.dimensions.along(axis));
            }
        }

        for (size_t bfsIndex = 0; bfsIndex < bfs.length; bfsIndex++)
        {
            auto parent = &context.layoutElements[bfs[bfsIndex]];
            const layout = &parent.config.layout;
            const parentSize = parent.dimensions.along(xAxis);
            const parentPadding = layout.padding.along(xAxis);
            const sizingAlongAxis = (layout.layoutDirection == LayoutDirection.leftToRight) == xAxis;
            const parentClips = xAxis ? parent.config.clip.horizontal : parent.config.clip.vertical;
            float innerContentSize = 0;
            float totalPaddingAndChildGaps = parentPadding;
            int growContainerCount = 0;
            resizable.clear;

            foreach (childNumber, childIndex; parent.children)
            {
                auto child = &context.layoutElements[childIndex];
                const childSizing = child.sizing(xAxis);
                const childSize = child.dimensions.along(xAxis);
                if (child.isTextElement)
                {
                    if (xAxis)
                    {
                        textElements ~= childIndex;
                    }
                }
                else if (child.children.length > 0)
                {
                    bfs ~= childIndex;
                }

                if (childSizing.type != SizingType.percent && childSizing.type != SizingType.fixed
                        && (!child.isTextElement || child.textConfig.wrapMode == WrapMode.words))
                {
                    resizable ~= childIndex;
                }

                if (sizingAlongAxis)
                {
                    innerContentSize += childSizing.type == SizingType.percent ? 0 : childSize;
                    if (childSizing.type == SizingType.grow)
                    {
                        growContainerCount++;
                    }
                    if (childNumber > 0)
                    {
                        innerContentSize += layout.childGap;
                        totalPaddingAndChildGaps += layout.childGap;
                    }
                }
                else
                {
                    innerContentSize = max(childSize, innerContentSize);
                }
            }

            foreach (childIndex; parent.children)
            {
                auto child = &context.layoutElements[childIndex];
                const childSizing = child.sizing(xAxis);
                if (childSizing.type == SizingType.percent)
                {
                    child.dimensions.along(xAxis) = (
                            parentSize - totalPaddingAndChildGaps) * childSizing.min;
                    if (sizingAlongAxis)
                    {
                        innerContentSize += child.dimensions.along(xAxis);
                    }
                }
            }

            if (!sizingAlongAxis)
            {
                foreach (childIndex; resizable)
                {
                    auto child = &context.layoutElements[childIndex];
                    const childSizing = child.sizing(xAxis);
                    float maxSize = parentSize - parentPadding;
                    // Children of a scroll container grow to the inner content, not the container.
                    if (parentClips)
                    {
                        maxSize = max(maxSize, innerContentSize);
                    }
                    if (childSizing.type == SizingType.grow)
                    {
                        child.dimensions.along(xAxis) = min(maxSize, childSizing.max);
                    }
                    child.dimensions.along(xAxis) = max(child.minDimensions.along(xAxis),
                            min(child.dimensions.along(xAxis), maxSize));
                }
                continue;
            }

            float sizeToDistribute = parentSize - parentPadding - innerContentSize;
            if (sizeToDistribute < 0 && !parentClips)
            {
                // Too large: shrink the largest children first, down to their minimum size.
                while (sizeToDistribute < -0.01f && resizable.length > 0)
                {
                    float largest = 0;
                    float secondLargest = 0;
                    float widthToAdd = sizeToDistribute;
                    foreach (childIndex; resizable)
                    {
                        const childSize = context.layoutElements[childIndex].dimensions.along(
                                xAxis);
                        if (floatEqual(childSize, largest))
                        {
                            continue;
                        }
                        if (childSize > largest)
                        {
                            secondLargest = largest;
                            largest = childSize;
                        }
                        if (childSize < largest)
                        {
                            secondLargest = max(secondLargest, childSize);
                            widthToAdd = secondLargest - largest;
                        }
                    }
                    widthToAdd = max(widthToAdd, sizeToDistribute / resizable.length);
                    for (size_t index = 0; index < resizable.length; index++)
                    {
                        auto child = &context.layoutElements[resizable[index]];
                        auto childSize = &child.dimensions.along(xAxis);
                        const minSize = child.minDimensions.along(xAxis);
                        const previous = *childSize;
                        if (floatEqual(*childSize, largest))
                        {
                            *childSize += widthToAdd;
                            if (*childSize <= minSize)
                            {
                                *childSize = minSize;
                                resizable.removeSwapback(index--);
                            }
                            sizeToDistribute -= *childSize - previous;
                        }
                    }
                }
            }
            else if (sizeToDistribute > 0 && growContainerCount > 0)
            {
                // Too small: grow the smallest grow children first, up to their maximum size.
                for (size_t index = 0; index < resizable.length; index++)
                {
                    if ((&context.layoutElements[resizable[index]])
                            .sizing(xAxis).type != SizingType.grow)
                    {
                        resizable.removeSwapback(index--);
                    }
                }
                while (sizeToDistribute > 0.01f && resizable.length > 0)
                {
                    float smallest = float.max;
                    float secondSmallest = float.max;
                    float widthToAdd = sizeToDistribute;
                    foreach (childIndex; resizable)
                    {
                        const childSize = context.layoutElements[childIndex].dimensions.along(
                                xAxis);
                        if (floatEqual(childSize, smallest))
                        {
                            continue;
                        }
                        if (childSize < smallest)
                        {
                            secondSmallest = smallest;
                            smallest = childSize;
                        }
                        if (childSize > smallest)
                        {
                            secondSmallest = min(secondSmallest, childSize);
                            widthToAdd = secondSmallest - smallest;
                        }
                    }
                    widthToAdd = min(widthToAdd, sizeToDistribute / resizable.length);
                    for (size_t index = 0; index < resizable.length; index++)
                    {
                        auto child = &context.layoutElements[resizable[index]];
                        auto childSize = &child.dimensions.along(xAxis);
                        const maxSize = child.sizing(xAxis).max;
                        const previous = *childSize;
                        if (floatEqual(*childSize, smallest))
                        {
                            *childSize += widthToAdd;
                            if (*childSize >= maxSize)
                            {
                                *childSize = maxSize;
                                resizable.removeSwapback(index--);
                            }
                            sizeToDistribute -= *childSize - previous;
                        }
                    }
                }
            }
        }
    }
}

void removeSwapback(T)(ref T[] array, size_t index)
{
    array[index] = array[$ - 1];
    array.pop;
}

/// Splits the text of `textElement` into lines that fit its width.
void wrapText(LayoutElement* textElement)
{
    const text = textElement.text;
    const config = &textElement.textConfig;
    const width = textElement.dimensions.width;
    const firstLine = context.wrappedTextLines.length;
    scope (exit)
    {
        textElement.wrappedLines = context.wrappedTextLines[firstLine .. $];
    }
    void addLine(float lineWidth, float lineHeight, size_t start, size_t length)
    {
        context.wrappedTextLines ~= WrappedTextLine(Dimensions(lineWidth,
                lineHeight), text[start .. start + length]);
    }

    auto measured = measureCached(text, *config);
    if (!measured.containsNewlines && textElement.preferredDimensions.width <= width)
    {
        context.wrappedTextLines ~= WrappedTextLine(textElement.dimensions, text);
        return;
    }
    const lineHeight = config.lineHeight > 0 ? config.lineHeight
        : textElement.preferredDimensions.height;
    const spaceWidth = context.measureText(" ", *config).width;
    float lineWidth = 0;
    int lineLength = 0;
    int lineStart = 0;
    size_t wordIndex = 0;
    while (wordIndex < measured.words.length)
    {
        const word = measured.words[wordIndex];
        if (lineLength == 0 && lineWidth + word.width > width)
        {
            // A single word wider than the line: render it anyway.
            addLine(word.width, lineHeight, word.startOffset, word.length);
            wordIndex++;
            lineStart = word.startOffset + word.length;
        }
        else if (word.length == 0 || lineWidth + word.width > width)
        {
            const finalCharIsSpace = text[max(lineStart + lineLength - 1, 0)] == ' ';
            addLine(lineWidth - (finalCharIsSpace ? spaceWidth : 0), lineHeight,
                    lineStart, max(lineLength - (finalCharIsSpace ? 1 : 0), 0));
            if (lineLength == 0 || word.length == 0)
            {
                wordIndex++;
            }
            lineWidth = 0;
            lineLength = 0;
            lineStart = word.startOffset;
        }
        else
        {
            lineWidth += word.width + config.letterSpacing;
            lineLength += word.length;
            wordIndex++;
        }
    }
    if (lineLength > 0)
    {
        addLine(lineWidth - config.letterSpacing, lineHeight, lineStart, lineLength);
    }
    textElement.dimensions.height = lineHeight * (context.wrappedTextLines.length - firstLine);
}

/// Grows parents to the heights their wrapped text children ended up with.
void propagateHeights()
{
    treeNodes.clear;
    foreach (root; context.treeRoots)
    {
        treeNodes ~= TreeNode(&context.layoutElements[root.layoutElementIndex]);
    }
    while (treeNodes.length > 0)
    {
        auto current = treeNodes[$ - 1].layoutElement;
        if (!treeNodes[$ - 1].visited)
        {
            treeNodes[$ - 1].visited = true;
            if (current.isTextElement || current.children.length == 0)
            {
                treeNodes.pop;
                continue;
            }
            foreach (childIndex; current.children)
            {
                treeNodes ~= TreeNode(&context.layoutElements[childIndex]);
            }
            continue;
        }
        treeNodes.pop;

        const layout = &current.config.layout;
        const heightSizing = layout.sizing.height;
        if (layout.layoutDirection == LayoutDirection.leftToRight)
        {
            foreach (childIndex; current.children)
            {
                const childHeight = max(
                        context.layoutElements[childIndex].dimensions.height + layout.padding.top + layout.padding.bottom,
                        current.dimensions.height);
                current.dimensions.height = heightSizing.clamp(childHeight);
            }
        }
        else
        {
            float contentHeight = layout.padding.along(false);
            foreach (childIndex; current.children)
            {
                contentHeight += context.layoutElements[childIndex].dimensions.height;
            }
            contentHeight += cast(float)(max(cast(int) current.children.length - 1,
                    0) * layout.childGap);
            current.dimensions.height = heightSizing.clamp(contentHeight);
        }
    }
}

/// Where a floating root element goes relative to the bounding box of its parent.
Vector2 floatingPosition(LayoutElement* rootElement, BoundingBox parent)
{
    const config = &rootElement.config.floating;
    // Attach points are ordered left/center/right major and top/center/bottom minor.
    const parentPoint = cast(int) config.attachPoints.parent;
    const elementPoint = cast(int) config.attachPoints.element;
    auto position = Vector2(parent.x + parent.width * (parentPoint / 3) * 0.5f,
            parent.y + parent.height * (parentPoint % 3) * 0.5f);
    position.x -= rootElement.dimensions.width * (elementPoint / 3) * 0.5f;
    position.y -= rootElement.dimensions.height * (elementPoint % 3) * 0.5f;
    position.x += config.offset.x;
    position.y += config.offset.y;
    return position;
}

void calculateFinalLayout()
{
    textElements.clear;
    sizeContainersAlongAxis(true);
    foreach (index; textElements)
    {
        wrapText(&context.layoutElements[index]);
    }
    propagateHeights();
    sizeContainersAlongAxis(false);
    context.treeRoots.sort!((left, right) => left.zIndex < right.zIndex, SwapStrategy.stable);

    context.renderCommands.clear;
    foreach (root; context.treeRoots)
    {
        auto rootElement = &context.layoutElements[root.layoutElementIndex];
        Vector2 rootPosition;
        if (rootElement.config.floating.attachTo != AttachTo.none)
        {
            rootPosition = floatingPosition(rootElement, item(root.parentId).boundingBox);
        }
        const rootClipId = hashNumber(rootElement.id, cast(uint) rootElement.children.length + 10)
            .id;
        if (root.clipElementId && !isOffscreen(item(root.clipElementId).boundingBox))
        {
            command(RenderCommandType.scissorStart, item(root.clipElementId)
                    .boundingBox, rootClipId, root.zIndex);
        }

        treeNodes.clear;
        treeNodes ~= TreeNode(rootElement, rootPosition,
                Vector2(rootElement.config.layout.padding.left,
                    rootElement.config.layout.padding.top));
        while (treeNodes.length > 0)
        {
            auto node = &treeNodes[$ - 1];
            auto current = node.layoutElement;
            if (node.visited)
            {
                treeNodes.pop;
                if (!current.isTextElement)
                {
                    addClosingCommands(current, rootElement);
                }
                continue;
            }
            node.visited = true;
            auto nextChildOffset = node.nextChildOffset;
            auto box = BoundingBox(node.position.x, node.position.y,
                    current.dimensions.width, current.dimensions.height);
            const config = &current.config;
            Vector2 scrollOffset;
            ScrollData* scrollData = null;
            if (!current.isTextElement)
            {
                if (config.floating.attachTo != AttachTo.none)
                {
                    box.x -= config.floating.expand.width;
                    box.width += config.floating.expand.width * 2;
                    box.y -= config.floating.expand.height;
                    box.height += config.floating.expand.height * 2;
                }
                if (config.clip.horizontal || config.clip.vertical)
                {
                    foreach (ref data; context.scrollDatas)
                    {
                        if (data.layoutElement is current)
                        {
                            scrollData = &data;
                            data.boundingBox = box;
                            scrollOffset = config.clip.childOffset;
                            break;
                        }
                    }
                }
            }

            if (!isOffscreen(box))
            {
                if (current.isTextElement)
                {
                    addTextCommands(current, box, root.zIndex);
                }
                else
                {
                    if (config.clip.horizontal || config.clip.vertical)
                    {
                        command(RenderCommandType.scissorStart, box, current.id, root.zIndex).clip = ClipData(
                                config.clip.horizontal, config.clip.vertical);
                    }
                    if (config.backgroundColor.a > 0)
                    {
                        command(RenderCommandType.rectangle, box, current.id, root.zIndex).rectangle = RectangleData(
                                config.backgroundColor, config.cornerRadius);
                    }
                }
            }
            item(current.id).boundingBox = box;
            if (current.isTextElement)
            {
                continue;
            }

            // Align the children along the layout axis.
            const layout = &config.layout;
            const xAlong = layout.layoutDirection == LayoutDirection.leftToRight;
            Dimensions contentSize;
            foreach (childIndex; current.children)
            {
                const child = &context.layoutElements[childIndex];
                contentSize.along(xAlong) += child.dimensions.along(xAlong);
                contentSize.along(!xAlong) = max(contentSize.along(!xAlong),
                        child.dimensions.along(!xAlong));
            }
            contentSize.along(xAlong) += cast(float)(max(cast(int) current.children.length - 1,
                    0) * layout.childGap);
            float extraSpace = current.dimensions.along(
                    xAlong) - layout.padding.along(xAlong) - contentSize.along(xAlong);
            const alignment = xAlong ? cast(int) layout.childAlignment.x
                : cast(int) layout.childAlignment.y;
            // AlignX and AlignY share the order start, end, center.
            if (alignment == 0)
            {
                extraSpace = 0;
            }
            else if (alignment == 2)
            {
                extraSpace /= 2;
            }
            nextChildOffset.along(xAlong) += max(0, extraSpace);
            if (scrollData)
            {
                scrollData.contentSize = Dimensions(contentSize.width + layout.padding.along(true),
                        contentSize.height + layout.padding.along(false));
            }

            // Push the children in reverse, so they are visited in order.
            const firstChild = treeNodes.length;
            treeNodes.length += current.children.length;
            foreach (childNumber, childIndex; current.children)
            {
                auto child = &context.layoutElements[childIndex];
                const crossAlignment = xAlong ? cast(int) layout.childAlignment.y
                    : cast(int) layout.childAlignment.x;
                nextChildOffset.along(!xAlong) = xAlong ? layout.padding.top : layout.padding.left;
                const whiteSpace = current.dimensions.along(!xAlong) - layout.padding.along(
                        !xAlong) - child.dimensions.along(!xAlong);
                if (crossAlignment == 1)
                {
                    nextChildOffset.along(!xAlong) += whiteSpace;
                }
                else if (crossAlignment == 2)
                {
                    nextChildOffset.along(!xAlong) += whiteSpace / 2;
                }
                const childPadding = child.isTextElement ? Padding.init
                    : child.config.layout.padding;
                treeNodes[firstChild + current.children.length - 1 - childNumber] = TreeNode(child,
                        Vector2(box.x + nextChildOffset.x + scrollOffset.x,
                            box.y + nextChildOffset.y + scrollOffset.y),
                        Vector2(childPadding.left, childPadding.top));
                nextChildOffset.along(xAlong) += child.dimensions.along(xAlong) + layout.childGap;
            }
        }

        if (root.clipElementId && !isOffscreen(item(root.clipElementId).boundingBox))
        {
            command(RenderCommandType.scissorEnd, BoundingBox.init,
                    hashNumber(rootElement.id, cast(uint) rootElement.children.length + 11).id);
        }
    }
}

void addTextCommands(LayoutElement* textElement, BoundingBox box, short zIndex)
{
    const config = &textElement.textConfig;
    const naturalLineHeight = textElement.preferredDimensions.height;
    const finalLineHeight = config.lineHeight > 0 ? config.lineHeight : naturalLineHeight;
    float y = (finalLineHeight - naturalLineHeight) / 2;
    foreach (lineIndex, line; textElement.wrappedLines)
    {
        if (line.line.length == 0)
        {
            y += finalLineHeight;
            continue;
        }
        float offset = box.width - line.dimensions.width;
        if (config.textAlignment == TextAlignment.left)
        {
            offset = 0;
        }
        else if (config.textAlignment == TextAlignment.center)
        {
            offset /= 2;
        }
        command(RenderCommandType.text, BoundingBox(box.x + offset, box.y + y,
                line.dimensions.width, line.dimensions.height),
                hashNumber(cast(uint) lineIndex, textElement.id).id, zIndex).text = TextData(line.line,
                config.textColor, config.fontId, config.fontSize,
                config.letterSpacing, config.lineHeight);
        y += finalLineHeight;
        if (box.y + y > context.layoutDimensions.height)
        {
            break;
        }
    }
}

/// Borders and the end of the clip region, emitted after the children so they draw on top.
void addClosingCommands(LayoutElement* current, LayoutElement* rootElement)
{
    const box = item(current.id).boundingBox;
    if (isOffscreen(box))
    {
        return;
    }
    const config = &current.config;
    const layout = &config.layout;
    const clipped = config.clip.horizontal || config.clip.vertical;
    const scrollOffset = clipped ? config.clip.childOffset : Vector2.init;
    const border = config.border;
    const childCount = cast(uint) current.children.length;
    if (border.width.any)
    {
        command(RenderCommandType.border, box, hashNumber(current.id, childCount).id).border = BorderData(border.color,
                config.cornerRadius, border.width);
        if (border.width.betweenChildren > 0 && border.color.a > 0)
        {
            const float halfGap = layout.childGap / 2;
            const float halfWidth = border.width.betweenChildren / 2;
            auto borderOffset = Vector2(layout.padding.left - halfGap, layout.padding.top - halfGap);
            const leftToRight = layout.layoutDirection == LayoutDirection.leftToRight;
            foreach (childNumber, childIndex; current.children)
            {
                const child = &context.layoutElements[childIndex];
                if (childNumber > 0)
                {
                    const between = leftToRight ? BoundingBox(box.x + borderOffset.x + scrollOffset.x - halfWidth,
                            box.y + scrollOffset.y, border.width.betweenChildren,
                            current.dimensions.height) : BoundingBox(box.x + scrollOffset.x,
                            box.y + borderOffset.y + scrollOffset.y - halfWidth,
                            current.dimensions.width, border.width.betweenChildren);
                    command(RenderCommandType.rectangle, between, hashNumber(current.id,
                            cast(uint)(childCount + 1 + childNumber)).id).rectangle = RectangleData(
                            border.color);
                }
                borderOffset.along(leftToRight) += child.dimensions.along(
                        leftToRight) + layout.childGap;
            }
        }
    }
    if (clipped)
    {
        command(RenderCommandType.scissorEnd, BoundingBox.init,
                hashNumber(current.id, cast(uint) rootElement.children.length + 11).id);
    }
}
