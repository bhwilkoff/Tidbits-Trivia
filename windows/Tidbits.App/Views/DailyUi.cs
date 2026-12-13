using System;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Tidbits.App.Services;
using Tidbits.Core.Store;

namespace Tidbits.App.Views;

/// Shared chrome for the Daily Tidbit: ONE row builder used by both the Play home
/// (today only) and the Previous Tidbits archive (the past two weeks).
///
/// Why the split: the Play home used to render all 14 days inline, which read as
/// "fourteen Dailies" and buried Quick Play. Every other platform shows today's
/// Tidbit as a single card with the archive behind a link (R-HOME-1: the home is a
/// single obvious action, not a list of everything the app can do).
public static class DailyUi
{
    /// One day's row. `heroToday` styling is reserved for an unplayed today, so the
    /// card the player should act on is the only bright thing on the panel.
    public static Border BuildRow(DateTime date, string todayKey, DailyLog log, Action<string> onPlay)
    {
        var day = QuestionProvider.DayKey(date);
        bool isToday = day == todayKey;
        var result = log.Result(day);
        var label = isToday ? "Today" : date.ToString("ddd, MMM d");
        bool heroToday = isToday && result is null;

        // Yellow, not coral. Coral here made TWO full-width coral bands on Play — the
        // Quick Play hero and this — so the page had two primaries, against R-HOME-1. The
        // hero is a die-cut pop card; any other day is a quiet ledger row.
        var row = new Border { Classes = { heroToday ? "pop" : "row" }, Margin = new Avalonia.Thickness(0, 0, heroToday ? 4 : 0, 6) };
        if (heroToday) row.Back(Services.Tok.Yellow);
        var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto") };
        var labelBlock = new TextBlock
        {
            Text = label,
            FontWeight = FontWeight.SemiBold,
            VerticalAlignment = VerticalAlignment.Center,
            TextWrapping = TextWrapping.Wrap,
        };
        if (heroToday)
        {
            // "Today" alone told a new player nothing — not what a Tidbit is, not that
            // the set is shared, not that a streak exists, all of which the Mac card
            // says. Windows submits to the same global board, so it can say the same.
            var stack = new StackPanel { Spacing = 2, VerticalAlignment = VerticalAlignment.Center };
            stack.Children.Add(labelBlock);
            stack.Children.Add(new TextBlock
            {
                Text = "7 questions. Everyone gets the same set. Keep your streak.",
                [Services.TextScale.BaseSizeProperty] = 13d,
                TextWrapping = TextWrapping.Wrap,
            });
            grid.Children.Add(stack);
        }
        else grid.Children.Add(labelBlock);

        if (result is not null)
        {
            var done = new TextBlock
            {
                Text = $"{result.Correct}/{result.Total} · {result.Score} pts",
                VerticalAlignment = VerticalAlignment.Center,
                [Services.TextScale.BaseSizeProperty] = 13d,
                Margin = new Avalonia.Thickness(12, 0, 0, 0),
                Classes = { "soft" },
            };
            Grid.SetColumn(done, 1);
            grid.Children.Add(done);
        }
        else
        {
            // An accent button on an ACCENT surface disappears — brand coral on brand coral.
            // On the hero row use the inverse treatment (white chip, coral label); elsewhere
            // the row is neutral, so the normal accent CTA is right.
            var play = new Button
            {
                Content = isToday ? "Play today's Tidbit" : "Play",
                Padding = new Avalonia.Thickness(16, 8),
                Margin = new Avalonia.Thickness(12, 0, 0, 0),
                VerticalAlignment = VerticalAlignment.Center,
            };
            // On the yellow card the brand coral CTA is legible and is the page's
            // single primary, so the white-chip inverse this used to need is gone.
            play.Classes.Add("accent");
            play.Click += (_, _) => onPlay(day);
            Grid.SetColumn(play, 1);
            grid.Children.Add(play);
        }
        // The yellow card is a light island (DARK-MODE-DESIGN §12.3): ink stays ink on it.
        row.Child = heroToday ? Services.Tok.Light(grid) : grid;
        return row;
    }

    /// The archive body: yesterday backwards. Past days stay playable (the day key seeds
    /// the pick deterministically) and never bump the streak — RecordsStore enforces that.
    public static Control BuildArchiveList(DailyLog log, Action<string> onPlay)
    {
        var today = QuestionProvider.DayKey();
        var panel = new StackPanel { Spacing = 0, MinWidth = 360 };
        for (int i = 1; i < 14; i++)
            panel.Children.Add(BuildRow(DateTime.Now.Date.AddDays(-i), today, log, onPlay));
        return new ScrollViewer { Content = panel, MaxHeight = 420 };
    }
}
