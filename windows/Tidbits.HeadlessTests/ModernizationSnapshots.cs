using System.Linq;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.LogicalTree;
using Avalonia.Media;
using Avalonia.Styling;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Tidbits.App.Controls;
using Tidbits.App.Services;
using Tidbits.App.ViewModels;
using Tidbits.App.Views;
using Tidbits.Core.Data;
using Tidbits.Core.Models;
using Tidbits.Core.Store;
using Tidbits.Core.Networking;

namespace Tidbits.HeadlessTests;

/// The 2026-12 modernization gate (WINDOWS-DESIGN §5.9-§5.11, DARK-MODE-DESIGN §8.5):
/// every core surface in BOTH themes, at 100% and 200% Text size, in a wide and a narrow
/// window, written as PNGs to Read — plus the assertions that make those renders more
/// than pictures: nothing that holds text is clipped, and the columns switch at measure
/// time. Serialized because Text size is process-wide.
[Collection("EnvSensitive")]
public class ModernizationSnapshots
{
    private static string Art()
    {
        var dir = Environment.GetEnvironmentVariable("TIDBITS_ARTIFACTS")
                  ?? Path.Combine(AppContext.BaseDirectory, "artifacts");
        dir = Path.Combine(dir, "modern");
        Directory.CreateDirectory(dir);
        return dir;
    }

    public static IEnumerable<object[]> Matrix()
    {
        foreach (var theme in new[] { "Light", "Dark" })
        foreach (var scale in new[] { 1.0, 2.0 })
        foreach (var width in new[] { 1280, 640 })
            yield return new object[] { theme, scale, width };
    }

    private static Window Show(Control content, string theme, double scale, int width, int height = 760)
    {
        TextScale.SetOverride(scale);
        var win = new Window
        {
            Width = width, Height = height, Content = content,
            RequestedThemeVariant = theme == "Dark" ? ThemeVariant.Dark : ThemeVariant.Light,
        };
        win.Show();
        Dispatcher.UIThread.RunJobs();
        return win;
    }

    private static void Save(Window win, string name)
    {
        win.CaptureRenderedFrame()!.Save(Path.Combine(Art(), name + ".png"));
    }

    private static string Tag(string theme, double scale, int width) => $"{theme.ToLowerInvariant()}-{(int)(scale * 100)}-{width}";

    /// A TextBlock whose text needs more room than it was given has been cut off:
    /// one line, no wrap, and a desired width wider than the arranged width.
    private static List<string> ClippedText(Window win)
    {
        var bad = new List<string>();
        foreach (var tb in win.GetVisualDescendants().OfType<TextBlock>())
        {
            if (!tb.IsEffectivelyVisible || string.IsNullOrWhiteSpace(tb.Text)) continue;
            if (tb.TextTrimming != TextTrimming.None) continue; // trims on purpose (e.g. an ellipsised cue)
            var layout = tb.TextLayout;
            if (layout is null) continue;
            if (layout.WidthIncludingTrailingWhitespace - tb.Bounds.Width > 1.5 && tb.TextWrapping == TextWrapping.NoWrap
                && tb.Bounds.Width > 0)
                bad.Add($"'{tb.Text}' needs {layout.WidthIncludingTrailingWhitespace:0} has {tb.Bounds.Width:0}");
        }
        return bad;
    }

    private static GameEngine FixtureEngine()
    {
        var sources = QuestionSources.LoadFromDirectory(Path.Combine(AppContext.BaseDirectory, "Fixtures"));
        return new GameEngine(new QuestionProvider(sources), sources.Difficulty);
    }

    private static Question Mcq() => new()
    {
        Id = "modern-mcq-1",
        Prompt = "Which planet is known as the Red Planet, thanks to the iron oxide that covers so much of its surface?",
        Options = new[] { "Mars", "Venus", "Jupiter", "Mercury" },
        CorrectIndex = 0,
        CategoryId = "science",
        Difficulty = 2,
        Explanation = "Iron oxide on the surface gives Mars its colour.",
    };

    [AvaloniaTheory]
    [MemberData(nameof(Matrix))]
    public void Home(string theme, double scale, int width)
    {
        try
        {
            var win = Show(new PlayView(), theme, scale, width);
            Save(win, $"home-{Tag(theme, scale, width)}");
            var cols = win.GetVisualDescendants().OfType<ColumnsPanel>().First();
            Assert.Equal(width >= 1280 && scale <= 1.0, cols.IsSplit);
            Assert.Empty(ClippedText(win));
        }
        finally { TextScale.SetOverride(null); }
    }

    [AvaloniaTheory]
    [MemberData(nameof(Matrix))]
    public void Question_and_reveal(string theme, double scale, int width)
    {
        try
        {
            var engine = FixtureEngine();
            engine.StartCustom(GameMode.Classic, TriviaCategory.Named("science"), new[] { Mcq() });
            var win = Show(new GameView { DataContext = new GameViewModel(engine) }, theme, scale, width);
            Save(win, $"question-{Tag(theme, scale, width)}");
            Assert.Empty(ClippedText(win));
            engine.Submit(1);
            Dispatcher.UIThread.RunJobs();
            Save(win, $"reveal-{Tag(theme, scale, width)}");
            Assert.Empty(ClippedText(win));
        }
        finally { TextScale.SetOverride(null); }
    }

    [AvaloniaTheory]
    [MemberData(nameof(Matrix))]
    public void Results(string theme, double scale, int width)
    {
        try
        {
            var engine = FixtureEngine();
            var q2 = Mcq() with { Id = "modern-mcq-2" };
            engine.StartCustom(GameMode.Classic, TriviaCategory.Named("science"), new[] { Mcq(), q2 });
            engine.Submit(0); engine.Advance();
            engine.Submit(2); engine.Advance();
            Assert.Equal(GameEngine.Phase.Finished, engine.CurrentPhase);
            var win = Show(new GameView { DataContext = new GameViewModel(engine) }, theme, scale, width);
            Save(win, $"results-{Tag(theme, scale, width)}");
            Assert.Empty(ClippedText(win));
        }
        finally { TextScale.SetOverride(null); }
    }

    [AvaloniaTheory]
    [MemberData(nameof(Matrix))]
    public async Task Records(string theme, double scale, int width)
    {
        var path = Path.Combine(Path.GetTempPath(), $"tidbits-modern-rec-{Guid.NewGuid():N}.json");
        try
        {
            var store = new RecordsStore(path);
            for (int n = 0; n < 4; n++)
            {
                var engine = FixtureEngine();
                await engine.Start(GameMode.Classic, TriviaCategory.Named(n % 2 == 0 ? "science" : "history"));
                int g = 0;
                while (engine.CurrentPhase != GameEngine.Phase.Finished && g++ < 30)
                {
                    var q = engine.Current!;
                    engine.Submit(g % 3 == 0 ? (q.CorrectIndex + 1) % q.Options.Count : q.CorrectIndex);
                    engine.Advance();
                }
                store.Record(engine.Summary);
            }
            var win = Show(new RecordsView { DataContext = new RecordsViewModel(store) }, theme, scale, width);
            Save(win, $"records-{Tag(theme, scale, width)}");
            Assert.Empty(ClippedText(win));
        }
        finally
        {
            TextScale.SetOverride(null);
            if (File.Exists(path)) File.Delete(path);
        }
    }

    [AvaloniaTheory]
    [MemberData(nameof(Matrix))]
    public void Settings(string theme, double scale, int width)
    {
        try
        {
            var win = Show(new SettingsView(), theme, scale, width);
            Save(win, $"settings-{Tag(theme, scale, width)}");
            Assert.Empty(ClippedText(win));
        }
        finally { TextScale.SetOverride(null); }
    }

    [AvaloniaTheory]
    [InlineData("Light", 1.0)]
    [InlineData("Dark", 1.0)]
    [InlineData("Light", 2.0)]
    [InlineData("Dark", 2.0)]
    public void Shell_at_minimum_window(string theme, double scale)
    {
        try
        {
            TextScale.SetOverride(scale);
            var win = new MainWindow
            {
                DataContext = new MainWindowViewModel(),
                RequestedThemeVariant = theme == "Dark" ? ThemeVariant.Dark : ThemeVariant.Light,
            };
            win.Width = win.MinWidth; win.Height = win.MinHeight;
            win.Show();
            Dispatcher.UIThread.RunJobs();
            Save(win, $"shell-min-{theme.ToLowerInvariant()}-{(int)(scale * 100)}");
            Assert.Empty(ClippedText(win));
        }
        finally { TextScale.SetOverride(null); }
    }

    /// D6: the big screen takes the HOST'S Big Screen theme, whatever the laptop is in.
    /// Both projector themes, revealed, with the light-mode app around them.
    [AvaloniaTheory]
    [InlineData("dark")]
    [InlineData("light")]
    public async Task Projector_follows_the_big_screen_theme(string bigScreen)
    {
        using var env = new EnvVarScope("TIDBITS_PROJECTOR_THEME", bigScreen);
        ProjectorElements.FilePath = Path.Combine(Path.GetTempPath(), $"projector-elements-modern-{Guid.NewGuid():N}.json");
        ProjectorElements.Shared.ShowEverything();
        var q = new Question
        {
            Id = "modern-proj-1", Prompt = "Which Iron Age kingdom minted some of the world's oldest coins?",
            Options = new[] { "Portugal", "Persia", "Lydia", "Carthage" }, CorrectIndex = 2,
            CategoryId = "history", Explanation = "Lydia struck coins from electrum.", TemplateId = "mcq",
        };
        var plan = new NightPlan { Rounds = new[] { new NightRound { Kind = GameMode.Classic, Count = 1 } } };
        var host = new Tidbits.Core.Networking.LiveNightHost(plan, TriviaCategory.Named("history"), null!, "Thursday Trivia")
        {
            AuthoredQuestions = new[] { (IReadOnlyList<Question>)new[] { q } },
        };
        await host.LoadQuestionsOffline();
        await host.Reveal();
        var teams = new Dictionary<string, Tidbits.Core.Networking.LiveRoom.Team>
        {
            ["u1"] = new() { Name = "The Quizzards", JoinedAt = 1 }, ["u2"] = new() { Name = "Smarty Pints", JoinedAt = 2 },
        };
        host.Net.PreviewSeed("QATEST", teams, new Dictionary<string, int> { ["u1"] = 3, ["u2"] = 1 }, new Dictionary<string, Tidbits.Core.Networking.LiveRoom.Answer>());
        var win = new Window
        {
            Width = 1280, Height = 720, RequestedThemeVariant = ThemeVariant.Light,
            Content = new ProjectorView { DataContext = new LiveHostViewModel(host) },
        };
        win.Show();
        Dispatcher.UIThread.RunJobs();
        Save(win, $"projector-{bigScreen}");
        var scope = win.GetVisualDescendants().OfType<ThemeVariantScope>().First();
        Assert.Equal(bigScreen == "dark" ? ThemeVariant.Dark : ThemeVariant.Light, scope.ActualThemeVariant);
    }

    public static IEnumerable<object[]> Small()
    {
        foreach (var theme in new[] { "Light", "Dark" })
        foreach (var scale in new[] { 1.0, 2.0 })
            yield return new object[] { theme, scale };
    }

    /// WINDOWS-DESIGN §5.11: Link Wall tiles never truncate or break a word, in either
    /// theme, at 200% text, in the dialog-sized 520px column.
    [AvaloniaTheory]
    [MemberData(nameof(Small))]
    public void Link_wall_tiles_wrap_whole_words(string theme, double scale)
    {
        try
        {
            TextScale.SetOverride(scale);
            var groups = new[]
            {
                new LinkWallGroup("Declarations", "why", new[] { "Independence", "Emancipation", "Human Rights", "Arbroath" }, 1),
                new LinkWallGroup("Capitals", "why", new[] { "Constantinople", "Ouagadougou", "Lima", "Suva" }, 2),
                new LinkWallGroup("Elements", "why", new[] { "Au", "Ag", "Fe", "Pb" }, 3),
                new LinkWallGroup("Films", "why", new[] { "Jaws", "Alien", "Se7en", "Amadeus" }, 4),
            };
            var tiles = groups.SelectMany(g => g.Members).ToList();
            var puzzle = new LinkWallPuzzle("2026-12-12", groups, tiles);
            var content = LinkWallUi.BuildBoard(puzzle, new LinkWallResult { Day = puzzle.Day }, tiles.Skip(4).ToList(),
                new[] { groups[0] }, new List<string> { "Lima" }, null, _ => { }, () => { }, () => { }, () => { });
            var win = Show(content, theme, scale, 520, 900);
            Save(win, $"linkwall-{theme.ToLowerInvariant()}-{(int)(scale * 100)}");
            Assert.Empty(ClippedText(win));
            // No tile's text may need more lines than whole-word wrapping gives it: a
            // word broken mid-letter shows up as a line narrower than the word itself.
            foreach (var tb in win.GetVisualDescendants().OfType<TextBlock>().Where(t => tiles.Contains(t.Text ?? "")))
                foreach (var word in tb.Text!.Split(' '))
                {
                    using var layout = new Avalonia.Media.TextFormatting.TextLayout(word,
                        new Typeface(tb.FontFamily, tb.FontStyle, tb.FontWeight), tb.FontSize, null);
                    Assert.True(layout.WidthIncludingTrailingWhitespace <= tb.Bounds.Width + 1,
                        $"'{word}' ({layout.WidthIncludingTrailingWhitespace:0}) does not fit its tile ({tb.Bounds.Width:0})");
                }
        }
        finally { TextScale.SetOverride(null); }
    }

    [AvaloniaTheory]
    [MemberData(nameof(Small))]
    public void Expedition_titles_wrap(string theme, double scale)
    {
        try
        {
            var available = Expeditions.All.Select(e => (e, (ExpeditionProgress?)null)).ToList();
            var hub = ExpeditionsUi.BuildHub(available, Array.Empty<ExpeditionCertificate>(), _ => { });
            var win = Show(hub, theme, scale, 520, 900);
            Save(win, $"expeditions-hub-{theme.ToLowerInvariant()}-{(int)(scale * 100)}");
            Assert.Empty(ClippedText(win));
            var map = ExpeditionsUi.BuildMap(Expeditions.All[0], null, isClub: true, () => { }, () => { });
            var win2 = Show(map, theme, scale, 520, 900);
            Save(win2, $"expeditions-map-{theme.ToLowerInvariant()}-{(int)(scale * 100)}");
            Assert.Empty(ClippedText(win2));
        }
        finally { TextScale.SetOverride(null); }
    }
}
