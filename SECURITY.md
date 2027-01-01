# Security policy

MyTorrent uses SwiftUI on iOS/iPadOS and a locally linked Rust BitTorrent engine. Version 2.2 rejects malformed metainfo and unbounded magnet file selection, restricts state-changing operations to a session generation and uses ownership receipts for new downloads and exports.

Do not report confidential information in public issues. Use the repository's private vulnerability reporting feature if available, or contact the maintainer through a channel you already trust. Include the version, device/OS, affected behavior and a minimal safe synthetic reproduction.

The IPA is unsigned and requires personal signing before installation. Check the release hash; it is not an Apple signature. The application does not require disabling OS protections. Network activity can reveal IP addresses and info hashes to peers and trackers; an actual VPN/DNS/interface transition must be validated on-device. iOS may suspend transfers when the app is in the background.

Release checks: locked Rust tests, Clippy, storage regressions, sandboxed Swift/iOS builds, dependency advisories and archive checksum. See the vendored patch notes for local security backports.
