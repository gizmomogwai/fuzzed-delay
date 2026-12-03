module bookmark;

import bookmark_prompt : Placeholder, prompt;
import std.algorithm : map;
import std.array : appender, array, split;
import std.regex : ctRegex, matchAll;
import std.stdio : stderr, stdin, stdout;
import std.string : indexOf, strip;
import std.uri : encodeComponent;
import ui.theme : theme;
import ui.typeface : userFont;
import ui.ui_on_main_thread : UiOnMainThread;

int main()
{
    const address = stdin.readln();
    if (address.length == 0)
    {
        return 1;
    }

    Placeholder[] placeholders;
    bool[string] names;
    foreach (match; address.matchAll(ctRegex!`\{([^{}\r\n]+)\}`))
    {
        const content = match[1];
        const separator = content.indexOf('|');
        const name = (separator < 0 ? content : content[0 .. separator]).strip;
        if (name.length == 0 || name in names)
        {
            stderr.writefln("fuzzed-bookmark: empty or repeated placeholder name: %s", match.hit);
            return 2;
        }
        names[name] = true;

        string[] choices;
        if (separator >= 0)
        {
            choices = content[separator + 1 .. $].split(',').map!(choice => choice.strip).array;
            foreach (choice; choices)
            {
                if (choice.length == 0)
                {
                    stderr.writefln("fuzzed-bookmark: empty choice in %s", match.hit);
                    return 2;
                }
            }
        }
        const start = match.pre.length;
        placeholders ~= Placeholder(name, choices, start, start + match.hit.length);
    }
    if (placeholders.length == 0)
    {
        stdout.write(address);
        return 0;
    }

    auto selectedTheme = theme("default");
    auto window = new UiOnMainThread("fuzzed-bookmark", 760, 360, selectedTheme,
            selectedTheme.accentColor(""), userFont);
    scope (exit)
    {
        window.close();
    }

    auto resolved = appender!string;
    size_t cursor;
    foreach (index, placeholder; placeholders)
    {
        auto answer = window.prompt(placeholder, index, placeholders.length);
        if (answer.isNull)
        {
            return 1;
        }
        resolved.put(address[cursor .. placeholder.start]);
        resolved.put(answer.get.encodeComponent);
        cursor = placeholder.end;
    }
    resolved.put(address[cursor .. $]);
    stdout.write(resolved.data);
    return 0;
}
