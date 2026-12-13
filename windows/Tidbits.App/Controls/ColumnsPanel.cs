using System;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Tidbits.App.Services;

namespace Tidbits.App.Controls;

/// One column narrow, two columns wide, decided at MEASURE time (WINDOWS-DESIGN §5.10;
/// the Android `ColumnsLayout` and the web `.cols` container query). Children are written
/// in their single-column (reading) order; `ColumnsPanel.Column="1"` sends a child to the
/// right-hand column when there is room. Nothing is rebuilt when the window crosses the
/// threshold: the same controls move, so a game in progress, a focused text box or a
/// half-typed answer survives a snap or a resize (the Decision 062 lesson).
///
/// The threshold is in text-scaled units, like the web's 45rem: at 200% Text size a window
/// needs twice the width before it splits, so large text never gets two cramped columns.
public sealed class ColumnsPanel : Panel
{
    public static readonly AttachedProperty<int> ColumnProperty =
        AvaloniaProperty.RegisterAttached<ColumnsPanel, Control, int>("Column");

    public static int GetColumn(Control c) => c.GetValue(ColumnProperty);
    public static void SetColumn(Control c, int v) => c.SetValue(ColumnProperty, v);

    /// Width (at 100% text) at and above which the panel splits.
    public static readonly StyledProperty<double> SplitWidthProperty =
        AvaloniaProperty.Register<ColumnsPanel, double>(nameof(SplitWidth), 720);

    public static readonly StyledProperty<double> ColumnGapProperty =
        AvaloniaProperty.Register<ColumnsPanel, double>(nameof(ColumnGap), 28);

    public static readonly StyledProperty<double> SpacingProperty =
        AvaloniaProperty.Register<ColumnsPanel, double>(nameof(Spacing), 16);

    /// Share of the width the LEFT column takes when split (0.5 = even).
    public static readonly StyledProperty<double> LeftShareProperty =
        AvaloniaProperty.Register<ColumnsPanel, double>(nameof(LeftShare), 0.5);

    public double SplitWidth { get => GetValue(SplitWidthProperty); set => SetValue(SplitWidthProperty, value); }
    public double ColumnGap { get => GetValue(ColumnGapProperty); set => SetValue(ColumnGapProperty, value); }
    public double Spacing { get => GetValue(SpacingProperty); set => SetValue(SpacingProperty, value); }
    public double LeftShare { get => GetValue(LeftShareProperty); set => SetValue(LeftShareProperty, value); }

    /// True after the last measure decided on two columns (tests read this).
    public bool IsSplit { get; private set; }

    static ColumnsPanel()
    {
        AffectsMeasure<ColumnsPanel>(SplitWidthProperty, ColumnGapProperty, SpacingProperty, LeftShareProperty);
        AffectsParentMeasure<ColumnsPanel>(ColumnProperty);
    }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        TextScale.Changed += InvalidateMeasure;
    }

    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e)
    {
        TextScale.Changed -= InvalidateMeasure;
        base.OnDetachedFromVisualTree(e);
    }

    private bool Splits(double width) =>
        !double.IsInfinity(width) && width >= SplitWidth * TextScale.Factor && HasRightChild();

    private bool HasRightChild()
    {
        foreach (var c in Children) if (c.IsVisible && GetColumn(c) == 1) return true;
        return false;
    }

    private (double left, double right) Widths(double width)
    {
        var usable = Math.Max(0, width - ColumnGap);
        var left = Math.Round(usable * Math.Clamp(LeftShare, 0.2, 0.8));
        return (left, usable - left);
    }

    protected override Size MeasureOverride(Size available)
    {
        IsSplit = Splits(available.Width);
        if (!IsSplit)
        {
            double h = 0, w = 0; int n = 0;
            foreach (var c in Children)
            {
                if (!c.IsVisible) continue;
                c.Measure(new Size(available.Width, double.PositiveInfinity));
                h += c.DesiredSize.Height + (n++ > 0 ? Spacing : 0);
                w = Math.Max(w, c.DesiredSize.Width);
            }
            return new Size(double.IsInfinity(available.Width) ? w : available.Width, h);
        }

        var (lw, rw) = Widths(available.Width);
        double lh = 0, rh = 0; int ln = 0, rn = 0;
        foreach (var c in Children)
        {
            if (!c.IsVisible) continue;
            bool right = GetColumn(c) == 1;
            c.Measure(new Size(right ? rw : lw, double.PositiveInfinity));
            if (right) rh += c.DesiredSize.Height + (rn++ > 0 ? Spacing : 0);
            else lh += c.DesiredSize.Height + (ln++ > 0 ? Spacing : 0);
        }
        return new Size(available.Width, Math.Max(lh, rh));
    }

    protected override Size ArrangeOverride(Size final)
    {
        if (!IsSplit)
        {
            double y = 0; int n = 0;
            foreach (var c in Children)
            {
                if (!c.IsVisible) continue;
                if (n++ > 0) y += Spacing;
                c.Arrange(new Rect(0, y, final.Width, c.DesiredSize.Height));
                y += c.DesiredSize.Height;
            }
            return final;
        }

        var (lw, rw) = Widths(final.Width);
        double ly = 0, ry = 0; int ln = 0, rn = 0;
        foreach (var c in Children)
        {
            if (!c.IsVisible) continue;
            if (GetColumn(c) == 1)
            {
                if (rn++ > 0) ry += Spacing;
                c.Arrange(new Rect(lw + ColumnGap, ry, rw, c.DesiredSize.Height));
                ry += c.DesiredSize.Height;
            }
            else
            {
                if (ln++ > 0) ly += Spacing;
                c.Arrange(new Rect(0, ly, lw, c.DesiredSize.Height));
                ly += c.DesiredSize.Height;
            }
        }
        return final;
    }
}
