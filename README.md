<div align="center">

<img src="Resources/ctdo_logo.png" width="96" height="96" alt="CTDO Logo" />

# CTDO

**A single native macOS menu-bar utility that replaces six background apps.**  
Built in pure Swift & AppKit by **CTDOTEAM** · Dev by **[dothanh1110](https://github.com/thanhdo1110)**

<p>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-0f172a?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Apple_Silicon-Native_arm64-0d9488?style=flat-square" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/Idle_CPU-0.0%25-059669?style=flat-square" alt="Idle CPU 0.0%" />
  <img src="https://img.shields.io/badge/RAM-~17_MB-0284c7?style=flat-square" alt="RAM ~17 MB" />
  <img src="https://img.shields.io/badge/Languages-EN_%7C_VI_%7C_中文-1e293b?style=flat-square" alt="EN VI ZH" />
</p>

<p>
  <strong>English</strong> &nbsp;·&nbsp;
  <a href="README.vi.md">Tiếng Việt</a> &nbsp;·&nbsp;
  <a href="README.zh.md">简体中文</a>
</p>

<br />

<img src="Resources/cover.jpg" width="100%" alt="CTDO Banner" />

</div>

---

Running separate utilities for external brightness, battery charge limits, Alt+Tab window switching, clipboard history, window snapping, and system cleanup easily burns 600 MB–1.2 GB of RAM and wakes the CPU dozens of times per second.

**CTDO** merges all of them into one lightweight Swift/AppKit menu-bar process. When its popover and HUD panels are closed, SwiftUI view hierarchies and image caches are torn down completely — holding **~17 MB `phys_footprint`** and **0.0% idle CPU** (measured on macOS Apple Silicon).

<p align="center">
  <img src="docs/screenshots/hero-overview.png" width="100%" alt="CTDO Main Interface: Displays, Battery & SMC Hardware Care, Shortcuts" />
</p>

---

## What's Inside

### Clipboard Manager + Native macOS Quick Look
Built for speed rather than decoration. Copies are captured immediately via pasteboard change-count polling + `⌘C`/`⌘X` fast hooks and always stay sorted strictly newest-first (pinned snippets sit in a one-click top strip so they never bury what you just copied).

- **Cursor-positioned HUD**: opens right next to your mouse pointer by default (edge-clamped across multi-monitor setups), or switch to **Screen Center** / **Remember Position** in one click.
- **Dedicated in-HUD settings (`⌘,` or `⚙️`)**: toggle between **2-column preview** (`680×470`) and **1-column compact** (`410×470`), single-click paste vs copy-only, MRU promote-on-paste, default plain-text paste, sound feedback, history retention, and password manager filtering (`Concealed` / `Transient` types from 1Password, Bitwarden, Keychain).
- **Native macOS Quick Look (`Space` or `⌘Y`)**: inline thumbnails and visual previews for **every macOS Quick Look format** — JPEG, PNG, HEIC, WEBP, GIF, SVG, RAW, PSD, PDF (with page count), MP4/MOV video, MP3/M4A audio, Office/iWork docs, source code (readable inline), 3D USDZ, ZIP archives, and folders. Press `Space` or `⌘Y` to open an interactive `QLPreviewView` window and arrow through items live just like Finder.

<p align="center">
  <img src="docs/screenshots/clipboard-quicklook.png" width="100%" alt="CTDO Clipboard HUD with Native Quick Look and Dedicated Settings" />
</p>

---

### Grid AltTab Window Switcher
Replaces macOS's app-level switcher with per-window MRU ordering straight from WindowServer Z-order.

- **Zero-clip adaptive grid**: 1–5 windows stay on one horizontal row; up to 24 windows fit in a 6×4 grid with zero scrolling. Beyond 24 windows, scrolling locks by whole rows so the top row never jumps out of sight.
- **Fast enumeration**: queries running applications in parallel (`DispatchQueue.concurrentPerform`) using batched `AXUIElementCopyMultipleAttributeValues`, cutting window enumeration time by ~6× compared to serial IPC.
- **Full keyboard control**: `⌘Tab` / `⌥Tab` cycle, `↑↓←→` grid navigation, `1–9` instant jump, `W` close window, `M` minimize, `H` hide app, `Q` quit app, `Esc` or click outside to cancel. Rapid tap-and-release commits without a 1-frame overlay flash.

<p align="center">
  <img src="docs/screenshots/alttab-switcher.png" width="100%" alt="CTDO Multi-Row Grid AltTab Switcher" />
</p>

---

### Displays, Battery & Hardware Care
- **Displays**: built-in and DDC/CI external monitor brightness (`F1`/`F2` tracks the display under your mouse cursor), per-display resolution / HiDPI / refresh-rate picker (`60 Hz`, `120 Hz` ProMotion, `144 Hz`), and **Virtual Display** (including `21:9` Ultrawide profiles for headless Macs or Sidecar/Moonlight). Emergency `⌃⌥⌘1` hotkey recovers the built-in display if all physical screens are turned off.
- **Battery & SMC**: hardware charge bypass at **70% / 80% / 90%** via Apple SMC / PowerUI, temporary 100% top-up, automated 3-step cell calibration, **Sleep Guard** (auto-Bluetooth & drain audit on wake), and high-temperature alerts.
- **Thermals, Fans & System Tools**: Apple Silicon on-chip CPU/GPU/NAND sensors, manual fan control, process freeze (`SIGSTOP` to silence runaway background apps with automatic resume on exit), real-time disk copy speed meter, Windows-style Finder Cut & Paste (`⌘X` → `⌘V`), screenshot snipping with Vietnamese-safe text & pixelate blur, Menu Bar icon drawer, and junk/leftover cleaner.

---

### Native Trilingual UI — EN · VI · 简体中文
Switch between **English**, **Tiếng Việt**, and **简体中文** straight from the header pill with zero restart.

<p align="center">
  <img src="docs/screenshots/trilingual-showcase.png" width="100%" alt="CTDO Trilingual UI: English, Vietnamese, Simplified Chinese" />
</p>

---

## Default Shortcuts

All global shortcuts can be customized, disabled, or reset inside **Shortcuts → Customize...**.

| Action | Default Shortcut |
| :--- | :--- |
| Window Switcher (AltTab) | `⌘Tab` / `⌥Tab` (`⇧` reverse) |
| AltTab Grid / Jump / Manage | `↑↓←→` · `1–9` · `W` close · `M` min · `H` hide · `Q` quit |
| Clipboard HUD | `⌘⇧V` |
| Clipboard Quick Look / Settings | `Space` / `⌘Y` (Quick Look) · `⌘,` (Settings) · `1–9` (Quick Paste) |
| Clipboard Plain Paste / Pin / Delete | `⇧↵` · `⌥P` · `⌥⌫` · `Tab` (filter) |
| Window Snap (Halves & Maximize) | `⌃⌥←` `⌃⌥→` `⌃⌥↑` `⌃⌥↓` · `⌃⌥↵` · `⌃⌥⌫` (restore) |
| Move Window Across Displays | `⌥⌘←` / `⌥⌘→` |
| Screenshot Snipping + Annotate | `⌘⇧1` / `F4` |
| Menu Bar Drawer | `⌥⌘B` |
| Finder Cut & Move | `⌘X` → `⌘V` |
| Recover Built-in Display | `⌃⌥⌘1` |

---

## Footprint & Architecture

Measured on Apple Silicon (`macOS`, Release build `/Applications/CTDO.app`):

| Metric | Measured Value |
| :--- | :--- |
| Idle CPU (`top -l 5 -s 1`) | **`0.0%`** (`0` idle wakeups) |
| Idle Memory (`footprint` / Activity Monitor) | **`17 MB`** `phys_footprint` |
| Test Suite (`swift test`) | **57 tests / 6 suites passing**, 0 compiler warnings |
| Dependencies | Zero third-party packages — pure Swift, AppKit, SwiftUI, IOKit, CoreGraphics, Quartz, QuickLookThumbnailing |

How it stays light:
- Popover, AltTab panel, Clipboard HUD, and `QLPreviewView` release their `NSHostingController` / `NSHostingView` and bounded `NSCache` entries immediately on close.
- Thermal, Fan, Battery, Disk Speed, and System Monitor timers automatically pause whenever the popover is closed and menu-bar telemetry is off.
- `CGEventTap` runs on the session tap with an `O(1)` lookup table for keybindings and zero synchronous main-thread blocking.

---

## Build & Install

**Requirements:** macOS 14.0+ and Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/thanhdo1110/CTDO-Mac.git
cd CTDO-Mac

# Optional (recommended once): create a local self-signed identity so macOS
# keeps Accessibility & Screen Recording permissions across rebuilds
./scripts/setup-signing-identity.sh

# Build Release, sign, package (.zip & .dmg), install to /Applications/CTDO.app & launch
./build.sh
```

Run the automated test suite:

```bash
swift test
```

> **Permissions:** Grant **Accessibility** (for global shortcuts, AltTab, window snapping, Finder `⌘X→⌘V`) and **Screen Recording** (for live AltTab previews and screenshot capture) in **System Settings → Privacy & Security**.

---

<p align="center">
  <img src="docs/screenshots/about-ctdo.png" width="88%" alt="CTDO Dark & Light Mode Identity" />
</p>

## Credits & License

Developed by **CTDOTEAM** — **[dothanh1110](https://github.com/thanhdo1110)**.  
Licensed under the [GNU General Public License v3.0](LICENSE).
