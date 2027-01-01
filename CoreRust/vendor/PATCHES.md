# Vendored source and security maintenance

The patched crates are based on the exact registry versions formerly pinned by Cargo.lock. No global registry cache is edited. Use Cargo.lock and the upstream package metadata in each directory to verify provenance; upstream source retains its license.

| Crate | Upstream source | Local change |
| --- | --- | --- |
| librqbit-dualstack-sockets 0.7.0 | Previously vendored by MyTorrent | Existing Apple interface binding patch retained. |
| librqbit-core 9.1.0 | rqbit revision 4309d38769ef93f6ee4f01a1ab147009a197fa8f, Apache-2.0 | Bound magnet select-only expansion; reject zero / excessive piece length, overflowing counts, inconsistent piece hashes and unsafe paths before initialization. |
| librqbit-dht 9.1.0 | Same rqbit revision, Apache-2.0 | Replace unmaintained chrono runtime dependency with Jiff 1.1.1 (RFC3339 Timestamp serde). |
| ringbuf 0.4.8 | crates.io 0.4.8, MIT OR Apache-2.0 | ABI-compatible panic-safety backport for RUSTSEC-2026-0293: advance the cursor before invoking user destructors and preserve the no-Drop bulk byte-buffer path. |

The ringbuf package is intentionally still labeled 0.4.8 because this is a local source backport, not the upstream 0.5.2 release. The regression test uses deliberately panicking synthetic destructors and verifies that each element is dropped only once. Re-evaluate when librqbit-utp adopts a patched upstream ringbuf and when librqbit releases fixes to its metadata parser. Do not silently ignore the advisory.

Chrono may remain in Cargo.lock due to optional serde_with features. It is not used by the active DHT implementation: verify `cargo tree --manifest-path CoreRust/Cargo.toml -i chrono --target aarch64-apple-ios --locked`. This is an informational upstream maintenance notice, not proof of an exploitable vulnerability.

References:
- https://rustsec.org/advisories/RUSTSEC-2026-0293.html
- https://rustsec.org/advisories/RUSTSEC-2026-0543.html
- https://github.com/ikatson/rqbit/releases/tag/v9.1.0
