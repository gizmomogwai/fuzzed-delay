import argparse.api.cli : CLI;
import argparse.config : Config;
import delay.ui.theme : theme;
import delay.ui.typeface : userFont;
import fuzzed.memory : SelectionMemory;
import selector.model : Selector;
import selector.options : Options;
import selector.window : SelectorWindow;
import std.array : array;
import std.exception : enforce;
import std.stdio : stdin, stdout;

mixin CLI!(Options).main!((options) {
    auto selectedTheme = theme(options.theme);
    auto accent = selectedTheme.accentColor(options.accent);
    auto lines = stdin.byLineCopy.array;
    enforce(lines.length != 0, "No input lines");
    auto memory = options.memory ? new SelectionMemory() : null;
    auto selector = new Selector(lines, memory);
    auto window = new SelectorWindow(selector, "fuzzed-delay", selectedTheme, accent, userFont);
    scope (exit)
    {
        window.close();
    }
    selector.filter(options.query);
    window.run();
    if (!selector.chosen)
    {
        return 1;
    }
    if (memory !is null)
    {
        auto match = selector.selectionMatch;
        memory.recordSelection(match.value, match.selectionCount);
    }
    stdout.writeln(selector.selection);
    return 0;
});
