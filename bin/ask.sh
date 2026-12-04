#!/usr/bin/env bash

ask() {
    local question="${1}"
    local reply
    while true ; do
        read -r -p "${question} [y/N] " reply
        case "${reply}" in
            [Yy]|[Yy][Ee][Ss]) return 0 ;;
            *) return 1 ;;
        esac
    done
}

ask "${@}"
