#!/usr/bin/env bash
# Copies what the site publishes, and nothing else, into a folder. pages.yml deploys from it;
# web-tests.yml and tools/preflight.py run it before a merge, so a page left off the list is
# found before main is red.
#   bash tools/stage_site.sh OUT
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:?usage: bash tools/stage_site.sh OUT}
mkdir -p "$out"
for item in index.html 404.html privacy.html terms.html support.html refunds.html \
            manifest.json sw.js \
            robots.txt sitemap.xml CNAME .nojekyll css js assets branding data press \
            .well-known; do
  [ -e "$item" ] && cp -r "$item" "$out"/
done
test -f "$out"/index.html   # fail loudly if the site root is missing

# This allowlist is copy-only: a page added to the repo but not to the list
# is silently 404 while every LINK to it deploys fine. That is exactly how
# refunds.html shipped as a dead link. Any root .html must be staged.
missing=""
for f in *.html; do
  [ -e "$out/$f" ] || missing="$missing $f"
done
if [ -n "$missing" ]; then
  echo "::error::Root page(s) not staged — add them to the allowlist AND the paths: trigger:$missing"
  exit 1
fi
echo "Staged $(du -sh "$out" | cut -f1) across $(find "$out" -type f | wc -l | tr -d ' ') files"
