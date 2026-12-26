#!/bin/bash
# Builds both slices on a Mac. No Homebrew, external runtime or network dependency.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
unset CDPATH
[[ "$(uname -s)" = Darwin ]] || { echo "Packaging requires macOS and Xcode." >&2; exit 1; }

out="$PWD/dist"
mkdir -p "$out"
if [[ -n "$(ls -A "$out")" ]]; then
    echo "dist must be empty. Move any previous release out of dist before building." >&2
    exit 1
fi
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
grep -qF "static let app = \"$version\"" Sources/MacCheckCore/Models.swift
[[ "$(/bin/bash maccheck-cli.sh --version)" = "$version" ]]
if [[ ${GITHUB_REF_TYPE:-} == tag && "$GITHUB_REF_NAME" != "v$version" ]]; then
    echo "Tag and application version do not agree." >&2
    exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/maccheck-build.XXXXXXXX")
mounted=""
cleanup() {
    if [[ -n "$mounted" ]]; then
        hdiutil detach "$mounted" -quiet || { echo "Unmount the disk image at $mounted." >&2; return; }
    fi
    if [[ "$work" == */maccheck-build.???????? ]]; then rm -rf -- "$work"; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
plutil -lint Resources/Info.plist Resources/MacCheck.entitlements

# Developer ID is optional. CI imports a temporary identity separately.
identity="${MACCHECK_SIGN_IDENTITY:--}"
if [[ "$identity" != "-" && -z "${MACCHECK_NOTARY_PROFILE:-}" ]]; then
    echo "An official release signed with Developer ID also requires a notarytool profile." >&2
    exit 1
fi
if [[ "$identity" == "-" ]]; then
    echo 'Ad hoc local signature only. No Apple Developer ID or notarization.'
fi

for arch in x86_64 arm64; do
    swift build -c release --arch "$arch" --product MacCheck
    bin="$(swift build --arch "$arch" -c release --show-bin-path)/MacCheck"
    xcrun lipo "$bin" -verify_arch "$arch"
    cp "$bin" "$work/$arch"
done
xcrun lipo -create "$work/arm64" "$work/x86_64" -output "$work/universal"
xcrun lipo "$work/universal" -verify_arch x86_64 arm64

icons="$work/AppIcon.iconset"
mkdir -p "$icons"
for pixels in 16 32 128 256 512; do
    sips -z "$pixels" "$pixels" Resources/AppIcon.png --out "$icons/icon_${pixels}x${pixels}.png" >/dev/null
    sips -z "$((pixels*2))" "$((pixels*2))" Resources/AppIcon.png --out "$icons/icon_${pixels}x${pixels}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$work/AppIcon.icns"

notarize() {
    local target=$1
    if [[ -n "${MACCHECK_NOTARY_KEYCHAIN:-}" ]]; then
        xcrun notarytool submit "$target" --keychain-profile "$MACCHECK_NOTARY_PROFILE" --keychain "$MACCHECK_NOTARY_KEYCHAIN" --wait
    else
        xcrun notarytool submit "$target" --keychain-profile "$MACCHECK_NOTARY_PROFILE" --wait
    fi
}
verify_app() {
    local app=$1 arch=$2 binary="$1/Contents/MacOS/MacCheck"
    test -x "$binary"
    if [[ "$arch" = universal ]]; then
        xcrun lipo "$binary" -verify_arch arm64 x86_64
    else
        xcrun lipo "$binary" -verify_arch "$arch"
        [[ "$(xcrun lipo "$binary" -archs)" = "$arch" ]]
    fi
    xcrun lipo "$binary" -archs
    codesign --verify --deep --strict --verbose=2 "$app"
    plutil -lint "$app/Contents/Info.plist"
    if otool -L "$binary" | grep -E '^[[:space:]]+(/Users|/usr/local|/opt|/private|/tmp|/Volumes)/'; then
        echo "Build depends on a non-system library." >&2
        exit 1
    fi
    if [[ "$identity" != "-" ]]; then xcrun stapler validate "$app"; fi
}

for arch in arm64 universal; do
    stage="$work/$arch-folder"
    app="$stage/MacCheck.app"
    resources="$app/Contents/Resources"
    mkdir -p "$app/Contents/MacOS" "$resources"
    install -m 755 "$work/$arch" "$app/Contents/MacOS/MacCheck"
    cp Resources/Info.plist "$app/Contents/"
    cp "$work/AppIcon.icns" LICENSE THIRD-PARTY-NOTICES.md "$resources/"
    cp Vendor/ZIPFoundation/Sources/ZIPFoundation/Resources/PrivacyInfo.xcprivacy "$resources/PrivacyInfo.xcprivacy"
    if [[ "$identity" = "-" ]]; then
        codesign --force --sign - --timestamp=none --options runtime --entitlements Resources/MacCheck.entitlements "$app"
    else
        codesign --force --sign "$identity" --timestamp --options runtime --entitlements Resources/MacCheck.entitlements "$app"
        ditto -c -k --keepParent "$app" "$work/$arch-notary.zip"
        notarize "$work/$arch-notary.zip"
        xcrun stapler staple "$app"
    fi
    verify_app "$app" "$arch"
    # Launch the exact bundle executable on a matching host. No diagnostics start automatically.
    if [[ "$arch" = universal || "$arch" = "$(uname -m)" ]]; then
        "$app/Contents/MacOS/MacCheck" &
        pid=$!
        sleep 4
        kill -0 "$pid"
        kill -TERM "$pid"
        wait "$pid" || [[ "$?" -eq 143 ]]
        echo "$arch app startup smoke test passed on $(uname -m)"
    fi
    if [[ "$arch" = universal ]]; then
        ditto -c -k --keepParent "$app" "$out/MacCheck.app.zip"
        unzip -tq "$out/MacCheck.app.zip"
        ditto -x -k "$out/MacCheck.app.zip" "$work/expanded"
        verify_app "$work/expanded/MacCheck.app" universal
        ditto "$app" "$out/MacCheck.app"
    fi
    cp 'Resources/Read Me.txt' "$stage/"
    ln -s /Applications "$stage/Applications"
    dmg="$out/MacCheck-$arch.dmg"
    hdiutil create -quiet -volname "MacCheck" -srcfolder "$stage" -fs HFS+ -format UDZO "$dmg"
    if [[ "$identity" != "-" ]]; then
        codesign --sign "$identity" --timestamp "$dmg"
        notarize "$dmg"
        xcrun stapler staple "$dmg"
        xcrun stapler validate "$dmg"
    fi
    hdiutil verify -quiet "$dmg"
    mountpoint="$work/verify-$arch"
    mkdir "$mountpoint"
    hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mountpoint" "$dmg"
    mounted="$mountpoint"
    verify_app "$mountpoint/MacCheck.app" "$arch"
    cmp "$app/Contents/MacOS/MacCheck" "$mountpoint/MacCheck.app/Contents/MacOS/MacCheck"
    hdiutil detach -quiet "$mountpoint"
    mounted=""
done

install -m 755 maccheck-cli.sh "$out/maccheck-cli.sh"
(
    cd "$out"
    shasum -a 256 MacCheck-arm64.dmg MacCheck-universal.dmg MacCheck.app.zip maccheck-cli.sh > SHA256SUMS.txt
    shasum -a 256 -c SHA256SUMS.txt
)
echo "MacCheck $version release files verified in dist."
