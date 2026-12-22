# Google Play Console — App content answers (v1.0)

Source of truth for Play Console → *Policy → App content*. Facts behind each answer are in
[README.md](README.md) (scope rules, checked in CI where possible).

## Data safety

| Question | Answer | Why |
|----------|--------|-----|
| Does your app collect or share any of the required user data types? | **No** | No network access, no SDKs; saves, settings and logs never leave the device. |
| Is all of the user data collected by your app encrypted in transit? | _Not asked when the answer above is No._ | — |
| Do you provide a way for users to request that their data is deleted? | _Not asked when the answer above is No._ | Uninstall removes all local data. |

Notes for the reviewer field (if requested):

- Data that stays on the device and is never sent off it is not "collected" in Play's definition.
- Crash and ANR data in Android vitals is collected by Google Play services, not by the app.
- The *Copy diagnostic info* button only writes to the clipboard on the user's tap; nothing is
  transmitted by the app.

## Other App content declarations

| Declaration | Answer |
|-------------|--------|
| Privacy policy | URL of the Sky Clans page on glaeron.com with [privacy-policy.md](privacy-policy.md) (required for every app; the company policy does not cover Sky Clans, [publisher.md](publisher.md) G1). Developer: Glaeron LLC, contact@glaeron.com. |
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
| Advertising ID (Android 13+ `AD_ID` permission) | The app does **not** use the advertising ID; the release preset adds no permission. |

## Permissions shown on the store page

None. `export_presets.cfg` preset "Android Release" requests no permission and no custom
permission; `tests/tools/test_store_privacy.py` fails if one is added.
