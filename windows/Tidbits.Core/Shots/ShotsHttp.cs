#if SHOTS
using System.Net;
using System.Text;

namespace Tidbits.Core.Shots;

/// Answers every request of the screen capture build from invented data. Nothing leaves the machine.
public sealed class ShotsHttp : HttpMessageHandler
{
    private const string Venue = "The Juniper Room";
    private const string Rows =
        """[{"uid":"shots-ana","name":"Ana Whitfield","score":2140,"nights":6,"venues":2},{"uid":"shots-sam","name":"Sam Rivera","score":1985,"nights":5,"venues":1},{"uid":"shots-noor","name":"Noor Haddad","score":1630,"nights":4,"venues":1}]""";

    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel)
    {
        var url = request.RequestUri?.AbsolutePath ?? "";
        if (request.Headers.Accept.Any(a => a.MediaType == "text/event-stream"))
            return Answer("event: put\ndata: {\"path\":\"/\",\"data\":null}\n\n", "text/event-stream");
        if (url.Contains("accounts:") || url.EndsWith("/v1/token"))
            return Answer("""{"idToken":"shots","refreshToken":"shots","expiresIn":"3600","localId":"shots-sam","id_token":"shots","refresh_token":"shots","expires_in":"3600","user_id":"shots-sam"}""");
        if (url.EndsWith("/leaderboard/index.json")) return Answer($$"""{"2026-Q2":["{{Venue}}"]}""");
        if (url.Contains("/leaderboard/")) return Answer(Rows);
        if (request.Method == HttpMethod.Get)
            return url.Contains("/data/") ? Answer("", status: HttpStatusCode.NotFound) : Answer("null");
        return request.Content is { } sent ? Echo(sent, cancel) : Answer("null");
    }

    private static async Task<HttpResponseMessage> Echo(HttpContent sent, CancellationToken cancel) =>
        await Answer(await sent.ReadAsStringAsync(cancel));

    private static Task<HttpResponseMessage> Answer(string body, string type = "application/json", HttpStatusCode status = HttpStatusCode.OK) =>
        Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(body, Encoding.UTF8, type) });
}
#endif
