# Skies of Clans | Android advertising plan

Status — design only. The current application requests no ads. D-2 stays in effect for the
existing build. The proposed Google Play variant is separate from Linux and the premium edition.

## Placement inventory

| ID | Screen and moment | Proposed layout | Suppression |
| --- | --- | --- | --- |
| menu_banner | Android main menu with Actions visible | Anchored adaptive banner in a dedicated bottom strip inside the safe area. Centre it below both the logo and Actions. Provide a non-interactive separator above it. | Hide before leaving Actions, including Help, Credits and Dogfight setup. Omit if the remaining area cannot fit the menu. |
| mission_break | After a completed campaign mission, before presenting results | Optional preloaded interstitial at a clearly signalled break, after saving progress. Resume to the results page on close or failure. | Skip the tutorial, first session, retries, failures, practice, restarts and app resume. Never interrupt an input or show a delayed ad. |

Start with the banner only. Evaluate the second placement separately. Proposed frequency limit
for the second phase is one opportunity per three completed missions with at least ten minutes
between displays. These are product choices. Leave gameplay, radar, touch targets, pause, briefing,
hangar and results buttons free of ads. Never gate progress, unlocks or retries on an ad.

## Layout contract

1. Keep the SDK and all ad identifiers out of ad-free exports. In the proposed Android variant,
   establish eligibility and privacy settings before requesting any ad.
2. On entering the menu, measure safe width in dp and obtain adaptive height before exposing
   buttons. Convert the reserved height to viewport units. Apply the inset to the menu layout
   only. Never change the global viewport, TouchLayout, MissionHud or camera scale.
3. Reserve the strip before interaction. Never move a button under a finger as an ad loads.
   If a request fails, retain stable geometry until the next screen transition. Discard stale
   callbacks after navigation. Recompute on rotation or safe area change.
4. Save the mission result once. If no interstitial is ready at the break, open results immediately.
   Resume music and restore focus after dismissal. A failed request must never block input.

## Release checks

- Confirm the audience, store disclosures, privacy policy, regional consent and applicable
  child-directed settings. Use UMP to refresh consent status and check eligibility before
  requesting ads. Offer privacy options where required.
- Use Google test units for development. Check offline, no fill, denied consent, backgrounding,
  rotation, cutouts, rapid navigation and repeated callbacks on the Android Studio emulator, then
  once on a physical Android device before release.
- Verify zero overlap with every button and no ads during flight on 16:9, wide phones and tablets.
  Confirm the ad-free builds contain no advertising dependency. Review the SDK distribution
  terms against the project licence before shipping.

## Google references

- [Android adaptive banners and test units](https://developers.google.com/admob/android/banner)
- [Avoid accidental interactions](https://support.google.com/admob/answer/6275345?hl=en)
- [Interstitial breaks](https://support.google.com/admob/answer/6201350?hl=en)
- [Android privacy and UMP](https://developers.google.com/admob/android/privacy)
