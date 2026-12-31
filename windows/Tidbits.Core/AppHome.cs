namespace Tidbits.Core;

/// The app's folder names under LocalApplicationData, and the one way it makes an HttpClient. The screen
/// capture build (SHOTS) has folders of its own and a client that answers from invented data.
public static class AppHome
{
#if SHOTS
    public const string Name = "TidbitsTrivia.shots";
    public const string Media = "Tidbits.shots";

    public static HttpClient Client() => new(new Shots.ShotsHttp());
#else
    public const string Name = "TidbitsTrivia";
    public const string Media = "Tidbits";

    public static HttpClient Client() => new();
#endif
}
