#!/usr/bin/env bash
# Render screenshots with a software Vulkan driver under a virtual display.
# Usage: tools/shoot.sh <scene> <out-prefix> <times> [extra args...]
set -euo pipefail
cd "$(dirname "$0")/.."
SCENE="$1"; OUT="$2"; TIMES="$3"; shift 3
if [ -f /opt/lavapipe/lvp_icd.json ]; then
  unset VK_DRIVER_FILES
  export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json LP_PERF=no_rast_linear
fi
xvfb-run -a -s "-screen 0 2400x1080x24" timeout 600 "${GODOT:-godot}" --path . \
  --rendering-method mobile --resolution 2400x1080 --fixed-fps 30 --audio-driver Dummy \
  tools/screenshot.tscn -- --scene="$SCENE" --out="$OUT" --times="$TIMES" "$@"
