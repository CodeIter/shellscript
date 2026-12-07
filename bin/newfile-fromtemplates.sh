#!/usr/bin/env bash

set -euo pipefail

readonly PROG=${0##*/}

# --- Resolve the templates directory -----------------------------------------
# user-dirs.dirs is shell syntax, so it is sourced. Sourcing is skipped if the
# file is missing or unreadable.
user_dirs_file=${XDG_CONFIG_HOME:-${HOME}/.config}/user-dirs.dirs
if [[ -r $user_dirs_file ]]; then
    # shellcheck source=/dev/null
    . "$user_dirs_file"
fi

# Precedence: TEMPLATES_DIR env var > XDG_TEMPLATES_DIR > ~/Templates.
# An empty XDG_TEMPLATES_DIR, or one set to $HOME (which the XDG spec uses to
# mean "disabled"), also falls back to ~/Templates.
default_templates_dir=${XDG_TEMPLATES_DIR:-}
if [[ -z $default_templates_dir || $default_templates_dir == "$HOME" ]]; then
    default_templates_dir=${HOME}/Templates
fi
readonly TEMPLATES_DIR=${TEMPLATES_DIR:-$default_templates_dir}

# Make globs match dotfiles and produce nothing (not a literal) when empty.
shopt -s nullglob dotglob

usage() {
    cat <<EOF
usage: $PROG [-r] filename [destination]
               Create a new file from a template in ~/Templates

  -r           interpret filename as a regex (matched against whole file
               names) if there is no exact match in the templates directory
  -h           show this help and exit
  filename     file name in the templates directory, or a glob pattern
               selecting one (a regex when -r is passed)
  destination  existing directory, or path of a new file
               (default: current directory)

templates directory: $TEMPLATES_DIR
EOF
}

die() {
    printf '%s: %s\n' "$PROG" "$*" >&2
    exit 1
}

usage_error() {
    printf '%s: %s\n\n' "$PROG" "$*" >&2
    usage >&2
    exit 2
}

# --- Parse options -----------------------------------------------------------
use_regex=0
while getopts ":rh" opt; do
    case $opt in
        r) use_regex=1 ;;
        h) usage; exit 0 ;;
        *) usage_error "unknown option: -${OPTARG:-?}" ;;
    esac
done
shift $((OPTIND - 1))

(( $# >= 1 && $# <= 2 )) || usage_error "expected 1 or 2 arguments, got $#"

name=$1
dest=${2:-.}

[[ -n $name ]] || usage_error "filename must not be empty"
[[ $name != */* ]] || die "filename must not contain '/': $name"
[[ -d $TEMPLATES_DIR ]] || die "templates directory not found: $TEMPLATES_DIR"

# --- Select the template -----------------------------------------------------
src=""

if [[ -f $TEMPLATES_DIR/$name ]]; then
    # 1. Exact file name in the templates directory
    src=$TEMPLATES_DIR/$name
else
    # Validate the regex once, up front. Bash returns status 2 for an
    # invalid pattern; suppress its stderr and report our own message.
    if (( use_regex )); then
        re="^(${name})$"
        rc=0
        [[ "" =~ $re ]] 2>/dev/null || rc=$?
        (( rc != 2 )) || die "invalid regex: $name"
    fi

    # 2./3. One pass over the directory: regex or glob, matched against the
    # file name only. Glob results are sorted, so output is deterministic.
    matches=()
    for f in "$TEMPLATES_DIR"/*; do
        [[ -f $f ]] || continue          # skip directories; follows symlinks
        base=${f##*/}
        if (( use_regex )); then
            if [[ $base =~ $re ]]; then
                matches+=("$f")
            fi
        elif [[ $base == $name ]]; then
            matches+=("$f")
        fi
    done

    case ${#matches[@]} in
        0)
            die "no template matches '$name' in $TEMPLATES_DIR"
            ;;
        1)
            src=${matches[0]}
            ;;
        *)
            printf '%s: multiple templates match '\''%s'\'':\n' "$PROG" "$name" >&2
            printf '  %s\n' "${matches[@]##*/}" >&2
            exit 1
            ;;
    esac
fi

# --- Resolve the destination -------------------------------------------------
src_name=${src##*/}

if [[ -d $dest ]]; then
    # Existing directory: copy into it under the template's name
    target=${dest%/}/$src_name
else
    # Nonexistent path: it becomes the new file's path
    [[ $dest != */ ]] || die "destination directory does not exist: $dest"
    target=$dest
    parent=$(dirname -- "$target")
    [[ -d $parent ]] || die "directory does not exist: $parent"
fi

# -L also catches dangling symlinks, which cp would otherwise follow.
[[ ! -e $target && ! -L $target ]] || die "destination already exists: $target"

cp -- "$src" "$target"
printf 'created %s\n' "$target"
