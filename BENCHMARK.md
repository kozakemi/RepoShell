# Benchmark and test evidence

RepoShell is validated with a simulator test suite and a set of host-policy
regressions. There is no synthetic performance benchmark yet, so this page
records what is measured, how to reproduce it, and the latest validated run.
Numbers are only copied from a completed run; the suite size is counted from
the checked-in sources.

## Test inventory

Counted on 2026-11-30 from the working tree:

| Layer | Location | Size |
| --- | --- | --- |
| Unit tests | `RepoShellTests/` (54 files) | 416 `func test…` methods |
| UI tests | `RepoShellUITests/` (2 files) | 34 `func test…` methods |
| Host policy regressions | `scripts/test-host-policies.sh` | 11 checks |

The inventory is larger than the last full run below because tests were added
after 2026-11-17. Run the suite before quoting a pass count.

## Latest recorded full validation

From the 2026-11-17 QA round, recorded in the previous README:

- **362 unit tests and 2 UI gesture tests passed** on each of the
  iPhone 16 Pro (iOS 18.6) and iPhone Duo QA (iOS 27.2) simulators, with no
  failures or skips.
- **11/11 host policy regressions passed** on macOS (cache, credentials and SSH
  trust paths).
- The same round checked the unsigned Release IPA, offline dependencies,
  localization coverage and strict simulator signatures.

Simulator checks do not replace physical-device or third-party file-provider
acceptance.

## How to reproduce

```sh
# Full simulator suite (picks an approved iPhone simulator)
./scripts/test.sh

# Foundation policy regressions on macOS, no simulator
sh scripts/test-host-policies.sh

# Localization coverage
python3 scripts/check-localizations.py
```

The full suite needs Xcode 26 or 27 with an iOS 18+ simulator installed, plus
SwiftPM access to the package cache. CI runs the same commands on macOS; see
[`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml).

## What is not measured

Launch time, diff rendering latency, terminal throughput, memory high-water
marks and repository-size scaling are not benchmarked yet. This page does not
claim numbers for them; when a benchmark is added, state the device, OS,
repository fixture and percentile used.
