#!/bin/bash
# МЁРТВЫЙ ДЕЦИБЕЛ (v4.1) / DEAD DECIBEL — кооператив в двух окнах на одном Mac.
# Окно 1: ведущий (создаёт канал). Окно 2: напарник (входит по коду).
cd "$(dirname "$0")" || exit 1
source relay/launch.sh
start_game_relay local || exit 1

export ECHO7_OPEN_COOP=local
echo
echo "Окно 1 (ведущий):  меню «Кооператив» → «Создать лобби» → продиктуйте код."
echo "Окно 2 (напарник): меню «Кооператив» → выберите лобби из списка."
echo "Микрофон в обоих окнах выключен — вы и так в одной комнате :)"
echo "Закройте оба окна игры, чтобы остановить ретранслятор."
echo

ECHO7_RELAY_URL="ws://127.0.0.1:$PORT" ECHO7_MIC_MODE=2 godot --path game &
G1=$!
ECHO7_RELAY_URL="ws://127.0.0.1:$PORT" ECHO7_PLAYER_ID="SRV-LOCAL2" ECHO7_CALLSIGN="НАПАРНИК" ECHO7_MIC_MODE=2 godot --path game &
G2=$!
wait $G1 $G2
