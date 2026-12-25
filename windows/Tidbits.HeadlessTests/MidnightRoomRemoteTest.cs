using System.Net;
using System.Text;
using Tidbits.Core.Data;
using Tidbits.Core.Models;
using Tidbits.Core.Networking;
using Tidbits.Core.Store;

namespace Tidbits.HeadlessTests;

public class MidnightRoomRemoteTest
{
    /// A Daily begun at 11:59 and finished after midnight is still that day's Daily.
    [Fact]
    public async Task A_daily_finished_after_midnight_is_not_an_archive_run()
    {
        var sources = QuestionSources.LoadFromDirectory(Path.Combine(AppContext.BaseDirectory, "Fixtures"));
        var day = "2026-03-01";
        var engine = new GameEngine(new QuestionProvider(sources), sources.Difficulty) { Today = () => day };
        await engine.Start(GameMode.Daily, TriviaCategory.Named("mixed"));
        day = "2026-03-02";
        Assert.Null(engine.Summary.DailyDay);
        Assert.Equal("2026-03-01", engine.Summary.PlayedDay);
    }

    [Fact]
    public void A_daily_finished_after_midnight_keeps_the_streak()
    {
        var path = Path.Combine(Path.GetTempPath(), $"tidbits-midnight-{Guid.NewGuid():N}.json");
        try
        {
            var store = new RecordsStore(path);
            var now = DateTime.Now;
            store.Record(Daily(QuestionProvider.DayKey(now.AddDays(-2))));
            store.Record(Daily(QuestionProvider.DayKey(now.AddDays(-1))));
            Assert.Equal(2, store.Streak.Current);
            Assert.Equal(QuestionProvider.DayKey(now.AddDays(-1)), store.Streak.LastPlayedDay);
        }
        finally { if (File.Exists(path)) File.Delete(path); }
    }

    private static GameSummary Daily(string day) => new()
    {
        Mode = GameMode.Daily, Category = TriviaCategory.Named("mixed"), Score = 100, Correct = 0, Total = 0,
        MaxStreak = 0, Answered = new List<AnsweredQuestion>(), StakeOutcomes = new Dictionary<int, StakeOutcome>(), PlayedDay = day,
    };

    /// A reused room code must not keep the last match's players.
    [Fact]
    public async Task A_new_room_clears_the_players_left_under_its_code()
    {
        var fake = new FakeRtdb();
        var client = new QuickMatchClient(new FirebaseRtdb(http: new HttpClient(fake), tokens: new MemoryTokenStore()));
        await client.FindMatch("Ann");
        var room = $"/rooms/{client.RoomId}/players";   // Leave forgets the id
        await client.Leave();
        var cleared = fake.Calls.IndexOf($"DELETE {room}.json");
        var joined = fake.Calls.FindIndex(c => c.StartsWith($"PUT {room}/"));
        Assert.True(cleared >= 0 && cleared < joined, string.Join("\n", fake.Calls));
    }

    [Fact]
    public void A_wrong_pin_is_named_as_refused()
    {
        var gate = new RemoteGate();
        var now = DateTime.UtcNow;
        RemoteCommand Cmd(int id, string pin) => new() { Id = id, Verb = "next", Pin = pin };
        Assert.Equal(RemoteVerdict.WrongPin, gate.Judge(Cmd(1, "000000"), "123456", 0, now));
        for (int i = 2; i <= RemoteGate.Tries; i++) gate.Judge(Cmd(i, $"00000{i}"), "123456", 0, now);
        Assert.Equal(RemoteVerdict.Resting, gate.Judge(Cmd(9, "123456"), "123456", 0, now));
    }

    private sealed class FakeRtdb : HttpMessageHandler
    {
        public List<string> Calls { get; } = new();

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage req, CancellationToken ct)
        {
            var url = req.RequestUri!;
            var body = "null";
            if (url.Host.StartsWith("identitytoolkit"))
                body = """{"idToken":"t","refreshToken":"r","localId":"me","expiresIn":"3600"}""";
            else lock (Calls) Calls.Add($"{req.Method} {url.AbsolutePath}");
            var resp = new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(body, Encoding.UTF8, "application/json") };
            resp.Headers.TryAddWithoutValidation("ETag", "e1");
            return Task.FromResult(resp);
        }
    }
}
