# webrtc-native 1.2.2-stable

Prebuilt GDExtension that gives Godot's `WebRTCPeerConnection` an implementation (internet duels,
`docs/12-multiplayer.md` §2.2). Binaries of the official release, unchanged except for the two Android ones (below):

- Archive: <https://github.com/godotengine/webrtc-native/releases/download/1.2.2-stable/godot-extension-webrtc_native.zip>
- SHA-256: `98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5`
- Source, including the submodules below: <https://github.com/godotengine/webrtc-native/tree/1.2.2-stable>

Only the release libraries of the platforms the game ships on are kept. `webrtc_native.gdextension` is
ours: it lists these files and uses them for debug builds too.

**Change to the Android libraries:** `tools/patch_webrtc_entropy.py` makes Mbed TLS read `/dev/urandom` instead of
`/dev/random`, by changing the initial value of its pointer `mbedtls_platform_dev_random` (one relocation addend).
Building Mbed TLS with `MBEDTLS_PLATFORM_DEV_RANDOM="/dev/urandom"` has the same effect. On kernels before 5.6
`/dev/random` blocked for minutes and froze the game while it made the DTLS certificate (Android 10 phone, kernel
4.14, 2026-12-23). `--check` proves that the files are otherwise the official ones.

| Part | License used here | Text |
|------|-------------------|------|
| webrtc-native (Godot Engine contributors) | MIT | `LICENSE.webrtc-native` |
| libdatachannel (Paul-Louis Ageneau) | MPL-2.0 | `LICENSE.libdatachannel` |
| libjuice (Paul-Louis Ageneau) | MPL-2.0 | `LICENSE.libjuice` |
| Mbed TLS (The Mbed TLS Contributors) | Apache-2.0 (its authors offer Apache-2.0 or GPL-2.0-or-later; the game uses it under Apache-2.0) | `LICENSE.mbedtls` |
| libsrtp (Cisco Systems) | BSD-3-Clause | `LICENSE.libsrtp` |
| usrsctp (Randall Stewart, Michael Tuexen and others) | BSD-3-Clause | `LICENSE.usrsctp` |
| plog (Sergey Podobry) | MIT | `LICENSE.plog` |

All of them can be shipped with the proprietary game. MPL-2.0 asks that players can get the source of libdatachannel
and libjuice: the unmodified source is at the link above. To update: download the new archive, check its
hash, replace the files in `lib/` and the licence texts, set the new hashes in `tools/patch_webrtc_entropy.py` and
run it, and change this file and `ASSETS_LICENSES.md`.
