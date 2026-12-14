#!/bin/sh
# Run the full suite or one TEST_SUITE on an available iPhone simulator.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export PATH="$DEVELOPER_DIR/usr/bin:$PATH"

# Pin local testing to the approved iPhone devices; never fall back to a user's device.
export TEST_DESTINATION="${TEST_DESTINATION:-}"
export CI="${CI:-}"
destination="$(xcrun simctl list devices available --json | python3 -c '
import json, os, sys
approved = ["C988D252-4B3D-4DFB-9653-38E737A81620", "DD384552-1034-494F-971A-FA5C976ED634", "0733D6B9-92E0-4110-8713-CECAEF15975C"]
protected = "28474273-D7E2-4599-9D76-43642D39CB22"
groups = json.load(sys.stdin)["devices"]
devices = [d for group in groups.values() for d in group if d.get("isAvailable")]
known = {d["udid"]: d for d in devices}
ci = os.environ.get("CI", "").lower() == "true"
request = os.environ.get("TEST_DESTINATION", "")
if request:
    parts = dict(part.strip().split("=", 1) for part in request.split(",") if "=" in part)
    uid = parts.get("id", "")
    if parts.get("platform") != "iOS Simulator" or uid not in known or uid == protected or (not ci and uid not in approved):
        sys.exit("Use an explicit available iOS Simulator UDID. For local tests, use one of: " + ", ".join(approved))
else:
    uid = None if ci else next((uid for uid in approved if uid in known), None)
    if uid is None and ci:
        major = os.environ.get("TEST_IOS_MAJOR", "")
        choices = [(tuple(map(int, runtime.split("iOS-")[1].split("-"))), d)
                   for runtime, group in groups.items() if ".iOS-" in runtime
                   for d in group if d.get("isAvailable") and d["name"].startswith("iPhone") and d["udid"] != protected]
        choices = [(version, d) for version, d in choices if not major or str(version[0]) == major]
        if not choices:
            sys.exit("No available iPhone for requested iOS major: " + major)
        preferred = "iPhone 15 Pro" if major == "17" else "iPhone 16 Pro"
        def rank(pair):
            version, device = pair
            name = device["name"]
            return (version, name.startswith(preferred), name == preferred, name.endswith(" Pro"), name)
        version, device = max(choices, key=rank)
        print("Selected", device["name"], version, file=sys.stderr)
        uid = device["udid"]
    if uid is None:
        sys.exit("No approved simulator is available. Report this; do not create or clone a device.")
print("platform=iOS Simulator,id=" + uid)
')"

# Keep the second UI group complementary so new tests run by default.
set --
case "${TEST_SUITE:-all}" in
  all) ;;
  unit) set -- -only-testing:RepoShellTests ;;
  ui-files|ui-workflows)
    filter=only
    if [ "$TEST_SUITE" = ui-workflows ]; then
      filter=skip
      set -- -skip-testing:RepoShellTests
    fi
    while IFS= read -r method; do
      set -- "$@" "-$filter-testing:RepoShellUITests/PagingGestureTests/$method"
    done <<'METHODS'
testDeepFolderReturnsToTheFirstLevelInOneTap
testDeepFileReturnsToTheFirstLevelToo
testFileOpenedFromSearchAlsoReturnsToTheFirstLevel
testMarkdownStartsBelowTheNavigationBar
testLongSourceScrollsWithLineNumbers
testMarkdownSourceAndRenderedSwitchFromTheNavigationBar
testFileMenuOffersFindCopyShareAndEncoding
testFindInFileOpensTheSystemFindBarForSourceAndMarkdown
testLineNumbersToggleLivesInTheMenuAndHidesWhileMarkdownIsRendered
testRelativeMarkdownLinkOpensTheFileInTheApp
testRelativeMarkdownLinkToANestedFileOffersTheWayBackToTheTopLevel
testPageAnchorLinkScrollsToTheHeading
testWebLinkOpensTheInAppBrowserAndDoneComesBack
testRelativeLinkInAnOldVersionOpensThatVersionOfTheLinkedFile
testScriptLinkIsPlainTextAndDoesNothing
testBlameShowsCodeBlocksAndViewCommitOpensAndReturns
testFileHistoryListsTheCommitFirstWithTheExplanationUnderneath
METHODS
    ;;
  *) echo "Unknown TEST_SUITE: $TEST_SUITE" >&2; exit 2 ;;
esac

if [ "${TEST_DRY_RUN:-0}" = "1" ]; then
  printf '%s\n' "$destination${*:+ $*}"
  exit 0
fi

# Different simulator runtimes thin Assets.car differently. Sharing a product
# directory can let Xcode reuse CodeResources after relinking the asset catalog.
# Keep each approved destination's build/signing cache separate; no device clones.
device_id="${destination##*id=}"
derived_data="${TEST_DERIVED_DATA:-$root/build/TestDerivedData-$device_id}"

xcodebuild \
  -project "$root/RepoShell.xcodeproj" \
  -scheme RepoShell \
  -destination "$destination" \
  -derivedDataPath "$derived_data" \
  -parallel-testing-enabled NO \
  -maximum-concurrent-test-simulator-destinations 1 \
  "$@" test
