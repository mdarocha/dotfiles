#!/usr/bin/env python3
"""Report the AI writing tells that a fixed pattern can find in Markdown or plain text.

Reads the given files, or stdin when there are none. Prints one
`file:line: tell: excerpt` per hit and exits 1, or 0 without hits. Code,
double-quoted text, and URLs are ignored, so a text can name a phrase without
using it.
"""

import argparse
import re
import sys
from itertools import groupby
from pathlib import Path

# Words with a common technical meaning (unlock, essential, harness, underscore)
# appear only inside a phrase that rules that meaning out.
PATTERNS = {
    "stock word": [
        r"delv(?:e[sd]?|ing)",
        r"leverag(?:e[sd]?|ing)",
        r"showcas(?:e[sd]?|ing)",
        r"bolster(?:s|ed|ing)?",
        r"garner(?:s|ed|ing)?",
        r"foster(?:s|ed|ing)?",
        r"elevat(?:es?|ing)",
        r"embark(?:s|ed|ing)?",
        r"empower(?:s|ed|ing|ment)?",
        r"streamlin(?:e[sd]?|ing)",
        r"supercharg(?:e[sd]?|ing)",
        r"seamless(?:ly)?",
        r"robust(?:ly|ness)?",
        r"meticulous(?:ly)?",
        r"crucial(?:ly)?",
        r"pivotal",
        r"paramount",
        r"intricate(?:ly)?",
        r"intricacies",
        r"interplay",
        r"tapestry",
        r"testament",
        r"multifaceted",
        r"nuanced",
        r"profound(?:ly)?",
        r"holistic(?:ally)?",
        r"vibrant",
        r"bustling",
        r"commendable",
        r"transformative",
        r"groundbreaking",
        r"cutting-edge",
        r"ever-(?:evolving|changing|growing)",
        r"fast-paced",
        r"realm",
        r"myriad",
        r"plethora",
        r"synerg(?:y|ies|istic)",
        r"game[-\s]chang(?:er|ers|ing)",
    ],
    "contrast framing": [
        r"not (?:just|only|merely|simply)\b[^.;:!?]{1,120}?\bbut\b",
        (
            r"(?:is|was|are|were)(?: not|n['’]t) (?:just|only|merely|simply|about)\b"
            r"[^.;:!?]{1,120}?[,;:.—–-]+ ?(?:it|this|that|they)(?:['’]s|['’]re| is| was| are| were)"
        ),
        r"(?:it|this|that)(?:['’]s| is) not [^.,;:!?]{1,60}[,;—–]+ ?(?:it|this|that)(?:['’]s| is)\b",
        r"(?:less|more) about [^.,;:!?]{1,60} (?:and more|than) about",
        r"no [\w-]+, no [\w-]+,? (?:and )?no [\w-]+",
    ],
    "run-up": [
        r"let['’]s (?:dive|dig|explore|unpack|break (?:it|this|that) down|take a (?:closer )?look)",
        r"here(?:['’]s| is) (?:the (?:thing|catch|twist|kicker|deal)|why (?:it|this|that) matters)",
        r"here(?:['’]s| is) what (?:you need to know|matters)",
        r"the (?:punchline|kicker|takeaway|bottom line) is",
        r"that(?:['’]s| is) the (?:whole|entire) (?:point|game)",
        r"at the end of the day",
        r"when it comes to",
        r"in today['’]s [^.,;:!?]{0,40}(?:world|landscape|age|era)",
    ],
    "filler": [
        r"(?:worth|important to) (?:not(?:e|ing)|mention(?:ing)?|remember(?:ing)?)",
        r"(?:it|this) should be noted",
        r"(?:keep|bear) in mind that",
        r"needless to say",
        r"in order to",
        r"due to the fact that",
        r"to be (?:honest|clear|fair),",
        r"let me be clear",
    ],
    "inflated significance": [
        r"(?:play(?:s|ed|ing)?|ha(?:s|ve|d)) an? (?:key|vital|critical|important|significant|central) role",
        r"mark(?:s|ed|ing)? an? (?:\w+ )?(?:moment|milestone|turning point|shift)",
        r"(?:unlock|harness)(?:s|es|ed|ing)? the (?:\w+ )?(?:power|potential)",
        r"(?:rich|storied) (?:history|heritage)",
        r"(?:nestled|in the heart) (?:in|of)",
        r"hidden gem",
        r"paradigm shift",
        r"take[sn]? [^.,;:!?]{1,40} to the next level",
        r"despite these challenges",
        r"challenges remain",
        r"(?:only time will tell|it remains to be seen)",
    ],
    "vague association": [
        r"(?:broader|wider|larger) (?:trends?|ecosystem|landscape|context|movement)",
    ],
    "avoids is/has": [
        r"(?:serve[sd]?|stands?|stood) as an?",
        r"boast(?:s|ed|ing)?",
    ],
    "trailing -ing": [
        (
            r"(?<=,) (?:thereby |thus |further )?"
            r"(?:highlight|underscor|underlin|emphasi[sz]|showcas|demonstrat|reflect|signall?"
            r"|cement|solidify|illustrat)ing (?:the|its|their|how|that|an?|our)"
        ),
    ],
    "sales language": [
        r"(?:it )?just works",
        r"batteries[-\s]included",
        r"(?:zero|no)[-\s]config",
        r"first-class citizens?",
        r"blazing(?:ly)?[-\s]fast",
        r"effortless(?:ly)?",
        r"state-of-the-art",
        r"best-in-class",
        r"world-class",
        r"next-generation",
    ],
    "unsourced authority": [
        r"(?:experts|observers|critics|researchers|analysts|many|some people) (?:agree|argue|say|believe|think|have noted)",
        r"(?:studies|research|industry reports) (?:shows?|suggests?|indicates?)",
        r"it is widely (?:known|believed|accepted|regarded)",
    ],
    "chat residue": [
        r"(?:great|good|excellent) (?:question|catch|point)[!.,]",
        r"you(?:['’]re| are) (?:absolutely |completely |totally )?right[!.,]",
        r"i hope (?:this|that|it) helps",
        r"let me know if",
        r"(?:feel free|don['’]t hesitate) to",
        r"happy to help",
        r"as (?:an ai|a (?:large )?language model)",
        r"(?:as of|up to) my (?:last|latest|knowledge) (?:update|training|cutoff)",
    ],
    "describes the document": [
        (
            r"this (?:section|document|page|guide|article|chapter|readme) (?:will )?"
            r"(?:explain|describe|cover|outline|provide|discuss|explore|detail|walk)(?:e?s)?"
        ),
    ],
}

# Reported only at the start of a sentence.
OPENERS = [
    "additionally",
    "moreover",
    "furthermore",
    "notably",
    "importantly",
    "ultimately",
    "overall",
    "in conclusion",
    "in summary",
    "in essence",
    "that said",
    "honestly",
    "certainly",
    "absolutely",
]

SENTENCE_START = r"(?:\A(?:\s*(?:[-*+>]|\d+[.)])\s)?\s*|(?<=[.!?])\s+)"

MAX_DASHES = 1
MIN_REPEATS = 3
MAX_EXCERPT = 80
ARTICLES = {"the", "a", "an"}

CODE = re.compile(
    r"^[ \t]*(?P<fence>`{3,}|~{3,}).*?(?:^[ \t]*(?P=fence)|\Z)|(?P<ticks>`+)[^\n]*?(?P=ticks)",
    re.MULTILINE | re.DOTALL,
)
# A quotation may wrap onto one more line of hard-wrapped text.
QUOTES_AND_URLS = re.compile(r'"[^"\n]*(?:\n[^"\n]+)?"|“[^”\n]*(?:\n[^”\n]+)?”|https?://[^\s)>]+')

BLOCK_START = re.compile(r"\s*(?:[-*+]\s|\d+[.)]\s|#+\s|>|\|)")
LIST_ITEM = re.compile(r"\s*(?:[-*+]|\d+[.)])\s+(?P<bold>\*\*|__)?")
HEADING = re.compile(r"\s*#+\s")
DASH = re.compile(r"—|(?<=\s)(?:–|--)(?=\s)")
SENTENCE = re.compile(r"(?:\A|(?<=[.!?])\s+)\s*([A-Z][\w'’]*)")


def compile_tell(patterns):
    """Let every space in a pattern match a line wrap."""
    return re.compile(
        r"(?<!\w)(?:" + "|".join(patterns).replace(" ", r"\s+") + r")(?!\w)", re.IGNORECASE
    )


TELLS = {tell: compile_tell(patterns) for tell, patterns in PATTERNS.items()} | {
    "stock opener": re.compile(
        SENTENCE_START + r"(?:" + "|".join(OPENERS).replace(" ", r"\s+") + r"),", re.IGNORECASE
    ),
    "question stack": re.compile(r"[^.?!]+\?\s+[A-Z][^.?!]*\?"),
}


def mask(match):
    """Keep offsets and line numbers; NUL stops a phrase matching across the gap."""
    return re.sub(r"[^\n]", "\0", match[0])


def blocks(prose):
    """Yield (offset, text) per paragraph, list item, heading, or table row."""
    start = offset = 0
    after_heading = False

    for line in prose.splitlines(keepends=True):
        if not line.strip() or BLOCK_START.match(line) or after_heading:
            if prose[start:offset].strip():
                yield start, prose[start:offset]
            start = offset

        after_heading = bool(HEADING.match(line))
        offset += len(line)

    if prose[start:].strip():
        yield start, prose[start:]


def repeated_openers(block):
    for word, run in groupby(SENTENCE.finditer(block), key=lambda match: match[1].lower()):
        run = list(run)
        if word not in ARTICLES and len(run) >= MIN_REPEATS:
            yield run[0].start(1), run[-1].end(1)


def bold_lists(prose):
    """Yield the span of the first item of each list whose items all start bold."""
    items, offset = [], 0

    for line in [*prose.splitlines(keepends=True), "end"]:
        if item := LIST_ITEM.match(line):
            items.append((offset, offset + len(line), item["bold"]))
        elif line.strip() and not line[0].isspace():
            if len(items) >= MIN_REPEATS and all(bold for _, _, bold in items):
                yield items[0][:2]
            items = []
        offset += len(line)


def mixed_quotes(text):
    """Polish quotation marks („ ”) are correct as they are, so ” alone is no hit."""
    curly = re.search("[“‘’]", text)
    if curly and re.search("[\"']", text):
        yield curly.span()


def find_tells(text):
    """Yield (start, end, tell) for every hit, as offsets into `text`."""
    without_code = CODE.sub(mask, text)
    prose = QUOTES_AND_URLS.sub(mask, without_code)

    for offset, block in blocks(prose):
        for tell, pattern in TELLS.items():
            for match in pattern.finditer(block):
                yield offset + match.start(), offset + match.end(), tell

        dashes = list(DASH.finditer(block))
        if len(dashes) > MAX_DASHES:
            yield offset + dashes[0].start(), offset + dashes[-1].end(), "dashes as connector"

        for start, end in repeated_openers(block):
            yield offset + start, offset + end, "repeated opener"

    for start, end in bold_lists(prose):
        yield start, end, "bold on every list item"

    for start, end in mixed_quotes(without_code):
        yield start, end, "curly quotes mixed with straight"


def excerpt(text):
    words = " ".join(text.split())
    return words if len(words) <= MAX_EXCERPT else words[: MAX_EXCERPT - 3] + "..."


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("files", nargs="*", type=Path, help="files to check (default: stdin)")
    files = parser.parse_args().files

    clean = True
    for name, text in [(f, f.read_text()) for f in files] or [("<stdin>", sys.stdin.read())]:
        for start, end, tell in sorted(find_tells(text)):
            # A match can begin on the line break before the tell.
            start = end - len(text[start:end].lstrip())
            line = text.count("\n", 0, start) + 1
            print(f"{name}:{line}: {tell}: {excerpt(text[start:end])}")
            clean = False

    sys.exit(0 if clean else 1)


if __name__ == "__main__":
    main()
