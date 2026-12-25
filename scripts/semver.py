"""Compute a stable release tag. This script never writes to Git."""
import argparse
import re
import subprocess
import sys

STABLE = re.compile(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")


def parse(tag):
    match = STABLE.fullmatch(tag)
    if not match:
        raise ValueError("Expected a stable tag such as v1.2.3")
    return tuple(map(int, match.groups()))


def classify(messages):
    bump = None
    for message in messages:
        if not message.strip():
            continue
        header = message.strip().splitlines()[0]
        if re.match(r"^[\w-]+(?:\([^)]+\))?!: ", header) or re.search(
            r"^BREAKING[ -]CHANGE: ", message, re.MULTILINE
        ):
            return "major"
        if re.match(r"^feat(?:\([^)]+\))?: ", header):
            bump = "minor"
        elif not bump and re.match(r"^(fix|perf)(?:\([^)]+\))?: ", header):
            bump = "patch"
    if not bump:
        raise ValueError("No releasable commits. Choose an explicit bump to override.")
    return bump


def next_tag(base, bump):
    numbers = list(parse(base))
    position = ["major", "minor", "patch"].index(bump)
    numbers[position] += 1
    numbers[position + 1:] = [0] * (2 - position)
    return "v" + ".".join(map(str, numbers))


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def propose(bump, base=None):
    if not base or bump == "auto":
        if git("rev-parse", "--is-shallow-repository") == "true":
            raise ValueError("Fetch full history and tags first.")
    if not base:
        tags = git("tag", "--merged", "HEAD").splitlines()
        base = max((t for t in tags if STABLE.fullmatch(t)), key=parse, default=None)
    if base:
        parse(base)
    if bump == "auto":
        revs = f"refs/tags/{base}..HEAD" if base else "HEAD"
        bump = classify(git("log", "--format=%B%x00", revs, "--").split("\x00\n"))
    return next_tag(base or "v0.0.0", bump)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bump", choices=["auto", "major", "minor", "patch"])
    parser.add_argument("--base", help="Stable vX.Y.Z tag. Defaults to the highest reachable release.")
    args = parser.parse_args()
    try:
        print(propose(args.bump, args.base))
    except (ValueError, subprocess.CalledProcessError) as exc:
        sys.exit(str(exc))
