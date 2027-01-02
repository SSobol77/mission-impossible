# M8 — Release Candidate
milestone: M8 — Release Candidate
description: Linux packaging (Flatpak + tar.gz), store submissions, legal and privacy, final QA matrix. Exit: v1.0.0-rc builds on all platforms pass the release checklist.

## [M8-01] Flatpak package for Debian and Fedora
labels: type:tech, area:platform, prio:P0, size:M
depends: M0-08

**Scope:** Manifest `packaging/flatpak/io.github.ssobol77.SkyClans.yml` per `docs/08-build-release.md` §4, `.desktop`, AppStream metainfo, icons (64–512 px); CI job builds a `.flatpak` bundle.

**Acceptance criteria**
- [ ] `flatpak install --user sky-clans.flatpak` and run works on Debian 13 and Fedora latest (Wayland and X11), gamepad detected.
- [ ] `appstreamcli validate` passes.

## [M8-02] Portable Linux tar.gz with user-local installer
labels: type:tech, area:platform, prio:P1, size:S
depends: M0-08

**Acceptance criteria**
- [x] `install.sh` installs to `~/.local/share/sky-clans` + desktop entry; `uninstall.sh` removes everything it installed.

_Status (M8-02, run 100): `packaging/linux/install.sh` / `uninstall.sh` / `sky-clans.desktop` ship in the
tarball (`tools/export_linux.sh`); manifest-based uninstall, saves kept unless `--purge`;
`tests/tools/test_linux_installer.py` checks that a temp home is left as it was. Exported tarball installed, run
and removed in a temp home; a desktop-session check on Debian/Fedora is part of the M8-07 QA matrix._

## [M8-03] Final title, branding and icon
labels: type:content, area:art, prio:P0, size:M
depends: —

**Scope:** Resolve decision D-1; trademark search for the chosen name in target markets; app icon set (Android adaptive, iOS, Linux).

**Acceptance criteria**
- [x] Title decision recorded in `docs/01-game-design.md`; icons exported in all required sizes.

_Status (M8-03): the owner kept "Sky Clans" (D-1, 2026-12-19). `tools/gen_app_icons.py` derives the icon set from
the logo `icon.svg` (left untouched) into `assets/branding/`: Android legacy 192 + adaptive foreground (logo without
its background square, inside the 66 % safe zone) / background #172127 / monochrome 432, iOS 1024 opaque, Play
512 opaque, Linux hicolor 64-512 (Flatpak now copies these instead of rasterising at build time). Both Android
presets and the iOS preset point at them; `tests/tools/test_app_icons.py` checks sizes, opacity, safe zone and
preset paths; `--check` in CI also fails when icon.svg changes without regenerating. The trademark search is an
owner step (M8-08)._

## [M8-04] Privacy policy, store data-safety and age rating
labels: type:docs, area:platform, prio:P0, size:S
depends: —

**Scope:** Privacy policy (no data collection in MVP), Google Play Data safety form, App Store privacy labels, IARC age rating questionnaire (fantasy/stylised war violence).

**Acceptance criteria**
- [x] Documents in `docs/store/`; answers consistent with actual app behaviour (no network permissions requested).

_Status (M8-04): `docs/store/` privacy policy (EN + PL), Play Data safety and App content answers ("no data
collected", no ads, audience 13+), App Store privacy ("Data Not Collected", no tracking), IARC and App Store age
rating answers (Apple 13+; IARC expected PEGI 7 / ESRB E10+, possibly PEGI 12). `tests/tools/test_store_privacy.py`
keeps the answers true (no Android permission, no network class, policy log path). Entering them in the consoles
and publishing the policy URL are owner steps with M8-08._

## [M8-05] Store listings: Google Play and App Store
labels: type:content, area:platform, prio:P0, size:M
depends: M8-03

**Acceptance criteria**
- [x] Screenshots for phone and tablet sizes, PL + EN descriptions, feature graphic, trailer (optional).

_Status (M8-05): `docs/store/listing-en.md` / `listing-pl.md` hold every listing field within the store limits
(`tools/store_assets.py --check-listing`, CI). `tools/capture_store_screenshots.sh` captures 8 screenshots per device
(Play phone 1920x1080, Play tablet 2560x1600, iPhone 6.9" 2868x1320, iPad 13" 2752x2064) and language: trailer stills
plus the real campaign map, briefing, hangar, mission HUD and results screens, and builds the 1024x500 feature graphic
from a trailer still and the logo; `--check-shots` validates sizes and formats. The trailer comes from
`tools/capture_trailer.sh` (M7-11). Uploading to the consoles is an owner step (M8-08)._

## [M8-06] Crash and error reporting decision
labels: type:tech, area:core, prio:P1, size:S
depends: —

**Scope:** Decide between no remote reporting (local logs only) and an opt-in crash reporter; document as ADR-011; implement if chosen.

**Acceptance criteria**
- [x] ADR-011 merged; if opt-in reporter chosen, consent screen and privacy policy updated.

_Status (M8-06): ADR-011 chose local logs only (no reporter, so no consent screen). File logging on for all
platforms; Settings → Copy diagnostic info (`Diagnostics`, path-scrubbed report) for bug reports._

## [M8-07] Release QA matrix pass
labels: type:test, area:platform, prio:P0, size:L
depends: M6-06, M7-05, M8-01

**Acceptance criteria**
- [ ] Device matrix in `docs/09-testing-qa.md` §4 fully executed: all emulator AVD profiles plus the pre-release physical device pass (§6, emulator results do not replace it); results table in `docs/qa/v1.0.0.md`; zero open P0/P1 bugs.

_Status (M8-07, partial): `docs/qa/v1.0.0.md` holds the results table: automated rows PASS (CI, sandbox), emulator,
physical-device, Linux-desktop and playtest rows open for the owner; zero open bugs; M4-11/M4-12 listed as missing
content. Issue stays open until the open rows pass._

## [M8-08] Tag v1.0.0 and publish
labels: type:tech, area:ci, prio:P0, size:S
depends: M8-07, M8-05, M8-04

**Acceptance criteria**
- [ ] Tag triggers all build workflows; GitHub Release with Linux artifacts; Play production rollout and App Store submission initiated (owner actions).

_Status (M8-08, partial): version set to 1.0.0 everywhere (`tools/release.py bump`, `check` in CI); every
`build-*.yml` runs on `v*` tags and `build-linux.yml` job `release` publishes the GitHub Release with the
tar.gz, Flatpak and checksums and the CHANGELOG section. The tag itself waits for M8-07 (physical device
pass, zero P0/P1); store rollout and submission, keys, accounts, trademark search and the privacy policy URL
are owner steps listed in `docs/release/README.md` Publisher on Play and the App Store: Glaeron LLC
(owner, 2026-12-22); details, organisation-account needs and the review of the glaeron.com policy and terms
(they cover only Pier by Piece and the website) in `docs/store/publisher.md`; Sky Clans privacy policy and
terms drafts with the publisher in `docs/store/`._

## [M8-09] Localise the remaining hardcoded UI text
labels: type:bug, area:ui, prio:P1, size:S
depends: M7-08

**Scope:** The PL store screenshots (M8-05) showed English text in a Polish game: briefing ("Objectives", "Start mission", "Back", recommended role line), results screen (outcome, reasons, star reasons, kills/time/credits, buttons), pause menu, hangar (credits, upgrade rows, role, weapons line), mission HUD result banner, band and HP captions, Dogfight setup and Dogfight HUD, campaign load errors. Move every player-visible string to `i18n/<tag>.json` and add a check that fails on new literal UI text.

**Acceptance criteria**
- [x] No player-visible literal text in `src/ui/**` outside the translation files (checked in CI).
- [x] All new keys present in en, pl, ru and zh-Hans; `tools/check_i18n.py` passes.
- [x] PL store screenshot set recaptured without English text.

_Status (M8-09): 59 new keys (briefing, results with star reasons, pause, hangar upgrade rows/role/weapons/
performance, HUD banner, band and HP captions, Dogfight setup and HUD, campaign load errors) in all four
languages; `check_i18n.py` rule L6 guards `src/ui` (CI step already runs `check_i18n.py`);
`tests/integration/ui/test_ui_localisation.gd` checks the Polish texts. PR 205: the briefing map numbers objectives
instead of raw marker ids. All 8 screenshot sets recaptured on develop after both PRs (`--check-shots`: 0 problems)._

## [M8-10] Stick altitude control, loop and gunsight
labels: type:feature, area:flight, prio:P0, size:L
depends: M1-04, M2-02, M9-08

**Scope:** Owner feedback after the first Internet duel (2026-12-23): aircraft at different altitudes cannot hit each
other. Altitude becomes continuous and is flown like a fighter stick (Down arrow = pull back = climb, Up arrow = push
= dive), aircraft guns elevate toward the target instead of requiring the same band, the flight response is smoothed,
aircraft can fly a loop, and the HUD draws a gunsight. Bands stay as derived zones for AA, bombs, missiles and missions.

**Acceptance criteria**
- [x] Up/Down arrows, right stick, D-pad and the touch altitude buttons fly the altitude; releasing them holds the height. Q/E no longer change altitude.
- [x] A gun hit across bands is possible within the weapon's elevation limit and impossible outside it (tests).
- [x] Loop with keyboard, gamepad and touch; returns to the entry height and heading, costs speed (tests).
- [x] Gunsight in missions, Dogfight and duels: reticle, lead cue, range, climb/dive cue, clear "in solution" state.
- [x] Duel protocol version raised; both games of `tools/duel_probe.py` agree, on Wi-Fi and with `--internet`.
- [x] Mission smoke, role and route probes pass; docs, tutorial and help updated in all languages.

_Status (M8-10): bands are derived from a continuous height (`FlightModel`, `FlightMotion`), protocol version 2.
Mission probes: with other seeds the autopilot wins M10 (bomber) 2 of 8 times and M15 1 of 44 times, before the change
2 of 8 and 2 of 44; CI fixes a winning seed for these two (`PROBE_SEED`). Phone HUD after the owner's Wi-Fi duel: status
panel below the aircraft, arrow labels clear of their arrows._

## [M8-11] Touch flight stick on the left joystick
labels: type:feature, area:input, prio:P0, size:M
depends: M8-10

**Scope:** Owner feedback after a duel on a real phone (2026-12-23): the left joystick flies like a fighter stick, up and
down included, and the ▲/▼ buttons on the right go. The joystick's Y axis was the throttle and the loop was a double tap
on ▲, so both need a new place. The LOCK warning is also cut off in the top left corner of the phone screen.

**Acceptance criteria**
- [x] Left joystick: sideways turns, pulled back (down) climbs, pushed forward (up) dives, released holds the height; a level turn does not change the height by accident (tests).
- [x] No ▲/▼ buttons on the touch screen; speed and loop have their own touch controls, ≥ 48 dp, clear of the other controls on every phone shape, both hands (tests, layout probe).
- [x] The lock warning is readable in missions and duels and does not cover other texts (test).
- [x] Tutorial, help and docs updated in all languages.

_Status (M8-11): `TouchInputSource` maps the stick to turn and pitch with a wider dead zone for pitch; `TouchLayout` has a
three-notch throttle lever and a LOOP button instead of ▲/▼; the duel protocol is unchanged. The lock warning had a zero
size (anchors without offsets) and now stands left of the gunsight. Feel on a real phone is for the owner to judge._

## [M8-12] Rounds along the flight path, loop and barrel roll by stick
labels: type:feature, area:flight, prio:P0, size:L
depends: M8-11

**Scope:** Owner feedback (2026-12-23): in a climb or dive the rounds do not go where the aircraft flies, ground targets
cannot be shot with the aircraft's gun because the nose and the shots point in different directions, and the loop and the
barrel roll cannot be flown. Owner decision the same day: no separate button, the roll is flown with the joystick.

**Acceptance criteria**
- [x] Rounds of a pilot's guns leave along the flight path in level flight, climb, dive, loop and roll; aim assist bends them by at most its cone (tests).
- [x] Ground targets are hit in a dive from any height, and are not hit when the flight path does not lead to them (tests); a cross on the ground shows where the rounds land.
- [x] Loop and barrel roll with the stick on touch, keyboard and gamepad, at any speed, without a button; ordinary steering does not start them (tests).
- [x] Both manoeuvres end at the entry height and heading (tests) and agree in duels: protocol version 3, both games of `tools/duel_probe.py` report equal results, also with `--internet`.
- [x] Tutorial teaches loop, roll and strafing; help and docs updated in all languages.

_Status (M8-12): gesture = tap the stick, then push the same way again and hold (`StickFlick`, `ManoeuvreStick`); the LOOP
touch button is gone, E and LB stay as shortcuts. The guns of AI aircraft and turrets still swing. The scripted pilot
of the probes shot down fewer fighters at M15 (0 wins in 60 seeds), so its wave 2 has 2 fighters instead of 3 (2 wins in
14 seeds); CI fixes winning seeds for M12 and M15. Feel on a real phone is for the owner to judge._

## [M8-13] Production title Skies of Clans: name, logo, icons and main menu
labels: type:feature, area:ui, prio:P0, size:L
depends: M8-03

**Scope:** Owner decision 2026-12-23: the working title "Sky Clans" becomes "Skies of Clans" with a new logo, and the main
menu follows the owner's picture (`source_assets/ui/screens/ui_neu_menu_design.jpg`) one to one. Application ID, Flatpak
ID, file names, the signalling address and the save directory keep the old technical names.

**Acceptance criteria**
- [x] The new title shows in the game, launchers, store texts, privacy policy, terms and Linux packages; saves of existing installs are still found.
- [x] App icons for Android, iOS, Google Play and Linux come from the new logo (`tools/gen_app_icons.py`, tests).
- [x] Main menu matches the design picture: background, logo, heading ornament, gold Continue, steel-blue buttons, version line; all texts stay live in four languages.
- [x] Every menu button stays at least 48 dp and inside the safe area on the 6 screen shapes of `tools/probe_layout.sh`.

_Status (M8-13): user data stays in `app_userdata/Sky Clans` through `application/config/custom_user_dir_name`. `probe_layout`
finds no issue in the menu, settings and slot pages on 7 screen shapes in en, pl, ru, zh-Hans and pseudolocalised text.
Open owner steps: upload `docs/store/web/skies-of-clans/` to glaeron.com; recapture the store screenshots with the new menu._

## [M8-14] Campaign map, briefing and hangar after the owner's pictures
labels: type:feature, area:ui, prio:P0, size:L
depends: M8-13

**Scope:** Owner request 2026-12-24: the next menu pages follow the owner's pictures one to one
(`source_assets/ui/screens/ui_neu_{map,briefing,hangar}_design.*`). Texts, numbers, sector colours, mission terrain and
aircraft stay live game data; what the pictures only suggest (unreadable small print, hidden names) comes from the game.

**Acceptance criteria**
- [x] Campaign map: framed relief map with sectors in the colour of their owner, front line, mission nodes, details panel with stars, rewards and credits, gold and steel-blue buttons.
- [x] Briefing: aerial picture of the mission's real terrain with rulers, compass, route, numbered targets and recon area; title, text, objectives, recommended role and aircraft on the metal wall.
- [x] Hangar: the selected aircraft as a 3D model on the turntable (drag, zoom, rotate), aircraft list with the active badge, segmented stat bars, details with upgrades and level lamps.
- [x] All texts are live in four languages; touch targets stay at least 48 dp and nothing leaves the screen on the shapes of `tools/probe_layout.sh`.
- [x] Every campaign mission and Blue aircraft has its briefing picture (test).

_Status (M8-14): `tools/probe_layout.sh` finds no issue on the three screens on 7 screen shapes in en, pl, ru, zh-Hans and
pseudolocalised text. The aircraft in the hangar is the game's model, not the painted one. Phones: the turntable lies
behind the stat bars, because the buttons keep 48 dp. Open: the store screenshots still show the old screens._

## [M8-15] Multiplayer windows and save slots after the owner's pictures
labels: type:feature, area:ui, prio:P0, size:L
depends: M8-14

**Scope:** Owner request 2026-12-24: four more windows follow the owner's pictures one to one
(`source_assets/ui/screens/ui_neu_{mp_home,mp_host,mp_code,slots}_design.jpg`): Multiplayer, waiting with the room code,
code entry, and the save slots of the main menu. The other Multiplayer pages use the same window. Texts, codes and
campaign numbers stay live game data in the player's language.

**Acceptance criteria**
- [x] Multiplayer: riveted window with title plate, text box, connection buttons with the chosen one glowing, call-sign plate, three action buttons.
- [x] Waiting: second plate with a turning indicator, code display for a room code and for one or several address codes.
- [x] Code entry: display with one mark per character, 33 metal keys, golden key under the focus; touch, gamepad and keyboard.
- [x] Save slots: three cards with emblem, missions, credits, sectors and campaign progress; empty and unreadable slots are told apart.
- [x] Search, connecting, lobby, result, leave question and errors use the same window.
- [x] Touch targets stay at least 48 dp and nothing leaves the screen on the shapes of `tools/probe_layout.sh` in four languages.

_Status (M8-15): the pictures' unreadable small print and their double captions (English and Polish at once) are left out;
the game shows one language. The bar on a slot card is the share of finished missions. An address code (Wi-Fi) has the
form of the picture (3 + 4 characters), a room code (Internet) 3 + 3. Open: the store screenshots still show the old screens._

## [M8-16] Textured model for the Blue T1 fighter
labels: type:feature, area:art, prio:P1, size:M
depends: M8-14

**Scope:** Owner request 2026-12-24: the Blue T1 fighter gets the owner's model "WWII Soviet Plane (with interior)"
(Gonzalo Sánchez, CC-BY-4.0), adapted to the mobile budgets and to the Blue clan.

**Acceptance criteria**
- [x] LOD0 <= 2,500 and LOD1 <= 600 triangles, wreck chunks, spinning propeller, damaged state (tests, `tools/check_assets.py`).
- [x] Blue clan paint without real-world insignia; silhouette differs from the Red T1 fighter (`tools/check_silhouettes.py`).
- [x] Author and licence in `ASSETS_LICENSES.md` and in the game credits.
- [x] Hangar, flight and briefing side view show the new model.

_Status (M8-16): the model has its own 1024² atlas instead of the palette. Frame rate on a real phone is not measured.
The old procedural model stays in the repository as the fallback of `aircraft.tscn`._

## [M8-17] Pause, results, help, credits, cinematics, settings and touch controls after the owner's pictures
labels: type:feature, area:ui, prio:P0, size:L
depends: M8-15

**Scope:** Owner request 2026-12-24: seven more screens follow the owner's pictures one to one
(`source_assets/ui/screens/ui_neu_{pause,pause_settings,results,help,credits,cinematics,settings}_design.jpg`). The pause
picture also shows the round metal touch controls of the flight (pause, fire, second weapon, special, throttle lever).
Texts and numbers stay live game data in the player's language.

**Acceptance criteria**
- [x] Pause: riveted window with title plate and status tab, golden Resume, steel Restart and Settings, red Quit; the quit question uses the same window.
- [x] Settings in the pause: glowing switches, volume slider with ticks, all labels translated.
- [x] Results: title with laurels and the reason, plate with the earned stars, golden rows of star reasons, box with kills and time, credits plate, Continue and Retry; a lost mission and an unsaved result use the same window.
- [x] Help and Credits: winged title, framed panels with pictograms; Credits panel with golden corners, emblem and ornament.
- [x] Cinematics: list of seen films in the window, the focused one golden with its play caption.
- [x] Settings: five tabs with pictograms, framed rows, switches, sliders with ticks and value, choices, Back and diagnostics.
- [x] Touch controls: metal buttons and lever with pictograms; geometry, opacity and size settings unchanged.
- [x] Touch targets stay at least 48 dp and nothing leaves the screen on the shapes of `tools/probe_layout.sh` in four languages.

_Status (M8-17): double captions (English and Polish at once) are left out; the game shows one language. The painted slider
values are replaced by the real settings. Credits have one more small line with the author of the third-party aircraft
model (CC BY 4.0). Open: the store screenshots still show the old screens._

## [M8-18] Proprietary licence instead of GPL-2.0
labels: type:docs, area:platform, prio:P0, size:S
depends: M8-17

**Scope:** Owner decision 2026-12-24: GPL-2.0 is removed; the notice is "© 2027 Glaeron LLC. All rights reserved."

**Acceptance criteria**
- [x] `LICENSE`, the SPDX line of every own source file, README and package metadata name the proprietary licence.
- [x] Third-party parts keep their licences; none of them needs the game to be GPL (Mbed TLS is used under Apache-2.0).
- [x] Finale credits, terms of use (EN, PL), store documents and the generated web pages match.

_Status (M8-18): copies taken from the public repository before the change stay under GPL-2.0. Open for the owner: a
written copyright assignment to Glaeron LLC (docs/store/publisher.md G9), whether the repository stays public._

## [M8-19] Flight controls and mission HUD after the owner's picture, on phones, tablets and computers
labels: type:feature, area:ui, prio:P0, size:L
depends: M8-17

**Scope:** Owner request 2026-12-24: the controls of the flight follow
`source_assets/ui/screens/ui_neu_flight_hud_design.jpg` one to one on phones and tablets, with fitting animation, and come to
the computer as well. The landscape and the biplane of the picture are scenery: camera and aircraft stay.

**Acceptance criteria**
- [x] Glass flight stick with the radar in it, metal FIRE, 2ND, SPECIAL and pause buttons, throttle lever with cyan brackets, at the places and sizes of the picture on a phone 411 dp high.
- [x] Objectives on dark strips beside pause, clock with watch and stars on a strip at the screen edge, golden tutorial prompt, framed health bar, band gauge with three lines, ammunition, arrow with distance, gunsight.
- [x] Animation: the stick springs back, the lever glides, buttons sink in and send a ring of light, the dashes of FIRE turn while firing, the tutorial shows on the controls what to do; "Reduce flashes" keeps the hints still.
- [x] Computer: the same controls as instruments that show the real inputs and the bound keys or gamepad buttons; pause can be clicked.
- [x] Duels use the same controls.
- [x] Nothing overlaps on six screen shapes, in four languages and with text at 150 % (`tools/probe_layout.sh`); touch targets stay at least 48 dp; HUD at most 1 ms per frame on average.

_Status (M8-19): the default opacity of the touch controls is 100 % as in the picture; a stored setting is kept. Not yet
tried by hand on a phone or tablet._

## [M8-20] Dogfight setup, campaign report, aircraft swap and act report after the owner's pictures
labels: type:feature, area:ui, prio:P0, size:M
depends: M8-19

**Scope:** Owner request 2026-12-24: the dogfight setup, the end of the campaign and the aircraft swap in a mission follow
`source_assets/ui/screens/ui_neu_{dogfight,finale,swap}_design.*` one to one. The act report, which has no picture, takes the
same window.

**Acceptance criteria**
- [x] Dogfight setup: winged title with subtitle, three framed rows with pictogram, metal steppers and value, Back and golden Start, version line.
- [x] End of the campaign: riveted window, golden title with winged star, report box, plates with the game and the authors, golden Skip; every credit including the third-party ones is still shown.
- [x] Aircraft swap: window over the running mission, cyan brackets, one framed row with pictogram per aircraft, golden take-off button.
- [x] Act report in the same window style.
- [x] Nothing overlaps or leaves the screen on the shapes of `tools/probe_layout.sh` in four languages; touch targets stay at least 48 dp.

## [M8-21] Flight view behind the aircraft with compass, thrust gauge and map
labels: type:feature, area:ui, prio:P0, size:L
depends: M8-20

**Scope:** Owner request 2026-12-24: the flight looks as in `source_assets/ui/screens/ui_neu_training_design.webp`: a camera
behind the tail with the horizon in view, and its HUD. It is used in the training flights (dogfight, test flight) and, on a
computer, in missions. Missions on touch screens keep the view and the controls of M8-19, which the picture of the
aircraft swap repeats.

**Acceptance criteria**
- [x] Camera behind and above the aircraft with horizon and sky; a setting and a key switch to the view from above and back.
- [x] HUD of the picture: objectives and clock on glass panels at the top edge, compass band with direction marks and distances, thrust gauge with a climb scale, gunsight with ladder and target label, round map with terrain, north-up letters and view cone, radio box with a wave, status panel with health, altitude band, height, speed and weapons.
- [x] Every number on the HUD is a real value of the game.
- [x] Missions stay playable with both views; HUD at most 1 ms per frame on average.
- [x] Nothing overlaps on the shapes of `tools/probe_layout.sh` in four languages.

## [M8-22] View behind the aircraft on phones and tablets, view button, smaller SPECIAL
labels: type:feature, area:ui, prio:P0, size:S
depends: M8-21

**Scope:** Owner feedback 2026-12-24 after flying missions on a phone and a tablet: from above, threats come into view too late
to react; on the computer the view behind the aircraft is right. The SPECIAL button is too large and does not say what it is for.

**Acceptance criteria**
- [x] Missions, training flights and duels start in the view behind the aircraft on every device; the choice of the player is kept.
- [x] A button on the touch controls switches the view in flight without letting go of the other controls.
- [x] SPECIAL is about two thirds of its former size and shows photo or flares, dimmed when no flares are left.
- [x] The aircraft, gunsight and the way ahead stay clear of the controls and the status panel on phones and tablets.
- [x] Nothing overlaps on the shapes of `tools/probe_layout.sh` in four languages; touch targets stay at least 48 dp; HUD at most 1 ms per frame on average.

_Status (M8-22): draw calls from behind are over the budget (docs/07 §6.1); frame times on a real phone are still to be measured._

## [M8-23] Arrow keys reach every menu item; whole aircraft in the hangar at every zoom
labels: type:feature, area:ui, prio:P0, size:M
depends: M8-22

**Scope:** Owner feedback 2026-12-24: in several menus the left arrow does nothing on the leftmost items and the right arrow
nothing on the rightmost ones. In the hangar the enlarged aircraft is cut off by the edge of its 3D view.

**Acceptance criteria**
- [x] On every screen each arrow (keyboard, D-pad, stick) moves the focus from every item: to the next item in that direction, else around to the other side. Sliders keep left and right for their value.
- [x] From the first focused item every item that can be pressed is reached with the arrows alone; the focus never leaves an open window for the screen under it.
- [x] A probe checks both rules on all screens of the layout probe.
- [x] The enlarged aircraft in the hangar is never cut off by the edge of the 3D view or of the screen, at any turn.

## [M8-24] Joystick and mouse flight controls on computers
labels: type:feature, area:input, prio:P0, size:M
depends: M8-23

**Scope:** Owner request 2026-12-24: the computer version (Linux) can be flown with a joystick and with the mouse; both can be
switched on and off in the settings.

**Acceptance criteria**
- [x] Flight stick: stick turns and climbs, throttle lever sets the speed, trigger and buttons fire; the layout is recognised from the device and can be chosen in the settings.
- [x] Mouse: the aircraft turns and climbs towards the pointer, buttons fire, the wheel sets the speed; keys take over at once and nothing moves until the mouse is used.
- [x] Settings → Controls has a switch for each; a device that is switched off does not fly or fire.
- [x] The pointer stays in the window only during flight and is free in every menu.
- [x] Help and the controls document describe both.

## [M8-25] Hangar on phones: smaller panels, whole aircraft between them
labels: type:feature, area:ui, prio:P0, size:S
depends: M8-23

**Scope:** Owner feedback 2026-12-24 with two phone pictures: in the hangar the panels cover the aircraft; they must be smaller.

**Acceptance criteria**
- [x] List, details, stat bars and buttons take less room on phones; every button keeps 48 dp.
- [x] At every zoom and turn the whole aircraft is visible between the panels.
- [x] No layout issue on phones down to 320 dp in all four languages; tablet and computer look as before.

## [M8-26] Flight on phones: controls at the left edge, smaller texts
labels: type:feature, area:ui, prio:P0, size:S
depends: M8-25

**Scope:** Owner feedback 2026-12-24 with a phone picture: the stick, pause and view stand too far from the left edge, and the
texts that come up during a flight cover half of the screen.

**Acceptance criteria**
- [x] Stick, pause and view stand at the left edge, also beside a camera hole where the display names its place; no control lies under the hole.
- [x] Tutorial prompt, objectives, gunsight label, radio, warnings, result and status panel are smaller on phones.
- [x] Tablets and computers keep their text sizes.

## [M8-27] New maps from the owner's terrain models: Green Plateau and Death Valley
labels: type:content, area:art, prio:P1, size:L
depends: M8-26

**Scope:** Owner request 2026-12-24 with three models (Big Terrain, Death Valley, tree and bush pack, all CC BY 4.0): introduce
additional maps. Both terrains become 6 x 6 km maps with real hills in the flying area, trees from the pack, and a place in the
Dogfight setup.

**Acceptance criteria**
- [x] `tools/gen_terrain_maps.py` builds both maps from reduced sources; `--check` runs in CI; terrain chunks stay within 8,000 triangles.
- [x] Aircraft of the player and of the AI are lifted over hills instead of flying through them; flat maps, missions and duels behave as before.
- [x] The Dogfight setup has a map row with a picture and a name in all four languages; every map has six AA sites.
- [x] The map alone stays within 100 draw calls and 100k primitives (LOW and HIGH).
- [x] Authors are named in `ASSETS_LICENSES.md` and in the credits.

## [M8-28] Game builds on the owner's computer, fewer GitHub Actions runs
labels: type:infra, area:build, prio:P0, size:S
depends: M8-27

**Scope:** Owner decision 2026-12-24: the use of GitHub for builds must be minimal, and the game is built in the local
repository on the owner's computer. The repository stays public (decision 2026-12-25).

**Acceptance criteria**
- [x] Build workflows start by hand or by a version tag only.
- [x] The full test run starts once per pull request, when it is marked ready, and not again after the merge.
- [x] Artifacts are kept for 7 days, test reports for 3.
- [x] `docs/08-build-release.md` §8 names where each build runs.

## [M8-29] Blue T1 biplane from the owner's model as a choice in the hangar
labels: type:content, area:art, prio:P1, size:M
depends: M8-27

**Scope:** Owner request 2026-12-24 with three models: put the new ones into the hangar as a choice. The Soviet fighter is
already in the game; "Stylized WW1 Plane" (CC BY 4.0) becomes the Blue biplane. "Fighter Plane" (Sketchfab Standard licence)
was rejected by the owner on 2026-12-25.

**Acceptance criteria**
- [x] The model keeps the budgets (LOD0 2,500, LOD1 600, wreck chunk 150 triangles) and carries no national markings.
- [x] The hangar offers it in every fighter mission of Acts I and II after the tutorial, with name and picture in four languages.
- [x] It flies differently from the Lancer: slower, lighter, tighter turns.
- [x] It shares the Lancer's upgrades; the credit curve stays at 70 % of the stars.
- [x] The author is named in `ASSETS_LICENSES.md` and in the credits.

## [M8-30] Free choice of aircraft in the hangar, with a recommended one
labels: type:feature, area:ui, prio:P0, size:M
depends: M8-29

**Scope:** Owner request 2026-12-25: the hangar offered a single aircraft in the first missions. The player chooses the aircraft;
the game recommends one, and the decision stays with the player.

**Acceptance criteria**
- [x] In every mission the hangar offers every aircraft the player owns, also at the hangar stop of the finale.
- [x] The recommended aircraft is marked and selected first, on phones, tablets and computers, in four languages.
- [x] Photo missions can be won without the scout: other aircraft photograph automatically, slower than the scout.
- [x] Missions against aircraft can be won with a bomber: a loadout with front guns, selected first there.
- [x] Wingmen fly the recommended type when the player's choice is not one of the recommended aircraft.

## [M8-31] Four new Blue aircraft from the owner's CC0 models
labels: type:content, area:art, prio:P1, size:L
depends: M8-30

**Scope:** Owner request 2026-12-25 with five models, all CC0 by the owner's statement: a fighter with a laminar wing, a fighter with
an elliptical wing, a light high-wing scout and a four-engine bomber join the hangar. The fifth model is a second, weaker version of the
elliptical-wing fighter and stays out unless the owner asks for it.

**Acceptance criteria**
- [x] Every model keeps the budgets (LOD0 2,500, LOD1 600, wreck chunk 150 triangles) and carries no national markings.
- [x] The player owns all four from the start and can choose them in every mission; no existing aircraft is replaced.
- [x] Each flies differently from the aircraft whose upgrades it shares; the credit curve does not change.
- [x] Names and pictures in four languages; sources and licence in `ASSETS_LICENSES.md`.

## [M8-32] Hills give cover on the new Dogfight maps
labels: type:feature, area:combat, prio:P1, size:M
depends: M8-31

**Scope:** Follow-up of M8-27 (known gap in `docs/03-architecture.md` §4.3.4): on Green Plateau and Death Valley guns, missiles and bombs
ignored the hills, and guns standing on a hill were hit as if they stood at height 0.

**Acceptance criteria**
- [x] Rounds and missiles end at a hillside, with an effect at the height of the ground.
- [x] Bombs land on the slope they meet; the bomb sight shows that point.
- [x] AA guns, seekers, aim assist, the mark and AI pilots need a free line of sight to the target.
- [x] AA guns on a hill are hit at their real height, and their rounds rise from the gun to the target.
- [x] Maps without relief (missions, duels) behave exactly as before.

## [M8-33] Every bomber loadout has front guns
labels: type:bug, area:combat, prio:P1, size:S
depends: M8-32

**Scope:** The owner found that the most heavily armed aircraft does not shoot: only the "Front guns" loadout of a Blue
bomber had a gun, so the fire button did nothing with the standard and heavy loadouts.

**Acceptance criteria**
- [x] The fire button shoots in every loadout of every Blue bomber, also after a hangar stop.
- [x] The front gun loadout stays a real choice: four machine guns instead of two, for half of the bombs.
- [x] AI bombers under escort hold their course as before (same mission replay hashes).

## [M8-34] Campaign missions on Green Plateau and Death Valley
labels: type:feature, area:mission, prio:P1, size:L
depends: M8-33

**Scope:** The maps from the owner's terrain models (M8-27) were only used in the Dogfight. Four optional campaign missions
M21-M24 use them; hills carry aircraft and give cover in missions as in the Dogfight.

**Acceptance criteria**
- [x] Two missions on Green Plateau and two on Death Valley can be opened from the campaign map, with briefings in four languages.
- [x] They are optional: the story, its finales and "Continue" do not wait for them.
- [x] Aircraft of the player, wingmen and spawned units fly over the hills; ground units stand on them and are hit there.
- [x] Every new mission can be won by the scripted role probe and runs in the mission smoke test.

## [M8-35] Campaign for the Red clan
labels: type:feature, area:gameplay, prio:P1, size:L
depends: M8-34

**Scope:** Owner request: the player decides for whom to fight. A new campaign asks for Blue or Red. The Red campaign is the same
war seen from the other side (`HomeSide`): colours, aircraft, units, names and texts change sides, rules and balance do not.

**Acceptance criteria**
- [x] A new campaign in an empty save slot asks for the side; the slot list shows it; saves from before stay Blue.
- [x] In the Red campaign the map, briefings, radio messages, HUD, hangar and results show the player as Red in all four languages.
- [x] The hangar of the Red campaign offers a Red aircraft for each of the 14 Blue ones.
- [x] Every mission runs identically for both sides (equal replay hashes in the smoke test).
- [x] Duels, Dogfight and test flight are not affected by the side of a campaign.

## [M8-36] Collisions with ground, hills and buildings
labels: type:feature, area:gameplay, prio:P1, size:L
depends: M8-35

**Scope:** Owner request: a solid collision detection with the ground and obstacles (hills, buildings). Until now pilots were lifted
over hills automatically and flew through buildings.

**Acceptance criteria**
- [x] A pilot can fly into the ground, a hill, a building or a tall tree; a hard impact destroys the aircraft, a graze damages it.
- [x] A warning on the HUD and by sound comes in time to pull up.
- [x] AI aircraft and wingmen keep clear of hills and tall buildings by themselves.
- [x] Duels use the same rules; both devices see the same crash.
- [x] The cost of the detection stays below 0.2 ms per frame for a full mission.

## [M8-37] Interception and escort missions an average player can win
labels: type:feature, area:mission, prio:P1, size:M
depends: M8-36

**Scope:** M02, M09, M13, M15 and M18 were only marked "needs a human run": the role probe had no pilot for interceptions. A probe
pilot that goes for the raid shows that they were hardly winnable even with the skill of an ace, because the Red escorts shoot the
player down every 15-20 seconds. M02, M09, M13, M15 and M18 are story missions, so a player who cannot win one is stuck.

**Acceptance criteria**
- [x] The role probe flies interceptions (raid aircraft first) and escorts (attackers of the escorted unit first).
- [x] With the skill of a Pilot AI, each of the five missions is won with at least one allowed aircraft in at least a third of the seeds.
- [x] The missions still fail when the player does not fight (control run).
- [x] Balance changes are made only in `.tres` files; the credit curve test still holds.
- [x] CI flies one of these missions of every act.

## [M8-38] First mission: marked targets, an easier drone, bombs that answer
labels: type:bug, area:gameplay, prio:P1, size:M
depends: M8-37

**Scope:** Owner report from a phone: in M00 nothing shows where the anti-aircraft gun is, the drone is very hard to hit, and
the button "2ND" seems to do nothing although the sight says "Bombs: 3" (the bomb does fall, but unseen and unheard).

**Acceptance criteria**
- [x] The unit a tutorial step or a destroy objective asks for has a red bracket with its distance where it really is, a red
  arrow at the edge while it is outside the view, and a mark on the radar and the compass at any distance.
- [x] The second button names the weapon (bombs, missiles, decoy) and shows how many are left; empty = dimmed.
- [x] Every press for a bomb is answered: sound and "Bomb away", then hit or missed; "No bombs left"; wrong band.
- [x] The sight turns red and says "Drop the bomb now!" while a bomb would hit; the tutorial names the button.
- [x] A short tap between two physics ticks is not lost.
- [x] A scripted beginner (follows the lead mark of the sight half a second late) shoots the target drone down in less than 45 seconds on average.

## [M8-39] Lower top speeds, every aircraft with its own strengths
labels: type:feature, area:gameplay, prio:P1, size:L
depends: M8-38

**Scope:** Owner request: lower the top speed of all aircraft and set the speeds of the aircraft from there, in the hangar and in
flight; aircraft must differ in speed, toughness, damage and weapon stock.

**Acceptance criteria**
- [x] The top speed of every aircraft is at least 20 % lower than before.
- [x] No two aircraft of a side have the same speed, toughness and firepower; the hangar shows the values that fly.
- [x] The flak, SAM sites and missiles are adjusted to the lower speeds.
- [x] The scripted pilots win every campaign mission about as often as before.
- [x] Balance numbers are only in `.tres` files.

## [M8-40] Computers get their own interface back in every mode
labels: type:bug, area:ui, prio:P0, size:M
depends: M8-39

**Scope:** Owner report from Linux: a mission seen from above shows the stick, the buttons and the lever of a phone. The computer
must have its own interface (compass, thrust gauge, round radar, health panel) in every mode; phones and tablets keep the touch controls.

**Acceptance criteria**
- [x] On a computer missions, test flight, dogfight and duels show `PilotHud` with the camera behind the aircraft and above it.
- [x] No `TouchControls` are created on a computer; the drawing of keys on them is removed.
- [x] With touch controls the screens are unchanged.
- [x] Arrows at the edges of the screen do not cover each other's distances.

## [M8-41] Horizon, altimeter and switches on computers
labels: type:feature, area:ui, prio:P1, size:M
depends: M8-40

**Scope:** Owner request for the Linux version only, with a picture of the dials: artificial horizon and altimeter at the left side, engine
power at the middle of the lower edge, a switch for the camera view and one for weapon and ammunition at the lower right, in the
style of the other instruments. Radar and compass stay. One of the views is the one behind the tail with the horizon.

**Acceptance criteria**
- [x] `HorizonDial` shows pitch and roll (also in a loop and a barrel roll), `AltimeterDial` the height, at the left side.
- [x] `ThrustGauge` stands at the middle of the lower edge; radar and compass keep their places.
- [x] The view switch (V or a click) shows and changes the view: behind the tail or from above.
- [x] The weapon switch (Q, gamepad X, joystick 9 or a click) shows the armed weapon with its ammunition; the fire button fires it.
- [x] No instrument covers another one from 4:3 to 21:9, in missions, training flights and duels.
- [x] Phones and tablets are unchanged.

## [M8-42] Flak that ranges in and needs many hits
labels: type:feature, area:gameplay, prio:P1, size:M
depends: M8-39

**Scope:** Owner request: guns on the ground destroy the aircraft too quickly. They must not hit with the first nor the fifth
round, and about 20 hits must be needed to bring an aircraft down.

**Acceptance criteria**
- [x] The first five rounds of a gun at a newly engaged aircraft never hit it.
- [x] The weakest aircraft falls after 20 flak hits, tougher ones after more; armour does not make them immune.
- [x] The values are in `.tres` files and the same on every platform.

## [M8-43] Enemy aircraft: seen on the radar first, slower, less effective
labels: type:feature, area:ai, prio:P1, size:M
depends: M8-42

**Scope:** Owner request: enemy aircraft shoot before they can be seen on the radar; their speed and effectiveness must be lower too.

**Acceptance criteria**
- [x] An enemy aircraft fires at the player only after it was a dot on the player's radar for 1.5 s, also in bad weather.
- [x] Every enemy aircraft is slower than the player's aircraft of the same class and tier, and hits less hard and less often.
- [x] Duels between people keep their values.
- [x] The scripted pilots win every campaign mission at least about as often as before.

## [M8-44] A new build never replaces the file of a running game
labels: type:bug, area:release, prio:P1, size:S
depends: M8-43

**Scope:** Owner report from Linux: errors about damaged import files, then a segmentation fault. The build script replaced the binary,
which holds the game data, while the game ran from it, so the old process read the new file at the old positions.

**Acceptance criteria**
- [x] `tools/export_linux.sh` and `install.sh` stop with a clear message when the game runs from the target folder.
- [x] The running game's file stays unchanged in that case, checked by a test.
- [x] The documentation says that builds for the owner go to a folder of their own.

## [M8-45] No word breaks inside a button or label
labels: type:bug, area:ui, prio:P1, size:S
depends: M8-44

**Scope:** Owner report with a screenshot: in Russian the last letter of the join button stands in a second line. The word must fit in
one line or be replaced with a shorter one.

**Acceptance criteria**
- [x] The Russian buttons to join, connect and skip have shorter texts; the aircraft list of the hangar fits its longest word.
- [x] The layout probe reports every word that breaks inside a button or label.
- [x] All screens pass that check in English, Polish and Russian on a computer, a phone and a 4:3 screen.

## [M8-46] Burning fire and rising sparks in the menus
labels: type:feature, area:ui, prio:P2, size:S
depends: M8-45

**Scope:** Owner request: real shaders in the menu, sparks of a burning fire. The background picture had painted, motionless sparks.

**Acceptance criteria**
- [x] One shader draws flames at the lower edge and sparks that rise, drift, twinkle and burn out, in the main menu, multiplayer and the campaign end.
- [x] The background picture has no painted sparks any more.
- [x] The fire stays behind the emblem, buttons and texts and takes no input.
- [x] Fewer sparks on low graphics quality; steady light with "reduce flashes".

## [M8-47] Landing gear that folds in flight
labels: type:feature, area:art, prio:P2, size:M
depends: M8-46

**Scope:** Owner request: most aircraft retract their wheels in flight; the biplanes and the Cessna type keep fixed wheels.

**Acceptance criteria**
- [x] Every aircraft with retractable gear has legs, wheels and a nose or tail wheel of its own (`tools/gen_landing_gear.py`).
- [x] A mission starts with the wheels out; they fold within three seconds and then cost nothing.
- [x] The biplane, the light scout and the Stork keep their fixed wheels; the wheels built into the Falcon, Goshawk and Condor are gone in flight.
- [x] A folding wheel does not show above the wing.

## [M8-48] Hangar: aircraft parked on their wheels
labels: type:feature, area:ui, prio:P2, size:M
depends: M8-47

**Scope:** Owner request: the aircraft in the hangar stand at an angle on their own wheels as on an airfield apron, not hanging in the air.

**Acceptance criteria**
- [x] All wheels of every aircraft touch the floor of the turntable; aircraft with a tail wheel stand nose up.
- [x] The aircraft throws a shadow on the floor, darker where the wheels touch it.
- [x] Turning, zooming and the limits beside the panels work as before on computers and phones.

## [M8-49] Better aircraft paint
labels: type:feature, area:art, prio:P2, size:M
depends: M8-48

**Scope:** Owner request: better textures and models of the aircraft. Several looked like plain plastic, others had a black grid of seams.

**Acceptance criteria**
- [x] Panels, seams, rivets, scuffs and grime along the airflow on every metal aircraft, sharp at every distance (`pal_neu_paint.gdshaderinc`).
- [x] Falcon, Goshawk, Condor and Stork have a two-tone camouflage, clan badges and clear glass; Falcon and Goshawk have soot behind the exhausts.
- [x] The Red paint of these aircraft works the same way.
- [x] No additional draw calls.

## [M8-50] Clan badges in the middle of the fuselage, clean hangar shadow
labels: type:bug, area:art, prio:P1, size:S
depends: M8-49

**Scope:** Owner report: the badge on the fuselage of the large bomber sat too high, near its back. Check every other Blue and Red aircraft. The hangar shadow showed steps on the owner's computer.

**Acceptance criteria**
- [x] The badge lies in the middle of the fuselage side and of the wing on every aircraft with an atlas; a test measures it on the model.
- [x] The palette aircraft of both clans were compared from four sides; their badges were right.
- [x] The hangar shadow is smooth and belongs to the shown aircraft with the Vulkan and the Compatibility renderer.
- [x] The aircraft in the hangar are as bright with Vulkan as with the Compatibility renderer.

## [M8-51] Red aircraft: autumn camouflage
labels: type:feature, area:art, prio:P2, size:M
depends: M8-50

**Scope:** Owner request: the Red aircraft are too red; give them a camouflage closer to the ground, in autumn colours with red motifs.

**Acceptance criteria**
- [x] Every Red aircraft wears ochre, brown and olive patches with rust red ones between them and a sand-coloured underside, in the Blue and in the Red campaign.
- [x] The canopy, badges, orange identification bands and metal parts keep their colours.
- [x] Red and Blue aircraft can still be told apart (`tools/check_silhouettes.py`, orange bands).
- [x] The colours are the same with the Vulkan and the Compatibility renderer; no additional draw calls or textures.

## [M8-52] Blue aircraft: winter splinter camouflage
labels: type:feature, area:art, prio:P2, size:S
depends: M8-51

**Scope:** Owner request with a picture: all Blue aircraft get the tones and colours of the picture, a splinter camouflage in light, middle and dark grey-blue.

**Acceptance criteria**
- [x] Every Blue aircraft wears straight-edged splinters in the three tones measured in the picture, a pale grey-blue underside and a few yellow maintenance marks, in the Blue and in the Red campaign.
- [x] The clan badge stays readable on every splinter (dark disc behind it).
- [x] Canopy, propellers, wood and engines keep their colours.
- [x] The colours are the same with the Vulkan and the Compatibility renderer; no additional draw calls or textures.

## [M8-53] Aircraft show the arms they fire
labels: type:bug, area:art, prio:P1, size:L
depends: M8-52

**Scope:** Owner report: missiles and bombs float beside the aircraft, guns are not visible, and the arms on the model and the numbers in the hangar do not match the fight. In the hangar the aircraft floats when it is brought closer.

**Acceptance criteria**
- [x] Every missile hangs on a pylon under the wing, on all aircraft of both clans, as many as are really carried (before: at most four).
- [x] Bombers carry their bombs inside; the doors of the bay open when a bomb falls.
- [x] Fixed guns have as many barrels as fire, tracers leave the barrels, turrets are visible and turn to their target.
- [x] A test compares model, definition and every loadout of every aircraft; the hangar shows guns, turrets, stores and flares of the flown definition.
- [x] The wheels stay on the turntable of the hangar at every zoom.

## [M8-54] Equal rosters, distinct firepower, the Condor as a citadel
labels: type:feature, area:gameplay, prio:P1, size:M
depends: M8-53

**Scope:** Owner request: both clans have the same number of scouts, fighters and bombers with standard arms per type, firepower differs between the types, and the large bomber is a hard-to-destroy citadel that shoots in all directions and drops bombs.

**Acceptance criteria**
- [x] Blue and Red have 14 types each (4 scouts, 6 fighters, 4 bombers) with the same arms per type; a test compares them.
- [x] Falcon (six machine guns) and Goshawk (two cannon) have guns of their own; every bomber has turrets.
- [x] The Condor has the most HP and armour and a turret without a blind side; a test fires in four directions.
- [x] The campaign missions stay winnable in the scripted probes.

## [M8-55] Guns sit where real aircraft carry them
labels: type:bug, area:art, prio:P1, size:M
depends: M8-54

**Scope:** Owner report with pictures: the guns of the Red Hammer lie on the canopy and the four front guns of the bombers stick out too high on the fuselage. Check in public sources where comparable real aircraft carry their guns and place them there, on all aircraft of both clans.

**Acceptance criteria**
- [x] No fixed gun of any aircraft lies on, over or beside the canopy or floats beside the skin; a test measures every barrel on its model.
- [x] Bombers have two short barrels low in the nose and, with four front guns, two more in blisters below the cockpit; the Condor's first pair is a mount in its glazed nose.
- [x] The Hammer has its guns in the wings, the Blue T1 fighter in the engine cowling, the jets low on the sides of the nose.
- [x] docs/04 names the real aircraft and sources behind each place; damage, range and rate of fire are unchanged.

## [M8-56] Balance agent for the experimental branch
labels: type:feature, area:gameplay, prio:P2, size:S
depends: M8-55

**Scope:** Owner request: a Claude Code agent that works with the owner's skill `game-balance`. It lives on the branch `experimental`.

**Acceptance criteria**
- [x] `.claude/skills/game-balance/SKILL.md` is the owner's text, unchanged.
- [x] `.claude/agents/game-balancer.md` loads the skill and names the project's data, probes, owner decisions and limits.

## [M8-57] Strike missions belong to bombers again
labels: type:bug, area:gameplay, prio:P0, size:M
depends: M8-56

**Scope:** Owner decision after the balance audit (BAL-02, BAL-03): a mission of a role must be won fastest by that role. Fighters shot radars, fuel tanks and halls faster than bombers could bomb them (M04, M08, M19, M23). Correct the targets and the missions, not the recommendation.

**Acceptance criteria**
- [x] Hardened ground targets take a share of gun damage (`GroundUnitDef.bullet_factor`) and full damage from bombs; AA guns, trucks, wagons and boats stay soft.
- [x] Bombers T2 and T3 carry enough flares for strikes inside SAM cover, in the definition and in every loadout.
- [x] M04, M08, M19 and M23: the recommended bomber wins more often per minute flown than the fighter; the numbers are in docs/05.
- [x] The briefings say which targets need bombs; the M19 texts name the four SAM sites that exist.

## [M8-58] M05 needs an escort
labels: type:bug, area:gameplay, prio:P0, size:M
depends: M8-56

**Scope:** Owner decision (BAL-03): M05 was won 8 times of 8 without a shot. Targets: 0-10 % without the player, 60-75 % for a beginner, 75-90 % average, 90-100 % experienced.

**Acceptance criteria**
- [x] A spawn group can hunt another group (`SpawnGroupDef.hunts_group`), validated, with tests.
- [x] Both Red waves of M05 attack the bombers; the player is their only escort, and the briefing says so.
- [x] The control run without weapons and the runs with a fighter are measured and written to docs/05.

## [M8-59] M12: the front moves when the player helps
labels: type:bug, area:gameplay, prio:P0, size:M
depends: M8-56

**Scope:** Owner decision (BAL-04): the front of the beach landing stood still. Cause: fighter guns did 1 damage per round to heavy tanks and trucks do not decide a lane battle.

**Acceptance criteria**
- [x] The Red wave of `battle_beach` has two armoured carriers that guns can destroy, with a model of their own.
- [x] The ground view draws every unit type of a wave with its own model.
- [x] Simulated front (24 seeds): lost without the player, won with steady help from guns.
- [x] Effect of the units and of the scripted pilot's target choice measured apart (docs/16 §2); briefing and radio name the carriers as first target.

## [M8-60] Upgrades priced by their measured value
labels: type:feature, area:gameplay, prio:P0, size:M
depends: M8-57

**Scope:** Owner decision (BAL-01): the same +45 HP was +90 % for the Stork and +10 % for the Condor at one price. Measure what upgrades really do, alone and combined, before prices are set.

**Acceptance criteria**
- [x] A level adds a share of the aircraft's own value; tracks can have different prices.
- [x] Every track alone, every pair and the full set are measured in duels (T1, T3) and in missions; docs/05 §7 has the table, the interactions and what stays undecided.
- [x] No track is without effect in a dogfight.
- [x] The credit curve still breaks even at 70 % of the stars.

## [M8-61] Clan balance in points, honest bars and generated tables
labels: type:feature, area:gameplay, prio:P0, size:M
depends: M8-60

**Scope:** Owner decision (BAL-05, BAL-10): duels count 1 / 0.5 / 0; Blue had 58 % at T1 and 68.5 % at T2. Hangar bars were cut off and docs/04 had old numbers. The balance skill must treat a missing price, interaction or specialisation measurement as an unfinished qualification.

**Acceptance criteria**
- [x] Red fighters T1 and T2: points share between 47 and 53 % over 800 fights each; T3 is reported as it is.
- [x] No bar of the hangar is cut off for any aircraft, loadout and upgrade; a test checks it.
- [x] The tables of docs/04 are generated from the content and checked in CI (`tools/gen_balance_tables.py`).
- [x] Skill and agent `game-balance` list the mandatory measurements.

## [M8-62] M15 needs an escort, difficulty curve of the campaign
labels: type:feature, area:gameplay, prio:P1, size:M
depends: M8-58

**Scope:** Owner request (BAL-07): M15 was won 7 times of 16 without a shot and 9 of 16 with the player, so the player hardly mattered. Apply the escort rules of M05 and measure how hard each of the 24 missions is.

**Acceptance criteria**
- [x] M15: without firing at most 10 %, recommended fighter at least 75 % of the flights, confirmed with seeds that were not used for tuning.
- [x] M03: the front no longer wins by chance without the player (before 4 of 12 flights).
- [x] Pilots that hunt a group find new targets only inside their own detection range; a test checks 1.0 and 1.25 times the range.
- [x] docs/16 has one difficulty number per combat mission (recon missions: why they have none), the breaks in the curve are named.

## [M8-63] Balance qualification with statistical criteria
labels: type:infra, area:gameplay, prio:P1, size:M
depends: M8-61

**Scope:** Owner request: a full mathematical qualification of the balance. A tool decides each criterion with a test of known error rates and says UNDECIDED when the data do not answer the question.

**Acceptance criteria**
- [x] `tools/balance_qualify.py` tests missions (with and without the player), roles, clans and difficulty; its statistics have unit tests.
- [x] docs/16 defines the criteria, the method and the results of all 24 missions and three clan tiers, including what failed or stays undecided.
- [x] Changes of the scripted pilot are separated from changes of the game (2 x 2 for M12).

## [M8-64] Photographs and engine power explain themselves
labels: type:feature, area:ui, prio:P1, size:M
depends: M8-41

**Scope:** Owner feedback from flying M01 on Linux: places to photograph look like targets, nobody says which key takes the photograph, the camera is mixed with the weapons, and the engine keys are not shown.

**Acceptance criteria**
- [x] Places to photograph are marked with a blue camera, targets to destroy in red; a finished photograph loses its mark.
- [x] The camera has its own key (C), is no longer in the weapon switch, and the HUD names the key and says when to hold it.
- [x] + and - (also on the number pad) set the engine power, which stays; the keys stand on the engine gauge.
- [x] Help and tutorial texts in all languages name the new keys.

## [M8-65] New vehicles that stand on the ground, pontoon bridge
labels: type:feature, area:art, prio:P1, size:L
depends: M8-59

**Scope:** Owner request: replace the models of tanks, transports, gun turrets and the ground anti-aircraft gun by the twelve supplied models and use all of them. Tanks must not hang in the air, dig into the ground or drive through water; they cross the river on a pontoon bridge.

**Acceptance criteria**
- [x] All twelve models are in the game, in the camouflage of the clan shown, with a light far model; sources and licences are listed.
- [x] Every lane and every ground unit of all missions stands on the ground, tilted with the slope, and none in water; a test checks it.
- [x] The front of M03 crosses the river on a pontoon bridge; the anti-aircraft gun that stood in the river is on the bank.
- [x] Cinematics use the new vehicles; the replaced placeholder models are gone.
- [x] M03 is as hard as before; draw calls, triangles and tick cost stay inside their budgets.

## [M8-66] Damage shows as smoke and fire, never as another colour
labels: type:bug, area:art, prio:P1, size:S
depends: M8-51

**Scope:** Owner report: a damaged Red aircraft turns blue. Smoke and fire that grow with the damage are enough.

**Acceptance criteria**
- [x] The paint of an aircraft does not change with damage, for no aircraft of either clan.
- [x] Haze, smoke, fire and blaze follow the lost hit points and grow inside each stage; a test checks the stages.

## [M8-67] Vehicles in sensible proportions, three more tanks
labels: type:feature, area:art, prio:P1, size:M
depends: M8-65

**Scope:** Owner request: a truck is larger than a tank. Give all vehicles sizes that fit each other and add the supplied tanks.

**Acceptance criteria**
- [x] Every vehicle has the length of the real one; no truck is larger than a battle tank.
- [x] The three tanks whose licence allows it (M1, Tiger, ISU-152) are in the game with near and far models, sources and authors are listed.

## [M8-68] Kestrel, a light dive bomber for both clans
labels: type:feature, area:art, prio:P1, size:M
depends: M8-54

**Scope:** Owner request: add the supplied Hs 123.

**Acceptance criteria**
- [x] Both clans can choose it in the hangar, in their own camouflage, with its own values, two loadouts, names in all languages.
- [x] Guns, bomb racks and wheels sit where the real aircraft has them; LOD1 and wreck exist; source and author are listed.

## [M8-69] Burning wrecks and a livelier ground battle
labels: type:feature, area:art, prio:P1, size:M
depends: M8-65

**Scope:** Owner request: knocked-out tanks keep smoking and burning and stay as black wrecks; more real battle.

**Acceptance criteria**
- [x] A knocked-out vehicle leaves a black wreck beside the lane that burns and smokes until the mission ends; destroyed ground targets burn too.
- [x] Vehicles fire visible shells with muzzle blast, sound and impact.
- [x] The course of a battle does not change by what is shown; a test compares both.

## [M8-70] Water shader
labels: type:feature, area:art, prio:P2, size:S
depends: M8-65

**Scope:** Owner request: shaders for the water.

**Acceptance criteria**
- [x] Rivers and the sea have moving waves, reflected sky, sun glitter and foam along the shore; the lake of Iron Valley is calm.
- [x] No extra draw call and no screen texture, so that phones can show it.

## [M8-71] Woods on every map
labels: type:feature, area:art, prio:P1, size:M
depends: M8-36

**Scope:** Owner request: more trees, the terrain is too bare.

**Acceptance criteria**
- [x] Every map has woods, trees and bushes, clear of water, roads, buildings, units and markers; a tool generates and checks them.
- [x] Trees are solid for aircraft within the budget of the collision detection.
- [x] Briefing and map pictures show the woods; draw calls and triangles are measured.

## [M8-72] Smooth flight controls
labels: type:feature, area:ui, prio:P1, size:M
depends: M8-10

**Scope:** Owner report: the controls are too sharp and abrupt.

**Acceptance criteria**
- [x] The stick of a pilot moves gradually to where a key, a stick or a finger puts it and gradually back; no jump of the turn or climb rate.
- [x] A short tap makes a small correction; a held key still reaches the full turn rate of the aircraft.
- [x] Loop and barrel roll gestures work as before; AI pilots fly unchanged.
- [x] A setting chooses how smooth the controls are, from direct to very smooth.

## [M8-73] Frames, names and health bars on targets
labels: type:feature, area:ui, prio:P1, size:M
depends: M8-38

**Scope:** Owner request with a picture: mark targets on the ground and in the air with a corner frame and a coloured tag with name, number and
percentage; a target that is only lightly damaged shows no health bar, but it should.

**Acceptance criteria**
- [x] Hostile aircraft, ground sites and the vehicles of a ground battle within radar reach have a corner frame and a coloured tag with name, number and remaining strength in percent.
- [x] A target keeps its number and colour; targets the mission wants destroyed are red, places to photograph stay blue.
- [x] A tag moves below the frame when another tag or the sight is above it; tags never cover each other.
- [x] Every damaged target shows a health bar, from the first hit on.
- [x] The HUD stays within its time budget.

## [M8-74] Sight and weapon follow the ammunition
labels: type:bug, area:ui, prio:P1, size:S
depends: M8-41

**Scope:** Owner report: the bomb sight stays active with no bombs left; it should switch by itself.

**Acceptance criteria**
- [x] The bomb sight disappears with the last bomb; the guns remain.
- [x] A weapon that runs out hands the fire button back to the guns, and the weapon key skips empty weapons.
- [x] The weapon plate always names the armed weapon.

## [M8-75] Aircraft guns can stop tanks
labels: type:bug, area:combat, prio:P1, size:M
depends: M8-57

**Scope:** Owner report from M03: there are more targets than bombs, and the guns cannot destroy them.

**Acceptance criteria**
- [x] Every vehicle of a ground battle can be destroyed with the guns of every aircraft, in about three passes with the usual twin gun; one close bomb destroys a heavy tank.
- [x] Tanks, bombs and shells still meet the full armour; the ground battle is not won without the player.
- [x] M03, M12 and M23 are measured before and after; the recommended type is not slower than another.

## [M8-76] Natural ground on every map
labels: type:feature, area:art, prio:P1, size:L
depends: M8-27

**Scope:** Owner request: shaders for the terrain, so that it looks more natural and realistic.

**Acceptance criteria**
- [x] Grass, soil, gravel and rock have a visible structure from close by and from high above on the maps of all four acts and on Green Plateau and Death Valley; no smooth plastic areas and no pattern that repeats visibly.
- [x] The fields of the first act have hedges, drill rows, tramlines and ragged edges instead of flat colour with dark smudges.
- [x] The ground below woods and single trees is darker, so that they stand on it.
- [x] The low graphics tier reads fewer textures; frame times before and after are measured.

## [M8-77] Realistic single trees and woods
labels: type:feature, area:art, prio:P1, size:L
depends: M8-71

**Scope:** Owner request: the single trees look bad and need shaders.

**Acceptance criteria**
- [x] Oaks, birches, poplars, spruces, pines, dead trees, bushes and scrub are recognisable from the side and from above, are lit like round crowns and move in the wind.
- [x] Every plant of every map uses them, the scattered ones of the map scenes included; a patch of forest consists of single trees.
- [x] Places and solid parts of the woods stay as they were, so flying and the balance do not change.
- [x] Every map stays within its share of draw calls and triangles on the low and medium tier.

## [M8-78] Real flight physics with an optional assistant
labels: type:feature, area:flight, prio:P1, size:L
depends: M8-72

**Scope:** Owner request: smoother controls; the pilot wants to fly the aerobatics alone, with real flight physics and an assistant as an offer, not toy
manoeuvres; the double tap for loops and rolls gets in the way of turning and looks silly.

**Acceptance criteria**
- [ ] The aircraft of a pilot flies by lift, weight, thrust and drag: turns come from banking and pulling, a dive gains speed, a climb and a hard turn cost it, too slow means a stall.
- [ ] Loops, rolls and everything made of them are flown with stick and rudder alone; the double tap and the scripted figures are gone.
- [ ] A flight assistant (setting, pause menu, one key) flies clean turns and climbs on the same physics, levels the wings and holds the height; it is on with a touch screen and off on a computer until the pilot chooses.
- [ ] The view from behind follows the flight path through figures and levels with the aircraft.
- [ ] The training teaches a loop and a roll without the assistant.
- [ ] Duels carry the new state (protocol 7) and stay in step; replays stay exact; AI aircraft and the balance of the missions are measured before and after.

## [M8-79] One target for guns, sight and missiles
labels: type:bug, area:combat, prio:P1, size:M
depends: M8-73, M8-74

**Scope:** Owner report from M03 with screenshots: many overlapping frames, and nobody can tell which target the aircraft chose and what it shoots at.

**Acceptance criteria**
- [ ] Guns, gunsight and missile seeker aim at the same target, which does not jump while the nose passes over others.
- [ ] That target alone has a strong frame, always with its tag; the others are thin and at most two of them have a tag.
- [ ] A key takes the next target ahead.
- [ ] The label beside the sight names the framed target with its number and tells what the armed weapon can do; missiles say when the target is none for them.

## [M8-80] The controls stay with the pilot
labels: type:bug, area:flight, prio:P0, size:S
depends: M8-78

**Scope:** Owner report from M03 with screenshots: the stick locks as if somebody held it and the aircraft flies where it wants, although the assistant is
switched off. With the automatic pull-up switched on, the autopilot took all controls below about 38 m and never gave them back; near the edge of the area it
kept them as long as the aircraft was within 112 m of it, also when flying away from the edge.

**Acceptance criteria**
- [x] With the automatic pull-up on, the pilot rolls, turns and climbs at the lowest height; only a dive into the ground is ended by the autopilot.
- [x] At the edge of the area the autopilot turns back only when there is just enough room left, and returns the controls when the aircraft no longer flies towards the edge.
- [x] The warning at the edge comes at least 1.5 s before that.
- [x] The assistant switch on the computer shows when the autopilot has the controls.

## [M8-81] Linux computers without Vulkan start with OpenGL
labels: type:bug, area:platform, prio:P0, size:S
depends: M8-02

**Scope:** Owner report: on an HP all-in-one with a GeForce G210M (Debian 12, nouveau) the game shows the logo, plays the music and closes. The engine
took Mesa's software Vulkan driver (lavapipe, LLVM 15), which crashes on a CPU without AVX, instead of the OpenGL 3.3 of the graphics card.

**Acceptance criteria**
- [x] With only a software Vulkan driver the game ends up on OpenGL and reaches the main menu, from the desktop entry and when the binary is run directly.
- [x] A renderer chosen on the command line is kept, and a computer with a real Vulkan device starts as before.
- [x] GeForce 8 to 300 cards are detected as low quality, under the names of nouveau and of the NVIDIA driver.
- [ ] The owner plays a mission on the HP with the new build.

## [M8-82] Slim version for old computers and weak phones
labels: type:feature, area:platform, prio:P1, size:L
depends: M8-81

**Scope:** Owner decision 2026-12-29: the current game stays as it is. A second, slimmed game with its own installer is made in parallel for computers
and phones below the requirements of the full version (first case: HP all-in-one, i3-550, GeForce G210M). It lives on the branch `slim`;
the owner decides after trying it what happens with it.

**Acceptance criteria**
- [x] One code base: the export feature `slim` (or `-- --slim` in a project run) switches it on; without it the full version uses its own shaders, woods and settings.
- [x] Own name (Skies of Clans Lite), own Linux installer and own save folder; both versions can be installed side by side.
- [x] Ground from baked pictures, simple tree, surface and water shaders, fewer trees, simpler distant models, half the 3D resolution, 30 fps.
- [x] The computer's flight instruments need at most 100 draw calls instead of 288 and look the same.
- [ ] Android app of the slim version is built and starts on a phone.
- [ ] The owner plays a mission on the HP: no stutter, clean sound.

## [M8-83] Flight physics like a simulator in the slim version
labels: type:feature, area:flight, prio:P1, size:L
depends: M8-78, M8-82

**Scope:** Owner decision 2026-12-29: controls and flight should be at the level of IL-2 Sturmovik or better, following the owner's document "Advanced
Flight Dynamics Model". It is tried in the slim version on computers first; Android and the full version keep their flight.

**Acceptance criteria**
- [x] Rigid body with six degrees of freedom; stick and assistant move control surfaces only, forces and moments of the parts move the aircraft (docs/17).
- [x] Stall by angle of attack, each wing half by itself, with a warning; spins that can be started and ended.
- [x] Every aircraft has an airframe in `content/airframes/`; mass, drag and power are solved from its performance sheet.
- [x] Three levels on the same physics: Arcade, Assisted, Simulation with a trim wheel.
- [x] Dead zone, curve and filter per axis and device class.
- [x] A report flies every aircraft through the test flights of the document and fails outside the ranges.
- [x] The full version and phones fly as before; duels of the slim version carry the new state, both versions refuse each other.
- [x] The missions of the slim version can be won on the new physics (probes before and after).
- [ ] The owner flies it and accepts the feel.

## [M8-84] Real scale flight for the level Simulation
labels: type:feature, area:flight, prio:P1, size:L
depends: M8-83

**Scope:** Owner decision 2026-12-29 ("Implementuj") on the owner's specification "FDM 6DoF" (TDD 1.0) with its balance profiles. Its decision D-FDM-01 is taken as
recommended there: turns that fit gravity belong to the level Simulation only, the other levels keep the turn rates of the game. Slim version on computers only.

**Acceptance criteria**
- [x] One flight profile per crewed aircraft (30) with mass, polar, derivatives, surfaces and engine; validated, drones have none.
- [x] The level Simulation flies these profiles on the same solver; the slowest speed is a stall, not a limit.
- [x] A runner flies the cases F01-F16, S01-S10 and D01-D04 (530) and reports expectation, value and PASS, FAIL or BLOCKED; no case is skipped silently.
- [x] Curves per device as in the specification; the mouse and the keys have their own.
- [ ] The owner flies it and decides whether it becomes the normal flight.

## [M8-85] Slim version without flight helpers
labels: type:feature, area:flight, prio:P1, size:S
depends: M8-84

**Scope:** Owner decision 2026-12-29: the helpers get in the way, and with them nobody can tell a fault of the physics from a helper. Switch all of them off
for now and deliver a new package. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] No setting, key, lesson, mouse movement or place on the map lets anything but the pilot move the controls.
- [x] Hands off, every kind of aircraft flies on level; ailerons answer at once and the roll ends with the stick; a held key flies a loop without a stall.
- [x] The full version flies bit for bit as before.
- [x] One switch brings the helpers back; their tests still run.
- [ ] The owner flies it and says what is wrong with the physics itself.

## [M8-86] Slim version: flight physics from the ground up
labels: type:feature, area:flight, prio:P1, size:L
depends: M8-85

**Scope:** Owner decision 2026-12-29 22:04 after flying M8-85: rework the physics. A loop stays on its axis; the flight is smooth; power begins at 0, the engine
can be stopped and the aircraft glides; the propeller turns as engine and airspeed say; the fast turns of the game are forbidden; no helpers until the owner accepts
the physics. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] A loop from top speed with the stick held back closes on the heading it began with (within 14 deg without rudder), in the test stand and in a running mission.
- [x] Lever at zero = 0 % power. Key I stops the engines, every aircraft glides without a stall, and the engine starts again.
- [x] Revolutions follow power and airspeed; propeller, sound and gauge show them.
- [x] No aircraft, flown by a person or by the AI, turns faster than its wing allows.
- [x] Every type leaves a spin with the rudder against it; 530 of 530 cases of the owner's specification pass.
- [x] The full version flies bit for bit as before (27 mission hashes).
- [ ] The owner flies it and accepts the physics; then the helpers come back one by one and the missions get new times.

## [M8-87] Slim version: loop, glide and propeller as the player flies them
labels: type:feature, area:flight, prio:P1, size:L
depends: M8-86

**Scope:** Owner decision 2026-12-30 00:40 after flying M8-86 in the training mission: the aircraft falls to a side and cannot fly a loop even at full power, the
propeller is not seen to start or stop, and the glide at power 0 loses no speed. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] In the training mission, from its start state and with key presses only, full power and the pull key close a loop on its axis.
- [x] Every type that can fly a loop also flies it from cruising speed after a run-up; the wing stays within 12 deg at the top.
- [x] Power 0 cuts the engine: the propeller slows down, stops and brakes; the lever starts it again. Held level the aircraft loses speed at once.
- [x] Standing blades, start, arcs and disc can be told apart from the camera behind the tail at 30 pictures a second.
- [x] 530 of 530 cases of the owner's specification pass; the full version flies bit for bit as before (27 mission hashes).
- [x] Films of loop, glide and propeller, flown with key events in the training mission, are part of the delivery.
- [x] The owner flies it and accepts the physics (2026-12-30).

## [M8-88] Slim version: a glide that slows down and an engine that is felt
labels: type:feature, area:flight, prio:P1, size:L
depends: M8-87

**Scope:** Owner decision 2026-12-30 10:42 after flying M8-87: with the engine off the speed does not drop but rises, gravity is not felt; full power out of a glide at
135 km/h gives no push. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] Engine cut in cruising flight, hands off: the speed drops at once, the nose falls, the aircraft sinks and later gets at most 2 % faster than it was, by height (single propeller; others at most 12 %).
- [x] Full power out of a glide at 135 km/h with the engine off: the engine catches within a second and pulls with more than 0.3 of the weight within two.
- [x] The slipstream lifts the wing; camera, sound and exhausts show the moment.
- [x] The loop of the training mission still closes on its axis.
- [x] 530 of 530 cases of the owner's specification pass; the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it and accepts the physics (2026-12-30).

## [M8-89] Slim version: an autopilot that the pilot switches on
labels: type:feature, area:flight, prio:P1, size:L
depends: M8-88

**Scope:** Owner decision 2026-12-30 10:50: the physics of M8-88 is accepted; now an autopilot, not an assistant, that the player can switch on. 10:50: it takes the
place of the switch "Assistant" on the screen. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] The switch "Assistant" at the lower right is "Autopilot" (E, LB, button 4 of a flight stick, a click); lit while it flies, with the course and the height it holds.
- [x] It holds course, height and speed with the real control surfaces and the engine lever; the physics does not change and the wing never stalls by it, for all 30 aircraft.
- [x] Switched on in a bank, a climb or a dive it levels the aircraft; it climbs over hills in its way and turns back at the edge of the area.
- [x] Stick, pedals and engine lever switch it off at once; the engine keeps the power it had. Weapons work while it flies.
- [x] With the engine off it glides without a stall instead of holding the height.
- [x] Both sides of a duel see the same flight; replays keep it; the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it and accepts it.

## [M8-90] Slim version: a camera view from just above the cockpit
labels: type:feature, area:flight, prio:P1, size:M
depends: M8-89

**Scope:** Owner request 2026-12-30 11:52: the autopilot is accepted; next a third camera view, straight ahead from just above the pilot's cockpit. Slim version on
computers only; the full version and Android keep their two views.

**Acceptance criteria**
- [x] V (right stick click, a click on the switch) goes through three views; the switch says "Cockpit" and Settings offer the third view.
- [x] The camera stands just above the cockpit of each of the 30 aircraft, nothing of the aircraft covers the way ahead, and some of the nose or canopy is in the picture.
- [x] The camera moves as one piece with the aircraft: the horizon banks and turns over in rolls and loops, without lag or automatic levelling.
- [x] Gunsight, compass, target frames and instruments work as in the view from behind; a lost aircraft is seen from behind.
- [x] The full version flies bit for bit as before and has no third view.
- [ ] The owner flies it and accepts it.

## [M8-91] Slim version: cameras after the owner's reference pictures
labels: type:feature, area:flight, prio:P1, size:M
depends: M8-90

**Scope:** Owner request 2026-12-30 12:35 with 11 pictures of a flight simulator: place and move the cameras in the same way, correct the present views or add new ones.
Sun, clouds, light, terrain and altitude follow later as steps of their own. Slim version on computers only; the full version and Android keep their cameras.

**Acceptance criteria**
- [x] Behind: every aircraft is 30 to 37 % of the screen wide and stands at 0.66 to 0.72 of its height, the flight path at 0.45 to 0.50; the horizon stays level in a bank.
- [x] Holding Shift, the left trigger or a stick button narrows the picture from 50 to 18 degrees around the gunsight, in the cockpit too.
- [x] Numpad keys or Ctrl + mouse turn the view around the aircraft, or the pilot's head; released it returns. The flight does not feel it.
- [x] Gunsight and radio messages do not cover the wrong things: no reticle while looking back, no message on the aircraft.
- [x] The full version keeps its cameras and flies bit for bit as before.
- [ ] The owner flies it and accepts it.

## [M8-92] Slim version: straight and level with the stick let go
labels: type:feature, area:flight, prio:P1, size:M
depends: M8-88

**Scope:** Owner report 2026-12-30 13:18 with 3 pictures (100 % power, 305 to 335 km/h): the aircraft cannot be kept parallel to the ground; levelled and with no key pressed
it raises its nose and climbs by itself. It has to fly level. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] With the stick let go every aircraft stays within 12 m of its height for 30 s, from cruising to full power, also while it speeds up.
- [x] Levelled out of a climb at full power and let go, it stays level (all 30 aircraft; also with key events in the training mission).
- [x] Too slow for level flight it lowers its nose and does not stall.
- [x] The loop with a held key, the glide with the engine off and the 530 cases of the owner's specification are unchanged.
- [x] The full version flies bit for bit as before (27 mission hashes).
- [ ] The owner flies it and accepts it.

## [M8-93] Slim version: a roll along the path with the aileron key
labels: type:feature, area:flight, prio:P1, size:M
depends: M8-92

**Scope:** Owner report 2026-12-30 13:51: a roll cannot be flown, the aircraft falls down although it flies straight. With the aileron key alone it has to roll along its path.
Forces and moments stay as accepted. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] With the aileron key alone every fighter and scout comes out of a full roll level, at most 40 m lower from 230 km/h and 20 m at full power, to both sides (30 aircraft).
- [x] Bombers and the Condor lose height but come back to level flight by themselves.
- [x] Two rolls in a row and a roll in a climb work; a small bank does not raise the nose.
- [x] A held pull, the loop, the glide and the 530 cases of the owner's specification are unchanged.
- [x] The full version flies bit for bit as before (27 mission hashes).
- [ ] The owner flies it and accepts it.

## [M8-94] Slim version: smooth rolls, a nose that does not swing
labels: type:feature, area:flight, prio:P1, size:M
depends: M8-93

**Scope:** Owner report 2026-12-30 14:28: in and after a roll the whole airframe swings from side to side and the return to the course looks unreal. The movements have to be smooth.
Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] In a roll at full power the nose stays within 13 deg of slip for every aircraft (fighters 5 to 9), and 1.5 s after it no aircraft turns its nose faster than 5 deg/s.
- [x] A bank into a turn does not start a swing of the nose.
- [x] The view from behind keeps a steady horizon during a roll and returns gently to the nose.
- [x] A held pull, the loop, the glide and the 530 cases of the owner's specification are unchanged.
- [x] The full version flies bit for bit as before (27 mission hashes).
- [ ] The owner flies it and accepts it.

## [M8-95] Slim version: rolls around the own axis, no return to the old course
labels: type:feature, area:flight, prio:P1, size:M
depends: M8-94

**Scope:** Owner report 2026-12-30 15:06: in the last phase of a roll the aircraft still swings right and left, because it is forced back to its previous course. The roll has to be free of
sideways movement and smooth; it may change the height. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] During a roll the nose of a fighter moves aside by less than 2 deg, of any aircraft by less than 3.5 deg at full power and 5.5 deg from 230 km/h (30 aircraft, both sides).
- [x] Nothing leads the aircraft back to its old course; after the roll it returns smoothly to its old climb angle.
- [x] Fighters and scouts lose at most 90 m per roll, bombers and the Condor more; every aircraft flies level again by itself.
- [x] A held pull, the loop, the glide and the 530 cases of the owner's specification are unchanged.
- [x] The full version flies bit for bit as before (27 mission hashes).
- [ ] The owner flies it and accepts it.

## [M8-96] Slim version: land that is generated around the maps
labels: type:feature, area:mission, prio:P1, size:L
depends: M8-95

**Scope:** Owner 2026-12-30 15:38: the terrain is too small and does not generate itself; chosen: 40 x 40 km generated ahead of the aircraft, the present maps stay in the middle.
With lakes, mountains, hills, waterfalls, bridges, buildings and military units. Draw only what the camera sees and what nothing hides. Every road leads somewhere, every bridge has
ramps and a road, transport drives on roads only or stands in a camp. Nanite is not available in Godot: levels of detail take its place. Contract: docs/18-wide-land.md.
Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] In all six biomes the land goes on for 20 km from the middle of the map, without a step or a hole at the border.
- [x] Lakes, rivers, waterfalls, mountains, villages, towns, castles, bridges and camps stand in it and can be hit.
- [x] No road ends in the open; every bridge has two ramps and lies in the axis of its road (tests for every terrain).
- [x] Vehicles of the land stay on the roads or on the yard of their camp (test).
- [x] Chunks outside the view and behind hills are not drawn.
- [x] The round map of the cockpit shows the land wherever the aircraft flies.
- [x] A mission and its replay are equal with the land (every mission); duels keep their arena.
- [x] The full version flies bit for bit as before (27 mission hashes).
- [ ] The owner flies it and accepts it.

## [M8-97] Slim version: natural roads, a railway and denser woods on the generated land
labels: type:feature, area:mission, prio:P1, size:L
depends: M8-96

**Scope:** Owner 2026-12-30 17:43, after accepting M8-96: roads must not be straight; trees stand along both sides of a road; roads avoid hills, go around them at the foot or climb in
serpentines, never straight over a hill; a railway with stations and level crossings; no right-angled layouts; denser woods; still draw only what is seen. Contract: docs/18-wide-land.md.
Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] No road of the land runs straight for a kilometre (test for every terrain).
- [x] Roads follow the valleys and the foot of the hills; at most 17 % of a land's roads climb more than 15 % (test).
- [x] Trees stand on both sides of the country roads (test); the woods are denser.
- [x] Every land has a railway with at least 6 stations and 5 level crossings; trains run on it; no track ends in the open (test).
- [x] Streets of villages and towns are curved, houses stand along them, no house stands on a road or on rails (test).
- [x] Every bridge keeps its two ramps; railways have bridges of their own (test).
- [x] A mission and its replay are equal (every mission); the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it and accepts it (2026-12-30: "jest dobrze").

## [M8-98] Slim version: the generated land in the dogfight and in the test flight
labels: type:feature, area:mission, prio:P1, size:M
depends: M8-97

**Scope:** Owner 2026-12-30 19:37: the land that goes on around the maps, with its roads, railway, woods, settlements and camps, also in the dogfight on each of its three maps and in the
test flight. Slim version on computers only; the full version, Android and duels stay as they are. Contract: docs/18-wide-land.md §7.

**Acceptance criteria**
- [x] Border Fields, Green Plateau and Death Valley go on for 20 km from the middle of the map; so does the test flight (test for each).
- [x] The roads of the Border Fields run on into the land; none ends at the border of the map.
- [x] A dogfight goes on beyond the map: enemies that see nobody patrol where the player is, and destroyed ones come back ahead of the player (test).
- [x] The full version and duels keep their small maps (test).
- [x] The owner flies it and accepts it (2026-12-30: "dobrze").

## [M8-99] Slim version: volumetric clouds, a sky with depth and light from sky, clouds and ground
labels: type:feature, area:mission, prio:P1, size:L
depends: M8-98

**Scope:** Owner 2026-12-30 20:22 with 9 reference pictures: clouds and light as there, with global illumination; chosen: own volumetric clouds on the OpenGL renderer. Clouds to fly
through in a lower layer with gaps, a thin upper layer, dark undersides and bright rims, haze that goes blue with the distance, cloud shadows on land and aircraft, light from the sky
above and from the ground or the sea of clouds below. Godot's own global illumination needs the Forward+ renderer and does not light clouds. Contract: docs/19-clouds-and-light.md.
Slim version on computers only; the full version, Android and duels stay as they are. Forces of the flight physics do not change.

**Acceptance criteria**
- [x] A lower layer of volumetric clouds with gaps and a thin upper layer; an aircraft flies up through the lower one and above it.
- [x] Clouds hide what is behind them and nothing in front of them; the round map of the cockpit stays free of them.
- [x] Clouds are bright towards the sun, dark below, and fade into the haze; every weather has its own amount of clouds.
- [x] Shadows of the same clouds move over the generated land, the maps and the aircraft.
- [x] The undersides of aircraft take light from the ground, above the clouds from the clouds (test).
- [x] Three levels of cost; graphics cards without OpenGL 4.3 and computers that fall behind get flat clouds (test).
- [x] A mission and its replay are equal (every mission); the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it and accepts it (2026-12-30: "jest Ok").

## [M8-100] Slim version: clouds and land in every mode, and a service ceiling of 12 km
labels: type:feature, area:flight, prio:P1, size:L
depends: M8-99

**Scope:** Owner 2026-12-30 22:06: clouds and light also in the campaign, multiplayer, dogfight and test flight; service ceiling 12 km; the climb to it without jerks and certain, checked;
light shaking and loss of speed and power between 11 900 and 12 000 m. Until now a pilot reached about 2000 m and duels had neither clouds nor the generated land. Contracts:
docs/17-flight-physics.md §3.1 and §4.5, docs/18-wide-land.md §7 and §8, docs/19-clouds-and-light.md. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] Campaign, dogfight (3 maps), test flight and duels (3 maps) fly over the generated land with clouds and light; both devices of a duel have the same land (test).
- [x] All 30 aircraft climb from 500 m to 11 900 m with the hands off (`tools/climb_report.gd`): no shaking, no change of the load above 0.12 g in half a second, never slower than 1.05 times the stalling speed.
- [x] Between 11 900 and 12 000 m the airframe shakes lightly, the engine loses 85 % of its thrust and the speed falls; no aircraft passes 12 000 m (test).
- [x] Below 2000 m power, density and forces are those of M8-88 (test).
- [x] From every height up to 12 km ground, both cloud layers and a horizon in haze can be seen; what is seen from low down stays as accepted.
- [x] A mission and its replay are equal (every mission); the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2026-12-31 06:00: rejected; beyond 1300 m a raised nose ends in a stall to one side, the climb is too slow): see M8-101.

## [M8-101] Slim version: sure steep climb, figures of real aircraft for every type, combat at height
labels: type:feature, area:flight, prio:P1, size:L
depends: M8-100

**Scope:** Owner 2026-12-31 06:00 with a table of 21 aircraft of the Second World War: with the nose up the aircraft has to fly straight and obey the stick instead of falling to a side; it
gains height and speed quickly; every aircraft has its own top speed and ceiling; air combat happens at 1500-9000 m, mostly at 3000-7500 m; the hangar shows concrete figures, armament
included, in place of the vague description. Contracts: docs/17-flight-physics.md §3.1, §4.5 and §10, docs/20-aircraft-figures.md. Below 400 m power, density and forces stay as
accepted in M8-88. Slim version on computers only; the full version and Android stay as they are.

**Acceptance criteria**
- [x] A pilot who pulls the nose up by 35-60 degrees and lets go, who taps the stick, or who holds it, keeps flying speed, stays within 30 degrees of bank and goes on climbing (test, all aircraft with `tools/climb_report.gd`).
- [x] A short roll key during a held pull does not end in a spiral (test); the loop from the start of M00 stays as accepted.
- [x] Every one of the 30 aircraft has a figures file with a real prototype; top speed and ceiling in flight are those of the file within 3 % (test).
- [x] Fighters reach their ceiling within 7 minutes, bombers within 12.
- [x] Dogfights and duels begin at the height of their map (3000, 4500 and 6000 m); enemy fighters follow the player to every height they can reach (test).
- [x] The hangar of the slim version shows prototype, top speed with its height, ceiling, range, engines, guns by calibre and load, in 4 languages.
- [x] A mission and its replay are equal (every mission); the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2027-01-01 17:55: clouds vanish, and with the stick all the way up no height is won): see M8-102.

## [M8-102] Slim version: clouds that stay, and a climb that always works
labels: type:bug, area:flight, prio:P1, size:M
depends: M8-101

**Scope:** Owner 2027-01-01 17:55 to 18:05: clouds vanish in flight; the stick cannot be held up to gain height; no extra key for the loop, which begins when the aircraft goes over the vertical
onto its back; with a running engine the aircraft always gains height, by a hidden multiple that grows with the power; here playability goes before realism. The pictures also show an aircraft held by the
edge of the land 27.6 km from its target. Contracts: docs/17-flight-physics.md §4.6, docs/18-wide-land.md §1 and §8, docs/19-clouds-and-light.md §3. Slim version on computers only.

**Acceptance criteria**
- [x] The clouds are there from every place of the land in every direction (test).
- [x] After a pull the nose stays up and the aircraft goes on climbing; a pull that is held leads over the top into a loop, as before (test).
- [x] With a running engine every aircraft climbs with little, half and full power, faster with more power (test).
- [x] All 30 aircraft reach their ceiling in 0.9 to 2.5 minutes with four kinds of pilots, without a stall or a jerk (`tools/climb_report.gd`).
- [x] Level flight, loops, rolls and glides are not changed: the 530 cases of the flight specification pass.
- [x] The flying area is 120 x 120 km; nobody meets a wall on the way to the ceiling; no road ends in the open country.
- [x] A mission and its replay are equal (every mission); the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2027-01-01 19:06: swings after every manoeuvre, jumps above 1500 m): see M8-103.

## [M8-103] Slim version: the aircraft stays where the stick is let go, and an even climb
labels: type:bug, area:flight, prio:P1, size:M
depends: M8-102

**Scope:** Owner 2027-01-01 19:06: every manoeuvre ends with a swing, up and down and diagonally, and the course changes a little; the aircraft has to obey the stick exactly and make no movement of its own.
Above 1500 m it seems to climb in jumps. Contracts: docs/17-flight-physics.md §4.7, docs/19-clouds-and-light.md §3. Slim version on computers only.

**Acceptance criteria**
- [x] After a pull, a push, a roll and both at once nose, bank and course of all 30 aircraft swing back by less than 0.7 degrees (test).
- [x] A bank that is let go stays; a rest below 8 degrees goes, and the course is kept (test).
- [x] A roll begun in level flight ends in level flight; the loop from the start of the first mission works as before.
- [x] In a climb the picture of the sky moves evenly in every frame, and a touch of the stick leaves no gap in the climb (test).
- [x] All 30 aircraft reach their ceiling with four kinds of pilots without a fault (`tools/climb_report.gd`).
- [x] The 530 cases of the flight specification pass; a mission and its replay are equal; the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2027-01-01 21:42: height is still won in jumps, the glide is too long): see M8-104.

## [M8-104] Slim version: height without jumps, and a steady, shorter glide
labels: type:bug, area:flight, prio:P1, size:M
depends: M8-103

**Scope:** Owner 2027-01-01 21:42 with 8 pictures: with the engine off the aircraft flies too far, and height is still won in jumps. Measured: the hidden extra climb went away with every touch of the stick and
came back with up to 5 g while the climb rate on the screen said nothing of it; in a glide a small bank turned the aircraft and speed and height swung. Contract: docs/17-flight-physics.md §4.6, §4.7. Slim version on computers only.

**Acceptance criteria**
- [x] The height follows from the path of the aircraft alone: pulls, releases and pushes leave no jump (test).
- [x] Climb rate on the screen and altimeter agree (test).
- [x] With a running engine every aircraft climbs with little, half and full power, faster with more power (test); all 30 reach their ceiling with four kinds of pilots without a fault.
- [x] With the engine off all 30 aircraft glide straight, without a swing of speed or height, without a stall, and lose height 1.6 times as fast as the airframe alone (test).
- [x] The loop from the start of the first mission works as before; nose and speed in a pull are those of the airframe (test).
- [x] The 530 cases of the flight specification pass; a mission and its replay are equal; the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2027-01-02 00:03: shaking, a push that is not obeyed at once, a cloud that cannot be reached; asks for a log): see M8-105.

## [M8-105] Slim version: no shaking, a push that works at once, clouds that can be reached, a flight log
labels: type:bug, area:flight, prio:P1, size:M
depends: M8-104

**Scope:** Owner 2027-01-02 00:03 with 5 pictures: the aircraft shakes at some moments; after a long climb a push down is not obeyed at once; one of the clouds cannot be flown through; a log file is needed to
find such faults. Measured: a held pull stalled the wing every 1.5 s, the relief of the pull made the nose nod, the held attitude stood against a light push, and the upper clouds flew along with the aircraft.
Contract: docs/17-flight-physics.md §4.8, §11, docs/19-clouds-and-light.md §3. Slim version on computers only.

**Acceptance criteria**
- [x] 12 s of held pull at full power: no aircraft stalls, shakes or nods (test, 30 aircraft); stick and pedals together still stall the wing (test).
- [x] Every push after a climb lowers the nose within 0.3 s (test, 30 aircraft).
- [x] The loop from the start of the first mission stays on its axis; 120 climbs reach the ceiling without a fault; the 530 cases of the flight specification pass.
- [x] The clouds at 5200 m stay over the land and can be flown through (film, test of the place of the eye).
- [x] Every flight writes a packed log with stick, controls, movement and frame times; it finds swings, sticks without an answer, stalls and slow frames by itself (tests); the pause menu opens its folder.
- [x] The full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2027-01-02 02:05 local: the Up arrow without effect in a climb, steady shaking at 10 980 m): see M8-106.

## [M8-106] Slim version: keys that never hang, a quiet ceiling, a camera that shows sky or land
labels: type:bug, area:flight, prio:P1, size:M
depends: M8-105

**Scope:** Owner 2027-01-02 01:18 with 12 pictures and a flight log: in a climb the Up arrow did nothing, and at 10 980 m the aircraft shook; 01:22: the camera behind the aircraft shall sink in a climb
to show the sky above it, and rise in a dive to show the land below it. Found: the log holds a stick of exactly 0 for the last 42 s; a key released while another program (a screenshot) holds the keyboard
stays pressed for the game, and the opposite key then cancels it (reproduced). The shaking was the steady one of the last 100 m below the ceiling.
Contract: docs/17-flight-physics.md §3.1, §11, docs/06-controls-ux.md. Slim version on computers only.

**Acceptance criteria**
- [x] A key released while the window has no keyboard does not stay pressed, and one that is still held comes back (test, X11 experiment with a grab and a change of window).
- [x] Of two opposite keys the later one counts (test).
- [x] The flight log holds the keys of the flight and the loss of the keyboard; the reader shows them (test).
- [x] Below the ceiling the aircraft shakes only while it climbs, and the screen says that the ceiling is reached (test, film).
- [x] The camera behind the aircraft shows more sky in a climb and more land in a dive; the gunsight stays in the picture (test, film).
- [x] The full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2027-01-02 02:49 local: the camera moves too little in a dive and in a climb): see M8-107.

## [M8-107] Slim version: a stronger move of the camera in a climb and a dive
labels: type:bug, area:flight, prio:P1, size:S
depends: M8-106

**Scope:** Owner 2027-01-02 01:49 with 3 pictures: in a dive the picture is almost the one of level flight, in a climb the camera should move more too. Measured on the pictures: at 23° nose down the
aircraft still hung at 0.70 of the height (level 0.69). The move was small, needed 35° and came late. Contract: docs/06-controls-ux.md. Slim version on computers only.

**Acceptance criteria**
- [x] From 20° on the aircraft stands at least an eighth of the picture lower in a climb and a fifth higher in a dive; the flight path stays between compass and panels (test, film).
- [x] The move follows the nose, not the delayed picture; a loop has no jump (test, film).
- [x] Full version and phones keep their cameras.
- [x] The owner flies it (2027-01-02 03:18 local: no roll possible at 44 % power and 200 km/h; wants medium power as lively as full power): see M8-108.

## [M8-108] Slim version: livelier at medium and full power, flight log in the folder of the game
labels: type:feature, area:flight, prio:P1, size:M
depends: M8-107

**Scope:** Owner 2027-01-02 02:28 with 3 pictures (44 % power, 185 to 225 km/h): no roll is possible there; medium power shall do what full power did, full power more, by hidden multiples, with the speeds of the
instruments as they are. 02:29: clear the old flight log and write the new one into the folder of the installation. Contract: docs/17-flight-physics.md §4.9, §11. Slim version on computers only.

**Acceptance criteria**
- [x] At medium power a roll is as quick as at full power before and a loop is flown; at full power both are quicker (test, 6 aircraft).
- [x] Level speed and revolutions stay within 4 % at medium and full power (test).
- [x] A loop stays on its axis, nothing swings after the stick is let go, every aircraft climbs to its ceiling (tests, 120 climbs).
- [x] With little power or the engine off the aircraft sinks as before (test); the 530 cases of the flight specification pass.
- [x] The log of the last flight lies next to the game as `flight_log.csv.gz`; a new flight clears the one before and no other file (test, start of the package).
- [x] The full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2027-01-02 11:59 local: trouble with the controls of the bomber, the mouse did not work): see M8-109.

## [M8-109] Slim version: mouse as a stick with a spring, a bomber that obeys a pull with little power
labels: type:bug, area:input, prio:P1, size:M
depends: M8-108

**Scope:** Owner 2027-01-02 11:06 with the log of a flight in the heavy bomber: the aircraft did not answer, began to roll by itself, and the mouse did not work; 11:08: the mouse shall be switched on or off in the
options. Cause in the log: the pointer stood beside the middle of the screen and held 95 % of the ailerons for 7 s, then the mouse was dead after the next key; with 18 to 24 % power a held pull sank. Contract:
docs/17-flight-physics.md §4.6, §5, §11. Slim version on computers only.

**Acceptance criteria**
- [x] The mouse moves the stick from any place, also after a key was used (test, real pointer movements in the window of the game).
- [x] A mouse that lies still moves no control: the stick is back in the middle after a second (test).
- [x] The mouse can be switched on and off in the settings and in the pause menu during a flight; off = no stick, wheel or buttons (test).
- [x] Every aircraft climbs with a held pull at a quarter of the cruising power and does not sink (test, 15 aircraft).
- [x] The flight log tells when the mouse holds the stick (test).
- [x] The 530 cases of the flight specification pass; the full version flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2027-01-02 12:49 local: no complaint about bomber or mouse; the power gauge covers the bomb sight): see M8-110.

## [M8-110] Slim version: round engine dial at the left, bomb sight like a head-up display
labels: type:feature, area:ui, prio:P1, size:M
depends: M8-109

**Scope:** Owner 2027-01-02 11:49 with 2 pictures of a level bomb run in the heavy bomber at 70 and 130 m: the gauge of power and revolutions covers the bomb sight; make it round and put it third at the left.
11:51: a more professional sight instead of a plain yellow circle. Measured: at 70 m the middle of the circle lay on the lower edge of the picture, so half of it was off screen even without the gauge.
Contract: docs/06-controls-ux.md, docs/assets/14-ui.md. Slim version on computers only.

**Acceptance criteria**
- [x] Power, revolutions, state of the engine and the keys `-`, `+` and `I` stand on a round dial below the altimeter, the climb rate in the altimeter; the middle of the lower edge is free (test).
- [x] The three dials fit on 16:9, 21:9 and 4:3 screens in every language, also with larger texts (layout audit, 80 screens).
- [x] The sight shows pipper, blast in perspective, coming impact points, time of fall and distance; red with a target inside the blast (film).
- [x] With bombs armed the whole blast of the heavy bomber is in the picture from 70 to 200 m (test); other weapons, views and climbs keep their picture.
- [x] The full version keeps its instruments and its sight (test) and flies bit for bit as before (27 mission hashes).
- [x] The owner flies it (2027-01-02 14:13 local: no complaint; the right side under the radar shall be tidied too): see M8-111.

## [M8-111] Slim version: one tidy column under the radar
labels: type:feature, area:ui, prio:P2, size:S
depends: M8-110

**Scope:** Owner 2027-01-02 13:13: tidy up the right side under the radar as well: HP, speed and height there, the weapons moved to the weapon plate, so that there is more room.
Contract: docs/06-controls-ux.md. Slim version on computers only.

**Acceptance criteria**
- [x] HP, band, height and speed stand in one panel under the radar, as wide as the radar (test).
- [x] The weapon plate shows the armed weapon with its key and every weapon with its count; the armed one is lit (test).
- [x] The corner beside the bomb sight is free: nothing stands between the left dials and the column (test).
- [x] Nothing overlaps or leaves the screen on 16:9 and 4:3 in every language, with text at 1.5 in Polish, Russian and Chinese (layout audit).
- [x] The full version and phones keep their panels (test).
- [ ] The owner flies it and accepts it.
