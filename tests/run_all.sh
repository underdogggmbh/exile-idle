#!/usr/bin/env bash
# Runs every headless test suite. Fails if a suite fails, hangs, or prints a script error.
# Usage: tests/run_all.sh [path to godot]   (default: godot on PATH)
set -u
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
status=0
for suite in test_item_parser test_fighters test_stronghold test_opening test_war test_forge test_library test_defense test_economy test_pace test_keep_going test_coop test_overlay; do
	log="$(mktemp)"
	timeout -s KILL 180 "$GODOT" --headless --path . -s "res://tests/$suite.gd" >"$log" 2>&1
	code=$?
	if [ $code -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$log"; then
		echo "FAIL $suite (exit $code)"
		grep -E "FAIL|SCRIPT ERROR|Parse Error|ERROR:" "$log" | head -20
		status=1
	else
		echo "ok   $suite"
	fi
	rm -f "$log"
done
# LAN co-op: two copies of the game, one hosts and one joins (tests/coop_peer.gd).
if tests/coop_check.sh "$GODOT"; then
	echo "ok   coop (two copies)"
else
	status=1
fi
# The layout check: the screenshot walks, headless, fail if anything reaches past the 1280 px the game is laid out in.
for walk in screenshot screenshot_opening; do
	log="$(mktemp)"
	timeout -s KILL 300 "$GODOT" --headless --path . -s "res://tests/$walk.gd" -- --check >"$log" 2>&1
	code=$?
	if [ $code -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$log"; then
		echo "FAIL layout $walk (exit $code)"
		grep -E "PAST THE EDGE|SCRIPT ERROR|Parse Error" "$log" | head -20
		status=1
	else
		echo "ok   layout $walk"
	fi
	rm -f "$log"
done
exit $status
