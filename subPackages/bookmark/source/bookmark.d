module bookmark;

import argparse.api.cli : CLI;
import bookmark_prompt : Placeholder, prompt;
import delay.ui.theme : theme;
import delay.ui.typeface : userFont;
import delay.ui.ui_on_main_thread : UiOnMainThread;
import std.algorithm : cache, canFind, findSplit, map, until;
import std.array : appender, array, empty, split;
import std.exception : enforce;
import std.range : enumerate, zip;
import std.regex : Captures, ctRegex, matchAll;
import std.stdio : stderr, stdin, stdout;
import std.string : strip;
import std.uri : encodeComponent;
import theme_arguments : ThemeArguments;

struct Options
{
    mixin ThemeArguments;
}

Placeholder toPlaceholder(Captures!string match)
{
    const parts = match[1].findSplit(":");
    const name = parts[0].strip;
    auto choices = parts[2].empty ? [] : parts[2].split(',').map!strip.array;
    enforce(name.length != 0, "empty placeholder name in " ~ match.hit);
    enforce(!choices.canFind(""), "empty choice in " ~ match.hit);
    return Placeholder(name, choices, match.pre.length, match.pre.length + match.hit.length);
}

mixin CLI!(Options).main!((options) {
    const address = stdin.readln();
    if (address.length == 0)
    {
        return 1;
    }

    Placeholder[] placeholders = address.matchAll(ctRegex!`\{(.+?)\}`).map!toPlaceholder.array;
    if (placeholders.length == 0)
    {
        stdout.write(address);
        return 0;
    }

    auto selectedTheme = theme(options.theme);
    auto window = new UiOnMainThread("fuzzed-bookmark", 760, 360,
        selectedTheme, selectedTheme.accentColor(options.accent), userFont);
    scope (exit)
    {
        window.close();
    }

    // Lazy, so prompting stops at the first cancelled answer.
    auto answers = placeholders.enumerate
        .map!(pair => window.prompt(pair.value, pair.index, placeholders.length))
        .cache
        .until!(answer => answer.isNull)
        .map!(answer => answer.get.encodeComponent)
        .array;
    if (answers.length != placeholders.length)
    {
        return 1;
    }

    auto resolved = appender!string;
    size_t cursor;
    foreach (placeholder, answer; zip(placeholders, answers))
    {
        resolved.put(address[cursor .. placeholder.start]);
        resolved.put(answer);
        cursor = placeholder.end;
    }
    resolved.put(address[cursor .. $]);
    stdout.write(resolved.data);
    return 0;
});
