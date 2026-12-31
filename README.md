<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/banner-light.png?v=0.2.0">
    <img src="assets/banner.png?v=0.2.0" alt="RepoShell — native Git and a persistent offline Linux shell for iPhone and iPad" width="100%">
  </picture>
</p>

<p align="center">
  <img alt="Version 0.2.0" src="https://img.shields.io/badge/version-0.2.0-248288?style=for-the-badge">
  <img alt="License GPLv3" src="https://img.shields.io/badge/license-GPLv3-15545A?style=for-the-badge">
  <img alt="Platform iOS 17 or later" src="https://img.shields.io/badge/platform-iOS%2017%2B-248288?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="Xcode 26 or 27" src="https://img.shields.io/badge/Xcode-26%20%2F%2027-15545A?style=for-the-badge&logo=xcode&logoColor=white">
</p>

<p align="center">English · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a></p>

<h1 align="center">RepoShell</h1>

**One repository, two modes.** RepoShell is a native Git client for iPhone and iPad that ships with a persistent offline Linux shell. Review the diff, stage files and commit in SwiftUI, then open the same working tree in a real PTY with Git, Vim and nano — both modes share one repository and pause for each other.

<p align="center">
  <a href="#gallery"><kbd>Gallery</kbd></a>&nbsp;
  <a href="#features"><kbd>Features</kbd></a>&nbsp;
  <a href="#download"><kbd>Download</kbd></a>&nbsp;
  <a href="#install-options"><kbd>Install options</kbd></a>&nbsp;
  <a href="#usage"><kbd>Usage</kbd></a>&nbsp;
  <a href="#performance"><kbd>Performance</kbd></a>&nbsp;
  <a href="#community"><kbd>Community</kbd></a>&nbsp;
  <a href="#license"><kbd>License</kbd></a>
</p>

<p align="center">
  <strong>Source build</strong> · iOS 17+ · Xcode 26 / 27 · <a href="#install-options">Install in three steps →</a>
  <br>
  <small>If an iOS 17 simulator denies File Provider registration, open Files → On My iPhone → RepoShell → repositories.</small>
</p>

## Gallery

| iPhone 16 Pro · Stage and commit | iPhone 16 Pro · Working-tree diff |
| --- | --- |
| <img src="docs/images/readme/iphone-status.png" width="300" alt="RepoShell 0.2.0 Status tab on iPhone with branch switcher pill, explicit stage buttons, section counts and Stage All & Commit"> | <img src="docs/images/readme/iphone-diff.png" width="300" alt="RepoShell 0.2.0 working-tree diff on iPhone with translucent semantic backgrounds, collapsed header and toolbar Stage button"> |

**iPhone 16 Pro · Files and breadcrumbs.** Extension-based file icons, Git status badges, and left-aligned clickable breadcrumbs with root and trailing priority truncation.

| Files list with status badges | Subdirectory breadcrumb strip |
| --- | --- |
| <img src="docs/images/readme/iphone-file-actions.png" width="300" alt="Files list with branch switcher pill, file-type icons and Git status badges"> | <img src="docs/images/readme/iphone-file-paste.png" width="300" alt="Subdirectory view with clickable left-aligned breadcrumb strip and modified badge"> |

**iPad Pro 13-inch · Line-by-line blame.** The repository sidebar, line numbers and the commit behind the selected lines stay on one screen.

<p align="center">
  <img src="docs/images/readme/ipad-blame.png" width="860" alt="RepoShell blame view on iPad Pro in landscape, showing a file, line numbers, authors and the commit for the selected lines">
</p>

**iPhone Duo · Repository list and rendered Markdown.** Browse repositories without leaving the home screen, then read a Markdown document with tables, task lists and footnotes.

| iPhone Duo · Repositories | iPhone Duo · Markdown preview |
| --- | --- |
| <img src="docs/images/readme/duo-repo.png" width="380" alt="RepoShell home screen on iPhone Duo listing repositories with branch, sync state and search"> | <img src="docs/images/readme/duo-markdown.png" width="380" alt="Rendered Markdown route guide in RepoShell on iPhone Duo with a table, task list and file actions"> |

Captured from the running app and a local sample repository on iPhone 16 Pro (iOS 27.2), iPhone Duo (iOS 27.1) and iPad Pro 13-inch M4 (iPadOS 18.0) simulators. The interface is localized in English and Simplified Chinese. The app supports iOS and iPadOS 17.0 or later.

## Features

<table align="center">
<tr>
  <td width="50%" valign="top"><strong>Native Git, built for touch.</strong><br>Clone over HTTPS or SSH, create a local repository, or copy-import an existing one with its history and uncommitted changes. Review staged and working-tree diffs, stage or unstage individual files, and commit from the Status tab.</td>
  <td width="50%" valign="top"><strong>A real shell on the same worktree.</strong><br>Open a PTY with live ANSI output, Ctrl-C and window resizing. The repository is mounted at <code>/shared</code>, and Git, Vim and nano run offline. The shell parks while native Git works and resumes when you return.</td>
</tr>
<tr>
  <td width="50%" valign="top"><strong>History you can interrogate.</strong><br>Search commits, compare any two revisions, follow file history and read line-by-line blame. Review both sides of merge, rebase and cherry-pick conflicts before you resolve them.</td>
  <td width="50%" valign="top"><strong>All the everyday Git.</strong><br>Manage branches, tags, stashes and submodules. Work with Git LFS files and live progress. Fetch, pull and push when you reconnect; saved credentials live in the Keychain.</td>
</tr>
<tr>
  <td width="50%" valign="top"><strong>Inspect anything in place.</strong><br>Switch Markdown between source and rendered preview with tables, task lists and footnotes. Read text with line numbers and in-file find. Preview images, PDF, Office and iWork documents, audio, video and ZIP listings.</td>
  <td width="50%" valign="top"><strong>Your accounts, your keys.</strong><br>Sign in with GitHub Device Flow, keep multiple GitLab accounts, or import an SSH key. Host keys use trust-on-first-use and a changed key is rejected.</td>
</tr>
</table>

## At a glance

| Spec | Detail |
| --- | --- |
| **Platform** | iPhone and iPad · iOS / iPadOS 17.0 or later |
| **Built with** | SwiftUI, libgit2 1.8.7, libssh2 1.11.1, OpenSSL 3.5.9 |
| **Shell** | iSH-based Linux runtime with Git, Vim and nano; worktree mounted at `/shared` |
| **Languages** | App UI: English and Simplified Chinese. README: English, Chinese and Japanese |
| **Distribution** | Source build and unsigned IPA |
| **License** | GPLv3 |

## Download

Download the unsigned IPA from GitHub Releases or build RepoShell from source. Installing the IPA on a device requires signing.

| Path | What you get | How to start |
| --- | --- | --- |
| **Release IPA** | Unsigned `RepoShell.ipa` | [Download IPA](https://github.com/kozakemi/RepoShell/releases/latest/download/RepoShell.ipa) · [Release notes](https://github.com/kozakemi/RepoShell/releases/latest) |
| **Source build** | The app in Xcode, debugger attached | [Install options](#install-options) |
| **Unsigned IPA** | `build/RepoShell.ipa`, sign it with your own certificate and provisioning profile | `./scripts/build-ipa.sh` |
| **CI artifact** | `RepoShell-unsigned-ipa` from the build workflow on macOS | [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) |

## Install options

**Requirements**

- Apple Silicon Mac with **Xcode 26 or 27**
- **iOS or iPadOS 17.0 or later** simulator, or a signed device
- `python3` for the repository checks

**Build and run**

```sh
open RepoShell.xcodeproj
```

Select the `RepoShell` scheme, choose a simulator or a signed device, and run. The first developer build downloads checksummed terminal runtime artifacts; later builds reuse the local cache.

**Unsigned IPA**

```sh
./scripts/build-ipa.sh
```

This writes `build/RepoShell.ipa`. Sign it before installing on a device. The build needs no network once the runtime cache exists.

**Checks**

```sh
./scripts/test.sh                 # simulator suite on an approved iPhone
sh scripts/test-host-policies.sh  # macOS cache, credential and SSH trust paths
python3 scripts/check-localizations.py
```

Runtime and dependency sources: [terminal runtime](Vendor/IshRuntime/README.md) · [Git libraries](Vendor/git-sources/README.md). Release steps live in [PUBLISHING.md](PUBLISHING.md).

## Usage

1. **Add a repository.** Clone over HTTPS or SSH, create a local repository, or copy-import an existing one. Importing keeps the Git history and uncommitted state without touching the source.
2. **Review and commit.** Use the Files, History and Status tabs to inspect changes, open colorized diffs, stage individual files, and commit, fetch, pull or push.
3. **Open the console.** The shell starts on first selection. `/shared` points at the worktree; native Git and Files operations pause while the shell runs, and the session resumes when you come back.
4. **Reset if needed.** Settings → Reset Terminal Environment stages a clean bundled environment for the next launch while keeping repositories, linked folders, commits and saved credentials.
5. **Go offline.** Local Git operations and the bundled shell work without a network. Remote fetch, pull and push wait until you reconnect.

## Performance

The test suite is checked in and runs on every push:

| Evidence | Current value |
| --- | --- |
| Unit tests | 416 test methods in `RepoShellTests/` |
| UI tests | 34 gesture and layout test methods in `RepoShellUITests/` |
| Host policy regressions | 11 checks for cache, credentials and SSH trust |
| CI | `.github/workflows/build-ipa.yml` builds the unsigned IPA and runs the checks on macOS |
| Last full validation | 2026-11-17 — 362 unit tests and 2 UI gesture tests passed on iPhone 16 Pro (iOS 18.6) and iPhone Duo (iOS 27.2); 11/11 host policies passed |

The suite grew after that recorded run; run `./scripts/test.sh` before quoting a pass count. Method, scope and what is not measured are in [BENCHMARK.md](BENCHMARK.md). Simulator checks do not replace physical-device or third-party file-provider acceptance.

## Known limitations

- **SSH keys are imported, not generated or exported.** Host keys use trust-on-first-use, there is no known-hosts management screen, and a rotated key is rejected.
- **Git LFS** supports pointer download/checkout, clean/upload and progress, but not locking, resumable transfers or disk-backed download buffering.
- **Previews** keep a 256 KiB text budget and a 32 MiB file cap. Encrypted PDFs are not unlocked, SVG and HTML stay source text, ZIP contents are not extracted, and GIFs show the first frame.
- **Git scope.** Interactive rebase and custom merge drivers are not supported; diffs treat files larger than 256 KB as binary.
- **Unofficial client.** Verify the use of the project name, icon and trademarks before distributing a build.

## Community

- **Bugs and feature requests:** open an issue on the repository's GitHub Issues tab and attach the version, device, steps and a redacted sample repository.
- **Contributing:** build, test and pull-request rules are in [CONTRIBUTING.md](CONTRIBUTING.md); changes are tracked in [CHANGELOG.md](CHANGELOG.md).
- **Project website** · [RepoShell on GitHub Pages](https://kozakemi.github.io/RepoShell/)

## License

[GNU General Public License v3.0](LICENSE). RepoShell is an independent app: its name, icon, bundle identifiers and data model are its own, and nothing migrates from another client automatically.

<p align="center">
  <sub>RepoShell 0.2.0 · iPhone + iPad · Native Git and an offline Linux shell</sub>
</p>
