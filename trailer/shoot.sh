set -e
mkdir -p /tmp/ddmovie
cp trailer/take.gd game/dd_take.gd
trap 'rm -f game/dd_take.{gd,gd.uid,tscn}' EXIT
printf '[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://dd_take.gd" id="1"]\n[node name="Take" type="Node3D"]\nscript = ExtResource("1")\n' > game/dd_take.tscn
godot --path game --audio-driver Dummy --disable-vsync --resolution 320x180 --minimized --fixed-fps 60 --disable-render-loop res://dd_take.tscn -- "$@"
