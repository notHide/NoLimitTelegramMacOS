#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

export PATH="/opt/homebrew/bin:$HOME/.cargo/bin:$PATH"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export CMAKE_POLICY_VERSION_MINIMUM=3.5
export CARGO_PROFILE_RELEASE_OPT_LEVEL=2
export CARGO_PROFILE_RELEASE_DEBUG=1

sh scripts/prepare-telegram-ios.sh

XCODE_MAJOR="$(xcodebuild -version | awk '/Xcode/{split($2,a,"."); print a[1]}')"
APPLIED_XCODE27=0
cleanup() {
    if [ "$APPLIED_XCODE27" = "1" ]; then
        sh scripts/xcode27.sh revert || true
        git checkout -- packages/DustLayer/Package.swift || true
        git -C submodules/telegram-ios checkout -- submodules/TelegramCore/Package.swift submodules/MetalEngine/Package.swift || true
    fi
}
trap cleanup EXIT

if [ "${XCODE_MAJOR:-0}" -ge 27 ]; then
    sh scripts/xcode27.sh apply || true
    perl -0pi -e 's/\.unsafeFlags\(\["-warnings-as-errors"\]\)/.unsafeFlags(["-warnings-as-errors", "-Wwarning", "ImplicitStrongCapture"])/ unless /ImplicitStrongCapture/;' submodules/telegram-ios/submodules/TelegramCore/Package.swift
    APPLIED_XCODE27=1
fi

sh scripts/configure_frameworks.sh

DERIVED_DATA="${HIDEGRAM_DERIVED_DATA:-/tmp/dd-hidegram}"
xcodebuild \
    -workspace Telegram-Mac.xcworkspace \
    -scheme Release \
    -configuration Release \
    -skipPackagePluginValidation \
    -destination 'platform=macOS,arch=arm64' \
    ARCHS=arm64 \
    ONLY_ACTIVE_ARCH=YES \
    MACOSX_DEPLOYMENT_TARGET=12.0 \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO \
    DEVELOPMENT_TEAM="" \
    PROVISIONING_PROFILE_SPECIFIER="" \
    -xcconfig buildbox/swift-optimization.xcconfig \
    -derivedDataPath "$DERIVED_DATA" \
    COMPILER_INDEX_STORE_ENABLE=NO \
    build

SRC="$DERIVED_DATA/Build/Products/Release/Telegram.app"
DST="${HIDEGRAM_APP_PATH:-/Applications/Hidegram.app}"

pkill -f "$DST/Contents/" 2>/dev/null || true
sleep 1
mkdir -p "$(dirname "$DST")"
rm -rf "$DST"
ditto "$SRC" "$DST"

/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.nothide.Hidegram" "$DST/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName Hidegram" "$DST/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName Hidegram" "$DST/Contents/Info.plist" 2>/dev/null || \
    /usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string Hidegram" "$DST/Contents/Info.plist"

if [ -f "$DST/Contents/PlugIns/TelegramShare.appex/Contents/Info.plist" ]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.nothide.Hidegram.TelegramShare" "$DST/Contents/PlugIns/TelegramShare.appex/Contents/Info.plist"
fi

rewrite_xpcs() {
    local dir="$1"
    [ -d "$dir" ] || return 0
    for xpc in "$dir"/*.xpc; do
        [ -d "$xpc" ] || continue
        local name plist old_id new_id old_name new_name
        name="$(basename "$xpc" .xpc)"
        case "$name" in
            LoomCompileService|LoomCMSVerifier|CallsMediaHelper)
                continue
                ;;
        esac
        plist="$xpc/Contents/Info.plist"
        old_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")"
        new_id="${old_id/ru.keepcoder.Telegram./com.nothide.Hidegram.}"
        /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $new_id" "$plist"
        old_name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$plist" 2>/dev/null || true)"
        if [ -n "$old_name" ]; then
            new_name="${old_name/Telegram/Hidegram}"
            /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $new_name" "$plist"
        fi
    done
}

rewrite_xpcs "$DST/Contents/XPCServices"
rewrite_xpcs "$DST/Contents/PlugIns/TelegramShare.appex/Contents/XPCServices"
xattr -cr "$DST"

SIGN_ID="${HIDEGRAM_SIGN_IDENTITY:-}"
if [ -z "$SIGN_ID" ]; then
    SIGN_ID="-"
    PROBE="$(mktemp /tmp/hidegram-cert-probe.XXXXXX)"
    cp "$DST/Contents/Helpers/TelegramUpdateDelta" "$PROBE"
    for candidate in $(security find-identity -v -p codesigning | awk '/Apple Development:/ {print $2}'); do
        [ -n "$candidate" ] || continue
        if codesign --force --sign "$candidate" "$PROBE" >/dev/null 2>&1; then
            if spctl -a -t exec -vvv "$PROBE" 2>&1 | grep -q "origin=Apple Development:"; then
                SIGN_ID="$candidate"
                break
            fi
        fi
    done
    rm -f "$PROBE"
fi

if [ -d "$DST/Contents/Frameworks/Sparkle.framework" ]; then
    find "$DST/Contents/Frameworks/Sparkle.framework" -type d \( -name "*.xpc" -o -name "*.app" \) -print0 | while IFS= read -r -d '' nested; do
        codesign --force --sign "$SIGN_ID" "$nested"
    done
    for bin in "$DST/Contents/Frameworks/Sparkle.framework/Versions/B/Autoupdate" "$DST/Contents/Frameworks/Sparkle.framework/Versions/A/Resources/Autoupdate.app"; do
        if [ -e "$bin" ]; then
            codesign --force --sign "$SIGN_ID" "$bin"
        fi
    done
    codesign --force --sign "$SIGN_ID" "$DST/Contents/Frameworks/Sparkle.framework"
fi

codesign --force --sign "$SIGN_ID" "$DST/Contents/Frameworks/SharedCore.framework"

for helper in "$DST/Contents/Helpers"/*; do
    if [ -e "$helper" ]; then
        codesign --force --sign "$SIGN_ID" "$helper"
    fi
done

for xpc in "$DST/Contents/XPCServices"/*.xpc; do
    name="$(basename "$xpc" .xpc)"
    ent="Telegram-Mac/$name/$name.entitlements"
    if [ -f "$ent" ]; then
        codesign --force --sign "$SIGN_ID" --entitlements "$ent" "$xpc"
    else
        codesign --force --sign "$SIGN_ID" "$xpc"
    fi
done

if [ -d "$DST/Contents/PlugIns/TelegramShare.appex" ]; then
    if [ -d "$DST/Contents/PlugIns/TelegramShare.appex/Contents/XPCServices" ]; then
        for xpc in "$DST/Contents/PlugIns/TelegramShare.appex/Contents/XPCServices"/*.xpc; do
            name="$(basename "$xpc" .xpc)"
            ent="Telegram-Mac/$name/$name.entitlements"
            if [ -f "$ent" ]; then
                codesign --force --sign "$SIGN_ID" --entitlements "$ent" "$xpc"
            else
                codesign --force --sign "$SIGN_ID" "$xpc"
            fi
        done
    fi
    codesign --force --sign "$SIGN_ID" --entitlements "TelegramShare/TelegramShare.entitlements" "$DST/Contents/PlugIns/TelegramShare.appex"
fi

codesign --force --sign "$SIGN_ID" --entitlements "Telegram-Mac/Telegram-Mac.entitlements" "$DST"
codesign --verify --deep --strict "$DST"
echo "Installed $DST"
