#!/usr/bin/env python3
"""Independently verify a downloaded MacCheck release without executing its contents.

Use on a development machine with Python 3. Native code-signature validation and DMG
mount checks run separately on macOS. These checks need no third-party packages.
"""
import argparse
import hashlib
import plistlib
import stat
import struct
from pathlib import Path
from zipfile import ZipFile

FILES = {"MacCheck-arm64.dmg", "MacCheck-universal.dmg", "MacCheck.app.zip", "maccheck-cli.sh"}
CPU = {0x01000007: "x86_64", 0x0100000C: "arm64"}
PREFIX = "MacCheck.app/Contents/"


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def check_macho(data):
    """Validate each 64-bit Mach-O slice and its declared deployment target."""
    magic, count = struct.unpack_from(">II", data)
    require((magic, count) == (0xCAFEBABE, 2), "Expected two Mach-O slices")
    seen = set()
    for index in range(count):
        cputype, _, offset, size, _ = struct.unpack_from(">IIIII", data, 8 + 20 * index)
        require(cputype in CPU and cputype not in seen, "Unexpected architecture")
        seen.add(cputype)
        require(size > 32 and offset + size <= len(data), "Invalid slice bounds")
        magic, arch, _, image_type, commands, command_bytes = struct.unpack_from("<6I", data, offset)
        require((magic, arch, image_type) == (0xFEEDFACF, cputype, 2), "Expected a 64-bit executable")
        pos = offset + 32
        end = pos + command_bytes
        require(end <= offset + size and commands < 4096, "Invalid command table")
        signed = False
        deployment = None
        for _ in range(commands):
            cmd, length = struct.unpack_from("<II", data, pos)
            require(length >= 8 and pos + length <= end, "Invalid load command size")
            if cmd == 0x32:  # LC_BUILD_VERSION
                platform, version = struct.unpack_from("<II", data, pos + 8)
                require(platform == 1, "Expected a macOS binary")
                deployment = version >> 16, (version >> 8) & 255, version & 255
            if cmd == 0x1D:  # LC_CODE_SIGNATURE
                signed = True
            pos += length
        require(pos == end and signed, "Missing signature or load commands")
        require(deployment == (13, 0, 0), f"Unexpected deployment target {deployment}")
        print(f"{CPU[cputype]} executable, minimum macOS 13.0, signature command present")


def verify(directory, version):
    manifest = (directory / "SHA256SUMS.txt").read_text(encoding="ascii").splitlines()
    require(len(manifest) == len(FILES), "Incomplete checksums")
    names = set()
    for line in manifest:
        expected, name = line.split("  ", 1)
        require(name in FILES and name not in names, "Unexpected manifest entry")
        names.add(name)
        file = directory / name
        require(file.is_file() and not file.is_symlink(), f"Missing {name}")
        content = file.read_bytes()
        require(hashlib.sha256(content).hexdigest() == expected, f"Checksum mismatch for {name}")
        if name.endswith(".dmg"):
            require(content[-512:-508] == b"koly", f"Missing UDIF trailer in {name}")
        if name.endswith(".sh"):
            require(content.startswith(b"#!/bin/bash\n"), "Missing Bash interpreter declaration")
            require(f'VERSION="{version}"\n'.encode() in content, "CLI version mismatch")
        print(f"{name} verified, {len(content):,} bytes")
    with ZipFile(directory / "MacCheck.app.zip") as archive:
        entries = archive.infolist()
        require(len(entries) == len(set(archive.namelist())) <= 100, "Unexpected ZIP entries")
        require(sum(e.file_size for e in entries) <= 128 * 1024 * 1024, "Oversized archive")
        for entry in entries:
            require(entry.filename.startswith("MacCheck.app/") and ".." not in entry.filename.split("/"),
                    "Unexpected ZIP path")
            require(not stat.S_ISLNK(entry.external_attr >> 16), "Unexpected symlink")
        require(archive.testzip() is None, "ZIP CRC error")
        info = plistlib.loads(archive.read(PREFIX + "Info.plist"))
        require(info["CFBundleIdentifier"] == "io.github.maximally0.MacCheck", "Bundle ID mismatch")
        require(info["CFBundleShortVersionString"] == version, "App version mismatch")
        require(info["LSMinimumSystemVersion"] == "13.0", "Unexpected minimum OS")
        for key in ("NSCameraUsageDescription", "NSMicrophoneUsageDescription"):
            require(info[key].strip(), f"Missing permission text for {key}")
        for name in ("LICENSE", "THIRD-PARTY-NOTICES.md", "PrivacyInfo.xcprivacy", "AppIcon.icns"):
            require(archive.getinfo(PREFIX + "Resources/" + name).file_size > 0, f"Missing {name}")
        binary = archive.getinfo(PREFIX + "MacOS/MacCheck")
        require((binary.external_attr >> 16) & 0o111, "Application is not executable")
        check_macho(archive.read(binary))
    print(f"MacCheck {version} distribution verified.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("version", help="Application version, e.g. 1.0.0")
    args = parser.parse_args()
    verify(args.directory, args.version)
