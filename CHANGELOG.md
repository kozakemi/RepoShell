# Changelog

All notable changes to RepoShell are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Updated the file menu UI regression test to check the current Share File
  action by its accessibility identifier, fixing the GitHub Actions test failure.

## [0.1.0] - 2026-11-30

### Changed

- README redesigned as a product page with a gallery, feature table, at-a-glance
  specs, install and download paths, measured evidence and known limitations.
- Brand kit rebuilt around the new teal app icon (`#248288`) with warm-paper
  accents; the icon, lockups, banner and social card now use the shipping mark.
- Added a teal showcase site under `docs/` with a GitHub Pages workflow.
- Added a Japanese README (`README.ja.md`) and Chinese/Japanese localized
  banners; each README now uses the banner for its own language.
- The showcase now switches between English, Simplified Chinese and Japanese,
  and its light theme uses a cool blue-grey surface instead of warm paper.
- Minimum deployment target is now iOS / iPadOS 17.0; the iOS 17 build is no
  longer described as experimental in the README or showcase.

### Added

- Native Git client for iPhone and iPad: clone over HTTPS or SSH, create or
  import repositories, review staged and working-tree diffs, stage individual
  files and commit.
- History tools: commit search, revision comparison, per-file history,
  line-by-line blame, and two-sided conflict review for merge, rebase and
  cherry-pick.
- Branch, tag, stash, submodule and Git LFS support.
- File inspection: Markdown source and rendered preview, line-numbered text,
  in-file find, images, PDF, Office and iWork documents, audio, video and ZIP
  listings.
- Persistent Linux console with a real PTY, ANSI output, Ctrl-C, window sizing
  and the repository worktree mounted at `/shared`.
- GitHub Device Flow sign-in, multiple GitLab accounts and SSH key import, with
  credentials stored in the Keychain.
- English and Simplified Chinese interface.

### Known limitations

- SSH keys are imported, not generated or exported; host keys use
  trust-on-first-use with no known-hosts management screen.
- Git LFS locking, resumable transfers and disk-backed download buffering are
  not implemented.
- Previews use a 256 KiB text budget and a 32 MiB file cap; encrypted PDFs,
  SVG/HTML rendering and ZIP extraction are out of scope.
- Interactive rebase and custom merge drivers are not supported.
