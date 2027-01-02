# 06 — Controls, HUD and UX

## 1. Input mapping

| Intent | Touch (default) | Gamepad | Keyboard + mouse (Linux) |
|--------|-----------------|---------|--------------------------|
| Steer (turn) | Flight stick in the bottom-left radar, sideways | Left stick X | A / D or Left / Right arrow |
| Throttle | Lever on the right edge: + fast, middle cruise, − slow; stays where it is set (M8-11) | Left stick Y | W / S |
| Fire primary | Right big button (hold) | RT / R2 | Space / left button |
| Fire secondary | Right small button | RB / R1 | F / right button |
| Climb (stick back) / dive (stick forward), hold (M8-10) | Flight stick: down (back) climbs, up (forward) dives (M8-11) | Right stick back / forward, or D-pad up / down | Down arrow / Up arrow |
| Flight assistant on / off (M8-78) | Switch in the pause menu; on by default | LB / L1; off by default | E; off by default |
| Next target (M8-79) | — (chosen by the nose) | Left stick click | Tab or mouse side button |
| Rudder (M8-78) | — | — | Z / X |
| Special ability | Right ring button | A / Cross | R |
| Pause | Top-left button | Start | Esc |
| Flight camera: behind the aircraft / from above (M8-22) / above the cockpit (slim version on computers, M8-90) | VIEW button under pause | Right stick click | V |
| Wingman: attack my target / cover me / engage ground (M4-06) | Wingman button above SPECIAL: tap, then pick from the column beside the buttons (M8-11) | D-pad left / Y / D-pad right | 1 / 2 / 3 |

- **Real flight (M8-78, owner decision 2026-12-28):** there are no scripted figures and no double taps. Without the assistant the
  stick is a stick: sideways = ailerons (the aircraft rolls while it is held and stays banked), back = elevator. A turn is a bank and
  a pull; loops, rolls and all other figures are flown by the pilot. A dive gains speed, climbing and hard pulling cost it, and
  below the slowest speed the aircraft stalls (banner "STALL").
- **Flight assistant** (`controls/flight_assist` = `auto` / `on` / `manual`): the stick asks for a turn or a climb, the assistant banks,
  pulls, levels the wings and holds the height and speed. `auto` = on with touch controls, off with keys, joystick and gamepad on a
  computer. Steering with the mouse always uses it, because the pointer says where to fly. The switch at the lower right of the
  computer screen shows the state. Switched off, it takes the controls only for the moment of a turn back at the edge of the area or,
  with the automatic pull-up, of a dive into the ground; the switch then shows "TAKES OVER" (M8-80). The training is flown with it, except the loop and the roll.
- **No helpers in the slim version on computers for now (M8-85, docs/17 §4):** the pilot has the controls alone.
- **Autopilot in the slim version on computers (M8-89, docs/17 §4.1):** `E`, LB, button 4 of a flight stick or a click on the switch at the lower right, which says AUTOPILOT there instead of
  ASSISTANT. It takes over the present course, height and speed and holds them; the lit switch shows course and height. The first movement of stick, pedals, mouse or engine
  lever gives the aircraft back, with the engine at the power it had. A sound marks both moments. Weapons, targets and the camera work all the time.
- **Engine in the slim version on computers (M8-86, docs/17 §3):** `+` / `-` = power 0 to 100 %, `I` = engine off and on (button 11 of a flight stick). The `EngineDial` shows power,
  state of the engine and revolutions. Trim wheel on PageUp = nose down / PageDown = nose up. The end of the way of any device pulls 62 % of the elevator, with Z or X (rudder) all of it: that stalls the wing.
- **Three levels in the slim version on computers (M8-83, docs/17 §4):** E and the pause menu go through Arcade (the assistant), Assisted
  (automatic trim and feet, the wing can stall) and Simulation (trim wheel on PageUp = nose down / PageDown = nose up, own rudder).
  Keys pull to the edge of the stall; pull and rudder together stall the wing and start a spin. The aircraft shakes and the wind
  roars before a stall. A spin ends with released stick and rudder against it. The twist of a flight stick is the rudder.
  Every level has the real scale (M8-86, docs/17 §8): turns of about 13 deg/s, the lever is engine power, and the aircraft stalls when it gets slow.
  In all three levels flight sticks and gamepads use the curves of `content/input/` instead of the settings below.
- **Smooth stick (M8-72, `StickSmoother`):** turn and climb of a pilot follow the key, stick, finger or mouse like a critically damped
  spring: soft start, no overshoot, 65 % of the time on the way back. A held key reaches 90 % of the turn after about 0.6 s, a tap of a
  tenth of a second stays below a third. Settings → Controls → "Smoothness of the controls" (`controls/stick_smoothing`, 0 = direct, 1 =
  softest, default 0.6). AI pilots, replays and the wire format of duels are unchanged.
- Optional **tilt steering** (gyroscope) replaces stick X; off by default (decision D-4).
- **Automatic pull-up** (setting `controls/ground_assist`, M8-36): off by default, the pilot can fly into the ground, hills and buildings.
  On, the aircraft keeps clear by itself. The warning "PULL UP" (banner and sound) comes about 2 s before an impact.
- **Auto-fire assist** (setting): primary fires automatically when a target is inside the aim cone. Default ON on touch, OFF on gamepad/keyboard.
- All on-screen controls: size scale 80–130 %, opacity 30–100 % (default 100 %, M8-19), left-handed mirror layout.
- Dead zones and curves configurable per device class; stored in `Settings`
  (`controls/stick_dead_zone` for touch, `controls/gamepad_dead_zone` 0.15 and
  `controls/gamepad_response_exponent` 1.5 for gamepads: radial dead zone, then power curve).
- Touch: `TouchLayout` (geometry in dp from screen DPI, safe area, `touch_scale`, `left_handed`;
  every button target ≥ 48 dp), `TouchState` (multi-touch, one control per finger, joystick anchored
  inside the radar ring), `TouchInputSource` (stick dead zone `controls/stick_dead_zone`,
  a further 30 % dead zone for climb and dive so that a level turn holds the height) and the UI
  node `TouchControls`. The lever has three notches because `FlightModel` accelerates, returns to cruise or brakes; it
  keeps its notch over a pause and goes back to cruise when a gamepad takes over. Left-handed mirrors the combined
  cluster, buttons and lever, pause included. On desktop run the game with `-- --touch` to try the touch
  layout with the mouse (phone-sized preview).
- Keyboard/gamepad bindings are installed from code by `src/input/input_actions.gd` (physical
  keys, so WASD and E stay in place on AZERTY/QWERTZ; gamepad events on all devices, so hot-plugged
  pads work). Existing actions are never overwritten, so user rebinding (M5) wins.
- Gamepad on mobile (M6-09): with the touch controls on, the aircraft is flown by
  `HybridInputSource`, which polls `DeviceInputSource` while a gamepad (or keyboard) is the active
  device (`InputDevice.active`, last meaningful event; stick drift below 0.5 is ignored) and
  `TouchInputSource` otherwise. On each switch the inactive source is reset. `TouchControls` hide
  and release every finger while the gamepad is active; the next touch shows them again. The radar
  stays in the HUD. Verified headless by tests; the controller check on the emulator (host
  controller forwarded to the AVD, docs/09 §6) belongs to the emulator verification pass.

- **Animation (M8-19, `ControlMotion`):** presentation only, the game reads the unsmoothed `TouchState`. The knob follows
  the finger and springs back past the middle; the lever glides between its notches; a pressed button sinks in and sends
  one ring of light; the dashes of FIRE turn while the guns fire. Resting controls are not drawn again.
- **Hints (M8-19, `ControlHint`):** in the tutorial the control that the current step asks for shows it: an arrow with
  waves out of the stick, rings around a button, light at an end of the lever. "Reduce flashes" keeps them still.
- **Computer (M8-40, replaces the instruments of M8-19):** without touch mode (`TouchControls.touch_mode_requested()`) no
  `TouchControls` exist in any mode or view. Missions, test flight, dogfight and duels show the instruments of `PilotHud` (below).

- **View (M8-21, M8-22, `FlightView`):** `controls/flight_view` = `behind` (default) or `above` (Settings → Controls → Flight
  camera), for missions, training flights and duels on every device. The VIEW button under pause, V or a click of the right
  stick switches it in flight and stores the choice; fingers on the other controls keep their hold. With touch controls
  the camera behind the aircraft is lower and further back, so that the aircraft stands above the status panel. The view
  changes the picture only: flight, aiming and replays are the same.
- **Keys that hang (M8-106):** a screenshot or a window of the desktop takes the keyboard for a moment and the release of a key never arrives. The slim version on computers
  then counts every key as released (`HeldKeys`); a key that is still down comes back with its repeat. Of two opposite keys the later one counts.
- **View above the cockpit (M8-90):** the slim version on computers has a third view, `pilot`; the key goes behind → above → cockpit.
- **Cameras after the owner's pictures (M8-91):** the slim version on computers; phones and the full version keep theirs.
  - *Behind:* the camera stands 1.8 spans of the drawn model away, 11.5° above it, and looks 1.5° below the flight path. Every aircraft fills a third of
    the width and hangs at 0.69 of the height, the gunsight is near the middle. The horizon stays level and the bank shows on the aircraft.
    Radio messages stand at the top.
  - *Climb and dive (M8-106, M8-107):* from a slope of 2° to one of 20° the camera sinks to 4.5° above the path and looks 12° up: the aircraft goes from 0.69 to 0.82 of the
    height and the sky above it fills the picture. In a dive it rises to 12.5° and looks 14° down: the aircraft goes to 0.47 and the land below it shows. Time constant 0.3 s. On the back
    (top of a loop) the usual picture stays. Aiming (zoom) and looking aside take it back.
  - *Bombs (M8-110):* while bombs are armed and may be released, the picture looks down until the whole blast of a bomb released now lies in it: up to 30° more, the camera rises by
    0.4 of that, time constant 0.45 s. In a slow heavy bomber at 70 m the aircraft goes from 0.69 to 0.59 of the height, at 200 m to 0.4. A climb, aiming, looking aside and the other views keep their picture. The
    gunsight and its label are hidden when they would stand over the compass or a radio message. "Drop the bomb now", "bomb away", hit and miss stand beside the pipper.
  - *Zoom:* held Shift, left trigger or button 12 of a flight stick narrows the picture from 50° to 18° (cockpit 60° to 22°).
  - *Look around:* held numpad 4 / 6 / 2 / 8 (left, right, back, up; 1 and 3 back over a shoulder) or Ctrl + mouse turns the view about the aircraft,
    or the pilot's head in the cockpit. Released, it returns. Mouse steering stands in the middle meanwhile. The view from above does not turn.
  - Place: `AirframeDef.pilot_view`, a point in the space of the model at least 0.3 m above the skin; 0 to 10 degrees below the nose line are
    free and some of the canopy or nose is in the picture. `test_pilot_view.gd` checks this for all 30 aircraft.
  - The camera is one piece with the airframe, without lag and without levelling: the horizon banks and turns over with the aircraft. The picture
    is 10 degrees wider; stall buffet, hits and engine surges shake it at 8 % of the way of the far views,
    and the own muzzle flash has 20 % of its size, so that it does not hide the target.
  - A lost aircraft is seen from behind until the next one flies. The full version and phones read `pilot` as `behind`.
- **Flight stick and mouse on computers (M8-24):** both are switched on by default and have a switch in Settings → Controls;
  a device that is switched off neither flies nor fires (pause on a joystick always works).

  | Intent | Flight stick (`InputActions.STICK`) | Mouse (`InputActions.MOUSE`) |
  |---|---|---|
  | Turn, climb / dive | Stick; pulled back = climb | Pointer sideways / above and below the middle; "invert" swaps up and down |
  | Speed | Throttle lever (axis 4, 3 or off in Settings), or hat up / down | Wheel: engine lever, a fifth of the way per click |
  | Fire primary / secondary | Button 1 (trigger) / 2 | Left / right button |
  | Special / view | Button 3 / 5 | Middle / forward button |
  | Flight assistant (M8-78) / next target (M8-79) | Button 4 / 10 | key E / back button |
  | Weapon switch (M8-41) | Button 9 | — (key Q) |
  | Wingman attack / cover / ground | Hat left / button 6 / hat right | keys 1 / 2 / 3 |
  | Pause / hangar | Button 7 / 8 | Esc / H |

  - **Weapon switch (M8-41):** Q, X on a gamepad or button 9 arms the next weapon the aircraft carries (guns, bombs / missiles /
    decoy or flares) and "fire primary" then fires it (`DeviceInputSource.arm`). A trigger held during the change fires nothing
    until it is released. Fire secondary and special keep their weapons. The mapping happens before the intent
    is recorded or sent, so replays and duels are not affected.
  - **Camera key (M8-64):** C (A on a gamepad, button 3) held over a place takes the photograph and nothing else, so the camera is not
    in the weapon switch. While photographs are missing, a plate above the switches names the key, lights up in reach and a line says
    "hold C". Aircraft without the scout's camera show "automatic".
  - **Engine lever (M8-64, `ThrustLever`):** + and - (also on the number pad) and the wheel move it: a tap or click = 20 % of the way
    from cruise to an end, held = on and on. It stays where it is left; the keys stand at the ends of `ThrustGauge`. W and S are free.
    A spring-loaded stick or hat that asks for another speed takes over and returns to cruise.
  - `JoystickLayout` takes a device for a flight stick by its name, or when the engine has no gamepad mapping for it; the
    setting "Device type" overrides that. Every other device keeps the gamepad layout. With a flight stick
    connected each device has bindings of its own, so a stick and a gamepad work side by side.
  - `MouseStick` lets the aircraft turn and climb towards the pointer, harder the further it is from the middle (dead zone 5 %
    sideways, 12 % up and down). It does nothing until the mouse is moved, and keys, joystick or gamepad take over at once.
  - **Slim version on computers (M8-109, docs/17 §5):** the mouse is a stick with a spring. Its movement pushes the stick from any place, and the stick returns to the middle when the hand rests, so a mouse
    that lies still never turns the aircraft. The ring shows the stick. The switch is in Settings → Controls and in the settings of the pause menu.
  - `FlightPointer` draws a ring at the pointer and keeps it inside the window during flight only; in pause, results
    and every menu the normal pointer is free.
  - Not tried on real joysticks yet: axis and button numbers follow the common order of Linux joystick drivers.
- **SPECIAL (M8-22)** is a small button that shows what it does in the aircraft flown: PHOTO (hold it over a recon target) in a
  scout, FLARES against missiles in fighters and bombers, dimmed when none are left.

## 2. HUD (landscape, safe-area aware)

```
┌──────────────────────────────────────────────────────────────┐
│ (II) ⚑ ▸ Destroy fuel tanks 2/4               ⏱ 04:12  ★★☆ │
│      ★ ▸ Shoot down the fighter                        [ + ] │
│              Golden tutorial prompt                    (THR) │
│    ___            (gunsight)                    (SP)   [ − ] │
│   /   \                                                      │
│  ( ⊙▲  )      HP 100 % ▮▮▮▮▮▮▮▮▮▮               (2ND) (FIRE) │
│   \___/       ▯ Band: MID 120 m  ∞  4  3                     │
└──────────────────────────────────────────────────────────────┘
```

- The layout follows the owner's picture (M8-19) and is the same on phones and tablets. Low or narrow screens
  shrink all controls together (`TouchLayout.scale`, at least 60 %); `HudStatusPanel` fits between stick and buttons.
- **Instruments of a computer (M8-21, M8-40, `PilotHud`, after `ui_neu_training_design.webp`):** in every view, instead of the
  flight controls. From above the arrows at the edges stay beside the compass. Top edge: objectives and clock on glass panels, between them the compass (`CompassBand`, 120° wide) with the
  directions of enemies and objectives and the distance to an objective. Left (M8-41): `HorizonDial` (artificial
  horizon: pitch and roll) and below it `AltimeterDial` (one turn = 1000 m). Lower edge, middle: `ThrustGauge` (airspeed that the throttle
  asks for as a share of the top speed, climb rate in m/s). In the slim version (M8-110, asked for by the owner) a third dial at the left takes its place, `EngineDial`
  (power 0 to 100 %, revolutions, state of the engine with its key, `-` and `+` at the ends of the scale); the climb rate stands in the altimeter, and the middle of the lower edge is free. Everything else of the aircraft stands in one column under
  the radar there (M8-111): `PilotStatus` with HP, band, height and speed, then the plate of the weapons with the armed one, its key and every count, the camera plate while photographs are missing,
  and autopilot beside view. The radar moves up a little when the column needs its place. Full version, lower right: `PilotSwitches`, the switch for the view (behind / above / cockpit) and the one for
  the weapon with its ammunition; on 4:3 screens they stand above the status panel. A click works while the pointer is free
  (mouse flight off), the keys always. Right: `MapScope`, the radar with north up, a photograph of the terrain
  (`MapPhoto`, one picture per flight, none headless) and the camera's field of view. Middle: gunsight with a pitch ladder and
  `SightLabel` (weapon state, target or nearest objective with its distance). Below: radio with the voice channel's level, and `PilotStatus`
  (health, band, height, speed in km/h, ammunition). Every value comes from the game. Beside touch controls only the compass and the
  ladder are added; a compass narrower than 300 units is hidden and the edge arrows return.
- The radar lies inside the stick, 4 dp from the side and the bottom edge; pause and view stand 10 dp from the side edge. The inner ring (57 % of
  the radius) takes the stick; touches outside it are not consumed.
- Off-screen target indicators at screen edges, colour-coded (red enemy or target, yellow place to reach or protect, blue ally); they keep clear of texts and controls.
- Places to photograph (M8-64): a blue camera instead of a diamond in the view, on the radar and on the compass, on every device.
  Photographs already taken and targets already destroyed lose their mark (`HudContacts.refresh_points`).
- Units to destroy (M8-38): a tutorial step or a destroy objective marks its units with a red frame (below)
  at their real height, up to four of them, nearest first, with a red arrow at the edge while they are out of view, and a mark at the rim of the radar and on the
  compass at any distance.
- Marks of targets (M8-73, owner's picture, `TargetMarks`): every hostile aircraft, ground site and vehicle of a ground battle within the
  radar range has a corner frame, a coloured tag "Tank 3 · 82 %" (kind, number, remaining strength) and, from the first hit on, a health bar
  (green, yellow below 60 %, red below 30 %). A target keeps number and colour. Red = wanted by the mission, at any distance; the other
  colours only tell neighbours apart; blue stays with the places to photograph. At most 8 marks (5 on phones): mission first, then
  damaged, then nearest. A tag that finds its place taken goes below the frame, or is left out.
- Empty weapons (M8-74): the bomb sight goes with the last bomb, the fire button returns to the guns when the armed weapon has run out,
  and the weapon switch passes empty weapons.
- Second button (M8-38): it carries the name of the weapon (bombs, missiles, decoy) and the number left, is dimmed when empty and
  pulses while a bomb would hit. The bomb sight answers every press: "Bomb away", hit or missed, "No bombs left".
- Gunsight (M8-10, `HudGunsight`): a ring on the flight path, along which the guns fire (M8-12), at a fixed place on the screen because the guns
  reach 650 m and the view about 30 m ahead. The diamond shows the lead direction at the same distance: turn until
  it is inside the ring. Double ring and red = a round fired now hits. ▲ / ▼ with metres = the target is too high
  or too low for the flight path: climb or dive. In a dive a cross marks where the rounds reach the ground (M8-12). Otherwise the number is the distance. An arc around the ring is the
  missile lock, a closed square = locked. The band gauge follows the height and shows it in metres.
- Lock-on warning: audio + red border pulse; never colour-only (shape icon too).
- Respect iOS notch / Android cutouts via `DisplayServer.get_display_safe_area()`.
- The stick, pause and view also use the strip beside a camera hole (M8-26): `SafeArea.cutouts_in()` gives the holes, and
  `TouchLayout` moves the controls to the edge as far as the holes stay clear. iOS names no holes, so the safe area holds there.
- On phones (`UiScreenTheme.is_compact`) the texts of a flight use the `PHONE_*` label variations of `UiFlightTheme`.

Implementation (M3-06, `src/ui/hud/`): `MissionHud` builds the layout in code (final theme and
components: M3-12). Objective tracker (state icon ▸/✓/✗, `(2)` secondary, `★` bonus, `n/goal` or the
time still to hold for SurviveFor; hidden objectives appear when activated), timer (remaining with a
time limit, else elapsed) with stars preview (the stars a success now would give), HP with bar, band,
ammo/missiles/flares, heading-up `RadarView` (1.5 km, 10 Hz; enemy red, ally blue, aircraft round,
ground square, objectives yellow diamonds; it shares the centre of the flight stick, which
supplies its glass and rings), `OffscreenIndicators` (enemy aircraft and active
objective markers: edge arrow + band letter or ◆ + distance quantised to 10 m (from 200 m on 50 m, from 1 km on 0.1 km), objective
diamond on screen), `LockWarning` (red border pulse + triangle + LOCK / SAM LOCK (M4-05) / MISSILE text), radio box
(`SPEAKER: text`, queued, `duration_s`; on touch screens under the mission prompt, above the aircraft and clear of radar and action buttons, on desktop above the status panel) and the end banner. Updates: signals for objectives, radio,
end, HP, band, threats and spawned units; 10 Hz for timer and ammo; per frame only indicator
placement and the lock pulse. Safe area: `MissionHud.safe_margins(window, safe_rect, viewport)` in
fullscreen. Cost: `tools/probe_hud.tscn` (HUD self-timing: `_process` + radar/indicator `_draw`).

## 3. Screen flow

```
Boot → Splash → Main Menu ─┬─ Continue / Campaign Map → Mission Briefing → Hangar (aircraft, loadout) → Mission → Results → Campaign Map
                           ├─ Settings (controls, graphics tier, audio, language, accessibility)
                           └─ Credits
```

**Implementation (M3-07).** Main Menu → `Mission` → Briefing (`src/ui/mission/briefing.tscn`: map
preview from the mission's markers, visible objectives, recommended role) → Mission
(`src/mission/mission_sandbox.tscn`) → Results (shown 2.5 s after the end banner: outcome,
reason, stars, kills, time, credits; `Continue` / `Retry`) → Main Menu.

**Main menu (M5-09).** `Continue` (shown only when the last played slot, `general/last_slot`,
still holds a readable campaign; it has focus then) opens that slot's campaign map. `Campaign`
opens the slot picker: three slots with missions completed, credits and sectors held, or
"Empty — new campaign"; an unreadable slot shows its error and is disabled, so the menu never
overwrites it. Choosing a slot asks for the clan (`SideCard`, M8-35; the clan of a saved campaign has the focus) and
remembers the slot for Continue. `Settings` opens five tabs (Controls,
Graphics, Audio, Language, Accessibility); every control is bound to one `Settings` key and is
saved on change, so all settings survive a restart. A language change applies at once.
Under the tabs, next to Back, **Copy diagnostic info** (M8-06, ADR-011) copies a local diagnostic report
(build, device, renderer, quality tier, language, last log lines) to the clipboard for bug reports; a note
confirms the copy. Nothing is sent anywhere.

**Cinematics (M7-11).** Cinematics show subtitles (speaker name above the line) and title cards in
the active language. Skip: hold for 1 s anywhere on the touch screen, a mouse button, gamepad
A/B/Start or Enter/Space/Esc; the first press shows "Hold to skip" with a progress bar and releasing
early resets it, so a tap never skips. The Android back gesture skips at once. A skipped cinematic
counts as seen and can be replayed from the campaign map ("Cinematics").

**Localisation (M7-08).** Every UI, mission, help, credits and radio text is a translation key. Each
language is one UTF-8 file `i18n/<tag>.json`: `{"locale": "<BCP 47 tag = file name>", "name": "<native
name>", "strings": {"KEY": "text"}}`. Shipped: English (reference and runtime fallback), Polski,
Русский, 简体中文. The main menu shows one globe button with the current language code; it opens
one button per language file (EN, PL, RU, ZH; touch/keyboard/gamepad; Back closes it), Settings → Language shows `Automatic` plus the same list; the choice is stored
in `general/language` and applies to every visible control at once. On first launch (`auto`) the OS
locale picks the language: exact tag, then the same language with a compatible script (`zh_CN`/`zh_SG`
→ 简体中文; `zh_TW`/`zh_HK`/`zh_MO` stay English), else English. Adding a language = adding a JSON file
(no code change; the exports include `i18n/*.json`). CI: `tools/check_i18n.py` rejects invalid JSON,
duplicate keys, a tag that does not match the file name, missing/extra/blank texts and placeholders
(`%s`, `%d`, `%%`, `{name}`) that differ from English; `tools/gen_cjk_font.py --check` checks that the
CJK font covers every character; `validate_content` checks every content key in every file.
Rule L6 (M8-09) of `check_i18n.py` rejects literal player-visible text in `src/ui/**/*.gd` (a string with a
letter passed to `UiKit.button/label/stepper` or assigned to `.text`): use `tr("KEY")`, or
`TranslationServer.translate` in static functions. Exempt: `src/ui/debug/`, `layout_audit.gd`, the title
"Skies of Clans v%s" and the tier code "T%d". Text built in a variable first is not caught: review it by hand.

**Leaving and multiplayer.** `Exit game` is the last main menu button (`MainMenu.exit_game()`); it is
hidden on iOS, where Apple does not allow an app to close itself. `Multiplayer` opens the
duel screens (`src/ui/multiplayer/`, [12-multiplayer.md](12-multiplayer.md) §4): host (side and map, then the code), join, address code, lobby,
result, errors. The code page has its own key grid, so touch, gamepad and keyboard work the same. In a duel Pause
opens a leave question while the match goes on.

**Campaign map (M5-04).** Main Menu → `Campaign` → slot → Campaign Map
(`src/ui/campaign/campaign_map.tscn`): act header, credits, sectors held, the paper map with
the 12 sectors, front line, prerequisite links and one node per mission (lock icon when
locked, star when completed). Focus or tap selects a node; pressing it moves focus to
`Fly mission`, which opens the briefing. Locked missions show which missions to complete
first and Fly stays disabled. Inside a campaign, briefing Back, pause Quit and results
Continue return to the map; Back / Esc / gamepad B / Android back on the map return to the
main menu. Screens wider than 1.6:1 (phones) place the panel beside the map, narrower ones
(4:3 tablets) below it.

**Act-complete screen (M5-08).** The first completion of an act's finale (`CampaignActDef.finale`,
Act I: M05) opens `ActCompletePanel` once over the dimmed map: "Act complete", the act title,
"New aircraft in the hangar" with the aircraft the finale's `RewardDef.unlocks` added (Act I: the
three Blue tier-2 aircraft) and the next act. Continue, Back / Esc / gamepad B / Android back close
it; focus starts on Continue and returns to the selected node.

**Implementation (M4-03).** Briefing `Start` → Hangar (`src/ui/mission/hangar.tscn`): one button per
aircraft the player owns, the mission's recommended ones first and the best of them under a gold star (M8-30; recommended
but locked ones disabled, shown as "locked"; unlock rule in
`AircraftUnlocks`: tier 1 always, higher tiers from the `unlocked_aircraft` param), a lit turntable
preview, six stat bars (speed, turn, armour, guns, ordnance, specials) and one toggle per `LoadoutDef`.
`Launch` passes `aircraft` + `loadout` to the mission scene; `MissionController` applies
`AircraftDef.with_loadout()`; `Back` returns to the briefing. Every screen is fully usable with touch, gamepad and keyboard:

| Action | Touch | Gamepad | Keyboard |
|---|---|---|---|
| Activate focused button | tap | A | Enter / Space |
| Back / cancel | Android back | B | Esc |
| Pause in mission | on-screen pause, Android back | Start | Esc |

**Arrow navigation (M8-23, `MenuNavigator`, `MenuFocus`):** arrow keys, D-pad and stick work on every item of every screen.
The focus goes to the nearest item in that direction; at the edge it goes round to the other side of the same row or
column, and when there is none, to the item before or after. Sliders keep left and right for their value. The focus stays
inside an open window. Screens need no focus chains of their own; the layout probe checks that every item leads
somewhere and that every item can be reached.

The pause menu (Resume, Restart, Settings, Quit with confirmation) freezes `GameClock`; Android
back walks back one level (sub-panel → pause → resume) and never quits the app inside a mission
(`application/config/quit_on_go_back=false`; only the main menu quits). Quitting aborts the
mission through `MissionDirector.abort()`. `tools/probe_mission_flow.tscn` drives the whole flow
with each device in CI.

## 4. Accessibility (MVP minimum)

- Colour-blind safe palette option (Blue/Red → Blue/Orange with shape markers). M7-09: `Accessibility.pick()`
  swaps team colours by role to the Okabe-Ito palette (sky blue, vermillion-orange, yellow) on the radar,
  off-screen indicators, briefing map, campaign map, map markers and ground-battle hulls; the radar adds
  shapes (enemy ground units are triangles instead of squares, enemy aircraft carry a ring). CI
  (`tools/cvd_sim.py --check`) requires ΔE ≥ 20 between enemy, ally and objective colours under simulated
  protanopia, deuteranopia and tritanopia (Machado 2009); review shots in `docs/assets/review/m7-09/`.
- Subtitles for all radio chatter (toggle: Settings → Accessibility → Radio subtitles, default on; M7-07); text scale 100/125/150 %.
  M7-09: the slider (80–150 %) multiplies every font size of the project theme at once; titles and headings
  above 48 px and campaign-map node labels keep their size. Layout pass at 150 %: `TEXT_SCALE=1.5 tools/probe_layout.sh`.
- Reduce camera shake and flashes toggle.
- Hold-to-toggle options for all hold actions. M7-09 (`HoldToggle` in device and touch input): primary fire,
  secondary fire and special latch on one press and release on the next; climb and dive are held like a stick and are not latched. A scout's
  special keeps its meaning (switching on = Mark, the camera records until the next press).
- Difficulty selectable per mission restart.

## 5. Platform UX rules

- Mobile gamepad (M6-09): a Bluetooth gamepad works next to touch (§1).
- Mobile lifecycle (M6-07):
  - Focus loss or the app going to the background (call, app switch, notification shade) opens
    the pause menu. Coming back shows that menu.
  - Audio is muted while in the background.
  - The screen is kept on only while a mission scene is open
    (`display/window/energy_saving/keep_screen_on` is off; `MissionController` turns it on).
  - Settings → Graphics → Battery saver caps the game at 30 fps.
- Mobile: no mandatory accounts, works offline, handles back button on Android (pause / back navigation, never exit mid-mission without confirm).
- Desktop Linux: windowed/fullscreen toggle, resolution scale, vsync, mouse confined to the window only in flight.
- Tablets: HUD scales by physical size (dp), not pixels.


## Main menu

The main menu follows the owner's picture `source_assets/ui/screens/ui_neu_menu_design.jpg` one to one (M8-13):
emblem on the left, on the right the heading "SKIES OF CLANS" with its gold ornament, a gold `Continue` (only with a
saved slot), steel-blue buttons in rows of one, two, three and three, and the version line. `tools/gen_menu_art.py` cuts the background, emblem and
button frames out of that picture without their texts; every text is a live label in the current language.

- The column is centred at 77.6 % of the width (`COLUMN_CENTER_X`), the emblem at `LOGO_CENTER`. At the design's shape
  (2738 x 1408) the positions match the picture.
- Phones: rows keep at least 48 dp (`UiKit.TOUCH_TARGET`), so buttons are relatively taller than in the picture. Below
  `TIGHT_HEIGHT` and `SMALL_HEIGHT` units the gaps and the heading shrink so that the menu fits without scrolling.
- Narrower than `SIDE_BY_SIDE_WIDTH` units the emblem stands above the column. Wide pages (Help, Credits, Settings) move it aside and never
  cover it.
- Fire (M8-46): `MenuFire` (`src/ui/menu_fire.gd`, `menu_fire.gdshader`) draws flames at the lower edge and rising sparks between the background
  and everything else, also behind Multiplayer and the campaign end. It is one full-screen pass without particles: 3, 4 or 5 sheets of
  sparks on low, medium and high quality, no flicker with "reduce flashes". The background picture itself has no sparks.
- `Continue` has the focus when the menu opens; the yellow focus ring appears with the first key or gamepad input.

## Campaign map, briefing and hangar

These three screens follow the owner's pictures `source_assets/ui/screens/ui_neu_{map,briefing,hangar}_design.*` one to
one (M8-14). `tools/gen_screen_art.py` cuts frames, panels, pictograms and backgrounds out of them without texts and
numbers; everything that carries information is live game data in the current language.

- **Campaign map:** the relief picture lies over sectors in the colour of their owner, so a won sector turns blue under
  the same terrain. Front line, links and mission nodes are drawn from `CampaignDef`. A finished mission shows a star.
  Sector names appear where they fit between the nodes. Narrow phones stretch the map in height (down to 1.3 : 1) so
  that the nodes keep 48 dp without overlapping.
- **Briefing:** the map is an aerial picture of the mission's real terrain (`assets/ui/briefing/`, rendered by
  `tools/gen_briefing_art.tscn`; run it again after changing a map, its markers or an airframe). Rulers, compass, route,
  numbered targets, objective areas and the count of targets come from the mission data.
- **Hangar:** the selected aircraft is the game's own 3D model on the painted turntable. Drag or wheel turns and
  zooms it, the three buttons zoom in, zoom out and let it rotate. The lamps on an upgrade button show its level. On
  phones the buttons stand above the model and the turntable lies behind the stat bars. The 3D view covers the whole
  screen and the zoom ends where the aircraft would leave it at any turn (M8-23, `HangarStage.zoom_limit()`).
  On phones (M8-25) the aircraft are a narrow strip of icons (48 dp each, the name stands in the details), the stat bars stand in two columns and Back is a square button beside Launch;
  the aircraft stays between the panels at every zoom and turn (`HangarStage.confined`).
  The aircraft stands on its extended landing gear, nose up with a tail wheel (`AircraftDef.gear_scene`, `parked_pitch_deg`), and throws its
  shadow on the turntable (`ParkedShadow`, M8-48).

## Multiplayer windows and save slots

They follow the owner's pictures `source_assets/ui/screens/ui_neu_{mp_home,mp_host,mp_code,slots}_design.jpg` one to one
(M8-15). `tools/gen_window_art.py` cuts frames, plates, buttons, keys and pictograms out of them; texts, codes and
numbers are live.

- **Window (`MenuWindow`):** riveted frame in the middle of the safe area with title plate, contents and buttons at its
  foot. It has the height of the picture and grows to the height of the screen; longer contents scroll. A long title
  takes a smaller size and moves the wings out to the ends of the plate. Every Multiplayer page uses it.
- **Waiting:** hosting, searching and connecting use the tall window with a second plate and a turning ring. Hosting
  shows the room code (Internet) or the code of every network address of the device (Wi-Fi) on the cyan display.
- **Code entry:** one mark per character, the next one bright; 33 keys of at least 48 dp. The key under the focus is
  golden. A hardware keyboard types directly.
- **Save slots (`SlotCard`):** a saved campaign is a golden card with missions done and in total, credits, sectors and a bar
  of the campaign's progress. An empty slot is a steel card with a plus sign; an unreadable one is dark, shows its
  error in red and cannot be chosen.

## Dogfight setup, campaign report, act report and aircraft swap

They follow `source_assets/ui/screens/ui_neu_{dogfight,finale,swap}_design.*` one to one (M8-20); the act report has no
picture and takes the window of the campaign report. `tools/gen_finale_art.py` cuts the frames and pictograms. Since M8-27 the Dogfight setup has a row for the map, with a small picture
of it in place of the pictogram, and since M9-13 a row for the side (Blue or Red). On low screens the rows scroll between the title and
the buttons, so Start is always in view.

- **Campaign report (`CreditsScreen`):** the epilogue stands still. The small plate shows design and direction for 12 s and
  then every other credit, including the third-party attributions, for 3 s each; after the last one the main menu opens.
- **Aircraft swap (`HangarOverlay`):** a `MenuWindow` over the stopped mission. The pictogram shows the role of the aircraft.

## Pause, results, cinematics, settings, help and credits

They follow the owner's pictures
`source_assets/ui/screens/ui_neu_{pause,pause_settings,results,help,credits,cinematics,settings}_design.jpg` one to one (M8-17).
`tools/gen_dialog_art.py` cuts plates, buttons, switches, tabs and pictograms out of them; texts and numbers are
live and in one language.

- **Window:** `MenuWindow` with the narrower styles `DIALOG` (pause, its settings, quit question, results) and `ARCHIVE`
  (cinematics, with a footer). They are as tall as their contents and scroll when the screen is too low.
- **Results (`ResultsBoard`):** earned stars are golden, the others dark. A lost mission has no laurels; an unsaved
  result shows the reason in red in place of the credits plate.
- **Cinematics:** the film under the focus is golden and shows its play caption.
- **Settings:** every row is framed; sliders show their value, a choice row opens its list anywhere it is touched.
- **Help and Credits (`InfoPage`):** pages beside the emblem. Credits name the author of the third-party aircraft model,
  as its licence (CC BY 4.0) asks.
- **Focus:** windows open with the focus on their first button; the yellow ring appears with the first key or gamepad
  input.
- **Touch controls (`TouchControls`):** the metal art fills the circles and the lever of `TouchLayout`; sizes, opacity and
  touch areas are those of the settings.

Launcher icons come from the logo picture in `source_assets/branding/` through `tools/gen_app_icons.py`, which also
traces `icon.svg` from it.
Help and Credits work with keyboard, gamepad and Android back navigation.
Back restores the previous button focus. The current build has no ad SDK.
See the [Android placement plan](11-android-admob.md) for the proposed opt-in build variant.
