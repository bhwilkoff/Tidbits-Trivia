using System;
using System.Collections.Generic;
using System.IO;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;
using Avalonia.VisualTree;
using System.Linq;
using Tidbits.App.Views;
using Tidbits.Core.Models;
using Tidbits.Core.Networking;
using Xunit;

namespace Tidbits.HeadlessTests;

/// The adversarial design pass (Archive Watch's method, ported): re-shoot EVERY
/// consumer surface and read the pixels hostilely. The lint and the layout tests
/// own "did a banned shape come back"; this owns "does it look designed".
///
/// Two widths on purpose. A view photographed alone at a generous size hides the
/// faults a host actually meets — `windows-owner-parity-2026-07-30`: render the
/// WHOLE shell at a NARROW width. 1180x760 is the app's own default window;
/// 900x680 is a laptop with the sidebar open.
[Collection("EnvSensitive")]
public class AdversarialShots
{
    private static string Dir()
    {
        var dir = Environment.GetEnvironmentVariable("TIDBITS_ADVERSARIAL")
                  ?? Path.Combine(AppContext.BaseDirectory, "adversarial");
        Directory.CreateDirectory(dir);
        return dir;
    }

    private static void Shoot(Control view, string name, int w, int h)
    {
        var win = new Window { Width = w, Height = h, Content = view };
        win.Show();
        Dispatcher.UIThread.RunJobs();
        // A second pump: content that builds on Loaded is not on the glass yet.
        Dispatcher.UIThread.RunJobs();
        AssertHasText(win, name);
        win.CaptureRenderedFrame()!.Save(Path.Combine(Dir(), $"{name}-{w}x{h}.png"));
        // An open window keeps animating (Quick Match's spinner) and starves later tests.
        win.Close();
        Dispatcher.UIThread.RunJobs();
    }

    /// A surface with no words on it was shot without its data, and its picture proves nothing.
    private static void AssertHasText(Window win, string name) =>
        Assert.True(win.GetVisualDescendants().OfType<TextBlock>()
            .Any(t => t.IsEffectivelyVisible && !string.IsNullOrWhiteSpace(t.Text)), $"{name} rendered no text");

    /// A night already on its first question. `Start()` is async and the Avalonia
    /// headless session runs the test ON the dispatcher thread, so blocking it
    /// with `.GetAwaiter().GetResult()` deadlocked — the run hung with no output
    /// and no failure, which reads exactly like a slow test.
    private static Tidbits.Core.Networking.LiveNightHost StartedHost(
        Tidbits.App.Services.GameData data)
    {
        var host = new Tidbits.Core.Networking.LiveNightHost(
            NightPlan.Quick, TriviaCategory.Named("mixed"), data.Provider, "Friday Pub Quiz");
        var t = System.Threading.Tasks.Task.Run(() => host.Start());
        t.Wait(TimeSpan.FromSeconds(30));
        return host;
    }

    private static LiveEvent AuthoredNight()
    {
        var qs = new List<Question>
        {
            new() { Id = "q1", Prompt = "Which Iron Age kingdom in western Anatolia minted some of the world's oldest coins?",
                    Options = new[] { "Lydia", "Phrygia", "Caria", "Lycia" }, CorrectIndex = 0, CategoryId = "history",
                    Difficulty = 3, Explanation = "Electrum coins, struck in Lydia around 600 BC." },
            new() { Id = "q2", Prompt = "Capital of Peru?", Options = new[] { "Lima", "Quito", "La Paz", "Bogota" },
                    CorrectIndex = 0, CategoryId = "geography", Difficulty = 2 },
            new() { Id = "q3", Prompt = "Who sang this?", Options = new[] { "Dolly Parton" }, CorrectIndex = 0,
                    CategoryId = "music", Difficulty = 3, Accepted = new[] { "Dolly Parton" } },
        };
        return new LiveEvent
        {
            Name = "Friday Pub Quiz",
            Rounds = new[]
            {
                new NightRound { Kind = GameMode.Classic, Count = qs.Count },
                new NightRound { Kind = GameMode.TypeAnswer, Count = 0 },
            },
            RoundQuestions = new[] { (IReadOnlyList<Question>)qs, Array.Empty<Question>() },
            RoundNotes = new[] { "Read the first one slowly.", "" },
            RoundTimers = new[] { 60, 0 },
        };
    }

    public static IEnumerable<object[]> Sizes => new[]
    {
        new object[] { 1180, 760 },   // the app's own default window
        new object[] { 900, 680 },    // a laptop with the sidebar open
    };

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Play(int w, int h) => Shoot(new PlayView(), "play", w, h);

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Create(int w, int h) => Shoot(new CreateView(), "create", w, h);

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Live_landing(int w, int h) => Shoot(new LiveView(), "live-landing", w, h);

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Live_builder_with_an_authored_round(int w, int h)
    {
        var view = new LiveView();
        var win = new Window { Width = w, Height = h, Content = view };
        win.Show();
        Dispatcher.UIThread.RunJobs();
        view.LoadEventForTesting(AuthoredNight());
        Dispatcher.UIThread.RunJobs();
        view.ExpandRoundForTesting(0);
        Dispatcher.UIThread.RunJobs();
        view.ScrollToRoundsForTesting();
        Dispatcher.UIThread.RunJobs();
        win.CaptureRenderedFrame()!.Save(Path.Combine(Dir(), $"live-builder-{w}x{h}.png"));
    }

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Join(int w, int h) => Shoot(new JoinPlayerView(), "join", w, h);

    // ---- The surfaces the rig had never rendered ------------------------------
    //
    // The first two passes shot Play, Live, Create and Join, and read those four
    // hostilely. ELEVEN other consumer views were never captured at all, so every
    // one of them "passed" by not being looked at — `hooks-are-coverage`. These
    // are the ones a player or host actually reaches.

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Records_with_history(int w, int h)
    {
        // Records binds to a RecordsViewModel, so it MUST be given one. Shot without
        // a DataContext every value on the page renders blank and the stat card reads
        // as three headings floating over nothing — which is a rig artifact, not a
        // defect, and §0 exists because I nearly filed it as one.
        Environment.SetEnvironmentVariable("TIDBITS_SEED_RECORDS", "24");
        try
        {
            var view = new RecordsView
            {
                DataContext = new Tidbits.App.ViewModels.RecordsViewModel(
                    Tidbits.App.Services.GameData.Shared.Value.Records),
            };
            Shoot(view, "records", w, h);
        }
        finally { Environment.SetEnvironmentVariable("TIDBITS_SEED_RECORDS", null); }
    }

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Leaderboard(int w, int h) => Shoot(new LeaderboardView(), "leaderboard", w, h);

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Settings(int w, int h) => Shoot(new SettingsView(), "settings", w, h);

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Quick_match(int w, int h)
    {
        // The searching screen; without a view model the page is blank.
        var client = new QuickMatchClient(new FirebaseRtdb(tokens: new MemoryTokenStore()));
        var vm = new Tidbits.App.ViewModels.QuickMatchViewModel(client, Tidbits.App.Services.GameData.Shared.Value);
        Shoot(new QuickMatchView { DataContext = vm }, "quickmatch", w, h);
    }

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Party(int w, int h) => Shoot(new PartyView(), "party", w, h);

    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Club_paywall(int w, int h) => Shoot(new ClubPaywallView(), "club-paywall", w, h);

    /// The HOST COCKPIT — the surface a host stares at all night, and the one the
    /// rig had never rendered. It needs a real LiveHostViewModel driven into play;
    /// with no DataContext it renders empty and reads as a pass (W20).
    [AvaloniaTheory]
    [MemberData(nameof(Sizes))]
    public void Live_cockpit(int w, int h)
    {
        var data = Tidbits.App.Services.GameData.FromDirectory(
            Path.Combine(AppContext.BaseDirectory, "Data"));
        var host = StartedHost(data);
        var view = new LiveCockpitView { DataContext = new Tidbits.App.ViewModels.LiveHostViewModel(host) };
        Shoot(view, "live-cockpit", w, h);
    }

    /// The PROJECTOR output. Its own aspect: a room sees 16:9, not a laptop window.
    [AvaloniaTheory]
    [InlineData(1280, 720)]
    public void Projector(int w, int h)
    {
        var data = Tidbits.App.Services.GameData.FromDirectory(
            Path.Combine(AppContext.BaseDirectory, "Data"));
        var host = StartedHost(data);
        var view = new ProjectorView { DataContext = new Tidbits.App.ViewModels.LiveHostViewModel(host) };
        Shoot(view, "projector", w, h);
    }
}
