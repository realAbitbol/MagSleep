#!/usr/bin/env python3
"""Publishes the VirusTotal proof after a release: the README badge (between
the VT_BADGE markers) and the CHANGELOG proof line for the released version.

Called by .github/workflows/release.yml (the CI release flow) after the
release is published, instead of the old release.sh inline logic.

Usage: apply-vt-proof.py VERSION BADGE LABEL PERMALINK
  - BADGE is the URL-encoded shields.io value, or "" when the verdict is not
    "completed" (the README badge is then left untouched).
  - LABEL is the human verdict (e.g. "0 malicious / 75 engines").
  - PERMALINK is the VirusTotal results URL.
Both edits are idempotent: the CHANGELOG line replaces any existing proof line
in the version section instead of duplicating on re-runs.
"""

import re
import sys


def clean(value: str) -> str:
    """Strip CR/LF/control characters from a value printed into Markdown."""
    return "".join(ch for ch in value if ch >= " " and ch != "\x7f").strip()


def main() -> int:
    if len(sys.argv) < 5:
        print("usage: apply-vt-proof.py VERSION BADGE LABEL PERMALINK", file=sys.stderr)
        return 2
    version, badge, label, permalink = (clean(arg) for arg in sys.argv[1:5])

    if badge and not re.fullmatch(r"[A-Za-z0-9%._~-]+", badge):
        print("warning: invalid VirusTotal badge value — skipping README badge", file=sys.stderr)
        badge = ""
    if permalink and not re.fullmatch(r"https://[^\s()<>]+", permalink):
        print("warning: invalid VirusTotal permalink — omitting link", file=sys.stderr)
        permalink = ""
    if badge and not permalink:
        print("warning: missing VirusTotal permalink — skipping README badge", file=sys.stderr)
        badge = ""

    if badge:
        path = "README.md"
        s = open(path).read()
        start, end = "<!-- VT_BADGE -->", "<!-- /VT_BADGE -->"
        if start in s and end in s:
            i, j = s.index(start), s.index(end)
            line = (
                f"[![VirusTotal]"
                f"(https://img.shields.io/badge/VirusTotal-{badge}-4c1?logo=virustotal)"
                f"]({permalink})"
            )
            # Idempotent AND self-healing: an identical badge line is left in
            # place, and any different pre-existing badge line is replaced —
            # a re-run may carry a new permalink (a rebuilt DMG has a fresh
            # sha256), so badges must not stack between the markers.
            lines = s[i + len(start) : j].splitlines()
            if line in [ln for ln in lines if ln.startswith("[![VirusTotal]")]:
                print("README badge already present — skipping", file=sys.stderr)
            else:
                kept = [ln for ln in lines if not ln.startswith("[![VirusTotal]")]
                inner = "\n".join(kept + [line]).strip("\n")
                open(path, "w").write(s[: i + len(start)] + "\n" + inner + "\n" + s[j:])
        else:
            print("warning: VT_BADGE markers not found in README", file=sys.stderr)

    path = "CHANGELOG.md"
    s = open(path).read()
    hdr = f"## [{version}]"
    proof_label = f"[{label}]({permalink})" if permalink else label
    line = f"- VirusTotal scan of the DMG: {proof_label}"
    marker = "- VirusTotal scan of the DMG:"
    if hdr in s:
        i = s.index(hdr)
        j = s.find("\n## [", i + 1)
        if j == -1:
            j = len(s)
        section = s[i:j]
        lines = section.splitlines()
        replaced = False
        new_lines = []
        for ln in lines:
            if ln.startswith(marker):
                if not replaced:
                    new_lines.append(line)
                    replaced = True
                # Drop duplicate proof lines (e.g. from an older permalink).
            else:
                new_lines.append(ln)
        if not replaced:
            new_lines.append(line)
        # Normalize trailing blank lines: the slice ends before the next
        # "\n## [" heading, so one trailing newline yields one blank line
        # between this section and the next.
        while new_lines and not new_lines[-1].strip():
            new_lines.pop()
        new_section = "\n".join(new_lines) + "\n"
        new_s = s[:i] + new_section + s[j:]
        if new_s != s:
            open(path, "w").write(new_s)
        else:
            print("changelog proof line already present — skipping", file=sys.stderr)
    else:
        print(f"warning: no CHANGELOG section for [{version}]", file=sys.stderr)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
