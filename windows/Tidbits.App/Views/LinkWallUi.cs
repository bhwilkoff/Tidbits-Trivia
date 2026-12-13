using System;
using System.Collections.Generic;
using System.Linq;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Controls.Shapes;
using Avalonia.Layout;
using Avalonia.Media;
using FluentAvalonia.UI.Controls;
using Tidbits.App.Services;
using Tidbits.Core.Models;

namespace Tidbits.App.Views;

/// The Club Link Wall's pure rendering (docs/CLUB-FEATURES-BUILD.md "Feature 6") —
/// a NYT-Connections-style second daily. Static builders so the board / solved-row /
/// result states render deterministically from injected state in a headless test
/// (mirrors ExpeditionsUi/MarathonUi); `LinkWallDialog` wires these to a live
/// `RecordsStore` + the FAContentDialog shell, rebuilding `dialog.Content` on every
/// tap the same way `ExpeditionsDialog` does.
public static class LinkWallUi
{
    // Yellow -> green -> blue -> grape, the Connections convention (difficulty
    // 1 easiest .. 4 hardest), as token keys (App.axaml) so the palette lives in one place.
    public static string FillFor(int difficulty) => difficulty switch
    {
        1 => Tok.Yellow,
        2 => Tok.Mint,
        3 => Tok.Blue,
        _ => Tok.Grape,
    };

    private static string EmojiFor(int difficulty) => difficulty switch
    {
        1 => "🟨",
        2 => "🟩",
        3 => "🟦",
        _ => "🟪",
    };

    // MARK: - Board

    /// The live 4x4 board: mistakes row, any already-solved groups (collapsed,
    /// colored), the remaining tile grid, an optional "one away" pill, and the
    /// Deselect-All/Shuffle/Submit action row. `onToggleTile`/`onSubmit`/etc. all
    /// trigger a full rebuild in the caller (mirrors ExpeditionsDialog's
    /// re-render-the-whole-subtree idiom).
    public static Control BuildBoard(
        LinkWallPuzzle puzzle,
        LinkWallResult result,
        IReadOnlyList<string> remainingTiles,
        IReadOnlyList<LinkWallGroup> solvedGroups,
        IReadOnlyList<string> selected,
        string? oneAwayMessage,
        Action<string> onToggleTile,
        Action onDeselectAll,
        Action onShuffle,
        Action onSubmit)
    {
        var root = new StackPanel { Spacing = 14, MinWidth = 300, MaxWidth = 520 };

        root.Children.Add(new TextBlock
        {
            Text = "Find the four groups of four.", Classes = { "caption" },
        });
        root.Children.Add(BuildMistakesRow(result.Mistakes));

        foreach (var g in solvedGroups) root.Children.Add(BuildSolvedRow(g));

        root.Children.Add(BuildTileGrid(remainingTiles, selected, onToggleTile));

        if (!string.IsNullOrEmpty(oneAwayMessage))
        {
            root.Children.Add(new Border
            {
                CornerRadius = new Avalonia.CornerRadius(999),
                Padding = new Avalonia.Thickness(14, 8), HorizontalAlignment = HorizontalAlignment.Center,
                Child = new TextBlock { Text = oneAwayMessage, Classes = { "body-strong" }, TextWrapping = TextWrapping.Wrap }.Fg(Tok.InkFixed),
            }.Back(Tok.Yellow));
        }

        root.Children.Add(BuildActionRow(selected.Count, onDeselectAll, onShuffle, onSubmit));
        return new ScrollViewer { Content = root, MaxHeight = 560 };
    }

    private static Control BuildMistakesRow(int mistakes)
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10 };
        Avalonia.Automation.AutomationProperties.SetName(row, $"{4 - mistakes} of 4 mistakes left");
        row.Children.Add(new TextBlock { Text = "MISTAKES", Classes = { "caption" }, VerticalAlignment = VerticalAlignment.Center });
        var dots = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
        for (int i = 0; i < 4; i++)
        {
            var dot = new Ellipse { Width = 12, Height = 12, StrokeThickness = 1.5 }.Stroke(Tok.Ink);
            if (i < 4 - mistakes) dot.Fill(Tok.Ink);
            dots.Children.Add(dot);
        }
        row.Children.Add(dots);
        return row;
    }

    /// A solved (or revealed) group: its pop fill, with text chosen by contrast — ink on
    /// yellow and mint, white on blue and grape (ink on blue was 3.4:1, D4).
    private static Control GroupCard(LinkWallGroup g, string detail)
    {
        var fill = FillFor(g.Difficulty);
        var on = Tok.OnPop(fill);
        var stack = new StackPanel { Spacing = 3 };
        stack.Children.Add(new TextBlock { Text = g.Label.ToUpperInvariant(), Classes = { "body-strong" }, TextWrapping = TextWrapping.Wrap }.Fg(on));
        stack.Children.Add(new TextBlock
        {
            Text = detail, [Services.TextScale.BaseSizeProperty] = 12d,
            TextWrapping = Avalonia.Media.TextWrapping.Wrap,
        }.Fg(on));
        return new Border
        {
            CornerRadius = new Avalonia.CornerRadius(14),
            BorderThickness = new Avalonia.Thickness(2.5),
            Padding = new Avalonia.Thickness(14), Child = stack,
        }.Back(fill).Edge(Tok.Border);
    }

    private static Control BuildSolvedRow(LinkWallGroup g) => GroupCard(g, string.Join(" · ", g.Members));

    private static Control BuildTileGrid(IReadOnlyList<string> tiles, IReadOnlyList<string> selected, Action<string> onToggle)
    {
        // WordFitGrid, not a fixed 4-column UniformGrid: a tile wraps between WHOLE words,
        // and the board drops to three or two columns when its longest word would not fit
        // (large text, a narrow dialog) instead of breaking "Independence" mid-letter.
        var grid = new Tidbits.App.Controls.WordFitGrid { MaxColumns = 4 };
        foreach (var tile in tiles)
        {
            var t = tile;
            bool isSelected = selected.Contains(t);
            var label = new TextBlock
            {
                Text = t, Classes = { "body-strong" }, TextWrapping = Avalonia.Media.TextWrapping.Wrap,
                TextAlignment = Avalonia.Media.TextAlignment.Center,
            }.Fg(isSelected ? Tok.OnInk : Tok.Ink);
            var btn = new Button
            {
                Content = label,
                BorderThickness = new Avalonia.Thickness(2),
                CornerRadius = new Avalonia.CornerRadius(10),
                Margin = new Avalonia.Thickness(4), Padding = new Avalonia.Thickness(6),
                MinHeight = 74, HorizontalAlignment = HorizontalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Center, VerticalContentAlignment = VerticalAlignment.Center,
            }.Back(isSelected ? Tok.Ink : Tok.BgDeep).Edge(Tok.Border);
            Avalonia.Automation.AutomationProperties.SetName(btn, isSelected ? $"{t}, selected" : t);
            btn.Click += (_, _) => onToggle(t);
            grid.Children.Add(btn);
        }
        return grid;
    }

    private static Control BuildActionRow(int selectedCount, Action onDeselectAll, Action onShuffle, Action onSubmit)
    {
        var row = new WrapPanel { ItemSpacing = 10, LineSpacing = 8 };

        var deselect = new Button { Content = "Deselect All", Classes = { "compact" }, IsEnabled = selectedCount > 0 };
        deselect.Click += (_, _) => onDeselectAll();
        row.Children.Add(deselect);

        var shuffle = new Button { Content = new FASymbolIcon { Symbol = FASymbol.Shuffle, [Services.TextScale.BaseSizeProperty] = 14d }, Classes = { "compact" } };
        Avalonia.Automation.AutomationProperties.SetName(shuffle, "Shuffle the tiles");
        ToolTip.SetTip(shuffle, "Shuffle the tiles");
        shuffle.Click += (_, _) => onShuffle();
        row.Children.Add(shuffle);

        var submit = new Button
        {
            Content = "Submit", Classes = { "accent", "compact" }, IsEnabled = selectedCount == 4,
            HorizontalAlignment = HorizontalAlignment.Right,
        };
        submit.Click += (_, _) => onSubmit();
        row.Children.Add(submit);

        return row;
    }

    /// The "one away" hint: an unsolved group where exactly 3 of the 4 selected
    /// tiles belong to it — the guess was close, not just wrong. Extracted as a
    /// pure helper (used by `LinkWallDialog.Submit`) so it's unit-testable without
    /// driving the live FAContentDialog.
    public static LinkWallGroup? ClosestUnsolvedGroup(
        IReadOnlyList<LinkWallGroup> groups, IReadOnlyList<string> solvedLabels, IReadOnlyList<string> selected) =>
        groups.FirstOrDefault(g =>
            !solvedLabels.Contains(g.Label) &&
            selected.Count(t => g.Members.Contains(t)) == 3);

    // MARK: - Unavailable (the corpus couldn't fill 4 non-colliding groups)

    public static Control BuildUnavailable() => new StackPanel
    {
        Spacing = 8, MinWidth = 300, MaxWidth = 440,
        Children =
        {
            new TextBlock { Text = "Link Wall isn't ready", Classes = { "section-header" } },
            new TextBlock
            {
                Text = "Couldn't build today's board. Try again tomorrow.",
                Classes = { "body", "soft" }, TextWrapping = Avalonia.Media.TextWrapping.Wrap,
            },
        },
    };

    // MARK: - Result (win or loss — reveal + shareable colored-square grid)

    /// The just-finished day's outcome — a header, the share grid (if any guesses
    /// were made), every group revealed with its cited "why", and a Share (clipboard)
    /// + Done row.
    public static Control BuildResult(LinkWallPuzzle puzzle, LinkWallResult result, Action onShare, Action onDone)
    {
        var root = new StackPanel { Spacing = 18, MinWidth = 300, MaxWidth = 520 };

        var headerColor = result.Won ? Tok.MintText : Tok.CoralText;
        var headerText = result.Won
            ? $"{result.Mistakes} mistake{(result.Mistakes == 1 ? "" : "s")} — nice work."
            : "Here's today's four groups. New wall tomorrow.";
        root.Children.Add(new Border
        {
            Classes = { "card" },
            Child = new StackPanel
            {
                Spacing = 4, HorizontalAlignment = HorizontalAlignment.Center,
                Children =
                {
                    new FASymbolIcon { Symbol = result.Won ? FASymbol.Checkmark : FASymbol.Dismiss, FontSize = 32, HorizontalAlignment = HorizontalAlignment.Center }.Fg(headerColor),
                    new TextBlock { Text = result.Won ? "SOLVED" : "NEXT TIME", Classes = { "section-header" }, HorizontalAlignment = HorizontalAlignment.Center },
                    new TextBlock { Text = headerText, Classes = { "caption" }, TextAlignment = Avalonia.Media.TextAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center, TextWrapping = Avalonia.Media.TextWrapping.Wrap },
                },
            },
        });

        if (result.GuessHistory.Count > 0) root.Children.Add(BuildShareGrid(result));

        var reveal = new StackPanel { Spacing = 10 };
        foreach (var g in puzzle.Groups) reveal.Children.Add(BuildRevealRow(g));
        root.Children.Add(reveal);

        var share = new Button
        {
            Content = new StackPanel
            {
                Orientation = Orientation.Horizontal, Spacing = 8, HorizontalAlignment = HorizontalAlignment.Center,
                Children = { new FASymbolIcon { Symbol = FASymbol.Share, [Services.TextScale.BaseSizeProperty] = 15d }, new TextBlock { Text = "Share" } },
            },
            Classes = { "accent" }, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Center,
            Padding = new Avalonia.Thickness(0, 13),
        };
        share.Click += (_, _) => onShare();
        root.Children.Add(share);

        var done = new Button { Content = "Done", Classes = { "link" }, HorizontalAlignment = HorizontalAlignment.Center };
        done.Click += (_, _) => onDone();
        root.Children.Add(done);

        return new ScrollViewer { Content = root, MaxHeight = 620 };
    }

    private static Control BuildShareGrid(LinkWallResult result)
    {
        var stack = new StackPanel { Spacing = 4, HorizontalAlignment = HorizontalAlignment.Center };
        Avalonia.Automation.AutomationProperties.SetName(stack, $"Your {result.GuessHistory.Count} guesses, as coloured squares");
        foreach (var row in result.GuessHistory)
        {
            var line = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4 };
            foreach (var difficulty in row)
                line.Children.Add(new Border { Width = 24, Height = 24, CornerRadius = new Avalonia.CornerRadius(4) }.Back(FillFor(difficulty)));
            stack.Children.Add(line);
        }
        return stack;
    }

    private static Control BuildRevealRow(LinkWallGroup g) => GroupCard(g, g.Why);

    /// The clipboard share text (Windows has no system share sheet for arbitrary
    /// text — mirrors `GameView.OnShare`). Verbatim of the Apple/web/Android copy
    /// shape: a date-stamped header, one emoji-square row per guess, and the
    /// closing line.
    public static string ShareText(string day, LinkWallResult result)
    {
        var lines = new List<string> { $"Tidbits Link Wall — {DateLabel(day)}" };
        lines.AddRange(result.GuessHistory.Select(row => string.Concat(row.Select(EmojiFor))));
        lines.Add(result.Won
            ? $"Solved in {result.GuessHistory.Count} guess{(result.GuessHistory.Count == 1 ? "" : "es")}."
            : "Didn't solve it today.");
        return string.Join("\n", lines);
    }

    private static string DateLabel(string day) =>
        DateTime.TryParseExact(day, "yyyy-MM-dd", null, System.Globalization.DateTimeStyles.None, out var d)
            ? d.ToString("MMM d") : day;
}
