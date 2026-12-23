# Age rating answers (v1.0)

What the game shows, as the questionnaires ask it:

- Constant air and ground combat is the core loop: machine guns, cannons, rockets, bombs, missiles,
  flak and SAM sites. Targets are aircraft, tanks, trucks, ships, buildings and AA sites.
- Low-poly, stylised 3D world seen from a chase camera far above. No people are shown: no pilots,
  soldiers or civilians on screen, no blood, no gore, no death animations. Destroyed vehicles break
  into wreck chunks and smoke.
- Fictional factions (Blue and Red clans) in a fictional world; radio lines are short mission
  chatter without profanity.
- No in-app purchases, no ads, no gambling or loot boxes, no user-generated content, no chat, no
  location, no web access, no data sharing with third parties.
- Multiplayer: a duel between two players on the same local network, or over the Internet when one gives the
  other a room code. There is no matchmaking with strangers. They see each other's aircraft and
  a call sign from a fixed list; they cannot write, speak or send anything else.

## IARC questionnaire (Google Play Console)

Category: **Game**. Answers to the questions that apply; every other question is **No**.

| Topic | Answer |
|-------|--------|
| Violence | **Yes.** Violence is directed at vehicles and buildings, not at human or animal characters; no blood or gore; the style is not realistic (stylised low-poly). Violence is part of normal gameplay (frequent). |
| Violence against realistic-looking humans | No. |
| Blood / gore / dismemberment | No. |
| Weapons | Fictional military aircraft weapons (guns, bombs, rockets, missiles); no real-world brands. |
| Fear / horror | No. |
| Sexuality / nudity | No. |
| Language (crude humour, profanity) | No. |
| Controlled substances (drugs, alcohol, tobacco) | No. |
| Gambling / simulated gambling | No. |
| Users interact or exchange content | **Yes**, users interact: two-player duel on the local network or by room code. No chat, voice, text or content exchange. Expected extra label: "Users Interact". |
| Shares user location | No. |
| Digital purchases | No. |
| Unrestricted internet access | No. |

Expected result (assigned by IARC, not by us): **PEGI 7 / USK 6 / ESRB E10+ (Fantasy Violence)**
range. Uncertainty: rating bodies may treat aerial war against vehicles as PEGI 12 if the
reviewer reads it as "realistic military combat". If IARC returns PEGI 12 / ESRB T, accept it:
the target audience in Play is already 13+ ([play-data-safety.md](play-data-safety.md)).

## App Store age rating (App Store Connect, 2025 questionnaire)

| Item | Answer |
|------|--------|
| Parental controls / age assurance | No / No |
| Unrestricted web access | No |
| User-generated content, messaging and chat, advertising | No (the duel has none of them) |
| Profanity or crude humour | None |
| Horror or fear themes | None |
| Alcohol, tobacco or drug use or references | None |
| Mature or suggestive themes | **Infrequent** (war between fictional clans) |
| Sexual content or nudity / graphic sexual content | None |
| Medical or treatment information, health or wellness topics | None |
| Cartoon or fantasy violence | **Frequent** (combat is the core gameplay) |
| Realistic violence | None |
| Prolonged graphic or sadistic realistic violence | None |
| Guns or other weapons | **Frequent** (aircraft guns, bombs, missiles) |
| Gambling / simulated gambling / contests / loot boxes | None |

Result under Apple's rating table: **13+** (frequent cartoon or fantasy violence and frequent
weapons both map to 13+). A lower rating would need the game to be judged as "infrequent", which
does not describe a combat game.

## Flathub / AppStream (Linux)

`packaging/flatpak/io.github.ssobol77.SkyClans.metainfo.xml` declares OARS 1.1
`violence-fantasy: moderate` (characters in aggressive conflict easily distinguishable from
reality) and `social-chat: mild` (players interact without chat); all other attributes none.
