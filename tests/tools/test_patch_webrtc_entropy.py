# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""The Android WebRTC libraries must never wait for /dev/random (M9-09)."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import patch_webrtc_entropy as entropy  # noqa: E402


class PatchWebrtcEntropyTest(unittest.TestCase):
    def libraries(self) -> dict[str, bytes]:
        return {name: (entropy.LIB / name).read_bytes() for name in entropy.OFFICIAL_SHA256}

    def test_shipped_libraries_use_the_non_blocking_device(self) -> None:
        for name, data in self.libraries().items():
            with self.subTest(name):
                self.assertEqual(entropy.device(data), b"/dev/urandom")
                self.assertEqual(entropy.problems(data, entropy.OFFICIAL_SHA256[name]), [])

    def test_official_file_is_reported(self) -> None:
        for name, data in self.libraries().items():
            with self.subTest(name):
                official = entropy.restore(data)
                self.assertEqual(entropy.device(official), b"/dev/random")
                self.assertEqual(len(entropy.problems(official, entropy.OFFICIAL_SHA256[name])), 1)

    def test_patch_changes_one_addend_and_is_idempotent(self) -> None:
        for name, data in self.libraries().items():
            with self.subTest(name):
                official = entropy.restore(data)
                changed = [i for i, pair in enumerate(zip(official, data)) if pair[0] != pair[1]]
                self.assertEqual(len(official), len(data))
                self.assertLess(changed[-1] - changed[0], 8)
                self.assertEqual(entropy.patch(official), data)
                self.assertEqual(entropy.patch(data), data)

    def test_any_other_change_is_reported(self) -> None:
        name, data = next(iter(self.libraries().items()))
        other = data[:-1] + bytes([data[-1] ^ 1])
        self.assertTrue(entropy.problems(other, entropy.OFFICIAL_SHA256[name]))

    def test_lfs_pointer_is_reported(self) -> None:
        self.assertTrue(entropy.problems(b"version https://git-lfs.github.com/spec/v1\n", ""))


if __name__ == "__main__":
    unittest.main()
