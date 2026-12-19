# Store compliance documents (M8-04)

These files are the source for what the stores ask about privacy and age rating. Copy the answers
into Google Play Console and App Store Connect when the owner creates the store entries (M8-08);
the consoles themselves are owner actions.

| File | Used for |
|------|----------|
| [privacy-policy.md](privacy-policy.md) | Public privacy policy (English and Polish). Publish it at a stable URL, e.g. GitHub Pages or the repository file view, and enter that URL in both consoles. |
| [play-data-safety.md](play-data-safety.md) | Google Play Console → App content → Data safety, plus the other App content declarations (ads, target audience, government app, financial features, health). |
| [app-store-privacy.md](app-store-privacy.md) | App Store Connect → App Privacy ("Data Not Collected") and the privacy manifest note. |
| [age-rating.md](age-rating.md) | IARC questionnaire (Google Play, also used by most other storefronts) and the App Store age rating questionnaire. |

**Scope.** The answers describe the v1.0 builds: Android AAB, iOS IPA, Linux Flatpak and tar.gz. They
hold only while all of the following stay true; `tests/tools/test_store_privacy.py` checks the first
three on every CI run:

1. No Android permission is requested by the release preset (`export_presets.cfg`).
2. No networking class is used in game code (`HTTPRequest`, `HTTPClient`, `StreamPeerTCP`,
   `PacketPeerUDP`, `WebSocketPeer`, `ENetConnection`, `MultiplayerPeer` ...).
3. The diagnostic log path in the policy matches `Diagnostics.LOG_PATH` (ADR-011).
4. No third-party SDK (ads, analytics, crash reporting, sign-in) is linked.

The AdMob variant planned in [docs/11-android-admob.md](../11-android-admob.md) breaks rule 4:
before such a build ships, the privacy policy, the Play Data safety form (device or other IDs,
app interactions, diagnostics, shared with Google for advertising) and the target-audience answers
must be redone.
