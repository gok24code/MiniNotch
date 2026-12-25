# MiniNotch

A lightweight macOS notch utility (macOS 14+, Apple Silicon). A compact black panel
sits flush over the notch and springs open into a minimal mini-tab bar (`~380` pt)
with collapsible drawers and a dropdown tools menu. Zero external dependencies,
zero private APIs, 0% idle CPU.

## Features

- **Notch & Floating Island:** Flush over the hardware notch on notched Macs, or a floating pill in the menu bar on external displays.
- **Compact Mini-Tab Bar:** Battery pill plus compact tabs for **AirDrop**, **File Shelf**, **Clipboard History (24h)**, **Media**, **Focus Timer**, **Calendar**, **Always Awake**, and a **Tools Dropdown Menu**.
- **24-Hour Clipboard History:** Tracks copied text, files, and images (`⌃⌥V`), skips concealed password-manager entries, auto-expires items older than 24 hours, and lets you re-copy in one click without stealing focus.
- **AirDrop & File Shelf:** Drag files onto AirDrop to share immediately, or drop onto the Shelf to stash items, preview with Quick Look, generate image thumbnails, auto-pop on drag-out, or capture a screen area straight to the shelf (`⌃⌥S`).
- **Apple Music & Spotify Media Tab:** Dedicated Media drawer with album artwork, live progress bar (only ticked while open & playing), playback controls, player launchers, and 3-second track-change wing toast.
- **Focus Timer & Calendar (`EventKit`):** Quick `5/15/25/45m` countdown timer and upcoming events drawer with one-click meeting Join links (`Zoom`, `Google Meet`, `Teams`, `Webex`, `FaceTime`) and 15-minute collapsed wing countdowns.
- **Dropdown Tools Menu:** Collapsible in-notch menu for **Color Picker** (`⌃⌥C`), **Microphone Mute** (`⌃⌥M`), **Capture Area to Shelf** (`⌃⌥S`), **Scratchpad**, **Audio Volume & Bluetooth Batteries**, **System Monitor** (`CPU / RAM / Net`, sampled only while open), and **Camera Mirror**.
- **Always Awake (Caffeine):** Smart (until busy tasks finish), `15m`, `1h`, or `∞` sessions (`⌃⌥A`) with an active Lid Guard badge.
- **Customizable & Global Shortcuts:** Right-click to toggle top mini-tabs, Hover Delay, Island Size, Global Shortcuts (`⌃⌥N/S/C/M/A`), and Launch at Login.

## Build

```sh
swift build                 # debug build
./scripts/build_app.sh      # release build → ./build/MiniNotch.app (ad-hoc signed)
./scripts/build_dmg.sh      # release .app + compressed ./build/MiniNotch.dmg
```

## Run

```sh
open build/MiniNotch.app
```

Move `MiniNotch.app` to `/Applications` for a stable Launch at Login target.
Right-click the notch (or press `⌃⌥N`) for preferences, mini-tabs, and Quit.
