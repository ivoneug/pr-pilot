#!/bin/bash
# Builds the signed, notarized PRPilot.pkg for the corresponding GitHub release.
set -euo pipefail

cd "$(dirname "$0")"
source ./project.env
root=$(cd .. && pwd)
out="$root/build/release"
profile=${NOTARY_PROFILE:-pr-pilot-notary}

application_identity=$(/usr/bin/security find-identity -v -p codesigning |
    awk -v team="($DEVELOPMENT_TEAM_ID)" '/Developer ID Application:/ && index($0, team) && !found { print $2; found=1 }')
installer_identity=$(/usr/bin/security find-identity -v -p basic |
    awk -F '"' -v team="($DEVELOPMENT_TEAM_ID)" '/Developer ID Installer:/ && index($2, team) && !found { print $2; found=1 }')
if [[ -z "$application_identity" || -z "$installer_identity" ]]; then
    echo "Install the Developer ID Application and Developer ID Installer identities for team $DEVELOPMENT_TEAM_ID." >&2
    exit 1
fi

mkdir -p "$out"
work=$(mktemp -d "$out/.package.XXXXXX")
trap 'rm -rf "$work"' EXIT
derived_data=${PRPILOT_RELEASE_DERIVED_DATA:-"$HOME/Library/Developer/Xcode/DerivedData/$PROJECT_NAME-release"}

bash ./generateProject.sh

xcodebuild \
    -project "$root/$PROJECT_NAME.xcodeproj" \
    -scheme "$TARGET_NAME" \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$derived_data" \
    CONFIGURATION_BUILD_DIR="$work/products" \
    ONLY_ACTIVE_ARCH=NO \
    ARCHS='arm64 x86_64' \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="$application_identity" \
    DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM_ID" \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    OTHER_CODE_SIGN_FLAGS=--timestamp \
    build -quiet

app="$work/products/$TARGET_NAME.app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
minimum_os=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")
codesign --verify --deep --strict "$app"
architectures=$(lipo -archs "$app/Contents/MacOS/$TARGET_NAME")
case "$architectures" in
    'arm64 x86_64'|'x86_64 arm64') ;;
    *) printf 'Expected arm64 and x86_64, found %s\n' "$architectures" >&2; exit 1 ;;
esac

requirements="$work/Requirements.plist"
cat > "$requirements" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>os</key>
    <array><string>$minimum_os</string></array>
</dict>
</plist>
PLIST

package="$work/$PROJECT_NAME.pkg"
productbuild --product "$requirements" --component "$app" /Applications --sign "$installer_identity" --timestamp "$package"
xcrun notarytool submit "$package" --keychain-profile "$profile" --wait
xcrun stapler staple "$package"
xcrun stapler validate "$package"
pkgutil --check-signature "$package"
spctl --assess --type install --verbose "$package"

mv -f "$package" "$out/$PROJECT_NAME.pkg"
printf 'Ready for GitHub release v%s: %s\n' "$version" "$out/$PROJECT_NAME.pkg"
