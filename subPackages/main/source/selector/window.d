module selector.window;

import delay : AlignY, Color, ElementDeclaration, element, grow;
import native : KEY_BACKSPACE, KEY_DOWN, KEY_ENTER, KEY_ESCAPE, KEY_KP_ENTER,
    KEY_N, KEY_P, KEY_PAGE_DOWN, KEY_PAGE_UP, KEY_UP;
import selector.model : Navigation, Selector, segments;
import std.format : format;
import ui.theme : Theme;
import ui.ui_on_main_thread : TextStyle, UiOnMainThread;
import ui.widgets : keyHint, label, List, textInput;

/// Runs the selector in a toolkit window until a line is chosen or the window is closed.
final class SelectorWindow
{
    private static immutable int[] repeatingKeys = [
        KEY_BACKSPACE, KEY_DOWN, KEY_UP, KEY_PAGE_DOWN, KEY_PAGE_UP, KEY_N, KEY_P
    ];

    private Selector selector;
    private UiOnMainThread ui;
    private List results;

    /// `fontPath` replaces the embedded Inter font when it is not null.
    this(Selector selector, string title, Theme theme, Color accent, string fontPath = null)
    {
        this.selector = selector;
        ui = new UiOnMainThread(title, 760, 560, theme, accent, fontPath);
        results = new List("list");
    }

    void close()
    {
        ui.close;
    }

    void run()
    {
        while (isRunning())
        {
            ui.pollInput(repeatingKeys);
            handleInput();
            results.update(ui, selector.count, selector.highlighted);
            selector.pageSize = results.visibleRows - 1;
            ui.frame(() { searchField(); statusLine(); resultList(); });
        }
    }

    /// Ends when the selector accepted or cancelled, or the user closed the window.
    private bool isRunning()
    {
        return !selector.closed && ui.isWindowOpen;
    }

    private void handleInput()
    {
        void navigate(Navigation direction)
        {
            selector.navigate(direction);
            results.reveal();
        }

        void edited()
        {
            results.scrollToTop();
            results.reveal();
        }

        if (ui.input.typed.length != 0)
        {
            selector.type(ui.input.typed);
            edited();
        }
        foreach (key; ui.input.keys)
        {
            switch (key)
            {
            case KEY_BACKSPACE:
                selector.backspace();
                edited();
                break;
            case KEY_DOWN:
                navigate(Navigation.down);
                break;
            case KEY_UP:
                navigate(Navigation.up);
                break;
            case KEY_PAGE_DOWN:
                navigate(Navigation.pageDown);
                break;
            case KEY_PAGE_UP:
                navigate(Navigation.pageUp);
                break;
            case KEY_ENTER:
            case KEY_KP_ENTER:
                selector.accept;
                break;
            case KEY_ESCAPE:
                selector.cancel;
                edited;
                break;
            default:
                break;
            }
        }
    }

    private void searchField()
    {
        textInput(ui, selector.query, "Type to filter...");
    }

    private void statusLine()
    {
        ElementDeclaration row;
        row.layout.sizing.width = grow;
        row.layout.childGap = 12;
        row.layout.childAlignment.y = AlignY.center;
        const statusText = format("%d / %d", selector.count, selector.totalCount);
        element(row, () {
            label(ui, statusText, ui.theme.muted, TextStyle.small);
            foreach (key; ["↑ ↓", "Enter", "Esc"])
            {
                keyHint(ui, key);
            }
        });
    }

    private void resultList()
    {
        if (selector.count == 0)
        {
            label(ui, "No matches", ui.theme.muted);
            return;
        }
        const clicked = results.draw(ui, selector.count, selector.highlighted, (index) {
            foreach (segment; segments(selector.row(index), selector.matchedPositions(index)))
            {
                label(ui, segment.text, segment.matched ? ui.accent : ui.theme.foreground);
            }
        });
        if (clicked >= 0)
        {
            selector.highlight(clicked);
            selector.accept;
        }
    }
}
