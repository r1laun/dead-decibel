#!/bin/bash
cd "$(dirname "$0")" || exit 1
source relay/launch.sh
start_game_relay local || echo "Доступна одиночная игра."
godot --fullscreen --path game
