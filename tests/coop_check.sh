#!/usr/bin/env bash
# LAN co-op with two copies of the game on this machine: one hosts, one joins (tests/coop_peer.gd).
# Usage: tests/coop_check.sh [path to godot] [port]
set -u
GODOT="${1:-godot}"
PORT="${2:-47920}"
cd "$(dirname "$0")/.."
host_log="$(mktemp)"
join_log="$(mktemp)"
timeout -s KILL 90 "$GODOT" --headless --path . -s res://tests/coop_peer.gd -- --role=host --port="$PORT" >"$host_log" 2>&1 &
host_pid=$!
timeout -s KILL 80 "$GODOT" --headless --path . -s res://tests/coop_peer.gd -- --role=join --port="$PORT" >"$join_log" 2>&1
join_code=$?
wait $host_pid
host_code=$?
status=0
for side in host join; do
	log="$host_log"; code=$host_code
	if [ "$side" = join ]; then log="$join_log"; code=$join_code; fi
	if [ $code -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$log"; then
		echo "FAIL coop $side (exit $code)"
		grep -E "FAIL|SCRIPT ERROR|Parse Error|ERROR:" "$log" | head -20
		status=1
	fi
done
if [ "${VERBOSE:-}" != "" ]; then echo "--- host"; cat "$host_log"; echo "--- join"; cat "$join_log"; fi
rm -f "$host_log" "$join_log"
exit $status
