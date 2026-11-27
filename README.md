<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/banner.svg">
    <img src="assets/banner-light.svg" alt="RepoShell — One Repo, Two Modes. Native Git and an offline Linux shell in one iOS app." width="100%">
  </picture>
</p>

<p align="center">
  <a href="https://www.gnu.org/licenses/gpl-3.0"><img alt="License: GPLv3" src="https://img.shields.io/badge/license-GPLv3-E9A23B?style=for-the-badge"></a>
  <img alt="Platform: iOS 18 or later" src="https://img.shields.io/badge/platform-iOS%2018%2B-2E7D5B?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="Xcode 26 / 27" src="https://img.shields.io/badge/Xcode-26%20%2F%2027-2E7D5B?style=for-the-badge&logo=xcode&logoColor=white">
  <img alt="362 unit tests passing" src="https://img.shields.io/badge/tests-362%20passing-2E7D5B?style=for-the-badge">
</p>

<p align="center">English · <a href="README.zh-CN.md">简体中文</a></p>

# RepoShell

**One Repo, Two Modes.** RepoShell puts a native Git client and a persistent offline Linux shell in the same iPhone and iPad app. Review history, diffs and blame, stage files and commit in SwiftUI, then open the same repository in a real PTY with Git, Vim and nano bundled. Both modes share one workspace and coordinate access around an active shell.

<p align="center">
  <a href="#gallery"><kbd>Gallery</kbd></a>
  <a href="#features"><kbd>Features</kbd></a>
  <a href="#usage"><kbd>Usage</kbd></a>
  <a href="#download"><kbd>Download</kbd></a>
  <a href="#install-options"><kbd>Install options</kbd></a>
  <a href="#performance"><kbd>Performance</kbd></a>
  <a href="#license"><kbd>License</kbd></a>
</p>

## Gallery

<p align="center"><sub>iPad Pro 13 / iOS 18.6 simulator. The app is localized; the screenshots below use the Chinese interface.</sub></p>

| Terminal | Reset terminal environment |
| --- | --- |
| <img src="docs/images/ipad-terminal.png" alt="RepoShell terminal tab on iPad showing a PTY prompt inside a repository" width="420"> | <img src="docs/images/ipad-terminal-settings.png" alt="RepoShell Settings on iPad with the Reset Terminal Environment action" width="420"> |

## Features

| Native Git, done properly | A real shell on the same repository |
| --- | --- |
| Browse history, blame and colorized diffs; compare any two commits and jump through file history. | Open a PTY with live ANSI output, Ctrl-C and window resizing; Git, Vim and nano are bundled and run offline. |
| Stage files individually, review working-tree and staged diffs, and restore deleted or working files without losing the index. | `/shared` is the repository worktree; the session survives tab switches and parks while native Git or Files access runs. |
| Resolve merge, rebase and cherry-pick conflicts with both sides plus importable external edits; manage submodules, tags, stashes and LFS pointers. | Reset the terminal environment from Settings without touching repositories, commits or Keychain credentials. |
| Clone over HTTPS or SSH with GitHub Device Flow or a multi-account GitLab; credentials stay in the Keychain. | Preview images, PDF, Office, RTF, iWork and media read-only, browse ZIP listings, and render Markdown with GFM tables, tasks and footnotes. |

Deep dives: [file inspection](docs/file-inspection.md) · [conflict resolution](docs/conflict-resolution.md) · [submodules](docs/submodules.md) · [Markdown preview](docs/markdown-preview.md) · [repository import](docs/repository-import.md).

## Usage

1. **Add a repository.** Clone over HTTPS or SSH, or copy-import an existing repository without touching the source and keep its Git data and uncommitted state.
2. **Work natively.** Use the Files, History and Status tabs to inspect changes, stage individual files, and commit, fetch, pull or push.
3. **Open Console.** The shell starts on first selection. `/shared` points at the worktree; native Git and Files operations pause while the shell is active, and the session resumes when you return.
4. **Reset if needed.** Settings → Reset Terminal Environment stages a clean bundled environment for the next launch. Repositories, linked folders, commits and saved credentials are kept.

## Download

**No App Store build is published from this repository.** The supported path is a source build with Xcode 26 or 27 on an Apple Silicon Mac.

```sh
open RepoShell.xcodeproj
```

Select the `RepoShell` scheme and a simulator or a signed device in Xcode.

- iOS 18.0 or later
- Xcode 26 / 27, Swift 5
- Apple Silicon Mac (the embedded simulator runtime is arm64)
- libgit2 1.8.7, libssh2 1.11.1 and OpenSSL 3.5.9 are prebuilt in the repository. The [corresponding source archives and offline rebuild instructions](Vendor/git-sources/README.md) are included.

## Install options

- **Xcode** — open the project, pick the `RepoShell` scheme, and run.
- **Unsigned IPA** — `./scripts/build-ipa.sh` writes `build/RepoShell.ipa`. Sign it with your own certificate and provisioning profile before installing on a device.
- **CI** — [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) builds `RepoShell-unsigned-ipa` when the project is hosted on GitHub. This local copy has no hosted release or configured remote.
- **Checks** — `./scripts/test.sh` runs the simulator suite; `sh scripts/test-host-policies.sh` covers macOS cache, credential and SSH-trust regressions; `./scripts/check-localizations.py` verifies localization coverage.

The first developer build downloads checksummed iSH, Alpine and APK artifacts; later builds reuse `build/ish-prototype` offline. See [runtime sources and notices](Vendor/IshRuntime/README.md).

## Performance

Latest recorded local validation (2026-11-17): **362 unit tests and 2 UI gesture tests passed on each of the iPhone / iOS 18.6 and iPhone Duo QA / iOS 27.2 simulators, with no failures or skips.** Host policy regressions passed 11/11. The same round also checked the unsigned Release IPA, offline dependencies, localization and strict simulator signatures.

Simulator checks do not replace physical-device or third-party file-provider acceptance. The evidence log and per-area notes live in [docs/project-progress.md](docs/project-progress.md).

## Community

This local copy has no public issue tracker, hosted release or discussion forum yet. Once the repository is hosted, use GitHub Issues for bugs and feature requests, and report security problems through the host's private advisory flow instead of a public issue.

## Known limitations

- No App Store distribution: GPLv3 and App Store terms have known compatibility disputes. Complete a license audit before publishing; this is not legal advice.
- SSH keys are imported, not generated or exported. Host keys use trust-on-first-use; a changed key is rejected, and there is no known-hosts management UI.
- LFS supports pointer download/checkout, clean/upload and live progress, but not locking, resumable transfers or disk-backed download buffering.
- Previews keep a 256 KiB text budget and a 32 MiB file cap. Encrypted PDFs are not unlocked, SVG/HTML stay source text, ZIP contents are not extracted, and GIFs use the first frame.
- Interactive rebase and custom merge drivers are not supported; commit diffs treat files larger than 256 KB as binary.
- This is an unofficial client. Verify the use of the project name, icon and trademarks before distributing.

## License

This project is released under the [GNU General Public License v3.0](LICENSE).

Original Gitling for Android:

- Author: Maneesha Cooray
- Project: https://github.com/maneeshacooray/Gitling
- License: GPLv3
