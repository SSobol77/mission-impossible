# Google Play Console — App content answers (v1.0)

Source of truth for Play Console → *Policy → App content*. Facts behind each answer are in
[README.md](README.md) (scope rules, checked in CI where possible).

## Data safety

| Question | Answer | Why |
|----------|--------|-----|
| Does your app collect or share any of the required user data types? | **No** | No SDKs; saves, settings and logs never leave the device. A multiplayer duel sends flight controls and game state straight to the other player's device after the player starts it. That is none of the user data types on the form (no name, contact, location, message or identifier; call signs come from a fixed list). |
| Is all of the user data collected by your app encrypted in transit? | _Not asked when the answer above is No._ | — |
| Do you provide a way for users to request that their data is deleted? | _Not asked when the answer above is No._ | Uninstall removes all local data. |

Notes for the reviewer field (if requested):

- **To confirm when the form is filled in:** Play defines collection as sending data off the device and
  exempts transfers that the user starts and expects ([Data safety help](https://support.google.com/googleplay/android-developer/answer/10787469)).
  The "No" above is our reading for LAN duels and for internet play:
  - Internet play sends the IP address of the device to the signalling and STUN servers, which use it only to
    connect the two players. The form has no "IP address" type; Google asks to declare it according to its use,
    for example as location if it is used to find the location. We do not use it that way or as an identifier.
  - The service holds it in memory only. Google counts data as collected even when it is processed "ephemerally":
    it goes into the form but is not shown in the listing. If the reviewer or counsel sees the IP address as a
    declarable type, answer Yes → *Device or other IDs*, collected, processed ephemerally, required for app
    functionality, encrypted in transit.
  - The duel is end-to-end encrypted between the devices (DTLS) and goes to a person the player chose.
- Data that stays on the device and is never sent off it is not "collected" in Play's definition.
- Crash and ANR data in Android vitals is collected by Google Play services, not by the app.
- The *Copy diagnostic info* button only writes to the clipboard on the user's tap; nothing is
  transmitted by the app.

## Other App content declarations

| Declaration | Answer |
|-------------|--------|
| Privacy policy | URL of the Skies of Clans page on glaeron.com with [privacy-policy.md](privacy-policy.md) (required for every app; the company policy does not cover Skies of Clans, [publisher.md](publisher.md) G1). Developer: Glaeron LLC, contact@glaeron.com. |
| Ads | **No, my app does not contain ads.** (Changes with the AdMob variant, see README.) |
| App access | All functionality is available without special access (no login). |
| Content rating | IARC questionnaire, answers in [age-rating.md](age-rating.md). |
| Target audience and content | Age groups **13–15, 16–17, 18+**. Not designed for children; the store listing must not target children. Choosing only 13+ keeps the app out of the Families policy, which the game does not need. |
| News app | No. |
| COVID-19 contact tracing / status | No. |
| Data safety | As above. |
| Government app | No. |
| Financial features | None. |
| Health | None. |
| Advertising ID (Android 13+ `AD_ID` permission) | The app does **not** use the advertising ID; `tests/tools/test_store_privacy.py` pins the permission list. |

## Permissions shown on the store page

`INTERNET` only ("have full network access"), for multiplayer; Android grants it
without a prompt. `export_presets.cfg` requests no other permission and no custom permission;
`tests/tools/test_store_privacy.py` fails if that changes. Raising the target SDK to 37 adds the
`ACCESS_LOCAL_NETWORK` runtime permission (docs/12 §6).
