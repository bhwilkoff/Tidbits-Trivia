using System;
using System.Linq;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.LogicalTree;
using Avalonia.Media;
using Avalonia.Media.TextFormatting;

namespace Tidbits.App.Controls;

/// A uniform grid that picks its column count at measure time so that no tile has to
/// break a WORD (WINDOWS-DESIGN §5.11: Link Wall tiles never truncate). It tries
/// MaxColumns, then one fewer, down to 1, and keeps the widest layout in which every
/// tile's longest word fits on one line at the tile's actual font. Rows take the height
/// of their tallest tile, so a tile that wraps to three lines grows its row rather than
/// clipping. The Android Link Wall drops columns the same way (Decision 067).
public sealed class WordFitGrid : Panel
{
    public static readonly StyledProperty<int> MaxColumnsProperty =
        AvaloniaProperty.Register<WordFitGrid, int>(nameof(MaxColumns), 4);

    public int MaxColumns { get => GetValue(MaxColumnsProperty); set => SetValue(MaxColumnsProperty, value); }

    /// The column count the last measure chose (tests read this).
    public int Columns { get; private set; } = 4;

    static WordFitGrid() => AffectsMeasure<WordFitGrid>(MaxColumnsProperty);

    private static double LongestWord(Control tile)
    {
        var tb = tile as TextBlock ?? tile.GetLogicalDescendants().OfType<TextBlock>().FirstOrDefault();
        if (tb?.Text is not { Length: > 0 } text) return 0;
        var typeface = new Typeface(tb.FontFamily, tb.FontStyle, tb.FontWeight, tb.FontStretch);
        double widest = 0;
        foreach (var word in text.Split(new[] { ' ', '\n', '-' }, StringSplitOptions.RemoveEmptyEntries))
        {
            using var layout = new TextLayout(word, typeface, tb.FontSize, null);
            widest = Math.Max(widest, layout.WidthIncludingTrailingWhitespace);
        }
        // Everything between the tile's edge and its text: margin, border, padding.
        double chrome = tile.Margin.Left + tile.Margin.Right;
        if (tile is Avalonia.Controls.Primitives.TemplatedControl tc)
            chrome += tc.Padding.Left + tc.Padding.Right + tc.BorderThickness.Left + tc.BorderThickness.Right;
        return widest + chrome + 2;
    }

    private int ChooseColumns(double width)
    {
        int max = Math.Max(1, MaxColumns);
        if (double.IsInfinity(width) || Children.Count == 0) return max;
        double need = Children.Where(c => c.IsVisible).Select(LongestWord).DefaultIfEmpty(0).Max();
        for (int c = max; c > 1; c--)
            if (width / c >= need) return c;
        return 1;
    }

    protected override Size MeasureOverride(Size available)
    {
        Columns = ChooseColumns(available.Width);
        double cellW = double.IsInfinity(available.Width) ? double.PositiveInfinity : available.Width / Columns;
        double total = 0, rowH = 0, widest = 0;
        int i = 0;
        foreach (var c in Children)
        {
            if (!c.IsVisible) continue;
            c.Measure(new Size(cellW, double.PositiveInfinity));
            rowH = Math.Max(rowH, c.DesiredSize.Height);
            widest = Math.Max(widest, c.DesiredSize.Width);
            if (++i % Columns == 0) { total += rowH; rowH = 0; }
        }
        total += rowH;
        return new Size(double.IsInfinity(available.Width) ? widest * Columns : available.Width, total);
    }

    protected override Size ArrangeOverride(Size final)
    {
        double cellW = final.Width / Columns;
        var visible = Children.Where(c => c.IsVisible).ToList();
        double y = 0;
        for (int r = 0; r * Columns < visible.Count; r++)
        {
            var row = visible.Skip(r * Columns).Take(Columns).ToList();
            double h = row.Max(c => c.DesiredSize.Height);
            for (int k = 0; k < row.Count; k++)
                row[k].Arrange(new Rect(k * cellW, y, cellW, h));
            y += h;
        }
        return final;
    }
}
