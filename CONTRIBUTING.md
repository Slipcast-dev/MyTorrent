# Contributing to MyTorrent

Thank you for your interest in contributing to **MyTorrent**!

## Workflow
1. Fork the repository and create a feature branch from `main` (e.g., `feat/my-improvement` or `fix/issue-123`).
2. Keep changes focused and verify the Xcode build locally before opening a Pull Request:
   ```bash
   ./Scripts/test_storage.sh
   python3 Scripts/audit_dependencies.py
   cargo fmt --manifest-path CoreRust/Cargo.toml --check
   cargo clippy --manifest-path CoreRust/Cargo.toml --locked --tests -- -D warnings
   cargo test --manifest-path CoreRust/Cargo.toml --locked
   ./Scripts/build_ipa.sh
   ```
3. Update `CHANGELOG.md` and the relevant user or developer documentation for user-visible changes.
4. Open a Pull Request describing what changed and why.
