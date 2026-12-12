#!/bin/bash
# Runs at every Claude Code session start. Claude Code already loads CLAUDE.md
# on its own, so this adds only the live state: the newest "Current state"
# section of SCRATCHPAD.md.

if [ -f "SCRATCHPAD.md" ]; then
  echo "=== CURRENT STATE (from SCRATCHPAD.md) ==="
  awk 'tolower($0) ~ /^## current state/ { if (on) exit; on = 1 } on' SCRATCHPAD.md
  echo "=== END CURRENT STATE ==="
fi
