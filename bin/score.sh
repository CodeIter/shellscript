#!/usr/bin/env bash
#
# Shell Score Challenge v3
# Scans dotfiles, local overrides, shell history, tool directories, personal
# scripts, installed tools and the environment. It also reads the CONTENT of
# your .bashrc, .zshrc and config.fish, then awards points, a rank and
# achievements.
#
# Requires Bash 4.4+ (namerefs, associative arrays, empty-array expansion
# under set -u).
#
# ---------------------------------------------------------------------------
# CONFIGURATION
# ---------------------------------------------------------------------------
# Every point value, cap, threshold, file list, rank and content rule below is
# a global variable named SS_*. Override them, in increasing priority, by:
#
#   1. Editing the defaults in this file.
#   2. Exporting a scalar before running:   SS_POINTS_CONFIG=3 ./score.sh
#   3. A settings file (sourced as shell code, so only use files you trust).
#      Default: ${XDG_CONFIG_HOME:-~/.config}/shell-score/config.sh
#      or pass --config FILE. Generate a starting point with --dump-config.
#      Example settings file:
#
#        SS_POINTS_LOCAL=5
#        SS_DOTFILES+=("$HOME/.config/zellij/config.kdl")
#        SS_RANKS+=("300@@Shell Singularity")
#        SS_CATEGORY_CAPS[content]=60
#        SS_RULES_BASH+=('docker aliases@@alias[[:space:]]+d[a-z]*=@@1@@3')
#
# List entry formats ("@@" is the field separator):
#   file/dir lists   "PATH"  or  "PATH@@POINTS"  (per-entry point override)
#   SS_RANKS         "MIN_SCORE@@NAME"
#   SS_*_TIERS       "MIN:POINTS"  (highest tier reached wins)
#   SS_ENV_VARS      "NAME"  or  "NAME@@POINTS"
#   SS_ENV_VALUE_RULES  "NAME@@REGEX@@POINTS@@LABEL"
#   SS_TOOLS         "tool" or "tool|alternative" (found if any is in PATH)
#   SS_RULES_*       "LABEL@@ERE@@POINTS_PER_MATCHING_LINE@@MAX_LINES_COUNTED"
#   SS_RC_FILES      "SHELL@@FILE@@RULES_ARRAY_NAME"  (bash, zsh or fish)
#
# Path tokens: file, directory and script-directory entries may use {HOME},
# {SS_BARE_DIR}, {SS_DOTFILES_REPO_NAME} or {XDG_<NAME>_DIR}, for example
# '{XDG_PROJECTS_DIR}/shellscript.git/bin'. An entry whose token cannot be
# resolved is skipped. Script directories also accept * globs, e.g.
# SS_SCRIPT_DIRS+=('{XDG_PROJECTS_DIR}/*.git/bin').
#
# git-bares (git-bares.sh) support: bare repositories are read from
# SS_BARE_DIR (default: $BARE_DIR or ~/.local/share/gitbares), the one called
# SS_DOTFILES_REPO_NAME (default "dotfiles") is treated as your dotfiles repo,
# and each repo's worktree.env is parsed (never sourced).
#
# Content rules labelled "aliases", "functions", "plugin manager" and
# "custom prompt" also feed the achievements, so keep those labels.

set -euo pipefail
shopt -s nullglob

readonly VERSION="3.1.0"

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
  echo "score.sh requires Bash 4.4 or newer (found ${BASH_VERSION})." >&2
  exit 1
fi
: "${HOME:?HOME must be set}"
# A leftover git-bares shell session must not redirect our git calls.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

XDG_CONFIG=${XDG_CONFIG_HOME:-$HOME/.config}
XDG_DATA=${XDG_DATA_HOME:-$HOME/.local/share}

# ---------------------------------------------------------------------------
# Scoring: points and caps (all non-negative integers)
# ---------------------------------------------------------------------------

: "${SS_REQUIRE_NONEMPTY:=1}"       # 1 = empty files/history do not count
: "${SS_COLOR:=1}"
: "${SS_BAR_MAX:=40}"               # max width of category bars

: "${SS_POINTS_CONFIG:=1}"          # per tracked config file
: "${SS_POINTS_LOCAL:=2}"           # per local override file
: "${SS_POINTS_HISTORY:=1}"         # per history file
: "${SS_POINTS_MISC:=1}"            # per misc project file
: "${SS_POINTS_DIR:=1}"             # default per tracked directory
: "${SS_POINTS_SCRIPT_DIR:=1}"      # per existing script directory
: "${SS_POINTS_SCRIPT:=1}"          # per executable in script dirs
: "${SS_SCRIPT_POINT_CAP:=10}"
: "${SS_POINTS_STRICT_SCRIPT:=1}"   # per script using set -e/-u/pipefail
: "${SS_STRICT_SCRIPT_CAP:=5}"
: "${SS_POINTS_ENV:=1}"             # default per set environment variable
: "${SS_POINTS_TOOL:=1}"            # per installed tool
: "${SS_TOOL_POINT_CAP:=15}"
: "${SS_POINTS_SYMLINK:=1}"         # per symlinked dotfile (dotfile manager)
: "${SS_SYMLINK_POINT_CAP:=5}"
: "${SS_POINTS_DOTFILE_REPO:=5}"    # a dotfiles repo / manager was found
: "${SS_POINTS_SYNTAX_OK:=1}"       # rc file passes `SHELL -n`
: "${SS_SYNTAX_CHECK:=1}"           # 0 disables running bash/zsh/fish -n
: "${SS_POINTS_COMMENTED:=1}"       # rc file is documented with comments
: "${SS_COMMENT_MIN_LINES:=10}"
: "${SS_POINTS_PATH_ENTRIES:=1}"    # PATH has many entries
: "${SS_PATH_MIN_ENTRIES:=8}"
: "${SS_POINTS_PATH_UNIQUE:=1}"     # PATH has no duplicate entries
: "${SS_POINTS_ACHIEVEMENT:=0}"     # bonus points per unlocked achievement

# git-bares bare repositories (text settings)
: "${SS_BARE_DIR:=${BARE_DIR:-$XDG_DATA/gitbares}}"   # same default as git-bares.sh
: "${SS_DOTFILES_REPO_NAME:=dotfiles}"                # <SS_BARE_DIR>/<name>.git
: "${SS_USER_DIRS_FILE:=$XDG_CONFIG/user-dirs.dirs}"
# Scalars listed here are text, everything else named SS_* must be an integer.
SS_TEXT_VARS=(SS_SETTINGS_FILE SS_PLAYER SS_BARE_DIR SS_DOTFILES_REPO_NAME SS_USER_DIRS_FILE)

# git-bares bare repositories (points)
: "${SS_POINTS_BARE_REPO:=2}"           # per bare repo in SS_BARE_DIR (not dotfiles)
: "${SS_BARE_REPO_POINT_CAP:=10}"       # cap for all those repos together
: "${SS_POINTS_BARE_WORKTREE:=1}"       # repo has a worktree.env
: "${SS_POINTS_BARE_REMOTE:=1}"         # repo has a remote configured
: "${SS_POINTS_BARE_COMMITS:=1}"        # repo has at least one commit
: "${SS_POINTS_BARE_UNTRACKED_OFF:=1}"  # dotfiles repo hides untracked files
: "${SS_POINTS_TRACKED_DOTFILE:=1}"     # per tracked file from SS_DOTFILES
: "${SS_TRACKED_DOTFILE_CAP:=10}"
: "${SS_POINTS_GIT_LOCAL_WIRED:=1}"     # git config.local actually included
: "${SS_POINTS_VERSIONED_SCRIPTS:=2}"   # script dir lives inside a git repo

# XDG user directories
: "${SS_POINTS_USER_DIRS_FILE:=2}"      # user-dirs.dirs exists
: "${SS_POINTS_XDG_DIR:=1}"             # per XDG_*_DIR that exists (file or env)
: "${SS_POINTS_XDG_FALLBACK:=1}"        # per spec-default dir that exists, var unset

# Tiered bonuses, "MIN:POINTS": the highest tier reached is awarded.
SS_HISTORY_TIERS=("100:2" "1000:3" "5000:5")     # by history lines per file
SS_RC_SIZE_TIERS=("30:1" "100:2" "300:3")        # by non-comment rc lines
SS_REPO_COMMIT_TIERS=("1:1" "25:2" "100:3" "500:5")  # dotfiles repo commits
SS_REPO_TRACKED_TIERS=("10:1" "50:2" "200:3")        # files tracked in dotfiles repo
SS_TEMPLATES_TIERS=("1:1" "5:2" "10:3")              # files in the Templates dir

# Optional per-category ceilings (0/unset = unlimited), e.g. SS_CATEGORY_CAPS[content]=60
declare -A SS_CATEGORY_CAPS=()

# ---------------------------------------------------------------------------
# Scoring: ranks (any order; highest MIN not above the score wins)
# ---------------------------------------------------------------------------

SS_RANKS=(
  "0@@Novice"
  "10@@Newcomer"
  "20@@Apprentice"
  "35@@Journeyman"
  "50@@Adept"
  "70@@Shell Wizard"
  "90@@Sorcerer"
  "115@@Archmage"
  "145@@Grand Master"
  "180@@Terminal Legend"
  "230@@Shell Deity"
)

# ---------------------------------------------------------------------------
# Achievement thresholds
# ---------------------------------------------------------------------------

: "${SS_ACH_HOARDER_FILES:=15}"       # Dotfile Hoarder: config files present
: "${SS_ACH_LOCAL_HERO:=3}"           # Local Hero: local override files
: "${SS_ACH_LONG_HISTORY:=100}"       # Long Memory: lines in one history file
: "${SS_ACH_EPIC_HISTORY:=5000}"      # Elephant Memory
: "${SS_ACH_TOOLSMITH:=5}"            # executables in script dirs
: "${SS_ACH_MASTER_CRAFTSMAN:=15}"
: "${SS_ACH_STRICT_SCRIPTS:=3}"       # Strict Scripter
: "${SS_ACH_ENV_VARS:=12}"            # Fully Equipped: tracked vars set
: "${SS_ACH_XDG_VARS:=3}"             # XDG Citizen
: "${SS_ACH_ALIASES:=20}"             # Alias Addict
: "${SS_ACH_FUNCTIONS:=10}"           # Function Junkie
: "${SS_ACH_SYMLINKS:=3}"             # Symlink Sorcerer
: "${SS_ACH_TOOLCHAIN:=8}"            # Modern Toolchain
: "${SS_ACH_EXPLORER_DIRS:=10}"       # Explorer
: "${SS_ACH_BIG_RC_LINES:=300}"       # Heavyweight
: "${SS_ACH_CENTURION_SCORE:=100}"
: "${SS_ACH_OVERACHIEVER:=20}"        # unlocked achievements needed
: "${SS_ACH_BARE_REPOS:=3}"           # Repo Keeper: bare repos besides dotfiles
: "${SS_ACH_XDG_USER_DIRS:=6}"        # User Dirs Curator: existing XDG_*_DIR dirs
: "${SS_ACH_TEMPLATES:=3}"            # Template Author: files in Templates

# ---------------------------------------------------------------------------
# Files, directories, variables and tools to inspect
# ---------------------------------------------------------------------------

# Shell, editor, terminal and tool configuration files (SS_POINTS_CONFIG each)
SS_DOTFILES=(
  "$HOME/.profile" "$HOME/.bash_profile" "$HOME/.bashrc" "$HOME/.bash_logout"
  "$HOME/.bash_aliases" "$HOME/.aliases" "$HOME/.functions" "$HOME/.exports"
  "$HOME/.inputrc"
  "$HOME/.zshrc" "$HOME/.zshenv" "$HOME/.zprofile" "$HOME/.zlogin" "$HOME/.zlogout"
  "$HOME/.p10k.zsh"
  "$XDG_CONFIG/fish/config.fish" "$XDG_CONFIG/fish/fish_variables"
  "$HOME/.gitconfig" "$XDG_CONFIG/git/config" "$HOME/.gitattributes"
  "$XDG_CONFIG/git/ignore"
  "$HOME/.vimrc" "$XDG_CONFIG/nvim/init.lua" "$XDG_CONFIG/nvim/init.vim"
  "$HOME/.emacs" "$HOME/.emacs.d/init.el" "$XDG_CONFIG/helix/config.toml"
  "$HOME/.tmux.conf" "$XDG_CONFIG/tmux/tmux.conf" "$HOME/.screenrc"
  "$HOME/.Xresources" "$HOME/.xinitrc" "$HOME/.xprofile"
  "$XDG_CONFIG/starship.toml"
  "$XDG_CONFIG/alacritty/alacritty.toml" "$XDG_CONFIG/alacritty/alacritty.yml"
  "$XDG_CONFIG/kitty/kitty.conf" "$XDG_CONFIG/wezterm/wezterm.lua"
  "$XDG_CONFIG/ghostty/config"
  "$XDG_CONFIG/i3/config" "$XDG_CONFIG/sway/config"
  "$XDG_CONFIG/hypr/hyprland.conf" "$XDG_CONFIG/waybar/config"
  "$XDG_CONFIG/htop/htoprc" "$XDG_CONFIG/bat/config" "$HOME/.ripgreprc"
  "$HOME/.editorconfig" "$HOME/.curlrc" "$HOME/.wgetrc" "$HOME/.npmrc"
  "$HOME/.ssh/config"
  "$XDG_CONFIG/user-dirs.dirs" "$XDG_CONFIG/user-dirs.locale"
)

# Local overrides show personal tailoring (SS_POINTS_LOCAL each)
SS_LOCAL_FILES=(
  "$HOME/.bashrc.local" "$HOME/.bash_profile.local" "$HOME/.profile.local"
  "$HOME/.zshrc.local" "$HOME/.zshenv.local"
  "$XDG_CONFIG/fish/local.fish"
  "$HOME/.gitconfig.local" "$XDG_CONFIG/git/config.local"
  "$HOME/.vimrc.local" "$HOME/.tmux.conf.local"
  "$HOME/.aliases.local" "$HOME/.localrc"
)

# Shell and tool history (SS_POINTS_HISTORY each, plus SS_HISTORY_TIERS)
SS_HISTORY_FILES=(
  "$HOME/.bash_history" "$HOME/.zsh_history"
  "$XDG_DATA/fish/fish_history"
  "$HOME/.node_repl_history" "$HOME/.python_history"
  "$HOME/.psql_history" "$HOME/.mysql_history" "$HOME/.sqlite_history"
  "$HOME/.lesshst" "$HOME/.viminfo"
)

# Miscellaneous project files (SS_POINTS_MISC each)
SS_MISC_FILES=(
  "$HOME/.gitignore" "$HOME/.gitignore_global" "$HOME/LICENSE" "$HOME/README.md"
  "$HOME/.shellcheckrc" "$HOME/.hushlogin" "$HOME/.tool-versions"
  "$HOME/.nvmrc"
)

# Directories (default SS_POINTS_DIR, override per entry with PATH@@POINTS)
SS_DIRS=(
  "$HOME/.oh-my-zsh@@2" "$HOME/.oh-my-bash@@2" "$HOME/.bash_it@@2"
  "$XDG_DATA/zinit@@2" "$HOME/.zinit@@2" "$HOME/.zim@@2" "$HOME/.antidote@@2"
  "$XDG_CONFIG/fish/functions" "$XDG_CONFIG/fish/conf.d"
  "$XDG_CONFIG/fish/completions" "$XDG_DATA/omf" "$XDG_CONFIG/omf"
  "$HOME/.zsh" "$XDG_CONFIG/zsh"
  "$XDG_CONFIG/nvim" "$HOME/.vim" "$HOME/.emacs.d" "$HOME/.tmux/plugins"
  "$XDG_CONFIG" "$XDG_DATA" "$HOME/.cache"
  "$HOME/.nvm" "$HOME/.cargo" "$HOME/.rustup" "$HOME/.pyenv" "$HOME/.rbenv"
  "$HOME/.asdf" "$XDG_DATA/mise" "$HOME/.sdkman" "$HOME/.fzf" "$HOME/go"
  "$HOME/.ssh" "$HOME/.gnupg" "$HOME/.password-store"
  "$HOME/.dotfiles" "$HOME/dotfiles"
  '{SS_BARE_DIR}@@2'
  "$HOME/src" "$HOME/projects" "$HOME/code" "$HOME/dev" "$HOME/workspace"
)

# Dotfile repositories / managers, first valid one wins (SS_POINTS_DOTFILE_REPO).
# Bare repos (git-bares) and normal clones with a .git directory both work.
SS_DOTFILE_REPOS=(
  '{SS_BARE_DIR}/{SS_DOTFILES_REPO_NAME}.git'
  "$HOME/.dotfiles" "$HOME/dotfiles" "$HOME/.cfg" "$XDG_CONFIG/dotfiles"
  "$XDG_DATA/chezmoi" "$XDG_DATA/yadm/repo.git"
)

# Personal script directories
SS_SCRIPT_DIRS=(
  "$HOME/.local/bin" "$HOME/bin" "$HOME/.bin" "$HOME/scripts"
  '{XDG_PROJECTS_DIR}/shellscript.git/bin'
)

# Git "main@@local" config pairs: the local file counts as wired when the main
# file includes it (SS_POINTS_GIT_LOCAL_WIRED)
SS_GIT_LOCAL_PAIRS=(
  "$HOME/.gitconfig@@$HOME/.gitconfig.local"
  "$XDG_CONFIG/git/config@@$XDG_CONFIG/git/config.local"
)

# XDG user directories: "NAME@@SPEC_DEFAULT_PATH@@EXTRA_POINTS". Definitions in
# user-dirs.dirs and XDG_<NAME>_DIR environment variables (env wins) are found
# automatically, even for names not listed here; this list adds the fallback
# path used when no definition exists and per-directory bonus points.
SS_XDG_DIRS=(
  "DESKTOP@@$HOME/Desktop@@0"   "DOWNLOAD@@$HOME/Downloads@@0"
  "TEMPLATES@@$HOME/Templates@@1" "PUBLICSHARE@@$HOME/Public@@0"
  "DOCUMENTS@@$HOME/Documents@@0" "MUSIC@@$HOME/Music@@0"
  "PICTURES@@$HOME/Pictures@@0"   "VIDEOS@@$HOME/Videos@@0"
  "PROJECTS@@$HOME/Projects@@1"
)
# XDG_<NAME>_DIR names to ignore (XDG_RUNTIME_DIR is not a user directory)
SS_XDG_DIR_IGNORE=(RUNTIME)

# Environment variables that are set (default SS_POINTS_ENV each)
SS_ENV_VARS=(
  "EDITOR" "VISUAL" "PAGER" "MANPAGER" "BROWSER" "TERMINAL" "LESS"
  "NVM_DIR" "GOPATH" "CARGO_HOME" "RUSTUP_HOME" "PYENV_ROOT" "JAVA_HOME"
  "XDG_SESSION_TYPE" "XDG_CONFIG_HOME" "XDG_DATA_HOME" "XDG_CACHE_HOME"
  "XDG_STATE_HOME"
  "GPG_TTY" "SSH_AUTH_SOCK" "DOTFILES"
  "FZF_DEFAULT_OPTS" "BAT_THEME" "RIPGREP_CONFIG_PATH" "STARSHIP_CONFIG"
)

# Value-based bonuses: "NAME@@REGEX@@POINTS@@LABEL"
SS_ENV_VALUE_RULES=(
  'XDG_SESSION_TYPE@@^wayland$@@2@@running a Wayland session'
  'EDITOR@@(^|/)(n?vim|emacs|hx|helix|kak|micro)$@@1@@power-user $EDITOR'
  'VISUAL@@(^|/)(n?vim|emacs|hx|helix|kak|micro|code)$@@1@@power-user $VISUAL'
  'LANG@@[Uu][Tt][Ff]-?8@@1@@UTF-8 locale'
  'COLORTERM@@truecolor|24bit@@1@@true-colour terminal'
  'TERM@@256color|direct|kitty|alacritty|wezterm@@1@@colour-capable $TERM'
)

# Installed tools in PATH (SS_POINTS_TOOL each, capped by SS_TOOL_POINT_CAP)
SS_TOOLS=(
  git fzf rg "fd|fdfind" "bat|batcat" eza zoxide starship tmux "nvim|vim"
  direnv jq delta lazygit btop shellcheck shfmt gh just curl
)

# ---------------------------------------------------------------------------
# Content analysis of rc files
# ---------------------------------------------------------------------------
# Comment and blank lines are ignored. Each rule scores POINTS for every
# matching line, up to MAX lines.

SS_RC_FILES=(
  "bash@@$HOME/.bashrc@@SS_RULES_BASH"
  "zsh@@${ZDOTDIR:-$HOME}/.zshrc@@SS_RULES_ZSH"
  "fish@@$XDG_CONFIG/fish/config.fish@@SS_RULES_FISH"
  "git@@$HOME/.gitconfig@@SS_RULES_GIT"
  "git@@$HOME/.gitconfig.local@@SS_RULES_GIT"
  "git@@$XDG_CONFIG/git/config@@SS_RULES_GIT"
  "git@@$XDG_CONFIG/git/config.local@@SS_RULES_GIT"
)

SS_RULES_BASH=(
  'aliases@@^[[:space:]]*alias[[:space:]]+[^=[:space:]]+=@@1@@15'
  'functions@@^[[:space:]]*(function[[:space:]]+[A-Za-z_][^[:space:](]*|[A-Za-z_][A-Za-z0-9_:.-]*[[:space:]]*\(\))@@1@@10'
  'exports@@^[[:space:]]*export[[:space:]]+[A-Za-z_]@@1@@10'
  'PATH customisation@@(^|[^A-Za-z_])PATH=@@2@@1'
  'custom prompt@@^[[:space:]]*(export[[:space:]]+)?PS1=@@3@@1'
  'shopt options@@^[[:space:]]*shopt[[:space:]]+-s@@1@@5'
  'set options@@^[[:space:]]*set[[:space:]]+[-+][A-Za-z]|^[[:space:]]*set[[:space:]]+-o@@1@@3'
  'history tuning@@^[[:space:]]*(export[[:space:]]+)?(HISTSIZE|HISTFILESIZE|HISTCONTROL|HISTTIMEFORMAT|HISTIGNORE)=@@1@@4'
  'completion@@bash_completion|(^|[[:space:]])complete[[:space:]]+-[A-Za-z]@@2@@3'
  'key bindings@@^[[:space:]]*bind[[:space:]]@@1@@3'
  'sources other files@@^[[:space:]]*(source|\.)[[:space:]]+[^[:space:]]@@1@@5'
  'availability checks@@(command[[:space:]]+-v|type[[:space:]]+-[Pp]|hash[[:space:]]+[A-Za-z])@@1@@4'
  'tool integrations@@(starship|zoxide|direnv|atuin|mise|asdf|pyenv|rbenv|fzf|nvm|rustup|conda|thefuck)@@1@@6'
  'plugin manager@@(oh-my-bash|bash-it|ble\.sh|blesh)@@3@@1'
  'colour setup@@(LS_COLORS|dircolors|GREP_COLORS|--color)@@1@@3'
  'interactive guard@@(case[[:space:]]+\$-|-z[[:space:]]+"?\$PS1|\$-[[:space:]]*(==|=~))@@1@@1'
)

SS_RULES_ZSH=(
  'aliases@@^[[:space:]]*alias[[:space:]]+(-[gs][[:space:]]+)?[^=[:space:]]+=@@1@@15'
  'functions@@^[[:space:]]*(function[[:space:]]+[A-Za-z_][^[:space:](]*|[A-Za-z_][A-Za-z0-9_:.-]*[[:space:]]*\(\))@@1@@10'
  'exports@@^[[:space:]]*(export|typeset[[:space:]]+-x)[[:space:]]+[A-Za-z_]@@1@@10'
  'PATH customisation@@(^|[^A-Za-z_])(PATH=|path=|path\+=|typeset[[:space:]]+-U[[:space:]]+path)@@2@@1'
  'fpath customisation@@(^|[^A-Za-z_])fpath(=|\+=|\()@@1@@1'
  'custom prompt@@^[[:space:]]*(export[[:space:]]+)?(PROMPT|PS1|RPROMPT|RPS1)=|prompt[[:space:]]+[a-z0-9_]+@@3@@1'
  'theme@@ZSH_THEME=|powerlevel10k|starship[[:space:]]+init@@2@@1'
  'setopt options@@^[[:space:]]*(setopt|unsetopt)[[:space:]]@@1@@10'
  'history tuning@@^[[:space:]]*(export[[:space:]]+)?(HISTSIZE|SAVEHIST|HISTFILE)=@@1@@3'
  'completion@@compinit@@2@@1'
  'zstyle config@@^[[:space:]]*zstyle[[:space:]]@@1@@5'
  'key bindings@@^[[:space:]]*bindkey[[:space:]]@@1@@5'
  'zle/autoload@@zle[[:space:]]+-N|autoload[[:space:]]+-U|zmodload@@1@@3'
  'plugin manager@@(oh-my-zsh|zinit|antidote|antigen|zplug|sheldon|zgenom|znap|\.zim)@@3@@1'
  'plugin list@@^[[:space:]]*plugins=\(@@2@@1'
  'sources other files@@^[[:space:]]*(source|\.)[[:space:]]+[^[:space:]]@@1@@5'
  'availability checks@@(command[[:space:]]+-v|whence[[:space:]]+-p|\(\$\+commands)@@1@@4'
  'tool integrations@@(starship|zoxide|direnv|atuin|mise|asdf|pyenv|rbenv|fzf|nvm|rustup|conda|thefuck)@@1@@6'
  'colour setup@@(LS_COLORS|dircolors|GREP_COLORS|--color)@@1@@3'
)

SS_RULES_FISH=(
  'aliases@@^[[:space:]]*(alias|abbr)[[:space:]]@@1@@15'
  'functions@@^[[:space:]]*function[[:space:]]+[^[:space:]]+@@1@@10'
  'exports@@^[[:space:]]*set[[:space:]]+-[A-Za-z]*x@@1@@10'
  'PATH customisation@@fish_add_path|set[[:space:]]+(-[A-Za-z]+[[:space:]]+)*PATH@@2@@1'
  'custom prompt@@function[[:space:]]+fish_(prompt|right_prompt|mode_prompt|greeting)|starship[[:space:]]+init|tide@@3@@1'
  'interactive guard@@status[[:space:]]+(--)?is-interactive@@1@@1'
  'key bindings@@^[[:space:]]*(bind|fish_vi_key_bindings|fish_default_key_bindings|fish_hybrid_key_bindings)@@1@@4'
  'completion@@^[[:space:]]*complete[[:space:]]+-@@1@@5'
  'event handlers@@--on-(event|variable|signal|job-exit)@@2@@2'
  'plugin manager@@(fisher|oh-my-fish|\bomf\b|fundle)@@3@@1'
  'sources other files@@^[[:space:]]*source[[:space:]]@@1@@5'
  'availability checks@@(type|command)[[:space:]]+-[a-z]*q|command[[:space:]]+-v@@1@@4'
  'tool integrations@@(starship|zoxide|direnv|atuin|mise|asdf|pyenv|rbenv|fzf|nvm|rustup|conda|thefuck)@@1@@6'
  'colour setup@@set[[:space:]]+-[A-Za-z]+[[:space:]]+fish_(color|pager_color)@@1@@5'
)

# Git config files (also used for the *.local variants)
SS_RULES_GIT=(
  'user identity@@^[[:space:]]*(name|email)[[:space:]]*=@@1@@2'
  'commit signing@@(signingkey|gpgsign|gpg\.format)@@2@@1'
  'alias section@@^[[:space:]]*\[alias\]@@2@@1'
  'includes@@^[[:space:]]*\[(include|includeIf[^]]*)\]@@2@@2'
  'core tuning@@^[[:space:]]*(editor|pager|excludesfile|autocrlf|fsmonitor)[[:space:]]*=@@1@@3'
  'workflow defaults@@^[[:space:]]*(defaultBranch|autoStash|autostash|autoSetupRemote|autosetupremote|rebase|conflictStyle|rerere)[[:space:]]*=@@1@@4'
  'diff/merge tools@@(difftool|mergetool|\[diff|\[merge|delta|diff-so-fancy)@@1@@3'
  'url rewrites@@^[[:space:]]*\[url[[:space:]]@@1@@3'
  'credential helper@@^[[:space:]]*(helper[[:space:]]*=|\[credential)@@1@@2'
)

# ---------------------------------------------------------------------------
# Internal state (not meant for configuration)
# ---------------------------------------------------------------------------

readonly -a CATEGORIES=(config local history misc dirs dotfiles repos xdg scripts environment tools content bonus)

declare -A SS_KNOWN_SET=()
mapfile -t SS_KNOWN_VARS < <(compgen -v SS_ | grep -vx 'SS_KNOWN_VARS\|SS_KNOWN_SET' | sort)

SCORE=0
PLAYER=""
QUIET=0; JSON=0; SHOW_ALL=0; DUMP=0; CLI_NO_COLOR=0
FOUND=0
CONFIG_FOUND=0; LOCAL_FOUND=0; DIR_FOUND=0
HISTORY_FILES_FOUND=0; MAX_HISTORY_LINES=0
SCRIPT_COUNT=0; STRICT_SCRIPTS=0
ENV_SET_COUNT=0; XDG_COUNT=0; IS_WAYLAND=0; PATH_TIDY=0
TOOL_COUNT=0; SYMLINKS=0; DOTFILE_REPO=0
ALIAS_TOTAL=0; FUNCTION_TOTAL=0; PLUGIN_COUNT=0; PROMPT_COUNT=0
RC_ANALYZED=0; SYNTAX_OK_COUNT=0; COMMENTED_COUNT=0; MAX_RC_LINES=0
TIER_PTS=0; TIER_MIN=0
RANK_NAME=""; RANK_MIN=0; NEXT_NAME=""; NEXT_MIN=0
SETTINGS_FILE=""; SETTINGS_EXPLICIT=0
HAVE_GIT=0
DOTFILE_REPO_PATH=""; DOTFILE_REPO_BARE=0; DOTFILES_IN_HOME=0; DOTFILES_REMOTE=0
TRACKED_DOTFILES=0; BARE_REPO_COUNT=0; GITBARES_MANAGED=0; GIT_LOCAL_WIRED=0
XDG_DIRS_FOUND=0; PROJECTS_DIR_OK=0; TEMPLATE_FILES=0; VERSIONED_SCRIPT_DIRS=0
XDG_RESOLVED=""; XDG_RESOLVED_SRC=""; WT_RESULT=""; VERSIONED_BY=""
RI_COMMITS=0; RI_REMOTE=0; RI_HIDE_UNTRACKED=0; RI_HAS_ENV=0; RI_WT=""

declare -A CATEGORY_RAW=() CATEGORY_SCORES=() RC_SEEN=()
declare -A XDG_DIR_MAP=() XDG_DIR_SRC=() XDG_DEFAULT_MAP=() XDG_EXTRA=() XDG_EXIST=()
declare -A BARE_WORKTREES=()
for _cat in "${CATEGORIES[@]}"; do
  CATEGORY_RAW[$_cat]=0
  CATEGORY_SCORES[$_cat]=0
done
unset _cat

EVENT_CATEGORIES=(); EVENT_POINTS=(); EVENT_REASONS=()
ACH_NAMES=(); ACH_DESCS=(); ACH_STATUS=()

BOLD=""; DIM=""; GREEN=""; CYAN=""; YELLOW=""; RESET=""

# ---------------------------------------------------------------------------
# Utility functions
# ---------------------------------------------------------------------------

die() {
  echo "shell-score: $*" >&2
  exit 2
}

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Scores your shell setup and reports a breakdown, rank and achievements.

  -q, --quiet        Print only the score and rank.
      --json         Emit the full report as JSON.
  -a, --all          Also list locked achievements.
      --config FILE  Load SS_* settings from FILE (shell syntax).
      --dump-config  Print every SS_* setting as a settings file and exit.
      --no-color     Disable coloured output (NO_COLOR is also honoured).
      --version      Show the version and exit.
  -h, --help         Show this help.

Settings are read from \${XDG_CONFIG_HOME:-~/.config}/shell-score/config.sh
when it exists. See the header of this script for all options.
EOF
}

setup_colour() {
  if (( SS_COLOR && ! CLI_NO_COLOR )) && [[ -z ${NO_COLOR:-} && -t 1 ]]; then
    BOLD=$'\e[1m'; DIM=$'\e[2m'; GREEN=$'\e[32m'
    CYAN=$'\e[36m'; YELLOW=$'\e[33m'; RESET=$'\e[0m'
  fi
}

# Pretty path: replace $HOME with ~ for display
show_path() {
  printf '%s' "${1/#"$HOME"/"~"}"
}

json_escape() {
  local s=$1
  s=${s//\\/'\\'}
  s=${s//\"/'\"'}
  s=${s//$'\n'/'\n'}
  s=${s//$'\r'/'\r'}
  s=${s//$'\t'/'\t'}
  printf '%s' "$s"
}

# Record a scoring event (raw totals; category caps are applied in finalize)
record() {
  local category=$1 points=$2 reason=$3
  [[ -v CATEGORY_RAW[$category] ]] || die "unknown category '$category'"
  CATEGORY_RAW[$category]=$((CATEGORY_RAW[$category] + points))
  EVENT_CATEGORIES+=("$category")
  EVENT_POINTS+=("$points")
  EVENT_REASONS+=("$reason")
}

# Apply per-category caps and compute the total score
finalize() {
  local cat n cap
  SCORE=0
  for cat in "${CATEGORIES[@]}"; do
    n=${CATEGORY_RAW[$cat]}
    cap=${SS_CATEGORY_CAPS[$cat]:-0}
    if (( cap > 0 && n > cap )); then n=$cap; fi
    CATEGORY_SCORES[$cat]=$n
    SCORE=$((SCORE + n))
  done
}

# tier_points VALUE ARRAY_NAME -> sets TIER_PTS / TIER_MIN (highest tier reached)
tier_points() {
  local value=$1 t min pts
  local -n _tiers=$2
  TIER_PTS=0; TIER_MIN=0
  for t in "${_tiers[@]}"; do
    min=${t%%:*}; pts=${t#*:}
    if (( value >= min && min >= TIER_MIN )); then
      TIER_PTS=$pts; TIER_MIN=$min
    fi
  done
}

# resolve_rank -> sets RANK_NAME/RANK_MIN and NEXT_NAME/NEXT_MIN
resolve_rank() {
  local entry min name
  RANK_NAME="Unranked"; RANK_MIN=-1; NEXT_NAME=""; NEXT_MIN=-1
  for entry in "${SS_RANKS[@]}"; do
    min=${entry%%@@*}; name=${entry#*@@}
    if (( min <= SCORE && min > RANK_MIN )); then
      RANK_MIN=$min; RANK_NAME=$name
    fi
  done
  for entry in "${SS_RANKS[@]}"; do
    min=${entry%%@@*}; name=${entry#*@@}
    if (( min > SCORE && (NEXT_MIN < 0 || min < NEXT_MIN) )); then
      NEXT_MIN=$min; NEXT_NAME=$name
    fi
  done
}

path_exists() {
  case $1 in
    f) if (( SS_REQUIRE_NONEMPTY )); then [[ -f $2 && -s $2 ]]; else [[ -f $2 ]]; fi ;;
    d) [[ -d $2 ]] ;;
    *) return 1 ;;
  esac
}

# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

parse_args() {
  while (( $# > 0 )); do
    case $1 in
      -h|--help)    usage; exit 0 ;;
      --version)    echo "shell-score ${VERSION}"; exit 0 ;;
      -q|--quiet)   QUIET=1 ;;
      --json)       JSON=1 ;;
      -a|--all)     SHOW_ALL=1 ;;
      --no-color)   CLI_NO_COLOR=1 ;;
      --dump-config) DUMP=1 ;;
      --config)
        (( $# >= 2 )) || die "--config needs a file"
        SETTINGS_FILE=$2; SETTINGS_EXPLICIT=1; shift ;;
      --config=*)   SETTINGS_FILE=${1#*=}; SETTINGS_EXPLICIT=1 ;;
      *)            echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
  done
  if [[ -z $SETTINGS_FILE ]]; then
    SETTINGS_FILE="$XDG_CONFIG/shell-score/config.sh"
  fi
}

validate_settings() {
  local v decl flags k
  for v in "${SS_KNOWN_VARS[@]}"; do
    [[ " ${SS_TEXT_VARS[*]} " == *" $v "* ]] && continue
    [[ -v $v ]] || continue
    decl=$(declare -p "$v"); flags=${decl#declare }; flags=${flags%% *}
    [[ $flags == *[aA]* ]] && continue
    [[ ${!v} =~ ^[0-9]+$ ]] || die "$v must be a non-negative integer (got '${!v}')"
  done
  for k in "${!SS_CATEGORY_CAPS[@]}"; do
    [[ ${SS_CATEGORY_CAPS[$k]} =~ ^[0-9]+$ ]] || die "SS_CATEGORY_CAPS[$k] must be a non-negative integer"
  done
}

dump_config() {
  echo "# shell-score settings (generated by $(basename "$0") ${VERSION})"
  echo "# Edit values or delete lines you do not want to change."
  declare -p "${SS_KNOWN_VARS[@]}" SS_CATEGORY_CAPS 2>/dev/null | sort -u
}

# ---------------------------------------------------------------------------
# Scoring functions
# ---------------------------------------------------------------------------

# score_paths TYPE(f|d) CATEGORY DEFAULT_POINTS LABEL ARRAY_NAME
# Records one event per existing path and sets FOUND to the number present.
score_paths() {
  local type=$1 category=$2 default_pts=$3 label=$4
  local -n _paths=$5
  local entry path pts
  FOUND=0
  for entry in "${_paths[@]}"; do
    path=${entry%%@@*}; pts=$default_pts
    if [[ $entry == *@@* ]]; then pts=${entry#*@@}; fi
    expand_tokens "$path" || continue
    path=$REPLY
    if path_exists "$type" "$path"; then
      FOUND=$((FOUND + 1))
      record "$category" "$pts" "$label: $(show_path "$path")"
    fi
  done
}

# ---------------------------------------------------------------------------
# XDG user directories and path tokens
# ---------------------------------------------------------------------------

xdg_ignored() {
  local i
  for i in "${SS_XDG_DIR_IGNORE[@]}"; do
    [[ $i == "$1" ]] && return 0
  done
  return 1
}

# Parse user-dirs.dirs (never sourced) and XDG_*_DIR environment variables.
load_xdg_dirs() {
  local entry name rest path extra line val v
  for entry in "${SS_XDG_DIRS[@]}"; do
    name=${entry%%@@*}; rest=${entry#*@@}
    path=${rest%%@@*}; extra=0
    if [[ $rest == *@@* ]]; then extra=${rest#*@@}; fi
    XDG_DEFAULT_MAP[$name]=$path
    XDG_EXTRA[$name]=$extra
  done

  if [[ -r $SS_USER_DIRS_FILE ]]; then
    while IFS= read -r line || [[ -n $line ]]; do
      if [[ $line =~ ^[[:space:]]*(XDG_[A-Z_]+_DIR)=(.*)$ ]]; then
        name=${BASH_REMATCH[1]}; val=${BASH_REMATCH[2]}
        v=${name#XDG_}
        if xdg_ignored "${v%_DIR}"; then continue; fi
        val=${val%"${val##*[![:space:]]}"}
        case $val in
          \"*\"|\'*\') val=${val:1:${#val}-2} ;;
        esac
        val=${val//'${HOME}'/"$HOME"}
        val=${val//'$HOME'/"$HOME"}
        XDG_DIR_MAP[$name]=$val
        XDG_DIR_SRC[$name]="user-dirs.dirs"
      fi
    done < "$SS_USER_DIRS_FILE"
  fi

  # shellcheck disable=SC2046
  for v in $(compgen -v XDG_); do
    [[ $v =~ ^XDG_[A-Z_]+_DIR$ ]] || continue
    name=${v#XDG_}
    if xdg_ignored "${name%_DIR}"; then continue; fi
    XDG_DIR_MAP[$v]=${!v}
    XDG_DIR_SRC[$v]="environment"
  done
}

# resolve_xdg NAME (e.g. PROJECTS) -> XDG_RESOLVED / XDG_RESOLVED_SRC.
# Returns 1 when undefined, unresolvable or disabled (set to $HOME per spec).
resolve_xdg() {
  local name=$1 key="XDG_$1_DIR" dir=""
  XDG_RESOLVED=""; XDG_RESOLVED_SRC=""
  if [[ -n ${XDG_DIR_MAP[$key]+x} ]]; then
    dir=${XDG_DIR_MAP[$key]}; XDG_RESOLVED_SRC=${XDG_DIR_SRC[$key]}
  elif [[ -n ${XDG_DEFAULT_MAP[$name]:-} ]]; then
    dir=${XDG_DEFAULT_MAP[$name]}; XDG_RESOLVED_SRC="default"
  fi
  dir=${dir%/}
  if [[ -z $dir || $dir == *'$'* || $dir == "$HOME" ]]; then
    XDG_RESOLVED_SRC=""
    return 1
  fi
  XDG_RESOLVED=$dir
}

# expand_tokens STRING -> REPLY. Returns 1 if a {TOKEN} cannot be resolved.
expand_tokens() {
  local s=$1 name val n=0
  local re='\{([A-Za-z0-9_]+)\}'
  while [[ $s =~ $re ]]; do
    name=${BASH_REMATCH[1]}; val=""
    case $name in
      HOME)      val=$HOME ;;
      XDG_*_DIR) name=${name#XDG_}
                 if resolve_xdg "${name%_DIR}"; then val=$XDG_RESOLVED; fi
                 name="XDG_${name}" ;;
      SS_*)      if [[ -v $name ]]; then val=${!name}; fi ;;
    esac
    if [[ -z $val ]] || (( ++n > 10 )); then REPLY=""; return 1; fi
    s=${s/"{$name}"/"$val"}
  done
  REPLY=$s
}

score_xdg_dirs() {
  local key name dir src pts count
  local -a names=()

  if [[ -f $SS_USER_DIRS_FILE ]]; then
    record xdg "$SS_POINTS_USER_DIRS_FILE" "user directories file: $(show_path "$SS_USER_DIRS_FILE")"
  fi

  for key in "${!XDG_DIR_MAP[@]}"; do
    name=${key#XDG_}; names+=("${name%_DIR}")
  done
  names+=("${!XDG_DEFAULT_MAP[@]}")
  mapfile -t names < <(printf '%s\n' "${names[@]}" | sort -u)

  for name in "${names[@]}"; do
    [[ -n $name ]] || continue
    resolve_xdg "$name" || continue
    dir=$XDG_RESOLVED; src=$XDG_RESOLVED_SRC
    [[ -d $dir ]] || continue
    if [[ $src == default ]]; then pts=$SS_POINTS_XDG_FALLBACK; else pts=$SS_POINTS_XDG_DIR; fi
    pts=$((pts + ${XDG_EXTRA[$name]:-0}))
    XDG_DIRS_FOUND=$((XDG_DIRS_FOUND + 1))
    XDG_EXIST[$name]=1
    record xdg "$pts" "XDG_${name}_DIR ($src): $(show_path "$dir")"
  done

  if [[ -n ${XDG_EXIST[PROJECTS]:-} ]]; then PROJECTS_DIR_OK=1; fi

  if [[ -n ${XDG_EXIST[TEMPLATES]:-} ]]; then
    resolve_xdg TEMPLATES || true
    count=$(find "$XDG_RESOLVED" -type f 2>/dev/null | wc -l || true)
    TEMPLATE_FILES=${count//[[:space:]]/}; TEMPLATE_FILES=${TEMPLATE_FILES:-0}
    tier_points "$TEMPLATE_FILES" SS_TEMPLATES_TIERS
    if (( TIER_PTS > 0 )); then
      record xdg "$TIER_PTS" "templates: $TEMPLATE_FILES files in $(show_path "$XDG_RESOLVED") (tier >= $TIER_MIN)"
    fi
  fi
}

# ---------------------------------------------------------------------------
# Git: git-bares repositories, dotfiles repo, local git config
# ---------------------------------------------------------------------------

is_git_dir() { [[ -f $1/HEAD && -d $1/objects && -d $1/refs ]]; }

# read_worktree_env FILE -> WT_RESULT. Parses GIT_WORK_TREE="..." written by
# git-bares (which stores a literal ${HOME}); the file is never sourced.
read_worktree_env() {
  local line val
  WT_RESULT=""
  [[ -f $1 ]] || return 1
  while IFS= read -r line || [[ -n $line ]]; do
    if [[ $line =~ ^[[:space:]]*(export[[:space:]]+)?GIT_WORK_TREE=(.*)$ ]]; then
      val=${BASH_REMATCH[2]}
      val=${val%"${val##*[![:space:]]}"}
      case $val in
        \"*\"|\'*\') val=${val:1:${#val}-2} ;;
      esac
      val=${val//'${HOME}'/"$HOME"}
      val=${val//'$HOME'/"$HOME"}
      if [[ $val == "~" || $val == "~/"* ]]; then val=$HOME${val#"~"}; fi
      WT_RESULT=${val%/}
    fi
  done < "$1"
  [[ -n $WT_RESULT ]]
}

# inspect_repo GIT_DIR -> RI_* (remote, commits, hidden untracked, worktree.env)
inspect_repo() {
  local d=$1 n
  RI_COMMITS=0; RI_REMOTE=0; RI_HIDE_UNTRACKED=0; RI_HAS_ENV=0; RI_WT=""
  if [[ -r $d/config ]]; then
    if grep -q '^\[remote "' "$d/config" 2>/dev/null; then RI_REMOTE=1; fi
    if grep -qiE '^[[:space:]]*showUntrackedFiles[[:space:]]*=[[:space:]]*(no|false|off)' "$d/config" 2>/dev/null; then
      RI_HIDE_UNTRACKED=1
    fi
  fi
  if read_worktree_env "$d/worktree.env"; then RI_HAS_ENV=1; RI_WT=$WT_RESULT; fi
  if (( HAVE_GIT )); then
    n=$(git --git-dir="$d" rev-list --count --all 2>/dev/null || true)
    [[ $n =~ ^[0-9]+$ ]] || n=0
    RI_COMMITS=$n
  elif compgen -G "$d/refs/heads/*" >/dev/null || [[ -s $d/packed-refs ]]; then
    RI_COMMITS=1
  fi
}

# score_dotfile_repo DIR: scores a bare or regular dotfiles repository.
score_dotfile_repo() {
  local d=${1%/} gd ref f rel wt kind cnt pts
  local -a tracked=()
  local -A tset=()

  gd=$d
  if [[ -d $d/.git ]]; then gd=$d/.git; fi
  is_git_dir "$gd" || return 1

  DOTFILE_REPO=1; DOTFILE_REPO_PATH=$d; kind="clone"
  if [[ $gd == "$d" ]]; then DOTFILE_REPO_BARE=1; kind="bare"; fi
  record dotfiles "$SS_POINTS_DOTFILE_REPO" "dotfiles repository ($kind): $(show_path "$d")"

  inspect_repo "$gd"
  wt=${RI_WT:-$HOME}
  if (( RI_HAS_ENV )); then
    GITBARES_MANAGED=$((GITBARES_MANAGED + 1))
    record dotfiles "$SS_POINTS_BARE_WORKTREE" "git-bares worktree.env: work tree $(show_path "$wt")"
    if [[ $wt == "$HOME" ]]; then DOTFILES_IN_HOME=1; fi
  fi
  if (( RI_HIDE_UNTRACKED )); then
    record dotfiles "$SS_POINTS_BARE_UNTRACKED_OFF" "dotfiles repo hides untracked files"
  fi
  if (( RI_REMOTE )); then
    DOTFILES_REMOTE=1
    record dotfiles "$SS_POINTS_BARE_COMMITS" "dotfiles repo has a remote"
  fi
  tier_points "$RI_COMMITS" SS_REPO_COMMIT_TIERS
  if (( TIER_PTS > 0 )); then
    record dotfiles "$TIER_PTS" "dotfiles repo history: $RI_COMMITS commits (tier >= $TIER_MIN)"
  fi

  if (( HAVE_GIT )); then
    ref=HEAD
    if ! git --git-dir="$gd" rev-parse --verify -q HEAD >/dev/null 2>&1; then
      ref=$(git --git-dir="$gd" for-each-ref --count=1 --format='%(refname)' refs/heads 2>/dev/null || true)
    fi
    if [[ -n $ref ]]; then
      mapfile -d '' -t tracked < <(git --git-dir="$gd" ls-tree -r -z --name-only "$ref" 2>/dev/null || true)
    fi
    tier_points "${#tracked[@]}" SS_REPO_TRACKED_TIERS
    if (( TIER_PTS > 0 )); then
      record dotfiles "$TIER_PTS" "dotfiles repo tracks ${#tracked[@]} files (tier >= $TIER_MIN)"
    fi
    for f in "${tracked[@]}"; do tset[$f]=1; done
    cnt=0
    for f in "${SS_DOTFILES[@]}"; do
      [[ -f $f && $f == "$wt"/* ]] || continue
      rel=${f#"$wt"/}
      if [[ -n ${tset[$rel]:-} ]]; then cnt=$((cnt + 1)); fi
    done
    TRACKED_DOTFILES=$cnt
    pts=$(( cnt * SS_POINTS_TRACKED_DOTFILE ))
    (( pts > SS_TRACKED_DOTFILE_CAP )) && pts=$SS_TRACKED_DOTFILE_CAP
    if (( pts > 0 )); then
      record dotfiles "$pts" "tracked dotfiles: $cnt of your config files (capped at $SS_TRACKED_DOTFILE_CAP points)"
    fi
  fi
  return 0
}

# Dotfiles repo first, then every other <SS_BARE_DIR>/*.git repository.
score_git_repos() {
  local repo d name pts used=0 remaining dl
  local -a detail=()

  for repo in "${SS_DOTFILE_REPOS[@]}"; do
    expand_tokens "$repo" || continue
    if score_dotfile_repo "$REPLY"; then break; fi
  done

  for d in "${SS_BARE_DIR%/}"/*.git; do
    [[ -d $d ]] || continue
    [[ ${d%/} == "${DOTFILE_REPO_PATH%/}" ]] && continue
    is_git_dir "$d" || continue
    name=${d##*/}; name=${name%.git}
    BARE_REPO_COUNT=$((BARE_REPO_COUNT + 1))
    inspect_repo "$d"

    pts=$SS_POINTS_BARE_REPO; detail=()
    if (( RI_HAS_ENV )); then
      GITBARES_MANAGED=$((GITBARES_MANAGED + 1))
      pts=$((pts + SS_POINTS_BARE_WORKTREE))
      detail+=("work tree $(show_path "$RI_WT")")
      if [[ $RI_WT != "$HOME" ]]; then BARE_WORKTREES[$name]=$RI_WT; fi
    fi
    if (( RI_REMOTE )); then
      pts=$((pts + SS_POINTS_BARE_REMOTE)); detail+=("remote")
    fi
    if (( RI_COMMITS > 0 )); then
      pts=$((pts + SS_POINTS_BARE_COMMITS)); detail+=("$RI_COMMITS commits")
    fi

    remaining=$((SS_BARE_REPO_POINT_CAP - used))
    (( pts > remaining )) && pts=$remaining
    if (( pts > 0 )); then
      used=$((used + pts))
      dl=""
      if (( ${#detail[@]} > 0 )); then
        printf -v dl ' [%s]' "$(IFS=,; echo "${detail[*]}" | sed 's/,/, /g')"
      fi
      record repos "$pts" "git-bares repo: $name$dl (capped at $SS_BARE_REPO_POINT_CAP points total)"
    fi
  done
}

# A local git config only counts when the main config includes it.
score_git_local_wiring() {
  local pair loc m base_re
  local -a mains=()
  for pair in "${SS_GIT_LOCAL_PAIRS[@]}"; do mains+=("${pair%%@@*}"); done
  for pair in "${SS_GIT_LOCAL_PAIRS[@]}"; do
    loc=${pair#*@@}
    [[ -f $loc ]] || continue
    base_re=${loc##*/}; base_re=${base_re//./\\.}
    for m in "${mains[@]}"; do
      [[ -f $m ]] || continue
      if grep -qE -- "(^|[^A-Za-z0-9_])${base_re}" "$m" 2>/dev/null; then
        GIT_LOCAL_WIRED=$((GIT_LOCAL_WIRED + 1))
        record local "$SS_POINTS_GIT_LOCAL_WIRED" "git local config included: $(show_path "$loc") via $(show_path "$m")"
        break
      fi
    done
  done
}

# dir_is_versioned DIR -> VERSIONED_BY. True when DIR (or a parent below $HOME)
# is a git work tree or the work tree of a git-bares repository.
dir_is_versioned() {
  local p=${1%/} name
  VERSIONED_BY=""
  while [[ -n $p && $p != "$HOME" ]]; do
    if [[ -e $p/.git ]]; then
      VERSIONED_BY="git repo $(show_path "$p")"; return 0
    fi
    for name in "${!BARE_WORKTREES[@]}"; do
      if [[ ${BARE_WORKTREES[$name]} == "$p" ]]; then
        VERSIONED_BY="git-bares repo '$name'"; return 0
      fi
    done
    p=${p%/*}
  done
  return 1
}

score_history() {
  local file lines
  for file in "${SS_HISTORY_FILES[@]}"; do
    path_exists f "$file" || continue
    HISTORY_FILES_FOUND=$((HISTORY_FILES_FOUND + 1))
    record history "$SS_POINTS_HISTORY" "history: $(show_path "$file")"
    lines=$({ wc -l < "$file"; } 2>/dev/null) || lines=0
    lines=${lines//[[:space:]]/}; lines=${lines:-0}
    (( lines > MAX_HISTORY_LINES )) && MAX_HISTORY_LINES=$lines
    tier_points "$lines" SS_HISTORY_TIERS
    if (( TIER_PTS > 0 )); then
      record history "$TIER_PTS" "long history: $(show_path "$file") (${lines} lines, tier >= ${TIER_MIN})"
    fi
  done
}

# Dotfile managers: symlinked dotfiles and a dotfiles repository
score_dotfile_extras() {
  local f pts
  for f in "${SS_DOTFILES[@]}" "${SS_LOCAL_FILES[@]}"; do
    [[ -L $f && -e $f ]] && SYMLINKS=$((SYMLINKS + 1))
  done
  pts=$(( SYMLINKS * SS_POINTS_SYMLINK ))
  (( pts > SS_SYMLINK_POINT_CAP )) && pts=$SS_SYMLINK_POINT_CAP
  if (( pts > 0 )); then
    record dotfiles "$pts" "symlinked dotfiles: $SYMLINKS (capped at $SS_SYMLINK_POINT_CAP points)"
  fi
}

score_scripts() {
  local dir file points n entry
  local -a execs=() dirs=() matches=()
  local -A seen_dirs=()
  for entry in "${SS_SCRIPT_DIRS[@]}"; do
    expand_tokens "$entry" || continue
    if [[ $REPLY == *'*'* || $REPLY == *'?'* ]]; then
      mapfile -t matches < <(compgen -G "$REPLY" || true)
      dirs+=("${matches[@]}")
    else
      dirs+=("$REPLY")
    fi
  done
  for dir in "${dirs[@]}"; do
    [[ -d $dir && -z ${seen_dirs[$dir]:-} ]] || continue
    seen_dirs[$dir]=1
    record scripts "$SS_POINTS_SCRIPT_DIR" "directory: $(show_path "$dir")"
    if dir_is_versioned "$dir"; then
      VERSIONED_SCRIPT_DIRS=$((VERSIONED_SCRIPT_DIRS + 1))
      record scripts "$SS_POINTS_VERSIONED_SCRIPTS" "version-controlled scripts: $(show_path "$dir") ($VERSIONED_BY)"
    fi
    for file in "$dir"/*; do
      if [[ -f $file && -x $file ]]; then
        execs+=("$file")
      fi
    done
  done
  SCRIPT_COUNT=${#execs[@]}

  points=$(( SCRIPT_COUNT * SS_POINTS_SCRIPT ))
  (( points > SS_SCRIPT_POINT_CAP )) && points=$SS_SCRIPT_POINT_CAP
  if (( points > 0 )); then
    record scripts "$points" "executables in script directories: $SCRIPT_COUNT (capped at $SS_SCRIPT_POINT_CAP points)"
  fi

  if (( SCRIPT_COUNT > 0 )); then
    n=$({ grep -lEI -- '^[[:space:]]*set[[:space:]]+(-[A-Za-z]*[eu][A-Za-z]*|-o[[:space:]]+(pipefail|errexit|nounset))' \
          "${execs[@]}" | wc -l; } 2>/dev/null) || n=0
    STRICT_SCRIPTS=${n//[[:space:]]/}; STRICT_SCRIPTS=${STRICT_SCRIPTS:-0}
    points=$(( STRICT_SCRIPTS * SS_POINTS_STRICT_SCRIPT ))
    (( points > SS_STRICT_SCRIPT_CAP )) && points=$SS_STRICT_SCRIPT_CAP
    if (( points > 0 )); then
      record scripts "$points" "scripts using strict mode (set -e/-u/pipefail): $STRICT_SCRIPTS (capped at $SS_STRICT_SCRIPT_CAP points)"
    fi
  fi
}

score_environment() {
  local entry var pts val re label rest p
  local -A seen=()

  for entry in "${SS_ENV_VARS[@]}"; do
    var=${entry%%@@*}; pts=$SS_POINTS_ENV
    if [[ $entry == *@@* ]]; then pts=${entry#*@@}; fi
    if [[ -n ${!var:-} ]]; then
      ENV_SET_COUNT=$((ENV_SET_COUNT + 1))
      if [[ $var == XDG_*_HOME ]]; then XDG_COUNT=$((XDG_COUNT + 1)); fi
      record environment "$pts" "environment: $var is set"
    fi
  done

  for entry in "${SS_ENV_VALUE_RULES[@]}"; do
    var=${entry%%@@*}; rest=${entry#*@@}
    re=${rest%%@@*}; rest=${rest#*@@}
    pts=${rest%%@@*}; label=${rest#*@@}
    val=${!var:-}
    if [[ -n $val && $val =~ $re ]]; then
      record environment "$pts" "environment: $label"
    fi
  done
  if [[ ${XDG_SESSION_TYPE:-} == wayland ]]; then IS_WAYLAND=1; fi

  # PATH hygiene
  local -a entries=()
  local dup=0
  IFS=: read -ra entries <<<"${PATH:-}"
  for p in "${entries[@]}"; do
    [[ -n $p ]] || continue
    if [[ -n ${seen[$p]:-} ]]; then dup=1; else seen[$p]=1; fi
  done
  if (( ${#seen[@]} >= SS_PATH_MIN_ENTRIES )); then
    record environment "$SS_POINTS_PATH_ENTRIES" "PATH has ${#seen[@]} entries (>= $SS_PATH_MIN_ENTRIES)"
    if (( ! dup )); then
      PATH_TIDY=1
      record environment "$SS_POINTS_PATH_UNIQUE" "PATH has no duplicate entries"
    fi
  fi
}

score_tools() {
  local entry name alt list pts
  local -a found=()
  for entry in "${SS_TOOLS[@]}"; do
    name=${entry%%|*}
    for alt in ${entry//|/ }; do
      if command -v "$alt" >/dev/null 2>&1; then
        found+=("$name"); break
      fi
    done
  done
  TOOL_COUNT=${#found[@]}
  (( TOOL_COUNT > 0 )) || return 0
  pts=$(( TOOL_COUNT * SS_POINTS_TOOL ))
  (( pts > SS_TOOL_POINT_CAP )) && pts=$SS_TOOL_POINT_CAP
  printf -v list '%s, ' "${found[@]}"
  record tools "$pts" "installed tools: $TOOL_COUNT (${list%, }) (capped at $SS_TOOL_POINT_CAP points)"
}

# analyze_rc SHELL FILE RULES_ARRAY_NAME
analyze_rc() {
  local shell=$1 file=$2
  local -n _rules=$3
  local base content="" code_lines=0 comment_lines=0
  local rule label re pts cap rest count n
  local -a _lines=() cmd=()

  [[ -f $file && -r $file ]] || return 0
  base=$(show_path "$file")

  content=$(grep -Ev '^[[:space:]]*([#;]|$)' -- "$file" 2>/dev/null || true)
  if [[ -n $content ]]; then
    mapfile -t _lines <<<"$content"
    code_lines=${#_lines[@]}
  fi
  (( code_lines > 0 )) || return 0

  RC_ANALYZED=$((RC_ANALYZED + 1))
  RC_SEEN[$shell]=1
  (( code_lines > MAX_RC_LINES )) && MAX_RC_LINES=$code_lines

  # Size tier
  tier_points "$code_lines" SS_RC_SIZE_TIERS
  if (( TIER_PTS > 0 )); then
    record content "$TIER_PTS" "$base: $code_lines config lines (tier >= $TIER_MIN)"
  fi

  # Documentation
  comment_lines=$(grep -Ec '^[[:space:]]*[#;]' -- "$file" 2>/dev/null || true)
  comment_lines=${comment_lines:-0}
  if (( comment_lines >= SS_COMMENT_MIN_LINES )); then
    COMMENTED_COUNT=$((COMMENTED_COUNT + 1))
    record content "$SS_POINTS_COMMENTED" "$base: documented with $comment_lines comment lines"
  fi

  # Syntax check (parse only, nothing is executed)
  if (( SS_SYNTAX_CHECK )); then
    case $shell in
      bash) cmd=(bash -n) ;;
      zsh)  cmd=(zsh -n) ;;
      fish) cmd=(fish --no-execute) ;;
      git)  cmd=(git config --list --file) ;;
    esac
    if (( ${#cmd[@]} > 0 )) && command -v "${cmd[0]}" >/dev/null 2>&1 \
       && "${cmd[@]}" "$file" >/dev/null 2>&1; then
      SYNTAX_OK_COUNT=$((SYNTAX_OK_COUNT + 1))
      record content "$SS_POINTS_SYNTAX_OK" "$base: parses cleanly (${cmd[*]})"
    fi
  fi

  # Pattern rules
  for rule in "${_rules[@]}"; do
    label=${rule%%@@*}; rest=${rule#*@@}
    re=${rest%%@@*}; rest=${rest#*@@}
    pts=${rest%%@@*}; cap=${rest#*@@}
    count=$(grep -Ec -- "$re" <<<"$content" 2>/dev/null || true)
    count=${count:-0}
    case $label in
      aliases)           ALIAS_TOTAL=$((ALIAS_TOTAL + count)) ;;
      functions)         FUNCTION_TOTAL=$((FUNCTION_TOTAL + count)) ;;
      "plugin manager")  (( count > 0 )) && PLUGIN_COUNT=$((PLUGIN_COUNT + 1)) ;;
      "custom prompt")   (( count > 0 )) && PROMPT_COUNT=$((PROMPT_COUNT + 1)) ;;
    esac
    n=$(( count < cap ? count : cap ))
    if (( n > 0 )); then
      record content $((n * pts)) "$base: $label x$n"
    fi
  done
}

analyze_rc_files() {
  local entry shell file rules rest
  for entry in "${SS_RC_FILES[@]}"; do
    shell=${entry%%@@*}; rest=${entry#*@@}
    file=${rest%%@@*}; rules=${rest#*@@}
    analyze_rc "$shell" "$file" "$rules"
  done
}

# ---------------------------------------------------------------------------
# Achievements
# ---------------------------------------------------------------------------

# achieve NAME DESCRIPTION CONDITION(0|1)
achieve() {
  ACH_NAMES+=("$1")
  ACH_DESCS+=("$2")
  ACH_STATUS+=("$3")
}

unlocked_count() {
  local s n=0
  for s in "${ACH_STATUS[@]}"; do n=$((n + s)); done
  echo "$n"
}

check_achievements() {
  local polyglot=0
  if [[ -n ${RC_SEEN[bash]:-} && -n ${RC_SEEN[zsh]:-} && -n ${RC_SEEN[fish]:-} ]]; then
    polyglot=1
  fi
  local all_syntax=0
  (( RC_ANALYZED > 0 && SYNTAX_OK_COUNT == RC_ANALYZED )) && all_syntax=1

  achieve "Dotfile Hoarder"   "At least $SS_ACH_HOARDER_FILES tracked config files are present." $(( CONFIG_FOUND >= SS_ACH_HOARDER_FILES ))
  achieve "Tailor Made"       "Keeps at least one local override file." $(( LOCAL_FOUND >= 1 ))
  achieve "Local Hero"        "Keeps $SS_ACH_LOCAL_HERO or more local override files." $(( LOCAL_FOUND >= SS_ACH_LOCAL_HERO ))
  achieve "Long Memory"       "A history file has $SS_ACH_LONG_HISTORY or more lines." $(( MAX_HISTORY_LINES >= SS_ACH_LONG_HISTORY ))
  achieve "Elephant Memory"   "A history file has $SS_ACH_EPIC_HISTORY or more lines." $(( MAX_HISTORY_LINES >= SS_ACH_EPIC_HISTORY ))
  achieve "Toolsmith"         "Has $SS_ACH_TOOLSMITH or more executables in the script directories." $(( SCRIPT_COUNT >= SS_ACH_TOOLSMITH ))
  achieve "Master Craftsman"  "Has $SS_ACH_MASTER_CRAFTSMAN or more executables in the script directories." $(( SCRIPT_COUNT >= SS_ACH_MASTER_CRAFTSMAN ))
  achieve "Strict Scripter"   "$SS_ACH_STRICT_SCRIPTS or more personal scripts use strict mode." $(( STRICT_SCRIPTS >= SS_ACH_STRICT_SCRIPTS ))
  achieve "Documentarian"     "Has a README.md in the home directory." $(( $([[ -f $HOME/README.md ]] && echo 1 || echo 0) ))
  achieve "Licensed to Hack"  "Has a LICENSE file in the home directory." $(( $([[ -f $HOME/LICENSE ]] && echo 1 || echo 0) ))
  achieve "Wayland Native"    "Running a Wayland session." $(( IS_WAYLAND ))
  achieve "Fully Equipped"    "$SS_ACH_ENV_VARS or more tracked environment variables are set." $(( ENV_SET_COUNT >= SS_ACH_ENV_VARS ))
  achieve "XDG Citizen"       "$SS_ACH_XDG_VARS or more XDG_*_HOME variables are set." $(( XDG_COUNT >= SS_ACH_XDG_VARS ))
  achieve "Tidy PATH"         "PATH is long enough and free of duplicates." $(( PATH_TIDY ))
  achieve "Polyglot"          "Has analysable rc files for bash, zsh and fish." $(( polyglot ))
  achieve "Alias Addict"      "Defines $SS_ACH_ALIASES or more aliases across your rc files." $(( ALIAS_TOTAL >= SS_ACH_ALIASES ))
  achieve "Function Junkie"   "Defines $SS_ACH_FUNCTIONS or more functions across your rc files." $(( FUNCTION_TOTAL >= SS_ACH_FUNCTIONS ))
  achieve "Prompt Artist"     "Customises the prompt in an rc file." $(( PROMPT_COUNT >= 1 ))
  achieve "Plugin Collector"  "Uses a plugin manager or framework in an rc file." $(( PLUGIN_COUNT >= 1 ))
  achieve "Version Controlled" "Keeps dotfiles in a repository or dotfile manager." $(( DOTFILE_REPO ))
  achieve "Bare Metal"        "Dotfiles live in a bare git repository." $(( DOTFILE_REPO_BARE ))
  achieve "Bare Manager"      "At least one repo is managed by git-bares (has worktree.env)." $(( GITBARES_MANAGED >= 1 ))
  achieve "Home Sweet Home"   "The dotfiles repo's work tree is your home directory." $(( DOTFILES_IN_HOME ))
  achieve "Off-site Backup"   "The dotfiles repo has a remote configured." $(( DOTFILES_REMOTE ))
  achieve "Repo Keeper"       "Keeps $SS_ACH_BARE_REPOS or more other bare repos in $(show_path "$SS_BARE_DIR")." $(( BARE_REPO_COUNT >= SS_ACH_BARE_REPOS ))
  achieve "Git Tailor"        "A local git config file is actually included by the main one." $(( GIT_LOCAL_WIRED >= 1 ))
  achieve "User Dirs Curator" "$SS_ACH_XDG_USER_DIRS or more XDG_*_DIR directories exist." $(( XDG_DIRS_FOUND >= SS_ACH_XDG_USER_DIRS ))
  achieve "Project Manager"   "XDG_PROJECTS_DIR exists." $(( PROJECTS_DIR_OK ))
  achieve "Template Author"   "The Templates directory holds $SS_ACH_TEMPLATES or more files." $(( TEMPLATE_FILES >= SS_ACH_TEMPLATES ))
  achieve "Versioned Scripts" "A personal script directory lives inside a git repository." $(( VERSIONED_SCRIPT_DIRS >= 1 ))
  achieve "Symlink Sorcerer"  "$SS_ACH_SYMLINKS or more dotfiles are symlinks." $(( SYMLINKS >= SS_ACH_SYMLINKS ))
  achieve "Modern Toolchain"  "$SS_ACH_TOOLCHAIN or more tracked tools are installed." $(( TOOL_COUNT >= SS_ACH_TOOLCHAIN ))
  achieve "Explorer"          "$SS_ACH_EXPLORER_DIRS or more tracked directories exist." $(( DIR_FOUND >= SS_ACH_EXPLORER_DIRS ))
  achieve "Lint Free"         "Every analysed rc file parses cleanly." $(( all_syntax ))
  achieve "Well Commented"    "An rc file has $SS_COMMENT_MIN_LINES or more comment lines." $(( COMMENTED_COUNT >= 1 ))
  achieve "Heavyweight"       "An rc file has $SS_ACH_BIG_RC_LINES or more config lines." $(( MAX_RC_LINES >= SS_ACH_BIG_RC_LINES ))
  achieve "Centurion"         "Reaches a score of $SS_ACH_CENTURION_SCORE." $(( SCORE >= SS_ACH_CENTURION_SCORE ))

  local others
  others=$(unlocked_count)
  achieve "Overachiever"      "Unlocks $SS_ACH_OVERACHIEVER other achievements." $(( others >= SS_ACH_OVERACHIEVER ))
}

# ---------------------------------------------------------------------------
# Output functions
# ---------------------------------------------------------------------------

print_report() {
  local i cat n w bar more cap raw

  if (( QUIET )); then
    printf 'Score: %d  Rank: %s\n' "$SCORE" "$RANK_NAME"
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
    n=${CATEGORY_SCORES[$cat]}; raw=${CATEGORY_RAW[$cat]}
    w=$(( n > SS_BAR_MAX ? SS_BAR_MAX : n ))
    more=""; (( n > SS_BAR_MAX )) && more="+"
    printf -v bar '%*s' "$w" ''
    bar=${bar// /#}
    cap=""
    if (( raw > n )); then cap=" ${YELLOW}(capped from ${raw})${RESET}"; fi
    printf '  %-12s %3d  %s%s%s%s%s\n' "$cat" "$n" "$CYAN" "$bar" "$more" "$RESET" "$cap"
  done
  echo

  echo "${BOLD}Score:${RESET} ${SCORE}"
  echo "${BOLD}Rank:${RESET}  ${RANK_NAME}"
  if [[ -n $NEXT_NAME ]]; then
    echo "${DIM}Next:  ${NEXT_NAME} at ${NEXT_MIN} points ($((NEXT_MIN - SCORE)) to go)${RESET}"
  else
    echo "${DIM}Highest rank reached.${RESET}"
  fi
  echo

  local total=${#ACH_NAMES[@]} unlocked
  unlocked=$(unlocked_count)
  echo "${BOLD}Achievements (${unlocked}/${total}):${RESET}"
  if (( unlocked == 0 && ! SHOW_ALL )); then
    echo "  None yet. Keep exploring! (use --all to see what is available)"
  fi
  for i in "${!ACH_NAMES[@]}"; do
    if (( ACH_STATUS[i] )); then
      printf '  %s[x]%s %s: %s\n' "$GREEN" "$RESET" "${ACH_NAMES[i]}" "${ACH_DESCS[i]}"
    elif (( SHOW_ALL )); then
      printf '  %s[ ] %s: %s%s\n' "$DIM" "${ACH_NAMES[i]}" "${ACH_DESCS[i]}" "$RESET"
    fi
  done
}

print_json() {
  local i cat sep

  printf '{\n'
  printf '  "version": "%s",\n' "$VERSION"
  printf '  "player": "%s",\n' "$(json_escape "$PLAYER")"
  printf '  "score": %d,\n' "$SCORE"
  printf '  "rank": "%s",\n' "$(json_escape "$RANK_NAME")"
  if [[ -n $NEXT_NAME ]]; then
    printf '  "next_rank": {"name": "%s", "at": %d, "points_needed": %d},\n' \
      "$(json_escape "$NEXT_NAME")" "$NEXT_MIN" "$((NEXT_MIN - SCORE))"
  else
    printf '  "next_rank": null,\n'
  fi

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
  for i in "${!ACH_NAMES[@]}"; do
    printf '%s\n    {"name": "%s", "description": "%s", "unlocked": %s}' "$sep" \
      "$(json_escape "${ACH_NAMES[i]}")" "$(json_escape "${ACH_DESCS[i]}")" \
      "$( (( ACH_STATUS[i] )) && echo true || echo false )"
    sep=","
  done
  printf '\n  ]\n}\n'
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

main() {
  if (( DUMP )); then
    dump_config
    exit 0
  fi
  setup_colour
  PLAYER=${SS_PLAYER:-${USER:-$(id -un)}}
  if command -v git >/dev/null 2>&1; then HAVE_GIT=1; fi
  load_xdg_dirs

  score_paths f config  "$SS_POINTS_CONFIG" "config"         SS_DOTFILES;    CONFIG_FOUND=$FOUND
  score_paths f local   "$SS_POINTS_LOCAL"  "local override" SS_LOCAL_FILES; LOCAL_FOUND=$FOUND
  score_history
  score_paths f misc    "$SS_POINTS_MISC"   "misc"           SS_MISC_FILES
  score_paths d dirs    "$SS_POINTS_DIR"    "directory"      SS_DIRS;        DIR_FOUND=$FOUND
  score_dotfile_extras
  score_git_repos
  score_git_local_wiring
  score_xdg_dirs
  score_scripts
  score_environment
  score_tools
  analyze_rc_files

  finalize
  check_achievements
  local unlocked
  unlocked=$(unlocked_count)
  if (( SS_POINTS_ACHIEVEMENT > 0 && unlocked > 0 )); then
    record bonus $((unlocked * SS_POINTS_ACHIEVEMENT)) "achievements unlocked: $unlocked x $SS_POINTS_ACHIEVEMENT"
    finalize
  fi
  resolve_rank

  if (( JSON )); then
    print_json
  else
    print_report
  fi
}

parse_args "$@"

# Settings are sourced at top level so that assignments reach the globals above.
if [[ -f $SETTINGS_FILE ]]; then
  # shellcheck source=/dev/null
  source "$SETTINGS_FILE"
elif (( SETTINGS_EXPLICIT )); then
  die "settings file not found: $SETTINGS_FILE"
fi

validate_settings
main
