module ui.graphemes;

import std.typecons : Tuple;
import std.uni : graphemeStride;

/// Byte range of one grapheme: `from` is its first byte, `to` is one past its last byte (the next grapheme's `from`).
alias GraphemeSpan = Tuple!(size_t, "from", size_t, "to");

string withoutLastGrapheme(string text)
{
    size_t last;
    foreach (span; text.byGrapheme)
    {
        last = span.from;
    }
    return text[0 .. last];
}

/// Lazily yields the byte span of every grapheme in `text`.
auto byGrapheme(string text)
{
    static struct Spans
    {
        string text;
        size_t offset;

        bool empty() const
        {
            return offset >= text.length;
        }

        GraphemeSpan front() const
        {
            return GraphemeSpan(offset, offset + graphemeStride(text, offset));
        }

        void popFront()
        {
            offset = front.to;
        }
    }

    return Spans(text);
}
