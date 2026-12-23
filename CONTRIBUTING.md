# Contributing to MyTorrent

Thank you for your interest in contributing to **MyTorrent**!

## Workflow
1. Fork the repository and create a feature branch from `main` (e.g., `feat/my-improvement` or `fix/issue-123`).
2. Keep changes focused and verify the Xcode build locally before opening a Pull Request:
   ```bash
   ./Scripts/build_core.sh
   xcodebuild -project MyTorrent.xcodeproj -target MyTorrent -sdk iphoneos -configuration Release CODE_SIGNING_ALLOWED=NO build
   ```
3. Update `CHANGELOG.md` for user-visible changes.
4. Open a Pull Request describing what changed and why.
