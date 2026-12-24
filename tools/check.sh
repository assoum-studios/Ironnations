#!/usr/bin/env bash
# Full local/CI verification (brief 21.1):
#  1. import the project (registers class names, imports assets)
#  2. run every automated test
#  3. run each main scene headless and treat ANY error or warning as a bug
# Usage: tools/check.sh [path-to-godot]   (default: godot on PATH)
set -uo pipefail
GODOT="${1:-${GODOT:-godot}}"
cd "$(dirname "$0")/.."
LOG_DIR="${LOG_DIR:-build/logs}"
mkdir -p "$LOG_DIR"
fail=0

echo "== Import"
# A fresh clone has no .godot cache: the first pass imports fonts after the
# theme that references them and logs bogus load errors. Run a warm-up pass,
# then check the second pass, which must be clean.
timeout 600 "$GODOT" --headless --path . --import > "$LOG_DIR/import_cold.log" 2>&1
timeout 600 "$GODOT" --headless --path . --import > "$LOG_DIR/import.log" 2>&1
if grep -E "SCRIPT ERROR|^ERROR|Parse Error|WARNING" "$LOG_DIR/import.log"; then
  echo "!! import produced errors or warnings"; fail=1
fi

echo "== Tests"
timeout 900 "$GODOT" --headless --path . tests/test_runner.tscn > "$LOG_DIR/tests.log" 2>&1
code=$?
grep -E "checks|TESTS:|FAIL" "$LOG_DIR/tests.log"
if [ $code -ne 0 ]; then echo "!! tests failed (exit $code)"; fail=1; fi
if grep -E "SCRIPT ERROR|^ERROR|WARNING" "$LOG_DIR/tests.log"; then
  echo "!! errors or warnings during tests"; fail=1
fi

echo "== Headless scene runs"
for scene in scenes/boot/boot.tscn scenes/menu/main_menu.tscn scenes/world/world.tscn; do
  name=$(basename "$scene" .tscn)
  timeout 300 "$GODOT" --headless --path . --fixed-fps 60 --quit-after 720 "$scene" > "$LOG_DIR/run_$name.log" 2>&1
  if grep -E "SCRIPT ERROR|^ERROR|WARNING" "$LOG_DIR/run_$name.log"; then
    echo "!! $scene: errors or warnings"; fail=1
  else
    echo "   $scene OK"
  fi
done

if [ $fail -ne 0 ]; then echo "CHECK FAILED"; exit 1; fi
echo "CHECK PASSED"
