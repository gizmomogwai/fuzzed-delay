import argparse.api.cli : CLI;
import argparse.config : Config;
import fuzzed.memory : SelectionMemory;
import selector.model : Selector;
import selector.options : Options;
import selector.window : SelectorWindow;
import std.array : array;
import std.exception : enforce;
import std.file : exists;
import std.path : expandTilde;
import std.stdio : stderr, stdin, stdout;
import ui.theme : theme;

/// A font at ~/.config/picker/font.ttf replaces the built-in Inter.
private string userFont()
{
    auto path = "~/.config/picker/font.ttf".expandTilde;
    return path.exists ? path : null;
}

mixin CLI!(Options).main!((options) {
    auto selectedTheme = theme(options.theme);
    auto accent = selectedTheme.accentColor(options.accent);
    auto lines = stdin.byLineCopy.array;
    enforce(lines.length != 0, "No input lines");
    auto memory = options.memory ? new SelectionMemory() : null;
    auto selector = new Selector(lines, memory);
    auto window = new SelectorWindow(selector, "fuzzed-clayed", selectedTheme, accent, userFont);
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
