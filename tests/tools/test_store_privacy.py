# SPDX-License-Identifier: GPL-2.0-only
"""Facts behind the store privacy answers (M8-04, docs/store/README.md): the release builds request
no Android permission, networking classes stay inside src/net/, which no screen uses yet, and the policy names the real log path
and stays bilingual. If one of these tests fails, the store answers are wrong until they are redone."""

import configparser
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
# Classes of src/net/ that open a socket. Until M9-07 updates the store answers, nothing outside
# src/net/ may use them, so the shipped game still never touches the network.
SOCKET_CLASSES = ("EnetTransport", "LanAnnouncer", "LanScanner")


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
    def test_android_presets_request_no_permission(self) -> None:
        parser = _presets()
        sections = _android_option_sections(parser)
        self.assertGreaterEqual(len(sections), 2, "expected the Android and Android Release presets")
        for section in sections:
            for key, value in parser.items(section):
                if key.startswith("permissions/"):
                    if key == "permissions/custom_permissions":
                        self.assertEqual(value, "PackedStringArray()", f"{section} {key}")
                    else:
                        self.assertNotEqual(value, "true", f"{section} requests {key}")

    def _uses_outside_net(self, classes: tuple[str, ...]) -> list[str]:
        pattern = re.compile(r"\b(" + "|".join(classes) + r")\b")
        hits = []
        for folder in CODE_DIRS:
            for path in sorted((ROOT / folder).rglob("*")):
                if path.suffix not in (".gd", ".tscn", ".tres") or path.is_relative_to(NET_DIR):
                    continue
                for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                    if pattern.search(line):
                        hits.append(f"{path.relative_to(ROOT)}:{number}: {line.strip()}")
        return hits

    def test_network_classes_stay_inside_the_net_layer(self) -> None:
        self.assertEqual(self._uses_outside_net(NETWORK_CLASSES), [], "use src/net/ instead")

    def test_no_game_code_opens_a_link_before_the_store_answers_change(self) -> None:
        self.assertEqual(self._uses_outside_net(SOCKET_CLASSES), [], "finish M9-07 first")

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

    def test_terms_keep_the_gpl_rights(self) -> None:
        terms = (STORE / "terms-of-use.md").read_text(encoding="utf-8")
        self.assertIn("GPL-2.0-only", terms)
        self.assertIn("Nothing in these terms limits the rights the GPL", terms)
        # A store-style licence clause would add restrictions the GPL forbids (section 6).
        self.assertNotRegex(terms.lower(), r"non-transferable|may not (copy|modify|reverse engineer|redistribute)")

    def test_ios_preset_declares_no_tracking_and_no_custom_encryption(self) -> None:
        parser = _presets()
        for section in parser.sections():
            if re.fullmatch(r"preset\.\d+", section) and parser.get(section, "platform").strip('"') == "iOS":
                options = section + ".options"
                self.assertEqual(parser.get(options, "privacy/tracking_enabled"), "false")
                self.assertIn("<key>ITSAppUsesNonExemptEncryption</key><false/>",
                              parser.get(options, "application/additional_plist_content"))
                return
        self.fail("no iOS preset")


if __name__ == "__main__":
    unittest.main()
