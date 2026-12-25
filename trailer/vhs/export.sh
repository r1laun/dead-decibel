#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
ref="${1:-$HOME/Downloads/v24044gl0000d9tkghvog65nas4d363g.MP4}"
test -r "$ref"
mkdir -p "Эдиты"
name="Dead-Decibel-VHS"
if [[ "${DD_LANG:-ru}" == "en" ]]; then name="$name-EN"; fi
# Stop before the app sound at 26.2s, at a clean AAC boundary. No audio re-encode.
python3 trailer/vhs/finish.py | ffmpeg -hide_banner -loglevel warning -y \
  -f rawvideo -pix_fmt bgr24 -s 1440x1080 -r 30 -i pipe:0 -t 26.18 -i "$ref" \
  -map 0:v:0 -map 1:a:0 -map_metadata -1 -map_chapters -1 -c:a copy \
  -vf "scale=1440:1080:out_color_matrix=bt709:out_range=tv,format=yuv420p,setsar=1" \
  -c:v libx264 -preset fast -crf 15 -threads 5 -color_primaries 1 \
  -color_trc 1 -colorspace 1 -bsf:v h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1 -metadata title="DEAD DECIBEL" \
  -movflags +faststart "Эдиты/$name.mp4"
ffmpeg -hide_banner -loglevel error -y -i "Эдиты/$name.mp4" \
  -vf "scale=960:720:flags=lanczos" -c:v libx264 -preset veryfast -crf 20 \
  -maxrate 5800k -bufsize 12M -c:a copy -movflags +faststart "trailer/vhs/$name-Mobile.mp4"
