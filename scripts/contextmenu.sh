#!/bin/bash

choice=$(echo -en "YT Downloader\0icon\x1ffirefox\nSoon\nWIP" | fuzzel --dmenu --placeholder "Shortcut…" -w 24 -l 5)

case $choice in
    "YT Downloader")
	if quickshell ipc call ytdl open >/dev/null 2>&1; then
	    :
	else
	    $HOME/dev/personal/scripts/ytdl-cinnamon.py
	fi
	;;
    esac
#dunstify "Context Menu" "$choice"
