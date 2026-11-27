#!/bin/sh
# Verify the vendored Git dependency files. Rebuild locally if the framework is missing.
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
if [ ! -d Vendor/static-libgit2/Clibgit2.xcframework ]; then
  exec "$root/scripts/build-libgit2.sh"
fi
shasum -a 256 -c Vendor/git-sources/PREBUILT-SHA256SUMS
