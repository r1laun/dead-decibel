#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
ref="${1:-$HOME/Downloads/v26044gc0000dbt270nog65vnbjdrfkg.MP4}"
test -r "$ref"
out="${DD_FRAMES:-/tmp/dd-three-$UID/terror}"
mkdir -p "$out" "Эдиты"
export DD_FRAMES="$(cd "$out" && pwd)"
if [[ ! -f "$DD_FRAMES/d370.png" || "${RESHOOT:-0}" == "1" ]]; then
    bash trailer/third/shoot.sh full
fi
if [[ "${REUSE_INTRO:-0}" != 1 || ! -f "$DD_FRAMES/i155.png" ]]; then
    python3 -B trailer/third/intro.py
fi
# Keep the first 618 AAC packets, stopping just before the platform sting.
file="$DD_FRAMES/third-export.mp4"
python3 -B trailer/third/finish.py | ffmpeg -nostdin -y -v error \
  -f rawvideo -s 1440x1920 -r 30 -pix_fmt bgr24 -i pipe:0 -t 14.29 -i "$ref" \
  -map 0:v -map 1:a:0 -c:a copy -map_metadata -1 -map_chapters -1 \
  -vf 'scale=1440:1920:out_color_matrix=bt709:out_range=tv,format=yuv420p,setsar=1' \
  -c:v libx264 -preset fast -crf 12 -threads 6 -color_primaries 1 -color_trc 1 -colorspace 1 \
  -bsf:v h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1 \
  -metadata title='R1laun Games — Dead Decibel' -movflags +faststart "$file"
ffmpeg -v error -xerror -i "$file" -f null -
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$file")" = 429
mv "$file" "Эдиты/R1laun-Games-03-Dead-Decibel.mp4"
