# claude-statusline

A custom statusline script for [Claude Code](https://claude.ai/code) using the Claude brand color palette.

## Features

**Line 1 — Session info**
- Model name
- Repo name with clickable link (if git remote exists) + branch
- Context prefix composition: `plugin·N mem·N md·N`
- Git file stats (modified / added / deleted) — only shown when non-zero
- Active subagent name (if any)
- Vim mode indicator (`NOR` / `INS`)

**Line 2 — Usage**
- Context window progress bar + percentage
- API rate limit bars: 5h and 7d with elapsed/total time

**Line 3 — Token detail**
- Cache hit rate
- Total input / output tokens
- Current turn token breakdown (input, cache read, cache write)

## Colors

All colors use the official Claude / Anthropic brand palette:

| Variable | Hex | Usage |
|----------|-----|-------|
| `C_ORANGE` | `#d47255` | Model name, cost, output tokens |
| `C_BLUE` | `#6a9bcc` | Repo, agent, vim NOR, input tokens |
| `C_GREEN` | `#788c5d` | Low usage (< 50%) |
| `C_RED` | `#ab2b3f` | High usage (≥ 80%) |
| `WHITE` | `#ffffff` | Values and counts |
| `DIM` | — | Labels and separators |

## Requirements

- `jq`
- `git` (optional, for repo/branch/stats)
- A terminal with truecolor support

## Installation

1. Copy `statusline.sh` to `~/.claude/statusline.sh`
2. Make it executable:
   ```bash
   chmod +x ~/.claude/statusline.sh
   ```
3. Add to `~/.claude/settings.json`:
   ```json
   {
     "statusLine": {
       "type": "command",
       "command": "bash ~/.claude/statusline.sh"
     }
   }
   ```

## Context prefix tracking

The `plugin·N mem·N md·N` display on line 1 reflects the actual context prefix composition for the current session:

- **plugin** — enabled plugins (global `~/.claude/settings.json` + local `.claude/settings.json` + `.claude/settings.local.json`), only counts `true` entries
- **mem** — memory files in the current project's memory directory (`~/.claude/projects/.../memory/`)
- **md** — CLAUDE.md files loaded: `~/.claude/CLAUDE.md` + each directory level from project root up to `$HOME`
