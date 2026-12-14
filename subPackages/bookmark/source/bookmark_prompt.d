module bookmark_prompt;

import delay;
import delay.native : KEY_BACKSPACE, KEY_DOWN, KEY_ENTER, KEY_ESCAPE, KEY_KP_ENTER, KEY_UP;
import delay.ui.graphemes : withoutLastGrapheme;
import delay.ui.ui_on_main_thread : UiOnMainThread;
import delay.ui.widgets : label, List, textInput;
import status_line : statusLine;
import std.algorithm : canFind, clamp;
import std.format : format;
import std.typecons : Nullable, nullable;
import std.uri : encodeComponent;

struct Placeholder
{
    string name;
    string[] choices;
    size_t start;
    size_t end;
}

Nullable!string prompt(UiOnMainThread window, Placeholder placeholder, size_t index, size_t total,
    string addressPrefix, string addressSuffix)
{
    const count = cast(int) placeholder.choices.length;
    auto choices = new List(format!("bookmark.choices.%d")(index));
    const action = format!("Replace {%s}")(placeholder.name);
    const prefix = format!("%d/%d %s -> ")(index + 1, total, action);
    const hint = action ~ " with ...";
    const keys = count == 0 ? ["Enter", "Esc"] : ["↑ ↓", "Enter", "Esc"];
    string value;
    int highlighted;
    string currentReplacement()
    {
        return count == 0 ? value : placeholder.choices[highlighted];
    }

    while (window.isWindowOpen)
    {
        window.pollInput([KEY_BACKSPACE, KEY_UP, KEY_DOWN]);
        if (window.input.keys.canFind(KEY_ESCAPE))
        {
            if (count == 0 && value.length != 0)
            {
                value = null;
            }
            else
            {
                return typeof(return).init;
            }
        }
        if (count == 0)
        {
            value ~= window.input.typed;
        }
        foreach (key; window.input.keys)
        {
            switch (key)
            {
            case KEY_ENTER:
            case KEY_KP_ENTER:
                return nullable(currentReplacement());
            case KEY_BACKSPACE:
                if (count == 0)
                {
                    value = value.withoutLastGrapheme;
                }
                break;
            case KEY_UP:
            case KEY_DOWN:
                if (count != 0)
                {
                    highlighted = clamp(highlighted + (key == KEY_UP ? -1 : 1), 0, count - 1);
                    choices.reveal();
                }
                break;
            default:
                break;
            }
        }

        int clicked = -1;
        if (count != 0)
        {
            choices.update(window, count, highlighted);
        }
        window.frame(() {
            const replacement = currentReplacement();
            window.statusLine(prefix ~ (replacement.length == 0 ? "..." : replacement), keys);
            if (count == 0)
            {
                textInput(window, value, hint);
                ElementDeclaration spacer;
                spacer.layout.sizing.height = grow;
                element(spacer);
            }
            else
            {
                clicked = choices.draw(window, count, highlighted, (row) {
                    label(window, placeholder.choices[row], window.theme.foreground);
                });
            }
            window.label(addressPrefix ~ replacement.encodeComponent ~ addressSuffix, window.theme.muted);
        });
        if (clicked >= 0)
        {
            return nullable(placeholder.choices[clicked]);
        }
    }
    return typeof(return).init;
}
