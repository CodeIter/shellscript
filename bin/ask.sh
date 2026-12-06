#!/usr/bin/env bash

# ask "question" -> returns 0 only on an explicit yes (default is no).
ask() {
    local reply
    read -r -p "${1} [y/N] " reply || return 1
    [[ "${reply}" =~ ^([Yy]|[Yy][Ee][Ss])$ ]]
}

ask "${@}"
