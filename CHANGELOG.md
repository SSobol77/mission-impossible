# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [Unreleased]

### Added
- Main menu: Exit game button (not on iOS) and a Multiplayer button.
- Multiplayer: duels for two players on the same Wi-Fi network or phone hotspot. Host a game or join one from the list or by code; score, latency and rematch included.
- Multiplayer over the Internet: the host gets a room code and the other player enters it; the connection is encrypted and goes directly from device to device. The Internet button is active once the connection service is online.
- Permissions for playing on the local network: Android network access, the iOS Local Network prompt in four languages, Flatpak network access. The privacy policy, terms and store answers describe it.

### Changed
- Main menu: the plain background is now riveted, dented and scratched aircraft skin in the same colour.
- Main menu: one globe button with the language code (EN, PL, RU, ZH) replaces the row of language buttons.

### Fixed
- Main menu: the logo is the clean original picture and smaller, instead of a coarse traced version that filled half the screen.
- Text scale 150 %: the ammo panel stays on the screen and radio messages no longer cover the aircraft.
- HUD: target arrows and their distance labels no longer cover the objective text.
- HUD: weapon buttons (FIRE, 2ND, SP) and altitude band names are translated.
- Tablets: the credits on the campaign map are visible without scrolling.
- The first shots after an install no longer freeze the game for about 1 s: shaders are prepared while the mission loads.
- Quitting while music plays no longer leaves audio resources behind (`SkyClans.py --check` reported an error).
- HUD: radio messages no longer cover the HP bar, the weapon buttons or, on small phones, the player's aircraft.
- Phones: "Fly mission" on the campaign map and "Launch" in the hangar are always visible, without scrolling.
- First start: the quality tier no longer drops to LOW while shaders are compiled for the first time.
- Android tablets: the game stays in landscape (the export presets now mark it as a game).

## [1.0.0] - 2026-12-19

### Added
- Campaign: 21 missions in four acts (Border Skies, Iron Valley, Ash Coast, Red Citadel) on a sector map,
  with recon, CAS, strike, escort, convoy, interception and finale roles, stars, credits and upgrades.
- Three aircraft roles (scout, fighter, bomber) in three tiers per clan, wingman orders, decoys, guided and
  unguided weapons with visible stores, and Red drones (Watcher, Hornet, Static jammer) plus the Blue recon quad.
- Dogfight mode, real-time cinematics (intro, act intros/outros, finale) and a cinematic gallery.
- Weather presets (wind, rain, night), adaptive music, radio chatter with subtitles, 94 sound effects.
- Languages: English, Polish, Russian, Simplified Chinese; language picker.
- Accessibility: colour-blind palette with shapes, text scale, hold-to-toggle inputs, reduced flashes.
- Touch, gamepad and keyboard input; safe-area aware UI scaled for phones and tablets.
- Quality tiers with automatic detection and a frame-time governor; benchmark mode.
- Local diagnostics (Settings, Copy diagnostic info); no data collection (ADR-011).
- Packaging: Linux tar.gz with user-local installer, Flatpak bundle, signed Android App Bundle, iOS archive;
  app icons from the logo; store listings, screenshots and privacy/age-rating answers.
- Release tooling: `tools/release.py` (version check, bump, notes) and a GitHub Release on `v*` tags.
- Planning baseline: game design, stack ADRs, architecture, backlog M0-M8, implementation index.
