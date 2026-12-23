# webrtc-native 1.2.2-stable

Prebuilt GDExtension that gives Godot's `WebRTCPeerConnection` an implementation (internet duels,
`docs/12-multiplayer.md` §2.2). Unchanged binaries of the official release:

- Archive: <https://github.com/godotengine/webrtc-native/releases/download/1.2.2-stable/godot-extension-webrtc_native.zip>
- SHA-256: `98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5`
- Source, including the submodules below: <https://github.com/godotengine/webrtc-native/tree/1.2.2-stable>

Only the release libraries of the platforms the game ships on are kept. `webrtc_native.gdextension` is
ours: it lists these files and uses them for debug builds too.

| Part | License used here | Text |
|------|-------------------|------|
| webrtc-native (Godot Engine contributors) | MIT | `LICENSE.webrtc-native` |
| libdatachannel (Paul-Louis Ageneau) | MPL-2.0 | `LICENSE.libdatachannel` |
| libjuice (Paul-Louis Ageneau) | MPL-2.0 | `LICENSE.libjuice` |
| Mbed TLS (The Mbed TLS Contributors) | GPL-2.0-or-later (offered as Apache-2.0 or GPL-2.0-or-later) | `LICENSE.mbedtls` |
| libsrtp (Cisco Systems) | BSD-3-Clause | `LICENSE.libsrtp` |
| usrsctp (Randall Stewart, Michael Tuexen and others) | BSD-3-Clause | `LICENSE.usrsctp` |
| plog (Sergey Podobry) | MIT | `LICENSE.plog` |

All of them can be combined with the game's GPL-2.0-only. To update: download the new archive, check its
hash, replace the files in `lib/` and the licence texts, and change this file and `ASSETS_LICENSES.md`.
