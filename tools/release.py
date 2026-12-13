#!/usr/bin/env python3
"""Builds a release: bumps VERSION and writes the changelog from the commit messages.

  python tools/release.py --bump patch|minor|major|keep

Version scheme: major.minor (1.3 -> 1.4 -> ... ; major -> 2.0).
"patch" and "minor" both raise the second number.
"keep" uses VERSION as it is.

Changelog = the commit messages since the last tag, one line each.
Write them as "English || Deutsch" -> "- English / Deutsch".
GitHub's default texts ("Add files via upload", "Update X.lua", ...) and the bot's own
commits are skipped. If nothing is left, the line is "Small improvements and fixes".
- CHANGELOG.md      full history, newest on top
- RELEASE_NOTES.md  only this release - CurseForge shows this one
Writes version=X to GITHUB_OUTPUT.
"""
import argparse
import datetime
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "BagCompass"
FALLBACK = "- Small improvements and fixes / Kleine Verbesserungen und Fehlerbehebungen"

# GitHub's default commit texts and the workflows' own commits are not changelog lines
SKIP = re.compile(
    r"^(Add files via upload|Update \S+|Create \S+|Delete \S+|Rename .*|Merge .*|Revert .*|"
    r"Initial commit|Release .*|v?\d+(\.\d+)+( .*)?)$",
    re.I,
)


def read(name, default=""):
    p = os.path.join(ROOT, name)
    return open(p, encoding="utf-8").read().replace("\r\n", "\n") if os.path.exists(p) else default


def write(name, text):
    with open(os.path.join(ROOT, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True).stdout.strip()


def commit_notes():
    """Commit messages since the last tag -> changelog lines."""
    last = git("describe", "--tags", "--abbrev=0")
    lines, seen = [], set()
    for msg in git("log", "--reverse", "--no-merges", "--format=%s", f"{last}..HEAD" if last else "HEAD").splitlines():
        msg = msg.strip()
        if not msg or SKIP.match(msg) or msg.lower() in seen:
            continue
        seen.add(msg.lower())
        en, _, de = msg.partition("||")
        en, de = en.strip(), de.strip()
        lines.append(f"- {en} / {de}" if de else f"- {en}")
    return "\n".join(lines)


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

    changelog = read("CHANGELOG.md", f"# {NAME}\n")
    if a.bump == "keep" and f"## {version}" in changelog and read("RELEASE_NOTES.md").strip():
        pass  # section for this version was already written by hand
    else:
        notes = commit_notes() or FALLBACK
        section = f"## {version} ({datetime.date.today().isoformat()})\n\n{notes}\n"
        head, _, rest = changelog.partition("\n")
        write("CHANGELOG.md", head + "\n\n" + section + "\n" + rest.lstrip("\n"))
        write("RELEASE_NOTES.md", f"# {NAME} {version}\n\n{notes}\n")
        print(notes)
    write("VERSION", f"{version}\n")

    print(f"Release {version}")
    out = os.environ.get("GITHUB_OUTPUT")
    if out:
        with open(out, "a") as f:
            f.write(f"version={version}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
