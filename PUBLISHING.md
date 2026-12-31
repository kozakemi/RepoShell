# Releasing RepoShell

`package.json` is a local developer entry point (`npm test`, `npm run build:ipa`);
the app itself is not published to npm. Releases are source tags, an unsigned
IPA artifact and the GitHub Pages showcase.

## Versioning

The app version lives in `RepoShell.xcodeproj/project.pbxproj` (single source of
truth for all targets):

- `MARKETING_VERSION` — user-visible version, currently `0.2.0`
- `CURRENT_PROJECT_VERSION` — monotonically increasing integer build number,
  currently `2` (never reset or reused for a different binary)

### Iteration version rules

RepoShell follows [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html)
(`MAJOR.MINOR.PATCH`) for `MARKETING_VERSION`, with annotated Git tags
`vMAJOR.MINOR.PATCH` (for example `v0.2.0`):

| Segment | When to bump | Examples |
| :--- | :--- | :--- |
| **`MAJOR`** (`X.0.0`) | Breaking changes to repository storage format, minimum iOS version drop that breaks existing supported users, or incompatible CLI/runtime contracts. | Raising deployment target or breaking existing local repo layout. |
| **`MINOR`** (`0.X.0`) | New user-visible features, substantial UI/UX workflows, or new integrations that remain backwards-compatible with existing repositories. | Console Extra Keys Bar, pinch-to-zoom preview, one-tap conflict resolution, Open Source Licenses screen. |
| **`PATCH`** (`0.0.X`) | Backwards-compatible bug fixes, localization fixes, test stabilization, or security/dependency patches with no major feature additions. | Fixing a crash, copy ambiguity, or wrong layout edge case. |
| **`CURRENT_PROJECT_VERSION`** | Always increment by `+1` for every new release build or upload (even if `MARKETING_VERSION` only changes by a patch). | `1 → 2 → 3`. |

Additional rules:

- **Pre-releases:** use `-beta.N` / `-rc.N` suffixes on tags (e.g. `v0.3.0-rc.1`)
  when validating risky runtime or storage changes before final release.
- **Sync locations:** every release bump must update all version declarations
  together in one commit:
  - `RepoShell.xcodeproj/project.pbxproj` (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`)
  - `package.json` (`version`)
  - `RepoShell/RepoListView.swift` (fallback version string)
  - `README.md`, `README.zh-CN.md`, `README.ja.md` (badge and footer)
  - `CHANGELOG.md` (move `## [Unreleased]` under `## [X.Y.Z] - YYYY-MM-DD`)
- **Tag immutability:** never force-move or reuse a published `vX.Y.Z` tag. If a
  tagged release has a defect, ship a new `PATCH` version and build number.
- **Release gates:** localization check (`scripts/check-localizations.py`),
  Alpine license notice check (`Prototypes/Ish/test_alpine_notices.py`), and
  unit tests must pass before tagging.

## Checklist

1. Start from a clean `develop`, run the checks:

   ```sh
   sh scripts/test-host-policies.sh
   python3 scripts/check-localizations.py
   ./scripts/test.sh
   ```

2. Move the `## [Unreleased]` entries in `CHANGELOG.md` under a dated version
   heading, then bump `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION` and
   `package.json`.
3. Build and smoke-test the unsigned IPA:

   ```sh
   ./scripts/build-ipa.sh
   ```

   The archive is written to `build/RepoShell.ipa`. Device installation requires
   your own signing certificate and provisioning profile.
4. Commit the version bump on `develop`, merge it into `main`, then tag and push:

   ```sh
   git switch main
   git merge --ff-only develop
   git tag -a v0.1.0 -m "RepoShell 0.1.0"
   git push origin main develop --follow-tags
   ```

5. Publish a GitHub Release for the tag. Attach the unsigned IPA if the license
   review allows it, and link the matching `CHANGELOG.md` section. Do not attach
   credentials, `.dSYM` bundles for a different build, or vendor source archives
   that are already pinned in `Vendor/`.
6. The showcase site is deployed by `.github/workflows/pages.yml` on every push
   that touches `docs/`. Enable **Settings → Pages → Source: GitHub Actions** once
   per repository; the workflow then publishes the site and prints its URL in the
   deployment summary. If you prefer no Actions, choose **Deploy from a branch**,
   pick the default branch and `/docs` as the folder; the site is static and
   `docs/.nojekyll` keeps Jekyll out of the way.

## Rollback

- **Site:** re-run the Pages workflow from the last good commit, or revert the
  offending commit on the default branch.
- **Release:** mark the GitHub Release as a pre-release or delete the tag and
  release together (`git push origin :refs/tags/vX.Y.Z`), then publish a fixed
  patch version. Never move a published tag in place; users and CI caches key on
  the tag name.
- **Version fields:** revert the `project.pbxproj` and `package.json` bump in a
  new commit and rebuild the IPA; do not reuse the old build number.

## Terminal source archives

After building the runtime on macOS, run these commands from the release checkout.
When changing runtime pins, refresh the package inventory and offline license
catalog before building the IPA.

```sh
python3 Prototypes/Ish/prepare.py
python3 scripts/alpine-sources.py generate
python3 scripts/alpine-sources.py notices
python3 -B -m unittest discover -s Prototypes/Ish -p test_alpine_notices.py
```

Review updated source trees and their license headers, including any new
subpackages or bundled components. Update FILES and EXTRA in
`scripts/alpine_notices.py` for new or moved texts. The notices command needs
network access on a cold cache. Review and commit Alpine-PACKAGES.txt,
Alpine-Notices.json and scripts/alpine-notices.sha256 together. The catalog
shares the main and template package lists only when identical.
It includes package license texts, authors files and selected source headers.
The dated C header index is supplemental. Its presence does not establish
every source author's identity. For alpine-keys and alpine-baselayout the
available inputs provide packaging credits without a separate copyright
statement. Do not assign copyright to a maintainer by inference.

The IPA build checks package identities, text hashes, additional notices inside
APKs and the exact bytes in the app bundle. The archive command re-extracts
the notices from verified sources and rejects differences. For releases run

```sh
python3 scripts/alpine-sources.py check
python3 scripts/alpine-sources.py archive
(cd build && shasum -a 256 -c Terminal-sources.tar.gz.sha256)
```

Attach `Terminal-sources.tar.gz` and its `.sha256` file to the matching
`v<MARKETING_VERSION>` GitHub release alongside the tagged RepoShell source.
Check the release page from Settings → Open Source Licenses before distribution.
The link requires a published release. Do not reuse a version tag for different inputs.

The archive command needs network access on a cold cache. It reads the pinned
rootfs databases and APK metadata, retrieves each main/aports recipe at its
recorded commit, and checks source files against the recipe's SHA-512 values.
It does not execute APKBUILD files. It handles the current v3.19 recipes only.
Review new recipes for additional inputs, scripts or changed syntax before release.
If a mirror lacks a distfile, put the exact file under
`build/alpine-inputs/<origin>/<commit>/` and rerun the check via `archive`.
Only use a successful run's output.

Extract the archive and run `shasum -a 256 -c SHA256SUMS` there. Each
`Alpine/<origin>/<commit>/` contains APKBUILD, local inputs and distfiles for
Alpine abuild. The two Git tar files contain the pinned iSH tree and embedding
project (including supervisor/ishsv.c). Place the extracted iSH tree under
`ish-embedding/third_party/ish` for the embedding build. The archive also
includes RepoShell's runtime modifications. Use the matching RepoShell release
for the complete app, SwiftTerm, Git library sources and Xcode build instructions.
