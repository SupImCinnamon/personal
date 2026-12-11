#!/usr/bin/env bash

word=$(wl-paste --primary)
query=$(curl -s "https://api.dictionaryapi.dev/api/v2/entries/en_US/$word")
[ -z "$query" ] && notify-send -t 3000 -a "Define" "Invalid word." && exit 0

def=$(echo "$query" | jq -r '.[0].meanings[] | "\(.partOfSpeech): \(.definitions[0].definition)\n"')

notify-send -t 10000 -a "Define" "$word -" "$def"
