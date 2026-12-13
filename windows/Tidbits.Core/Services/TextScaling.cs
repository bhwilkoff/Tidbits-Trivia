namespace Tidbits.Core.Services;

/// Where the system text size comes from. On Windows it is `UISettings.TextScaleFactor`
/// (Settings > Accessibility > Text size, 100% to 225%), which needs a WinRT TFM, so the
/// real source lives in Tidbits.Windows and is loaded reflectively (Decision 056). Every
/// other build gets `FixedTextScale` at 1.0.
public interface ITextScaleSource
{
    /// 1.0 (100%) to 2.25 (225%).
    double Factor { get; }

    /// Raised when the user changes Text size while the app runs. May fire off the UI thread.
    event Action? Changed;
}

public sealed class FixedTextScale(double factor) : ITextScaleSource
{
    public double Factor { get; } = factor;
#pragma warning disable CS0067 // never changes
    public event Action? Changed;
#pragma warning restore CS0067
}

/// The names that tie Tidbits.App to Tidbits.Windows across the reflection boundary
/// (the same reason `WindowsStoreGatewayContract` exists: a silent rename would quietly
/// pin every Windows user to 100% text).
public static class WindowsTextScaleContract
{
    public const string AssemblyFileName = "Tidbits.Windows.dll";
    public const string TypeName = "Tidbits.Windows.WindowsTextScale";
}

/// The pure half of text scaling, so it is testable off Windows.
public static class TextScaling
{
    public const double Min = 1.0;
    public const double Max = 2.25;

    /// The largest size that scales in full. Body and caption text (11 to 18) grow by the
    /// whole factor, as Windows' own apps do. Display text above it grows by the same
    /// ABSOLUTE amount an 18pt line does, so a 34pt title still outranks body text at 225%
    /// without swallowing a narrow window (iOS Dynamic Type damps large titles the same way).
    public const double FullScaleCeiling = 18;

    public static double Clamp(double factor) =>
        double.IsFinite(factor) ? Math.Clamp(factor, Min, Max) : Min;

    public static double Size(double baseSize, double factor)
    {
        var f = Clamp(factor);
        return baseSize <= FullScaleCeiling
            ? baseSize * f
            : baseSize + FullScaleCeiling * (f - 1);
    }

    /// Parses an override such as "1.5", "150%" or "2". Null when absent or unreadable.
    public static double? ParseOverride(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return null;
        var t = raw.Trim();
        bool percent = t.EndsWith('%');
        if (percent) t = t[..^1];
        if (!double.TryParse(t, System.Globalization.NumberStyles.Float,
                System.Globalization.CultureInfo.InvariantCulture, out var v)) return null;
        if (percent || v > 3) v /= 100;
        return Clamp(v);
    }
}
