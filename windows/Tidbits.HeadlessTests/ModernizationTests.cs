using System.Net;
using System.Net.Http;
using System.Text.RegularExpressions;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.Media;
using Avalonia.Styling;
using Avalonia.Threading;
using Tidbits.App.Controls;
using Tidbits.App.Services;
using Tidbits.Core.Data;
using Tidbits.Core.Engine;
using Tidbits.Core.Models;
using Tidbits.Core.Services;
using Tidbits.Core.Store;

namespace Tidbits.HeadlessTests;

/// Behaviour behind the 2026-12 modernization: the Relaxed timer (Decision 065), text
/// scaling, the token file as the only home of a colour, the picture loader's
/// User-Agent, and the measure-time layouts. Pixels are in ModernizationSnapshots.
[Collection("EnvSensitive")]
public class ModernizationTests
{
    private static GameEngine Engine()
    {
        var sources = QuestionSources.LoadFromDirectory(Path.Combine(AppContext.BaseDirectory, "Fixtures"));
        return new GameEngine(new QuestionProvider(sources), sources.Difficulty);
    }

    private static Question Q(string id) => new()
    {
        Id = id, Prompt = "Which planet is the Red Planet?",
        Options = new[] { "Mars", "Venus", "Jupiter", "Mercury" }, CorrectIndex = 0, CategoryId = "science",
    };

    // MARK: Relaxed timer (Decision 065)

    [Fact]
    public void Relaxed_timer_doubles_a_solo_per_question_clock()
    {
        var off = Engine();
        off.StartCustom(GameMode.Classic, TriviaCategory.Named("science"), new[] { Q("a") });
        var on = Engine();
        on.RelaxedTimer = true;
        on.StartCustom(GameMode.Classic, TriviaCategory.Named("science"), new[] { Q("a") });

        Assert.Equal(20, off.DisplayClockBudget);
        Assert.Equal(40, on.DisplayClockBudget);
        Assert.InRange(on.Remaining, 39, 40);
    }

    [Theory]
    [InlineData(GameMode.Daily)]      // feeds a shared board (owner question open)
    [InlineData(GameMode.TimeAttack)] // the global clock IS the score
    public void Relaxed_timer_never_touches_the_Daily_or_a_global_clock(GameMode mode)
    {
        var e = Engine();
        e.RelaxedTimer = true;
        e.StartCustom(mode, TriviaCategory.Named("science"), new[] { Q("a") });
        Assert.Equal(1, e.ClockScale);
    }

    [Fact]
    public void Relaxed_timer_never_scores_the_extra_time()
    {
        // Scoring measures speed against the mode's STANDARD clock, so an answer at 30 s on
        // a relaxed 40 s Classic clock earns the base points and no speed bonus.
        Assert.Equal(Scoring.Points(true, 30, 20, 1), Scoring.Points(true, 25, 20, 1));
        Assert.True(Scoring.Points(true, 30, 20, 1) > 0);
        Assert.True(Scoring.Points(true, 30, 20, 1) < Scoring.Points(true, 2, 20, 1));
    }

    [Fact]
    public void Relaxed_timer_setting_round_trips_and_defaults_off()
    {
        var path = Path.Combine(Path.GetTempPath(), $"tidbits-set-{Guid.NewGuid():N}.json");
        try
        {
            var s = new GameSettings(path);
            Assert.False(s.RelaxedTimer);
            Assert.Equal("system", s.Appearance);
            Assert.Equal("dark", s.ProjectorTheme);
            s.RelaxedTimer = true; s.Appearance = "dark"; s.ProjectorTheme = "light"; s.Save();
            var back = new GameSettings(path);
            Assert.True(back.RelaxedTimer);
            Assert.Equal("dark", back.Appearance);
            Assert.Equal("light", back.ProjectorTheme);
        }
        finally { if (File.Exists(path)) File.Delete(path); }
    }

    [Fact]
    public void An_old_settings_file_reads_with_the_new_defaults()
    {
        var path = Path.Combine(Path.GetTempPath(), $"tidbits-old-{Guid.NewGuid():N}.json");
        try
        {
            File.WriteAllText(path, "{\"ReviewEnabled\":false,\"HasOnboarded\":true}");
            var s = new GameSettings(path);
            Assert.False(s.ReviewEnabled);
            Assert.False(s.RelaxedTimer);
            Assert.Equal("system", s.Appearance);
            Assert.Equal("dark", s.ProjectorTheme);
        }
        finally { if (File.Exists(path)) File.Delete(path); }
    }

    // MARK: Text scale

    [Theory]
    [InlineData(14, 1.0, 14)]
    [InlineData(14, 2.0, 28)]
    [InlineData(18, 2.25, 40.5)]
    [InlineData(34, 2.0, 52)]   // display text grows by the same absolute amount as 18pt
    [InlineData(14, 9.0, 31.5)] // clamped to 225%
    [InlineData(14, 0.5, 14)]   // never below 100%
    public void Text_scaling_is_full_for_body_and_damped_for_display(double pt, double f, double expected) =>
        Assert.Equal(expected, TextScaling.Size(pt, f), 3);

    [Theory]
    [InlineData("1.5", 1.5)]
    [InlineData("150%", 1.5)]
    [InlineData("200", 2.0)]
    [InlineData("nope", null)]
    [InlineData("", null)]
    public void Text_scale_override_parses(string raw, double? expected) =>
        Assert.Equal(expected, TextScaling.ParseOverride(raw));

    [Fact]
    public void The_windows_text_scale_contract_names_the_real_type()
    {
        // The reflective load (Decision 056) finds the type by name. Read it from the
        // copied Tidbits.Windows output as METADATA ONLY — this project cannot load a
        // net10.0-windows assembly, and does not need to in order to check the name.
        var dll = Path.Combine(AppContext.BaseDirectory, WindowsTextScaleContract.AssemblyFileName);
        Assert.True(File.Exists(dll), "Tidbits.Windows.dll should be copied beside the tests");
        using var stream = File.OpenRead(dll);
        using var pe = new System.Reflection.PortableExecutable.PEReader(stream);
        var md = System.Reflection.Metadata.PEReaderExtensions.GetMetadataReader(pe);
        var names = md.TypeDefinitions.Select(h => md.GetTypeDefinition(h))
            .Select(t => md.GetString(t.Namespace) + "." + md.GetString(t.Name)).ToList();
        Assert.Contains(WindowsTextScaleContract.TypeName, names);
    }

    [AvaloniaFact]
    public void Text_scale_rewrites_the_type_ramp_live()
    {
        try
        {
            TextScale.SetOverride(2.0);
            Assert.Equal(28.0, (double)Application.Current!.Resources["Fs14"]!);
            Assert.Equal(28.0, (double)Application.Current!.Resources["ControlContentThemeFontSize"]!);
            var tb = new TextBlock { Text = "x", [TextScale.BaseSizeProperty] = 13d };
            var win = new Window { Content = tb };
            win.Show();
            Dispatcher.UIThread.RunJobs();
            Assert.Equal(26.0, tb.FontSize);
            TextScale.SetOverride(1.0);
            Dispatcher.UIThread.RunJobs();
            Assert.Equal(13.0, tb.FontSize);   // followed the change without a rebuild
        }
        finally { TextScale.SetOverride(null); }
    }

    // MARK: Theme

    [AvaloniaFact]
    public void Tokens_resolve_per_theme_and_a_light_island_stays_light()
    {
        var ink = new TextBlock { Text = "ink" }.Fg(Tok.Ink);
        var islandText = new TextBlock { Text = "on yellow" };
        var island = Tok.Light(islandText);
        var win = new Window
        {
            RequestedThemeVariant = ThemeVariant.Dark,
            Content = new StackPanel { Children = { ink, island } },
        };
        win.Show();
        Dispatcher.UIThread.RunJobs();
        Assert.Equal(Color.Parse("#F7EFE2"), ((ISolidColorBrush)ink.Foreground!).Color);
        // Inherited, not set: the island must re-bind the inherited text colour.
        Assert.Equal(Color.Parse("#1A1714"), ((ISolidColorBrush)islandText.Foreground!).Color);
        win.RequestedThemeVariant = ThemeVariant.Light;
        Dispatcher.UIThread.RunJobs();
        Assert.Equal(Color.Parse("#1A1714"), ((ISolidColorBrush)ink.Foreground!).Color);
    }

    [Theory]
    [InlineData("system", "Default")]
    [InlineData("light", "Light")]
    [InlineData("dark", "Dark")]
    public void Appearance_maps_to_a_theme_variant(string mode, string variant) =>
        Assert.Equal(variant, Appearance.VariantFor(mode).Key.ToString());

    /// DARK-MODE-DESIGN §10.8, the "ink anywhere" sweep as a gate: App.axaml is the token
    /// file and the only place a colour literal may live. Each allowed survivor carries
    /// its reason. The negative control proves the scanner can fire.
    [Fact]
    public void No_colour_literal_outside_the_token_file()
    {
        var root = FindAppDir();
        var allowed = new Dictionary<string, string>
        {
            ["Services/MediaPublisher.cs"] = "SKColors.White: the JPEG matte behind a transparent PNG (content, not UI)",
            ["ViewModels/LiveHostViewModel.cs"] = "the default of a host-entered brand hex, and parsing that user data",
            ["Views/LiveView.axaml.cs"] = "parsing the host's brand hex field (user data)",
            ["Views/LiveView.axaml"] = "the hex field's placeholder text",
            ["Services/Tok.cs"] = "documentation of the rule",
        };
        var offenders = new List<string>();
        foreach (var file in Directory.EnumerateFiles(root, "*.*", SearchOption.AllDirectories))
        {
            if (!(file.EndsWith(".cs") || file.EndsWith(".axaml"))) continue;
            var rel = Path.GetRelativePath(root, file).Replace('\\', '/');
            if (rel.StartsWith("bin/") || rel.StartsWith("obj/") || rel == "App.axaml" || allowed.ContainsKey(rel)) continue;
            int n = 0;
            foreach (var line in File.ReadLines(file))
            {
                n++;
                if (ColourLiteral(line)) offenders.Add($"{rel}:{n}: {line.Trim()}");
            }
        }
        Assert.True(offenders.Count == 0, "Colour literals outside App.axaml:\n" + string.Join("\n", offenders));

        // Negative control: the scanner must catch each shape it claims to.
        Assert.True(ColourLiteral("Foreground = new SolidColorBrush(Color.Parse(\"#FF5C35\")),"));
        Assert.True(ColourLiteral("<TextBlock Foreground=\"White\"/>"));
        Assert.True(ColourLiteral("btn.Foreground = Brushes.White;"));
        Assert.False(ColourLiteral("<TextBlock FontWeight=\"Black\"/>"));
    }

    private static bool ColourLiteral(string line) =>
        Regex.IsMatch(line, @"""#[0-9A-Fa-f]{6,8}""|Color\.Parse\(|Brush\.Parse\(|Brushes\.(White|Black|Gray)|Colors\.(White|Black)|FromRgb\(|FromArgb\(")
        || Regex.IsMatch(line, @"(Foreground|Background|BorderBrush|Fill|Stroke)=""(White|Black|#[0-9A-Fa-f]{3,8})""");

    private static string FindAppDir()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null && !Directory.Exists(Path.Combine(dir.FullName, "Tidbits.App")))
            dir = dir.Parent;
        Assert.NotNull(dir);
        return Path.Combine(dir!.FullName, "Tidbits.App");
    }

    // MARK: Picture loader

    private sealed class Capture : HttpMessageHandler
    {
        public HttpRequestMessage? Seen;
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Seen = request;
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.Forbidden));
        }
    }

    [AvaloniaFact]
    public async Task The_picture_loader_sends_a_user_agent()
    {
        // Wikimedia 403s a request with no User-Agent, which blanked every picture round.
        var handler = new Capture();
        var cache = new ImageCache(handler);
        var bmp = await cache.LoadAsync("https://upload.wikimedia.org/wikipedia/commons/a/a9/Example.jpg");
        Assert.Null(bmp);   // 403 -> the caller's fallback, never a throw
        Assert.NotNull(handler.Seen);
        var ua = string.Join(" ", handler.Seen!.Headers.UserAgent.Select(p => p.ToString()));
        Assert.Contains("TidbitsTrivia", ua);
        Assert.Contains("tidbitstrivia.com", ua);
        Assert.Equal(ImageCache.UserAgent, string.Join(" ", handler.Seen.Headers.GetValues("User-Agent")));
    }

    // MARK: Layout

    [AvaloniaFact]
    public void Columns_split_at_measure_time_and_keep_their_controls()
    {
        try
        {
            TextScale.SetOverride(1.0);
            var left = new TextBlock { Text = "left" };
            var right = new TextBox { Text = "typed" };
            ColumnsPanel.SetColumn(right, 1);
            var cols = new ColumnsPanel { SplitWidth = 700, Children = { left, right } };
            var win = new Window { Width = 1000, Height = 400, Content = cols };
            win.Show();
            Dispatcher.UIThread.RunJobs();
            Assert.True(cols.IsSplit);
            Assert.True(right.Bounds.X > left.Bounds.Right);

            win.Width = 600;
            Dispatcher.UIThread.RunJobs();
            Assert.False(cols.IsSplit);
            Assert.True(right.Bounds.Y > left.Bounds.Y);
            Assert.Same(right, cols.Children[1]);   // the same TextBox: nothing rebuilt
            Assert.Equal("typed", right.Text);

            // At 200% text the same 1000px window stays single-column.
            win.Width = 1000;
            TextScale.SetOverride(2.0);
            Dispatcher.UIThread.RunJobs();
            Assert.False(cols.IsSplit);
        }
        finally { TextScale.SetOverride(null); }
    }

    [AvaloniaFact]
    public void Link_wall_drops_columns_instead_of_breaking_a_word()
    {
        try
        {
            TextScale.SetOverride(1.0);
            WordFitGrid Board(double width, out Window win)
            {
                var grid = new WordFitGrid { MaxColumns = 4 };
                foreach (var t in new[] { "Independence", "Constantinople", "Ox", "Ant" })
                    grid.Children.Add(new Button
                    {
                        Content = new TextBlock { Text = t, Classes = { "body-strong" }, TextWrapping = TextWrapping.Wrap },
                        Padding = new Thickness(6), Margin = new Thickness(4),
                    });
                win = new Window { Width = width, Height = 400, Content = grid };
                win.Show();
                Dispatcher.UIThread.RunJobs();
                return grid;
            }
            Assert.Equal(4, Board(900, out _).Columns);
            var narrow = Board(380, out _);
            Assert.True(narrow.Columns < 4);
            TextScale.SetOverride(2.0);
            var big = Board(520, out _);
            Assert.True(big.Columns <= 2, $"at 200% a 520px board should not keep {big.Columns} columns");
        }
        finally { TextScale.SetOverride(null); }
    }
}
