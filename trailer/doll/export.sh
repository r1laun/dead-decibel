#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
ref="${1:-$HOME/Downloads/v1c044g50000dae2khvog65jducjdu1g.MP4}"
test -r "$ref"
out="${DD_FRAMES:-/tmp/dd-doll-$UID}"
dest="Эдиты/Dead-Decibel-Toy-07.mp4"
mkdir -p "$out" Эдиты
export DD_FRAMES="$(cd "$out" && pwd)"
unset PROOF
if [[ ! -f "$DD_FRAMES/j170.png" || "${RESHOOT:-0}" == 1 ]]; then
    bash trailer/doll/shoot.sh full $(seq 0 170)
fi
# The same still of the red tin doll stays on the CRT in the late shot.
if [[ ! -f "$DD_FRAMES/d394.png" || "${RESHOOT:-0}" == 1 ]]; then
    bash trailer/doll/shoot.sh full 38 portrait
    bash trailer/doll/shoot.sh full $(seq 171 394)
fi
file="$DD_FRAMES/Toy-07-export.mp4"
prefix="$DD_FRAMES/opening.mp4"
# The approved cut starts a closed GOP 3 frames after the transformation.
# Composite those 3 frames from the original 3D sources, then splice the
# remaining video packets directly without further quantization.
export END_FRAME=420
if [[ -n "${DD_KEEP_TAIL:-}" ]]; then
    test -r "$DD_KEEP_TAIL"
    END_FRAME=174
fi
python3 -B trailer/doll/finish.py | ffmpeg -nostdin -y -v error \
  -f rawvideo -s 1920x1920 -r 30 -pix_fmt bgr24 -i pipe:0 -an \
  -vf 'scale=1920:1920:out_color_matrix=bt709:out_range=tv,format=yuv420p,setsar=1' \
  -c:v libx264 -preset medium -crf 11 -threads 6 -color_primaries 1 -color_trc 1 -colorspace 1 \
  -bsf:v h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1 "$prefix"
video=(-i "$prefix")
if [[ -n "${DD_KEEP_TAIL:-}" ]]; then
    ffmpeg -nostdin -y -v error -ss 5.8 -i "$DD_KEEP_TAIL" -an -map 0:v -c copy "$DD_FRAMES/approved.mp4"
    printf "file 'opening.mp4'\nduration 5.800000\nfile 'approved.mp4'\n" > "$DD_FRAMES/assembly.txt"
    video=(-f concat -auto_convert 0 -i "$DD_FRAMES/assembly.txt")
fi
# The last complete AAC packet before the platform sound ends at 13.978 s.
ffmpeg -nostdin -y -v error "${video[@]}" -t 13.97 -i "$ref" \
  -map 0:v:0 -map 1:a:0 -c copy -map_metadata -1 -map_chapters -1 \
  -metadata title='Dead Decibel — Toy 07' -movflags +faststart "$file"
ffmpeg -v error -xerror -i "$file" -f null -
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$file")" = 420
mv "$file" "${DD_DEST:-$dest}"
