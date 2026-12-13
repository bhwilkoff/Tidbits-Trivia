using Tidbits.Core.Services;
using WinRTViewManagement = Windows.UI.ViewManagement;

namespace Tidbits.Windows;

/// Windows Settings > Accessibility > Text size, read from `UISettings.TextScaleFactor`
/// (1.0 to 2.25). The WinRT edge only: Tidbits.App finds this type by name
/// (`WindowsTextScaleContract`), applies the factor to its type ramp, and falls back to
/// 1.0 when this assembly is absent (the Mac head, the headless tests, the .exe).
public sealed class WindowsTextScale : ITextScaleSource
{
    // A rename here without changing the contract would pin every Windows user to 100%.
    private const int ContractSelfCheck = 1 / (
        WindowsTextScaleContract.TypeName == "Tidbits.Windows." + nameof(WindowsTextScale) ? 1 : 0);

    private readonly WinRTViewManagement.UISettings _settings = new();

    public WindowsTextScale()
    {
        _ = ContractSelfCheck;
        // UISettings raises this on a background thread; the app marshals.
        _settings.TextScaleFactorChanged += (_, _) => Changed?.Invoke();
    }

    public double Factor
    {
        get
        {
            try { return TextScaling.Clamp(_settings.TextScaleFactor); }
            catch { return 1.0; }
        }
    }

    public event Action? Changed;
}
