using Tidbits.Core.Data;
using Tidbits.Core.Models;
using Tidbits.Core.Store;

namespace Tidbits.HeadlessTests;

/// The golden tests call DailyPick directly, so they stayed green while the Windows
/// game dealt a different pick, and every real Daily summary carried a day, which the
/// board submit treats as an archive replay. These go through what the app calls.
public class DailyOneSetTest
{
    private static QuestionSources Sources() =>
        QuestionSources.LoadFromDirectory(Path.Combine(AppContext.BaseDirectory, "Fixtures"));

    [Fact]
    public async Task The_game_deals_the_golden_set_and_the_board_marks_index_it()
    {
        var sources = Sources();
        var provider = new QuestionProvider(sources);
        foreach (var line in File.ReadAllLines(Path.Combine(AppContext.BaseDirectory, "Fixtures", "daily-golden.txt")))
        {
            if (line.Length == 0) continue;
            var parts = line.Split(' ');
            var dealt = await provider.DailyQuestions(TriviaCategory.Named("mixed"), parts[0]);
            Assert.Equal(parts.Skip(1).ToArray(), dealt.Select(q => q.Id).ToArray());
            Assert.Equal(parts.Skip(1).ToArray(), sources.Corpus.DailyIds(parts[0], "mixed", 7).ToArray());
        }
    }

    [Fact]
    public async Task Todays_summary_has_no_day_and_an_archive_replay_keeps_its_own()
    {
        var sources = Sources();
        var engine = new GameEngine(new QuestionProvider(sources), sources.Difficulty);

        // PlayView passes today's key explicitly, the case that was broken.
        await engine.Start(GameMode.Daily, TriviaCategory.Named("mixed"), dailyDay: QuestionProvider.DayKey());
        Assert.Null(engine.Summary.DailyDay);
        Assert.StartsWith($"🧠 Tidbits Daily — {QuestionProvider.DayKey()}\n", ShareText.Compose(engine.Summary));

        await engine.Start(GameMode.Daily, TriviaCategory.Named("mixed"), dailyDay: "2026-07-08");
        Assert.Equal("2026-07-08", engine.Summary.DailyDay);
    }
}
