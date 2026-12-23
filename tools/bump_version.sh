#!/bin/sh
# Stamp every platform with version YYYY.M.D.N, where N restarts at 1 each day.
# With no argument the next N comes from project.godot config/version; CI passes the release version instead.
# Apple allows at most three integers per field, so macOS/iOS get YYYY.M.D plus build YYMMDDNN: a Mac build number
# may never repeat or go down, even under a newer version.
# Android uses the same integer as its version code. ponytail: caps at 99 builds a day.
set -eu
cd "$(dirname "$0")/.."
if [ $# -gt 0 ]; then
    full=$1
else
    today=$(date +%Y.%-m.%-d)
    last=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
    n=1
    [ "${last%.*}" = "$today" ] && n=$((${last##*.} + 1))
    full="$today.$n"
fi
echo "$full" | grep -Eq '^20[0-9]{2}\.([1-9]|1[0-2])\.([1-9]|[12][0-9]|3[01])\.([1-9]|[1-9][0-9])$' || { echo "bad version: $full" >&2; exit 1; }
IFS=. read -r y m d n <<EOF
$full
EOF
today="$y.$m.$d" code=$(printf '%02d%02d%02d%02d' $((y - 2000)) "$m" "$d" "$n")
export today n full code
perl -pi -e 's/^config\/version=.*/config\/version="$ENV{full}"/' project.godot
perl -pi -e '
  s/^application\/short_version=.*/application\/short_version="$ENV{today}"/;
  s/^application\/version=.*/application\/version="$ENV{code}"/;
  s/^application\/(file|product)_version=.*/application\/$1_version="$ENV{full}"/;
  s/^version\/code=.*/version\/code=$ENV{code}/;
  s/^version\/name=.*/version\/name="$ENV{full}"/;
' export_presets.cfg
echo "$full"
