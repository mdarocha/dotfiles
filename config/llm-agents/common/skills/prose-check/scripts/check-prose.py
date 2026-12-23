#!/usr/bin/env python3
"""Report stock AI words and phrases in Markdown or plain text.

Reads the given files, or stdin when there are none. Exits 0 when the text is
clean and 1 when it prints hits. Code, double-quoted text, and URLs are ignored,
so a text can name a phrase without using it.
"""

import argparse
import re
import sys
from pathlib import Path

# Words with a common technical meaning (unlock, essential, underscore) are left
# out: a hit has to be worth fixing every time.
STOCK_WORDS = [
    r"delv(?:e[sd]?|ing)",
    r"leverag(?:e[sd]?|ing)",
    r"showcas(?:e[sd]?|ing)",
    r"underscoring",
    r"seamless(?:ly)?",
    r"robust(?:ly|ness)?",
    r"meticulous(?:ly)?",
    r"crucial(?:ly)?",
    r"pivotal",
    r"tapestry",
    r"multifaceted",
    r"holistic(?:ally)?",
    r"ever-evolving",
    r"myriad",
    r"plethora",
]

STOCK_PHRASES = [
    r"(?:worth|important to) (?:noting|note)(?: that)?",
    r"it should be noted",
    r"(?:a|as) testament to",
    r"plays an? (?:key|vital|important) role",
    r"game[- ]changer",
    r"not (?:just|only)\b[^.;:\n]*,? but",
    r"great question",
    r"you(?:'|’)re absolutely right",
    r"i hope this helps",
]

TELLS = re.compile(
    r"\b(?:" + "|".join(STOCK_WORDS + STOCK_PHRASES).replace(" ", r"\s+") + r")\b",
    re.IGNORECASE,
)

IGNORED = re.compile(
    r"""
      ^[ \t]*(?P<fence>`{3,}|~{3,}).*?(?:^[ \t]*(?P=fence)|\Z)
    | (?P<ticks>`+)[^\n]*?(?P=ticks)
    | "[^"\n]*(?:\n[^"\n]+)?"
    | “[^”\n]*(?:\n[^”\n]+)?”
    | https?://[^\s)>]+
    """,
    re.VERBOSE | re.MULTILINE | re.DOTALL,
)


def mask(match):
    """Keep newlines so line numbers hold; NUL stops a phrase matching across the gap."""
    return re.sub(r"[^\n]", "\0", match[0])


def find_tells(text):
    prose = IGNORED.sub(mask, text)
    for match in TELLS.finditer(prose):
        yield prose.count("\n", 0, match.start()) + 1, " ".join(match[0].split())


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("files", nargs="*", type=Path, help="files to check (default: stdin)")
    files = parser.parse_args().files

    texts = [(path, path.read_text()) for path in files] or [("<stdin>", sys.stdin.read())]
    hits = [(name, line, tell) for name, text in texts for line, tell in find_tells(text)]

    for name, line, tell in hits:
        print(f"{name}:{line}: {tell}")
    sys.exit(1 if hits else 0)


if __name__ == "__main__":
    main()
