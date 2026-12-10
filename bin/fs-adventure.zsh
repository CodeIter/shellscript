#!/usr/bin/env zsh
# fs-adventure.zsh: a text adventure where the filesystem is the world.
# Rooms are directories, exits are subdirectories, items are files.

setopt NULL_GLOB EXTENDED_GLOB

readonly WORLD=${FS_ADVENTURE_DIR:-$HOME/.fs-adventure}
readonly ROOMS=$WORLD/rooms
readonly BAG=$WORLD/bag

typeset -g here=$ROOMS/hall

build_world() {
  mkdir -p -- $ROOMS/hall/library $ROOMS/hall/kitchen $ROOMS/hall/cellar $BAG

  print -r -- "A dusty hall. Doors lead to a library and a kitchen. A staircase creaks down to a cellar." > $ROOMS/hall/.desc
  print -r -- "Shelves of soggy books. Something glints under a loose board." > $ROOMS/hall/library/.desc
  print -r -- "A clean kitchen that smells of old bread." > $ROOMS/hall/kitchen/.desc
  print -r -- "A cold cellar. A heavy door is sealed with a lock." > $ROOMS/hall/cellar/.desc

  print -r -- "It is a rusty key. It might open something." > $ROOMS/hall/library/rusty-key.txt
  print -r -- "Stale bread, but still edible." > $ROOMS/hall/kitchen/bread.txt
  print -r -- "A note: 'The treasure is behind the locked door below.'" > $ROOMS/hall/kitchen/note.txt
  print -r -- "The golden idea: a single line of zsh that does exactly what you meant." > $ROOMS/hall/cellar/golden-idea.txt

  : > $ROOMS/hall/cellar/.locked
}

valid_name() {
  [[ -n $1 && $1 != */* && $1 != .* ]]
}

# Echo the basename of a file in $1 matching the name $2, with or without .txt
resolve() {
  local -a matches=( $1/$2(.N) $1/$2.txt(.N) )
  (( ${#matches} )) && print -r -- ${matches[1]:t}
}

show_room() {
  local -a items=( $here/*(.N:t) )
  local -a exits=( $here/*(/N:t) )

  print -P "%B%F{yellow}== ${here:t} ==%f%b"
  [[ -r $here/.desc ]] && cat -- $here/.desc
  (( ${#items} )) && print "You see: ${(j:, :)items}"
  (( ${#exits} )) && print "Exits: ${(j:, :)exits}"
  (( ${#items} + ${#exits} )) || print "Nothing else here."
}

go_to() {
  local target=$here/$1

  if [[ ! -d $target ]]; then
    print "You can't go that way."
    return
  fi

  if [[ -e $target/.locked ]]; then
    if [[ -e $BAG/rusty-key.txt ]]; then
      rm -f -- $target/.locked
      print "The rusty key turns with a click. The lock falls open."
    else
      print "The door is locked. You need a key."
      return
    fi
  fi

  here=$target
  show_room
}

back() {
  if [[ ${here:h} == $ROOMS ]]; then
    print "Nothing lies beyond the hall."
    return
  fi
  here=${here:h}
  show_room
}

take_item() {
  local name=$(resolve $here $1)
  if [[ -z $name ]]; then
    print "There is no $1 here."
    return
  fi
  mv -- $here/$name $BAG/
  print "Taken: $name"
  if [[ $name == golden-idea.txt ]]; then
    print -P "%B%F{yellow}You lift the golden idea. Somewhere, a shell prompt smiles. You win!%f%b"
    exit 0
  fi
}

drop_item() {
  local name=$(resolve $BAG $1)
  if [[ -z $name ]]; then
    print "You aren't carrying $1."
    return
  fi
  mv -- $BAG/$name $here/
  print "Dropped: $name"
}

read_item() {
  local name=$(resolve $here $1)
  [[ -z $name ]] && name=$(resolve $BAG $1)
  if [[ -z $name ]]; then
    print "There is no $1 to read."
    return
  fi
  cat -- $here/$name 2>/dev/null || cat -- $BAG/$name
}

show_inventory() {
  local -a items=( $BAG/*(.N:t) )
  if (( ${#items} )); then
    print "You are carrying: ${(j:, :)items}"
  else
    print "Your bag is empty."
  fi
}

show_help() {
  cat <<'EOF'
Commands:
  look               describe the room again
  go <exit>          walk into an exit (a subdirectory)
  back               return to the room you came from
  take <item>        pick up an item
  drop <item>        put an item down in this room
  read <item>        read an item here or in your bag
  inv                show what you're carrying
  help               show this list
  quit               leave the game
EOF
}

main() {
  [[ -d $ROOMS ]] || build_world

  print -P "%B%F{cyan}The Filesystem Adventure%f%b (type 'help' for commands)"
  show_room

  local line cmd arg
  local -a words

  while print -n -P "%F{green}>%f " && read -r line; do
    words=( ${(z)line} )
    cmd=${words[1]:l}
    arg=${(j: :)words[2,-1]}

    case $cmd in
      look|l)             show_room ;;
      go|enter)           valid_name $arg && go_to $arg || print "Go where?" ;;
      back|b)             back ;;
      take|get)           valid_name $arg && take_item $arg || print "Take what?" ;;
      drop)               valid_name $arg && drop_item $arg || print "Drop what?" ;;
      read|examine|x)     valid_name $arg && read_item $arg || print "Read what?" ;;
      inv|i)              show_inventory ;;
      help|h|'?')         show_help ;;
      quit|q|exit)        print "Goodbye."; break ;;
      '')                 ;;
      *)                  print "I don't understand '$cmd'. Type 'help'." ;;
    esac
  done
}

main "$@"
