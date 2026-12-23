#!/usr/bin/env python3
"""No Apple TV text or symbol under 23 pt (docs/design/tvOS-DESIGN.md 4.1)."""
import pathlib, re, sys

SMALL = re.compile(r"(?:size:|scaledFont\()\s*(\d+)\b")
root = pathlib.Path(__file__).resolve().parents[1] / "TidbitsTrivia" / "tvOS"
files = sorted(root.glob("*.swift"))
bad = [f"{f.name}:{n}: {size} pt"
       for f in files
       for n, line in enumerate(f.read_text().splitlines(), 1)
       for size in SMALL.findall(line) if "font" in line and int(size) < 23]
if not files or bad:
    print("\n".join(bad) or "no tvOS sources found")
    sys.exit(1)
print(f"tvOS type floor: {len(files)} files, nothing under 23 pt")
