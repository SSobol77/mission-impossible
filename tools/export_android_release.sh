#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Export the signed Android App Bundle (Gradle build, preset "Android Release") and verify it (M6-01).
# Requirements: Godot 4.8 ($GODOT_BIN or `godot`), 4.8.stable export templates including
# android_source.zip, JDK 17, Android SDK (platform 36, build-tools 36.1.0) configured in the Godot
# editor settings, network access for Gradle on the first build.
#
# Signing (the key never enters the repository or the export preset):
#   GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD  - the Play upload key (CI: from secrets)
#   --ci-test-key  - when those are unset, sign with a throwaway key generated for this run only.
#                    Such a bundle proves the pipeline but must never be uploaded to Play.
# Output: build/android-release/sky-clans-<version>.aab + .sha256 (+ .test-key marker for test keys).
set -euo pipefail
cd "$(dirname "$0")/.."

test_key=false
for arg in "$@"; do
	case "$arg" in
	--ci-test-key) test_key=true ;;
	*)
		echo "export_android_release: unknown argument $arg" >&2
		exit 2
		;;
	esac
done

GODOT_BIN="${GODOT_BIN:-$(command -v godot || true)}"
[ -n "$GODOT_BIN" ] || { echo "export_android_release: Godot not found (set GODOT_BIN)" >&2; exit 2; }
for tool in keytool jarsigner unzip; do
	command -v "$tool" >/dev/null || { echo "export_android_release: $tool not found (install JDK 17)" >&2; exit 2; }
done

# versionCode must follow docs/08-build-release.md §5: MAJOR*10000 + MINOR*100 + PATCH.
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
IFS=. read -r v_major v_minor v_patch <<<"$version"
expected_code=$((10#$v_major * 10000 + 10#$v_minor * 100 + 10#$v_patch))
preset_code=$(awk '/^\[preset\.[0-9]+\]/{p=0} /^name="Android Release"/{p=1} p&&/^version\/code=/{sub("version/code=","");print;exit}' export_presets.cfg)
if [ "$preset_code" != "$expected_code" ]; then
	echo "export_android_release: version/code=$preset_code in export_presets.cfg, expected $expected_code for $version" >&2
	exit 1
fi

workdir=$(mktemp -d)
cleanup() { rm -rf "$workdir"; }
trap cleanup EXIT

if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ]; then
	if [ "$test_key" != true ]; then
		echo "export_android_release: GODOT_ANDROID_KEYSTORE_RELEASE_PATH/_USER/_PASSWORD not set (or pass --ci-test-key)" >&2
		exit 2
	fi
	# Throwaway key, deleted with $workdir; its random password is never printed.
	password=$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')
	keytool -genkeypair -keystore "$workdir/ci-test.keystore" -storetype PKCS12 -storepass "$password" \
		-alias ci-test -keypass "$password" -keyalg RSA -keysize 2048 -validity 2 \
		-dname "CN=Skies of Clans CI test key (not for upload)" >/dev/null 2>&1
	export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$workdir/ci-test.keystore"
	export GODOT_ANDROID_KEYSTORE_RELEASE_USER="ci-test"
	export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$password"
else
	test_key=false
	[ -f "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" ] || { echo "export_android_release: keystore file not found" >&2; exit 2; }
	[ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-}" ] && [ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ] ||
		{ echo "export_android_release: keystore alias or password missing" >&2; exit 2; }
fi

out_dir=build/android-release
aab="$out_dir/sky-clans-${version}.aab"
rm -rf "$out_dir"
mkdir -p "$out_dir"

# The Gradle template is generated from the export templates on every build (android/ is ignored),
# so a stale template can never mix with a newer engine.
rm -rf android
"$GODOT_BIN" --headless --path . --import >/dev/null
"$GODOT_BIN" --headless --path . --install-android-build-template --export-release "Android Release" "$aab"
[ -s "$aab" ] || { echo "export_android_release: export produced no AAB" >&2; exit 1; }

# Content checks: arm64 engine library only, manifest and packed game data in the base module.
listing=$(unzip -l "$aab")
grep -q "base/lib/arm64-v8a/libgodot_android.so" <<<"$listing" || { echo "export_android_release: arm64 engine library missing" >&2; exit 1; }
grep -q "base/lib/arm64-v8a/libwebrtc_native" <<<"$listing" || { echo "export_android_release: WebRTC library missing" >&2; exit 1; }
if grep -q "base/lib/armeabi-v7a/\|base/lib/x86" <<<"$listing"; then
	echo "export_android_release: unexpected ABI in AAB (only arm64-v8a is enabled)" >&2
	exit 1
fi
grep -q "base/manifest/AndroidManifest.xml" <<<"$listing" || { echo "export_android_release: manifest missing" >&2; exit 1; }
# Godot may place the game data in the base module or in an install-time asset pack module.
echo "AAB modules: $(awk 'NR>3{print $4}' <<<"$listing" | cut -d/ -f1 | sort -u | grep -v '^$' | tr '\n' ' ')"
grep -qE "[[:space:]][A-Za-z0-9_]+/assets/" <<<"$listing" || { echo "export_android_release: no packed assets in AAB" >&2; exit 1; }

# Signature: jarsigner must verify the bundle; print only the certificate fingerprint.
# (No -strict: a Play upload key is self-signed, which -strict would reject.)
if ! jarsigner -verify "$aab" >"$workdir/verify.log" 2>&1 || ! grep -q "jar verified" "$workdir/verify.log"; then
	echo "export_android_release: signature verification failed" >&2
	grep -v -i "password" "$workdir/verify.log" >&2 || true
	exit 1
fi
keytool -printcert -jarfile "$aab" | grep -E "^\s*(Owner|SHA256):" | head -n 2

if [ "$test_key" = true ]; then
	echo "Signed with a throwaway CI key: this bundle cannot be uploaded to Google Play." >"$aab.test-key"
	echo "export_android_release: signed with a throwaway CI test key (not uploadable)"
fi
sha256sum "$aab" | tee "$aab.sha256"
