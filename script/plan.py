"""Only edits to known documentation can skip Swift. All other changes run make ci."""
import os
import re
import subprocess
import sys

DOCS = {b"README.md", b"docs/design.md", b"docs/evidence.md", b"docs/proof.md",
        b"docs/references.md", b"docs/roadmap.md"}


def select(raw):
    fields = raw.split(b"\0")
    if not raw or fields[-1] or len(fields) % 2 != 1:
        return "ci"
    pairs = zip(fields[:-1:2], fields[1::2], strict=True)
    return "docs" if all(status == b"M" and path in DOCS for status, path in pairs) else "ci"


def plan(base):
    if not re.fullmatch(r"[a-f0-9]{40}", base):
        return "ci"
    try:
        diff = subprocess.check_output(
            ["git", "diff", "--name-status", "-z", "--no-ext-diff", "--no-textconv",
             "--no-renames", "--merge-base", base, "HEAD", "--"], timeout=30)
    except (OSError, subprocess.SubprocessError) as exc:
        print(f"Cannot determine changed paths ({exc}). Running full checks.", file=sys.stderr)
        return "ci"
    return select(diff)


if __name__ == "__main__":
    print(plan(os.environ.get("BASE_SHA", "")))
