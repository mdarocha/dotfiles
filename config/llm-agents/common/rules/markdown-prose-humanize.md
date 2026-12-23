---
name: markdown-prose-humanize
description: "Run a prose-check pass over prose just added to a doc file"
condition: ["(?m)\\S"]
question: >-
  Answer yes unless this text is working material only another AI agent reads. Agent-only material:
  `local://` notes, plans, research or result reports handed between agents, task context, and chunked
  batch/work files under scratch directories such as `.work/`. Everything else is for a human and gets yes:
  READMEs, docs, reports, data lists, checklists, skill/command/rule/AGENTS.md files, and PR, issue, or commit text,
  including drafts of those in `/tmp` or `local://pr-*` files. When unsure, answer yes.
scope: ["tool:edit", "tool:write", "tool:ast_edit"]
interruptMode: never
globs:
  - "*.{md,mdx,markdown,txt}"
---

You just wrote or edited prose in a doc file. Load the `prose-check` skill (skip if already
loaded this session) and run it over the lines you added or changed, now, in this same turn.
Finish with the skill's `scripts/check-prose.py` on the file, and fix its hits in those lines.
If nothing in it needs fixing, say so and move on; plain prose stays as it is.
