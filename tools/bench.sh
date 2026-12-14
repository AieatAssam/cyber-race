#!/bin/sh
# Fixed simulation rate for comparable route coverage. Report wall throughput.
set -eu
for run in 1 2 3; do
    for preset in 0 1 2 3 4; do
        echo "Run $run preset $preset"
        log="/tmp/strata-tier-$preset-$run.log"
        godot --audio-driver Dummy --resolution 1920x1080 --fixed-fps 12 -- \
            --demo --uncapped --verify --preset="$preset" --seed=2062 >"$log" 2>&1 || { cat "$log"; exit 1; }
        grep '^FINISH' "$log"
        grep '^WALL FPS .*viewport (1920, 1080)' "$log"
        if grep -E 'ERROR|WARNING' "$log"; then exit 1; fi
    done
done
python3 -B tools/bench.py
