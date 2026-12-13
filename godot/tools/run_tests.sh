#!/usr/bin/env bash
# Headless foundation test runner for Return Policy (Godot 4.7 desktop).
set -u
cd "$(dirname "$0")/.." || exit 1

GODOT="${GODOT:-godot}"
LOG_DIR="${TMPDIR:-/tmp}/return-policy-tests"
mkdir -p "$LOG_DIR"
FAILED=0

run_scene() {
  local name="$1"
  local log="$LOG_DIR/$name.log"
  echo "RUN $name"
  if "$GODOT" --headless "res://tools/$name.tscn" >"$log" 2>&1 && ! grep -qE 'SCRIPT ERROR|Parse Error|T FAIL|failures: [1-9]|failures=[1-9]' "$log"; then
    echo "PASS $name"
  else
    echo "FAIL $name -> $log"
    grep -E 'SCRIPT ERROR|Parse Error|T FAIL|FAIL |ERROR:' "$log" | head -n 30 || true
    FAILED=1
  fi
}

run_scene compile
run_scene test_foundations
run_scene test_combat
run_scene test_world
run_scene test_minimap
run_scene test_destruction
run_scene test_live_world

if [ "$FAILED" -ne 0 ]; then
  exit 1
fi
printf 'ALL PASS (logs: %s)\n' "$LOG_DIR"
