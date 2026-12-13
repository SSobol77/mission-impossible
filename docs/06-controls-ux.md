# 06 — Controls, HUD and UX

## 1. Input mapping

| Intent | Touch (default) | Gamepad | Keyboard + mouse (Linux) |
|--------|-----------------|---------|--------------------------|
| Steer (turn) | Left floating virtual stick, X axis | Left stick X | A / D (or mouse X, optional) |
| Throttle | Left stick Y | Left stick Y / triggers | W / S |
| Fire primary | Right big button (hold) | RT / R2 | Space / LMB |
| Fire secondary | Right small button | RB / R1 | F / RMB |
| Altitude up / down | Two buttons stacked right edge (or vertical swipe zone) | D-pad up/down | Q / E |
| Special ability | Right ring button | A / Cross | R |
| Pause | Top-left button | Start | Esc |

- Optional **tilt steering** (gyroscope) replaces stick X; off by default (decision D-4).
- **Auto-fire assist** (setting): primary fires automatically when a target is inside the aim cone. Default ON on touch, OFF on gamepad/keyboard.
- All on-screen controls: size scale 80–130 %, opacity 30–100 %, left-handed mirror layout.
- Dead zones and curves configurable per device class; stored in `Settings`
  (`controls/stick_dead_zone` for touch, `controls/gamepad_dead_zone` 0.15 and
  `controls/gamepad_response_exponent` 1.5 for gamepads: radial dead zone, then power curve).
- Touch: `TouchLayout` (geometry in dp from screen DPI, safe area, `touch_scale`, `left_handed`;
  every target ≥ 48 dp), `TouchState` (multi-touch, one control per finger, floating stick placed
  under the finger), `TouchInputSource` (stick dead zone `controls/stick_dead_zone`, edge-triggered
  altitude) and the UI node `TouchControls`. Left-handed mirrors everything, pause included. On
  desktop run the game with `-- --touch` to try the touch layout with the mouse (phone-sized preview).
- Keyboard/gamepad bindings are installed from code by `src/input/input_actions.gd` (physical
  keys, so WASD/QE stay in place on AZERTY/QWERTZ; gamepad events on all devices, so hot-plugged
  pads work). Existing actions are never overwritten, so user rebinding (M5) wins.

## 2. HUD (landscape, safe-area aware)

```
┌──────────────────────────────────────────────────────────────┐
│ [II]  Objective: Destroy fuel tanks 2/4      ⏱ 04:12  ★★☆   │
│                                                              │
│                   (world, aim cone, lead marker)       ┌───┐ │
│                                                        │RAD│ │
│                                                        └───┘ │
│  ( stick )                     HP ████░░  Band: MID  [▲]    │
│                                Ammo ∞  Msl 3          [▼]   │
│                                              (2nd) (FIRE)    │
└──────────────────────────────────────────────────────────────┘
```

- Off-screen target indicators at screen edges, colour-coded (red enemy, yellow objective, blue ally).
- Lock-on warning: audio + red border pulse; never colour-only (shape icon too).
- Respect iOS notch / Android cutouts via `DisplayServer.get_display_safe_area()`.

## 3. Screen flow

```
Boot → Splash → Main Menu ─┬─ Continue / Campaign Map → Mission Briefing → Hangar (aircraft, loadout) → Mission → Results → Campaign Map
                           ├─ Settings (controls, graphics tier, audio, language, accessibility)
                           └─ Credits
```

## 4. Accessibility (MVP minimum)

- Colour-blind safe palette option (Blue/Red → Blue/Orange with shape markers).
- Subtitles for all radio chatter; text scale 100/125/150 %.
- Reduce camera shake and flashes toggle.
- Hold-to-toggle options for all hold actions.
- Difficulty selectable per mission restart.

## 5. Platform UX rules

- Mobile: pause on focus loss, no mandatory accounts, works offline, handles back button on Android (pause / back navigation, never exit mid-mission without confirm).
- Desktop Linux: windowed/fullscreen toggle, resolution scale, vsync, mouse capture only in mission.
- Tablets: HUD scales by physical size (dp), not pixels.
