using System;
using System.Collections.Concurrent;
using System.IO;
using System.Net.Http;
using System.Threading.Tasks;
using Avalonia.Media.Imaging;

namespace Tidbits.App.Services;

/// Decoded-bitmap cache over a single capped HttpClient — the Windows twin of the
/// macOS ImagePipeline. Dedupes concurrent requests per URL and bounds the cache.
/// Avalonia's Bitmap decodes to a display-ready surface (no grayscale-white-box
/// trap the Metal path had on macOS), so no manual sRGB conversion is needed.
public sealed class ImageCache
{
    public static readonly ImageCache Shared = new();

    /// Wikimedia answers a request with no User-Agent with 403: every picture came back
    /// blank. Its policy asks for a name and a way to reach the operator.
    public const string UserAgent = "TidbitsTrivia (https://tidbitstrivia.com)";

    private readonly HttpClient _http;

    /// `handler` is for tests (ImageCacheUserAgentTest proves the header is on the wire).
    public ImageCache(HttpMessageHandler? handler = null)
    {
        _http = handler is null ? Tidbits.Core.AppHome.Client() : new HttpClient(handler);
        _http.Timeout = TimeSpan.FromSeconds(12);
        _http.DefaultRequestHeaders.Add("User-Agent", UserAgent);
    }
    private readonly ConcurrentDictionary<string, Task<Bitmap?>> _inflight = new();
    private readonly ConcurrentDictionary<string, Bitmap> _cache = new();
    private const int Cap = 64;

    /// Already-decoded bitmap for this URL, or null (so callers can render
    /// synchronously on a cache hit and only go async on a miss).
    public Bitmap? Cached(string url) => _cache.TryGetValue(url, out var b) ? b : null;

    /// Decode (or return cached). Concurrent calls for the same URL share one
    /// fetch. Returns null on any failure — callers show a fallback.
    public Task<Bitmap?> LoadAsync(string url)
    {
        if (_cache.TryGetValue(url, out var hit)) return Task.FromResult<Bitmap?>(hit);
        return _inflight.GetOrAdd(url, DecodeAsync);
    }

    private async Task<Bitmap?> DecodeAsync(string url)
    {
        try
        {
            Stream stream;
            // A `tidbits-media:` reference is a file in the store (LIVE-PACKAGE-FORMAT
            // §5.2); a missing one returns null and the caller shows its fallback.
            var local = Tidbits.Core.Networking.LiveMediaStore.Resolve(url);
            if (local is null) return null;
            if (local.StartsWith("data:", StringComparison.OrdinalIgnoreCase))   // the joiner's small fallback (Decision 060)
                stream = new MemoryStream(Convert.FromBase64String(local[(local.IndexOf(',') + 1)..]));
            else if (local.StartsWith("http", StringComparison.OrdinalIgnoreCase))
                stream = new MemoryStream(await _http.GetByteArrayAsync(local));
            else
                stream = File.OpenRead(local);
            using (stream)
            {
                var bmp = new Bitmap(stream);
                _cache[url] = bmp;
                if (_cache.Count > Cap) TrimOne();
                return bmp;
            }
        }
        catch
        {
            return null;
        }
        finally
        {
            _inflight.TryRemove(url, out _);
        }
    }

    private void TrimOne()
    {
        foreach (var key in _cache.Keys) { _cache.TryRemove(key, out _); break; }
    }
}
