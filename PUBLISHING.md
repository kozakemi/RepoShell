# Releasing RepoShell

`package.json` is a local developer entry point (`npm test`, `npm run build:ipa`);
the app itself is not published to npm. Releases are source tags, an unsigned
IPA artifact and the GitHub Pages showcase.

## Versioning

The app version lives in `RepoShell.xcodeproj/project.pbxproj`:

- `MARKETING_VERSION` — user-visible version, currently `0.1.0`
- `CURRENT_PROJECT_VERSION` — build number, incremented for every upload

Use SemVer for `MARKETING_VERSION` and keep `package.json` `version` in sync.
Tags are `vMAJOR.MINOR.PATCH`, for example `v0.1.0`.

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
