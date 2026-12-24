# Publisher and store accounts

Owner decision of 2026-12-22: Skies of Clans is published on Google Play and the App Store by the
owner's US company. The developer accounts are created later, together with the owner; nothing
here is submitted yet.

## Publisher details

| Field | Value | Used in |
|-------|-------|---------|
| Legal entity | Glaeron LLC | Play payments profile and developer account (organisation), Apple Developer Program (organisation), App Store "Seller" |
| Address | 1209 Mountain Road Pl NE, Ste N, Albuquerque, NM 87110, United States | Play organisation address (shown on the store page), Apple enrolment, D-U-N-S |
| Website | <https://glaeron.com> | Play "Website", App Store "Marketing URL" |
| Contact and support email | contact@glaeron.com | Play developer email (public), App Store support contact, privacy policy, terms |
| Support URL | <https://glaeron.com> (until a Skies of Clans page exists) | App Store "Support URL" (required) |
| Privacy policy URL | <https://glaeron.com/skies-of-clans/privacy-policy/> (to upload: `docs/store/web/skies-of-clans/privacy-policy/index.html`) | both consoles, [privacy-policy.md](privacy-policy.md) |
| Terms URL | <https://glaeron.com/skies-of-clans/terms/> (to upload: `docs/store/web/skies-of-clans/terms/index.html`) | App Store licence agreement field (optional), [terms-of-use.md](terms-of-use.md) |
| Application ID | `com.glaeron.skyclans` (Android package, iOS bundle ID; owner 2026-12-22). It stays after the rename to Skies of Clans (owner 2026-12-24): an ID cannot change after the first store upload | export presets, both consoles |
| Copyright year | 2027 (owner 2026-12-22) | game credits, store copyright field |
| Developer name shown in stores | Glaeron LLC | Play developer name, App Store seller |
| Real-device testing | done by the owner personally | `docs/qa/v1.0.0.md`, #85 |

The game code stays GPL-2.0-only and its copyright line stays as in the repository; the publisher
distributes it. The Flatpak/Flathub entry (`io.github.ssobol77.SkyClans`, developer `SSobol77`) is
not a Play or App Store listing and is unchanged.

## Web pages to upload

`python3 tools/gen_store_pages.py` renders [privacy-policy.md](privacy-policy.md) and
[terms-of-use.md](terms-of-use.md) into self-contained HTML (inline CSS, no scripts, fonts or
external requests; light and dark mode; English and Polish sections) in `docs/store/web/skies-of-clans/`.
Upload that folder to the root of glaeron.com so the pages answer at the URLs above, and link them
from the company privacy policy and terms. If the site cannot serve static folders, copy the text
into site pages instead and keep the URLs. CI runs `--check`, so the HTML always matches the
Markdown; edit the Markdown, then regenerate.

## What the stores need from an organisation

- **D-U-N-S number** for Glaeron LLC (requested by the owner on 2026-12-22; D&B can take up to 30 days), registered to the exact legal entity name (no trade names).
  Apple requires it for organisation enrolment (allow up to 5 business days from D&B, then up to
  2 more for Apple). Google takes the D-U-N-S number, organisation name and address from the
  linked Google payments profile.
- **Google Play organisation account:** organisation phone (verification only), website, contact
  name, contact email and phone, and a developer email and phone that are **shown on Google Play**
  together with the legal name, D-U-N-S number and address. Trader status for the EEA and UK.
  The closed-test rule (12 testers for 14 days before production) is documented for personal
  accounts created after 13 November 2023; an organisation account is the intended route.
- **Apple Developer Program organisation enrolment:** legal entity with D-U-N-S, the enrolling
  person must have legal authority to bind Glaeron LLC, and a public website on the company
  domain.

Sources (checked 2026-12-22): [Play Console required information](https://support.google.com/googleplay/android-developer/answer/13628312),
[Play testing requirements for new personal accounts](https://support.google.com/googleplay/android-developer/answer/14151465),
[Apple D-U-N-S](https://developer.apple.com/support/D-U-N-S/).

## Review of the glaeron.com policy and terms (revision of 21 December 2026)

Checked against what Skies of Clans 1.0 actually does ([README.md](README.md) scope rules). The
glaeron.com pages must not be entered as the Skies of Clans privacy policy as they stand.

| # | Finding | Impact | Fix |
|---|---------|--------|-----|
| G1 | Both pages cover only the website and **Pier by Piece** (`com.glaeron.pierbypiece`). Skies of Clans is not named; the policy says other products "may have separate privacy notices". | Google Play rejects a policy that does not cover the app or its developer entity; Apple needs a policy for the app. | Publish [privacy-policy.md](privacy-policy.md) as its own page, e.g. `https://www.glaeron.com/skies-of-clans/privacy-policy`, and link it from the company policy. |
| G2 | The policy describes Google Play purchases, purchase tokens, Play Integrity checks, a verification server and optional in-game diagnostics with 7-day retention. Skies of Clans has no purchases, no server, no integrity checks and only the clipboard *Copy diagnostic info*. | A policy that describes collection contradicts the "No data collected" Data safety form and App Privacy label. | Same as G1: the Skies of Clans page describes the Skies of Clans practices only. |
| G3 | The terms grant a "limited, non-exclusive, non-transferable" personal, non-commercial licence and forbid reproducing or distributing the software. | Skies of Clans is GPL-2.0-only. GPL §6 forbids imposing further restrictions on recipients. The open-source carve-out in the terms helps, but terms that name Skies of Clans in that licence clause would conflict. | Use [terms-of-use.md](terms-of-use.md), which grants the GPL rights and covers the rest (no purchases, as-is, contact). |
| G4 | The terms cover Google Play purchases, restoration and refunds. Skies of Clans has no in-app purchases. | Not wrong, but irrelevant for Skies of Clans. | Skies of Clans terms page as in G3. |
| G5 | The policy says "Our planned game release is in the United States". Skies of Clans is listed in English and Polish and targets the EU too. | EU players are covered by the GDPR for any email they send. | The Skies of Clans policy names Glaeron LLC as controller of support email and states GDPR rights. |
| G6 | Footer of both pages links `github.com/SSobo177`; the owner's account is `SSobol77`. | Wrong link (different account or 404). | Website fix by the owner. |
| G7 | Terms footer: "Copyright © 2027 Glaeron LLC" while the page and site footer say 2026. | Not a typo: the owner decided on 2026-12-22 that copyright notices use 2027, the release year. | Game credits now say © 2027; the website footer (2026) is the owner's to align. |
| G8 | Application IDs: Pier by Piece uses `com.glaeron.*`; Skies of Clans presets used `io.github.ssobol77.skyclans`. A Play package name can never be changed after the first upload. | Resolved. | Owner decision 2026-12-22: Android package and iOS bundle ID are `com.glaeron.skyclans`. The Flatpak ID stays `io.github.ssobol77.SkyClans`. An emulator or phone with the old debug build keeps it installed as a separate app: `adb uninstall io.github.ssobol77.skyclans`. |
| G9 | Copyright: Skies of Clans code is copyrighted by SSobol77, the publisher is Glaeron LLC. App Store distribution of GPL code needs every copyright holder's permission (docs/01 D-5). | Blocks the App Store submission until settled. | Owner and counsel: licence or assignment to Glaeron LLC plus an App Store exception for the owner's own code (owner step 9). |
