# Pull request

## What changed

<!-- One or two sentences. Link the issue with "Fixes #123" when applicable. -->

## Why

<!-- The user-visible problem or the failure this prevents. -->

## Verification

<!-- List the exact commands and their result. -->

- [ ] `./scripts/test.sh`
- [ ] `sh scripts/test-host-policies.sh`
- [ ] `python3 scripts/check-localizations.py`
- [ ] Screenshots for UI changes (light and dark, iPhone and iPad if affected)

## Checklist

- [ ] Diff is scoped to one concern.
- [ ] New behaviour has a test.
- [ ] User-visible strings are localized in English and Simplified Chinese.
- [ ] `CHANGELOG.md` has an entry under `## [Unreleased]`.
- [ ] No credentials, private repository data or `build/` output is included.
- [ ] Documentation and the `docs/` showcase are updated if the flow changed.
