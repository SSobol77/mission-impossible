# Release runbook (M8-08)

How a `vX.Y.Z` release is cut, and which steps only the repository owner can do. Version rules:
[docs/08-build-release.md §5](../08-build-release.md#5-versioning-and-release).

## 1. What is automated

| Step | Tool | Evidence |
|---|---|---|
| Every version field agrees with `project.godot` (Android `versionCode`, empty Android `version/name` and iOS version fields, Flatpak metainfo `<release>`, `CHANGELOG.md` section) | `python3 tools/release.py check` (CI `checks` job) | `tests/tools/test_release.py` |
| Set a new version everywhere | `python3 tools/release.py bump X.Y.Z [--date YYYY-MM-DD]` | idempotent; moves `[Unreleased]` notes under the new heading |
| Tag `vX.Y.Z` builds Linux (tar.gz + Flatpak), Android debug APK, signed AAB, iOS archive | `build-*.yml` (`tags: ["v*"]`) | workflow runs on the tag |
| GitHub Release with the Linux artifacts and the CHANGELOG section | `build-linux.yml` job `release` (`release.py check --tag`, checksums, `gh release create --verify-tag`) | Release page |

## 2. Owner steps before `v1.0.0`

These need the owner's accounts, keys, devices or legal judgement. They are tracked here and in the issues named.

| # | Step | Where | Blocks |
|---|---|---|---|
| 1 | Trademark search for "Sky Clans" (title kept 2026-12-19, docs/01 D-1) in the EU (EUIPO), Poland (UPRP) and the US (USPTO) classes 9 and 41 | owner / counsel | store submission |
| 2 | Physical-device pass (one Android phone, one tablet) and the human rows of the QA matrix; zero open P0/P1 | `docs/qa/v1.0.0.md`, #85; playtests #71, #78, #96 | tag |
| 3 | Debian and Fedora desktop check of the tar.gz and Flatpak, with a gamepad | #79 | tag |
| 4 | Play upload key + repository secrets `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASS`, `ANDROID_KEY_ALIAS`; Play Console app `io.github.ssobol77.skyclans` | docs/08 §6, #60 | Play upload |
| 5 | Apple Developer account + secrets `IOS_P12_B64`, `IOS_P12_PASS`, `IOS_PROVISION_PROFILE_B64`, `IOS_TEAM_ID`, `APPSTORE_API_KEY_{ID,ISSUER_ID,P8}`; App Store Connect app | docs/08 §7, #61 | App Store upload |
| 6 | Publish the privacy policy at a public URL (e.g. GitHub Pages from `docs/store/privacy-policy.md`) and enter it in both consoles | `docs/store/` (M8-04) | store submission |
| 7 | Enter Data safety / App privacy / age-rating answers | `docs/store/play-data-safety.md`, `app-store-privacy.md`, `age-rating.md` | store submission |
| 8 | Upload listing text, screenshots, feature graphic and trailer | `docs/store/listing-*.md`, `tools/capture_store_screenshots.sh`, `tools/capture_trailer.sh` (M8-05) | store submission |
| 9 | Licence check for the App Store: GPL-2.0-only code and Apple's terms (docs/01 open decision) | owner / counsel | App Store submission |

## 3. Cutting the release

```bash
git switch main && git pull
python3 tools/release.py bump 1.0.0 --date "$(date +%F)"   # skip if the version is already 1.0.0
# Edit CHANGELOG.md [1.0.0] if needed, open a PR, merge on green CI.
python3 tools/release.py check --tag v1.0.0
git tag -s v1.0.0 -m "Sky Clans 1.0.0" && git push origin v1.0.0
```

Then, when the tag's workflows are green:

1. Check the GitHub Release (tar.gz, Flatpak, `.sha256` files, notes).
2. Play Console: upload `sky-clans-1.0.0.aab` (Build Android Release artifact, real key; the `.test-key` marker
   must be absent) to the internal track, then promote to production with a staged rollout.
3. App Store Connect: upload the signed IPA (Build iOS artifact, or `tools/export_ios.sh` on a Mac), TestFlight
   check, then submit for review.
4. Record the run in the QA matrix and close M8-08.
