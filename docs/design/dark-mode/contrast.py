#!/usr/bin/env python3
"""WCAG 2.2 contrast audit for the Tidbits palette, light (as shipped) and the three
proposed dark directions. Run:  python3 docs/design/dark-mode/contrast.py [--md]

Relative luminance per WCAG 2.2 (sRGB threshold 0.04045). Thresholds:
  text   = 4.5:1 (SC 1.4.3, normal text)
  large  = 3.0:1 (SC 1.4.3, >= 18pt regular or 14pt bold: hero titles, L1/L2)
  ui     = 3.0:1 (SC 1.4.11, component boundaries, state indicators)
Translucent tints are composited over their real base before measuring.
"""
import sys

def hx(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

def mix(fg, bg, a):
    """fg at alpha a over bg (both hex) -> hex."""
    f, b = hx(fg), hx(bg)
    return '#%02X%02X%02X' % tuple(round(f[i] * a + b[i] * (1 - a)) for i in range(3))

def lum(h):
    def ch(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(c) for c in hx(h))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b

def ratio(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)

POPS = ['coral', 'blue', 'yellow', 'mint', 'grape', 'pink', 'teal']

# ---------------------------------------------------------------- token sets
LIGHT = dict(
    bg='#FBF3E4', bgDeep='#F3E7CE', surface='#FFFFFF', surfaceRaised='#FFFFFF',
    ink='#1A1714', inkSoft='#6B6157', border='#1A1714', shadow='#1A1714',
    coral='#FF5C5C', blue='#2D5BFF', yellow='#FFC93C', mint='#2FCB8A',
    grape='#8B5CF6', pink='#FF5DA2', teal='#13B6C9',
    # pop used as TEXT (light today: the pop itself; legibleAccent swaps yellow/mint to ink)
    coralText='#FF5C5C', blueText='#2D5BFF', yellowText='#1A1714', mintText='#1A1714',
    grapeText='#8B5CF6', pinkText='#FF5DA2', tealText='#13B6C9',
    # what sits ON each pop fill today (legibleForeground: ink on yellow/mint, else white)
    onCoral='#FFFFFF', onBlue='#FFFFFF', onYellow='#1A1714', onMint='#1A1714',
    onGrape='#FFFFFF', onPink='#FFFFFF', onTeal='#FFFFFF',
    correctText='#1E9E6A', onInk='#FFFFFF',
)

# Direction A, "Die-cut" (RECOMMENDED): lifted warm-charcoal canvas, light die-cut
# edge, the hard shadow stays a dark slab.
DARK_A = dict(
    bg='#2A2521', bgDeep='#1E1A17', surface='#3A342E', surfaceRaised='#453E37',
    ink='#F7EFE2', inkSoft='#C8BDAE', border='#E6DCCB', shadow='#080706',
    coral='#FF5C5C', blue='#2D5BFF', yellow='#FFC93C', mint='#2FCB8A',
    grape='#7C4DEF', pink='#FF5DA2', teal='#13B6C9',
    coralText='#FF8A85', blueText='#93AAFF', yellowText='#FFD266', mintText='#5FDDA6',
    grapeText='#BBA1FF', pinkText='#FF8FBF', tealText='#4FD3E2',
    onCoral='#1A1714', onBlue='#FFFFFF', onYellow='#1A1714', onMint='#1A1714',
    onGrape='#FFFFFF', onPink='#1A1714', onTeal='#1A1714',
    correctText='#5FDDA6', onInk='#1A1714',
)

# Direction B, "Negative": near-black canvas, cream edge AND cream shadow.
DARK_B = dict(DARK_A,
    bg='#13110F', bgDeep='#0B0A09', surface='#1F1B18', surfaceRaised='#2A2520',
    inkSoft='#B9AE9F', border='#F2E8D7', shadow='#F2E8D7',
)

# Direction C, "Color slab": tonal edge, the hard shadow takes a pop (deep shade).
DARK_C = dict(DARK_A,
    bg='#1C1916', bgDeep='#141210', surface='#2D2824', surfaceRaised='#38322C',
    inkSoft='#BDB2A3', border='#4D453D', shadow='#C4473F',  # neutral-card slab = deep coral
)

SETS = [('Light (shipped)', LIGHT), ('Dark A Die-cut', DARK_A),
        ('Dark B Negative', DARK_B), ('Dark C Color slab', DARK_C)]

def pairings(t):
    """(label, fg, bg, kind) — kind in text|large|ui|info."""
    P = []
    for base in ('bg', 'surface', 'bgDeep', 'surfaceRaised'):
        P.append((f'ink on {base}', t['ink'], t[base], 'text'))
    for base in ('bg', 'surface', 'bgDeep'):
        P.append((f'inkSoft on {base}', t['inkSoft'], t[base], 'text'))
    for p in POPS:
        P.append((f'text on {p} fill', t['on' + p.capitalize()], t[p], 'text'))
        P.append((f'{p} hero title (large) on fill', t['on' + p.capitalize()], t[p], 'large'))
    for p in POPS:
        P.append((f'{p} as text on surface', t[p + 'Text'], t['surface'], 'text'))
        P.append((f'{p} as text on bg', t[p + 'Text'], t['bg'], 'text'))
    P.append(('link (blue text) on bgDeep reveal', t['blueText'], t['bgDeep'], 'text'))
    P.append(('correct label text on surface', t['correctText'], t['surface'], 'text'))
    P.append(('label on ink button (Next)', t['onInk'], t['ink'], 'text'))
    if t is LIGHT:  # web-only literals found in css/styles.css
        P.append(('web .opt.correct / .traj.up: white on mint', '#FFFFFF', t['mint'], 'text'))
        P.append(('web .ans: mint text on surface', t['mint'], t['surface'], 'text'))
        P.append(('Windows BrandPrimary #FF5C35 + white', '#FFFFFF', '#FF5C35', 'text'))
    # 18% category tints (stat tiles, scorecard): light mixes with WHITE, dark with surface
    for p in ('grape', 'blue', 'mint'):
        tint = mix(t[p], t['surface'], 0.18)
        P.append((f'ink on {p} 18% tint', t['ink'], tint, 'text'))
        P.append((f'inkSoft label on {p} tint', t['inkSoft'], tint, 'text'))
    # non-text
    P.append(('card edge: border vs bg', t['border'], t['bg'], 'ui'))
    P.append(('card edge: border vs surface', t['border'], t['surface'], 'ui'))
    P.append(('hard shadow vs bg', t['shadow'], t['bg'], 'info'))
    P.append(('surface vs bg (fill step)', t['surface'], t['bg'], 'info'))
    for p in POPS:
        P.append((f'{p} fill edge vs bg', t[p], t['bg'], 'info'))
    P.append(('border vs coral fill (die-cut on hero)', t['border'], t['coral'], 'info'))
    return P

TH = dict(text=4.5, large=3.0, ui=3.0, info=0)

def run(md=False):
    fails = {}
    for name, t in SETS:
        rows = pairings(t)
        if md:
            print(f'\n#### {name}\n\n| Pairing | FG | BG | Ratio | Need | Result |\n|---|---|---|---|---|---|')
        else:
            print(f'\n== {name}')
        for label, fg, bg, kind in rows:
            r = ratio(fg, bg)
            need = TH[kind]
            res = 'n/a' if kind == 'info' else ('PASS' if r >= need else 'FAIL')
            if res == 'FAIL':
                fails.setdefault(name, []).append((label, round(r, 2)))
            if md:
                print(f'| {label} | `{fg}` | `{bg}` | {r:.2f} | {need or "-"} | {res} |')
            else:
                print(f'  {label:42s} {fg} on {bg}  {r:5.2f}  {res}')
    print('\nFAILURES')
    for name, f in fails.items():
        print(f'  {name}: ' + '; '.join(f'{l} {r}' for l, r in f))

if __name__ == '__main__':
    run('--md' in sys.argv)
