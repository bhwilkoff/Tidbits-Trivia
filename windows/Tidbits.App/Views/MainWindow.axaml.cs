using System;
using Avalonia;
using System.Linq;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.VisualTree;
using CommunityToolkit.Mvvm.Input;
using FluentAvalonia.UI.Controls;
using Tidbits.App.ViewModels;

namespace Tidbits.App.Views;

public partial class MainWindow : Window
{
    public MainWindow()
    {
        InitializeComponent();
        // The pane is sized for 100% text; grow it with the Windows Text size.
        void SizePane() => Nav.OpenPaneLength = 220 * Services.TextScale.Factor;
        SizePane();
        Services.TextScale.Changed += SizePane;
        Closed += (_, _) => Services.TextScale.Changed -= SizePane;
        // In Opened, NOT the constructor: a Window has no platform handle until it is
        // opening, so `Screens` is null in the ctor and the clamp silently did nothing.
        // It shipped looking correct — the code was there, the unit test passed, and the
        // window still hung off the right of the display.
        Opened += (_, _) => ClampToScreen();

        Loaded += (_, _) =>
        {
            // The account was never bootstrapped at launch (nothing called it), so a
            // signed-in player read "Playing on this device only" after every relaunch and
            // no game could reach the profile. Headless tests never raise Loaded on the shell.
            _ = BootstrapAccount();
            if (Nav.SelectedItem is null && Nav.MenuItems.Count > 0)
                Nav.SelectedItem = Nav.MenuItems[0];
            // Render the landing surface DIRECTLY rather than waiting for SelectionChanged.
            // FANavigationView can settle on the first item on its own without ever raising
            // the event, which left the detail pane blank until the user clicked the sidebar.
            // TIDBITS_TAB=play|records|leaderboard|create|live — open a section on
            // launch, the Windows mirror of Apple's DebugHooks.initialTab and
            // Android's tidbits_tab. Windows had NO navigation hook at all: it was
            // only ever driven by the headless Avalonia tests, which construct a
            // view in-process and never navigate the real shell. So a harness on a
            // real desktop could launch the app and nothing else, and every
            // "records" or "create" assertion was really grading the Play screen.
            // TIDBITS_LIVE_HOST / _NIGHT_HOST / _LIVE_JOIN all live on the Live
            // section, so any of them implies that tab. A harness that asked to host
            // or join and silently got the Play screen would grade the Play screen.
            // The QA banner, before anything else: if a later step throws, the device
            // should still say what it was asked to test rather than looking idle.
            if (Services.LaunchHooks.QaLabel is { } qa)
            {
                QaBannerText.Text = qa;
                QaBanner.IsVisible = true;
            }

            var startTab = Services.LaunchHooks.Tab
                ?? (Services.LaunchHooks.LiveHost is not null
                    || Services.LaunchHooks.NightHost
                    || Services.LaunchHooks.LiveJoin is not null
                    || Program.LaunchPackage is not null ? "live" : null);
            var tags = Nav.MenuItems.OfType<FANavigationViewItem>().ToList();
            var wanted = tags.FirstOrDefault(i =>
                string.Equals(i.Tag as string, startTab, StringComparison.OrdinalIgnoreCase));
            if (wanted is not null)
                Nav.SelectedItem = wanted;

            if (ContentHost.Content is null)
                Navigate((Nav.SelectedItem as FANavigationViewItem)?.Tag as string ?? "play");
            // Deep-link inbox: route a launch URL once shown (external entry points
            // never touch the nav directly — they land here and the root consumes them).
            var target = Tidbits.Core.Networking.DeepLink.Parse(Program.LaunchUrl ?? Services.LaunchHooks.DeepLink);   // the hook stands in for a protocol launch
            Route(target);
            // TIDBITS_SETTINGS / TIDBITS_PAYWALL — open those surfaces on launch. Both
            // are reachable only by a click otherwise, so neither could be photographed
            // on a real machine; the paywall in particular is the surface carrying the
            // renewal disclosure and the Terms/Privacy links.
            if (Services.LaunchHooks.Settings)
            {
                Nav.IsSettingsVisible = true;
                Navigate("settings");
            }
            else if (Services.LaunchHooks.Paywall)
            {
                Navigate("settings");
                if (ContentHost.Content is SettingsView sv) _ = sv.ShowClubAsync();
            }

            // First-run walkthrough (macOS parity). After routing, so a deep link still lands
            // where it should and the dialog simply sits over it.
            _ = OnboardingDialog.ShowIfFirstRunAsync();
        };

        // App-level accelerators — the Windows twin of the macOS menu commands (Ctrl+N new
        // game, Ctrl+, settings). Windows users reach for these; without them the app is
        // pointer-only for its two most common verbs.
        KeyBindings.Add(new KeyBinding
        {
            Gesture = new KeyGesture(Key.N, KeyModifiers.Control),
            Command = new RelayCommand(() => Select("play")),
        });
        KeyBindings.Add(new KeyBinding
        {
            Gesture = new KeyGesture(Key.OemComma, KeyModifiers.Control),
            Command = new RelayCommand(() => { Nav.IsSettingsVisible = true; Navigate("settings"); }),
        });
    }

    /// Open Settings from anywhere in the shell — the sign-in banner on Records
    /// needs the same door Ctrl+, uses (`settings-is-where-accounts-live`).
    public void ShowSettings()
    {
        Nav.IsSettingsVisible = true;
        Navigate("settings");
    }

    /// Shrink the startup size to fit the display it opens on.
    ///
    /// The window asks for 1180x760, matching the Mac's `.defaultSize`. But AppKit
    /// silently shrinks a window that does not fit the visible frame and Avalonia does
    /// not, so the same numbers behave differently on the two platforms: on the dev box
    /// — a 1080x1920 portrait display — the window opened 1180 wide and ~100px of it,
    /// including the right edge of every screen, was off the display. Measured, not
    /// guessed: the harness reads the window rect off the box and it came back 1.8%
    /// wider than the screen.
    ///
    /// This matters well beyond one rotated monitor. 1366x768 is the most common
    /// Windows 10 laptop resolution there is, and 760 plus a title bar does not fit in
    /// 768 either — so the bottom of every screen was cut off on the cheapest hardware
    /// the app targets, which is exactly the hardware least likely to be tested on.
    ///
    /// WorkingArea, not Bounds: it excludes the taskbar, which is what actually
    /// constrains a window. MinWidth/MinHeight still win — below those the layout
    /// itself breaks, and a window with a scrollbar beats a window with no content.
    /// True once the clamp has actually run WITH a screen in hand. Exists because the
    /// bug was not bad arithmetic, it was arithmetic that never executed: no size
    /// assertion can tell a correct clamp from a skipped one on a display roomy enough
    /// to fit the asked-for size, which is every CI runner.
    public bool ClampApplied { get; private set; }

    private void ClampToScreen()
    {
        var screen = Screens?.ScreenFromWindow(this)
                     ?? Screens?.Primary
                     ?? Screens?.All.FirstOrDefault();
        if (screen is null) return;

        // ScreenFromWindow first: on a multi-monitor desk the window opens on whichever
        // display Windows put it on, which is not necessarily the primary one.

        var area = screen.WorkingArea;
        var scale = screen.Scaling <= 0 ? 1.0 : screen.Scaling;
        // WorkingArea is in PHYSICAL pixels; Width/Height are logical units.
        var maxW = area.Width / scale;
        var maxH = area.Height / scale;

        Width = Math.Max(MinWidth, Math.Min(Width, maxW));
        Height = Math.Max(MinHeight, Math.Min(Height, maxH));

        // Size alone is not enough, and this is the half that actually cut content off.
        // Windows CASCADES each new window down and to the right — measured across six
        // launches on the dev box, the left edge stepped 26, 52, 104, 156, 208, 260px. A
        // window as wide as the screen hangs off it at ANY offset, so a correct size clamp
        // still left 200px of the app past the right edge. That is what the screenshot
        // showed: QUICK PLAY, "Play today's Tidbit" and the whole Trivia Night row running
        // off the edge on a build whose size clamp was working.
        //
        // WindowStartupLocation=CenterScreen in the XAML is what actually removes the
        // cascade; this stays as the safety net. Clamping alone was not enough on its own
        // — measured over three launches it corrected one and missed two, because Windows
        // repositions the window AFTER Opened fires, so the clamp ran and the cascade then
        // moved it anyway. Centring decides the position before that race exists.
        var pos = Position;
        var w = (int)Math.Round(Width * scale);
        var h = (int)Math.Round(Height * scale);
        var x = Math.Max(area.X, Math.Min(pos.X, area.X + area.Width - w));
        var y = Math.Max(area.Y, Math.Min(pos.Y, area.Y + area.Height - h));
        if (x != pos.X || y != pos.Y)
            Position = new PixelPoint(x, y);

        ClampApplied = true;
    }

    /// Select a nav item by tag (keeps the sidebar highlight and the content in step).
    private void Select(string tag)
    {
        foreach (var item in Nav.MenuItems.OfType<FANavigationViewItem>())
            if (item.Tag as string == tag) { Nav.SelectedItem = item; return; }
        Navigate(tag);
    }

    /// Select the nav tab a deep link routes to (no-op for None).
    private static async System.Threading.Tasks.Task BootstrapAccount()
    {
        var a = Services.GameData.Shared.Value.Account;
        await a.Bootstrap();
        if (Services.LaunchHooks.ProfileName is { Length: > 0 } name)
        {
            await a.Rename(name);
            Services.LaunchHooks.Diag($"profile rename: id={a.ProfileId ?? "(none)"} name={a.Profile?.Name} error={a.LastRecordError ?? "none"}");
        }
    }

    public void Route(Tidbits.Core.Networking.DeepLinkTarget target)
    {
        if (target.Kind == Tidbits.Core.Networking.DeepLinkKind.None) return;
        foreach (var item in Nav.MenuItems.OfType<FANavigationViewItem>())
            if (item.Tag as string == target.NavTag) { Nav.SelectedItem = item; break; }
        // 3.37: a /live/<code> link JOINS that room — the code had been parsed and dropped,
        // so a Windows player who tapped a shared link landed on the Live tab's form.
        if (target.Kind == Tidbits.Core.Networking.DeepLinkKind.Live && target.Code is { Length: > 0 } code)
        {
            Avalonia.Threading.Dispatcher.UIThread.Post(() =>
            {
                if (LiveSurface is { } lv) lv.JoinFromLink(code);
            }, Avalonia.Threading.DispatcherPriority.Background);
        }
    }

    private void OnNavSelectionChanged(object? sender, FANavigationViewSelectionChangedEventArgs e)
    {
        string tag = e.IsSettingsSelected
            ? "settings"
            : (e.SelectedItem as FANavigationViewItem)?.Tag as string ?? "play";
        Navigate(tag);
    }

    // ---- WINDOWS-DESIGN §6.2: the menu bar --------------------------------
    //
    // Every item routes to the SAME handler the on-screen control uses, through
    // each view's RunCommand. The menu therefore cannot drift from the surface,
    // which is §B2.5's rule on the Mac and the same rule here.

    /// The Live builder, if it is the surface on screen.
    private LiveView? LiveSurface => ContentHost.Content as LiveView;

    /// The cockpit, wherever it is: the Live page hosts it once a night starts.
    private LiveCockpitView? CockpitSurface =>
        ContentHost.Content as LiveCockpitView
        ?? (ContentHost.Content as Control)?.GetVisualDescendants().OfType<LiveCockpitView>().FirstOrDefault();

    private void EnsureLive()
    {
        if (LiveSurface is null && CockpitSurface is null) { Nav.SelectedItem = null; Navigate("live"); }
    }

    private void OnMenuQuickPlay(object? s, RoutedEventArgs e) => Navigate("play");
    private void OnMenuNewEvent(object? s, RoutedEventArgs e) { Navigate("live"); }
    private void OnMenuJoin(object? s, RoutedEventArgs e) => Navigate("play");
    private void OnMenuSaveEvent(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("saveEvent"); }
    private void OnMenuImportEvent(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("importEvent"); }
    private void OnMenuImportQuestions(object? s, RoutedEventArgs e) { Navigate("create"); }
    private void OnMenuExportPackage(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("exportPackage"); }
    private void OnMenuExportEvent(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("exportEvent"); }
    private void OnMenuExportCsv(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("exportEvent"); }
    private void OnMenuExportGift(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("exportEvent"); }
    private void OnMenuPrintPack(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("printPack"); }
    private void OnMenuPrintSheets(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("printSheets"); }
    private void OnMenuExit(object? s, RoutedEventArgs e) => Close();

    private void OnMenuAddRound(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("addRound"); }
    private void OnMenuAddAudioRound(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("addRound"); }
    private void OnMenuAddVideoRound(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("addRound"); }
    private void OnMenuAddBoardRound(object? s, RoutedEventArgs e) { EnsureLive(); LiveSurface?.RunCommand("addRound"); }
    private void OnMenuHostLive(object? s, RoutedEventArgs e) { EnsureLive(); }

    private void OnMenuReveal(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("reveal");
    private void OnMenuNext(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("next");
    private void OnMenuPrevious(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("previous");
    private void OnMenuLock(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("lock");
    private void OnMenuSkip(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("skip");
    private void OnMenuAdd30(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("add30");
    private void OnMenuAdd15(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("add15");
    private void OnMenuClearTimer(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("clearTimer");
    private void OnMenuStandings(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("hold");
    private void OnMenuProjector(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("projector");
    private void OnMenuEndNight(object? s, RoutedEventArgs e) => CockpitSurface?.RunCommand("endNight");

    private void OnMenuViewPlay(object? s, RoutedEventArgs e) => Navigate("play");
    private void OnMenuViewRecords(object? s, RoutedEventArgs e) => Navigate("records");
    private void OnMenuViewLeaderboard(object? s, RoutedEventArgs e) => Navigate("leaderboard");
    private void OnMenuViewCreate(object? s, RoutedEventArgs e) => Navigate("create");
    private void OnMenuViewLive(object? s, RoutedEventArgs e) => Navigate("live");
    private void OnMenuViewSettings(object? s, RoutedEventArgs e) => ShowSettings();

    private async void OnMenuHelpWeb(object? s, RoutedEventArgs e)
    {
        if (Launcher is { } l) await l.LaunchUriAsync(new Uri("https://tidbitstrivia.com"));
    }
    private void OnMenuAbout(object? s, RoutedEventArgs e) => ShowSettings();

    /// Swap the detail pane. Only the section-frame fallback needs the view model, so a
    /// missing DataContext must never cost the app its whole right-hand side.
    private void Navigate(string tag)
    {
        // Play + Records are real surfaces now; the other tabs are still frames.
        if (tag == "play")
        {
            ContentHost.Content = new PlayView();
        }
        else if (tag == "records")
        {
            ContentHost.Content = new RecordsView
            {
                DataContext = new RecordsViewModel(Services.GameData.Shared.Value.Records),
            };
        }
        else if (tag == "leaderboard")
        {
            ContentHost.Content = new LeaderboardView();
        }
        else if (tag == "create")
        {
            ContentHost.Content = new CreateView();
        }
        else if (tag == "settings")
        {
            ContentHost.Content = new SettingsView();
        }
        else if (tag == "live")
        {
            ContentHost.Content = new LiveView();
        }
        else if (DataContext is MainWindowViewModel vm && vm.Sections.TryGetValue(tag, out var section))
        {
            ContentHost.Content = new SectionFrameView { DataContext = section };
        }
    }
}
