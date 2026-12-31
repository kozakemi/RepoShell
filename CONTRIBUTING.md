# Contributing to RepoShell

Thanks for helping. RepoShell is a native SwiftUI app with a bundled Linux
runtime, so a change can touch Swift, Objective-C, shell scripts, Python checks
and the terminal artifacts at once. Keep patches focused and describe the
verification you ran.

## Before you start

- Open an issue for a behaviour change or a new dependency so the approach can
  be discussed first.
- Do not commit `build/`, derived data, simulator screenshots you do not intend
  to publish, or anything under `Vendor/src/`.
- Never commit credentials, Keychain exports, SSH private keys or repository
  fixtures that contain personal data.

## Build

Requirements:

- Apple Silicon Mac with Xcode 26 or 27
- iOS 17.0 or later simulator, or a signed device
- `python3` for the repository checks

```sh
open RepoShell.xcodeproj
```

Select the `RepoShell` scheme and run. The first build downloads checksummed
terminal runtime artifacts; later builds reuse the local cache. To produce an
unsigned IPA:

```sh
./scripts/build-ipa.sh
```

## Test

```sh
./scripts/test.sh                    # full simulator suite, approved iPhone only
sh scripts/test-host-policies.sh     # macOS cache, credential and SSH trust checks
python3 scripts/check-localizations.py
```

`./scripts/test.sh` deliberately refuses to fall back to a personal device or to
create simulators. On CI it chooses an available iPhone; locally it uses the
approved simulator IDs baked into the script. To select the local iPhone 13
Pro Max with iOS 17.0, run

```sh
TEST_DESTINATION="platform=iOS Simulator,id=0733D6B9-92E0-4110-8713-CECAEF15975C" ./scripts/test.sh
```

To reproduce a single CI job locally, set `TEST_SUITE` to `unit`, `ui-files`
or `ui-workflows` before running `./scripts/test.sh`. The file group selects
specific preview and navigation tests. The workflow group runs all remaining
UI tests, including new cases. Use `TEST_DRY_RUN=1` to inspect the filters.

The Build IPA workflow runs these three jobs on iOS 26 alongside the device
archive. Documentation-only changes skip the macOS jobs. The archive job
uploads `RepoShell-untested-ipa` for one day. Only a successful full run
produces `RepoShell-unsigned-ipa` for 30 days. Failed test jobs retain their
diagnostics for seven days.

Manual runs default to `full`. Choose `build-only` to omit simulator testing,
or `ios17` to run the full suite on one temporary runner with iOS 17. The
latter attempts to install iOS 17.5 if necessary and fails if that runtime
is unavailable. It does not change the local simulator allowlist.

When you add behaviour, add a test next to the closest existing file in
`RepoShellTests/` or `RepoShellUITests/`. See [BENCHMARK.md](BENCHMARK.md) for the
current test inventory and the last recorded run.

## Code style

- Follow the surrounding Swift style: small value types, explicit names,
  `@MainActor` on UI state, no force unwrapping in new code.
- Keep user-visible strings in `RepoShell/Localizable.xcstrings` with both
  English and Simplified Chinese entries, and run the localization check.
- Do not edit the generated terminal runtime under `build/`; change the
  generation scripts under `scripts/` or the sources under `Prototypes/`/`Vendor/`.
- Update documentation when a user-visible flow changes: README, `docs/` site
  copy, and `CHANGELOG.md`.

## Pull requests

1. Branch from `develop` and keep the diff scoped to one concern.
2. Include the commands you ran and their result in the PR description.
3. Add a `CHANGELOG.md` entry under `## [Unreleased]` for user-visible changes.
4. Do not bump `MARKETING_VERSION` or `CURRENT_PROJECT_VERSION` in feature PRs;
   follow the iteration version rules in [PUBLISHING.md#versioning](PUBLISHING.md#versioning).
5. Link the issue the PR closes, if one exists.
6. Make sure CI passes; the unsigned IPA job runs the same checks.

## License

Contributions are accepted under the [GNU General Public License v3.0](LICENSE).
By submitting a pull request you confirm you have the right to license the
contribution under those terms.
