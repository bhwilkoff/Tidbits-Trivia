@AGENTS.md
@docs/AGENT-RULES.md

## Claude Code

Both files above load every session. Edit `AGENTS.md`, not this one; the
rules file is the template's. Only notes for Claude Code alone belong here.

- **Skills** come from the plugins in `.claude/settings.json`, named
  `plugin:skill`. Invoke one by name when its description matches.
- **Memory** is `~/.claude/projects/<repo>/memory/`, with `MEMORY.md` as
  its index.
