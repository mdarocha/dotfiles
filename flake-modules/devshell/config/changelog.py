"""Prints what changed between the changelog manifests of two generations.

The manifests are written by config/changelog.
"""

import difflib
import json
import re
import sys
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import UTC, datetime
from os.path import commonprefix
from pathlib import Path

from rich.console import Console
from rich.style import Style
from rich.text import Text

ADDED = ("+", "green")
REMOVED = ("-", "red")
CHANGED = ("~", "yellow")

SHORT_REV_LENGTH = 7
MAX_DIFF_LINES = 8
MAX_DETAIL_WIDTH = 28
PIPED_WIDTH = 120

# Rebuilds move store paths and versions without changing the configuration.
STORE_PATH = re.compile(r"/nix/store/[0-9a-z]{32}-([^/\s\"'\\:]+?)(?:-\d[^/\s\"'\\:]*)?(?=[/\s\"'\\:]|$)")
REPO_FILE = re.compile(r"(.+) \([0-9a-z]{8}\)")
FORGE = re.compile(r"https://(github\.com|codeberg\.org|gitlab\.[^/]+)/")
TAGGED_URL = re.compile(
    r"(https://(?:github\.com|gitlab\.[^/]+)/[^/]+(?:/[^/]+)+?)(?:/-)?"
    r"/(?:releases/tag|releases|blob|raw)/(?:refs/tags/)?([^/]+)(?:/.*)?"
)

console = Console(highlight=False, width=None if sys.stdout.isatty() else PIPED_WIDTH)


@dataclass
class Entry:
    kind: tuple
    name: str
    detail: Text
    links: list = field(default_factory=list)
    url: str | None = None
    description: str | None = None


def load(path):
    return json.loads(STORE_PATH.sub(r"<\1>", path.read_text()))


def change_kind(old, new):
    if old is None:
        return ADDED
    return REMOVED if new is None else CHANGED


def print_title(title, count):
    console.print(Text.assemble("\n", (title, "bold cyan"), (f" ({count})", "dim")))


def print_entries(title, entries):
    if not entries:
        return

    print_title(title, len(entries))
    name_width = max(len(entry.name) for entry in entries)
    detail_width = min(max(entry.detail.cell_len for entry in entries), MAX_DETAIL_WIDTH)

    for entry in entries:
        marker, color = entry.kind
        line = Text.assemble("  ", (marker, f"bold {color}"), " ", (entry.name, Style(bold=True, link=entry.url)))
        line.append(" " * (name_width - len(entry.name) + 2))
        line.append_text(entry.detail)

        # Hyperlinks are lost outside a terminal, so spell the addresses out there.
        if console.is_terminal:
            line.append(" " * (max(detail_width - entry.detail.cell_len, 0) + 2))
            for index, (label, address) in enumerate(entry.links):
                line.append(" · " if index else "", "dim")
                line.append(label, Style(color="blue", underline=True, link=address))
        if entry.description:
            line.append(f"  {entry.description}", "dim")
        if not console.is_terminal:
            for label, address in entry.links:
                line.append(f"\n      {label}: {address}")

        console.print(line, soft_wrap=True)


def transition(old, new):
    """Highlights the part of `new` that differs, starting at a component boundary."""
    shared = re.match(r"(.*[.\-])?", commonprefix([old, new])).end()
    return Text.assemble((old, "dim"), (" → ", "dim"), new[:shared], (new[shared:], "bold green"))


def compare_url(repository, old, new):
    if not repository or not old or not new or old == new or not FORGE.match(repository):
        return None

    base = repository.rstrip("/").removesuffix(".git")
    separator = "/-/compare" if base.startswith("https://gitlab.") else "/compare"
    return f"{base}{separator}/{old.removeprefix('refs/tags/')}...{new.removeprefix('refs/tags/')}"


def input_label(locked):
    date = datetime.fromtimestamp(locked["lastModified"], UTC).date()
    return f"{locked.get('rev', '')[:SHORT_REV_LENGTH]} ({date})"


def input_entry(name, old, new):
    locked = new or old
    repository = f"https://github.com/{locked['owner']}/{locked['repo']}" if locked["type"] == "github" else None
    url = compare_url(repository, old.get("rev"), new.get("rev")) if old and new else None

    if url:
        links = [("changes", url)]
    else:
        links = [("repository", repository)] if repository else []

    detail = transition(input_label(old), input_label(new)) if old and new else Text(input_label(locked))
    return Entry(change_kind(old, new), name, detail, links, repository)


def package_links(old, new):
    package = new or old
    links = [("changelog", package["changelog"])] if package["changelog"] else []

    if old and new:
        url = compare_url(new["repository"], old["rev"], new["rev"])
        tags = [TAGGED_URL.fullmatch(side["changelog"] or "") for side in (old, new)]
        if not url and all(tags):
            url = compare_url(tags[1][1], tags[0][2], tags[1][2])
        if url:
            links.append(("changes", url))

    if not links and package["homepage"]:
        links.append(("homepage", package["homepage"]))

    return links


def package_entry(name, old, new):
    package = new or old
    links = package_links(old, new)

    if old and new:
        # Plugins built from a branch can keep a constant version such as `scm-5`.
        key = "rev" if old["version"] == new["version"] else "version"
        before, after = (side[key][:SHORT_REV_LENGTH] if key == "rev" else side[key] for side in (old, new))
        return Entry(CHANGED, name, transition(before, after), links, package["homepage"])

    detail = Text(package["version"])
    return Entry(change_kind(old, new), name, detail, links, package["homepage"], package["description"])


def package_changed(old, new):
    if not old or not new or old["version"] != new["version"]:
        return True

    return bool(old["rev"] and new["rev"] and old["rev"] != new["rev"])


def changed_entries(old, new, make_entry, is_changed):
    return [
        make_entry(name, old.get(name), new.get(name))
        for name in sorted(old.keys() | new.keys(), key=str.casefold)
        if is_changed(old.get(name), new.get(name))
    ]


def merge_definitions(values):
    if len(values) == 1:
        return values[0]
    if all(isinstance(value, list) for value in values):
        return [item for value in values for item in value]
    if all(isinstance(value, str) for value in values):
        return "\n".join(values)
    return values


def show(value):
    return value if isinstance(value, str) and value else json.dumps(value, ensure_ascii=False)


def summarize(value):
    text = show(value)
    if repo_file := REPO_FILE.fullmatch(text):
        return repo_file[1]

    first, *rest = text.splitlines()
    return f"{first} … ({len(rest) + 1} lines)" if rest else first


def fit(text, indent):
    line = Text(text)
    line.truncate(max(console.width - indent, 20), overflow="ellipsis")
    return line


def diff_lines(old, new):
    old_lines, new_lines = (
        [show(item) for item in value] if isinstance(value, list) else show(value).splitlines()
        for value in (old, new)
    )
    changes = difflib.unified_diff(old_lines, new_lines, n=0, lineterm="")
    return [line for line in list(changes)[2:] if not line.startswith("@@")]


def describe_change(old, new, width):
    """Returns the change on one line, or None when it needs a diff."""
    old_file, new_file = (REPO_FILE.fullmatch(show(value)) for value in (old, new))
    if old_file and new_file and old_file[1] == new_file[1]:
        return Text.assemble((new_file[1], "dim"), " contents changed")

    if isinstance(old, list) and isinstance(new, list):
        return None

    if "\n" not in show(old) + show(new):
        inline = Text.assemble((show(old), "red"), (" → ", "dim"), (show(new), "green"))
        return inline if inline.cell_len <= width else None

    lines = diff_lines(old, new)
    if len(lines) <= MAX_DIFF_LINES:
        return None

    added = sum(line.startswith("+") for line in lines)
    return Text.assemble((f"+{added}", "green"), " ", (f"-{len(lines) - added}", "red"), " lines")


def print_option(kind, names, old, new):
    marker, color = kind
    header = Text.assemble("  ", (marker, f"bold {color}"), " ", (names[0], "bold"))
    if len(names) > 1:
        header.append(f" and {len(names) - 1} more", "dim")
    header.append("  ")

    if kind is not CHANGED:
        header.append_text(fit(summarize(new if kind is ADDED else old), header.cell_len))
        console.print(header, soft_wrap=True)
        return

    description = describe_change(old, new, console.width - header.cell_len)
    if description:
        console.print(Text.assemble(header, description), soft_wrap=True)
        return

    console.print(header, soft_wrap=True)
    lines = diff_lines(old, new)
    for line in lines[:MAX_DIFF_LINES]:
        text = fit(f"{line[0]} {line[1:]}", 6)
        text.stylize("green" if line.startswith("+") else "red")
        console.print(Text.assemble("      ", text), soft_wrap=True)
    if len(lines) > MAX_DIFF_LINES:
        console.print(Text(f"      … {len(lines) - MAX_DIFF_LINES} more", "dim"))


def print_options(old_options, new_options):
    # One edited file often reaches several options, such as a skill linked into every agent.
    groups = defaultdict(list)

    # Files are usually derived from another option, so let that one name the group.
    for name in sorted(old_options.keys() | new_options.keys(), key=lambda name: (name.startswith("home."), name)):
        kind = change_kind(old_options.get(name), new_options.get(name))
        old, new = (merge_definitions(side[name]) if name in side else None for side in (old_options, new_options))
        if kind is CHANGED and old == new:
            continue

        shared = kind is CHANGED and REPO_FILE.fullmatch(show(new))
        groups[(show(old), show(new)) if shared else name].append((kind, name, old, new))

    if not groups:
        return

    print_title("Options", sum(map(len, groups.values())))
    for group in groups.values():
        kind, _, old, new = group[0]
        print_option(kind, [name for _, name, _, _ in group], old, new)


def main():
    old_path, new_path = map(Path, sys.argv[1:])

    console.print("\n📋 [bold]Changelog[/bold]")
    if not old_path.exists():
        console.print("  The previous generation has no manifest to compare with. The next apply will show changes.")
        return

    old, new = load(old_path), load(new_path)
    if old == new:
        console.print("  No changes.")
        return

    print_entries("Flake inputs", changed_entries(old["inputs"], new["inputs"], input_entry, lambda a, b: a != b))
    print_entries("Packages", changed_entries(old["packages"], new["packages"], package_entry, package_changed))
    print_options(old["options"], new["options"])


main()
