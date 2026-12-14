#!/bin/sh
set -eu
for seed in 2062 101 1551 819 247; do
    log="/tmp/strata-final-$seed.log"
    godot --audio-driver Dummy --resolution 1280x720 --log-file "$log" --fixed-fps 10 -- --demo --verify --balanced --seed="$seed"
    grep -q '^FINISH' "$log"
    if grep -E 'ERROR|WARNING' "$log"; then exit 1; fi
done
