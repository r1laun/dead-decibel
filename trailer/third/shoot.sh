#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
out="${DD_FRAMES:-/tmp/dd-three-$UID/terror}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
scratch="$(mktemp -d "$out/godot.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
# Separate project and user:// so the editor, microphone and player saves are untouched.
cp -R game/{assets,scenes,scripts,project.godot} "$scratch/"
mkdir -p "$scratch/.godot"
cp -R game/.godot/{imported,global_script_class_cache.cfg,uid_cache.bin} "$scratch/.godot/"
sed -i '' -e 's/^config\/name=.*/config\/name="DD temporary Third shoot"/' -e 's/^driver\/enable_input=true/driver\/enable_input=false/' "$scratch/project.godot"
cp trailer/third/shoot.gd "$scratch/"
printf '[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://shoot.gd" id="1"]\n[node name="CameraUnit" type="Node3D"]\nscript = ExtResource("1")\n' > "$scratch/shoot.tscn"
godot --path "$scratch" --audio-driver Dummy --disable-vsync --resolution 240x320 --minimized --fixed-fps 30 --disable-render-loop res://shoot.tscn -- "$out" "$@"
