#!/bin/sh
# Run from the project root. Keep the pre-change AA reference in captures/.
set -eu
start=$(date +%s)
log=$(mktemp /tmp/strata-gallery.XXXXXX)
native() {
    godot --audio-driver Dummy --log-file "$log" --resolution 1920x1080 "$@"
    # Debug assertions can leave a zero process exit code.
    if grep -E 'ERROR|WARNING' "$log"; then exit 1; fi
}
native --fixed-fps 30 -- --demo --balanced --details
camera=""
for preset in 0 1 2 3 4; do
    native --fixed-fps 30 -s tools/gallery_preview.gd -- --demo --preset="$preset" --preset-shot --seed=2062
    current=$(grep '^Preset camera ' "$log")
    if [ -n "$camera" ] && [ "$camera" != "$current" ]; then
        echo "Camera or frame changed at preset $preset"
        exit 1
    fi
    camera=$current
done
native --fixed-fps 30 -- --cabin-shot --demo --balanced --seed=247 --capture --cockpit
python3 -B -c 'from tools.captures import check_png; from pathlib import Path; import sys; check_png(Path("/tmp/strata-s1070.png"), int(sys.argv[1]))' "$start"
cp /tmp/strata-s1070.png /tmp/strata-cabin.png
native --fixed-fps 30 -- --demo --balanced --capture --verify --sweep
grep -q '^FINISH' "$log"
python3 -B -c 'from tools.captures import check_png; from pathlib import Path; import sys
for metre in range(0,13001,250): check_png(Path(f"/tmp/b7-{metre:05}.png"), int(sys.argv[1]))
for frame in range(179,187): check_png(Path(f"/tmp/motion7-{frame}.png"), int(sys.argv[1]))' "$start"
python3 tools/captures.py --since "$start"
# THE PRESERVE: one frame per biome landmark.
rm -rf /tmp/strata-preserve && mkdir -p /tmp/strata-preserve
native --fixed-fps 30 -- --stage=preserve --demo --balanced --capture --verify --shots=/tmp/strata-preserve
grep -q '^FINISH' "$log"
python3 tools/captures.py --preserve /tmp/strata-preserve --since "$start"
# MOON: tubes, airlocks, vacuum surface and the low-g leap.
rm -rf /tmp/strata-moon && mkdir -p /tmp/strata-moon
native --fixed-fps 30 -- --stage=moon --demo --balanced --capture --verify --shots=/tmp/strata-moon
grep -q '^FINISH' "$log"
python3 tools/captures.py --moon /tmp/strata-moon --since "$start"
# OCEAN: storm wall, curtain plunge, the deep, trench, breach and Halcyon.
rm -rf /tmp/strata-ocean && mkdir -p /tmp/strata-ocean
native --fixed-fps 30 -- --stage=ocean --demo --balanced --capture --verify --shots=/tmp/strata-ocean
grep -q '^FINISH' "$log"
python3 tools/captures.py --ocean /tmp/strata-ocean --since "$start"
# HEKLA: tundra, glacier, breakthrough, foundry, magma tube, eruption and the rim.
rm -rf /tmp/strata-hekla && mkdir -p /tmp/strata-hekla
native --fixed-fps 30 -- --stage=hekla --demo --balanced --capture --verify --shots=/tmp/strata-hekla
grep -q '^FINISH' "$log"
python3 tools/captures.py --hekla /tmp/strata-hekla --since "$start"
magma=$(mktemp -d /tmp/strata-magma.XXXXXX)
native --fixed-fps 30 -- --stage=hekla --seed=206207 --demo --balanced --capture --verify --shots="$magma"
grep -q '^FINISH' "$log"
cp "$magma/s5980.png" captures/flux-magma.png
orbit=$(mktemp -d /tmp/strata-orbit.XXXXXX)
native --fixed-fps 30 -- --stage=orbit --demo --balanced --capture --verify --shots="$orbit"
grep -q '^FINISH .*position 1' "$log"
grep -q '^Relay links [1-7] barriers 0' "$log"
python3 tools/captures.py --orbit "$orbit" --since "$start"
native --fixed-fps 60 -- --balanced --ui-test
grep -q 'Touch checks complete' "$log"
native --fixed-fps 30 -s tools/gallery_preview.gd -- --demo --balanced --stage=preserve --seed=206207 --garage-shots
native --fixed-fps 10 -- --demo --balanced --playback-test
for stage in city preserve moon; do
    native --fixed-fps 30 -- --stage="$stage" --demo --balanced --gallery-pad
done
python3 tools/captures.py --check --since "$start"
