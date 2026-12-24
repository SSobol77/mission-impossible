#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Export the x86_64 debug APK for the Android Studio emulator (preset "Android Emulator", M6-10) and verify it.
# The preset carries the custom feature tag `emulator`, which selects the Compatibility renderer through
# renderer/rendering_method.emulator in project.godot: Vulkan through the emulator's host GPU can crash the
# whole virtual machine (KVM "Bad address"). The ARM64 "Android" preset stays on the Mobile renderer.
# Requirements: Godot 4.8 ($GODOT_BIN or `godot`), 4.8.stable Android export templates, JDK 17+,
# Android SDK build-tools (apksigner) configured in Godot Editor Settings -> Export -> Android.
# Debug signing: uses $GODOT_ANDROID_KEYSTORE_DEBUG_{PATH,USER,PASSWORD} when set, otherwise the
# conventional ~/.android/debug.keystore (created with keytool if missing).
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT_BIN="${GODOT_BIN:-$(command -v godot || true)}"
[ -n "$GODOT_BIN" ] || { echo "export_android_emulator: Godot not found (set GODOT_BIN)" >&2; exit 2; }
command -v keytool >/dev/null || { echo "export_android_emulator: keytool not found (install JDK 17)" >&2; exit 2; }

# versionCode must follow docs/08-build-release.md §5: MAJOR*10000 + MINOR*100 + PATCH.
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
IFS=. read -r v_major v_minor v_patch <<<"$version"
expected_code=$((10#$v_major * 10000 + 10#$v_minor * 100 + 10#$v_patch))
# The [preset.N.options] header does not reset the match, so the options of the Android preset are read.
preset_code=$(awk '/^\[preset\.[0-9]+\]/{p=0} /^name="Android Emulator"/{p=1} p&&/^version\/code=/{sub("version/code=","");print;exit}' export_presets.cfg)
if [ "$preset_code" != "$expected_code" ]; then
	echo "export_android_emulator: version/code=$preset_code in export_presets.cfg, expected $expected_code for $version" >&2
	exit 1
fi

if [ -z "${GODOT_ANDROID_KEYSTORE_DEBUG_PATH:-}" ]; then
	keystore="$HOME/.android/debug.keystore"
	if [ ! -f "$keystore" ]; then
		mkdir -p "$(dirname "$keystore")"
		keytool -genkeypair -v -keystore "$keystore" -storepass android -alias androiddebugkey \
			-keypass android -keyalg RSA -keysize 2048 -validity 10000 \
			-dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
	fi
	export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$keystore"
	export GODOT_ANDROID_KEYSTORE_DEBUG_USER="androiddebugkey"
	export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="android"
fi

out_dir=build/android-emulator
apk="$out_dir/sky-clans-${version}-emulator-x86_64-debug.apk"
rm -rf "$out_dir"
mkdir -p "$out_dir"

"$GODOT_BIN" --headless --path . --import >/dev/null
"$GODOT_BIN" --headless --path . --export-debug "Android Emulator" "$apk"
[ -s "$apk" ] || { echo "export_android_emulator: export produced no APK" >&2; exit 1; }

# Content checks: the native engine library for x86_64 only, and the exported game data.
listing=$(unzip -l "$apk")
grep -q "lib/x86_64/libgodot_android.so" <<<"$listing" || { echo "export_android_emulator: x86_64 engine library missing" >&2; exit 1; }
grep -q "lib/x86_64/libwebrtc_native" <<<"$listing" || { echo "export_android_emulator: WebRTC library missing" >&2; exit 1; }
if grep -q "lib/armeabi-v7a/\|lib/arm64-v8a/\|lib/x86/" <<<"$listing"; then
	echo "export_android_emulator: unexpected ABI in APK (only x86_64 is enabled)" >&2
	exit 1
fi
grep -q "assets/" <<<"$listing" || { echo "export_android_emulator: no packed assets in APK" >&2; exit 1; }

# Signature check with the newest apksigner available in the SDK, when the SDK path is known.
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -n "$sdk" ] && apksigner=$(ls -d "$sdk"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -n1) && [ -n "$apksigner" ]; then
	"$apksigner" verify --verbose "$apk" | head -n 5
else
	echo "export_android_emulator: apksigner not found, signature not verified" >&2
fi

sha256sum "$apk" | tee "$apk.sha256"
