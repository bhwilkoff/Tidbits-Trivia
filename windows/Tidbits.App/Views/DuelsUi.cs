using System;
using System.Collections.Generic;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Tidbits.Core.Networking;

using Tidbits.App.Services;

namespace Tidbits.App.Views;

/// The async-duels presentation (2.24): a "your turn / waiting / won / lost"
/// list + an inbox of incoming challenges. Static builders so the panel renders
/// from injected data in a headless test (the DuelStore network fetch wires in
/// separately).
public static class DuelsUi
{
    /// The outcome line and its TEXT colour token (a pop as text uses its *Text variant).
    public static (string label, string color) OutcomeChip(DuelSummary d) => d.Outcome switch
    {
        DuelOutcome.YourTurn => ("Your turn", Tok.CoralText),
        DuelOutcome.WaitingOnThem => ($"Waiting on {d.OppName}", Tok.InkSoft),
        DuelOutcome.YouWon => ($"You won {d.MyScore}–{d.OppScore}", Tok.MintText),
        DuelOutcome.YouLost => ($"You lost {d.MyScore}–{d.OppScore}", Tok.CoralText),
        _ => ($"Tie {d.MyScore}–{d.OppScore}", Tok.InkSoft),
    };

    /// The full panel: incoming challenges (inbox) + my active/finished duels.
    /// `onAccept(id)` / `onPlay(id)` fire the actions; either may be null in tests.
    public static Control BuildPanel(IReadOnlyList<DuelSummary> mine, IReadOnlyList<DuelInvite> inbox,
        Action<string>? onAccept = null, Action<string>? onPlay = null,
        IReadOnlyList<PlayerIdentity.Friend>? friends = null, Action<PlayerIdentity.Friend>? onChallenge = null)
    {
        var root = new StackPanel { Spacing = 14, MinWidth = 300 };

        if (friends is { Count: > 0 } && onChallenge is not null)
        {
            root.Children.Add(Header("Challenge a friend"));
            foreach (var f in friends)
            {
                var friend = f;
                var card = Card();
                var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto") };
                grid.Children.Add(new TextBlock { Text = friend.Name, VerticalAlignment = VerticalAlignment.Center, FontWeight = FontWeight.SemiBold, TextWrapping = TextWrapping.Wrap });
                var btn = new Button { Content = "Challenge", Padding = new Avalonia.Thickness(14, 6), Margin = new Avalonia.Thickness(12, 0, 0, 0) };
                btn.Click += (_, _) => onChallenge(friend);
                Grid.SetColumn(btn, 1);
                grid.Children.Add(btn);
                card.Child = grid;
                root.Children.Add(card);
            }
        }

        if (inbox.Count > 0)
        {
            root.Children.Add(Header($"Challenges ({inbox.Count})"));
            foreach (var inv in inbox)
            {
                var id = inv.Id;
                var card = Card();
                var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto") };
                grid.Children.Add(new TextBlock { Text = $"{inv.FromName} challenged you", VerticalAlignment = VerticalAlignment.Center, FontWeight = FontWeight.SemiBold, TextWrapping = TextWrapping.Wrap });
                var accept = new Button { Content = "Accept", Padding = new Avalonia.Thickness(14, 6), Margin = new Avalonia.Thickness(12, 0, 0, 0) };
                accept.Click += (_, _) => onAccept?.Invoke(id);
                Grid.SetColumn(accept, 1);
                grid.Children.Add(accept);
                card.Child = grid;
                root.Children.Add(card);
            }
        }

        root.Children.Add(Header("Your duels"));
        if (mine.Count == 0)
        {
            root.Children.Add(new TextBlock { Text = "No duels yet — challenge a friend from the leaderboard.", Classes = { "soft" }, TextWrapping = TextWrapping.Wrap });
            return new ScrollViewer { Content = root, MaxHeight = 520 };
        }

        foreach (var d in mine)
        {
            var duel = d;
            var (label, color) = OutcomeChip(d);
            var card = Card();
            var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto") };
            var left = new StackPanel { Spacing = 2, VerticalAlignment = VerticalAlignment.Center };
            left.Children.Add(new TextBlock { Text = $"vs {d.OppName}", FontWeight = FontWeight.SemiBold });
            left.Children.Add(new TextBlock { Text = label, [Services.TextScale.BaseSizeProperty] = 12d, FontWeight = FontWeight.SemiBold, TextWrapping = TextWrapping.Wrap }.Fg(color));
            grid.Children.Add(left);
            if (d.Outcome == DuelOutcome.YourTurn)
            {
                var play = new Button { Content = "Play", Padding = new Avalonia.Thickness(16, 6), Classes = { "accent" }, Margin = new Avalonia.Thickness(12, 0, 0, 0) };
                play.Click += (_, _) => onPlay?.Invoke(duel.Id);
                Grid.SetColumn(play, 1);
                grid.Children.Add(play);
            }
            card.Child = grid;
            root.Children.Add(card);
        }
        return new ScrollViewer { Content = root, MaxHeight = 520 };
    }

    private static TextBlock Header(string t) => new() { Text = t, [Services.TextScale.BaseSizeProperty] = 16d, FontWeight = FontWeight.Bold };

    private static Border Card() => new() { Classes = { "row" } };
}
