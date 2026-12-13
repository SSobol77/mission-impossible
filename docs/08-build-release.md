# 08 — Build, CI and Release

## 1. Developer workstation (Debian / Fedora)

```bash
# Godot 4.8 editor (official binary, not distro package, to pin the version)
#   https://godotengine.org/download/linux/  → Godot_v4.8-stable_linux.x86_64
# Export templates: Editor → Manage Export Templates → Download (4.8.stable)

# Debian 12/13
sudo apt install git git-lfs python3 python3-venv openjdk-17-jdk flatpak flatpak-builder
# Fedora 40+
sudo dnf install git git-lfs python3 java-17-openjdk-devel flatpak flatpak-builder

git lfs install
python3 -m venv .venv && . .venv/bin/activate && pip install -r requirements-dev.txt  # gdtoolkit
```

Android SDK: command-line tools + `platform-tools`, `build-tools`, `platforms;android-<target>`,
NDK version required by Godot 4.8 (check Godot docs "Exporting for Android" at M6; do not guess).
Configure paths in Editor Settings → Export → Android.

Hardware test on Linux: `adb install -r build/android/sky-clans.apk` with USB debugging.

## 2. CI pipelines (GitHub Actions)

The repository uses Git's **SHA-256 object format**; `actions/checkout` cannot check it out, so every
workflow initialises the clone manually with `git init --object-format=sha256` (see `ci.yml`).


| Workflow | Trigger | Runner | Steps |
|----------|---------|--------|-------|
| `ci.yml` | push, PR | ubuntu-latest | checkout (LFS) → cache Godot + templates → `gdformat --check` + `gdlint` → `godot --headless --import` → architecture check → content validation → gdUnit4 tests → JUnit report |
| `build-linux.yml` | push to `main`, tags, manual, PRs touching export inputs | ubuntu-24.04 | Linux templates (SHA-512 verified, cached) → `tools/export_linux.sh` (export Release, headless smoke run, `.tar.gz` + `.sha256`) → artifact; Flatpak bundle added in M8-01 |
| `build-android.yml` | tags, manual | ubuntu-latest | JDK 17 + Android SDK → export APK (debug) + AAB (release, signed from secrets) |
| `build-ios.yml` | tags, manual | macos-latest | export Xcode project → `xcodebuild archive` → IPA (signed from secrets) → optional TestFlight upload |

Godot binaries in CI are downloaded from the official `godotengine/godot-builds` GitHub releases
and verified by SHA-512 checksum pinned in the workflow.

### Secrets (never in repo)

`ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASS`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASS`,
`IOS_P12_B64`, `IOS_P12_PASS`, `IOS_PROVISION_PROFILE_B64`, `APPSTORE_API_KEY_*`.
`export_credentials.cfg` is git-ignored (Godot stores export secrets there).

## 3. Export presets (`export_presets.cfg`, committed without secrets)

| Preset | Notes |
|--------|-------|
| `Linux` | x86_64, embed PCK, Release |
| `Linux arm64` | optional (Raspberry Pi 5 / ARM laptops) |
| `Android` | arm64-v8a (+ armeabi-v7a only if device data requires), Gradle build, min SDK per Godot 4.8 default, landscape only, immersive mode |
| `iOS` | arm64, landscape, iPad multitasking off, `Info.plist` privacy strings only for used sensors (gyro needs none) |

## 4. Linux packaging

- **Flatpak** (`packaging/flatpak/io.github.ssobol77.SkyClans.yml`): runtime `org.freedesktop.Platform`, exported Godot binary + PCK, `.desktop`, AppStream metainfo, icons. Permissions: `--socket=wayland`, `--socket=fallback-x11`, `--device=dri`, `--socket=pulseaudio`, `--device=input` (gamepads); no network, no home access.
- **Portable tar.gz**: binary + PCK + `.desktop` + icon + `install.sh` (user-local install to `~/.local`).
- Tested on Debian 13 (GNOME, Wayland) and Fedora (latest, KDE/GNOME, Wayland) + X11 session.

## 5. Versioning and release

- SemVer `MAJOR.MINOR.PATCH`; Android `versionCode = MAJOR*10000 + MINOR*100 + PATCH`.
- Single source of truth: `project.godot` `application/config/version`; export script derives others.
- Release flow: `main` always shippable → tag `vX.Y.Z` → all build workflows → GitHub Release with Linux artifacts → manual store upload (Play internal track, TestFlight).
- Changelog: `CHANGELOG.md`, Keep a Changelog format.
