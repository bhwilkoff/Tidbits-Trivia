using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Shapes;
using Avalonia.Media;
using Avalonia.Styling;
using Tidbits.Core.Services;

namespace Tidbits.App.Services;

/// The code-behind door to the token file (App.axaml). Views built in C# reach a colour
/// by KEY and bind to it as a dynamic resource, so a theme switch (Settings > Appearance,
/// or Windows changing under us) recolours them live, exactly as {DynamicResource} does
/// in XAML (Fg / Back / Edge / Fill / Size). Nothing in a view may hold a hex or Brushes.White (DARK-MODE-DESIGN §4).
public static class Tok
{
    // Neutral tokens: one value per theme.
    public const string Bg = "TidbitsBg";
    public const string BgDeep = "TidbitsBgDeep";
    public const string Surface = "TidbitsSurface";
    public const string SurfaceRaised = "TidbitsSurfaceRaised";
    public const string Ink = "TidbitsInk";
    public const string InkSoft = "TidbitsInkSoft";
    public const string Border = "TidbitsBorder";
    public const string Hairline = "TidbitsHairline";
    public const string OnInk = "TidbitsOnInk";
    public const string WrongTint = "TidbitsWrongTint";
    public const string CorrectTint = "TidbitsCorrectTint";
    public const string SelectionTint = "TidbitsSelectionTint";
    public const string YellowTint = "TidbitsYellowTint";
    public const string Slab = "TidbitsSlab";
    public const string SlabSmall = "TidbitsSlabSmall";

    // A pop used AS TEXT.
    public const string CoralText = "TidbitsCoralText";
    public const string BlueText = "TidbitsBlueText";
    public const string MintText = "TidbitsMintText";
    public const string GrapeText = "TidbitsGrapeText";
    public const string PinkText = "TidbitsPinkText";
    public const string TealText = "TidbitsTealText";
    public const string YellowText = "TidbitsYellowText";
    public const string OrangeText = "TidbitsOrangeText";

    // Pop FILLS (the same in both themes) and what sits on them.
    public const string Coral = "BrandCoral";
    public const string Blue = "BrandBlue";
    public const string Yellow = "BrandYellow";
    public const string Mint = "BrandMint";
    public const string Grape = "BrandGrape";
    public const string Pink = "BrandPink";
    public const string Teal = "BrandTeal";
    public const string Orange = "BrandOrange";
    public const string InkFixed = "InkFixed";
    public const string OnDeepPop = "OnDeepPop";
    public const string QrPlate = "QrPlate";
    public const string QrModule = "QrModule";

    /// The category palette, by the index the Records/Atlas models carry (0 coral, 1 blue,
    /// 2 grape, 3 mint, 4 teal, 5 orange). Fill keys; `CategoryText` is the text variant.
    public static string CategoryFill(int index) => index switch
    {
        0 => Coral, 1 => Blue, 2 => Grape, 3 => Mint, 4 => Teal, 5 => Orange, _ => InkSoft,
    };

    public static string CategoryText(int index) => index switch
    {
        0 => CoralText, 1 => BlueText, 2 => GrapeText, 3 => MintText, 4 => TealText, 5 => OrangeText, _ => InkSoft,
    };

    /// The text colour for a pop fill (D4, §12.2): ink on coral/yellow/mint/pink/teal/orange,
    /// white on blue/grape. Body and caption text; hero titles use `OnPopTitle`.
    public static string OnPop(string fillKey) => fillKey is Blue or Grape ? OnDeepPop : InkFixed;

    /// Hero TITLES (large text, 3:1): white stays on coral as well as blue and grape (D4).
    public static string OnPopTitle(string fillKey) => fillKey is Blue or Grape or Coral ? OnDeepPop : InkFixed;

    public static T Fg<T>(this T c, string key) where T : Control
    {
        var p = c switch
        {
            TextBlock => TextBlock.ForegroundProperty,
            TemplatedControl => TemplatedControl.ForegroundProperty,
            ContentPresenter => ContentPresenter.ForegroundProperty,
            _ => Avalonia.Controls.Documents.TextElement.ForegroundProperty,
        };
        c.Bind(p, c.GetResourceObservable(key));
        return c;
    }

    public static T Back<T>(this T c, string key) where T : Control
    {
        AvaloniaProperty p = c switch
        {
            Avalonia.Controls.Border => Avalonia.Controls.Border.BackgroundProperty,
            Panel => Panel.BackgroundProperty,
            TemplatedControl => TemplatedControl.BackgroundProperty,
            ContentPresenter => ContentPresenter.BackgroundProperty,
            _ => throw new System.ArgumentException($"No background on {c.GetType().Name}"),
        };
        c.Bind(p, c.GetResourceObservable(key));
        return c;
    }

    public static T Edge<T>(this T c, string key) where T : Control
    {
        AvaloniaProperty p = c switch
        {
            Avalonia.Controls.Border => Avalonia.Controls.Border.BorderBrushProperty,
            TemplatedControl => TemplatedControl.BorderBrushProperty,
            _ => throw new System.ArgumentException($"No border on {c.GetType().Name}"),
        };
        c.Bind(p, c.GetResourceObservable(key));
        return c;
    }

    public static T Fill<T>(this T s, string key) where T : Shape
    {
        s.Bind(Shape.FillProperty, s.GetResourceObservable(key));
        return s;
    }

    public static T Stroke<T>(this T s, string key) where T : Shape
    {
        s.Bind(Shape.StrokeProperty, s.GetResourceObservable(key));
        return s;
    }

    /// A type size from the ramp (Fs11..Fs60), bound so it follows Windows' Text size live.
    public static T Size<T>(this T c, double basePt) where T : Control
    {
        var key = TextScale.KeyFor(basePt);
        var p = c switch
        {
            TextBlock => TextBlock.FontSizeProperty,
            TemplatedControl => TemplatedControl.FontSizeProperty,
            _ => Avalonia.Controls.Documents.TextElement.FontSizeProperty,
        };
        if (key is null) c.SetValue(p, TextScaling.Size(basePt, TextScale.Factor));
        else c.Bind(p, c.GetResourceObservable(key));
        return c;
    }

    /// The resolved brush for a key in the app's CURRENT theme, for the rare call site
    /// that needs a value rather than a binding (a Skia render). Prefer Fg/Back.
    public static IBrush Brush(string key, ThemeVariant? variant = null)
    {
        var app = Application.Current;
        if (app is not null && app.TryGetResource(key, variant ?? app.ActualThemeVariant, out var v) && v is IBrush b)
            return b;
        return Brushes.Transparent;
    }

    public static Color ColorOf(string key, ThemeVariant? variant = null) =>
        Brush(key, variant) is ISolidColorBrush s ? s.Color : Colors.Transparent;

    /// Wraps content so it resolves the LIGHT tokens: the content of a pop-filled card (a
    /// "light island", DARK-MODE-DESIGN §12.3), share images and print sheets (§6).
    /// The scope re-binds the inherited text colour too: a variant scope changes which
    /// resources resolve below it, but Foreground is an INHERITED value that was already
    /// resolved above it (cream, in dark), so without this the island's text stays cream.
    public static ThemeVariantScope Light(Control content)
    {
        var scope = new ThemeVariantScope { RequestedThemeVariant = ThemeVariant.Light, Child = content };
        scope.Bind(Avalonia.Controls.Documents.TextElement.ForegroundProperty, scope.GetResourceObservable(Ink));
        return scope;
    }
}
