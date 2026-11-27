# Prebuilt libssh2 for RepoShell

These static archives combine libssh2 1.11.1 and OpenSSL 3.5.9 libcrypto for the libgit2 SSH transport. Each archive is also included in the corresponding `Clibgit2.xcframework` slice.

The device and simulator slices both target arm64 and iOS 18 or later.

```text
ios-arm64/lib/libssh2.a
ios-arm64-simulator/lib/libssh2.a
*/include/libssh2*.h
```

- `LICENSE-libssh2` — BSD-3-Clause
- `LICENSE-OpenSSL` — Apache-2.0

See the [corresponding source archives, checksums, and offline rebuild instructions](../git-sources/README.md).
