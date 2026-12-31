# Changelog

All notable changes to RepoShell are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-31

### Added

- **Versioning rules:** formalized SemVer iteration rules, build number
  monotonicity, sync checklist, tag immutability, and release gates in
  `PUBLISHING.md` (referenced from `CONTRIBUTING.md`).
- **Home screen (`RepoListView`):** `@SceneStorage` selection restoration for
  iPad split views, quick `Sort & Filter` menu (`Name` / `Changes First`,
  `Changes Only`), changed-count header capsule, context menus (`Fetch`, `Copy
  Remote URL`, `Refresh Status`, `Delete`), initial-load indicator, and native
  iOS 26/27 bottom/vertical toolbar integration.
- **Branch & status workflows:** interactive top-left branch switcher pill with
  ahead/behind badges and `Checkout Remote Branch` submenu; inline `Pull` /
  `Push` buttons on Status; per-repository commit draft persistence; keyboard
  toolbar `Commit` action; discoverable `Stage All & Commit`; section header
  counts; larger `40×40pt` stage/unstage hit targets with haptic feedback; and
  clean-repository auto-hide for the empty commit composer.
- **Diff & file browser:** translucent semantic diff backgrounds, collapsible
  single-file diff headers, `Wrap Lines` toggle, 80,000-character truncation
  banner, toolbar `Stage`/`Unstage` in `DiffPage`, file type SF Symbol icons,
  Git status badges, floating clipboard paste/move bar, `New Folder`/`New File`
  actions, and left-aligned priority-truncated clickable breadcrumbs (`A › … › Y › Z`).
- **Console Extra Keys Bar:** single-row scrollable `inputAccessoryView` with
  `ESC`, `TAB`, one-shot `CTRL` latch, arrow keys with hold-repeat, and common
  symbols, synced to terminal themes and Dynamic Type.
- **Inspection & conflict resolution:** compact single-row Blame block headers
  with relative age-heatmap bars; lossless `GitClient.conflictBlobData` /
  `writeConflictBlob` enabling one-tap `Use Ours` / `Use Theirs`; adaptive
  single-row history search filters; dense `CommitGraph` dot/stroke scaling.
- **Commit detail:** top-right `…` actions menu (copy message, subject, short
  hash, full hash), merge-commit parent switcher, total `+N / −M` diff summary,
  in-page changed-file filter, expandable `+N` ref menu on commit history rows,
  cached `CommitGraph` rows, and linear-history separators with unpushed/merge
  indicators.
- **Text & Markdown preview zoom:** pinch-to-zoom (`60%–250%`), menu
  `[ A− | 100% | A+ ]` controls, `⌘=` / `⌘-` / `⌘0` shortcuts, and auto-hiding
  zoom percentage HUD persisted alongside Dynamic Type.
- **Open-source licensing & terminal consent:** in-app Open Source Licenses
  screen, bundled Alpine/iSH/SwiftTerm/Marked license notices, and verification
  tooling (`scripts/alpine-sources.py`, `scripts/alpine_notices.py`,
  `Prototypes/Ish/test_alpine_notices.py`).
- **Localization:** complete `en`, `zh-Hans`, and `ja` translations across all
  new UI strings.

### Changed

- Converted Rename File from a medium `.sheet` into a compact native `.alert`.
- Clarified terminal startup/error copy (`"Preparing offline shell…"`,
  `"Could not prepare the offline terminal."`, `"正在暂停终端…"`).
- Distinguished Console toolbar `^C` interrupt and `keyboard.chevron.compact.down`
  icons from the session-ended banner.
- Added confirmation dialogs when removing SSH keys or accounts in Settings.

### Fixed

- Removed duplicate `"Upstream"` label under the Upstream section in
  `BranchSettingsPage` by relabeling the picker `"Remote Branch"`.
- Fixed `Stage All & Commit` sequencing so commit runs after staging finishes.
- Fixed clipboard bar label collisions with UI tests and localized ternary
  button/alert strings.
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
