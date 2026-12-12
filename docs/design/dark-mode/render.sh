#!/bin/sh
# Renders mockups.html to PNG with headless Chrome. Usage: sh docs/design/dark-mode/render.sh
cd "$(dirname "$0")"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
for s in home question records settings assets; do
  H=1080; [ "$s" = assets ] && H=1520
  D=$(mktemp -d)
  "$CHROME" --headless=new --mute-audio --user-data-dir="$D" --hide-scrollbars \
    --force-device-scale-factor=2 --window-size=1760,$H \
    --virtual-time-budget=2000 --screenshot="$PWD/dark-mode-$s.png" "file://$PWD/mockups.html?s=$s" 2>/dev/null
  rm -rf "$D"
done
ls -la *.png
