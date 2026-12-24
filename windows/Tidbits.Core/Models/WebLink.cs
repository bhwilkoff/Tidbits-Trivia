namespace Tidbits.Core.Models;

/// A link that arrived in someone else's data is opened only if it is a web page.
/// Same rule as `webLink` on web and Android, and `URL.webPage` in Swift.
public static class WebLink
{
    public static Uri? Page(string? link) =>
        Uri.TryCreate(link, UriKind.Absolute, out var uri) && uri.Scheme == Uri.UriSchemeHttps && uri.Host.Length > 0
            ? uri : null;
}
