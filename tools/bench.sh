#!/bin/sh
# Fixed simulation speed for comparable route coverage. Use WALL FPS, not virtual FPS.
set -eu
for pair in 2:2062 0:2062 1:2062 3:2062 5:2062 4:2062; do
    preset=${pair%:*}
    seed=${pair#*:}
    godot --resolution 1920x1080 --log-file "/tmp/strata-tier-$preset.log" --fixed-fps 12 -- --demo --verify --preset="$preset" --seed="$seed"
    grep -q '^FINISH' "/tmp/strata-tier-$preset.log"
    if grep -E 'ERROR|WARNING' "/tmp/strata-tier-$preset.log"; then exit 1; fi
done
