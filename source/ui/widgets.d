/// Immediate-mode widgets: call them every frame from the delegate passed to `UiOnMainThread.frame`.
///
/// Hover, clicks and list bounds are those of the previous frame (see `UiOnMainThread`).
module ui.widgets;

import delay : AlignY, BorderWidth, Color, CornerRadius, element, elementData, ElementDeclaration, fixed,
    grow, growBoth, id, LayoutDirection, Padding, percent, pointerOver, Sizing,
    text, TextConfig, WrapMode;
import std.algorithm : clamp, max, min;
import ui.delay : withAlpha;
import ui.ui_on_main_thread : TextStyle, UiOnMainThread;

void label(UiOnMainThread ui, string value, Color color, TextStyle style = TextStyle.body)
{
    TextConfig config;
    config.textColor = color;
    config.fontId = style;
    config.fontSize = cast(ushort) ui.typeface(style).font.baseSize;
    config.wrapMode = WrapMode.none;
    text(value, config);
}

/// A small raised chip showing a key name.
void keyHint(UiOnMainThread ui, string key)
{
    ElementDeclaration hint;
    hint.layout.padding = Padding(6, 6, 2, 2);
    hint.backgroundColor = ui.theme.surfaceRaised;
    hint.cornerRadius = CornerRadius.all(4);
    element(hint, () { label(ui, key, ui.theme.secondary, TextStyle.hint); });
}

/// A row with a muted status text followed by one key hint chip per key.
void statusLine(UiOnMainThread ui, string status, const string[] keys)
{
    ElementDeclaration row;
    row.layout.sizing.width = grow;
    row.layout.childGap = 12;
    row.layout.childAlignment.y = AlignY.center;
    element(row, () {
        label(ui, status, ui.theme.muted, TextStyle.small);
        foreach (key; keys)
        {
            keyHint(ui, key);
        }
    });
}

struct ButtonEvent
{
    bool hovered;
    bool clicked;
}

/// `name` identifies the button between frames, so it must be unique among buttons.
ButtonEvent button(UiOnMainThread ui, string name, string text)
{
    auto buttonId = id(name);
    const hovered = pointerOver(buttonId);
    ElementDeclaration declaration;
    declaration.layout.padding = Padding(14, 14, 7, 7);
    declaration.layout.childAlignment.y = AlignY.center;
    declaration.backgroundColor = hovered ? ui.accent.withAlpha(0x38) : ui.theme.surfaceRaised;
    declaration.cornerRadius = CornerRadius.all(8);
    element(buttonId, declaration, () { label(ui, text, ui.theme.foreground); });
    return ButtonEvent(hovered, hovered && ui.input.leftPressed);
}

/// A single-line text field showing `value`, or `placeholder` when empty, with a caret.
void textInput(UiOnMainThread ui, string value, string placeholder)
{
    ElementDeclaration field;
    field.layout.sizing = Sizing(grow, fixed(40));
    field.layout.padding = Padding(12, 12, 0, 0);
    field.layout.childGap = 1;
    field.layout.childAlignment.y = AlignY.center;
    field.backgroundColor = ui.theme.surface;
    field.cornerRadius = CornerRadius.all(8);
    field.border.color = ui.accent;
    field.border.width = BorderWidth.outside(1);
    // shortcut: a query wider than the field is clipped at the right, caret included; scroll it when that matters.
    field.clip.horizontal = true;
    element(field, () {
        if (value.length != 0)
        {
            label(ui, value, ui.theme.foreground);
        }
        ElementDeclaration caret;
        caret.layout.sizing = Sizing(fixed(2), fixed(ui.typeface(TextStyle.body).lineHeight));
        caret.backgroundColor = ui.accent;
        element(caret);
        if (value.length == 0)
        {
            label(ui, placeholder, ui.theme.muted);
        }
    });
}

/// A thin scrollbar: a spacer above the thumb, both sized as a fraction of the track.
void scrollbar(UiOnMainThread ui, int firstVisible, int visibleRows, int count)
{
    if (count <= visibleRows)
    {
        return;
    }
    const thumb = max(0.04f, cast(float) visibleRows / count);
    ElementDeclaration track;
    track.layout.sizing = Sizing(fixed(6), grow);
    track.layout.layoutDirection = LayoutDirection.topToBottom;
    track.backgroundColor = ui.theme.foreground.withAlpha(20);
    track.cornerRadius = CornerRadius.all(3);
    element(track, () {
        ElementDeclaration spacer;
        spacer.layout.sizing = Sizing(grow, percent(min(cast(float) firstVisible / count, 1 - thumb)));
        element(spacer);
        ElementDeclaration bar;
        bar.layout.sizing = Sizing(grow, percent(thumb));
        bar.backgroundColor = ui.theme.foreground.withAlpha(90);
        bar.cornerRadius = CornerRadius.all(3);
        element(bar);
    });
}

/// A list of equally tall rows of which only the visible ones are declared, with a scrollbar.
///
/// Per frame: `update` before `UiOnMainThread.frame`, then `draw` while declaring the layout.
final class List
{
    int firstVisible;
    /// Rows that fit into the list; `defaultVisibleRows` until the list has been laid out once.
    int visibleRows = defaultVisibleRows;
    private enum defaultVisibleRows = 10;
    private immutable int rowHeight;
    private immutable string listLabel;
    private immutable string rowLabel;
    private float wheelRows = 0;
    private bool revealPending = true;

    /// `name` must be unique among lists; Clay ids derive from it.
    this(string name, int rowHeight = 34)
    {
        this.rowHeight = rowHeight;
        listLabel = name;
        rowLabel = name ~ ".row";
    }

    /// Scrolls to the selected row on the next `update` that knows the list's size.
    void reveal()
    {
        revealPending = true;
    }

    void scrollToTop()
    {
        firstVisible = 0;
    }

    /// Applies the mouse wheel, sizes the list from its previous layout and keeps `selected` in view if asked.
    void update(UiOnMainThread ui, int count, int selected)
    {
        // Trackpads report fractions of a notch; keep the remainder for the next frame.
        wheelRows += ui.input.wheel.y * 3;
        const rows = cast(int) wheelRows;
        firstVisible -= rows;
        wheelRows -= rows;
        // Bounds are from the previous layout; until then the default is used.
        auto list = elementData(id(listLabel));
        if (list.found)
        {
            visibleRows = max(1, cast(int)(list.boundingBox.height / rowHeight));
        }
        if (revealPending && list.found)
        {
            if (selected < firstVisible)
            {
                firstVisible = selected;
            }
            else if (selected >= firstVisible + visibleRows)
            {
                firstVisible = selected - visibleRows + 1;
            }
            revealPending = false;
        }
        firstVisible = clamp(firstVisible, 0, max(0, count - visibleRows));
    }

    /// Declares the rows; `content` declares the cells of one row. Returns the row clicked this frame or -1.
    int draw(UiOnMainThread ui, int count, int selected, scope void delegate(int row) content)
    {
        int clicked = -1;
        ElementDeclaration list;
        list.layout.sizing = growBoth();
        list.layout.childGap = 4;
        element(id(listLabel), list, () {
            ElementDeclaration rows;
            rows.layout.sizing = growBoth();
            rows.layout.layoutDirection = LayoutDirection.topToBottom;
            element(rows, () {
                foreach (index; firstVisible .. min(count, firstVisible + visibleRows))
                {
                    if (row(ui, index, selected, content))
                    {
                        clicked = index;
                    }
                }
            });
            scrollbar(ui, firstVisible, visibleRows, count);
        });
        return clicked;
    }

    private bool row(UiOnMainThread ui, int index, int selected, scope void delegate(int row) content)
    {
        auto rowId = id(rowLabel, index);
        // Hover data is from the previous layout, which drew the same rows unless the list moved.
        const hovered = pointerOver(rowId);
        ElementDeclaration declaration;
        declaration.layout.sizing = Sizing(grow, fixed(rowHeight));
        declaration.layout.padding = Padding(10, 10, 0, 0);
        declaration.layout.childAlignment.y = AlignY.center;
        declaration.cornerRadius = CornerRadius.all(8);
        // shortcut: long rows are clipped without an ellipsis; add one if paths get cut off often.
        declaration.clip.horizontal = true;
        if (index == selected)
        {
            declaration.backgroundColor = ui.accent.withAlpha(0x38);
        }
        else if (hovered)
        {
            declaration.backgroundColor = ui.theme.surface;
        }
        element(rowId, declaration, () { content(index); });
        return hovered && ui.input.leftPressed;
    }
}
