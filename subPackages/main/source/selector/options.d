module selector.options;

import argparse : Description, NamedArgument;

struct Options
{
    @(NamedArgument.Description("Initial filter text"))
    string query;
    @(NamedArgument.Description("Color theme: default or zenburn"))
    string theme = "default";
    @(NamedArgument.Description("Accent color. default: neutral, violet, blue, green, amber, orange, coral, rose; "
            ~ "zenburn: yellow, cyan, green, orange, red, magenta, blue"))
    string accent;
    @(NamedArgument.Description(
            "Remember accepted entries and rank by usage (true|false; default: true)"))
    bool memory = true;
}
