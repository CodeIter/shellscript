#!/usr/bin/env bash
# dndroll.bash - roll D&D dice from the CLI
# Usage examples:
#   ./dndroll.bash d8 6 3d6 d20 4d%  (percentile: d% or d100)
#   ./dndroll.bash 3d6+2  (supports ± modifiers)
#   ./dndroll.bash 2d8-1 d20

shopt -s extglob

help() {
  cat <<'USAGE'
Usage: dndroll.bash [OPTIONS] <dice...>

Roll D&D-style dice from the CLI.

Dice tokens:
  NdM        Roll N M-sided dice (e.g., 3d6)
  dM or M    Roll one M-sided die (d8 or 8)
  d% or d100 Percentile (d100)
  Modifiers  Append +X or -X to a token (e.g., 3d6+2, 2d8-1)

Options:
  -h, --help  Show this help and exit

Examples:
  dndroll.bash d8 6 3d6 d20 4d%
  dndroll.bash 3d6+2
  dndroll.bash 2d8-1 d20

Notes:
  - Count defaults to 1 when omitted (d6 == 1d6).
  - Single number like "2" is treated as d2.
USAGE
}

rand() {                # secure-ish random in range [1,N]
  local N=$1
  # /dev/urandom -> 32-bit unsigned -> scaled to 1..N
  local r
  r=$(( ( ( $(od -An -N4 -tu4 /dev/urandom 2>/dev/null) ) % N ) + 1 ))
  printf '%d' "$r"
}

parse_token() {
  local tok=$1
  # Normalize percentile token
  tok=${tok//%/100}
  # Match: [<count>]d<sides> [± modifier]
  # Also allow single number (e.g., "2" -> d2)
  local re='^([0-9]+)?d([0-9]+)([+-][0-9]+)?$'
  local re_num='^[0-9]+$'
  local count=1 sides=0 mod=0

  if [[ $tok =~ $re ]]; then
    [[ -n "${BASH_REMATCH[1]}" ]] && count=${BASH_REMATCH[1]}
    sides=${BASH_REMATCH[2]}
    [[ -n "${BASH_REMATCH[3]}" ]] && mod=${BASH_REMATCH[3]}
  elif [[ $tok =~ $re_num ]]; then
    sides=$tok
  else
    echo "Invalid token: $tok" >&2
    return 1
  fi

  # sanity limits
  if (( count < 1 || count > 1000 )); then
    echo "Count out of range (1-1000): $count" >&2
    return 1
  fi
  if (( sides < 1 || sides > 1000000 )); then
    echo "Sides out of range (1-1000000): $sides" >&2
    return 1
  fi

  # Roll
  local rolls=()
  local sum=0
  for ((i=0;i<count;i++)); do
    local r
    r=$(rand "$sides")
    rolls+=("$r")
    (( sum += r ))
  done

  local total=$(( sum + mod ))
  # Output compact summary
  printf "%sd%s" "$count" "$sides"
  [[ $mod -ne 0 ]] && printf "%s" "$mod"
  printf ": rolls=["
  local first=1
  for v in "${rolls[@]}"; do
    if (( first )); then first=0; else printf ","; fi
    printf "%s" "$v"
  done
  printf "] sum=%d\n" "$total"
  return 0
}

if (( $# == 0 )); then
  echo "Usage: $0 <dice...>  e.g. $0 8d 2 3d6 d20 4d% 3d6+2" >&2
  exit 1
fi

# show help and exit
if (( $# == 1 )) && [[ $1 == "-h" || $1 == "--help" ]]; then
  help
  exit 0
fi

for tok in "$@"; do
  parse_token "$tok" || exit 2
done
