# Changelog

All notable changes to **MyTorrent** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.2] - 2027-01-01

### Security
- Bounded magnet file-selection expansion, metainfo lengths, piece hash counts and file counts; rejected numeric overflow and unsupported paths before initialization.
- Protected the Rust FFI from panic and tagged mutation calls with a session generation.
- Backported the ringbuf panic-safety fix for RUSTSEC-2026-0293, preserving the byte-buffer fast path.
- Replaced the active DHT chrono dependency with Jiff timestamps while preserving RFC3339 storage compatibility.

### Fixed
- Completed selected files are exported to a fresh, verified directory; collisions no longer report false success.
- Ownership receipts limit deletion to known files; existing unrelated files and legacy unowned downloads remain untouched.
- Export failure can be retried, and changed file selections produce a new immutable export without overwriting previous copies.
- External imports require confirmation and wait for initialization or permitted network in a bounded queue instead of being dropped.
- Added free-space preflight for export and clear import/export status for iPhone and iPad.

### Added
- Regression checks for malformed metadata, dependency panic-safety, old DHT timestamps, export collisions, safe deletion, failed exports and selection changes.
- SHA256SUMS.txt beside the device IPA, an OSV dependency audit and Swift storage tests in CI.
- Device-only Rust framework build option for local Intel compilation.

## [2.1.1] - 2026-12-27

### Fixed
- Isolated new torrents in per-task directories and preserved legacy downloads in place.
- Bound network sessions to the permitted interface and made magnet metadata retrieval cancellable and time-limited.
- Restored the inspector file list and queued new downloads before starting them.
- Moved bounded file imports off the main thread, balanced security-scoped folder access, and handled core operation errors.
- Exported completed payloads to Downloads while preserving their working path for seeding and fast resume.
- Used explicit Off modes for download scheduling and upload instead of an artificial 1 B/s limit.

### Added
- GitHub Actions checks for Rust, the iOS Simulator build, and device IPA packaging.
- Repeatable unsigned IPA packaging with archive validation and SHA-256 output.

## [2.1] - 2026-12-23

### Fixed & Improved (iPhone UI)
- Unified top bar action buttons on iPhone (`Play/Pause`, `Settings`, `Add`) into a consistent `36×36` rounded-square design with clear surface contrast in both Light and Dark themes.
- Prevented `MyTorrent` app title wrapping on narrow iPhone screens (always renders cleanly on a single line).
- Increased font size (`.body`) and vertically centered the mobile bottom status bar (`minHeight: 54`).

## [2.0.0] - 2026-12-23

### Added
- **Universal iPhone + iPad support** (`TARGETED_DEVICE_FAMILY = 1,2`) in a single `MyTorrent.ipa`.
- Dedicated compact mobile UI (`MainMobileView`) for iPhone and narrow iPad Slide Over / Split View:
  - Card-based torrent list with quick play/pause and live progress.
  - Native iOS bottom sheets for torrent details/files, adding torrents, and single-column scrollable settings.
  - Compact bottom status bar with download/upload speeds, active queue counter, and free space.
- Automatic adaptive layout switching via `RootAdaptiveView` (`horizontalSizeClass`).

## [1.0.0] - 2026-12-23

### Added
- Native horizontal single-screen iPadOS 17+ interface built with SwiftUI.
- Rust BitTorrent core (`MyTorrentCore.xcframework`) powered by `librqbit 9.1.0` (`rust-tls`, DHT, LSD, fastresume persistence).
- Support for `magnet://` links and `.torrent` files (clipboard auto-detect, Files picker, Safari URL/document handling).
- Per-torrent inspector with live metrics (progress, speed, peers/seeds, ETA) and selective file downloading.
- 2-column horizontal Settings card:
  - Concurrent download queue (`1 / 2 / 3 / 5 / ∞`).
  - Discrete download speed limit (`Off`, `256 KB/s` … `20 MB/s`, `Unlimited`).
  - Discrete upload speed limit (`Off`, `32 KB/s` … `10 MB/s`).
  - Network policy (`Wi-Fi Only`, `Cellular Only`, `Wi-Fi + Cellular`) via `NWPathMonitor`.
  - Custom default download folder and incomplete files folder (accessible in iPadOS Files app).
  - Instant `Light / Dark / System` theme switching synced across windows.
  - Instant `Русский / English` language switching without restart.
  - Local completion/error notifications, auto-start toggle, keep screen awake, and stop seeding at 100%.
- Bespoke **Magnetic Vortex** app icon and vector brand mark.
