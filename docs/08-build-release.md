# 08 — Build, CI and Release

For local play, run `python3 SkyClans.py` from the repository root.
See the [launcher guide](Readme_first.md). The export toolchain below is optional for players.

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

### Android Studio emulator on Linux

The emulator is the default target for device tests and measurements during development
(reference AVDs and limits in `docs/09-testing-qa.md` §6); a physical phone is needed once before release.

Run `python3 SkyClans.py --android` with an Android Studio SDK, Command-line Tools (latest),
Android Emulator, Platform-Tools, Build-Tools 36.1.0, Platform 36 and a 64-bit phone AVD
(API 24+). See the [first-run guide](Readme_first.md) for SDK Manager options. The launcher
uses the bundled JBR or Java 17+, checks the local SDK and never accepts licenses.
If no AVD exists, it can create one using avdmanager and an installed native phone image.
Choose a device with `--avd NAME` or `SKYCLANS_AVD`. Only emulator serials are eligible.

The launcher copies the imported runtime into a temporary project and enables x86_64 alongside
arm64-v8a there. The tracked Android preset stays ARM64-only. Use `--opengl` to switch the
temporary project to GL Compatibility. Private Godot editor settings point to the SDK and JDK.
Missing templates are extracted from the SHA-512 pinned Godot 4.8 archive into the launcher cache.
Signing uses the same debug key convention as the phone build. The launcher checks both native
libraries, the packed project and the APK signature before publishing the APK and SHA-256 file
under `build/android-emulator/`. It keeps the ADB server running after export and waits up to ten minutes
for boot and Package Manager. It stages the APK with `adb install --no-streaming -r`, starts the launcher activity and checks for a live process after four seconds.
This check does not establish that the main menu renders correctly.

**Tracked emulator preset (M6-10).** `export_presets.cfg` also has an **"Android Emulator"** preset:
x86_64 only, custom feature tag `emulator`, same package name and version code as "Android".
`project.godot` maps that tag to the Compatibility renderer
(`renderer/rendering_method.emulator="gl_compatibility"`); the "Android" preset keeps arm64-v8a and the
Mobile renderer. Export and verify it with `./tools/export_android_emulator.sh`
(`build/android-emulator/sky-clans-<version>-emulator-x86_64-debug.apk`). Reason: on the reference
Linux host (Intel UHD TGL, emulator `-gpu host`) the Mobile renderer's Vulkan device crashed the whole
virtual machine (`kvm run failed Bad address`) right after the game created it; Compatibility runs
through the emulator's GLES translator. Use this preset for every emulator measurement and say so in
the result. An APK signed with a different debug key must be uninstalled before installing
(`INSTALL_FAILED_UPDATE_INCOMPATIBLE`).

### Android SDK (debug APK, M1-10)

Godot 4.8 exports a non-Gradle debug APK from the official template; it needs JDK 17, the SDK
`platform-tools` (adb) and `build-tools` (apksigner). Versions follow Godot 4.8-stable
`platform/android/java/app/config.gradle`: build-tools **36.1.0**, platform **android-36**, min SDK 24.
NDK and CMake are only required for Gradle/custom builds (M6-01). Do not use the distribution's
`android-sdk` package (outdated); install Google's command-line tools into your home directory.
Since 4.8 the editor can also install the SDK itself (Editor Settings → Export → Android → setup link).

```bash
# Debian 12/13: sudo apt install openjdk-17-jdk unzip
# Fedora 40+:   sudo dnf install java-17-openjdk-devel unzip
export ANDROID_HOME="$HOME/Android/Sdk"
mkdir -p "$ANDROID_HOME/cmdline-tools"
# Download "Command line tools only" for Linux from https://developer.android.com/studio#command-tools
unzip commandlinetools-linux-*_latest.zip -d "$ANDROID_HOME/cmdline-tools"
mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --licenses
"$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" "platform-tools" "build-tools;36.1.0" "platforms;android-36"
```

Godot editor → Editor Settings → Export → Android: `Android SDK Path` = `$ANDROID_HOME`,
`Java SDK Path` = `/usr/lib/jvm/java-17-openjdk-amd64` (Debian) or `/usr/lib/jvm/java-17-openjdk` (Fedora).
Install the 4.8.stable export templates (they contain `android_debug.apk` / `android_release.apk`).

```bash
./tools/export_android.sh        # -> build/android/sky-clans-<version>-arm64-debug.apk (+ .sha256)
```

The script checks `version/code` against `project.godot`, signs with `~/.android/debug.keystore`
(created with `keytool` if missing; override with `GODOT_ANDROID_KEYSTORE_DEBUG_PATH/_USER/_PASSWORD`),
asserts that the APK holds only the arm64-v8a engine library, and runs `apksigner verify`.
CI (`build-android.yml`) produces the same APK as the artifact `sky-clans-android-arm64-debug`.

Optional, for the pre-release physical device pass: install on a phone (Settings → About → tap "Build number" 7× → Developer options → USB debugging):

```bash
"$ANDROID_HOME/platform-tools/adb" devices           # accept the RSA prompt on the phone
"$ANDROID_HOME/platform-tools/adb" install -r build/android/sky-clans-*-arm64-debug.apk
"$ANDROID_HOME/platform-tools/adb" logcat -s godot    # engine log; F3 overlay = 3-finger tap
```

Linux udev: Fedora ships rules in `android-tools`; on Debian `sudo apt install android-sdk-platform-tools-common`
(udev rules only) and add the user to the `plugdev` group if `adb devices` shows `no permissions`.
An APK signed by another debug keystore must be uninstalled first (`adb uninstall com.glaeron.skyclans`).

## 2. CI pipelines (GitHub Actions)

The repository uses Git's **SHA-256 object format**; `actions/checkout` cannot check it out, so every
workflow initialises the clone manually with `git init --object-format=sha256` (see `ci.yml`).


| Workflow | Trigger | Runner | Steps |
|----------|---------|--------|-------|
| `ci.yml` | PR ready for review, manual | ubuntu-latest | checkout (LFS) → cache Godot + templates → `gdformat --check` + `gdlint` → `godot --headless --import` → architecture check → content validation → gdUnit4 tests → JUnit report |
| `build-linux.yml` | tags, manual | ubuntu-24.04 | Linux templates (SHA-512 verified, cached) → `tools/export_linux.sh` (export Release, headless smoke run, `.tar.gz` + `.sha256`) → `tools/build_flatpak.sh --install` (`.flatpak` bundle, installed for the runner user, `flatpak run … --headless` smoke run) → artifact (tar.gz + flatpak + checksums) |
| `build-android.yml` | tags, manual | ubuntu-24.04 | JDK 17 (Temurin) + SDK build-tools 36.1.0 → Android templates (SHA-512 verified, cached) → `tools/export_android.sh` (arm64 debug APK, content + signature check) → artifact |
| `build-android-release.yml` | tags, manual | ubuntu-24.04 | JDK 17 + SDK platform 36, build-tools 36.1.0, NDK 29.0.14206865 → templates incl. `android_source.zip` → upload key from secrets → `tools/export_android_release.sh` (Gradle build, signed arm64 AAB, content + signature check) → artifact; §6 |
| `build-ios.yml` | tags, manual | macos-26-intel | Godot 4.8 macOS x86_64 + `ios.zip` template (SHA-512 verified, cached) → `tools/export_ios.sh`: Xcode project from preset `iOS`; without signing secrets an unsigned `xcodebuild archive` (compile proof: arm64 executable, `.pck` inside); with secrets a temporary keychain, signed App Store IPA, `codesign --verify`, optional TestFlight upload; keychain and key files deleted in `always()` steps; §7 |
| `test-ios-simulator.yml` | manual | macos-26-intel | Same Godot + template + Xcode 26 setup → `tools/export_ios.sh --simulator` (Xcode project built for the iOS Simulator, x86_64 with the 4.8 template, ad-hoc signed `.app`) → `tools/ios_simulator_smoke.sh` on the newest iPhone and iPad simulators: start + stay-up check, main-menu screenshot → job summary + artifact; docs/09 §7 |

Godot binaries in CI are downloaded from the official `godotengine/godot-builds` GitHub releases
and verified by SHA-512 checksum pinned in the workflow.

### Secrets (never in repo)

`ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASS`, `ANDROID_KEY_ALIAS` (Godot signs with one password
for the keystore and the key, so the key password must equal `ANDROID_KEYSTORE_PASS`),
`IOS_P12_B64`, `IOS_P12_PASS`, `IOS_PROVISION_PROFILE_B64`, `IOS_TEAM_ID`, `APPSTORE_API_KEY_ID`,
`APPSTORE_API_ISSUER_ID`, `APPSTORE_API_KEY_P8`.
`export_credentials.cfg` is git-ignored (Godot stores export secrets there).

## 3. Export presets (`export_presets.cfg`, committed without secrets)

| Preset | Notes |
|--------|-------|
| `Linux` | x86_64, embed PCK, Release |
| `Linux arm64` | optional (Raspberry Pi 5 / ARM laptops) |
| `Android` | package `com.glaeron.skyclans` (final, owner decision 2026-12-22: publisher Glaeron LLC; never changes after the first Play upload), arm64-v8a only, non-Gradle template build (debug APK for the emulator and test phones), min/target SDK = Godot 4.8 defaults (24/36), sensor landscape, immersive mode, app category Game (Android 16+ ignores the landscape lock on tablets for other categories), `version/code` = §5 formula (checked by script and `tests/tools/test_export_presets.py`) |
| `Android Release` | M6-01: same package, name, version code and screen options as `Android`; Gradle build (`android/` template installed per build, git-ignored), export format AAB, arm64-v8a only, min SDK 24, target SDK 36 (Google Play target API requirement since 31 Aug 2026; check the Play Console policy page before each release); contract in `tests/tools/test_export_presets.py` |
| `iOS` | M6-02: bundle ID = Android package, iPhone & iPad, minimum iOS 15.0 (Godot 4.8 default), App Store export method, export project only (Xcode project; `tools/export_ios.sh` builds it), no tracking, no encryption declaration (the owner answers it, docs/store/app-store-privacy.md), and the English `NSLocalNetworkUsageDescription` in `additional_plist_content` (docs/store/app-store-privacy.md); the export plugin `addons/ios_info_strings` adds the translations from `packaging/ios/<language>.lproj/`, and `tools/export_ios.sh` checks that they are in the app, no extra capabilities; team ID and provisioning profile stay empty in the repository and are injected per build; contract in `tests/tools/test_export_presets.py`. Landscape follows `display/window/handheld/orientation`. App icon: project icon until the store art pass |
| `Linux Slim` | M8-82: `Linux` with the feature `slim` (docs/07 §6.2), product Skies of Clans Lite |
| `Android Slim` | M8-82: `Android` with the feature `slim`, package `com.glaeron.skyclans.lite`, name Skies of Clans Lite; arm64-v8a only |

## 4. Linux packaging

- **Flatpak** (M8-01, `packaging/flatpak/io.github.ssobol77.SkyClans.yml`): runtime `org.freedesktop.Platform`
  26.08, packages the Godot release export (no engine build inside flatpak-builder). Files in `packaging/flatpak/`:
  manifest, `.desktop`, AppStream metainfo (`appstreamcli validate --no-net` clean; OARS `violence-fantasy:
  moderate`, a `<release>` entry for every shipped `config/version`), and `sky-clans.sh`, the `/app/bin/sky-clans`
  launcher that passes `--display-driver wayland` when `WAYLAND_DISPLAY` is set (the X11 socket exists in the sandbox
  only without a Wayland compositor). Icons: 64/128/256/512 px PNGs from
  `assets/branding/linux/` (`tools/gen_app_icons.py`). The traced 3.9 MB `icon.svg` itself is not
  installed: `appstreamcli compose` in the 26.08 SDK fails on it with `file-read-error`.
  Permissions: `--socket=wayland`, `--socket=fallback-x11`, `--share=ipc` (X11 shared memory), `--device=dri`,
  `--socket=pulseaudio`, `--device=input` (gamepads; Flatpak ≥ 1.15.6, Debian 13 ships 1.16), `--share=network` (local
  multiplayer, M9-07; internet duels, M9-09); no filesystem access. Saves live in `~/.var/app/io.github.ssobol77.SkyClans/data/godot/app_userdata/Sky Clans`.
  Build: `./tools/export_linux.sh && ./tools/build_flatpak.sh [--install]` (needs `flatpak flatpak-builder
  librsvg2-bin appstream desktop-file-utils` and the Flathub remote) → `build/sky-clans-linux-x86_64.flatpak`.
  User install: `flatpak install --user sky-clans-linux-x86_64.flatpak` (the bundle names Flathub as runtime
  repo), run `flatpak run io.github.ssobol77.SkyClans`. Contract: `tests/tools/test_flatpak_manifest.py`.
- **Portable tar.gz** (M8-02, `tools/export_linux.sh` → `build/sky-clans-linux-x86_64.tar.gz` + `.sha256`):
  binary (PCK embedded), `icon.svg`, `LICENSE`, `README.txt`, and the user-local installer from `packaging/linux/`:
  - `install.sh` (POSIX sh, no root): copies the package to `${XDG_DATA_HOME:-~/.local/share}/sky-clans`, writes the
    desktop entry `applications/io.github.ssobol77.SkyClans.desktop` (from `sky-clans.desktop`, `@EXEC@`/`@ICON@`
    filled with absolute paths), the icon `icons/hicolor/scalable/apps/io.github.ssobol77.SkyClans.svg` and the
    launcher link `~/.local/bin/sky-clans` (only if that name is free). Every path it creates goes into
    `sky-clans/installed-files.txt`; a reinstall first uninstalls the previous copy. It runs neither `gtk-update-icon-cache` nor
    `update-desktop-database`: menus watch the user dirs, the entry declares no MIME types, and both cache files
    would outlive the uninstall.
    It stops when the game runs from that folder: the binary holds the data and is read by path, so a new file under a
    running game gives it garbage and crashes it (M8-44). `tools/export_linux.sh` refuses the same for `build/linux`.
  - `uninstall.sh [--purge] [--quiet]`: removes exactly the manifest paths (only under `$HOME`), then the empty
    directories it left behind. Saves and settings (`godot/app_userdata/Sky Clans`) stay unless `--purge`.
  - Contract: `python3 -m unittest tests.tools.test_linux_installer` (temp `HOME`: install + uninstall leaves the
    tree as it was apart from saves; `desktop-file-validate` when installed).
- **Slim tar.gz** (M8-82, `tools/export_linux.sh --slim` → `build/sky-clans-lite-linux-x86_64.tar.gz`): the same package and installer with the names
  changed by `packaging/linux/slim.sed` (folder and command `sky-clans-lite`, saves in `godot/app_userdata/Sky Clans Lite`), so it installs next to the full game.
- Tested on Debian 13 (GNOME, Wayland) and Fedora (latest, KDE/GNOME, Wayland) + X11 session.

## 5. Versioning and release

- SemVer `MAJOR.MINOR.PATCH`; Android `versionCode = MAJOR*10000 + MINOR*100 + PATCH`.
- Single source of truth: `project.godot` `application/config/version`; export script derives others.
- Release flow: `main` always shippable → tag `vX.Y.Z` → all build workflows → GitHub Release with Linux artifacts → manual store upload (Play internal track, TestFlight). Privacy and age-rating answers for the consoles: `docs/store/` (M8-04).
- Changelog: `CHANGELOG.md`, Keep a Changelog format.
- `python3 tools/release.py check` (CI) enforces the above: Android `version/code` in every Android preset,
  empty Android `version/name` and iOS version fields (Godot fills them from `config/version`), the newest
  Flatpak metainfo `<release>` and a dated `CHANGELOG.md` section. `release.py bump X.Y.Z` sets them all;
  `release.py notes` prints the section used as the GitHub Release text.
- Tag `vX.Y.Z`: `build-linux.yml` job `release` checks the tag against the version, verifies the artifact
  checksums and creates the GitHub Release. Owner steps and the cut procedure: [docs/release/README.md](release/README.md).

## 6. Android release bundle and Play Console (M6-01)

The App Bundle is built by `build-android-release.yml` (or locally by `tools/export_android_release.sh`)
and uploaded to Play by hand. Steps the owner does once:

1. **Create the upload key** on a trusted machine and keep a backup outside the repository:
   ```bash
   keytool -genkeypair -keystore skyclans-upload.keystore -storetype PKCS12 -alias upload \
     -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Skies of Clans upload key"
   ```
   Use the same password for the keystore and the key (Godot passes one password).
2. **Add the repository secrets** (Settings → Secrets and variables → Actions):
   `ANDROID_KEYSTORE_B64` = `base64 -w0 skyclans-upload.keystore`, `ANDROID_KEYSTORE_PASS`,
   `ANDROID_KEY_ALIAS` = `upload`.
3. **Create the app in Play Console** with package `com.glaeron.skyclans` (final, owner decision
   2026-12-22, `docs/store/publisher.md`) and enrol in **Play App Signing**: Google keeps the app signing key,
   the key above is only the upload key and can be reset through Play support if lost.

Each release:

1. Bump `application/config/version` in `project.godot` and `version/code` in both Android presets
   (§5 formula; the export scripts and `tests/tools/test_export_presets.py` refuse a mismatch).
   Play rejects a version code it has already seen.
2. Tag `vX.Y.Z` on `main` (or run the workflow manually). The job decodes the key into the runner's
   temporary directory, signs, verifies with `jarsigner` (only the certificate owner and SHA-256 are
   printed), and deletes the key in an `always()` step.
3. Download the `sky-clans-android-aab` artifact. A bundle with a `.test-key` marker was signed with a
   throwaway CI key (pull requests, or no secrets) and **cannot** be uploaded.
4. Play Console → Testing → **Internal testing** → Create release → upload
   `sky-clans-X.Y.Z.aab` → release notes → Review → Roll out. Testers install from the opt-in link.

Security rules: secrets are never decoded on pull requests; no step prints a password; the key file
only lives in `$RUNNER_TEMP`; `export_presets.cfg` keystore fields stay empty (test in
`tests/tools/test_export_presets.py`).

## 7. iOS build and TestFlight (M6-02)

Prerequisite: an **Apple Developer Program** membership (owner action, paid yearly). Until then
`build-ios.yml` only produces an unsigned archive, which proves that the Xcode project compiles
for arm64 but cannot be installed.

Owner setup, once:

1. App Store Connect → Apps → **New App**: platform iOS, bundle ID `com.glaeron.skyclans`
   (register it first under Certificates, Identifiers & Profiles → Identifiers).
2. Create an **Apple Distribution** certificate, export it with its private key from Keychain Access
   as `.p12` with a password.
3. Create an **App Store** provisioning profile for that bundle ID and certificate; download it.
4. App Store Connect → Users and Access → Integrations → **App Store Connect API**: create a key with
   the App Manager role; note the key ID and issuer ID, download `AuthKey_<ID>.p8` (only once).
5. Repository secrets:

| Secret | Value |
|--------|-------|
| `IOS_P12_B64` | `base64 -i distribution.p12` |
| `IOS_P12_PASS` | the `.p12` password |
| `IOS_PROVISION_PROFILE_B64` | `base64 -i SkyClans_AppStore.mobileprovision` |
| `IOS_TEAM_ID` | the 10-character team ID (Membership details) |
| `APPSTORE_API_KEY_ID`, `APPSTORE_API_ISSUER_ID` | from step 4 |
| `APPSTORE_API_KEY_P8` | the text content of `AuthKey_<ID>.p8` |

Each release: tag `vX.Y.Z` (or run the workflow manually with "Upload the signed IPA to
TestFlight"). The job imports the certificate into a temporary keychain with a random password,
installs the profile, lets Godot archive and export the signed IPA, checks it with
`codesign --verify --deep --strict` and uploads it with `xcrun altool --upload-app` and the API key.
The upload command is Apple's documented CLI path at the time of writing; if Apple retires it,
upload the IPA artifact with the Transporter app instead. Then App Store Connect → TestFlight → add
the build to an internal group and install it on an iPhone through the TestFlight app (the
acceptance check of M6-02).

Rules: no signing material on pull requests; the keychain, `.p12`, profile and API key are deleted in
`always()` steps; the team ID and profile UUID are written into `export_presets.cfg` only for the
export and the file is restored afterwards.

Local unsigned build on a Mac: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot ./tools/export_ios.sh --unsigned`.

## 8. Where the game is built (M8-28)

The owner builds the game on the own computer, in the local repository, and wants the use of GitHub Actions kept minimal,
so the hosted runners do only what the computer cannot. The repository stays public (owner decision 2026-12-25), so only
assets whose licence allows redistribution may be committed.

| What | Where | Command |
|------|-------|---------|
| Linux archive | owner's computer | `./tools/export_linux.sh` |
| Android phone and tablet APK | owner's computer | `./tools/export_android.sh` |
| Signed Android App Bundle | owner's computer, or a version tag | `./tools/export_android_release.sh` |
| iOS | GitHub (`build-ios.yml`, by hand): needs macOS and Xcode | `./tools/export_ios.sh` |
| Full test run | GitHub (`ci.yml`), once per pull request | see `.github/workflows/ci.yml` |

Rules:
- A test build for the owner is copied to a folder of its own (`~/skies-of-clans-builds/<commit>/`), never over an older one.
- Build workflows start by hand or by a `v*` tag, never on a push or a pull request.
- A pull request stays a draft while it is worked on: drafts skip `ci.yml`. It is marked ready when the local
  checks pass, which starts the one full run; a merge does not start another. `ci.yml` must be green, not
  skipped, before a merge.
- A change to `export_presets.cfg`, `project.godot`, `addons/webrtc_native/` or an export script needs a local
  Linux and Android build before the merge; one iOS run by hand before a release.
- Build artifacts are kept for 7 days, test reports for 3.
