#!/bin/sh
# Sign the Mac download with Developer ID and have Apple notarise it, so it opens without a security warning:
#   sh tools/mac_notarise.sh strata-2062-macos.zip
# Replaces the ZIP with the signed copy. Notarising needs KEY_FILE, KEY_ID and ISSUER, the App Store Connect API key;
# without them it signs only. The identity comes from the keychain, so the team is never written into the repo.
set -eu
zip=$1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
line=$(security find-identity -v -p codesigning | grep '"Developer ID Application:' | head -n 1)
id=$(echo "$line" | awk '{print $2}')
test -n "$id" || { echo "No Developer ID Application certificate in the keychain"; exit 1; }
[ -z "${GITHUB_ACTIONS:-}" ] || echo "::add-mask::$(echo "$line" | sed -E 's/.*\(([A-Z0-9]+)\)"$/\1/')"
ditto -x -k "$zip" "$tmp/app"
app=$(find "$tmp/app" -maxdepth 1 -name '*.app' | head -n 1)
test -d "$app"
# Keep the entitlements the export preset asked for. Notarising also needs the hardened runtime and a secure timestamp.
codesign -d --entitlements - --xml "$app" > "$tmp/entitlements.plist" 2>/dev/null
plutil -lint -s "$tmp/entitlements.plist"
find "$app/Contents" \( -name '*.dylib' -o -name '*.framework' \) -prune -exec codesign --force --options runtime --timestamp --sign "$id" {} \;
codesign --force --options runtime --timestamp --entitlements "$tmp/entitlements.plist" --sign "$id" "$app"
codesign --verify --deep --strict "$app"
if [ -n "${KEY_FILE:-}" ]; then
	ditto -c -k --keepParent "$app" "$tmp/send.zip"
	set -- --key "$KEY_FILE" --key-id "$KEY_ID" --issuer "$ISSUER"
	xcrun notarytool submit "$tmp/send.zip" "$@" --wait --timeout 40m --output-format json > "$tmp/result.json" || true
	if [ "$(plutil -extract status raw "$tmp/result.json" 2>/dev/null)" != Accepted ]; then
		cat "$tmp/result.json"
		xcrun notarytool log "$(plutil -extract id raw "$tmp/result.json")" "$@" || true
		exit 1
	fi
	xcrun stapler staple "$app"
	spctl --assess --type execute --verbose "$app"
fi
ditto -c -k --keepParent "$app" "$tmp/signed.zip"
mv "$tmp/signed.zip" "$zip"
echo "Signed $zip"
