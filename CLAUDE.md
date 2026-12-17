@AGENTS.md

## Claude Code

The project instructions live in `AGENTS.md`, imported above, so every
agent reads the same file. Edit `AGENTS.md`, not this one. Only notes
that apply to Claude Code alone belong here.

- **Skills** come from the plugins registered in `.claude/settings.json`
  (`universal-app-skills` and `swift-ios-skills`), named `plugin:skill`,
  such as `app-method:learning-orientation-design`. Claude Code loads
  them on its own; invoke one by name when its trigger in the AGENTS.md
  table matches.
- **Auto memory** is the memory ratchet's home:
  `~/.claude/projects/<repo>/memory/`, with `MEMORY.md` as its index.
  Save corrections and confirmed choices there with a `**Why:**` line.
- **Platform notes**: `docs/AGENT-NOTES.md` is not loaded on its own.
  Open its Apple, Android, or Windows section before touching that
  platform.
