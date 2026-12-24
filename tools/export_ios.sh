#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# iOS build on macOS (M6-02): Godot exports the Xcode project (preset "iOS"), then
#   --unsigned  xcodebuild archives it without code signing: proves that the project compiles for
#               arm64 iPhone/iPad; the .xcarchive cannot be installed.
#   --simulator xcodebuild builds the same project for the iOS Simulator (arm64, or x86_64 under
#               Rosetta when the template has no arm64 simulator library) and ad-hoc signs the .app,
#               so tools/ios_simulator_smoke.sh can install and run it.
#   (default)   Godot archives and exports a signed IPA (App Store method) with the identity and
#               provisioning profile already installed in the keychain (see build-ios.yml).
# Environment:
#   IOS_TEAM_ID                     Apple Developer team ID (required for signed builds)
#   IOS_PROVISIONING_PROFILE_UUID   UUID of the installed App Store profile (signed builds)
#   GODOT_BIN                       Godot 4.8 editor binary (default: `godot`)
# The team ID and profile UUID are written into export_presets.cfg for the export only; the file is
# restored on exit, so they never end up in a commit.
# Output: build/ios/sky-clans.xcarchive.zip (unsigned), build/ios/sky-clans.ipa (signed) + .sha256,
#         or build/ios/simulator/sky-clans.app (--simulator)
set -euo pipefail
cd "$(dirname "$0")/.."

unsigned=false
simulator=false
for arg in "$@"; do
	case "$arg" in
	--unsigned) unsigned=true ;;
	--simulator)
		unsigned=true
		simulator=true
		;;
	*)
		echo "export_ios: unknown argument $arg" >&2
		exit 2
		;;
	esac
done

[ "$(uname -s)" = Darwin ] || { echo "export_ios: needs macOS with Xcode" >&2; exit 2; }
command -v xcodebuild >/dev/null || { echo "export_ios: xcodebuild not found (install Xcode)" >&2; exit 2; }
GODOT_BIN="${GODOT_BIN:-$(command -v godot || true)}"
[ -n "$GODOT_BIN" ] || { echo "export_ios: Godot not found (set GODOT_BIN)" >&2; exit 2; }

if [ "$unsigned" = true ]; then
	# Any well-formed ID lets Godot write the project; nothing is signed with it.
	team_id="${IOS_TEAM_ID:-0000000000}"
	profile_uuid=""
else
	team_id="${IOS_TEAM_ID:-}"
	profile_uuid="${IOS_PROVISIONING_PROFILE_UUID:-}"
	[ -n "$team_id" ] && [ -n "$profile_uuid" ] ||
		{ echo "export_ios: IOS_TEAM_ID and IOS_PROVISIONING_PROFILE_UUID are required (or pass --unsigned)" >&2; exit 2; }
fi
[[ "$team_id" =~ ^[A-Z0-9]{10}$ ]] || { echo "export_ios: IOS_TEAM_ID must be 10 upper-case letters/digits" >&2; exit 2; }

backup=$(mktemp)
cp export_presets.cfg "$backup"
project_backup=$(mktemp)
cp project.godot "$project_backup"
restore() {
	cp "$backup" export_presets.cfg && rm -f "$backup"
	cp "$project_backup" project.godot && rm -f "$project_backup"
}
trap restore EXIT

if [ "$simulator" = true ]; then
	# Godot builds its simulator library without Vulkan and Metal (platform/ios/detect.py): only the
	# Compatibility renderer exists. It has to be the project setting; as launch arguments the app
	# gets a GL context whose limits are all 0 and crashes while drawing. Restored on exit.
	python3 - <<'PY'
import re
from pathlib import Path

path = Path("project.godot")
text = path.read_text(encoding="utf-8")
for key in ("renderer/rendering_method", "renderer/rendering_method.mobile"):
    text, count = re.subn(rf'(?m)^{re.escape(key)}="[^"]*"$', f'{key}="gl_compatibility"', text)
    if count != 1:
        raise SystemExit(f"export_ios: {key} missing in project.godot")
path.write_text(text, encoding="utf-8")
PY
fi

# Patch only the options section of the preset named "iOS".
python3 - "$team_id" "$profile_uuid" "$unsigned" <<'PY'
import re
import sys
from pathlib import Path

team_id, profile_uuid, unsigned = sys.argv[1], sys.argv[2], sys.argv[3] == "true"
path = Path("export_presets.cfg")
text = path.read_text(encoding="utf-8")
sections = re.split(r"(?m)^(?=\[preset\.)", text)
number = next(
    re.match(r"\[preset\.(\d+)\]", s).group(1)
    for s in sections
    if re.match(r"\[preset\.\d+\]", s) and re.search(r'(?m)^name="iOS"$', s)
)
values = {"application/app_store_team_id": f'"{team_id}"'}
if not unsigned:
    values["application/provisioning_profile_uuid_release"] = f'"{profile_uuid}"'
    values["application/export_project_only"] = "false"
for index, section in enumerate(sections):
    if section.startswith(f"[preset.{number}.options]"):
        for key, value in values.items():
            section, count = re.subn(rf"(?m)^{re.escape(key)}=.*$", f"{key}={value}", section)
            if count != 1:
                sys.exit(f"export_ios: option {key} missing in the iOS preset")
        sections[index] = section
path.write_text("".join(sections), encoding="utf-8")
PY

# The Local Network prompt must be in the app in every language of the game (M9-07).
check_info_strings() {
	local app="$1" source name
	/usr/libexec/PlistBuddy -c 'Print :NSLocalNetworkUsageDescription' "$app/Info.plist" >/dev/null ||
		{ echo "export_ios: Info.plist has no NSLocalNetworkUsageDescription" >&2; return 1; }
	# English is the Info.plist text itself (the template's en.lproj has no such key).
	for source in packaging/ios/*.lproj; do
		name=$(basename "$source")
		plutil -extract NSLocalNetworkUsageDescription raw -o - "$app/$name/InfoPlist.strings" ||
			{ echo "export_ios: $name/InfoPlist.strings missing in the app" >&2; find "$app" -name "*.strings" >&2; return 1; }
	done
}

# WebRTC extension (M9-09): Godot turns the dylib into an embedded framework.
check_webrtc() {
	local app="$1" library
	library=$(find "$app/Frameworks" -type f -name "libwebrtc_native*" 2>/dev/null | head -n 1)
	[ -n "$library" ] || { echo "export_ios: WebRTC library is not in the app" >&2; find "$app" -maxdepth 2 >&2; return 1; }
	echo "WebRTC library: ${library#"$app/"} ($(lipo -archs "$library"))"
}

version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
out_dir=build/ios
rm -rf "$out_dir"
mkdir -p "$out_dir"

"$GODOT_BIN" --headless --path . --import >/dev/null
"$GODOT_BIN" --headless --path . --export-release "iOS" "$out_dir/sky-clans.ipa"

if [ "$simulator" = true ]; then
	[ -d "$out_dir/sky-clans.xcodeproj" ] || { echo "export_ios: Godot wrote no Xcode project" >&2; exit 1; }
	# The exported project links libgodot and MoltenVK for device builds only: a simulator link
	# reports just "_main" undefined because no Godot library is on the link line at all. The
	# simulator slices of both xcframeworks are therefore passed to the linker explicitly.
	sim_lib=$(find "$PWD/$out_dir" -path "*ios-arm64_x86_64-simulator/libgodot.a" -print -quit)
	sim_mvk=$(find "$PWD/$out_dir" -path "*MoltenVK.xcframework/ios-arm64_x86_64-simulator/libMoltenVK.a" -print -quit)
	[ -n "$sim_lib" ] || { echo "export_ios: template has no simulator slice of libgodot" >&2; exit 1; }
	# The xcframework slice is named arm64_x86_64, but the official 4.8 template ships libgodot for the
	# simulator as x86_64 only. The build uses arm64 when the slice has it, otherwise x86_64, which
	# Apple silicon runs through Rosetta. Every symbol check looks at that one member.
	sim_archs=$(lipo -archs "$sim_lib" 2>/dev/null || echo unknown)
	case " $sim_archs " in
	*" arm64 "*) sim_arch=arm64 ;;
	*" x86_64 "*) sim_arch=x86_64 ;;
	*) echo "export_ios: simulator libgodot has no usable architecture ($sim_archs)" >&2; exit 1 ;;
	esac
	echo "export_ios: simulator libgodot archs: $sim_archs; building $sim_arch"
	for lib in $(find "$PWD/$out_dir" -path "*-simulator/*.a" | sort); do
		echo "export_ios:   $(basename "$(dirname "$lib")")/$(basename "$lib"): $(lipo -archs "$lib" 2>/dev/null || echo unknown)"
	done
	extra_ldflags="$sim_lib${sim_mvk:+ $sim_mvk}"
	sim_ak=$(find "$PWD/$out_dir" -path "*-simulator/libaccesskit.a" -print -quit)
	if [ -n "$sim_ak" ] && ! lipo -archs "$sim_ak" 2>/dev/null | grep -qw "$sim_arch"; then
		# The template's AccessKit simulator library lacks this architecture (4.8: arm64 only, while
		# libgodot is x86_64 only). For this test build only, every AccessKit function libgodot needs
		# is linked as a no-op that returns 0, so the screen-reader bridge does nothing in this build
		# (the smoke test still proves the game starts). Device builds link the real AccessKit.
		ak_dir="$PWD/$out_dir/simulator-shim"
		mkdir -p "$ak_dir"
		ak_syms=$(nm -arch "$sim_arch" -u "$sim_lib" 2>/dev/null | awk '/^_accesskit_/ { print substr($1, 2) }' | sort -u)
		[ -n "$ak_syms" ] || { echo "export_ios: no AccessKit symbols to stub" >&2; exit 1; }
		{
			echo "/* Generated by tools/export_ios.sh --simulator: no-op AccessKit for the $sim_arch simulator. */"
			for sym in $ak_syms; do
				echo "void *$sym(void) { return 0; }"
			done
		} >"$ak_dir/accesskit_stub.c"
		xcrun -sdk iphonesimulator clang -target "$sim_arch-apple-ios15.0-simulator" -w \
			-c "$ak_dir/accesskit_stub.c" -o "$ak_dir/accesskit_stub.o"
		extra_ldflags="$ak_dir/accesskit_stub.o $extra_ldflags"
		echo "export_ios: AccessKit has no $sim_arch simulator slice; linked $(echo "$ak_syms" | wc -l | tr -d ' ') no-op stubs"
	fi
	if ! nm -arch "$sim_arch" -gU "$sim_lib" 2>/dev/null | awk '$2 == "T" && $3 == "_main" { found = 1 } END { exit !found }'; then
		# No C main in the slice: a one-line shim calls the C++ entry point apple_embedded_main.
		nm -arch "$sim_arch" -gU "$sim_lib" 2>/dev/null | grep -q " T __Z19apple_embedded_mainiPPc$" ||
			{ echo "export_ios: simulator libgodot exports neither main nor apple_embedded_main" >&2; exit 1; }
		shim_dir="$PWD/$out_dir/simulator-shim"
		mkdir -p "$shim_dir"
		cat >"$shim_dir/main_simulator.mm" <<'MM'
// Generated by tools/export_ios.sh --simulator: C entry point for the iOS Simulator build.
extern int apple_embedded_main(int argc, char **argv);

int main(int argc, char *argv[]) {
	return apple_embedded_main(argc, argv);
}
MM
		xcrun -sdk iphonesimulator clang++ -std=c++17 -target "$sim_arch-apple-ios15.0-simulator" \
			-c "$shim_dir/main_simulator.mm" -o "$shim_dir/main_simulator.o"
		extra_ldflags="$shim_dir/main_simulator.o $extra_ldflags"
		echo "export_ios: simulator slice has no main; linking the apple_embedded_main shim"
	fi
	grep -E "libgodot|xcframework" "$out_dir/sky-clans.xcodeproj/project.pbxproj" | sed 's/^[[:space:]]*//' | sort -u | head -n 12 || true
	xcodebuild -project "$out_dir/sky-clans.xcodeproj" -scheme sky-clans -sdk iphonesimulator \
		-configuration Release -destination "generic/platform=iOS Simulator" \
		-derivedDataPath "$out_dir/derived" ARCHS="$sim_arch" EXCLUDED_ARCHS="" ONLY_ACTIVE_ARCH=NO \
		CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
		${extra_ldflags:+"OTHER_LDFLAGS=\$(inherited) $extra_ldflags"} \
		build >"$out_dir/xcodebuild.log" 2>&1 || {
		grep -E -A3 "error:|Undefined symbols|\*\* BUILD" "$out_dir/xcodebuild.log" | head -n 60 >&2
		grep -E "^Ld |main\.(m|mm|o)|Undefined symbols|referenced from" -A2 "$out_dir/xcodebuild.log" | head -n 40 >&2
		echo "export_ios: xcodebuild simulator build failed (full log: $out_dir/xcodebuild.log)" >&2
		exit 1
	}
	tail -n 3 "$out_dir/xcodebuild.log"
	built=$(find "$out_dir/derived/Build/Products/Release-iphonesimulator" -maxdepth 1 -name "*.app" | head -n 1)
	[ -n "$built" ] || { echo "export_ios: simulator build produced no .app" >&2; exit 1; }
	mkdir -p "$out_dir/simulator"
	app="$out_dir/simulator/sky-clans.app"
	rm -rf "$app"
	ditto "$built" "$app"
	binary="$app/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Info.plist")"
	lipo -archs "$binary" | grep -q "$sim_arch" || { echo "export_ios: simulator executable is not $sim_arch" >&2; exit 1; }
	ls "$app"/*.pck >/dev/null 2>&1 || { echo "export_ios: no game data (.pck) in the app" >&2; exit 1; }
	check_info_strings "$app"
	check_webrtc "$app"
	# The device build requires arm64 and an A12 GPU (UIRequiredDeviceCapabilities); an x86_64
	# simulator meets neither, and SpringBoard may refuse the launch. Only this test copy drops the key.
	if [ "$sim_arch" != arm64 ] &&
		/usr/libexec/PlistBuddy -c 'Print :UIRequiredDeviceCapabilities' "$app/Info.plist" 2>/dev/null; then
		/usr/libexec/PlistBuddy -c 'Delete :UIRequiredDeviceCapabilities' "$app/Info.plist"
	fi
	# Simulators refuse unsigned code on Apple silicon; an ad-hoc signature needs no identity.
	codesign --force --deep --sign - "$app"
	codesign --verify --deep --strict "$app"
	echo "Simulator app: $app (bundle id $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist"))"
	exit 0
elif [ "$unsigned" = true ]; then
	[ -d "$out_dir/sky-clans.xcodeproj" ] || { echo "export_ios: Godot wrote no Xcode project" >&2; exit 1; }
	xcodebuild -project "$out_dir/sky-clans.xcodeproj" -scheme sky-clans -sdk iphoneos \
		-configuration Release -destination "generic/platform=iOS" \
		-archivePath "$out_dir/sky-clans.xcarchive" \
		CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
		archive >"$out_dir/xcodebuild.log" 2>&1 || {
		grep -E "error:|Undefined symbols|referenced from|\*\* ARCHIVE" "$out_dir/xcodebuild.log" | head -n 40 >&2
		echo "export_ios: xcodebuild archive failed (full log: $out_dir/xcodebuild.log)" >&2
		exit 1
	}
	tail -n 3 "$out_dir/xcodebuild.log"
	app=$(find "$out_dir/sky-clans.xcarchive/Products/Applications" -maxdepth 1 -name "*.app" | head -n 1)
	[ -n "$app" ] || { echo "export_ios: archive contains no .app" >&2; exit 1; }
	binary="$app/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Info.plist")"
	lipo -archs "$binary" | grep -q arm64 || { echo "export_ios: executable is not arm64" >&2; exit 1; }
	ls "$app"/*.pck >/dev/null 2>&1 || { echo "export_ios: no game data (.pck) in the app" >&2; exit 1; }
	check_info_strings "$app"
	check_webrtc "$app"
	echo "bundle id: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")," \
		"version $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Info.plist")," \
		"minimum iOS $(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$app/Info.plist")"
	(cd "$out_dir" && ditto -c -k --keepParent sky-clans.xcarchive "sky-clans-${version}-unsigned.xcarchive.zip")
	artifact="$out_dir/sky-clans-${version}-unsigned.xcarchive.zip"
	echo "Unsigned archive: it proves the build, it cannot be installed or uploaded." >"$artifact.unsigned"
else
	ipa=$(find "$out_dir" -maxdepth 2 -name "*.ipa" | head -n 1)
	[ -n "$ipa" ] || { echo "export_ios: Godot produced no IPA" >&2; exit 1; }
	artifact="$out_dir/sky-clans-${version}.ipa"
	[ "$ipa" = "$artifact" ] || mv "$ipa" "$artifact"
	# Signature check of the app inside the IPA; prints only the authority chain, no secrets.
	check=$(mktemp -d)
	ditto -x -k "$artifact" "$check"
	codesign --verify --deep --strict "$check"/Payload/*.app
	app=$(find "$check/Payload" -maxdepth 1 -name "*.app" | head -n 1)
	check_info_strings "$app"
	check_webrtc "$app"
	codesign -dv "$check"/Payload/*.app 2>&1 | grep -E "^(Authority|TeamIdentifier)=" || true
	rm -rf "$check"
fi
shasum -a 256 "$artifact" | tee "$artifact.sha256"
