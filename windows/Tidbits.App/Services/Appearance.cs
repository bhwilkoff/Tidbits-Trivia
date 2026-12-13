using Avalonia;
using Avalonia.Styling;
using Tidbits.Core.Store;

namespace Tidbits.App.Services;

/// Settings > Appearance (System / Light / Dark) and the Big Screen theme
/// (DARK-MODE-DESIGN §7, §6; Decision 064). The app theme is `Application.RequestedThemeVariant`,
/// which Avalonia also hands to the Win32 frame, so the title bar and caption buttons follow
/// the same choice as the content. The projector window carries its OWN variant: the room
/// decides, not the laptop.
public static class Appearance
{
    public const string System = "system";
    public const string LightMode = "light";
    public const string DarkMode = "dark";

    /// The stored choice, unless `TIDBITS_APPEARANCE` overrides it for this launch.
    public static string Resolve(GameSettings s) =>
        Normalize(LaunchHooks.Appearance) ?? Normalize(s.Appearance) ?? System;

    public static ThemeVariant VariantFor(string mode) => mode switch
    {
        LightMode => ThemeVariant.Light,
        DarkMode => ThemeVariant.Dark,
        _ => ThemeVariant.Default,
    };

    public static void Apply(string mode)
    {
        if (Application.Current is { } app) app.RequestedThemeVariant = VariantFor(mode);
    }

    public static void Save(GameSettings s, string mode)
    {
        s.Appearance = Normalize(mode) ?? System;
        s.Save();
        Apply(s.Appearance);
    }

    /// The big screen's theme: `TIDBITS_PROJECTOR_THEME`, else the host's setting, default Dark.
    public static ThemeVariant ProjectorVariant(GameSettings s) =>
        (Normalize(LaunchHooks.ProjectorTheme) ?? s.ProjectorTheme) == LightMode ? ThemeVariant.Light : ThemeVariant.Dark;

    public static event System.Action? ProjectorThemeChanged;

    public static void SaveProjectorTheme(GameSettings s, bool dark)
    {
        s.ProjectorTheme = dark ? DarkMode : LightMode;
        s.Save();
        ProjectorThemeChanged?.Invoke();
    }

    private static string? Normalize(string? v) => v?.Trim().ToLowerInvariant() switch
    {
        "light" => LightMode,
        "dark" => DarkMode,
        "system" or "default" => System,
        _ => null,
    };
}
