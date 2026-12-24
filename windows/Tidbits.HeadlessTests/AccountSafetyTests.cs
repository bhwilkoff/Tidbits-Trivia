using System.Net;
using System.Text;
using System.Text.Json;
using Tidbits.Core.Networking;

namespace Tidbits.HeadlessTests;

/// What a bad network must never cost a player: the session, the profile, or the games.
public class AccountSafetyTests
{
    private sealed class FakeFirebase(string provider = "anonymous") : HttpMessageHandler
    {
        public readonly Dictionary<string, string> Nodes = new();
        public readonly List<string> Writes = new();
        public bool DatabaseDown;
        public (HttpStatusCode Status, string Body) Refresh = (HttpStatusCode.ServiceUnavailable, "down");

        private string Jwt() => "h." + Convert.ToBase64String(JsonSerializer.SerializeToUtf8Bytes(
            new { auth_time = 1, firebase = new { sign_in_provider = provider } })).TrimEnd('=') + ".s";

        private static HttpResponseMessage Reply(HttpStatusCode status, string body) =>
            new(status) { Content = new StringContent(body) };

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage req, CancellationToken ct)
        {
            var url = req.RequestUri!;
            if (url.Host.StartsWith("securetoken")) return Reply(Refresh.Status, Refresh.Body);
            if (url.Host.StartsWith("identitytoolkit"))
                return Reply(HttpStatusCode.OK, JsonSerializer.Serialize(
                    new { idToken = Jwt(), refreshToken = "new", expiresIn = "3600", localId = "u1" }));
            if (DatabaseDown) return Reply(HttpStatusCode.ServiceUnavailable, "down");
            var path = url.AbsolutePath.TrimStart('/').Replace(".json", "");
            if (req.Method == HttpMethod.Get)
            {
                var get = Reply(HttpStatusCode.OK, Nodes.GetValueOrDefault(path, "null"));
                get.Headers.ETag = new("\"1\"");
                return get;
            }
            Writes.Add($"{req.Method} {path}");
            if (req.Method == HttpMethod.Put) Nodes[path] = await req.Content!.ReadAsStringAsync(ct);
            return Reply(HttpStatusCode.OK, "{}");
        }
    }

    private static (FirebaseRtdb Db, MemoryTokenStore Tokens) Client(FakeFirebase server)
    {
        var tokens = new MemoryTokenStore();
        return (new FirebaseRtdb(http: new HttpClient(server), tokens: tokens), tokens);
    }

    [Fact]
    public async Task Only_a_rejected_session_is_discarded()
    {
        var server = new FakeFirebase();
        var (db, tokens) = Client(server);
        tokens.Set(FirebaseRtdb.RefreshKey, "old");

        await Assert.ThrowsAsync<FirebaseRtdb.RtdbException>(() => db.EnsureAuth());
        Assert.Equal("old", tokens.Get(FirebaseRtdb.RefreshKey));

        server.Refresh = (HttpStatusCode.BadRequest, """{"error":{"message":"USER_NOT_FOUND"}}""");
        await db.EnsureAuth();
        Assert.Equal("new", tokens.Get(FirebaseRtdb.RefreshKey));
    }

    [Fact]
    public async Task An_offline_game_is_added_to_the_cloud_totals_later()
    {
        var server = new FakeFirebase();
        var cloud = PlayerIdentity.Profile.New("Sam") with { Stats = new() { GamesPlayed = 9 } };
        server.Nodes["players/u1"] = JsonSerializer.Serialize(cloud);
        var (db, tokens) = Client(server);
        var account = new AccountIdentity(db, tokens);

        server.DatabaseDown = true;
        await account.RecordGame(5, 7);
        Assert.Empty(server.Writes);

        server.DatabaseDown = false;
        await account.RecordGame(3, 7);
        var saved = JsonSerializer.Deserialize<PlayerIdentity.Profile>(server.Nodes["players/u1"])!;
        Assert.Equal(11, saved.Stats.GamesPlayed);
        Assert.Equal(8, saved.Stats.Correct);
        Assert.Equal("Sam", saved.Name);
    }

    [Fact]
    public async Task An_old_sign_in_erases_nothing()
    {
        var server = new FakeFirebase("google.com");
        var (db, tokens) = Client(server);
        var account = new AccountIdentity(db, tokens);
        await db.EnsureAuth();

        Assert.False(await account.DeleteAccount());
        Assert.Empty(server.Writes);
        Assert.StartsWith("Nothing was deleted", account.DeleteError);
    }

    [Fact]
    public async Task An_old_sign_in_erases_nothing_when_no_token_is_loaded_yet()
    {
        var server = new FakeFirebase("google.com");
        var (db, tokens) = Client(server);
        var account = new AccountIdentity(db, tokens);   // launched offline: nothing has signed in

        Assert.False(await account.DeleteAccount());
        Assert.Empty(server.Writes);
    }

    [Fact]
    public async Task Deleting_before_the_profile_was_read_still_deletes_the_profile()
    {
        var server = new FakeFirebase();
        var (db, tokens) = Client(server);
        var account = new AccountIdentity(db, tokens);   // launched offline: no Bootstrap

        Assert.True(await account.DeleteAccount());
        Assert.Contains("DELETE players/u1", server.Writes);
        Assert.Contains("DELETE dailyLog/u1", server.Writes);
    }

    [Fact]
    public async Task Every_season_with_a_standing_is_searched()
    {
        var http = new HttpClient(new IndexOnly());
        var index = await LeaderboardApi.IndexAsync(http, "https://example.test");
        Assert.Equal(new[] { "2026-S3", "2026-S4" }, index.Keys.Order());
        Assert.Equal(new[] { "the-pub" }, index["2026-S3"]);
    }

    private sealed class IndexOnly : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage req, CancellationToken ct) =>
            Task.FromResult(req.RequestUri!.AbsolutePath == "/index.json"
                ? new HttpResponseMessage(HttpStatusCode.OK)
                    { Content = new StringContent("""{"2026-S3":["the-pub"],"2026-S4":["the-pub","the-inn"]}""") }
                : new HttpResponseMessage(HttpStatusCode.NotFound));
    }
}
