module selector.model;

import fuzzed.algorithm : Match;
import fuzzed.memory : SelectionMemory;
import fuzzed.model : Model;
import std.algorithm : max, min;
import std.range : empty;
import std.typecons : Tuple;
import std.uni : graphemeStride;

enum Navigation
{
    up,
    down,
    pageUp,
    pageDown,
    first,
    last,
}

/// UI-independent selector state: the filtered list, the highlighted row and the outcome.
final class Selector
{
    private Model model;
    private Match selectionMatch_;
    private int highlighted_;
    private int pageSize_ = 10;
    string selection;
    bool chosen;
    bool closed;

    this(string[] lines, SelectionMemory memory = null)
    {
        model = new Model(memory);
        model.setData(lines);
    }

    const(Match) selectionMatch() const
    {
        return selectionMatch_;
    }

    string query() const
    {
        return model.pattern;
    }

    int highlighted() const
    {
        return highlighted_;
    }

    int count() const
    {
        return cast(int) model.matches.length;
    }

    int totalCount() const
    {
        return cast(int) model.all.length;
    }

    string row(int index) const
    {
        return model.matches[index].value;
    }

    /// Grapheme positions of the row that match the query.
    const(ulong)[] matchedPositions(int index) const
    {
        return model.matches[index].positions;
    }

    void pageSize(int rows)
    {
        pageSize_ = max(1, rows);
    }

    void filter(string newQuery)
    {
        model.update(newQuery);
        highlighted_ = 0;
    }

    /// Appends typed text to the query.
    void type(string text)
    {
        filter(query ~ text);
    }

    /// Removes the last grapheme of the query.
    void backspace()
    {
        size_t offset;
        size_t last;
        while (offset < query.length)
        {
            last = offset;
            offset += graphemeStride(query, offset);
        }
        filter(query[0 .. last]);
    }

    void navigate(Navigation direction)
    {
        if (count == 0)
        {
            return;
        }
        final switch (direction)
        {
        case Navigation.down:
            highlighted_ = min(count - 1, highlighted_ + 1);
            break;
        case Navigation.up:
            highlighted_ = max(0, highlighted_ - 1);
            break;
        case Navigation.pageDown:
            highlighted_ = min(count - 1, highlighted_ + pageSize_);
            break;
        case Navigation.pageUp:
            highlighted_ = max(0, highlighted_ - pageSize_);
            break;
        case Navigation.first:
            highlighted_ = 0;
            break;
        case Navigation.last:
            highlighted_ = count - 1;
            break;
        }
    }

    void highlight(int index)
    {
        if (index >= 0 && index < count)
        {
            highlighted_ = index;
        }
    }

    void accept()
    {
        if (highlighted_ < 0 || highlighted_ >= count)
        {
            return;
        }
        selectionMatch_ = model.matches[highlighted_];
        selection = selectionMatch_.value;
        chosen = true;
        closed = true;
    }

    /// Clears a non-empty query first; otherwise closes without a selection.
    void cancel()
    {
        if (!query.empty)
        {
            filter("");
            return;
        }
        closed = true;
    }
}

/// A run of text that is either all matched or all unmatched.
struct Segment
{
    string text;
    bool matched;
}

/// Byte range of one grapheme: `from` is its first byte, `to` is one past its last byte (the next grapheme's `from`).
alias GraphemeSpan = Tuple!(size_t, "from", size_t, "to");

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

@("byGrapheme yields byte spans where to is the next from")
unittest
{
    import std.array : array;
    import unit_threaded.assertions : shouldBeTrue, shouldEqual;

    "ae\u0308\u00e9z".byGrapheme.array.shouldEqual([
        GraphemeSpan(0, 1), GraphemeSpan(1, 4), GraphemeSpan(4, 6),
        GraphemeSpan(6, 7)
    ]);
    "".byGrapheme.empty.shouldBeTrue;
}

/// Split `text` into matched or unmatched Segments of full graphemes.
/// The segments are slices of `text`.
Segment[] segments(string text, const(ulong)[] matches)
{
    Segment[] result;
    size_t position;
    size_t matchIndex;
    size_t runStart;
    foreach (span; text.byGrapheme)
    {
        const matched = matchIndex < matches.length && matches[matchIndex] == position;
        if (matched)
        {
            ++matchIndex;
        }
        // extend last segment because we have a stride of matches/non-matches
        if (!result.empty && result[$ - 1].matched == matched)
        {
            result[$ - 1].text = text[runStart .. span.to];
        }
        else
        {
            runStart = span.from;
            result ~= Segment(text[runStart .. span.to], matched);
        }
        ++position;
    }
    return result;
}

@("segments split a row into matched and unmatched runs")
unittest
{
    import unit_threaded.assertions : shouldEqual;

    segments("abcde", [1, 2, 4]).shouldEqual([
        Segment("a", false), Segment("bc", true), Segment("d", false),
        Segment("e", true)
    ]);
    segments("", []).length.shouldEqual(0);
}
