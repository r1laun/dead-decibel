# Shared by the Mac launchers. Only stop a relay started by this process.
export PATH="$PATH:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin"
PORT=8787
RELAY_PID=""
TUNNEL_PID=""
stop_game_services() {
  if [ -n "$TUNNEL_PID" ]; then kill "$TUNNEL_PID" 2>/dev/null; fi
  if [ -n "$RELAY_PID" ]; then kill "$RELAY_PID" 2>/dev/null; fi
}
trap stop_game_services EXIT

relay_status() {
  curl -fsS --max-time 1 "http://127.0.0.1:$PORT/health" 2>/dev/null | grep -F '"service":"dead-decibel-relay"'
}

start_game_relay() {
  local health
  health=$(relay_status)
  if [ "$1" = network ] && [[ "$health" == *'"localOnly":true'* ]]; then
    PORT=8788
    health=$(relay_status)
  fi
  if [ -z "$health" ]; then
    local args=()
    if [ "$1" = local ]; then args+=(--local); fi
    PORT="$PORT" node relay/server.mjs "${args[@]}" &
    RELAY_PID=$!
    for attempt in {1..50}; do
      health=$(relay_status)
      if [ -n "$health" ]; then break; fi
      kill -0 "$RELAY_PID" 2>/dev/null || break
      sleep 0.1
    done
  fi
  if [ -z "$health" ] || { [ "$1" = network ] && [[ "$health" == *'"localOnly":true'* ]]; }; then
    echo "Не удалось запустить сервер игры на порту $PORT." >&2
    return 1
  fi
  export ECHO7_LOCAL_RELAY="$PORT"
}
