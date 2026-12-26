#!/bin/sh
# Export for an Apple device with the shaders already compiled:  sh tools/bake.sh iOS|macOS OUTPUT
# Otherwise every player's device spends minutes compiling them the first time at each location.
# The baker needs a real renderer, so this opens a window: no --headless. Fails if the shaders did not go in.
set -eu
preset=$1 out=$2
godot="${GODOT:-godot}"
case $preset in iOS) sdk=iphoneos;; macOS) sdk=macosx;; *) echo "usage: bake.sh iOS|macOS OUTPUT"; exit 2;; esac
xcrun -sdk $sdk metal --version > /dev/null 2>&1 || { echo "Xcode has no Metal compiler yet: xcodebuild -downloadComponent MetalToolchain"; exit 1; }
rm -f shader_bake.tres
"$godot" --path "$PWD" --audio-driver Dummy --resolution 320x180 -s tools/bake_list.gd -- --balanced
test -s shader_bake.tres || { echo "tools/bake_list.gd wrote no list"; exit 1; }
rm -rf .godot/exported # an export cache skips resources it has seen, and their shaders with them
log=$(mktemp)
"$godot" --path "$PWD" --audio-driver Dummy --export-release "$preset" "$out" > "$log" 2>&1 || { tail -40 "$log"; exit 1; }
grep -E "ERROR|WARNING|baking limited" "$log" | sort | uniq -c | sort -rn | head -20 || true
n=$(find .godot/exported -path "*shader_baker/$preset/metal*" -name '*.cache' | wc -l | tr -d ' ')
echo "Baked shader files: $n"
echo "Shaders left for the device to compile: $(grep -c 'compiled at runtime on the device' "$log" || true)"
if [ "$n" -lt 200 ] || grep -q "baking limited to SPIR-V\|Metal compiler exited" "$log"; then
	echo "The shaders were not baked for $preset"; exit 1
fi
rm -f "$log"
