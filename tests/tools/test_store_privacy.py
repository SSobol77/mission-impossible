# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Facts behind the store privacy answers (M8-04, M9-07, docs/store/README.md): the release builds
request only the Android INTERNET permission, networking classes stay inside src/net/, only the
multiplayer screens open a link, the iOS Local Network prompt exists in every language, and the
policy names the real log path and stays bilingual. If one of these tests fails, the store answers are wrong until they are redone."""

import configparser
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STORE = ROOT / "docs" / "store"
# Godot classes that open network connections (engine 4.8 API). Allowed only in src/net/ (docs/12).
NETWORK_CLASSES = ("HTTPRequest", "HTTPClient", "StreamPeerTCP", "StreamPeerTLS", "TCPServer", "PacketPeerUDP",
                   "UDPServer", "WebSocketPeer", "WebSocketMultiplayerPeer", "ENetConnection",
                   "ENetMultiplayerPeer", "WebRTCPeerConnection", "MultiplayerPeer", "JavaScriptBridge")
CODE_DIRS = ("src", "content")
NET_DIR = ROOT / "src" / "net"
MULTIPLAYER_UI_DIR = ROOT / "src" / "ui" / "multiplayer"
# Classes that reach a server on the internet, and the only files that may use them (M9-09, docs/12 §6).
INTERNET_CLASSES = ("HTTPRequest", "HTTPClient", "StreamPeerTCP", "StreamPeerTLS", "TCPServer", "WebSocketPeer",
                    "WebSocketMultiplayerPeer", "WebRTCPeerConnection", "JavaScriptBridge")
INTERNET_FILES = {"signal_client.gd": "WebSocketPeer", "webrtc_transport.gd": "WebRTCPeerConnection"}
ANDROID_PERMISSIONS = {"permissions/internet"}
# Classes of src/net/ that open a socket. Only the multiplayer screens may use them, so no socket is
# open anywhere else in the game.
SOCKET_CLASSES = ("EnetTransport", "LanAnnouncer", "LanScanner", "SignalClient", "WebRtcTransport")


def _presets() -> configparser.RawConfigParser:
    parser = configparser.RawConfigParser(strict=False)
    parser.optionxform = str  # keep key case
    parser.read(ROOT / "export_presets.cfg", encoding="utf-8")
    return parser


def _android_option_sections(parser: configparser.RawConfigParser) -> list[str]:
    out = []
    for section in parser.sections():
        if re.fullmatch(r"preset\.\d+", section) and parser.get(section, "platform").strip('"') == "Android":
            out.append(section + ".options")
    return out


class StorePrivacyTest(unittest.TestCase):
    def test_android_presets_request_only_the_network_permission(self) -> None:
        parser = _presets()
        sections = _android_option_sections(parser)
        self.assertGreaterEqual(len(sections), 2, "expected the Android and Android Release presets")
        for section in sections:
            granted = {key for key, value in parser.items(section)
                       if key.startswith("permissions/") and value == "true"}
            self.assertEqual(granted, ANDROID_PERMISSIONS, section)
            self.assertEqual(parser.get(section, "permissions/custom_permissions"), "PackedStringArray()", section)

    def _uses_outside(self, classes: tuple[str, ...], *allowed: Path) -> list[str]:
        pattern = re.compile(r"\b(" + "|".join(classes) + r")\b")
        hits = []
        for folder in CODE_DIRS:
            for path in sorted((ROOT / folder).rglob("*")):
                if path.suffix not in (".gd", ".tscn", ".tres") or any(map(path.is_relative_to, allowed)):
                    continue
                for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                    if pattern.search(line):
                        hits.append(f"{path.relative_to(ROOT)}:{number}: {line.strip()}")
        return hits

    def test_network_classes_stay_inside_the_net_layer(self) -> None:
        self.assertEqual(self._uses_outside(NETWORK_CLASSES, NET_DIR), [], "use src/net/ instead")

    def test_only_the_room_code_link_reaches_the_internet(self) -> None:
        allowed = [NET_DIR / name for name in INTERNET_FILES]
        self.assertEqual(self._uses_outside(INTERNET_CLASSES, *allowed), [], "redo the store answers first")
        for name, own_class in INTERNET_FILES.items():
            others = [other for other in INTERNET_CLASSES if other != own_class]
            lines = (NET_DIR / name).read_text(encoding="utf-8").splitlines()
            source = "\n".join(line for line in lines if not line.lstrip().startswith("#"))
            self.assertNotRegex(source, r"\b(" + "|".join(others) + r")\b", name)

    def test_service_address_is_empty_or_encrypted(self) -> None:
        project = (ROOT / "project.godot").read_text(encoding="utf-8")
        self.assertRegex(project, r'(?m)^network/signal_url="(wss://[a-z0-9.-]+)?"$')

    def test_policy_and_game_say_who_sees_the_ip_address(self) -> None:
        policy = (STORE / "privacy-policy.md").read_text(encoding="utf-8")
        self.assertGreaterEqual(policy.count("Cloudflare, Inc."), 2, "both languages")
        for path in (ROOT / "i18n").glob("*.json"):
            notice = json.loads(path.read_text(encoding="utf-8"))["strings"]["MP_HOME_BODY_ONLINE"]
            self.assertIn("Cloudflare", notice, path.name)
            self.assertIn("IP", notice, path.name)

    def test_signalling_service_writes_no_logs(self) -> None:
        config = (ROOT / "server" / "signal" / "wrangler.toml").read_text(encoding="utf-8")
        self.assertRegex(config, r"\[observability\]\nenabled = false")
        for path in (ROOT / "server" / "signal" / "src").glob("*.js"):
            self.assertNotIn("console.", path.read_text(encoding="utf-8"), path.name)

    def test_only_the_multiplayer_screens_open_a_link(self) -> None:
        self.assertEqual(self._uses_outside(SOCKET_CLASSES, NET_DIR, MULTIPLAYER_UI_DIR), [])

    def test_ios_local_network_prompt_exists_in_every_language(self) -> None:
        languages = {path.stem for path in (ROOT / "i18n").glob("*.json")}
        folders = {path.stem: path for path in (ROOT / "packaging" / "ios").glob("*.lproj")}
        # English is the text in Info.plist: the en.lproj of Godot's Xcode template replaces an own one.
        self.assertEqual(set(folders), languages - {"en"})
        texts = {}
        for language, folder in folders.items():
            source = (folder / "InfoPlist.strings").read_text(encoding="utf-8")
            match = re.search(r'^"NSLocalNetworkUsageDescription" = "([^"]+)";$', source, re.MULTILINE)
            self.assertIsNotNone(match, language)
            assert match is not None
            texts[language] = match.group(1)
        presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        english = re.search(r"<key>NSLocalNetworkUsageDescription</key><string>([^<]+)</string>", presets)
        self.assertIsNotNone(english, "no English text in the iOS preset")
        assert english is not None
        texts["en"] = english.group(1)
        self.assertEqual(len(set(texts.values())), len(languages), "untranslated text")
        project = (ROOT / "project.godot").read_text(encoding="utf-8")
        self.assertIn("res://addons/ios_info_strings/plugin.cfg", project)

    def test_store_texts_do_not_deny_network_use(self) -> None:
        denial = re.compile(r"no network|not connect to the internet|without network|nie łączy się z internetem|"
                            r"bez dostępu do sieci|[Pp]lays fully offline|[Tt]he game works offline", re.IGNORECASE)
        paths = [path for path in STORE.rglob("*") if path.suffix in (".md", ".html")]
        paths += (ROOT / "packaging" / "flatpak").glob("*")
        for path in paths:
            # Wrapped lines count as one sentence.
            text = " ".join(path.read_text(encoding="utf-8").split())
            for sentence in re.split(r"(?<=[.!?:]) ", text):
                if "campaign" not in sentence and "Kampania" not in sentence:
                    self.assertNotRegex(sentence, denial, path.name)

    def test_socket_class_list_is_complete(self) -> None:
        pattern = re.compile(r"\b(" + "|".join(NETWORK_CLASSES) + r")\.new\(")
        found = set()
        for path in NET_DIR.glob("*.gd"):
            source = path.read_text(encoding="utf-8")
            if pattern.search(source):
                match = re.search(r"^class_name (\w+)", source, re.MULTILINE)
                assert match is not None, path
                found.add(match.group(1))
        self.assertEqual(found, set(SOCKET_CLASSES))

    def test_policy_names_the_real_log_path(self) -> None:
        source = (ROOT / "src" / "core" / "diagnostics.gd").read_text(encoding="utf-8")
        match = re.search(r'const LOG_PATH: String = "([^"]+)"', source)
        self.assertIsNotNone(match)
        assert match is not None
        policy = (STORE / "privacy-policy.md").read_text(encoding="utf-8")
        self.assertEqual(policy.count(f"`{match.group(1)}`"), 2, "log path in both languages")

    def test_policy_has_english_and_polish_sections_and_a_date(self) -> None:
        policy = (STORE / "privacy-policy.md").read_text(encoding="utf-8")
        self.assertIn("\n## English\n", policy)
        self.assertIn("\n## Polski\n", policy)
        self.assertRegex(policy, r"_Effective date: \d{1,2} \w+ \d{4}\.")

    def test_policy_and_terms_name_the_publisher_and_contact(self) -> None:
        # Publisher decided by the owner on 2026-12-22 (docs/store/publisher.md).
        publisher = (STORE / "publisher.md").read_text(encoding="utf-8")
        for name in ("privacy-policy.md", "terms-of-use.md"):
            text = (STORE / name).read_text(encoding="utf-8")
            for fact in ("Glaeron LLC", "contact@glaeron.com", "Albuquerque, NM 87110"):
                self.assertIn(fact, text, f"{name} lacks {fact}")
                self.assertIn(fact, publisher)
            self.assertIn("## English", text)
            self.assertIn("## Polski", text)

    def test_the_game_is_proprietary(self) -> None:
        # Owner decision of 2026-12-24 (docs/01-game-design.md, D-5).
        terms = (STORE / "terms-of-use.md").read_text(encoding="utf-8")
        self.assertIn("© 2027 Glaeron LLC. All rights reserved.", terms)
        self.assertIn("© 2027 Glaeron LLC. Wszelkie prawa zastrzeżone.", terms)
        self.assertNotIn("GPL", terms)
        notice = (STORE.parent.parent / "LICENSE").read_text(encoding="utf-8")
        self.assertIn("Copyright (c) 2027 Glaeron LLC. All rights reserved.", notice)
        self.assertNotIn("GNU", notice)

    def test_ios_preset_declares_no_tracking_and_leaves_encryption_to_the_owner(self) -> None:
        parser = _presets()
        for section in parser.sections():
            if re.fullmatch(r"preset\.\d+", section) and parser.get(section, "platform").strip('"') == "iOS":
                options = section + ".options"
                self.assertEqual(parser.get(options, "privacy/tracking_enabled"), "false")
                # The WebRTC library brings its own encryption (docs/store/app-store-privacy.md).
                self.assertNotIn("ITSAppUsesNonExemptEncryption",
                                 parser.get(options, "application/additional_plist_content"))
                return
        self.fail("no iOS preset")


if __name__ == "__main__":
    unittest.main()
