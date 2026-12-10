#!/usr/bin/env zsh
# fs-adventure.zsh: a text adventure where the filesystem is the world.
# Rooms are directories, exits are subdirectories, items are files.
#
# Data lives in $XDG_DATA_HOME/fs-adventure (default ~/.local/share/fs-adventure):
#   worlds/<name>/rooms/   the map (directories) and items (*.txt files)
#   worlds/<name>/bag/     your inventory
#   worlds/<name>/state    where you are standing (relative to rooms/)
#   worlds/<name>/seed     the $RANDOM seed the world was generated from
#   worlds/<name>/saves/   save slots (*.tgz)

setopt EXTENDED_GLOB PIPE_FAIL
zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
zmodload -F zsh/stat b:zstat

readonly VERSION=2.0.0
readonly PROG=${0:t}

if [[ $XDG_DATA_HOME == /* ]]; then
  readonly DATA_HOME=$XDG_DATA_HOME
else
  readonly DATA_HOME=$HOME/.local/share
fi
readonly BASE=${FS_ADVENTURE_DIR:-$DATA_HOME/fs-adventure}
readonly WORLDS=$BASE/worlds

# Per-world globals, set by use_world
typeset -g WORLD_NAME WORLD ROOMS BAG SAVES here
typeset -gi won=0

###############################################################################
# Small helpers
###############################################################################

err()  { print -u2 -r -- "$PROG: $*" }
die()  { err "$@"; exit 1 }
usage_error() { err "$@"; print -u2 "Try '$PROG --help'."; exit 2 }

valid_world_name() { [[ $1 == [A-Za-z0-9][A-Za-z0-9_-](#c0,31) ]] }
valid_slot()       { [[ $1 == [A-Za-z0-9_-](#c1,32) ]] }
valid_name()       { [[ -n $1 && $1 != */* && $1 != .* ]] }

world_exists() { [[ -d $WORLDS/$1/rooms ]] }

use_world() {
  WORLD_NAME=$1
  WORLD=$WORLDS/$1
  ROOMS=$WORLD/rooms
  BAG=$WORLD/bag
  SAVES=$WORLD/saves
}

# Only ever delete things that live inside $WORLDS.
remove_dir() {
  [[ -n $WORLDS && $1 == $WORLDS/?* ]] || return 1
  rm -rf -- $1
}

confirm() {
  local ans
  read -r "ans?$1 [y/N] " || { print; return 1 }
  [[ $ans == [yY]* ]]
}

# Fisher-Yates shuffle: shuffle a b c  ->  result in the array $reply
shuffle() {
  local -a a=( "$@" )
  local i j t
  for (( i = ${#a}; i > 1; i-- )); do
    j=$(( RANDOM % i + 1 ))
    t=$a[i]; a[i]=$a[j]; a[j]=$t
  done
  reply=( "${a[@]}" )
}

fmt_mtime() {  # fmt_mtime <file>  ->  REPLY
  local -a st
  zstat -A st +mtime -- $1 2>/dev/null || { REPLY="-"; return }
  strftime -s REPLY '%Y-%m-%d %H:%M' $st[1]
}

###############################################################################
# World generator ($RANDOM based)
###############################################################################

# Write an item file. Hidden items are dotfiles revealed by the "search" command.
_put() {  # _put <dir> <name> <text> <hidden 0|1>
  local file=$1/$2.txt
  (( $4 )) && file=$1/.h.$2.txt
  print -r -- $3 > $file
}

# generate_world <dir>: populate <dir>/rooms with a random, always-solvable map.
generate_world() {
  local root=$1 rooms=$1/rooms
  # zsh seeds RANDOM randomly at startup; mix in time and pid for good measure
  local seed=${FS_ADVENTURE_SEED:-$(( (((RANDOM << 15) | RANDOM) ^ EPOCHSECONDS ^ $$) & 0x7fffffff ))}
  [[ $seed == <-> ]] || { err "FS_ADVENTURE_SEED must be a number"; return 1 }
  RANDOM=$seed

  local -a pool=( library kitchen cellar attic armory chapel garden crypt study
                  vault tower dungeon greenhouse observatory forge cave gallery
                  pantry laboratory balcony cistern shrine workshop )
  shuffle $pool; pool=( $reply )

  local -i n=$(( 8 + RANDOM % 5 ))   # 8..12 rooms including the hall
  local -a name=( hall ${pool[1,n-1]} ) rpath=( hall ) depth=( 0 ) kids=( 0 )
  local -i i j

  # --- build the tree. Rooms are numbered in creation order, so a room's
  #     index is always greater than its parent's: that makes puzzles solvable.
  for (( i = 2; i <= n; i++ )); do
    while true; do
      j=$(( RANDOM % (i - 1) + 1 ))
      (( ${kids[j]} < 3 && ${depth[j]} < 3 )) && break
    done
    rpath[i]=${rpath[j]}/${name[i]}
    depth[i]=$(( ${depth[j]} + 1 ))
    kids[j]=$(( ${kids[j]} + 1 ))
    kids[i]=0
  done
  mkdir -p -- $rooms/${^rpath} || return 1

  # --- the treasure lives in the deepest room
  local -i tr=2
  for (( i = 2; i <= n; i++ )); do (( ${depth[i]} >= ${depth[tr]} )) && tr=$i; done
  print -r -- "The golden idea: a single line of zsh that does exactly what you meant." \
    > $rooms/${rpath[tr]}/golden-idea.txt

  # --- locks: the treasure room plus 1-2 other rooms
  local -a locked=( $tr )
  local -i extra=$(( 1 + RANDOM % 2 ))
  while (( ${#locked} < extra + 1 )); do
    j=$(( RANDOM % (n - 1) + 2 ))
    (( ${locked[(Ie)$j]} )) || locked+=( $j )
  done

  local -a colors; shuffle rusty brass silver iron bone jade copper obsidian; colors=( $reply )
  local -A hint            # room index -> 1 when it holds a hidden item
  local -i L kr hide a b code
  local c item
  for L in $locked; do
    kr=$(( RANDOM % (L - 1) + 1 ))      # always created before L, never behind it
    hide=$(( RANDOM % 3 == 0 ))
    (( hide )) && hint[$kr]=1
    if (( RANDOM % 2 )); then
      c=${colors[1]}; colors=( ${colors[2,-1]} ); item=$c-key
      _put $rooms/${rpath[kr]} $item "A $c key, heavy and cold. It must open some door." $hide
      print -r -- "key:$item.txt" > $rooms/${rpath[L]}/.locked
    else
      code=$(( 100 + RANDOM % 900 ))
      a=$(( 1 + RANDOM % (code - 1) )); b=$(( code - a ))
      if (( RANDOM % 2 )); then
        _put $rooms/${rpath[kr]} note-${name[L]} "A crumpled note: 'The ${name[L]} keypad takes the number $code.'" $hide
      else
        _put $rooms/${rpath[kr]} note-${name[L]} "A crumpled note: 'The ${name[L]} keypad wants $a plus $b.'" $hide
      fi
      print -r -- "code:$code" > $rooms/${rpath[L]}/.locked
    fi
  done

  # --- a hint pointing at the treasure
  kr=$(( RANDOM % (tr - 1) + 1 ))
  _put $rooms/${rpath[kr]} note-treasure "A note: 'The golden idea waits in the ${name[tr]}.'" 0

  # --- scattered clutter (each item exists once, so names never collide)
  local -a junk=(
    "bread|Stale bread, but still edible."
    "candle|A half-burnt candle. It smells of tallow."
    "coin|A tarnished coin with a face you don't recognise."
    "lantern|A dented lantern with no oil left."
    "spoon|A silver spoon, engraved with a tiny 'Z'."
    "feather|A long black feather."
    "dagger|A blunt ceremonial dagger."
    "vase|A cracked vase. Nothing inside but dust."
    "mirror|A hand mirror. Your reflection looks tired."
    "bell|A small brass bell. It rings with a thin note."
    "scroll|A blank scroll that smells faintly of lemon."
    "ring|A plain ring, a size too small."
    "button|A single mother-of-pearl button."
    "map-scrap|A torn map scrap. It only shows a very large X."
  )
  shuffle $junk; junk=( $reply )
  local -i m=$(( 5 + RANDOM % 5 )) k
  local entry
  for (( k = 1; k <= m; k++ )); do
    entry=${junk[k]}
    j=$(( RANDOM % n + 1 )); hide=$(( RANDOM % 5 == 0 ))
    (( hide )) && hint[$j]=1
    _put $rooms/${rpath[j]} ${entry%%|*} ${entry#*|} $hide
  done

  # --- descriptions
  local -a adj=( dusty damp silent cold cramped echoing moonlit musty drafty gloomy )
  local -a feel=( "Cobwebs hang from every corner." "Something drips in the dark."
                  "The floorboards groan underfoot." "A faint draft stirs old papers."
                  "The air smells of candle smoke." "Strange scratches mark the walls." )
  local art text
  for (( i = 1; i <= n; i++ )); do
    if (( i == 1 )); then
      text="A dusty hall. Doors and passages lead deeper into the house."
    else
      c=${adj[RANDOM % ${#adj} + 1]}
      [[ $c == [aeiou]* ]] && art=An || art=A
      text="$art $c ${name[i]}. ${feel[RANDOM % ${#feel} + 1]}"
    fi
    (( ${+hint[$i]} )) && text+=" Something glints in the shadows."
    print -r -- $text > $rooms/${rpath[i]}/.desc
  done

  print -r -- $seed > $root/seed
  print -r -- hall  > $root/state
}

# build_world <name>: build atomically (a half-built world never shows up)
build_world() {
  local name=$1 dir=$WORLDS/$1 tmp=$WORLDS/.build.$1.$$
  mkdir -p -- $tmp/rooms $tmp/bag $tmp/saves || return 1
  if generate_world $tmp && mv -- $tmp $dir; then
    return 0
  fi
  remove_dir $tmp
  return 1
}

# rebuild_world <name> [keep-saves]
rebuild_world() {
  local name=$1 keep=$2 dir=$WORLDS/$1 stash=
  if [[ -n $keep && -d $dir/saves ]]; then
    stash=$WORLDS/.saves.$name.$$
    mv -- $dir/saves $stash || return 1
  fi
  remove_dir $dir
  if build_world $name; then
    [[ -n $stash ]] && { remove_dir $dir/saves; mv -- $stash $dir/saves }
    return 0
  fi
  [[ -n $stash ]] && { mkdir -p -- $dir; mv -- $stash $dir/saves }
  return 1
}

world_rooms() {  # -> REPLY
  local -a r=( $WORLDS/$1/rooms/**/*(/N) )
  REPLY=$(( ${#r} + 1 ))
}

announce_built() {
  world_rooms $1
  print "World '$1' built: $REPLY rooms, seed $(<$WORLDS/$1/seed)."
}

###############################################################################
# In-game state, saving and loading
###############################################################################

write_state() { print -r -- ${here#"$ROOMS"/} > $WORLD/state }

read_state() {
  local rel
  [[ -r $WORLD/state ]] && rel=$(<$WORLD/state)
  if [[ -n $rel && $rel != *..* && -d $ROOMS/$rel ]]; then
    here=$ROOMS/$rel
  else
    here=$ROOMS/hall
  fi
}

list_saves() {
  local -a files=( $SAVES/*.tgz(.NOm) )
  if (( ! ${#files} )); then
    print "No saved games."
    return
  fi
  print "Saved games:"
  local f
  for f in $files; do
    fmt_mtime $f
    print "  ${f:t:r}  ($REPLY)"
  done
}

save_game() {
  local slot=${1:-quicksave}
  valid_slot $slot || { print "Slot names use letters, digits, '_' and '-' (max 32)."; return }
  mkdir -p -- $SAVES
  write_state
  if tar -C $WORLD -czf $SAVES/$slot.tgz rooms bag state; then
    print "Game saved to slot '$slot'."
  else
    print "The save failed."
  fi
}

load_game() {
  local slot=${1:-quicksave} file
  valid_slot $slot || { print "Slot names use letters, digits, '_' and '-' (max 32)."; return }
  file=$SAVES/$slot.tgz
  if [[ ! -f $file ]]; then
    print "No save in slot '$slot'."
    list_saves
    return
  fi
  if tar -tzf $file | grep -Eq '^/|(^|/)\.\.(/|$)'; then
    print "That save looks unsafe; refusing to load it."
    return
  fi
  local tmp=$WORLD/.restore.$$
  mkdir -p -- $tmp
  if ! tar -C $tmp -xzf $file || [[ ! -d $tmp/rooms || ! -d $tmp/bag || ! -f $tmp/state ]]; then
    print "That save is damaged."
    remove_dir $tmp
    return
  fi
  remove_dir $ROOMS; remove_dir $BAG; rm -f -- $WORLD/state
  mv -- $tmp/rooms $ROOMS && mv -- $tmp/bag $BAG && mv -- $tmp/state $WORLD/state
  remove_dir $tmp
  read_state
  won=0
  print "Loaded slot '$slot'."
  show_room
}

# Destroy the current world and generate a brand new one (saves are kept).
destroy_game() {
  print -P "%F{red}This destroys '$WORLD_NAME' and builds a new random world. Saves are kept.%f"
  if ! confirm "Destroy and rebuild?"; then
    print "The world holds together, for now."
    return
  fi
  rebuild_world $WORLD_NAME keep || { print "Rebuilding failed."; return }
  read_state; won=0
  print "The walls crumble to dust... and reassemble into somewhere new."
  show_room
}

###############################################################################
# Game commands
###############################################################################

# resolve <dir> <name>: find a file by name, with or without .txt -> REPLY
resolve() {
  local -a m=( $1/$2(.N) $1/$2.txt(.N) )
  (( ${#m} )) || return 1
  REPLY=${m[1]:t}
}

# resolve_exit <name>: exact subdirectory name, or a unique prefix -> REPLY
resolve_exit() {
  if [[ -d $here/$1 ]]; then REPLY=$1; return 0; fi
  local -a m=( $here/$1*(/N:t) )
  (( ${#m} == 1 )) || return 1
  REPLY=${m[1]}
}

show_room() {
  local -a items=( $here/*(.N:t:r) ) exits=( $here/*(/N:t) ) shown
  local e trail=${here#"$ROOMS"/}
  for e in $exits; do
    if [[ -r $here/$e/.locked ]]; then
      [[ $(<$here/$e/.locked) == code:* ]] && shown+=( "$e [keypad]" ) || shown+=( "$e [locked]" )
    else
      shown+=( $e )
    fi
  done

  print -P "%B%F{yellow}== ${trail//\// > } ==%f%b"
  [[ -r $here/.desc ]] && print -r -- "$(<$here/.desc)"
  (( ${#items} )) && print "You see: ${(j:, :)items}"
  (( ${#shown} )) && print "Exits: ${(j:, :)shown}"
  (( ${#items} + ${#shown} )) || print "Nothing else here."
}

# try_unlock <exit> [code]: 0 if the way is open afterwards
try_unlock() {
  local target=$here/$1 lock kind val
  lock=$(<$target/.locked)
  kind=${lock%%:*}; val=${lock#*:}
  case $kind in
    key)
      if [[ -e $BAG/$val ]]; then
        rm -f -- $target/.locked
        print "The ${val:r} turns with a click. The lock falls open."
      else
        print "The door is locked. You need a key."
        return 1
      fi ;;
    code)
      if [[ -z $2 ]]; then
        print "A keypad guards the door. Try: unlock $1 <code>"
        return 1
      elif [[ $2 == "$val" ]]; then
        rm -f -- $target/.locked
        print "The keypad chirps and the door swings open."
      else
        print "The keypad buzzes angrily. Wrong code."
        return 1
      fi ;;
    *) rm -f -- $target/.locked ;;
  esac
}

go_to() {
  resolve_exit $1 || { print "You can't go that way."; return }
  local ex=$REPLY
  if [[ -e $here/$ex/.locked ]]; then
    try_unlock $ex || return
  fi
  here=$here/$ex
  write_state
  show_room
}

unlock_cmd() {
  if [[ -z $1 ]]; then print "Unlock what?"; return; fi
  resolve_exit $1 || { print "There is no '$1' to unlock."; return }
  local ex=$REPLY
  if [[ ! -e $here/$ex/.locked ]]; then
    print "The $ex is not locked."
    return
  fi
  try_unlock $ex $2
}

back() {
  if [[ ${here:h} == $ROOMS ]] && [[ $here == $ROOMS/hall ]]; then
    print "Nothing lies beyond the hall."
    return
  fi
  here=${here:h}
  write_state
  show_room
}

take_item() {
  if ! resolve $here $1; then
    print "There is no $1 here."
    return
  fi
  local name=$REPLY
  mv -- $here/$name $BAG/
  print "Taken: ${name:r}"
  if [[ $name == golden-idea.txt ]]; then
    print -P "%B%F{yellow}You lift the golden idea. Somewhere, a shell prompt smiles. You win!%f%b"
    print "(For a new adventure run: $PROG --reset $WORLD_NAME, or play on and type 'destroy'.)"
    won=1
  fi
}

drop_item() {
  if ! resolve $BAG $1; then
    print "You aren't carrying $1."
    return
  fi
  mv -- $BAG/$REPLY $here/
  print "Dropped: ${REPLY:r}"
}

read_item() {
  local dir
  if resolve $here $1; then dir=$here
  elif resolve $BAG $1; then dir=$BAG
  else print "There is no $1 to read."; return
  fi
  print -r -- "$(<$dir/$REPLY)"
}

search_room() {
  local -a hidden=( $here/.h.*(.N) )
  if (( ! ${#hidden} )); then
    print "You search carefully but find nothing."
    return
  fi
  local f base
  for f in $hidden; do
    base=${f:t}; base=${base#.h.}
    mv -- $f $here/$base
    print "You find: ${base%.txt}"
  done
}

show_inventory() {
  local -a items=( $BAG/*(.N:t:r) )
  if (( ${#items} )); then
    print "You are carrying: ${(j:, :)items}"
  else
    print "Your bag is empty."
  fi
}

show_help() {
  cat <<'EOF'
Commands:
  look (l)               describe the room again
  go <exit>              walk into an exit (a unique prefix is enough)
  back (b)               return to the parent room
  take <item>            pick up an item
  drop <item>            put an item down in this room
  read <item>            read an item here or in your bag
  search (s)             look for hidden items
  unlock <exit> [code]   open a locked door (with a key or a keypad code)
  inv (i)                show what you're carrying
  save [slot]            save the game (default slot: quicksave)
  load [slot]            load a saved game
  saves                  list save slots
  destroy                destroy this world and build a new random one
  help (h, ?)            show this list
  quit (q)               leave the game (your position is remembered)
EOF
}

###############################################################################
# Game loop
###############################################################################

with_arg() {  # with_arg <usage-message> <function> <arg>
  local msg=$1 fn=$2; shift 2
  if valid_name "$1"; then $fn "$1"; else print -r -- $msg; fi
}

# Line-editor tweaks for the prompt: Ctrl-D on an empty line quits, Tab does nothing.
_fsa_eof() { if [[ -z $BUFFER ]]; then zle send-break; else zle delete-char; fi }
_setup_zle() {
  zmodload zsh/zle 2>/dev/null || return
  zle -N _fsa_eof
  bindkey '^D' _fsa_eof
  bindkey '^I' redisplay
  typeset -g _zle_ready=1
}

read_command() {  # sets $line; non-zero on EOF / Ctrl-C
  line=
  if [[ -t 0 ]]; then
    (( ${+_zle_ready} )) || _setup_zle
    vared -h -p '%F{green}>%f ' line || return 1
    [[ -n $line ]] && print -rs -- $line
  else
    read -r line
  fi
}

play_world() {
  use_world $1
  trap 'print; write_state; exit 130' INT TERM
  read_state

  print -P "%B%F{cyan}The Filesystem Adventure%f%b  world: $WORLD_NAME  (type 'help' for commands)"
  [[ -e $BAG/golden-idea.txt ]] && print "You already hold the golden idea. Type 'destroy' for a new world."
  show_room

  local line cmd arg
  local -a words
  while (( ! won )) && read_command; do
    words=( ${=line} )
    cmd=${words[1]:l}
    arg=${${(j: :)words[2,-1]}:l}; arg=${arg// /-}

    case $cmd in
      look|l)         show_room ;;
      go|enter)       with_arg "Go where?" go_to $arg ;;
      back|b)         back ;;
      take|get)       with_arg "Take what?" take_item $arg ;;
      drop)           with_arg "Drop what?" drop_item $arg ;;
      read|examine|x) with_arg "Read what?" read_item $arg ;;
      search|s)       search_room ;;
      unlock|open)    unlock_cmd ${words[2]:l} ${words[3]} ;;
      inv|i)          show_inventory ;;
      save)           save_game ${words[2]} ;;
      load)           load_game ${words[2]} ;;
      saves)          list_saves ;;
      destroy)        destroy_game ;;
      help|h|'?')     show_help ;;
      quit|q|exit)    print "Goodbye."; break ;;
      '')             ;;
      *)              print "I don't understand '$cmd'. Type 'help'." ;;
    esac
  done
  write_state
}

###############################################################################
# World management (CLI + interactive menu)
###############################################################################

list_worlds() {  # prints a numbered table; returns 1 if there are no worlds
  local -a worlds=( $WORLDS/*(/N:t) )
  if (( ! ${#worlds} )); then
    print "No worlds yet."
    return 1
  fi
  local w seed played rooms i=0
  local -a sv
  for w in $worlds; do
    world_rooms $w; rooms=$REPLY
    seed=?; [[ -r $WORLDS/$w/seed ]] && seed=$(<$WORLDS/$w/seed)
    sv=( $WORLDS/$w/saves/*.tgz(N) )
    fmt_mtime $WORLDS/$w/state; played=$REPLY
    printf '%3d) %-20s %2d rooms  seed %-10s saves %d  last played %s\n' \
      $(( ++i )) $w $rooms $seed ${#sv} $played
  done
}

delete_world() {
  world_exists $1 || { err "world '$1' does not exist"; return 1 }
  remove_dir $WORLDS/$1 && print "World '$1' deleted."
}

reset_world() {
  world_exists $1 || { err "world '$1' does not exist"; return 1 }
  rebuild_world $1 || { err "could not rebuild '$1'"; return 1 }
  print "World '$1' reset."
  announce_built $1
}

# Interactive menu: loops until a world is chosen to play.
menu() {
  local -a worlds words
  local choice cmd a name

  # pick <number|name>: resolve to a world name -> REPLY (uses $worlds)
  pick() {
    if [[ $1 == <-> ]] && (( $1 >= 1 && $1 <= ${#worlds} )); then REPLY=${worlds[$1]}
    elif (( ${worlds[(Ie)$1]} )); then REPLY=$1
    else return 1
    fi
  }

  while true; do
    print -P "\n%B%F{cyan}The Filesystem Adventure%f%b  ($WORLDS)"
    list_worlds
    worlds=( $WORLDS/*(/N:t) )
    print -P "%F{8}<number|name> play   n [name] new   d <#> delete   r <#> reset   q quit%f"
    read -r "choice?select> " || { print; return 0 }
    words=( ${=choice} )
    cmd=${words[1]:l}; a=${words[2]}
    [[ -z $cmd ]] && continue

    case $cmd in
      q|quit|exit) return 0 ;;
      n|new|b|build)
        name=$a
        [[ -z $name ]] && { read -r "name?New world name: " || continue }
        if ! valid_world_name $name; then
          print "Invalid name: use letters, digits, '_' or '-' (max 32, start with a letter or digit)."
        elif world_exists $name; then
          print "World '$name' already exists."
        elif build_world $name; then
          announce_built $name
        else
          print "Could not build '$name'."
        fi ;;
      d|delete|r|reset)
        name=$a
        [[ -z $name ]] && { read -r "name?Which world (number or name)? " || continue }
        if ! pick $name; then print "No such world: $name"; continue; fi
        name=$REPLY
        if [[ $cmd == d || $cmd == delete ]]; then
          confirm "Delete world '$name' and everything in it?" && delete_world $name
        else
          confirm "Reset world '$name' (delete and rebuild, saves included)?" && reset_world $name
        fi ;;
      p|play)
        if pick $a; then play_world $REPLY; return 0; fi
        print "No such world: ${a:-<none given>}" ;;
      *)
        if pick $cmd; then play_world $REPLY; return 0; fi
        print "Unknown choice '$choice'." ;;
    esac
  done
}

###############################################################################
# Command line
###############################################################################

usage() {
  cat <<EOF
Usage: $PROG [OPTION] | [WORLD]

A text adventure where the filesystem is the world. Rooms are directories,
exits are subdirectories, items are files.

  $PROG                    list worlds and choose one interactively
  $PROG WORLD              play in WORLD (it is built first if it doesn't exist)

Options:
  -b, --build WORLD        build a new random world and exit
  -l, --list               list worlds and exit
  -d, --delete WORLD       delete a world and exit
  -r, --reset WORLD        delete a world, rebuild it and exit
  -v, --version            show the version and exit
  -h, --help               show this help and exit

World names: letters, digits, '_' and '-' (max 32 characters).

Environment:
  XDG_DATA_HOME            data lives in \$XDG_DATA_HOME/fs-adventure
                           (default: ~/.local/share/fs-adventure)
  FS_ADVENTURE_DIR         override the data directory entirely
  FS_ADVENTURE_SEED        use a fixed \$RANDOM seed when generating a world

In game, type 'help' for the list of commands.
EOF
}

main() {
  local action= target=
  local -a pos

  set_action() {  # set_action <action> [target]
    [[ -n $action ]] && usage_error "only one of --build, --list, --delete and --reset may be given"
    action=$1; target=$2
  }

  while (( $# )); do
    case $1 in
      -h|--help)    usage; return 0 ;;
      -v|--version) print "fs-adventure $VERSION"; return 0 ;;
      -l|--list)    set_action list; shift ;;
      -b|--build|-d|--delete|-r|--reset)
        (( $# >= 2 )) || usage_error "option '$1' requires a world name"
        case $1 in
          -b|--build)  set_action build  $2 ;;
          -d|--delete) set_action delete $2 ;;
          -r|--reset)  set_action reset  $2 ;;
        esac
        shift 2 ;;
      --build=*|--delete=*|--reset=*)
        set_action ${${1%%=*}#--} ${1#*=}
        shift ;;
      --)  shift; pos+=( "$@" ); break ;;
      -*)  usage_error "unknown option '$1'" ;;
      *)   pos+=( $1 ); shift ;;
    esac
  done

  (( ${#pos} <= 1 )) || usage_error "too many arguments"
  [[ -n $action && ${#pos} -gt 0 ]] && usage_error "a world name cannot be combined with --$action"

  for cmd in tar grep mv rm mkdir; do
    (( $+commands[$cmd] )) || die "required command not found: $cmd"
  done
  mkdir -p -- $WORLDS || die "cannot create $WORLDS"

  [[ -n $action && $action != list ]] && ! valid_world_name $target \
    && usage_error "invalid world name '$target' (letters, digits, '_' and '-', max 32)"

  case $action in
    list)   list_worlds; return 0 ;;
    build)
      world_exists $target && die "world '$target' already exists (use --reset to rebuild it)"
      build_world $target || die "could not build world '$target'"
      announce_built $target ;;
    delete) delete_world $target ;;
    reset)  reset_world $target ;;
    *)
      if (( ${#pos} )); then
        valid_world_name $pos[1] || usage_error "invalid world name '$pos[1]' (letters, digits, '_' and '-', max 32)"
        if ! world_exists $pos[1]; then
          print "World '$pos[1]' does not exist yet; building it..."
          build_world $pos[1] || die "could not build world '$pos[1]'"
          announce_built $pos[1]
        fi
        play_world $pos[1]
      else
        menu
      fi ;;
  esac
}

main "$@"
