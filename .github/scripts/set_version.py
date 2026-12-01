#!/usr/bin/env python3
"""Stamp a version into the Godot project and export presets.

Usage: set_version.py <version> <build_number>
  version       semver, optionally with a suffix: 0.2.0, 0.2.0-rc.1, 0.2.0-dev.42+abc1234
  build_number  monotonically increasing integer (Android versionCode, macOS build)

Fields that must be purely numeric (macOS short version, Windows file version)
get the numeric x.y.z core; display fields get the full version string.
"""
import re
import sys
from pathlib import Path

GAME = Path(__file__).resolve().parents[2] / "game"


def set_key(text: str, section: str, key: str, value: str) -> str:
    """Set key=value inside [section], adding the key if it's missing."""
    pattern = re.compile(r"(^\[" + re.escape(section) + r"\]\n)(.*?)(?=^\[|\Z)", re.S | re.M)
    m = pattern.search(text)
    if not m:
        raise SystemExit(f"section [{section}] not found")
    body = m.group(2)
    line = f"{key}={value}\n"
    key_re = re.compile(r"^" + re.escape(key) + r"=.*\n", re.M)
    body = key_re.sub(line, body, count=1) if key_re.search(body) else line + body
    return text[: m.start(2)] + body + text[m.end(2):]


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    version, build = sys.argv[1], int(sys.argv[2])
    core = re.match(r"^(\d+)\.(\d+)\.(\d+)", version)
    if not core or build < 1:
        raise SystemExit(f"bad version/build: {version} {build}")
    numeric = ".".join(core.groups())

    project = GAME / "project.godot"
    p = project.read_text()
    p = set_key(p, "application", "config/version", f'"{version}"')
    project.write_text(p)

    presets = GAME / "export_presets.cfg"
    t = presets.read_text()
    names = dict(re.findall(r'^\[(preset\.\d+)\]\n\nname="([^"]+)"', t, re.M))
    for sec, name in names.items():
        opts = sec + ".options"
        if name == "macOS":
            t = set_key(t, opts, "application/short_version", f'"{numeric}"')
            t = set_key(t, opts, "application/version", f'"{build}"')
        elif name == "Windows":
            t = set_key(t, opts, "application/file_version", f'"{numeric}.0"')
            t = set_key(t, opts, "application/product_version", f'"{numeric}.0"')
        elif name == "Android":
            t = set_key(t, opts, "version/code", str(build))
            t = set_key(t, opts, "version/name", f'"{version}"')
    presets.write_text(t)
    print(f"version {version} (numeric {numeric}, build {build}) -> {sorted(names.values())}")


if __name__ == "__main__":
    main()
