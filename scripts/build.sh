#!/bin/sh
set -eu
cabinet_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$cabinet_root"
. "$cabinet_root/scripts/environment.sh"
python3 scripts/localization.py
python3 scripts/contributors.py
cabinet_identifier=$(plutil -extract CFBundleIdentifier raw Configuration/Info.plist)
cabinet_pinned_identity=''
if [ -f Configuration/signing.json ]; then
    cabinet_pinned_identity=$(plutil -extract certificateSHA1 raw Configuration/signing.json)
    cabinet_pinned_identifier=$(plutil -extract identifier raw Configuration/signing.json)
    [ "$cabinet_identifier" = "$cabinet_pinned_identifier" ] || exit 1
fi
# Public source checkouts have no local certificate pin and build ad-hoc by default.
cabinet_identity=${CABINET_SIGNING_IDENTITY:-${cabinet_pinned_identity:--}}
if [ -n "$cabinet_pinned_identity" ] && [ "$cabinet_identity" != "$cabinet_pinned_identity" ] && [ "$cabinet_identity" != '-' ]; then
    printf '%s\n' 'Signing identity must match Configuration/signing.json; use - only for source verification.' >&2
    exit 1
fi
set -- -c release --disable-sandbox -debug-info-format none --disable-index-store --cache-path "$cabinet_root/.build/cache" --config-path "$cabinet_root/.build/config" --security-path "$cabinet_root/.build/security"
# Some macOS 27 Command Line Tools ship the SwiftUI @State macro declaration
# without its plugin. The bundled 26 SDK still provides the property wrapper
# used by PermissionFlow. Cabinet's deployment target remains macOS 27.
cabinet_developer=$(xcode-select -p)
if [ "$cabinet_developer" = /Library/Developer/CommandLineTools ] && \
   [ ! -f "$cabinet_developer/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib" ] && \
   [ -d "$cabinet_developer/SDKs/MacOSX26.sdk" ]; then
    set -- "$@" --sdk "$cabinet_developer/SDKs/MacOSX26.sdk"
fi
swift build "$@"
cabinet_bin=$(swift build "$@" --show-bin-path)
cabinet_app="$cabinet_root/dist/Cabinet.app"
mkdir -p "$cabinet_app/Contents/MacOS" "$cabinet_app/Contents/Resources"
cp Configuration/Cabinet.icns "$cabinet_app/Contents/Resources/Cabinet.icns"
cp "$cabinet_bin/Cabinet" "$cabinet_app/Contents/MacOS/Cabinet"
for cabinet_bundle in Cabinet_Cabinet.bundle PermissionFlow_PermissionFlow.bundle; do
    rm -rf "$cabinet_app/Contents/Resources/$cabinet_bundle"
    ditto "$cabinet_bin/$cabinet_bundle" "$cabinet_app/Contents/Resources/$cabinet_bundle"
done
cabinet_sparkle="$cabinet_root/.build/artifacts/sparkle/Sparkle"
cabinet_framework="$cabinet_app/Contents/Frameworks/Sparkle.framework"
mkdir -p "$cabinet_app/Contents/Frameworks"
rm -rf "$cabinet_framework"
ditto "$cabinet_sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$cabinet_framework"
cp "$cabinet_sparkle/LICENSE" "$cabinet_app/Contents/Resources/Sparkle-LICENSE.txt"
python3 scripts/localization.py --bundle "$cabinet_app"
cp LICENSE "$cabinet_app/Contents/Resources/Cabinet-LICENSE.txt"
cp THIRD_PARTY_NOTICES.md "$cabinet_app/Contents/Resources/THIRD_PARTY_NOTICES.md"
# SwiftPM can embed build-host library search paths; keep only runtime paths.
python3 - "$cabinet_app/Contents/MacOS/Cabinet" "$cabinet_root" <<'PY'
import re, subprocess, sys
binary, root = sys.argv[1:]
commands = subprocess.check_output(['otool', '-l', binary], text=True)
for block in commands.split('Load command ')[1:]:
    if 'cmd LC_RPATH\n' not in block:
        continue
    path = re.search(r'path (.+) \(offset', block).group(1)
    if path.startswith((root + '/', '/Library/Developer/', '/Applications/Xcode')):
        subprocess.run(['xcrun', 'install_name_tool', '-delete_rpath', path, binary], check=True)
PY
xcrun strip -S "$cabinet_app/Contents/MacOS/Cabinet"
# Sparkle's helpers must be signed before their enclosing framework and app.
for cabinet_nested in "$cabinet_framework"/Versions/B/XPCServices/*.xpc \
    "$cabinet_framework/Versions/B/Updater.app" "$cabinet_framework/Versions/B/Autoupdate"; do
    codesign --force --sign "$cabinet_identity" --preserve-metadata=entitlements "$cabinet_nested"
done
codesign --force --sign "$cabinet_identity" "$cabinet_framework"
codesign --force --sign "$cabinet_identity" --identifier "$cabinet_identifier" "$cabinet_app"
codesign --verify --deep --strict "$cabinet_app"
if [ -n "$cabinet_pinned_identity" ] && [ "$cabinet_identity" != '-' ]; then
    codesign --verify --strict -R "=identifier \"$cabinet_identifier\" and certificate leaf = H\"$cabinet_pinned_identity\"" "$cabinet_app"
fi
printf '%s\n' "$cabinet_app"
