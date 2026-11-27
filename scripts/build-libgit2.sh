#!/bin/sh
# Rebuild the arm64 iOS device and simulator archives from vendored sources.
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
sources="$root/Vendor/git-sources"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export PATH="/opt/homebrew/bin:$DEVELOPER_DIR/usr/bin:$PATH"
export LC_ALL=C
jobs="$(sysctl -n hw.ncpu)"
deployment_target=18.0

(cd "$sources" && shasum -a 256 -c SHA256SUMS)
mkdir -p "$root/build"
work="$(mktemp -d "$root/build/git-dependencies.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

git_source="$work/libgit2-1.8.7"
ssh_source="$work/libssh2-1.11.1"
ssl_source="$work/openssl-3.5.9"
for source in "$git_source" "$ssh_source" "$ssl_source"; do
  tar -xzf "$sources/${source##*/}.tar.gz" -C "$work"
done
patch -d "$git_source" -p1 < "$sources/libgit2-ios-securetransport.patch"

stage="$work/output"
framework="$stage/Vendor/static-libgit2/Clibgit2.xcframework"
ssh_vendor="$stage/Vendor/libssh2"
licenses="$stage/RepoShell/ThirdPartyLicenses"
mkdir -p "$stage/Vendor/static-libgit2" "$ssh_vendor" "$licenses"
cp "$git_source/COPYING" "$stage/Vendor/static-libgit2/COPYING"
cp "$ssh_source/COPYING" "$ssh_vendor/LICENSE-libssh2"
cp "$ssl_source/LICENSE.txt" "$ssh_vendor/LICENSE-OpenSSL"
cp "$git_source/COPYING" "$licenses/libgit2-COPYING.txt"
cp "$ssh_source/COPYING" "$licenses/libssh2-LICENSE.txt"
cp "$ssl_source/LICENSE.txt" "$licenses/OpenSSL-LICENSE.txt"

configure_ios() {
  # Keep pkg-config from selecting host libraries during the iOS cross-build.
  PKG_CONFIG_PATH= PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" cmake "$@" \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT="$sysroot" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$deployment_target" \
    -DCMAKE_FIND_ROOT_PATH="$sysroot" \
    -DCMAKE_FRAMEWORK_PATH="$sysroot/System/Library/Frameworks" \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
    -DPKG_CONFIG_USE_CMAKE_PREFIX_PATH=OFF \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_LIBDIR=lib \
    -DBUILD_SHARED_LIBS=OFF
}

build_one() {
  sdk="$1"
  slice="$2"
  openssl_target="$3"
  min_version_flag="$4"
  sysroot="$(xcrun --sdk "$sdk" --show-sdk-path)"
  prefix="$work/$sdk"
  ssl_build="$prefix/openssl"
  ssh_install="$prefix/libssh2-install"
  git_install="$prefix/libgit2-install"
  ssh_slice="$ssh_vendor/$slice"
  mkdir -p "$ssl_build" "$ssh_slice/include" "$ssh_slice/lib"

  (
    cd "$ssl_build"
    perl "$ssl_source/Configure" "$openssl_target" "$min_version_flag=$deployment_target" \
      --prefix=/usr --openssldir=/etc/ssl no-shared no-tests no-apps no-module
    make -j"$jobs" build_libs
    make install_dev DESTDIR="$prefix/openssl-install"
  )
  ssl_install="$prefix/openssl-install/usr"

  configure_ios -S "$ssh_source" -B "$prefix/libssh2" \
    -DCMAKE_INSTALL_PREFIX="$ssh_install" \
    -DBUILD_STATIC_LIBS=ON -DBUILD_EXAMPLES=OFF -DBUILD_TESTING=OFF \
    -DCRYPTO_BACKEND=OpenSSL \
    -DOPENSSL_INCLUDE_DIR="$ssl_install/include" \
    -DOPENSSL_CRYPTO_LIBRARY="$ssl_install/lib/libcrypto.a" \
    -DOPENSSL_SSL_LIBRARY="$ssl_install/lib/libssl.a"
  cmake --build "$prefix/libssh2" --parallel "$jobs"
  cmake --install "$prefix/libssh2"

  cp "$ssh_install"/include/libssh2*.h "$ssh_slice/include/"
  cat > "$ssh_slice/include/module.modulemap" <<'MAP'
module CSSH {
    header "libssh2.h"
    header "libssh2_sftp.h"
    header "libssh2_publickey.h"
    export *
}
MAP
  libtool -static -o "$ssh_slice/lib/libssh2.a" \
    "$ssh_install/lib/libssh2.a" "$ssl_install/lib/libcrypto.a"

  configure_ios -S "$git_source" -B "$prefix/libgit2" \
    -DCMAKE_INSTALL_PREFIX="$git_install" \
    -DBUILD_TESTS=OFF -DBUILD_CLI=OFF -DBUILD_EXAMPLES=OFF \
    -DUSE_SSH=libssh2 \
    -DLIBSSH2_INCLUDE_DIR="$ssh_slice/include" \
    -DLIBSSH2_LIBRARY="$ssh_slice/lib/libssh2.a" \
    -DUSE_HTTPS=SecureTransport \
    -DUSE_HTTP_PARSER=builtin -DREGEX_BACKEND=builtin -DUSE_BUNDLED_ZLIB=OFF
  cmake --build "$prefix/libgit2" --parallel "$jobs"
  cmake --install "$prefix/libgit2"

  mkdir -p "$prefix/combined"
  libtool -static -o "$prefix/combined/libgit2.a" \
    "$git_install/lib/libgit2.a" "$ssh_slice/lib/libssh2.a"
  cat > "$git_install/include/module.modulemap" <<'MAP'
module Clibgit2 {
    header "git2.h"
    export *
    link "z"
    link "iconv"
    link framework "Security"
    link framework "CoreFoundation"
}
MAP
}

build_one iphoneos ios-arm64 ios64-xcrun -miphoneos-version-min
build_one iphonesimulator ios-arm64-simulator iossimulator-arm64-xcrun -mios-simulator-version-min

xcodebuild -create-xcframework \
  -library "$work/iphoneos/combined/libgit2.a" -headers "$work/iphoneos/libgit2-install/include" \
  -library "$work/iphonesimulator/combined/libgit2.a" -headers "$work/iphonesimulator/libgit2-install/include" \
  -output "$framework"
for slice_path in "$framework"/ios-arm64*; do
  mkdir -p "$slice_path/Modules"
  cp "$slice_path/Headers/module.modulemap" "$slice_path/Modules/module.modulemap"
done

# Build both slices before replacing any of the prebuilt files.
(
  cd "$stage"
  find Vendor/static-libgit2/Clibgit2.xcframework Vendor/libssh2 RepoShell/ThirdPartyLicenses \
    -type f -print | sort | while IFS= read -r file; do
      shasum -a 256 "$file" || exit 1
    done
  shasum -a 256 Vendor/static-libgit2/COPYING
) > "$work/PREBUILT-SHA256SUMS"
(
  cd "$stage"
  shasum -a 256 -c "$work/PREBUILT-SHA256SUMS"
)

for directory in Vendor/static-libgit2/Clibgit2.xcframework \
  Vendor/libssh2/ios-arm64 Vendor/libssh2/ios-arm64-simulator; do
  rm -rf "$root/$directory"
  mv "$stage/$directory" "$root/$directory"
done
cp "$stage/Vendor/static-libgit2/COPYING" "$root/Vendor/static-libgit2/"
cp "$ssh_vendor/LICENSE-libssh2" "$ssh_vendor/LICENSE-OpenSSL" "$root/Vendor/libssh2/"
mkdir -p "$root/RepoShell/ThirdPartyLicenses"
cp "$licenses"/*.txt "$root/RepoShell/ThirdPartyLicenses/"
mv "$work/PREBUILT-SHA256SUMS" "$sources/"
echo "Installed $root/Vendor/static-libgit2/Clibgit2.xcframework"
