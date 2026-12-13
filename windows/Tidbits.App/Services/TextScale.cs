using System;
using System.IO;
using Avalonia;
using Avalonia.Threading;
using Tidbits.Core.Services;

namespace Tidbits.App.Services;

/// Follows Windows Settings > Accessibility > Text size (WINDOWS-DESIGN §5.9). The type
/// ramp is a set of Fs* resources in App.axaml; this rewrites them all from one factor,
/// so every TextBlock bound to the ramp (XAML or Tok.Size) grows live, without a restart.
///
/// The factor comes from `UISettings.TextScaleFactor`, which needs a WinRT TFM: that edge
/// lives in Tidbits.Windows and is loaded reflectively (Decision 056); absent, the factor
/// is 1.0. `TIDBITS_TEXT_SCALE=1.5` (or 150%) overrides it, which is how the headless
/// tests and the real-box harness render large text without touching the machine's setting.
public static class TextScale
{
    /// Every base size a view may ask for. A size outside this list still scales, but is
    /// computed once rather than following a live change.
    public static readonly double[] Ramp = { 11, 12, 13, 14, 15, 16, 18, 20, 22, 23, 24, 26, 30, 34, 60 };

    /// Set in a C# object initializer, `[TextScale.BaseSizeProperty] = 13d`, to give a
    /// code-built control a ramp size that follows Text size LIVE (it binds FontSize to the
    /// matching Fs* resource), the C# twin of `FontSize="{DynamicResource Fs13}"`.
    public static readonly AttachedProperty<double> BaseSizeProperty =
        AvaloniaProperty.RegisterAttached<Avalonia.Controls.Control, double>("BaseSize", typeof(TextScale));

    static TextScale()
    {
        BaseSizeProperty.Changed.AddClassHandler<Avalonia.Controls.Control>((c, e) =>
        {
            if (e.NewValue is double pt && pt > 0) c.Size(pt);
        });
    }

    private static ITextScaleSource? _source;
    private static double? _override;

    public static double Factor { get; private set; } = 1.0;

    public static event Action? Changed;

    public static string? KeyFor(double basePt) =>
        Array.IndexOf(Ramp, basePt) >= 0 ? $"Fs{basePt:0}" : null;

    /// Called once at startup (App.OnFrameworkInitializationCompleted).
    public static void Initialize()
    {
        _override = TextScaling.ParseOverride(LaunchHooks.TextScale);
        _source ??= ResolveSource();
        _source.Changed += () => Dispatcher.UIThread.Post(Refresh);
        Refresh();
        LaunchHooks.Diag($"text scale: source={_source.GetType().Name} system={_source.Factor:0.##} override={_override?.ToString("0.##") ?? "-"} applied={Factor:0.##}");
    }

    /// For tests: pin a factor (null returns to the system value).
    public static void SetOverride(double? factor)
    {
        _override = factor is { } f ? TextScaling.Clamp(f) : null;
        Refresh();
    }

    public static double Size(double basePt) => TextScaling.Size(basePt, Factor);

    private static void Refresh()
    {
        Factor = _override ?? TextScaling.Clamp(_source?.Factor ?? 1.0);
        var res = Application.Current?.Resources;
        if (res is not null)
        {
            foreach (var pt in Ramp) res[$"Fs{pt:0}"] = TextScaling.Size(pt, Factor);
            // FluentAvalonia's own controls (buttons, combo boxes, Settings rows, InfoBars)
            // read these; without them a 225% user gets big labels on small controls.
            res["ControlContentThemeFontSize"] = TextScaling.Size(14, Factor);
            res["BodyTextBlockFontSize"] = TextScaling.Size(14, Factor);
            res["CaptionTextBlockFontSize"] = TextScaling.Size(12, Factor);
            res["SubtitleTextBlockFontSize"] = TextScaling.Size(20, Factor);
            res["TitleTextBlockFontSize"] = TextScaling.Size(28, Factor);
            res["InfoBarMessageFontSize"] = TextScaling.Size(14, Factor);
            res["InfoBarTitleFontSize"] = TextScaling.Size(14, Factor);
            res["ToolTipContentThemeFontSize"] = TextScaling.Size(12, Factor);
        }
        Changed?.Invoke();
    }

    private static ITextScaleSource ResolveSource()
    {
        try
        {
            var dll = Path.Combine(AppContext.BaseDirectory, WindowsTextScaleContract.AssemblyFileName);
            if (OperatingSystem.IsWindows() && File.Exists(dll))
            {
                var type = System.Reflection.Assembly.LoadFrom(dll).GetType(WindowsTextScaleContract.TypeName);
                if (type is not null && Activator.CreateInstance(type) is ITextScaleSource s)
                    return s;
            }
        }
        catch { /* a text-size probe must never stop the app starting */ }
        return new FixedTextScale(1.0);
    }
}
