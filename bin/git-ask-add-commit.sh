#!/usr/bin/env bash
#
# git-ask-add-commit.sh - interactively review, stage and commit paths.
# Usage: git-ask-add-commit.sh [-f|--force] [--no-force] <file-or-directory>...

set -euo pipefail

FORCE=0

usage() {
    cat <<EOF
Usage: ${0##*/} [options] <file-or-directory>...

Options:
  -f, --force     Use 'git add -f' so ignored paths can be staged
      --no-force  Use plain 'git add' (default)
  -h, --help      Show this help and exit
EOF
}

# ask "question" -> returns 0 only on an explicit yes (default is no).
ask() {
    local reply
    read -r -p "${1} [y/N] " reply || return 1
    [[ "${reply}" =~ ^([Yy]|[Yy][Ee][Ss])$ ]]
}

show_file() {
    local file="${1}"
    local -a viewer

    if ! grep -Iq . -- "${file}"; then
        echo "(binary or empty file, no preview)"
        return 0
    fi

    if command -v bat >/dev/null 2>&1; then
        viewer=(bat)
    elif command -v batcat >/dev/null 2>&1; then
        viewer=(batcat)
    else
        viewer=(less -N)
    fi

    "${viewer[@]}" -- "${file}"
}

stage_and_commit() {
    local path="${1}"
    local verb="Add"
    local -a add_opts=()

    if git ls-files --error-unmatch -- "${path}" >/dev/null 2>&1; then
        verb="Update"
    fi

    if (( FORCE )); then
        add_opts+=(-f)
    fi

    if ! git add "${add_opts[@]}" -- "${path}"; then
        echo "Could not stage '${path}' (it may be ignored; use --force to override). Skipping." >&2
        return 0
    fi

    git status --short -- "${path}"

    if git diff --cached --quiet -- "${path}"; then
        echo "Nothing staged for '${path}'; nothing to commit."
        return 0
    fi

    if ask "git commit -s -- '${path}' ?"; then
        git commit -s -m "${verb} '${path}'" -- "${path}"
    else
        echo "'${path}' remains staged but was not committed."
    fi
}

process_file() {
    local file="${1}"
    local add_cmd="git add"

    if (( FORCE )); then
        add_cmd="git add -f"
    fi

    echo "${file} is a file"
    echo
    show_file "${file}"
    echo

    if ask "${add_cmd} -- '${file}' ?"; then
        stage_and_commit "${file}"
    fi
}

process_directory() {
    local dir="${1}"
    local child
    local -a children=()

    echo "${dir} is a directory"
    echo

    if ask "Stage the whole directory '${dir}' now?"; then
        stage_and_commit "${dir}"
    else
        mapfile -d '' -t children < <(find "${dir}" -mindepth 1 -maxdepth 1 -print0 | sort -z)
        for child in "${children[@]}"; do
            process_path "${child}"
        done
    fi
}

process_path() {
    local path="${1}"

    echo "====== ${path} ======"
    echo

    if [[ -d "${path}" ]]; then
        process_directory "${path}"
    elif [[ -f "${path}" ]]; then
        process_file "${path}"
    else
        echo "Skipping '${path}': not a regular file or directory." >&2
    fi

    echo
}

main() {
    while [[ $# -gt 0 ]]; do
        case "${1}" in
            -f|--force)  FORCE=1 ;;
            --no-force)  FORCE=0 ;;
            -h|--help)   usage; exit 0 ;;
            --)          shift; break ;;
            -*)          echo "Unknown option: ${1}" >&2; usage >&2; exit 2 ;;
            *)           break ;;
        esac
        shift
    done

    if [[ $# -eq 0 ]]; then
        usage >&2
        exit 2
    fi

    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        echo "Error: not inside a Git working tree." >&2
        exit 1
    fi

    local path
    for path in "$@"; do
        process_path "${path}"
    done
}

main "$@"
