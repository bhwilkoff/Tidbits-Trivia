using System.Net;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Tidbits.App.ViewModels;
using Tidbits.App.Views;
using Tidbits.Core.Data;
using Tidbits.Core.Models;
using Tidbits.Core.Networking;
using Tidbits.Core.Store;

namespace Tidbits.HeadlessTests;

/// "See how the world did": where it appears, what it says in each state, and that an
/// unreachable site is never reported as an empty board.
public class DailyBoardViewTest
{
    private sealed class Stub(HttpStatusCode status, string body = "") : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage r, CancellationToken c) =>
            Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(body) });
    }

    private static List<string> Texts(Control content)
    {
        var win = new Window { Width = 480, Height = 900, Content = content };
        win.Show();
        Dispatcher.UIThread.RunJobs();
        var texts = win.GetVisualDescendants().OfType<TextBlock>().Select(t => t.Text ?? "").ToList();
        var art = Environment.GetEnvironmentVariable("TIDBITS_ARTIFACTS") ?? Path.Combine(AppContext.BaseDirectory, "artifacts");
        Directory.CreateDirectory(art);
        win.CaptureRenderedFrame()?.Save(Path.Combine(art, $"daily-board-{texts.Count}.png"));
        win.Close();
        return texts;
    }

    [Theory]
    [InlineData(HttpStatusCode.NotFound, true)]
    [InlineData(HttpStatusCode.ServiceUnavailable, false)]
    public async Task Only_a_missing_file_counts_as_not_yet_published(HttpStatusCode status, bool reached)
    {
        var result = await DailyBoardApi.LoadAsync(new HttpClient(new Stub(status)), "2026-12-23");
        Assert.Equal(reached, result.Reached);
        Assert.Null(result.Board);
    }

    [AvaloniaFact]
    public async Task A_published_board_shows_rank_your_hits_and_the_top()
    {
        const string json = """{"day":"2026-12-23","qids":[],"n":4,"hist":{"100":3,"500":1},"perQ":[0.5,0.25],"top":[{"name":"Ada","score":500,"correct":5}]}""";
        var (reached, board) = await DailyBoardApi.LoadAsync(new HttpClient(new Stub(HttpStatusCode.OK, json)), "2026-12-23");

        var texts = Texts(DailyBoardUi.Build(reached, board, 300, "10", () => { }));

        Assert.Contains("You beat 75% of 4 players today.", texts);
        Assert.Contains("Question 1 · You got it", texts);
        Assert.Contains("Question 2 · You missed it", texts);
        Assert.Contains("25% got it", texts);
        Assert.Contains("1. Ada", texts);
    }

    [AvaloniaFact]
    public void Unpublished_and_unreachable_say_different_things()
    {
        Assert.Contains("You're among the first today.", Texts(DailyBoardUi.Build(true, null, 300, "", () => { })));
        var offline = Texts(DailyBoardUi.Build(false, null, 300, "", () => { }));
        Assert.Contains("Couldn't load the board. Check your connection.", offline);
        Assert.DoesNotContain("You're among the first today.", offline);
    }

    [AvaloniaTheory]
    [InlineData(GameMode.Daily, null, true)]
    [InlineData(GameMode.Daily, "2026-07-08", false)]
    [InlineData(GameMode.Classic, null, false)]
    public async Task The_button_is_offered_only_after_todays_Daily(GameMode mode, string? day, bool offered)
    {
        var sources = QuestionSources.LoadFromDirectory(Path.Combine(AppContext.BaseDirectory, "Fixtures"));
        var engine = new GameEngine(new QuestionProvider(sources), sources.Difficulty);
        var vm = new GameViewModel(engine);
        var win = new Window { Width = 900, Height = 900, Content = new GameView { DataContext = vm } };
        win.Show();
        await engine.Start(mode, TriviaCategory.Named("mixed"), dailyDay: day);
        for (var i = 0; engine.CurrentPhase != GameEngine.Phase.Finished && i < 100; i++)
        {
            if (engine.CurrentPhase == GameEngine.Phase.Playing) engine.Submit(engine.Current!.CorrectIndex);
            else engine.Advance();
            Dispatcher.UIThread.RunJobs();
        }

        var button = win.GetVisualDescendants().OfType<DailyBoardButton>().Single();
        Assert.Equal(offered, button.IsVisible);
        win.Close();
    }
}
