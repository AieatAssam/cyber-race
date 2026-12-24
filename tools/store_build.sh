#!/bin/sh
# App Store builds, from the project root:  sh tools/store_build.sh ios|mac PROFILE
# PROFILE is the App Store provisioning profile for that platform. Leaves build/store/strata-2062.ipa or .pkg, signed
# and ready for `xcrun altool --upload-package`. Uploads nothing itself.
# The team and identities come from the keychain, so neither is written into the repo; on GitHub they are masked in the log.
set -eu
kind=$1 profile=$2
godot="${GODOT:-godot}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
out="$PWD/build/store"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
test -f "$profile" || { echo "No profile at $profile"; exit 1; }

security cms -D -i "$profile" > "$tmp/profile.plist" 2>/dev/null
field(){ plutil -extract "$1" raw "$tmp/profile.plist"; }
team=$(field TeamIdentifier.0) name=$(field Name) uuid=$(field UUID)
[ -z "${GITHUB_ACTIONS:-}" ] || echo "::add-mask::$team"
# Identities by hash: their names hold the owner and the team.
identity(){ security find-identity -v | awk -v n="\"$1:" 'index($0,n){print $2; exit}'; }
app_id=$(identity "Apple Distribution")
test -n "$app_id" || { echo "No Apple Distribution certificate in the keychain"; exit 1; }
rm -rf "$out/$kind"
mkdir -p "$out/$kind"

case $kind in
ios)
	bundle=$(field Entitlements.application-identifier); bundle=${bundle#*.}
	for d in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" "$HOME/Library/MobileDevice/Provisioning Profiles"; do
		mkdir -p "$d"; cp "$profile" "$d/$uuid.mobileprovision"
	done
	"$godot" --headless --audio-driver Dummy --export-release iOS "$out/ios/strata-2062.xcodeproj"
	cd "$out/ios"
	xcodebuild -quiet -project strata-2062.xcodeproj -scheme strata-2062 -configuration Release \
		-destination 'generic/platform=iOS' -derivedDataPath derived -archivePath strata.xcarchive \
		CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$app_id" PROVISIONING_PROFILE_SPECIFIER="$uuid" DEVELOPMENT_TEAM="$team" archive
	opt="$tmp/options.plist"
	plutil -create xml1 "$opt"
	plutil -insert method -string app-store-connect "$opt"
	plutil -insert signingStyle -string manual "$opt"
	plutil -insert signingCertificate -string "$app_id" "$opt"
	plutil -insert teamID -string "$team" "$opt"
	plutil -insert manageAppVersionAndBuildNumber -bool false "$opt"
	plutil -insert provisioningProfiles -dictionary "$opt"
	/usr/libexec/PlistBuddy -c "Add :provisioningProfiles:$bundle string $name" "$opt"
	xcodebuild -quiet -exportArchive -archivePath strata.xcarchive -exportOptionsPlist "$opt" -exportPath ipa
	mv ipa/*.ipa "$out/strata-2062.ipa"
	echo "Built build/store/strata-2062.ipa";;
mac)
	pkg_id=$(identity "3rd Party Mac Developer Installer")
	test -n "$pkg_id" || { echo "No Mac installer certificate in the keychain"; exit 1; }
	app="$out/mac/STRATA 2062.app"
	"$godot" --headless --audio-driver Dummy --export-release macOS "$app"
	# Keep the sandbox entitlements from the export preset and add the two TestFlight and the store look for.
	ent="$tmp/entitlements.plist"
	codesign -d --entitlements - --xml "$app" > "$ent" 2>/dev/null
	/usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $(field 'Entitlements.com\.apple\.application-identifier')" \
		-c "Add :com.apple.developer.team-identifier string $team" "$ent"
	cp "$profile" "$app/Contents/embedded.provisionprofile"
	chmod -R a+rX "$app" # the store rejects files other users cannot read, such as a profile saved privately
	xattr -cr "$app" # a downloaded profile carries a quarantine flag, which the store rejects
	find "$app/Contents" \( -name '*.dylib' -o -name '*.framework' \) -prune -exec codesign --force --timestamp --sign "$app_id" {} \;
	codesign --force --timestamp --entitlements "$ent" --sign "$app_id" "$app"
	codesign --verify --deep --strict "$app"
	productbuild --component "$app" /Applications --sign "$pkg_id" "$out/strata-2062.pkg"
	pkgutil --check-signature "$out/strata-2062.pkg" > /dev/null
	echo "Built build/store/strata-2062.pkg";;
*) echo "usage: store_build.sh ios|mac PROFILE"; exit 2;;
esac
