module theme_arguments;

mixin template ThemeArguments()
{
    import argparse : Description, NamedArgument;

    @(NamedArgument.Description("Color theme: default or zenburn"))
    string theme = "default";
    @(NamedArgument.Description("Accent color. default: neutral, violet, blue, green, amber, orange, coral, rose; "
            ~ "zenburn: yellow, cyan, green, orange, red, magenta, blue"))
    string accent;
}
