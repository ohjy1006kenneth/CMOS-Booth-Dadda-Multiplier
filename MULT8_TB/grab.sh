#!/bin/bash
# grab.sh TAG PATTERN [DELAY]  capture the top-level window whose title matches PATTERN
# (with its title bar) into report/cap/TAG.png. Raise the window during DELAY seconds.
OUT="$HOME/final/report/cap"; mkdir -p "$OUT"
sleep "${3:-0}"
line=$(xwininfo -root -tree | grep -i -- "$2" | grep -v "has no name" | head -1)
id=$(echo "$line" | awk '{print $1}')
echo "$line" > "$OUT/$1.txt"
if [[ -z "$id" ]]; then echo "no window matching $2"; exit 1; fi
import -frame -window "$id" "$OUT/$1.png" && echo "saved $1.png ($(identify -format '%wx%h' "$OUT/$1.png")) from $id"
