module selector.options;

import argparse : Description, NamedArgument;
import theme_arguments : ThemeArguments;

struct Options
{
    @(NamedArgument.Description("Initial filter text"))
    string query;
    mixin ThemeArguments;
    @(NamedArgument.Description("Remember accepted entries and rank by usage"))
    bool memory = true;
}
