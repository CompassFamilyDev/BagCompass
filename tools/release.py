#!/usr/bin/env python3
"""Builds a release: bumps VERSION, writes the changelog, empties UNRELEASED.md.

  python tools/release.py --bump patch|minor|major|keep

Version scheme: major.minor (1.3 -> 1.4 -> ... ; major -> 2.0).
"patch" and "minor" both raise the second number.
"keep" uses VERSION as it is (for the first run when VERSION is already right).
- CHANGELOG.md      full history, newest on top
- RELEASE_NOTES.md  only this release - CurseForge shows this one
Writes version=X.Y.Z to GITHUB_OUTPUT.
"""
import argparse
import datetime
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEMPLATE = """<!--
Write what changed since the last release, one line per change, English first:
- Fixed X / X behoben
This file is emptied automatically when a release is built.
-->
"""


def read(name, default=""):
    p = os.path.join(ROOT, name)
    return open(p, encoding="utf-8").read().replace("\r\n", "\n") if os.path.exists(p) else default


def write(name, text):
    with open(os.path.join(ROOT, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bump", choices=["patch", "minor", "major", "keep"], default="patch")
    a = ap.parse_args()

    parts = [int(x) for x in read("VERSION", "1.0").strip().split(".")]
    major, minor = parts[0], (parts[1] if len(parts) > 1 else 0)
    if a.bump == "major":
        major, minor = major + 1, 0
    elif a.bump in ("minor", "patch"):
        minor += 1
    version = f"{major}.{minor}"

    changelog = read("CHANGELOG.md", "# BagCompass\n")
    notes = re.sub(r"<!--.*?-->", "", read("UNRELEASED.md"), flags=re.S).strip()
    if a.bump == "keep" and not notes:
        # VERSION is already set and the section is already written by hand
        notes = ""
        if f"## {version}" not in changelog or not read("RELEASE_NOTES.md").strip():
            print("keep: CHANGELOG.md has no section for", version)
            return 1
    elif not notes:
        print("Nothing to release: UNRELEASED.md is empty.")
        return 1
    else:
        section = f"## {version} ({datetime.date.today().isoformat()})\n\n{notes}\n"
        head, _, rest = changelog.partition("\n")
        write("CHANGELOG.md", head + "\n\n" + section + "\n" + rest.lstrip("\n"))
        write("RELEASE_NOTES.md", f"# BagCompass {version}\n\n{notes}\n")
        write("UNRELEASED.md", TEMPLATE)
    write("VERSION", f"{version}\n")

    print(f"Release {version}")
    out = os.environ.get("GITHUB_OUTPUT")
    if out:
        with open(out, "a") as f:
            f.write(f"version={version}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
