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
- iOS 18.0 or later simulator, or a signed device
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
approved simulator IDs baked into the script.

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
4. Link the issue the PR closes, if one exists.
5. Make sure CI passes; the unsigned IPA job runs the same checks.

## Security

Do not open a public issue for a vulnerability. Follow [SECURITY.md](SECURITY.md).

## License

Contributions are accepted under the [GNU General Public License v3.0](LICENSE).
By submitting a pull request you confirm you have the right to license the
contribution under those terms.
