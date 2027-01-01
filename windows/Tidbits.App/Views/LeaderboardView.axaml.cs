using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using Avalonia.Interactivity;
using FluentAvalonia.UI.Controls;
using Tidbits.App.ViewModels;
using Tidbits.Core.Models;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Tidbits.Core.Networking;

using Tidbits.App.Services;

namespace Tidbits.App.Views;

public partial class LeaderboardView : UserControl
{
    private static readonly HttpClient Http = Client();

    private static HttpClient Client()
    {
        var http = Tidbits.Core.AppHome.Client();
        http.Timeout = TimeSpan.FromSeconds(12);
        return http;
    }

    /// The signed-in player's uid, to highlight their own row (null when signed out).
    public string? MyUid { get; set; }

    /// The player's private friend list — leads the board with a "Friends" section.
    public IReadOnlyList<PlayerIdentity.Friend> Friends { get; set; } = new List<PlayerIdentity.Friend>();

    /// Fetch + render on load. Tests set this false to render deterministically
    /// (the async network fetch would otherwise race a manual Render).
    public bool AutoLoad { get; set; } = true;

    public LeaderboardView()
    {
        InitializeComponent();
        Loaded += async (_, _) =>
        {
            if (AutoLoad) await LoadAsync();
            await RunDuelHooks();
        };
    }

    private async System.Threading.Tasks.Task LoadAsync()
    {
        Body.Children.Clear();
        Body.Children.Add(new TextBlock { Text = "Loading standings…", Opacity = 0.6 });

        try { Friends = Services.GameData.Shared.Value.Friends.All; } catch { }
        try { MyUid ??= Services.GameData.Shared.Value.Rtdb.Uid; } catch { }
        Render(await LeaderboardApi.LoadAsync(Http));
    }

    /// Populate the board from loaded data (extracted so it's testable without a
    /// network fetch). Marks the champion (#1) and the signed-in player's row.
    public void Render(LeaderboardData data)
    {
        Body.Children.Clear();
        if (data.IsEmpty)
        {
            Body.Children.Add(new TextBlock
            {
                Text = "No standings yet — play a live Tidbits night and you'll appear here.",
                Opacity = 0.7, TextWrapping = TextWrapping.Wrap,
            });
            return;
        }

        // L5 social graph: a "Friends" section — your added people, ranked by their
        // standing on the (already-public) overall board; "—" if not yet ranked.
        if (Friends.Count > 0)
        {
            var scoreByUid = data.Overall.ToDictionary(r => r.Uid, r => r.Score);
            var rows = Friends
                .Select(f => new LeaderboardRow { Uid = f.Uid, Name = f.Name, Score = scoreByUid.GetValueOrDefault(f.Uid, -1) })
                .OrderByDescending(r => r.Score)
                .ToList();
            Body.Children.Add(Section("Friends", rows, showChampion: false));
        }

        Body.Children.Add(Section($"{data.Season} · Overall", data.Overall));
        foreach (var v in data.Venues)
            Body.Children.Add(Section(v.Name, v.Rows));
    }

    // MARK: Async friend duels (2.24)

    /// Open the duels surface: incoming challenges + my active/finished duels,
    /// fetched from the shared RTDB. Accept clears an invite; Play runs the frozen set.
    private async void OnDuels(object? sender, RoutedEventArgs e)
    {
        var g = Services.GameData.Shared.Value;
        var dialog = new FAContentDialog { Title = "Duels", CloseButtonText = "Done" };
        dialog.Content = new TextBlock { Text = "Loading…", Opacity = 0.6 };
        var showing = dialog.ShowAsync();

        try
        {
            var mine = await g.Duels.Mine(g.Rtdb);
            var inbox = await g.Duels.Inbox(g.Rtdb);
            dialog.Content = DuelsUi.BuildPanel(mine, inbox,
                onAccept: async id => { await g.Duels.Accept(g.Rtdb, id); },
                onPlay: id => { dialog.Hide(); _ = PlayDuel(id); },
                friends: g.Friends.All,
                onChallenge: f => { dialog.Hide(); _ = ChallengeFriend(f); });
        }
        catch { dialog.Content = new TextBlock { Text = "Couldn't reach duels — check your connection.", TextWrapping = TextWrapping.Wrap }; }
        await showing;
    }

    /// Load a duel's frozen set, play it, and submit the score on finish.
    private async System.Threading.Tasks.Task PlayDuel(string id)
    {
        var g = Services.GameData.Shared.Value;
        var duel = await g.Duels.Load(g.Rtdb, id);
        var questions = DuelStore.QuestionsOf(duel);
        if (questions.Count == 0) return;

        var engine = g.NewEngine(soloClock: false);
        var vm = new GameViewModel(engine, g.Records);
        vm.Closed += () => DuelGameHost.Content = null;
        vm.Finished += () => { _ = g.Duels.Submit(g.Rtdb, id, g.PlayerName, vm.Summary.Correct); };
        DuelGameHost.Content = new GameView { DataContext = vm };
        engine.StartCustom(Tidbits.Core.Models.GameMode.Classic, TriviaCategory.Named("mixed"), questions);
    }

    /// Duels had no way in from a harness, so the surface was untested and the
    /// `duels/$id` read rule could not be re-verified in-app. These two hooks are the
    /// coverage (no-ops in production).
    private bool _duelHooksRan;
    private async System.Threading.Tasks.Task RunDuelHooks()
    {
        if (_duelHooksRan) return;
        _duelHooksRan = true;
        if (Services.LaunchHooks.DuelChallenge is { Length: > 0 } uid)
        {
            var g = Services.GameData.Shared.Value;
            var id = await g.Duels.Challenge(g.Rtdb, new PlayerIdentity.Friend { Uid = uid, Name = "QA friend" },
                                             g.PlayerName, await g.Provider.Questions(TriviaCategory.Named("mixed"), 6));
            Services.LaunchHooks.Diag($"duel challenge: id={id ?? "(none)"} me={g.Rtdb.Uid ?? "(none)"} vs={uid}");
        }
        if (Services.LaunchHooks.Duels) await System.Threading.Tasks.Task.Delay(600).ContinueWith(_ =>
            Avalonia.Threading.Dispatcher.UIThread.Post(() => OnDuels(this, new RoutedEventArgs())));
    }

    /// Challenge a friend to a fresh 6-question set.
    public async System.Threading.Tasks.Task ChallengeFriend(PlayerIdentity.Friend friend)
    {
        var g = Services.GameData.Shared.Value;
        var questions = await g.Provider.Questions(TriviaCategory.Named("mixed"), 6);
        if (questions.Count == 0) return;
        await g.Duels.Challenge(g.Rtdb, friend, g.PlayerName, questions);
    }

    private Control Section(string title, IReadOnlyList<LeaderboardRow> rows, bool showChampion = true)
    {
        var panel = new StackPanel { Spacing = 6 };
        panel.Children.Add(new TextBlock { Text = title, [Services.TextScale.BaseSizeProperty] = 18d, FontWeight = FontWeight.Bold, Margin = new Avalonia.Thickness(0, 6, 0, 2) });
        if (rows.Count == 0)
        {
            panel.Children.Add(new TextBlock { Text = "No standings yet.", Classes = { "soft" } });
            return panel;
        }

        for (int i = 0; i < Math.Min(25, rows.Count); i++)
        {
            var r = rows[i];
            bool me = r.Uid is not null && r.Uid == MyUid;
            bool champ = i == 0 && showChampion;
            // Your own row wears the die-cut edge; everyone else is a quiet ledger row.
            var row = new Border { Classes = { "row" } };
            if (me) { row.BorderThickness = new Avalonia.Thickness(2.5); row.Edge(Tok.Border); }
            var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("Auto,*,Auto") };
            var rank = new TextBlock { Text = $"{i + 1}", FontWeight = FontWeight.Black, MinWidth = 28, Margin = new Avalonia.Thickness(0, 0, 6, 0) };
            if (!champ) rank.Classes.Add("soft");
            grid.Children.Add(rank);
            var nameStack = new WrapPanel { ItemSpacing = 8, VerticalAlignment = VerticalAlignment.Center };
            nameStack.Children.Add(new TextBlock { Text = r.Name, FontWeight = FontWeight.SemiBold, VerticalAlignment = VerticalAlignment.Center, TextWrapping = TextWrapping.Wrap });
            if (me) nameStack.Children.Add(Chip("YOU"));
            if (champ) nameStack.Children.Add(Chip("CHAMPION"));
            Grid.SetColumn(nameStack, 1);
            grid.Children.Add(nameStack);
            var score = new TextBlock { Text = r.Score < 0 ? "—" : r.Score.ToString(), FontWeight = FontWeight.Black, VerticalAlignment = VerticalAlignment.Center, Margin = new Avalonia.Thickness(12, 0, 0, 0) };
            Grid.SetColumn(score, 2);
            grid.Children.Add(score);
            row.Child = grid;
            panel.Children.Add(row);
        }
        return panel;
    }

    private static Control Chip(string text) => new TextBlock
    {
        Text = text, [Services.TextScale.BaseSizeProperty] = 11d, FontWeight = FontWeight.Black, VerticalAlignment = VerticalAlignment.Center,
    }.Fg(Tok.CoralText);
}
