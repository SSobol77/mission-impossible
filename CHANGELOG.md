# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [Unreleased]

### Added
- Gunsight in missions, Dogfight and duels: aiming ring, lead marker, distance, climb/dive hint and a clear sign when a shot will hit; missile lock progress around it.
- Loop and barrel roll, flown with the stick: tap it, then push the same way again and hold. Back is the loop, sideways the roll. E and LB also fly a loop.
- Ground targets can be strafed in a dive from any height; a cross shows where the rounds land.
- Main menu: Exit game button (not on iOS) and a Multiplayer button.
- Multiplayer: duels for two players on the same Wi-Fi network or phone hotspot. Host a game or join one from the list or by code; score, latency and rematch included.
- Multiplayer over the Internet: the host gets a room code and the other player enters it; the connection is encrypted and goes directly from device to device.
- Permissions for playing on the local network: Android network access, the iOS Local Network prompt in four languages, Flatpak network access. The privacy policy, terms and store answers describe it.
- Flight view behind the aircraft with the horizon, compass, thrust and climb gauge, round terrain map, pitch ladder and status panel. Used in every flight on phones, tablets and computers, duels included; the VIEW button under pause, V, a click of the right stick or Settings > Controls switches to the view from above.
- Computers: flight with a joystick (stick, throttle lever, trigger, buttons, hat) and with the mouse (fly towards the pointer, wheel for the speed). Each has a switch in Settings > Controls.
- Skies of Clans Lite: a separate, slimmed game for old computers and weak phones, with its own installer and save folder.

### Changed
- Flight on phones: stick, pause and view stand at the left edge, and the texts on the screen are smaller.
- The SP button is smaller and shows what it does: photo in scouts, flares in fighters and bombers.
- A long radio message no longer covers the aircraft on small phones.
- Muzzle flash is a round glow instead of a square, and target arrows no longer cover the aircraft or the controls.
- Licence: the game is proprietary, © 2027 Glaeron LLC. All rights reserved. It replaces GPL-2.0; third-party parts keep their licences.
- The game has its final title: Skies of Clans, with a new logo and new app icons. Saves from Sky Clans are kept.
- Main menu redesigned: new emblem, gold Continue button, steel-blue framed buttons.
- Campaign map, briefing and hangar redesigned: relief map in a metal frame, aerial picture of every mission's terrain with route and targets, and the aircraft on a turntable that can be turned and zoomed.
- Multiplayer windows and save slots redesigned: riveted window with glowing buttons, large room code display, metal keys for the code, and slot cards with campaign progress.
- Pause, settings, mission results, cinematics, help and credits redesigned: riveted windows, golden and steel buttons with pictograms, glowing switches, sliders with a scale and their value.
- Flight controls and in-flight display redesigned for phones, tablets and computers: glass flight stick with the radar inside, metal buttons and throttle lever, objectives and clock on dark strips, golden tutorial prompt. The controls move: the stick springs back, buttons light up, and the tutorial shows on them what to do. On a computer they show the real inputs with their keys.
- Dogfight setup, campaign report, act report and the aircraft swap in the hangar of a mission redesigned in the same riveted style.
- The settings of the pause menu are translated.
- Altitude is flown like a fighter stick: Down arrow (or right stick back) climbs, Up arrow dives, release to hold any height. Q and E no longer change altitude; E flies a loop.
- Touch screen: the left stick flies like a fighter stick, down (back) climbs and up (forward) dives. A lever on the right sets the speed; the ▲/▼ buttons are gone.
- Guns fire along the flight path, also in a climb, dive, loop or roll, so aircraft at different heights can hit each other.
- Campaign: the second wave of the Act III finale has 2 fighters instead of 3.
- Smoother flight: turns, climbs and dives build up and fade instead of switching.
- Duels need the same new version on both devices.
- Main menu: one globe button with the language code (EN, PL, RU, ZH) replaces the row of language buttons.

### Fixed
- Linux: the game no longer crashes after the logo on graphics cards without Vulkan (for example GeForce 200); it uses OpenGL there and starts with low graphics quality.
- Arrow keys, D-pad and stick reach every item of every menu and go round at the edges.
- The enlarged aircraft in the hangar is no longer cut off.
- Hangar on phones: smaller panels, and they no longer cover the aircraft.
- The credits on the campaign map and in the hangar show their medal again.
- Briefing and mission HUD: objectives to hold a place have their icon.
- The LOCK warning stands next to the gunsight instead of being cut off in the corner of the screen.
- Phones: the HP bar no longer runs across the player's aircraft, and distance labels no longer touch their arrows.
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
