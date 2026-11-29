#!/usr/bin/env bash
# Runs every headless test suite. Fails if a suite fails, hangs, or prints a script error.
# Usage: tests/run_all.sh [path to godot]   (default: godot on PATH)
set -u
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
status=0
for suite in test_item_parser test_fighters test_stronghold test_war test_forge test_library test_defense test_economy; do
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
exit $status
