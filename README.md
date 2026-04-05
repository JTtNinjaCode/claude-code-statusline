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

## How it works

Claude Code supports a custom `statusLine` command that is called on every render cycle. The script receives a JSON payload via stdin containing session data, and outputs up to 3 lines of ANSI-colored text that Claude Code renders below the prompt.

```
Claude Code  →  JSON via stdin  →  statusline.sh  →  ANSI text  →  rendered below prompt
```

**Data sources**

The script combines two sources to build the display:

1. **JSON input** (provided by Claude Code at runtime):
   - Model name
   - Current working directory
   - Cost, context window usage percentage, token counts
   - Rate limit percentages and reset timestamps
   - Vim mode, active subagent name

2. **Filesystem** (read directly by the script):
   - Enabled plugins — parsed from `settings.json` / `settings.local.json`
   - Memory files — counted from `~/.claude/projects/<project>/memory/`
   - CLAUDE.md files — walked from project root up through parent dirs to `$HOME`, plus `~/.claude/CLAUDE.md`
   - Git info — branch, modified/added/deleted file counts, remote URL

**Progress bars**

All three progress bars (context, 5h rate limit, 7d rate limit) use the same `make_bar` function with rounded fill calculation `(pct * width + 50) / 100`. Color transitions follow the brand palette: green (< 50%) → orange (50–79%) → red (≥ 80%).

## Context prefix tracking

The `plugin·N mem·N md·N` display on line 1 reflects the actual context prefix composition for the current session:

- **plugin** — enabled plugins (global `~/.claude/settings.json` + local `.claude/settings.json` + `.claude/settings.local.json`), only counts `true` entries
- **mem** — memory files in the current project's memory directory (`~/.claude/projects/.../memory/`)
- **md** — CLAUDE.md files loaded: `~/.claude/CLAUDE.md` + each directory level from project root up to `$HOME`
