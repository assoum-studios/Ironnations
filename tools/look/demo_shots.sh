#!/bin/bash
# quick low-res stills of the scripted demo: demo_shots.sh out "t1,t2" WxH fps
cd "$(dirname "$0")/../.."
xvfb-run -a -s "-screen 0 ${3}x24" timeout 900 "$GODOT" --path . --rendering-method mobile --resolution $3 --fixed-fps ${4:-10} --audio-driver Dummy tools/screenshot.tscn -- --scene=res://scenes/world/world.tscn --out=$1 --times=$2 --sample --demo --quality=2 2>&1 | grep --line-buffered -E "ERROR|Saved|SCRIPT|at:"
