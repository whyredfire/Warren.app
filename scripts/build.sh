#!/bin/sh
# Builds an Apple silicon, ad-hoc signed Warren.app into ./build.
# Set SIGN_IDENTITY to sign with a certificate instead.
set -eu
cd "$(dirname "$0")/.."

SIGN_IDENTITY="${SIGN_IDENTITY:--}"
HELPER_LABEL="dev.whyredfire.warren.helper"
APP="build/Warren.app"
HELPER="$APP/Contents/Library/LaunchServices/$HELPER_LABEL"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Sources/Warren/UI/macOS/Info.plist)"
BUILD="$(git rev-list --count HEAD)"
# The app reinstalls the helper when their versions differ, so a bump must change both.
HELPER_VERSION="$(sed -n 's/^[[:space:]]*version[[:space:]]*=[[:space:]]*"\([0-9]*\)"$/\1/p' Sources/WireGuardHelper/main.go)"
if [ -z "$HELPER_VERSION" ] || ! grep -q "static let version = \"$HELPER_VERSION\"" Sources/Warren/Tunnel/HelperClient.swift; then
    echo "The helper's version in main.go and HelperClient.swift differ" >&2
    exit 1
fi
GO_VERSION="$(cd Sources/WireGuardHelper && go list -m -f '{{.Version}}' golang.zx2c4.com/wireguard | sed 's/.*-//' | cut -c1-8)"

swift build -c release --arch arm64 --product Warren
BIN="$(swift build -c release --arch arm64 --show-bin-path)"

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$(dirname "$HELPER")"

# wireguard-go's timers must count time asleep, so build the helper with Go's runtime patched to
# use mach_continuous_time, which unlike mach_absolute_time keeps running while the Mac sleeps.
GOROOT_PATCHED="$PWD/.build/goroot-$(go env GOVERSION)"
if [ ! -f "$GOROOT_PATCHED/.patched" ]; then
    rm -rf .build/goroot-*
    rsync -a --exclude=pkg/obj/go-build "$(go env GOROOT)/" "$GOROOT_PATCHED/"
    patch -p1 -f -N -r- -d "$GOROOT_PATCHED" < Sources/WireGuardHelper/goruntime-boottime-over-monotonic.diff
    touch "$GOROOT_PATCHED/.patched"
fi
(cd Sources/WireGuardHelper && GOROOT="$GOROOT_PATCHED" CGO_ENABLED=1 GOARCH=arm64 \
    CGO_CFLAGS=-mmacosx-version-min=26.0 CGO_LDFLAGS=-mmacosx-version-min=26.0 \
    go build -trimpath -ldflags=-w -o "$OLDPWD/$HELPER" .)

sed -e "s/\$(VERSION_ID)/$BUILD/g" -e "s/\$(WIREGUARD_GO_VERSION)/$GO_VERSION/g" \
    Sources/Warren/UI/macOS/Info.plist > "$APP/Contents/Info.plist"
cp "$BIN/Warren" "$APP/Contents/MacOS/"
mkdir -p "$APP/Contents/Frameworks"
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$APP/Contents/Frameworks/Sparkle.framework"
FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
# Sparkle ships universal; keep only the Apple silicon half of each binary.
for binary in Sparkle Autoupdate Updater.app/Contents/MacOS/Updater \
    XPCServices/Downloader.xpc/Contents/MacOS/Downloader XPCServices/Installer.xpc/Contents/MacOS/Installer; do
    lipo "$FRAMEWORK/$binary" -thin arm64 -output "$FRAMEWORK/$binary"
done
cp -R Sources/Warren/UI/macOS/Resources/ Sources/Warren/*.lproj "$APP/Contents/Resources/"
for license in "WireGuard:LICENSE" "Tailscale:Sources/WireGuardHelper/internal/tailscale/LICENSE" \
    "wireguard-go:Sources/WireGuardHelper/internal/bind/LICENSE"; do
    printf '%s\n\n%s\n\n\n' "${license%%:*}" "$(cat "${license#*:}")"
done > "$APP/Contents/Resources/Acknowledgements.txt"

# Sign inside-out: Sparkle's nested executables, the framework, the helper, then the app.
for item in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
    codesign --force --options runtime --sign "$SIGN_IDENTITY" "$FRAMEWORK/$item"
done
codesign --force --options runtime --sign "$SIGN_IDENTITY" "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --options runtime --sign "$SIGN_IDENTITY" --identifier "$HELPER_LABEL" "$HELPER"
ENTITLEMENTS=Sources/Warren/UI/macOS/Warren.entitlements
case "$SIGN_IDENTITY" in
    "Developer ID Application:"*)
        # A Developer ID ties Sparkle to the app by its team, so the app only needs Location access.
        cp "$ENTITLEMENTS" build/Warren.entitlements
        /usr/libexec/PlistBuddy -c "Delete :com.apple.security.cs.disable-library-validation" build/Warren.entitlements
        ENTITLEMENTS=build/Warren.entitlements
        ;;
esac
codesign --force --options runtime --sign "$SIGN_IDENTITY" --entitlements "$ENTITLEMENTS" "$APP"
codesign --verify --deep --strict "$APP"

echo "Built $APP $VERSION ($BUILD)"
