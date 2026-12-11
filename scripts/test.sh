#!/bin/bash

state=$(niri msg overview-state)

if [[ "$state" == "Overview is open." ]]; then
    niri msg action close-overview
    if ! pgrep -x waybar >/dev/null; then
        waybar &
    fi
else
    niri msg action open-overview
    pkill waybar
fi
