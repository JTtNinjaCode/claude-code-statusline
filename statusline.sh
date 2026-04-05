#!/bin/bash
input=$(cat)


# Parse JSON
MODEL=$(echo "$input" | jq -r '.model.display_name // "Claude"')
DIR=$(echo "$input" | jq -r '.workspace.current_dir')
COST=$(echo "$input" | jq -r '.cost.total_cost_usd // 0')
PCT=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
VIM_MODE=$(echo "$input" | jq -r '.vim.mode // empty')
AGENT=$(echo "$input" | jq -r '.agent.name // empty')


# Rate limits
RATE_5H=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
RATE_7D=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
RESET_5H=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
RESET_7D=$(echo "$input" | jq -r '.rate_limits.seven_day.resets_at // empty')


# Tokens
TOTAL_IN_TOKENS=$(echo "$input" | jq -r '.context_window.total_input_tokens // empty')
TOTAL_OUT_TOKENS=$(echo "$input" | jq -r '.context_window.total_output_tokens // empty')


# Cache tokens
CACHE_READ=$(echo "$input" | jq -r '.context_window.current_usage.cache_read_input_tokens // empty')
CACHE_CREATE=$(echo "$input" | jq -r '.context_window.current_usage.cache_creation_input_tokens // empty')
CUR_INPUT=$(echo "$input" | jq -r '.context_window.current_usage.input_tokens // empty')


# ── Colors ────────────────────────────────────────────────────
RESET='\033[0m'; DIM='\033[2m'; WHITE='\033[97m'
# Claude brand colors (#d47255, #6a9bcc, #788c5d, #ab2b3f)
C_ORANGE='\033[38;2;212;114;85m'
C_BLUE='\033[38;5;110m'
C_GREEN='\033[38;5;65m'
C_RED='\033[38;2;171;43;63m'

SEP="${DIM} | ${RESET}"


# ── Helper: color by percentage ───────────────────────────────
color_pct() {
  local val=$1
  if [ "$val" -ge 80 ]; then echo "$C_RED"
  elif [ "$val" -ge 50 ]; then echo "$C_ORANGE"
  else echo "$C_GREEN"; fi
}


# ── Helper: build progress bar ────────────────────────────────
make_bar() {
  local pct=$1 width=$2
  local bar_color=$(color_pct "$pct")
  local filled=$(( (pct * width + 50) / 100 ))
  local empty=$(( width - filled ))
  local bar=""
  for i in $(seq 1 $filled); do bar="${bar}${bar_color}█${RESET}"; done
  for i in $(seq 1 $empty); do bar="${bar}${DIM}▒${RESET}"; done
  printf '%s' "$bar"
}

# ── Helper: format elapsed for 5h window ──────────────────────
fmt_usage_5h() {
  local reset_at=$1
  local now=$(date +%s)
  local remaining=$(( reset_at - now ))
  [ "$remaining" -lt 0 ] && remaining=0
  local elapsed=$(( 18000 - remaining ))
  [ "$elapsed" -lt 0 ] && elapsed=0
  local h=$(( elapsed / 3600 ))
  local m=$(( (elapsed % 3600) / 60 ))
  printf "%dh %dm / 5h" "$h" "$m"
}

# ── Helper: format elapsed for 7d window ──────────────────────
fmt_usage_7d() {
  local reset_at=$1
  local now=$(date +%s)
  local remaining=$(( reset_at - now ))
  [ "$remaining" -lt 0 ] && remaining=0
  local elapsed=$(( 604800 - remaining ))
  [ "$elapsed" -lt 0 ] && elapsed=0
  local d=$(( elapsed / 86400 ))
  local h=$(( (elapsed % 86400) / 3600 ))
  if [ "$h" -gt 0 ]; then
    printf "%dd %dh / 7d" "$d" "$h"
  else
    printf "%dd / 7d" "$d"
  fi
}


# ── Helper: format token count (K) ───────────────────────────
fmt_tokens() {
  local t=$1
  if [ -z "$t" ] || [ "$t" = "null" ]; then echo "0"; return; fi
  if [ "$t" -ge 1000000 ]; then
    printf "%.1fM" "$(echo "scale=1; $t / 1000000" | bc)"
  elif [ "$t" -ge 1000 ]; then
    printf "%.1fK" "$(echo "scale=1; $t / 1000" | bc)"
  else
    echo "$t"
  fi
}


# ── Context info (plugins, MCP, hooks, CLAUDE.md) ────────────
SETTINGS="$HOME/.claude/settings.json"
LOCAL_SETTINGS="${DIR}/.claude/settings.json"
LOCAL_SETTINGS_LOCAL="${DIR}/.claude/settings.local.json"

CTX_PARTS=""
_add_ctx() {
  local label=$1 count=$2
  [ -n "$CTX_PARTS" ] && CTX_PARTS="${CTX_PARTS} "
  CTX_PARTS="${CTX_PARTS}${DIM}${label}·${RESET}${WHITE}${count}${RESET}"
}

PLUGIN_COUNT=0
for s in "$SETTINGS" "$LOCAL_SETTINGS" "$LOCAL_SETTINGS_LOCAL"; do
  [ -f "$s" ] || continue
  PLUGIN_COUNT=$(( PLUGIN_COUNT + $(jq '[.enabledPlugins // {} | to_entries[] | select(.value == true)] | length' "$s" 2>/dev/null || echo 0) ))
done
CLAUDE_MD_COUNT=0
[ -f "$HOME/.claude/CLAUDE.md" ] && CLAUDE_MD_COUNT=$((CLAUDE_MD_COUNT + 1))
_d="$DIR"
while [ "$_d" != "/" ]; do
  [ -f "$_d/CLAUDE.md" ] && CLAUDE_MD_COUNT=$((CLAUDE_MD_COUNT + 1))
  [ "$_d" = "$HOME" ] && break
  _d=$(dirname "$_d")
done
PROJECT_KEY=$(echo "$DIR" | sed 's|/|-|g')
MEM_COUNT=$(find "$HOME/.claude/projects/${PROJECT_KEY}/memory" -name "*.md" 2>/dev/null | wc -l | tr -d ' ')

_add_ctx "plugin" "$PLUGIN_COUNT"
_add_ctx "mem" "$MEM_COUNT"
_add_ctx "md" "$CLAUDE_MD_COUNT"


# ── Git info ──────────────────────────────────────────────────
BRANCH=""
git rev-parse --git-dir > /dev/null 2>&1 && BRANCH="$(git branch --show-current 2>/dev/null)"

REPO_LINK="${DIR##*/}"
REMOTE=$(git remote get-url origin 2>/dev/null | sed 's/git@github.com:/https:\/\/github.com\//' | sed 's/\.git$//')
if [ -n "$REMOTE" ]; then
  REPO_NAME=$(basename "$REMOTE")
  REPO_LINK=$(printf '%b' "\e]8;;${REMOTE}\a${REPO_NAME}\e]8;;\a")
fi


# ── Context bar ───────────────────────────────────────────────
BAR_COLOR=$(color_pct "$PCT")
BAR_W=10
FILLED=$(((PCT * BAR_W + 50) / 100)); EMPTY=$((BAR_W - FILLED))
BAR=""
for i in $(seq 1 $FILLED); do BAR="${BAR}${BAR_COLOR}█${RESET}"; done
for i in $(seq 1 $EMPTY); do BAR="${BAR}${DIM}▒${RESET}"; done


# ── Git file stats ────────────────────────────────────────────
GIT_STATS=""
if git rev-parse --git-dir > /dev/null 2>&1; then
  GIT_M=$(git diff --name-only 2>/dev/null | wc -l | tr -d ' ')
  GIT_A=$(git ls-files --others --exclude-standard 2>/dev/null | wc -l | tr -d ' ')
  GIT_D=$(git diff --diff-filter=D --name-only 2>/dev/null | wc -l | tr -d ' ')
  PARTS=""
  [ "$GIT_M" -gt 0 ] 2>/dev/null && PARTS="${C_ORANGE}${GIT_M}M${RESET}"
  [ "$GIT_A" -gt 0 ] 2>/dev/null && { [ -n "$PARTS" ] && PARTS="${PARTS} "; PARTS="${PARTS}${C_GREEN}${GIT_A}A${RESET}"; }
  [ "$GIT_D" -gt 0 ] 2>/dev/null && { [ -n "$PARTS" ] && PARTS="${PARTS} "; PARTS="${PARTS}${C_RED}${GIT_D}D${RESET}"; }
  [ -n "$PARTS" ] && GIT_STATS="${PARTS}"
fi


# ── Cache hit rate ────────────────────────────────────────────
CACHE_HIT=""
if [ -n "$CACHE_READ" ] && [ -n "$CUR_INPUT" ] && [ "$CUR_INPUT" != "0" ] && [ "$CUR_INPUT" != "null" ]; then
  CACHE_TOTAL=$((CACHE_READ + CUR_INPUT + ${CACHE_CREATE:-0}))
  if [ "$CACHE_TOTAL" -gt 0 ]; then
    CACHE_PCT=$((CACHE_READ * 100 / CACHE_TOTAL))
    CACHE_C=$(color_pct "$((100 - CACHE_PCT))")
    CACHE_HIT="${DIM}cache${RESET} ${CACHE_C}${CACHE_PCT}%${RESET}"
  fi
fi


# ══════════════════════════════════════════════════════════════
# LINE 1: Model + Repo + Branch + Lines + Files + Agent
# ══════════════════════════════════════════════════════════════
L1="${C_ORANGE}${MODEL}${RESET}"
L1="${L1}${SEP}${C_BLUE}${REPO_LINK}${RESET}"
[ -n "$BRANCH" ] && L1="${L1} ${DIM}(${BRANCH})${RESET}"
[ -n "$CTX_PARTS" ] && L1="${L1}${SEP}${CTX_PARTS}"
[ -n "$GIT_STATS" ] && L1="${L1}${SEP}${GIT_STATS}"
[ -n "$AGENT" ] && L1="${L1}${SEP}${C_BLUE}${AGENT}${RESET}"
[ -n "$VIM_MODE" ] && {
  if [ "$VIM_MODE" = "NORMAL" ]; then
    L1="${L1}${SEP}${C_BLUE}NOR${RESET}"
  else
    L1="${L1}${SEP}${C_GREEN}INS${RESET}"
  fi
}


# ══════════════════════════════════════════════════════════════
# LINE 2: Context bar + Usage bars (5h & 7d)
# ══════════════════════════════════════════════════════════════
L2="${DIM}context${RESET} ${BAR} ${BAR_COLOR}${PCT}%${RESET}"

USAGE_LINE=""
if [ -n "$RATE_5H" ]; then
  R5_INT=$(printf "%.0f" "$RATE_5H")
  R5_C=$(color_pct "$R5_INT")
  R5_BAR=$(make_bar "$R5_INT" 10)
  USAGE_LINE="${R5_BAR} ${R5_C}${R5_INT}%${RESET}"
  if [ -n "$RESET_5H" ] && [ "$RESET_5H" != "null" ]; then
    USAGE_LINE="${USAGE_LINE} ${DIM}($(fmt_usage_5h "$RESET_5H"))${RESET}"
  fi
fi

if [ -n "$RATE_7D" ]; then
  R7_INT=$(printf "%.0f" "$RATE_7D")
  R7_BAR=$(make_bar "$R7_INT" 10)
  R7_C=$(color_pct "$R7_INT")
  [ -n "$USAGE_LINE" ] && USAGE_LINE="${USAGE_LINE} ${DIM}|${RESET} "
  USAGE_LINE="${USAGE_LINE}${R7_BAR} ${R7_C}${R7_INT}%${RESET}"
  if [ -n "$RESET_7D" ] && [ "$RESET_7D" != "null" ]; then
    USAGE_LINE="${USAGE_LINE} ${DIM}($(fmt_usage_7d "$RESET_7D"))${RESET}"
  fi
fi

[ -n "$USAGE_LINE" ] && L2="${L2}${SEP}${DIM}usage${RESET} ${USAGE_LINE}"


# ══════════════════════════════════════════════════════════════
# LINE 3: Cache hit rate + Tokens + API wait + Current token detail
# ══════════════════════════════════════════════════════════════
L3=""
[ -n "$CACHE_HIT" ] && L3="${CACHE_HIT}"

IN_FMT=$(fmt_tokens "$TOTAL_IN_TOKENS")
OUT_FMT=$(fmt_tokens "$TOTAL_OUT_TOKENS")
TOKENS_PART="${DIM}in${RESET} ${WHITE}${IN_FMT}${RESET} ${DIM}out${RESET} ${WHITE}${OUT_FMT}${RESET}"
[ -n "$L3" ] && L3="${L3}${SEP}${TOKENS_PART}" || L3="${TOKENS_PART}"


CUR_IN_FMT=$(fmt_tokens "$CUR_INPUT")
CACHE_R_FMT=$(fmt_tokens "$CACHE_READ")
CACHE_C_FMT=$(fmt_tokens "$CACHE_CREATE")
L3="${L3}${SEP}${DIM}cur${RESET} ${WHITE}${CUR_IN_FMT}${RESET} ${DIM}in${RESET} ${WHITE}${CACHE_R_FMT}${RESET} ${DIM}read${RESET} ${WHITE}${CACHE_C_FMT}${RESET} ${DIM}write${RESET}"


# ── Output ────────────────────────────────────────────────────
echo -e "$L1"
echo -e "$L2"
echo -e "$L3"
