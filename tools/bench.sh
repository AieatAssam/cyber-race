#!/bin/sh
# Fixed simulation speed for comparable route coverage. Use WALL FPS, not virtual FPS.
set -eu
for pair in 0:101 1:1551 3:819 4:247 5:2062; do
    preset=${pair%:*}
    seed=${pair#*:}
    godot --log-file "/tmp/strata-tier-$preset.log" --fixed-fps 12 -- --demo --verify --preset="$preset" --seed="$seed"
done
