# rNotes V0.61 for macOS

This is the macOS desktop build of **rNotes V0.61**, built from the exact same zero-dependency Rust core (`rnotes-core`) and Pure Black AMOLED GTK4 + Poppler + PangoCairo + Cairo + GStreamer UI (`rust/crates/rnotes-linux`) so the UI and UX are identical to the Linux desktop app.

## What Is Adapted for macOS (Zero UI/UX Changes)
- **Data directory:** `~/Library/Application Support/rnotes` (`RNOTES_DATA_DIR` and `--data-dir` overrides still work).
- **Shortcuts:** `Command` (`Cmd`) works alongside `Ctrl` for all app shortcuts (`1`/`2`/`3`, `L`, `N`, `S`, `F`, `E`, `Z`, `Shift+Z`, `Y`).
- **LAN Sync networking:** Uses the Darwin/BSD `sockaddr_in` ABI (`sin_len` + `sin_family`) in `net_if.rs` for subnet broadcast and multicast discovery on UDP `45821` / TCP `45822`, and reads the friendly Mac name via `scutil --get ComputerName`.
- **Notifications & reminders:** Uses native macOS Notification Center via safe `/usr/bin/osascript` argument binding (`on run argv`), plus a `launchd` LaunchAgent (`com.rnotes.reminders.plist`) running `--check-reminders` every 60 seconds.
- **PDF export fonts:** Adds standalone macOS TrueType font candidates (`/Library/Fonts/Arial Unicode.ttf`, `/System/Library/Fonts/Supplemental/*.ttf`, Homebrew font directories) and skips unsupported `.ttc`/CFF fonts cleanly.
- **External file opening:** Falls back to `open` instead of `xdg-open`.
- **Audio & microphone:** Uses GStreamer `autoaudiosink`/`autoaudiosrc` (macOS CoreAudio `osxaudiosink`/`osxaudiosrc`) with `NSMicrophoneUsageDescription` and `com.apple.security.device.audio-input` entitlement.

## Prerequisites (on macOS 12+)
Install Rust and Homebrew dependencies:

```bash
brew install pkg-config gtk4 poppler gstreamer gst-plugins-base gst-plugins-good gst-plugins-bad gst-libav cairo pango
```

## Build `rNotes.app`

```bash
./macos/build_macos_app.sh --install
```

Optional flags:
- `--bundle-libs`: runs `dylibbundler` (`brew install dylibbundler`) to copy non-system Homebrew libraries into `rNotes.app/Contents/Frameworks/` (note: GTK/GStreamer runtime plugins are still resolved from Homebrew unless you also ship GStreamer/GTK resource bundles).
- `--sign-identity "Developer ID Application: ..."`: signs with your Apple Developer certificate instead of ad-hoc (`-`).
- `--out-dir <path>`: writes `rNotes.app` to a custom directory.

## Create a `.dmg` Installer

```bash
./macos/create_dmg.sh
```

Outputs `macos/dist/rNotes-0.61-macOS.dmg` with an `/Applications` drag-and-drop symlink.

## Run Tests on macOS

```bash
cd rust
cargo test -p rnotes-core
cargo test -p rnotes-linux
```

## Enable Background Reminders (when the window is closed)

```bash
cp /Applications/rNotes.app/Contents/Resources/com.rnotes.reminders.plist ~/Library/LaunchAgents/
launchctl load ~/Library/LaunchAgents/com.rnotes.reminders.plist
```

To disable later:

```bash
launchctl unload ~/Library/LaunchAgents/com.rnotes.reminders.plist
rm -f ~/Library/LaunchAgents/com.rnotes.reminders.plist
```

## Permissions & Troubleshooting
- **Local Network (LAN Sync):** Allow rNotes when macOS prompts for Local Network access (System Settings → Privacy & Security → Local Network) and ensure macOS Firewall allows incoming UDP `45821` / TCP `45822`.
- **Microphone (Voice Recording):** Grant access in System Settings → Privacy & Security → Microphone.
- **Notifications:** Allow Script Editor / rNotes notifications in System Settings → Notifications if reminders do not appear.
