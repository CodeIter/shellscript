#!/usr/bin/env zsh
#
# snake.zsh - Snake in (almost) pure zsh.
#
# Only external command used: stty (terminal modes).  Everything else is zsh
# builtins / modules (zsh/datetime, zsh/zselect, optionally zsh/files).
# Needs a recent zsh (fractional `read -t`, EPOCHREALTIME) and a UTF-8 locale.

emulate zsh
zmodload zsh/datetime || { print -u2 "snake: zsh/datetime module is required"; exit 1 }

typeset -r VERSION=2.0.0
typeset -r SCRIPT=${0:t}

###############################################################################
# Configuration - global variables, every one can be overridden by a CLI flag
###############################################################################
typeset -i WIDTH=30             # board width in cells (a cell is 2 columns wide)
typeset -i HEIGHT=20            # board height in rows
typeset -F TICK=0.10            # seconds per move
typeset -i FIXED_SPEED=0        # 0 = key presses speed the game up (default)
                                # 1 = constant speed, keys never change the pace
typeset -i WRAP=1               # 1 = walls wrap around, 0 = walls kill
typeset -i LIVES=3              # lives per game
typeset -i MIN_LENGTH=3         # start length == minimum length
typeset -i GROW_BY=1            # segments gained per good emoji
typeset -i SHRINK_BY=1          # segments lost per shrink emoji
typeset -i POINTS=1             # score per good emoji

# Eat to grow
typeset -a GOOD_EMOJI=(
  🍅 🍎 🍓 🍑 🍌 🍉 🍇 🍒 🫐 🍐 🥑 🍍 🍊 🥭 🥝 🥥 🥕
)
# Eat to shrink (snake dies if it has no room left to shrink)
#   3rd entry = 🍋 + ZWJ + 🟩 (lime), written as escapes so it survives editors
typeset -a SHRINK_EMOJI=( 🍏 🍋 $'\U0001F34B\u200D\U0001F7E9' )
# Eat to die
#   1st entry = 🌶 + VS16 (hot pepper)
typeset -a KILL_EMOJI=( $'\U0001F336\uFE0F' 🫑 )

# Lifetime of each spawned emoji (seconds). When it runs out the emoji moves to
# another random cell and a new random emoji of that kind is picked. 0 = never.
typeset -F GOOD_TIMEOUT=10
typeset -F SHRINK_TIMEOUT=8
typeset -F KILL_TIMEOUT=5

# High score file (empty string disables saving)
typeset HIGHSCORE_FILE=${XDG_DATA_HOME:-$HOME/.local/share}/zsh-snake/highscore

# Look & feel (each cell is 2 terminal columns wide)
typeset -r ESC=$'\e'
typeset EMPTY_CELL="${ESC}[2m· ${ESC}[0m"
typeset SNAKE_BODY="${ESC}[42m  ${ESC}[0m"
typeset SNAKE_HEAD="${ESC}[102m  ${ESC}[0m"

###############################################################################
# Command line
###############################################################################
die() { print -u2 -- "$SCRIPT: $*"; print -u2 -- "Try '$SCRIPT --help'."; exit 2 }

usage() {
  local gt=$(( GOOD_TIMEOUT )) st=$(( SHRINK_TIMEOUT )) kt=$(( KILL_TIMEOUT ))
  print -r -- "$SCRIPT $VERSION - Snake in pure zsh

Usage: $SCRIPT [options]

Board & speed:
  -W, --width N           board width in cells                 (default $WIDTH)
  -H, --height N          board height in rows                 (default $HEIGHT)
  -t, --tick SECONDS      seconds per move (0.01-5)            (default $(( TICK )))
  -f, --fixed-speed       constant speed: key presses do NOT speed the game up
      --accelerate        key presses speed the game up        (default)
  -w, --wrap              walls wrap around                    (default)
  -n, --no-wrap           walls kill the snake

Rules:
  -l, --lives N           lives per game                       (default $LIVES)
  -m, --min-length N      start/minimum snake length           (default $MIN_LENGTH)
      --grow N            segments gained per good emoji       (default $GROW_BY)
      --shrink N          segments lost per shrink emoji       (default $SHRINK_BY)
      --points N          score per good emoji                 (default $POINTS)
      --good-timeout S    seconds before a grow emoji moves    (default ${gt%.})
      --shrink-timeout S  seconds before a shrink emoji moves  (default ${st%.})
      --kill-timeout S    seconds before a kill emoji moves    (default ${kt%.})
                          (a timeout of 0 means the emoji never moves)

Emoji (comma separated lists; an empty list disables that kind):
      --good LIST         eat to grow
      --shrink-food LIST  eat to shrink
      --kill-food LIST    eat to die

High score:
      --highscore-file F  file to store the high score
                          (default \$XDG_DATA_HOME/zsh-snake/highscore)
      --no-highscore      do not read or write a high score
      --reset-highscore   set the stored high score to 0 and exit

  -h, --help              show this help
  -v, --version           show version

Keys: arrows / wasd / hjkl move, p pause/resume, q quit.
After a game over: Enter restarts, q quits.
Options may also be written as --option=value."
}

# set_int VAR VALUE MIN MAX OPTION
set_int() {
  [[ $2 == <-> ]] || die "$5 expects an integer, got '$2'"
  (( $2 >= $3 && $2 <= $4 )) || die "$5 must be between $3 and $4, got $2"
  typeset -g $1=$2
}

# set_float VAR VALUE MIN MAX OPTION
set_float() {
  [[ $2 == (<->|<->.<->|.<->) ]] || die "$5 expects a number, got '$2'"
  (( $2 >= $3 && $2 <= $4 )) || die "$5 must be between $3 and $4, got $2"
  typeset -g $1=$2
}

# set_list VAR VALUE   (comma separated -> array)
set_list() {
  local -a items=( ${(s:,:)2} )
  set -A $1 "${items[@]}"
}

parse_args() {
  local -a args
  local a
  for a in "$@"; do                      # split --opt=value into two words
    if [[ $a == --*=* ]]; then args+=( "${a%%=*}" "${a#*=}" ); else args+=( "$a" ); fi
  done
  set -- "${args[@]}"

  while (( $# )); do
    a=$1; shift
    case $a in
      -h|--help)       usage; exit 0 ;;
      -v|--version)    print -r -- "$SCRIPT $VERSION"; exit 0 ;;
      -W|--width)      (( $# )) || die "$a needs a value"; set_int WIDTH      $1 10 80  $a; shift ;;
      -H|--height)     (( $# )) || die "$a needs a value"; set_int HEIGHT     $1 6  60  $a; shift ;;
      -l|--lives)      (( $# )) || die "$a needs a value"; set_int LIVES      $1 1  99  $a; shift ;;
      -m|--min-length) (( $# )) || die "$a needs a value"; set_int MIN_LENGTH $1 1  40  $a; shift ;;
      --grow)          (( $# )) || die "$a needs a value"; set_int GROW_BY    $1 1  50  $a; shift ;;
      --shrink)        (( $# )) || die "$a needs a value"; set_int SHRINK_BY  $1 1  50  $a; shift ;;
      --points)        (( $# )) || die "$a needs a value"; set_int POINTS     $1 0  999 $a; shift ;;
      -t|--tick)       (( $# )) || die "$a needs a value"; set_float TICK $1 0.01 5 $a; shift ;;
      --good-timeout)   (( $# )) || die "$a needs a value"; set_float GOOD_TIMEOUT   $1 0 3600 $a; shift ;;
      --shrink-timeout) (( $# )) || die "$a needs a value"; set_float SHRINK_TIMEOUT $1 0 3600 $a; shift ;;
      --kill-timeout)   (( $# )) || die "$a needs a value"; set_float KILL_TIMEOUT   $1 0 3600 $a; shift ;;
      -f|--fixed-speed)  FIXED_SPEED=1 ;;
      --accelerate|--no-fixed-speed) FIXED_SPEED=0 ;;
      -w|--wrap)         WRAP=1 ;;
      -n|--no-wrap)      WRAP=0 ;;
      --good)            (( $# )) || die "$a needs a value"; set_list GOOD_EMOJI   $1; shift ;;
      --shrink-food)     (( $# )) || die "$a needs a value"; set_list SHRINK_EMOJI $1; shift ;;
      --kill-food)       (( $# )) || die "$a needs a value"; set_list KILL_EMOJI   $1; shift ;;
      --highscore-file)  (( $# )) || die "$a needs a value"; HIGHSCORE_FILE=$1; shift ;;
      --no-highscore)    HIGHSCORE_FILE= ;;
      --reset-highscore) RESET_HS=1 ;;
      --) break ;;
      *)  die "unknown option: $a" ;;
    esac
  done

  (( MIN_LENGTH * 2 <= WIDTH )) || die "--min-length must be at most half of --width"
  (( $#GOOD_EMOJI )) || die "--good needs at least one emoji"
}

typeset -i RESET_HS=0
parse_args "$@"

###############################################################################
# High score (stored under $XDG_DATA_HOME)
###############################################################################
typeset -i hi=0 hi_saved=0 hi_start=0

if zmodload -F zsh/files b:zf_mkdir 2>/dev/null; then
  mkdirp() { zf_mkdir -p -- "$1" }
else
  mkdirp() { command mkdir -p -- "$1" }
fi

load_highscore() {
  local v
  [[ -n $HIGHSCORE_FILE && -r $HIGHSCORE_FILE ]] || return 0
  read -r v < $HIGHSCORE_FILE
  [[ $v == <-> ]] && hi=$v
  hi_saved=$hi
}

save_highscore() {
  [[ -n $HIGHSCORE_FILE ]] && (( hi > hi_saved )) || return 0
  [[ -d ${HIGHSCORE_FILE:h} ]] || mkdirp ${HIGHSCORE_FILE:h} 2>/dev/null
  { print -r -- $hi >| $HIGHSCORE_FILE } 2>/dev/null && hi_saved=$hi
}

if (( RESET_HS )); then
  [[ -n $HIGHSCORE_FILE ]] || die "--reset-highscore conflicts with --no-highscore"
  mkdirp ${HIGHSCORE_FILE:h} 2>/dev/null
  { print -r -- 0 >| $HIGHSCORE_FILE } 2>/dev/null || die "cannot write $HIGHSCORE_FILE"
  print "High score reset ($HIGHSCORE_FILE)"
  exit 0
fi

###############################################################################
# Terminal checks
###############################################################################
[[ -t 0 && -t 1 ]] || die "needs an interactive terminal"
{
  local rows cols
  read -r rows cols < <(stty size 2>/dev/null)
  (( rows )) || { rows=$LINES cols=$COLUMNS }
  if (( rows && cols && (rows < HEIGHT + 4 || cols < 2 * WIDTH + 2) )); then
    die "terminal too small: need $(( 2 * WIDTH + 2 ))x$(( HEIGHT + 4 )), have ${cols}x${rows}"
  fi
}

if zmodload zsh/zselect 2>/dev/null; then
  nap() { local -i cs=$(( $1 * 100 )); zselect -t $cs; return 0 }   # sleep, builtin only
else
  nap() { sleep $1 }
fi

###############################################################################
# Game state
###############################################################################
typeset -i score=0 lives=0 running=1 quit=0 gameover=0 won=0
typeset -i dx=1 dy=0 ldx=1 ldy=0 pending_grow=0
typeset end_reason= buf=

# Three emoji are on the board at all times, one per kind:
#   kind 1 = grow, kind 2 = shrink, kind 3 = kill
typeset -ia fx fy                         # position (0 = not on board)
typeset -a  fe fexp                        # emoji shown / EPOCHREALTIME it moves (0 = never)
fx=( 0 0 0 ) fy=( 0 0 0 ) fe=( '' '' '' ) fexp=( 0 0 0 )
typeset -ra kind_pool=( GOOD_EMOJI SHRINK_EMOJI KILL_EMOJI )
typeset -ra kind_tmo=( GOOD_TIMEOUT SHRINK_TIMEOUT KILL_TIMEOUT )
typeset -ia sx sy              # snake segments, tail = index 1, head = last
typeset -A occ                 # occupied cells "x_y" -> 1  (O(1) collisions)
typeset -F next_t remaining

typeset -r HELP="arrows/wasd/hjkl move   p pause   q quit"
typeset -i FOOT_ROW=$(( HEIGHT + 4 ))

###############################################################################
# Rendering - only changed cells are redrawn (absolute cursor positioning,
# so emoji of odd widths can never shift the rest of the board)
###############################################################################
flush()    { print -rn -- "$buf"; buf= }
msg()      { buf+="${ESC}[${FOOT_ROW};1H${ESC}[K$1" }
put_cell() { buf+="${ESC}[$(( $2 + 2 ));$(( 2 * $1 ))H$3" }          # x y string
put_emoji() {                                                         # x y emoji
  local -i r=$(( $2 + 2 )) c=$(( 2 * $1 ))
  buf+="${ESC}[${r};${c}H  ${ESC}[${r};${c}H$3"
}

draw_header() {
  local hearts=${(l:$lives::♥:)}
  buf+="${ESC}[1;1H${ESC}[K${ESC}[1mScore${ESC}[0m $score  ${ESC}[1mBest${ESC}[0m $hi  "
  buf+="${ESC}[1mLives${ESC}[0m ${ESC}[31m${hearts}${ESC}[0m  ${ESC}[1mLength${ESC}[0m ${#sx}"
}

draw_all() {
  local -i x y i n=$(( 2 * WIDTH ))
  local row= wcol hch vch hl
  if (( WRAP )); then wcol="${ESC}[2;36m" hch=┄ vch=┆; else wcol="${ESC}[1;37m" hch=─ vch=│; fi
  repeat $n hl+=$hch
  repeat $WIDTH row+=$EMPTY_CELL

  buf+="${ESC}[2J"
  draw_header
  buf+="${ESC}[2;1H${wcol}┌${hl}┐${ESC}[0m"
  for (( y = 1; y <= HEIGHT; y++ )); do
    buf+="${ESC}[$(( y + 2 ));1H${wcol}${vch}${ESC}[0m${row}"
    buf+="${ESC}[$(( y + 2 ));$(( n + 2 ))H${wcol}${vch}${ESC}[0m"
  done
  buf+="${ESC}[$(( HEIGHT + 3 ));1H${wcol}└${hl}┘${ESC}[0m"

  for (( i = 1; i < $#sx; i++ )); do put_cell $sx[i] $sy[i] $SNAKE_BODY; done
  put_cell $sx[-1] $sy[-1] $SNAKE_HEAD
  for (( i = 1; i <= 3; i++ )); do
    (( fx[i] )) && put_emoji $fx[i] $fy[i] $fe[i]
  done
  msg $HELP
}

###############################################################################
# Snake & food
###############################################################################
reset_snake() {
  local -i k cx=$(( WIDTH / 2 )) cy=$(( (HEIGHT + 1) / 2 ))
  sx=() sy=() occ=()
  for (( k = 0; k < MIN_LENGTH; k++ )); do
    sx+=$(( cx - MIN_LENGTH + 1 + k )); sy+=$cy
    occ[$(( cx - MIN_LENGTH + 1 + k ))_$cy]=1
  done
  dx=1 dy=0 ldx=1 ldy=0 pending_grow=0
}

remove_tail() {
  unset "occ[${sx[1]}_${sy[1]}]"
  put_cell $sx[1] $sy[1] $EMPTY_CELL
  sx[1]=() sy[1]=()
}

is_food() {
  local -i k
  for (( k = 1; k <= 3; k++ )); do (( fx[k] == $1 && fy[k] == $2 )) && return 0; done
  return 1
}

# find_free: puts a random free cell "x y" in REPLY (fails if the board is full)
find_free() {
  local -i x y t n
  local -a free
  for (( t = 0; t < 64; t++ )); do                       # cheap: random probing
    (( x = RANDOM % WIDTH + 1, y = RANDOM % HEIGHT + 1 ))
    if (( ! ${+occ[${x}_${y}]} )) && ! is_food $x $y; then REPLY="$x $y"; return 0; fi
  done
  for (( y = 1; y <= HEIGHT; y++ )); do                  # fallback: full scan
    for (( x = 1; x <= WIDTH; x++ )); do
      (( ${+occ[${x}_${y}]} )) || is_food $x $y || free+=( "$x $y" )
    done
  done
  (( n = $#free )) || return 1
  REPLY=${free[RANDOM % n + 1]}
}

# spawn_kind K: (re)place the emoji of kind K on a random free cell, picking a
# fresh random emoji of that kind and (re)starting its timeout.
spawn_kind() {
  local -i k=$1
  local nm=${kind_pool[k]} tn=${kind_tmo[k]} tv
  local -a pool=( "${(@P)nm}" )
  tv=${(P)tn}
  fexp[k]=0
  if (( $#pool )) && find_free; then      # old cell still counts as taken => "another" place
    fx[k]=${REPLY% *} fy[k]=${REPLY#* }
    fe[k]=${pool[RANDOM % $#pool + 1]}
    (( tv > 0 )) && fexp[k]=$(( EPOCHREALTIME + tv ))
    put_emoji $fx[k] $fy[k] $fe[k]
  else
    fx[k]=0 fy[k]=0 fe[k]=
  fi
}

# expire_food: move every emoji whose timeout ran out
expire_food() {
  local -i k
  for (( k = 1; k <= 3; k++ )); do
    (( fx[k] && fexp[k] > 0 && EPOCHREALTIME >= fexp[k] )) || continue
    put_cell $fx[k] $fy[k] $EMPTY_CELL
    spawn_kind $k
  done
}

# shift_expiry SECONDS: give the emoji back time spent paused / waiting
shift_expiry() {
  local -i k
  for (( k = 1; k <= 3; k++ )); do
    (( fexp[k] > 0 )) && fexp[k]=$(( fexp[k] + $1 ))
  done
}

new_round() {                      # fresh snake + one emoji of each kind
  reset_snake
  fx=( 0 0 0 ) fy=( 0 0 0 ) fe=( '' '' '' ) fexp=( 0 0 0 )
  draw_all
  spawn_kind 1; spawn_kind 2; spawn_kind 3
}

drain_input() { local junk; while read -t 0 -k 1 junk; do :; done }

lose_life() {                      # lose_life "reason"
  (( lives-- ))
  if (( lives <= 0 )); then
    gameover=1 running=0 end_reason=$1
    return
  fi
  (( score /= 2 ))
  new_round
  msg "💥 $1  -  lives left: $lives, score halved"
  flush
  local t0=$EPOCHREALTIME
  nap 1.5
  drain_input
  msg $HELP
  shift_expiry $(( EPOCHREALTIME - t0 ))
  (( next_t = EPOCHREALTIME + TICK ))
}

###############################################################################
# One game step
###############################################################################
step() {
  local -i nx ny g k ate=0 n
  local rm

  expire_food

  (( nx = sx[-1] + dx, ny = sy[-1] + dy ))
  if (( WRAP )); then
    (( nx = (nx - 1 + WIDTH) % WIDTH + 1, ny = (ny - 1 + HEIGHT) % HEIGHT + 1 ))
  elif (( nx < 1 || nx > WIDTH || ny < 1 || ny > HEIGHT )); then
    lose_life "You hit the wall"; return
  fi
  ldx=dx ldy=dy

  for (( k = 1; k <= 3; k++ )); do
    (( nx == fx[k] && ny == fy[k] )) && { ate=k; break }
  done
  (( g = pending_grow + (ate == 1) * GROW_BY ))

  rm=${nx}_${ny}
  if (( ${+occ[$rm]} )); then
    # stepping onto the tail cell is fine, it moves away (unless we are growing)
    if (( g > 0 || nx != sx[1] || ny != sy[1] )); then
      lose_life "You bit yourself"; return
    fi
  fi
  if (( ate == 3 )); then
    lose_life "Poisoned by ${fe[3]}"; return
  fi

  # --- move: old head becomes body, tail moves (or stays while growing)
  put_cell $sx[-1] $sy[-1] $SNAKE_BODY
  (( pending_grow += (ate == 1) * GROW_BY ))
  if (( pending_grow > 0 )); then (( pending_grow-- )); else remove_tail; fi
  sx+=$nx sy+=$ny
  occ[$rm]=1
  put_cell $nx $ny $SNAKE_HEAD

  case $ate in
    1) (( score += POINTS, score > hi )) && hi=score
       spawn_kind 1
       draw_header ;;
    2) spawn_kind 2
       if (( $#sx <= MIN_LENGTH )); then
         lose_life "No room left to shrink"; return
       fi
       (( n = SHRINK_BY < $#sx - MIN_LENGTH ? SHRINK_BY : $#sx - MIN_LENGTH ))
       repeat $n remove_tail
       draw_header ;;
  esac

  if (( $#sx >= WIDTH * HEIGHT )); then won=1 running=0; fi
}

###############################################################################
# Input
###############################################################################
pause_game() {
  local k t0=$EPOCHREALTIME
  msg "⏸  PAUSED - p resumes, q quits"
  flush
  while read -k 1 k; do
    [[ $k == [pP] ]] && break
    [[ $k == [qQ] ]] && { quit=1; break }
  done
  msg $HELP
  flush
  shift_expiry $(( EPOCHREALTIME - t0 ))
  (( next_t = EPOCHREALTIME + TICK ))
}

handle_key() {
  local key=$1 rest=
  if [[ $key == $ESC ]]; then            # arrow keys: ESC [ A  or  ESC O A
    read -t 0.02 -k 2 rest
    key+=$rest
  fi
  # a turn is judged against the direction of the last move, never a reversal
  case $key in
    [wWkK]|$'\e[A'|$'\eOA') (( ldy == 0 )) && { dx=0 dy=-1 } ;;
    [sSjJ]|$'\e[B'|$'\eOB') (( ldy == 0 )) && { dx=0 dy=1 } ;;
    [aAhH]|$'\e[D'|$'\eOD') (( ldx == 0 )) && { dx=-1 dy=0 } ;;
    [dDlL]|$'\e[C'|$'\eOC') (( ldx == 0 )) && { dx=1 dy=0 } ;;
    [pP]) pause_game ;;
    [qQ]) quit=1 ;;
  esac
}

###############################################################################
# Terminal setup / teardown
###############################################################################
typeset saved_stty=
typeset -i tty_on=0

setup_tty() {
  saved_stty=$(stty -g)
  stty -echo -icanon min 1 time 0
  print -rn -- "${ESC}[?1049h${ESC}[?25l${ESC}[?7l${ESC}[2J"   # alt screen, no cursor, no autowrap
  tty_on=1
}

restore_tty() {
  (( tty_on )) || return 0
  tty_on=0
  print -rn -- "${ESC}[0m${ESC}[?7h${ESC}[?25h${ESC}[?1049l"
  stty "$saved_stty" 2>/dev/null
}

cleanup() { restore_tty; save_highscore }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

###############################################################################
# Main
###############################################################################
play() {                           # one game, until game over / win / quit
  score=0 lives=$LIVES won=0 gameover=0 running=1 end_reason=
  hi_start=$hi
  new_round
  if (( first_game )); then
    local t0=$EPOCHREALTIME
    first_game=0
    msg "Press any key to start (q quits)"
    flush
    read -k 1 key
    [[ $key == [qQ] ]] && { quit=1; return }
    msg $HELP
    flush
    shift_expiry $(( EPOCHREALTIME - t0 ))
  fi

  (( next_t = EPOCHREALTIME + TICK ))
  while (( running && ! quit )); do
    if (( FIXED_SPEED )); then
      # constant pace: collect keys until the tick deadline, then move
      while (( (remaining = next_t - EPOCHREALTIME) > 0.002 && ! quit )); do
        read -t $remaining -k 1 key && handle_key $key
      done
      (( next_t += TICK ))
    else
      # default: a key press ends the wait early, so mashing keys speeds you up
      read -t $TICK -k 1 key && handle_key $key
    fi
    (( quit )) && return
    step
    flush
    (( EPOCHREALTIME > next_t )) && (( next_t = EPOCHREALTIME ))   # no catch-up bursts
  done
}

game_over_prompt() {               # Enter = play again, q = quit
  local k text
  save_highscore
  if (( won )); then text="🏆 You filled the whole board!"; else text="💀 Game over: $end_reason."; fi
  (( score > hi_start )) && text+=" 🎉 New high score!"
  draw_header
  msg "${ESC}[1m${text}${ESC}[0m Score $score, best $hi.  ${ESC}[1mEnter${ESC}[0m = play again, ${ESC}[1mq${ESC}[0m = quit"
  flush
  nap 0.6; drain_input                       # ignore keys still being mashed
  while read -k 1 k; do
    case $k in
      $'\n'|$'\r') return ;;
      [qQ]) quit=1; return ;;
    esac
  done
  quit=1                                     # stdin closed
}

load_highscore
typeset -i first_game=1
lives=$LIVES
setup_tty
while true; do
  play
  (( quit )) && break
  game_over_prompt
  (( quit )) && break
done

restore_tty
save_highscore
print "Bye!  Last score: $score   High score: $hi"
exit 0
