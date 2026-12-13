using System.Text.Json;

namespace Tidbits.Core.Store;

/// Small persisted settings (port of GameSettings.swift's review-toggle KV).
/// JSON-file-backed, best-effort.
public sealed class GameSettings
{
    private readonly string _path;
    public bool ReviewEnabled { get; set; } = true;

    // Quick-Play memory (parity with web tidbits.lastMode/lastCat): the last single
    // mode + category played, so Quick Play replays it. Stored as strings to keep
    // this KV store free of the Models layer.
    public string? LastMode { get; set; }
    public string? LastCategoryId { get; set; }

    /// First-run onboarding (macOS `tidbits.hasOnboarded`). Defaults FALSE so an existing
    /// install with no key set sees the walkthrough once, same as the Mac.
    public bool HasOnboarded { get; set; }

    /// Settings > Appearance (`tidbits.appearance`, DARK-MODE-DESIGN §7): "system", "light"
    /// or "dark". Default System: the app follows Windows until the player picks one.
    public string Appearance { get; set; } = "system";

    /// The Big Screen theme (`tidbits.projector.theme`, §6): the ROOM decides, not the
    /// laptop's appearance, so it is its own host setting. Default Dark.
    public string ProjectorTheme { get; set; } = "dark";

    /// Settings > Relaxed timer (`tidbits.relaxedTimer`, Decision 065). Off by default.
    public bool RelaxedTimer { get; set; }

    private sealed record Data(bool ReviewEnabled = true, string? LastMode = null,
                               string? LastCategoryId = null, bool HasOnboarded = false,
                               string? Appearance = null, string? ProjectorTheme = null,
                               bool RelaxedTimer = false);

    public GameSettings(string path)
    {
        _path = path;
        try
        {
            if (File.Exists(path))
            {
                var d = JsonSerializer.Deserialize<Data>(File.ReadAllText(path));
                if (d is not null)
                {
                    ReviewEnabled = d.ReviewEnabled;
                    LastMode = d.LastMode;
                    LastCategoryId = d.LastCategoryId;
                    HasOnboarded = d.HasOnboarded;
                    Appearance = d.Appearance is "light" or "dark" ? d.Appearance : "system";
                    ProjectorTheme = d.ProjectorTheme == "light" ? "light" : "dark";
                    RelaxedTimer = d.RelaxedTimer;
                }
            }
        }
        catch { /* defaults */ }
    }

    public void Save()
    {
        try
        {
            var dir = Path.GetDirectoryName(_path);
            if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
            File.WriteAllText(_path, JsonSerializer.Serialize(new Data(ReviewEnabled, LastMode, LastCategoryId, HasOnboarded,
                Appearance, ProjectorTheme, RelaxedTimer)));
        }
        catch { /* best-effort */ }
    }
}
