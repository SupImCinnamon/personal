#!/bin/bash
#
#notify-send "Clock" "\n$(date +"%A, %d %B %Y %H:%M")\n"
notify-send "Clock" "$(date +"%A, %d %B %Y %H:%M")\n$(curl wttr.in/brussels?format="%t,+%C" | cut -c 2-)"
