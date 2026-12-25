#!/bin/bash
cd "$(dirname "$0")" || exit 1
source relay/launch.sh
start_game_relay local || echo "Локальный сервер недоступен."
ECHO7_OPEN_COOP=internet godot --path game
