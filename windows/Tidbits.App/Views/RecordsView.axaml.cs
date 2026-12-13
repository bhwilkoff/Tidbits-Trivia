using System;
using System.Collections.Generic;
using System.Linq;
using Avalonia.Controls;
using Avalonia.Interactivity;
using Avalonia.Layout;
using Avalonia.Media;
using FluentAvalonia.UI.Controls;
using Tidbits.App.Services;
using Tidbits.App.ViewModels;
using Tidbits.Core.Models;
using Tidbits.Core.Store;

namespace Tidbits.App.Views;

public partial class RecordsView : UserControl
{
    /// TIDBITS_SEED_RECORDS=<n> — fill Records with n synthetic games so the screen is
    /// not an empty state. Apple and Android had this; on Windows the only way to see a
    /// populated Records screen was to actually play n rounds by hand, which meant the
    /// dashboard, the drill-ins and the badges were photographable only as "No games
    /// yet".
    ///
    /// IN MEMORY ONLY — this deliberately does NOT Save(). A hook that seeds a test run
    /// must never write fiction into a real person's history, and this is the store the
    /// live app reads.
    private static void SeedIfAsked()
    {
        if (Services.LaunchHooks.SeedRecords is not { } n) return;
        var records = GameData.Shared.Value.Records;
        if (records.Games.Count > 0) return;   // never on top of real history

        var seeded = new System.Collections.Generic.List<Tidbits.Core.Models.GameRecord>();
        var modes = new[] { "classic", "timeAttack", "survival", "stake", "sweep" };
        var cats = new[] { "mixed", "history", "science", "arts", "sport" };
        for (int i = 0; i < n; i++)
        {
            // Deterministic, not random: a screenshot set that changes shape run to run
            // is useless for spotting a layout regression between two captures.
            int total = 10, correct = 4 + (i * 3) % 7;
            seeded.Add(new Tidbits.Core.Models.GameRecord
            {
                ModeRaw = modes[i % modes.Length],
                CategoryId = cats[i % cats.Length],
                Score = correct * 100 + (i % 4) * 25,
                Correct = correct,
                Total = total,
                MaxStreak = 1 + (i * 2) % 6,
                Date = System.DateTime.UtcNow.AddDays(-i),
            });
        }
        records.SeedForCapture(seeded);
    }

    public RecordsView()
    {
        InitializeComponent();
        SeedIfAsked();
        RefreshProfile();
    }

    protected override void OnDataContextChanged(System.EventArgs e)
    {
        base.OnDataContextChanged(e);
        RefreshProfile();
        BuildPie();
    }

    /// Show who you're playing as (name + deterministic hue avatar) in the banner.
    private void RefreshProfile()
    {
        if (ProfileName is null) return;
        var p = Services.GameData.Shared.Value.Identity.Current;
        ProfileName.Text = $"Playing as {p.Name}";
        if (SyncBanner is not null)
            SyncBanner.IsVisible = !Services.GameData.Shared.Value.Account.SignedIn;
        ProfileAvatar.Background = new SolidColorBrush(new HslColor(1.0, p.AvatarHue * 360.0, 0.62, 0.55).ToRgb());
    }

    /// Route to Settings, where sign-in lives on every platform
    /// (`settings-is-where-accounts-live`).
    private void OnSignInBanner(object? sender, Avalonia.Interactivity.RoutedEventArgs e)
    {
        if (Avalonia.VisualTree.VisualExtensions.FindAncestorOfType<MainWindow>(this) is { } win) win.ShowSettings();
    }

    /// The Pie — one wedge per domain, filled in its category color when mastered,
    /// dim otherwise (Trivial-Pursuit breadth metaphor).
    private void BuildPie()
    {
        if (PieCanvas is null) return;
        PieCanvas.Children.Clear();
        if (DataContext is not RecordsViewModel vm || vm.Wedges.Count == 0) return;

        double r = 60, cx = 60, cy = 60;
        int n = vm.Wedges.Count;
        for (int i = 0; i < n; i++)
        {
            double a0 = i * 2 * System.Math.PI / n - System.Math.PI / 2;
            double a1 = (i + 1) * 2 * System.Math.PI / n - System.Math.PI / 2;
            var p0 = new Avalonia.Point(cx + r * System.Math.Cos(a0), cy + r * System.Math.Sin(a0));
            var p1 = new Avalonia.Point(cx + r * System.Math.Cos(a1), cy + r * System.Math.Sin(a1));

            var fig = new PathFigure { StartPoint = new Avalonia.Point(cx, cy), IsClosed = true, IsFilled = true };
            fig.Segments!.Add(new LineSegment { Point = p0 });
            fig.Segments.Add(new ArcSegment
            {
                Point = p1, Size = new Avalonia.Size(r, r), IsLargeArc = false,
                SweepDirection = SweepDirection.Clockwise,
            });
            var geo = new PathGeometry();
            geo.Figures!.Add(fig);

            var w = vm.Wedges[i];
            var path = new Avalonia.Controls.Shapes.Path
            {
                Data = geo,
                StrokeThickness = 1.5,
            };
            path.Fill(w.Mastered ? w.FillKey : Tok.BgDeep).Stroke(Tok.Border);
            PieCanvas.Children.Add(path);
        }
    }

    /// "See all N games" → a native FAContentDialog listing every game with its
    /// answer-dot strip; tapping a game drills into a per-question recap.
    private async void OnSeeAllGames(object? sender, RoutedEventArgs e)
    {
        if (DataContext is not RecordsViewModel vm) return;
        var dialog = new FAContentDialog { Title = "Your games", CloseButtonText = "Done" };
        void ShowList() => dialog.Content = GameListView(vm.AllGames, g => dialog.Content = RecapView(g, ShowList));
        ShowList();
        await dialog.ShowAsync();
    }

    /// Tap a personal-best row -> the attempts for that mode (newest first), each
    /// drilling into its recap. Reuses the See-all games list. Web openBests parity.
    private async void OnBestDrill(object? sender, RoutedEventArgs e)
    {
        if (sender is not Button { DataContext: BestRow row }) return;
        if (DataContext is not RecordsViewModel vm) return;
        var games = vm.ModeGames(row.ModeId);
        var dialog = new FAContentDialog { Title = $"{row.Title} attempts", CloseButtonText = "Done" };
        void ShowList() => dialog.Content = GameListView(games, g => dialog.Content = RecapView(g, ShowList));
        ShowList();
        await dialog.ShowAsync();
    }

    /// Tap a domain bar -> a native drill-in of its per-question history (missed /
    /// got right), dedup by qid — parity with the web openDomain.
    private async void OnDomainDrill(object? sender, RoutedEventArgs e)
    {
        if (sender is not Button { DataContext: DomainRow row }) return;
        if (DataContext is not RecordsViewModel vm) return;
        var (missed, right) = vm.DomainAnswers(row.CategoryId);

        var panel = new StackPanel { Spacing = 8, MinWidth = 380 };
        if (missed.Count == 0 && right.Count == 0)
            panel.Children.Add(new TextBlock
            {
                Text = "No per-question history yet for this domain. Play a game here and it'll show up.",
                Opacity = 0.7, TextWrapping = TextWrapping.Wrap,
            });
        if (missed.Count > 0)
        {
            panel.Children.Add(DrillHead($"Missed ({missed.Count})"));
            foreach (var a in missed) panel.Children.Add(DomainAnswerLine(a));
        }
        if (right.Count > 0)
        {
            panel.Children.Add(DrillHead($"Got right ({right.Count})"));
            foreach (var a in right) panel.Children.Add(DomainAnswerLine(a));
        }

        var dialog = new FAContentDialog
        {
            Title = row.Name,
            Content = new ScrollViewer { Content = panel, MaxHeight = 460 },
            CloseButtonText = "Done",
        };
        await dialog.ShowAsync();
    }

    private static TextBlock DrillHead(string text) => new()
    {
        Text = text, FontWeight = FontWeight.Bold, [Services.TextScale.BaseSizeProperty] = 15d, Margin = new Avalonia.Thickness(0, 8, 0, 2),
    };

    private static Control DomainAnswerLine(AnswerDot a) => new Border
    {
        Classes = { "row" },
        Child = new StackPanel
        {
            Spacing = 2,
            Children =
            {
                new TextBlock { Text = a.Prompt, TextWrapping = TextWrapping.Wrap, FontWeight = FontWeight.SemiBold },
                new TextBlock { Text = $"{(a.Correct ? "✓" : "×")} Answer: {a.Answer}", [Services.TextScale.BaseSizeProperty] = 13d, TextWrapping = TextWrapping.Wrap }
                    .Fg(a.Correct ? Tok.MintText : Tok.CoralText),
            },
        },
    };

    /// The full games list — each a card with header, score, and its dot strip.
    /// `onSelect` drills into the per-question recap.
    public static Control GameListView(IReadOnlyList<GameDetail> games, Action<GameDetail> onSelect)
    {
        var list = new StackPanel { Spacing = 8 };
        foreach (var g in games)
        {
            var game = g;
            var card = new Button
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Left, Padding = new Avalonia.Thickness(14, 12),
            };
            var body = new StackPanel { Spacing = 6 };
            var top = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto") };
            top.Children.Add(new TextBlock { Text = game.Header, FontWeight = FontWeight.SemiBold, TextWrapping = TextWrapping.Wrap });
            var meta = new TextBlock { Text = game.ScoreLine, Classes = { "soft" }, [Services.TextScale.BaseSizeProperty] = 12d, Margin = new Avalonia.Thickness(12, 0, 0, 0) };
            Grid.SetColumn(meta, 1);
            top.Children.Add(meta);
            body.Children.Add(top);
            body.Children.Add(DotStrip(game.Answers));
            card.Content = body;
            card.Click += (_, _) => onSelect(game);
            list.Children.Add(card);
        }
        return new ScrollViewer { Content = list, MaxHeight = 460, MinWidth = 380 };
    }

    /// A row of small green/red dots, one per answered question.
    private static Control DotStrip(IReadOnlyList<AnswerDot> answers)
    {
        var strip = new WrapPanel();
        foreach (var a in answers)
            strip.Children.Add(new Border
            {
                Width = 10, Height = 10, CornerRadius = new Avalonia.CornerRadius(5),
                Margin = new Avalonia.Thickness(0, 0, 4, 4),
            }.Back(a.Correct ? Tok.Mint : Tok.Coral));
        return strip;
    }

    /// Per-question recap for one game — prompt · answer · right/wrong dot.
    public static Control RecapView(GameDetail game, Action onBack)
    {
        var list = new StackPanel { Spacing = 10, MinWidth = 380 };
        var back = new Button { Content = "‹ All games", Classes = { "link" }, Padding = new Avalonia.Thickness(6, 4) };
        back.Click += (_, _) => onBack();
        list.Children.Add(back);
        list.Children.Add(new TextBlock { Text = game.Header, FontWeight = FontWeight.Bold, [Services.TextScale.BaseSizeProperty] = 16d });
        list.Children.Add(new TextBlock { Text = $"{game.ScoreLine} · {game.Date}", Classes = { "soft" }, [Services.TextScale.BaseSizeProperty] = 12d });

        foreach (var a in game.Answers)
        {
            var row = new Grid { ColumnDefinitions = new ColumnDefinitions("Auto,*"), Margin = new Avalonia.Thickness(0, 4, 0, 0) };
            row.Children.Add(new Border
            {
                Width = 10, Height = 10, CornerRadius = new Avalonia.CornerRadius(5),
                VerticalAlignment = VerticalAlignment.Top, Margin = new Avalonia.Thickness(0, 5, 10, 0),
            }.Back(a.Correct ? Tok.Mint : Tok.Coral));
            var text = new StackPanel { Spacing = 2 };
            text.Children.Add(new TextBlock { Text = a.Prompt, TextWrapping = TextWrapping.Wrap, [Services.TextScale.BaseSizeProperty] = 13d });
            if (!string.IsNullOrEmpty(a.Answer))
                text.Children.Add(new TextBlock { Text = (a.Correct ? "✓ " : "× ") + a.Answer, Classes = { "soft" }, [Services.TextScale.BaseSizeProperty] = 12d, TextWrapping = TextWrapping.Wrap });
            Grid.SetColumn(text, 1);
            row.Children.Add(text);
            list.Children.Add(row);
        }
        return new ScrollViewer { Content = list, MaxHeight = 460 };
    }

}
