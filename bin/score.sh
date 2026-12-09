#!/usr/bin/env bash
#
# Shell Score Challenge
# Scans your dotfiles, local overrides, shell history, project files, personal
# scripts and environment, then awards points, a rank and achievements.
#
# Requires Bash 4.4+ (associative arrays and empty-array expansion under set -u).

set -euo pipefail
shopt -s nullglob

readonly VERSION="2.0.0"

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

readonly HISTORY_BONUS_LINES=100
readonly HISTORY_BONUS_POINTS=2
readonly SCRIPT_POINT_CAP=10
readonly TOOLSMITH_MIN_SCRIPTS=5
readonly -a CATEGORIES=(config local history misc scripts environment)
readonly -a ENV_VARS=(NVM_DIR MANPAGER XDG_SESSION_TYPE EDITOR)
readonly -a SCRIPT_DIRS=("$HOME/.local/bin")

# Shell, editor and tool configuration files (1 point each)
readonly -a CONFIG_FILES=(
  "$HOME/.profile"
  "$HOME/.bash_logout" "$HOME/.bash_profile" "$HOME/.bashrc"
  "$HOME/.zshrc" "$HOME/.zshenv" "$HOME/.p10k.zsh"
  "$HOME/.config/fish/config.fish"
  "$HOME/.gitconfig"
  "$HOME/.vimrc"
  "$HOME/.Xresources"
)

# Local overrides show personal tailoring (2 points each)
readonly -a LOCAL_FILES=(
  "$HOME/.bashrc.local"
  "$HOME/.zshrc.local"
  "$HOME/.config/fish/local.fish"
  "$HOME/.gitconfig.local"
)

# Shell and tool history (1 point each, plus a bonus for long history)
readonly -a HISTORY_FILES=(
  "$HOME/.bash_history"
  "$HOME/.zsh_history"
  "$HOME/.local/share/fish/fish_history"
  "$HOME/.node_repl_history"
  "$HOME/.python_history"
  "$HOME/.viminfo"
)

# Miscellaneous project files (1 point each)
readonly -a MISC_FILES=(
  "$HOME/.gitignore"
  "$HOME/LICENSE"
  "$HOME/README.md"
)

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

SCORE=0
PLAYER=""
QUIET=0
JSON=0
USE_COLOR=1
SCRIPT_COUNT=0
HISTORY_LONG_COUNT=0
ENV_SET_COUNT=0
IS_WAYLAND=0
FOUND=0          # set by score_files: number of files present
CONFIG_FOUND=0
LOCAL_FOUND=0

declare -A CATEGORY_SCORES=()
for _cat in "${CATEGORIES[@]}"; do
  CATEGORY_SCORES[$_cat]=0
done
unset _cat

EVENT_CATEGORIES=()
EVENT_POINTS=()
EVENT_REASONS=()
ACHIEVEMENT_NAMES=()
ACHIEVEMENT_DESCS=()

BOLD=""
DIM=""
GREEN=""
CYAN=""
RESET=""

# ---------------------------------------------------------------------------
# Utility functions
# ---------------------------------------------------------------------------

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Scores your shell setup and reports a breakdown, rank and achievements.

  -q, --quiet     Print only the score and rank.
      --json      Emit the full report as JSON.
      --no-color  Disable coloured output (NO_COLOR is also honoured).
      --version   Show the version and exit.
  -h, --help      Show this help.
EOF
}

setup_colour() {
  if (( USE_COLOR )) && [[ -z ${NO_COLOR:-} ]] && [[ -t 1 ]]; then
    BOLD=$'\e[1m'
    GREEN=$'\e[32m'
    CYAN=$'\e[36m'
    RESET=$'\e[0m'
  fi
}

# Pretty path: replace $HOME with ~ for display
show_path() {
  printf '%s' "${1/#"$HOME"/"~"}"
}

# Record a scoring event and update the totals
record() {
  local category=$1 points=$2 reason=$3
  SCORE=$((SCORE + points))
  CATEGORY_SCORES[$category]=$((CATEGORY_SCORES[$category] + points))
  EVENT_CATEGORIES+=("$category")
  EVENT_POINTS+=("$points")
  EVENT_REASONS+=("$reason")
}

unlock() {
  ACHIEVEMENT_NAMES+=("$1")
  ACHIEVEMENT_DESCS+=("$2")
}

rank_for() {
  if (( SCORE >= 40 )); then
    echo "Grand Master"
  elif (( SCORE >= 25 )); then
    echo "Shell Wizard"
  elif (( SCORE >= 10 )); then
    echo "Apprentice"
  else
    echo "Novice"
  fi
}

json_escape() {
  local s=$1
  s=${s//\\/'\\'}
  s=${s//\"/'\"'}
  s=${s//$'\n'/'\n'}
  s=${s//$'\t'/'\t'}
  printf '%s' "$s"
}

# ---------------------------------------------------------------------------
# Scoring functions
# ---------------------------------------------------------------------------

# score_files CATEGORY POINTS LABEL FILE...
# Records one event per existing file and sets FOUND to the count present.
score_files() {
  local category=$1 points=$2 label=$3 file
  shift 3
  FOUND=0
  for file in "$@"; do
    if [[ -f $file ]]; then
      FOUND=$((FOUND + 1))
      record "$category" "$points" "$label: $(show_path "$file")"
    fi
  done
}

score_history() {
  local file lines
  for file in "${HISTORY_FILES[@]}"; do
    [[ -f $file ]] || continue
    record history 1 "history: $(show_path "$file")"
    lines=$(wc -l < "$file" 2>/dev/null | tr -d '[:space:]') || lines=0
    lines=${lines:-0}
    if (( lines >= HISTORY_BONUS_LINES )); then
      HISTORY_LONG_COUNT=$((HISTORY_LONG_COUNT + 1))
      record history "$HISTORY_BONUS_POINTS" "long history: $(show_path "$file") (${lines} lines)"
    fi
  done
}

score_scripts() {
  local dir file points
  for dir in "${SCRIPT_DIRS[@]}"; do
    [[ -d $dir ]] || continue
    record scripts 1 "directory: $(show_path "$dir")"
    for file in "$dir"/*; do
      if [[ -f $file && -x $file ]]; then
        SCRIPT_COUNT=$((SCRIPT_COUNT + 1))
      fi
    done
  done

  points=$(( SCRIPT_COUNT < SCRIPT_POINT_CAP ? SCRIPT_COUNT : SCRIPT_POINT_CAP ))
  if (( points > 0 )); then
    record scripts "$points" "executables in script directories: $SCRIPT_COUNT (capped at $SCRIPT_POINT_CAP points)"
  fi
}

score_environment() {
  local var
  for var in "${ENV_VARS[@]}"; do
    if [[ -n ${!var:-} ]]; then
      ENV_SET_COUNT=$((ENV_SET_COUNT + 1))
      record environment 1 "environment: $var is set"
    fi
  done
  if [[ ${XDG_SESSION_TYPE:-} == wayland ]]; then
    IS_WAYLAND=1
    record environment 2 "environment: running Wayland"
  fi
}

check_achievements() {
  local env_list
  printf -v env_list '%s, ' "${ENV_VARS[@]}"
  env_list=${env_list%, }

  if (( CONFIG_FOUND == ${#CONFIG_FILES[@]} )); then
    unlock "Dotfile Hoarder" "Every tracked shell and tool config file is present."
  fi
  if (( LOCAL_FOUND >= 1 )); then
    unlock "Tailor Made" "Keeps at least one local override file."
  fi
  if (( HISTORY_LONG_COUNT >= 1 )); then
    unlock "Long Memory" "A history file has ${HISTORY_BONUS_LINES} or more lines."
  fi
  if (( SCRIPT_COUNT >= TOOLSMITH_MIN_SCRIPTS )); then
    unlock "Toolsmith" "Has ${TOOLSMITH_MIN_SCRIPTS} or more executables in the script directories."
  fi
  if [[ -f $HOME/README.md ]]; then
    unlock "Documentarian" "Has a README.md in the home directory."
  fi
  if [[ -f $HOME/LICENSE ]]; then
    unlock "Licensed to Hack" "Has a LICENSE file in the home directory."
  fi
  if (( IS_WAYLAND )); then
    unlock "Wayland Native" "Running a Wayland session."
  fi
  if (( ENV_SET_COUNT == ${#ENV_VARS[@]} )); then
    unlock "Fully Equipped" "All ${#ENV_VARS[@]} tracked environment variables are set (${env_list})."
  fi
}

# ---------------------------------------------------------------------------
# Output functions
# ---------------------------------------------------------------------------

print_report() {
  local i cat n bar

  if (( QUIET )); then
    printf 'Score: %d  Rank: %s\n' "$SCORE" "$(rank_for)"
    return
  fi

  echo "${BOLD}=== Shell Score Challenge v${VERSION} ===${RESET}"
  echo "Player: ${PLAYER}"
  echo

  echo "${BOLD}Event log:${RESET}"
  if (( ${#EVENT_POINTS[@]} == 0 )); then
    echo "  (nothing found)"
  fi
  for i in "${!EVENT_POINTS[@]}"; do
    printf '  %s+%-2d%s [%s] %s\n' "$GREEN" "${EVENT_POINTS[i]}" "$RESET" \
      "${EVENT_CATEGORIES[i]}" "${EVENT_REASONS[i]}"
  done
  echo

  echo "${BOLD}Breakdown by category:${RESET}"
  for cat in "${CATEGORIES[@]}"; do
    n=${CATEGORY_SCORES[$cat]}
    printf -v bar '%*s' "$n" ''
    bar=${bar// /#}
    printf '  %-12s %3d  %s%s%s\n' "$cat" "$n" "$CYAN" "$bar" "$RESET"
  done
  echo

  echo "${BOLD}Score:${RESET} ${SCORE}"
  echo "${BOLD}Rank:${RESET}  $(rank_for)"
  echo

  echo "${BOLD}Achievements:${RESET}"
  if (( ${#ACHIEVEMENT_NAMES[@]} == 0 )); then
    echo "  None yet. Keep exploring!"
  else
    for i in "${!ACHIEVEMENT_NAMES[@]}"; do
      printf '  * %s: %s\n' "${ACHIEVEMENT_NAMES[i]}" "${ACHIEVEMENT_DESCS[i]}"
    done
  fi
}

print_json() {
  local i cat sep

  printf '{\n'
  printf '  "player": "%s",\n' "$(json_escape "$PLAYER")"
  printf '  "score": %d,\n' "$SCORE"
  printf '  "rank": "%s",\n' "$(rank_for)"

  printf '  "categories": {'
  sep=""
  for cat in "${CATEGORIES[@]}"; do
    printf '%s"%s": %d' "$sep" "$cat" "${CATEGORY_SCORES[$cat]}"
    sep=", "
  done
  printf '},\n'

  printf '  "events": ['
  sep=""
  for i in "${!EVENT_POINTS[@]}"; do
    printf '%s\n    {"category": "%s", "points": %d, "reason": "%s"}' "$sep" \
      "${EVENT_CATEGORIES[i]}" "${EVENT_POINTS[i]}" "$(json_escape "${EVENT_REASONS[i]}")"
    sep=","
  done
  printf '\n  ],\n'

  printf '  "achievements": ['
  sep=""
  for i in "${!ACHIEVEMENT_NAMES[@]}"; do
    printf '%s\n    {"name": "%s", "description": "%s"}' "$sep" \
      "$(json_escape "${ACHIEVEMENT_NAMES[i]}")" "$(json_escape "${ACHIEVEMENT_DESCS[i]}")"
    sep=","
  done
  printf '\n  ]\n}\n'
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

usage_error() {
  echo "Unknown option: $1" >&2
  usage >&2
  exit 2
}

main() {
  while (( $# > 0 )); do
    case $1 in
      -h|--help)   usage; exit 0 ;;
      --version)   echo "shell-score ${VERSION}"; exit 0 ;;
      -q|--quiet)  QUIET=1 ;;
      --json)      JSON=1 ;;
      --no-color)  USE_COLOR=0 ;;
      *)           usage_error "$1" ;;
    esac
    shift
  done

  if [[ -n ${NO_COLOR:-} ]]; then
    USE_COLOR=0
  fi
  setup_colour

  PLAYER=${USER:-$(id -un)}

  score_files config 1 "config" "${CONFIG_FILES[@]}"
  CONFIG_FOUND=$FOUND

  score_files local 2 "local override" "${LOCAL_FILES[@]}"
  LOCAL_FOUND=$FOUND

  score_history

  score_files misc 1 "misc" "${MISC_FILES[@]}"

  score_scripts
  score_environment
  check_achievements

  if (( JSON )); then
    print_json
  else
    print_report
  fi
}

main "$@"
