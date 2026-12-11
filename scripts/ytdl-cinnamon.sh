#!/bin/bash

#fifo=$(mktemp -u)
#mkfifo "$fifo"

# Ensure fifo is cleaned
cleanup() {
    if [[ -p "$fifo" ]]; then
        rm "$fifo"
    fi
}
#trap cleanup EXIT INT TERM HUP

outputdir="$HOME/Videos/YTDLP"


url=""
autodl=""
format=""
filename=""
videoname=""

download() {
    format=$(echo -e "mp3\nmp4" | fuzzel -d --hide-prompt -w 5 -l 2)
# yt-dlp --extract-audio --audio-format mp3 -f bestaudio "https://www.youtube.com/watch?v=oHg5SJYRHA0"
}

# Get all Zen Browser window titles
title=$(niri msg windows | awk '
    $1 == "Title:" { last_title = $0 }
    /App ID: "zen"/ { print last_title }
')

# Try to Auto get the title
if [[ -n "$title" && "$title" == *"YouTube"* ]]; then
    videoname=$(echo "$title" | sed -E 's/^.*Title: "//; s/"$//; s/ — Zen Browser//; s/ - YouTube.*//')
    dunstify "YT Downloader" "A YouTube video has been detected :\n$videoname\n\nDownload it ?"
    autodl=$(echo -e "Yes\nNo" | fuzzel -d --hide-prompt -w 5 -l 2)
    # Download using yt-dlp search
    #yt-dlp "ytsearch1:${video_name}"
else
    autodl="No"
fi
    
promptDL() {
    if [[ -n "$autodl" ]]; then
	if [[ "$autodl" == "Yes" ]]; then
	    url=""
	else
	    url=$(fuzzel -d --prompt-only "URL : ")
	fi
    fi
    #"ytsearch1:${videoname}"
    format=$(echo -e "mp3\nmp4" | fuzzel -d -p "Format " -w 6 -l 2)
    filename=$(fuzzel -d --prompt-only "Output name : " --placeholder "0 = title")

    if [[ "$filename" == "0" ]]; then
	filename="%(title)s.%(ext)s"
    else
	filename="$filename.$format"
    fi
    dunstify "YT Downloader" "Started downloading..."
    if [[ "$format" == "mp3" ]]; then
	yt-dlp "$url" -x --audio-format mp3 -o "$outputdir/$filename"
    else
	yt-dlp "$url" -f "bv*[ext=mp4]+ba*[ext=m4a]/b" -o "$outputdir/$filename"	
    fi
    dunstify "YT Downloader" "Finished Download\n$outputdir/$filename"
}

promptDL

#foot -w 400x700 -T="fzfmenu" zsh -c "echo -e 'YouTube Downloader\nSoon' | fzf --disabled >'$fifo'" &

# Read choice from FIFO


#dunstify "text " "xd"
