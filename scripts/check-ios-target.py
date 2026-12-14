"""Check deployment metadata in the shipped dependencies and built products."""
import argparse
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
TARGET = "17.0"


def check_binary(path, exact=False):
    output = subprocess.check_output(["xcrun", "otool", "-l", str(path)], text=True)
    versions = set(re.findall(r"^\s*minos\s+([\d.]+)", output, re.MULTILINE))
    if not versions or (exact and versions != {TARGET}) or any(
        tuple(map(int, v.split("."))) > tuple(map(int, TARGET.split("."))) for v in versions
    ):
        raise ValueError(f"{path.name}: unexpected minimum OS {versions}, expected {TARGET}")
    print(path.name, sorted(versions))


def check_ipa():
    with zipfile.ZipFile(ROOT / "build/RepoShell.ipa") as archive, tempfile.TemporaryDirectory() as tmp:
        for bundle in ("Payload/RepoShell.app", "Payload/RepoShell.app/PlugIns/RepoShellFileProvider.appex"):
            info = plistlib.loads(archive.read(f"{bundle}/Info.plist"))
            if info["MinimumOSVersion"] != TARGET:
                raise ValueError(f"{bundle}: MinimumOSVersion is {info['MinimumOSVersion']}")
            binary = Path(tmp) / Path(bundle).stem
            binary.write_bytes(archive.read(f"{bundle}/{info['CFBundleExecutable']}"))
            check_binary(binary, exact=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--simulator", action="store_true")
    args = parser.parse_args()
    platform = "iphonesimulator" if args.simulator else "iphoneos"
    check_binary(ROOT / f"build/terminal-runtime/{platform}/libRepoShellIsh.a")
    if args.simulator:
        return
    for arch in ("ios-arm64", "ios-arm64-simulator"):
        check_binary(ROOT / f"Vendor/libssh2/{arch}/lib/libssh2.a")
        check_binary(ROOT / f"Vendor/static-libgit2/Clibgit2.xcframework/{arch}/libgit2.a")
    for package in ("SwiftTerm", "static-libgit2"):
        manifest = (ROOT / f"Vendor/{package}/Package.swift").read_text()
        if not any(token in manifest for token in (f'.iOS("{TARGET}")', f'.iOS(.v{TARGET.split(".")[0]})')):
            raise ValueError(f"{package}: expected iOS {TARGET}")
    check_ipa()


if __name__ == "__main__":
    main()
