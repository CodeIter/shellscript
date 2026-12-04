#!/usr/bin/env bash

ask() {
    local question="$1"
    local reply
    while true ; do
        read -r -p "$question [y/n] " reply
        case "$reply" in
            [Yy]|[Yy][Ee][Ss]) return 0 ;;
            [Nn]|[Nn][Oo]) return 1 ;;
            *) echo "Please answer y or n." ;;
        esac
    done
}

ask "${@}"
