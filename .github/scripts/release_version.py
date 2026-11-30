"""Choose an Android release version from the pubspec baseline and Git tags."""

import argparse
from pathlib import Path
import re
import subprocess
import sys


VERSION = re.compile(r"v(\d+)\.(\d+)\.(\d+)")


def stable_versions(tags):
    return [tuple(map(int, match.groups())) for tag in tags
            if (match := VERSION.fullmatch(tag))]


def choose_version(baseline, tags, commit_tags):
    """Respect explicit version bumps, advance old baselines, skip reruns."""
    published = stable_versions(commit_tags)
    if published:
        return ".".join(map(str, max(published))), False
    latest = max(stable_versions(tags), default=None)
    selected = baseline
    if latest is not None and baseline <= latest:
        selected = (latest[0], latest[1], latest[2] + 1)
    return ".".join(map(str, selected)), True


def git_tags(*arguments):
    return subprocess.check_output(
        ["git", "tag", *arguments], text=True,
    ).splitlines()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pubspec", default="pubspec.yaml")
    parser.add_argument("--commit", default="HEAD")
    args = parser.parse_args()
    match = re.search(r"^version:\s*(\d+)\.(\d+)\.(\d+)(?:\+\d+)?\s*$",
                      Path(args.pubspec).read_text(), re.MULTILINE)
    if not match:
        parser.error("pubspec.yaml must declare version: X.Y.Z or X.Y.Z+BUILD")
    version, publish = choose_version(
        tuple(map(int, match.groups())), git_tags("--list"),
        git_tags("--points-at", args.commit),
    )
    print(f"version={version}")
    print(f"publish={str(publish).lower()}")
    message = f"Publishing v{version}" if publish else f"Commit already tagged v{version}; skipping publication"
    print(message, file=sys.stderr)


if __name__ == "__main__":
    main()
