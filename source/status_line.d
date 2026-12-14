module status_line;

import delay : AlignY, element, ElementDeclaration, grow;
import delay.ui.ui_on_main_thread : TextStyle, UiOnMainThread;
import delay.ui.widgets : keyHint, label;
import std.format : format;

void statusLine(UiOnMainThread window, size_t current, size_t total, const string[] keys)
{
    ElementDeclaration row;
    row.layout.sizing.width = grow;
    row.layout.childGap = 12;
    row.layout.childAlignment.y = AlignY.center;
    element(row, () {
        ElementDeclaration count;
        count.layout.sizing.width = grow;
        element(count, () {
            window.label(format!("%d / %d")(current, total), window.theme.muted, TextStyle.small);
        });
        foreach (key; keys)
        {
            window.keyHint(key);
        }
    });
}
