#!/bin/sh
# Foundation policy regressions on macOS. Never boots or selects a simulator.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
output="$root/build/HostPolicyTests"
mkdir -p "$output/tmp" "$output/ModuleCache"
export TMPDIR="$output/tmp/"
frameworks="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/Library/Frameworks"
libraries="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/usr/lib"
xcrun --sdk macosx swiftc -D HOST_POLICY_TEST -module-cache-path "$output/ModuleCache" \
  -F "$frameworks" -I "$libraries" -L "$libraries" \
  -Xlinker -rpath -Xlinker "$frameworks" -Xlinker -rpath -Xlinker "$libraries" \
  "$root/RepoShell/RenderedGitCache.swift" "$root/RepoShell/TerminalSSHTrust.swift" \
  "$root/RepoShell/TerminalGitCredentials.swift" "$root/RepoShell/Accounts.swift" \
  "$root/RepoShell/SSHKeys.swift" "$root/RepoShell/KeychainStore.swift" \
  "$root/RepoShellTests/RenderedGitCacheTests.swift" "$root/RepoShellTests/TerminalSSHTrustTests.swift" \
  "$root/RepoShellTests/TerminalGitCredentialTests.swift" \
  "$root/Prototypes/Host/main.swift" -o "$output/policy-tests"
"$output/policy-tests"
GITLING_HOST_POLICY_BINARY="$output/policy-tests" python3 -m unittest discover \
  -s "$root/Prototypes/Host" -p 'test_ssh_trust.py'
