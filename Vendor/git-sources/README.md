# Git dependency sources and offline rebuild

These upstream source archives correspond to the prebuilt iOS device and simulator libraries in [static-libgit2](../static-libgit2) and [libssh2](../libssh2).

| Source archive | Upstream | License |
| --- | --- | --- |
| [libgit2-1.8.7.tar.gz](libgit2-1.8.7.tar.gz) | [Official v1.8.7 tag archive](https://codeload.github.com/libgit2/libgit2/tar.gz/refs/tags/v1.8.7) | [GPLv2 with linking exception and bundled dependency licenses](../static-libgit2/COPYING) |
| [libssh2-1.11.1.tar.gz](libssh2-1.11.1.tar.gz) | [Official 1.11.1 release archive](https://libssh2.org/download/libssh2-1.11.1.tar.gz) | [BSD-3-Clause](../libssh2/LICENSE-libssh2) |
| [openssl-3.5.9.tar.gz](openssl-3.5.9.tar.gz) | [Official 3.5.9 release archive](https://github.com/openssl/openssl/releases/download/openssl-3.5.9/openssl-3.5.9.tar.gz) | [Apache-2.0](../libssh2/LICENSE-OpenSSL) |

From the repository root on an Apple Silicon Mac with Xcode, CMake, Perl and Make installed:

```sh
# Verify the source archives and the published prebuilt files.
(cd Vendor/git-sources && shasum -a 256 -c SHA256SUMS)
shasum -a 256 -c Vendor/git-sources/PREBUILT-SHA256SUMS

# Rebuild both slices entirely from the checked-in source archives.
./scripts/build-libgit2.sh
```

The normal Xcode and IPA builds use the shipped XCFramework. The rebuild script verifies the source checksums before extraction and applies the [iOS SecureTransport patch](libgit2-ios-securetransport.patch). It targets arm64 and iOS 18.0, builds libssh2 against static OpenSSL libcrypto, and combines both with libgit2. Git HTTPS uses Apple's SecureTransport. The script writes the new prebuilt SHA-256 manifest and copies upstream license texts into the app resources.

The published archives were built with Xcode 27.2 (27B52) and CMake 4.5.1. The prebuilt manifest identifies the files shipped with this repository. Rebuilds with a different toolchain may produce different bytes.

When redistributing the XCFramework outside this repository, include the corresponding source archives, patch, licenses and [rebuild script](../../scripts/build-libgit2.sh) alongside the binary download.
