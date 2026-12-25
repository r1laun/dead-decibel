#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
ref="${1:-$HOME/Downloads/v12044gd0000csdjq6nog65jjg7ogqk0.MP4}"
test -r "$ref"
out="${DD_FRAMES:-/tmp/dd-signal-$UID}"
mkdir -p "$out" Эдиты
export DD_FRAMES="$(cd "$out" && pwd)"
unset PROOF
if [[ ! -f "$DD_FRAMES/d505.png" || "${RESHOOT:-0}" == 1 ]]; then
    bash trailer/signal/shoot.sh full
fi
if [[ ! -f "$DD_FRAMES/m505.png" || "${RESHOOT:-0}" == 1 ]]; then
    bash trailer/signal/shoot.sh matte
fi
file="$DD_FRAMES/Signal-export.mp4"
# Keep the complete music packets ending before the platform audio starts at 17.1s.
python3 -B trailer/signal/finish.py | ffmpeg -nostdin -y -v error \
  -f rawvideo -s 1920x1920 -r 30 -pix_fmt bgr24 -i pipe:0 -t 17.08 -i "$ref" \
  -map 0:v:0 -map 1:a:0 -c:a copy -map_metadata -1 -map_chapters -1 \
  -vf 'scale=1920:1920:out_color_matrix=bt709:out_range=tv,format=yuv420p,setsar=1' \
  -c:v libx264 -preset fast -crf 12 -threads 6 -color_primaries 1 -color_trc 1 -colorspace 1 \
  -bsf:v h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1 \
  -metadata title='Dead Decibel — Слухач-07' -movflags +faststart "$file"
ffmpeg -v error -xerror -i "$file" -f null -
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$file")" = 513
mv "$file" "Эдиты/Dead-Decibel-Listener-07.mp4"
