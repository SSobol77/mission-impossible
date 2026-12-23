# App Store Connect — App Privacy answers (v1.0)

Source of truth for App Store Connect → *App Privacy*. Facts: [README.md](README.md).

## Data collection

**Do you or your third-party partners collect data from this app?** → **No, we do not collect
data from this app.** The product page then shows the label **"Data Not Collected"**.

Why this is correct under Apple's definitions: "collect" means transmitting data off the device
in a way that lets the developer or a partner access it beyond the time needed to serve the
request. Sky Clans sends nothing to the developer or a partner: no server, no SDKs, no accounts. A
multiplayer duel exchanges game state directly with the other player's device on the local network
([docs/12](../12-multiplayer.md) §6). Saves, settings and the technical log stay in the app container.

Not counted as the app's collection:

- crash reports and usage data that users choose to share with app developers through iOS
  settings (collected by Apple, shown in App Store Connect / Xcode Organizer);
- the clipboard text from *Copy diagnostic info*, which the player pastes wherever they choose.

## Tracking

**Does this app track users?** → **No.** No App Tracking Transparency prompt is needed, and the
build contains no `NSUserTrackingUsageDescription`.

## Privacy manifest (`PrivacyInfo.xcprivacy`)

Godot's iOS exporter writes `PrivacyInfo.xcprivacy` from the preset's `privacy/*` options:
`privacy/tracking_enabled=false`, no tracking domains, no collected data types. The engine's own
required-reason API entries come from the export template. Open the exported Xcode project before
each submission (M8-08) and check the manifest: App Store Connect rejects uploads whose
required-reason API use is not declared.

## Other answers

| Item | Answer |
|------|--------|
| Privacy Policy URL | Sky Clans page on glaeron.com with [privacy-policy.md](privacy-policy.md), not the company policy ([publisher.md](publisher.md) G1). |
| Seller / support | Glaeron LLC, Support URL <https://glaeron.com>, contact@glaeron.com ([publisher.md](publisher.md)). |
| License Agreement | Custom: [terms-of-use.md](terms-of-use.md) (keeps the GPL rights; Apple's standard EULA alone would add restrictions). |
| User Privacy Choices URL | Not needed (no data collected). |
| Sign in with Apple / account deletion | Not applicable (no accounts). |
| Local Network prompt | `NSLocalNetworkUsageDescription`, English in the iOS preset, translated in `packaging/ios/<language>.lproj/` (added to the app by `addons/ios_info_strings`). Shown on the first use of Multiplayer. |
| Notes for App Review | Multiplayer needs two devices on the same Wi-Fi network; the campaign needs none. |
| Export compliance (encryption) | No encryption beyond what iOS provides; the multiplayer link is not encrypted. The iOS preset adds `ITSAppUsesNonExemptEncryption = false` to Info.plist (`application/additional_plist_content`), so TestFlight uploads skip the compliance question. |
