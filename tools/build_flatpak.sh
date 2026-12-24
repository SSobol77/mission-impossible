#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Build the Flatpak bundle build/sky-clans-linux-x86_64.flatpak (M8-01) from the Linux release export.
# Needs: build/linux/sky-clans.x86_64 (tools/export_linux.sh), flatpak, flatpak-builder,
# appstreamcli, desktop-file-validate, and the Flathub remote for the runtime/SDK download.
# Usage: tools/build_flatpak.sh [--install]   (--install also installs the bundle for this user)
set -euo pipefail
cd "$(dirname "$0")/.."

APP_ID=io.github.ssobol77.SkyClans
src=packaging/flatpak
stage=build/flatpak/src
bundle=build/sky-clans-linux-x86_64.flatpak
install_bundle=0
[ "${1:-}" = "--install" ] && install_bundle=1

for tool in flatpak flatpak-builder appstreamcli desktop-file-validate; do
	command -v "$tool" >/dev/null || { echo "build_flatpak: $tool not found" >&2; exit 2; }
done
[ -x build/linux/sky-clans.x86_64 ] || { echo "build_flatpak: run tools/export_linux.sh first" >&2; exit 2; }

appstreamcli validate --no-net "$src/$APP_ID.metainfo.xml"
desktop-file-validate "$src/$APP_ID.desktop"

rm -rf build/flatpak "$bundle"
mkdir -p "$stage"
cp "$src/$APP_ID.yml" "$src/$APP_ID.desktop" "$src/$APP_ID.metainfo.xml" "$src/sky-clans.sh" "$stage/"
cp build/linux/sky-clans.x86_64 build/linux/libwebrtc_native.linux.template_release.x86_64.so \
	build/linux/THIRD_PARTY_LICENSES.txt LICENSE "$stage/"
# Icons come from the committed M8-03 set (tools/gen_app_icons.py).
for size in 64 128 256 512; do
	cp "assets/branding/linux/ui_neu_appicon_$size.png" "$stage/icon-$size.png"
done

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak-builder --user --install-deps-from=flathub --disable-rofiles-fuse --force-clean \
	--repo=build/flatpak/repo build/flatpak/app "$stage/$APP_ID.yml"
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
	build/flatpak/repo "$bundle" "$APP_ID"
sha256sum "$bundle" | tee "$bundle.sha256"

if [ "$install_bundle" = 1 ]; then
	flatpak install --user -y --noninteractive --reinstall --bundle "$bundle"
fi
