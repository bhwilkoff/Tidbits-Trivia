using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Threading.Tasks;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using FluentAvalonia.UI.Controls;
using Tidbits.App.Services;
using Tidbits.App.ViewModels;
using Tidbits.Core.Models;
using Tidbits.Core.Networking;
using Tidbits.Core.Store;

namespace Tidbits.App.Views;

/// "See how the world did" on the results of today's Daily — the Windows view of the
/// board (docs/DAILY-BOARD-CONTRACT.md), with the same parts in the same order as
/// Core/Views/DailyBoardContent.swift. It handles its own click, so the results screen
/// only places it.
public sealed class DailyBoardButton : Button
{
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(15) };

    protected override Type StyleKeyOverride => typeof(Button);

    public DailyBoardButton()
    {
        Content = "See how the world did";
        HorizontalAlignment = HorizontalAlignment.Stretch;
        HorizontalContentAlignment = HorizontalAlignment.Center;
        Padding = new Thickness(0, 13);
        Click += async (_, _) => await ShowAsync();
    }

    private async Task ShowAsync()
    {
        if (DataContext is not GameViewModel vm) return;
        var summary = vm.Summary;
        var day = QuestionProvider.DayKey();
        var qids = GameData.Shared.Value.Sources.Corpus.DailyIds(day, "mixed", GameMode.Daily.QuestionCount());
        var marks = DailyBoardApi.Marks(summary.Answered, qids);

        var host = new ContentControl();
        var dialog = new FAContentDialog
        {
            Title = "Daily · " + (DateOnly.TryParse(day, System.Globalization.CultureInfo.InvariantCulture, out var date)
                ? date.ToString("ddd, MMM d") : day),
            CloseButtonText = "Done",
            Content = new ScrollViewer { Content = host, MaxHeight = 460, Width = 420 },
        };

        async void Load()
        {
            host.Content = new ProgressBar { IsIndeterminate = true, Margin = new Thickness(0, 24) };
            var (reached, board) = await DailyBoardApi.LoadAsync(Http, day);
            host.Content = DailyBoardUi.Build(reached, board, summary.Score, marks, Load);
        }

        Load();
        await dialog.ShowAsync();
    }
}

/// The board's rendering, separate from the fetch so a headless test can build each state.
public static class DailyBoardUi
{
    public static Control Build(bool reached, DailyBoardApi.Board? board, int myScore, string marks, Action retry)
    {
        var root = new StackPanel { Spacing = 10, Margin = new Thickness(0, 0, 14, 0) };
        root.Children.Add(Line($"{myScore}", "view-heading"));

        if (!reached)
        {
            root.Children.Add(Line("Couldn't load the board. Check your connection."));
            var again = new Button { Content = "Try again", HorizontalAlignment = HorizontalAlignment.Center };
            again.Click += (_, _) => retry();
            root.Children.Add(again);
            return root;
        }
        if (board is null || board.N == 0)
        {
            root.Children.Add(Line("You're among the first today.", "section-header"));
            root.Children.Add(Line("The board refreshes every hour.", "soft"));
            return root;
        }

        if (DailyBoardApi.Percentile(board.Hist, myScore) is { } pct)
            root.Children.Add(Line($"You beat {pct}% of {board.N:N0} {(board.N == 1 ? "player" : "players")} today."));

        root.Children.Add(Line("How the world did", "section-header"));
        for (var i = 0; i < board.PerQ.Count; i++)
        {
            var mine = i >= marks.Length ? "" : marks[i] == '1' ? " · You got it" : " · You missed it";
            root.Children.Add(Row($"Question {i + 1}{mine}", $"{(int)Math.Round(board.PerQ[i] * 100)}% got it"));
        }

        root.Children.Add(Line("Today's top", "section-header"));
        foreach (var (row, i) in board.Top.Take(20).Select((r, i) => (r, i)))
            root.Children.Add(Row($"{i + 1}. {(row.Name.Length == 0 ? "Player" : row.Name)}", $"{row.Score}"));
        return root;
    }

    private static TextBlock Line(string text, string? cls = null)
    {
        var t = new TextBlock { Text = text, TextWrapping = TextWrapping.Wrap, HorizontalAlignment = HorizontalAlignment.Center };
        if (cls is not null) t.Classes.Add(cls);
        return t;
    }

    private static Control Row(string left, string right)
    {
        var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto"), ColumnSpacing = 12 };
        grid.Children.Add(new TextBlock { Text = left, TextWrapping = TextWrapping.Wrap });
        var value = new TextBlock { Text = right, FontWeight = FontWeight.Bold };
        Grid.SetColumn(value, 1);
        grid.Children.Add(value);
        return grid;
    }
}
