#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Point the Android webrtc-native libraries at /dev/urandom instead of /dev/random (M9-09).

Mbed TLS inside webrtc-native 1.2.2 seeds its random generator through the global pointer
`mbedtls_platform_dev_random`, which holds "/dev/random". On Android kernels before 5.6 that device
blocks while the entropy estimate is low, for minutes on a real phone, and the game's main loop waits
for the DTLS certificate made with it. /dev/urandom gives output of the same generator and never blocks;
an app starts long after the kernel has seeded it.

The pointer is filled by one relative relocation. This tool changes the addend of that relocation to the
string "/dev/urandom" that the library already contains (libjuice uses it). Nothing else changes: undoing
the change must give the SHA-256 of the file in the official archive, and `--check` proves that.

The Linux library uses getrandom(), and /dev/random never blocks on iOS, so they stay as released.

Usage:
  patch_webrtc_entropy.py            patch the libraries (no effect on patched ones)
  patch_webrtc_entropy.py --check    verify that they are the official files plus this change
"""

from __future__ import annotations

import argparse
import hashlib
import struct
import sys
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "addons/webrtc_native/lib"
SYMBOL = b"mbedtls_platform_dev_random"
BLOCKING = b"/dev/random"
NON_BLOCKING = b"/dev/urandom"

# File name -> SHA-256 in the official 1.2.2-stable archive.
OFFICIAL_SHA256: dict[str, str] = {
    "libwebrtc_native.android.template_release.arm64.so": (
        "9222e5a95055cf28a3c452b4198d7c4a349d3b992e369030ec6e4fb10da5ad9f"
    ),
    "libwebrtc_native.android.template_release.x86_64.so": (
        "c3a6d831efb0d54055373d351e369bd197bb5336898dd4fd24d4f2aba85d0ef6"
    ),
}

ELF64_LITTLE_ENDIAN = b"\x7fELF\x02\x01"
SHT_RELA = 4
SHT_DYNSYM = 11
# e_machine -> type of the "base + addend" relocation (R_X86_64_RELATIVE, R_AARCH64_RELATIVE).
RELATIVE_TYPE: dict[int, int] = {62: 8, 183: 1027}


class PatchError(Exception):
    """The file is not a library that this tool understands."""


class Section(NamedTuple):
    kind: int
    address: int
    offset: int
    size: int
    link: int


def _sections(data: bytes) -> list[Section]:
    table = struct.unpack_from("<Q", data, 0x28)[0]
    entry_size, count = struct.unpack_from("<HH", data, 0x3A)
    out: list[Section] = []
    for i in range(count):
        fields = struct.unpack_from("<IIQQQQIIQQ", data, table + i * entry_size)
        out.append(Section(fields[1], fields[3], fields[4], fields[5], fields[6]))
    return out


def _c_string(data: bytes, offset: int) -> bytes:
    return data[offset : data.index(b"\0", offset)]


def _symbol_address(data: bytes, sections: list[Section]) -> int:
    for section in sections:
        if section.kind != SHT_DYNSYM:
            continue
        names = sections[section.link].offset
        for at in range(section.offset, section.offset + section.size, 24):
            name, _info, _other, _index, value, _size = struct.unpack_from("<IBBHQQ", data, at)
            if value and _c_string(data, names + name) == SYMBOL:
                return value
    raise PatchError(f"symbol {SYMBOL.decode()} not found")


def _addend_offset(data: bytes) -> int:
    """File offset of the addend that becomes the pointer's value at load time."""
    if data[:6] != ELF64_LITTLE_ENDIAN:
        raise PatchError("not a 64-bit little-endian ELF file (Git LFS pointer?)")
    relative = RELATIVE_TYPE.get(struct.unpack_from("<H", data, 0x12)[0])
    sections = _sections(data)
    target = _symbol_address(data, sections)
    for section in sections:
        if section.kind != SHT_RELA:
            continue
        for at in range(section.offset, section.offset + section.size, 24):
            where, info = struct.unpack_from("<QQ", data, at)
            if where == target and info == relative:
                return at + 16
    raise PatchError("no relative relocation fills the pointer")


def _string_address(data: bytes, text: bytes) -> int:
    needle = b"\0" + text + b"\0"
    offset = data.find(needle) + 1
    if offset == 0 or data.find(needle, offset) != -1:
        raise PatchError(f"expected {text.decode()} exactly once")
    for section in _sections(data):
        if section.address and section.offset <= offset < section.offset + section.size:
            return section.address + offset - section.offset
    raise PatchError(f"{text.decode()} is in no loaded section")


def _with_device(data: bytes, device: bytes) -> bytes:
    out = bytearray(data)
    struct.pack_into("<q", out, _addend_offset(data), _string_address(data, device))
    return bytes(out)


def device(data: bytes) -> bytes:
    """Path that the library reads its entropy from."""
    addend = struct.unpack_from("<q", data, _addend_offset(data))[0]
    for text in (BLOCKING, NON_BLOCKING):
        if addend == _string_address(data, text):
            return text
    raise PatchError("the pointer holds neither device")


def patch(data: bytes) -> bytes:
    return _with_device(data, NON_BLOCKING)


def restore(data: bytes) -> bytes:
    return _with_device(data, BLOCKING)


def problems(data: bytes, official_sha256: str) -> list[str]:
    try:
        found: list[str] = []
        if hashlib.sha256(restore(data)).hexdigest() != official_sha256:
            found.append("differs from the official file in more than the entropy device")
        if device(data) != NON_BLOCKING:
            found.append("reads /dev/random, which blocks on Android kernels before 5.6")
        return found
    except (PatchError, struct.error, ValueError, IndexError) as error:
        return [str(error)]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify only")
    args = parser.parse_args(argv)
    failed = False
    for name, sha256 in OFFICIAL_SHA256.items():
        path = LIB / name
        data = path.read_bytes()
        if not args.check:
            try:
                patched = patch(data)
            except PatchError as error:
                print(f"{name}: {error}", file=sys.stderr)
                return 1
            if hashlib.sha256(restore(patched)).hexdigest() != sha256:
                print(f"{name}: not the official 1.2.2-stable file, left as it is", file=sys.stderr)
                return 1
            if patched != data:
                path.write_bytes(patched)
                data = patched
        for problem in problems(data, sha256):
            print(f"{name}: {problem}", file=sys.stderr)
            failed = True
    if not failed:
        print(f"{len(OFFICIAL_SHA256)} Android libraries read {NON_BLOCKING.decode()}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
