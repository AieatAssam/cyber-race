#!/bin/sh
# Signed device build of the iOS export, from the project root:  sh tools/ios_signed.sh
# The team comes from the signing certificate in this Mac's keychain, so it never has to be written into the repo.
# Uses the provisioning profile already on the Mac. Add --refresh when the profile is missing, expired or older than
# the certificate: Xcode then registers what it needs with your Apple account and fetches a new one.
set -e
refresh=
[ "$1" = --refresh ] && refresh=-allowProvisioningUpdates
team=$(security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject -nameopt multiline | sed -n 's/ *organizationalUnitName *= *//p')
test -n "$team" || { echo "No Apple Development certificate in the keychain"; exit 1; }
if [ ! -d build/ios/strata-2062.xcodeproj ]; then
	mkdir -p build/ios
	"${GODOT:-godot}" --headless --audio-driver Dummy --export-release iOS
fi
cd build/ios
DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" xcodebuild -quiet -project strata-2062.xcodeproj -scheme strata-2062 \
	-configuration Release -destination 'generic/platform=iOS' -derivedDataPath derived $refresh \
	CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY="Apple Development" PROVISIONING_PROFILE_SPECIFIER="" DEVELOPMENT_TEAM="$team" build
app=$(find derived/Build/Products/Release-iphoneos -maxdepth 1 -name '*.app' | head -n 1)
codesign --verify --deep --strict "$app"
echo "Signed: build/ios/$app"
