# Artifacts

Documents attached to an issue or a pull request, for plans, research, root-cause write-ups, reports, or interactive diagrams. Neither kind is related to Actions artifacts (`gh run download`).

## Issue artifacts

`gh issue artifact` attaches Markdown documents, HTML documents, and links to an issue. The feature is [generally available](https://github.blog/changelog/2026-12-10-issue-artifacts-ga/), though `gh` 2.108 still labels the command preview. HTML documents get a rendered preview with a source toggle. The command refuses pull requests (see below) and GitHub Enterprise Server.

```bash
gh issue artifact create 142 'docs/plan.md#Sign-in plan' diagram.html https://example.com/thread
gh issue artifact create 142 plan.md --attach ./flow.png   # plan.md references ./flow.png
gh issue artifact list 142 --json number,name,type
gh issue artifact view 142 2 --json body --jq .body
gh issue artifact edit 142 2 --body-file plan.md           # saves a new version
gh issue artifact download 142 --dir artifacts
```

Each artifact has a number on its issue; commands take that number or the artifact URL (`.../issues/142/artifacts/2`), because names aren't unique. `create` makes one artifact per argument: `.md` and other text files become documents, `.html`/`.htm` become HTML documents, and URLs become links. Use `--body` or `--body-file -` with `--name` for a single document from text, and `--type embedded_html` to make that an HTML document. `--attach` works only on Markdown documents. `edit` keeps the type, records history (`view --version N`, `edit --restore-version N`), and `delete` is permanent and needs `--yes` when `gh` can't prompt. When `create` exits 1 after partial success, its piped output has a status column per artifact: retry only the `failed` lines.

## Pull request artifacts

[Public preview](https://github.blog/changelog/2026-12-15-pull-request-artifacts-public-preview/): an Artifacts tab on the pull request, which each viewer enables under Feature preview. `gh` has no built-in command (GitHub's `github/gh-pr-artifact` extension is not installed), so use the [REST API](https://docs.github.com/en/rest/pulls/artifacts):

```bash
gh api repos/OWNER/REPO/pulls/123/artifacts?commit_oid=all --jq '.[] | "\(.number)\t\(.type)\t\(.name)"'
gh api repos/OWNER/REPO/pulls/123/artifacts/4 --jq .artifact.body
gh api -X PUT repos/OWNER/REPO/pulls/123/artifacts/verification-report -F body=@report.md -f commit_oid="$(git rev-parse HEAD)"
```

- `PUT` with a name creates your artifact of that name or replaces it. For HTML add `-f type=embedded_html` on every write; the type can't change.
- Without `commit_oid` the list shows artifacts for the current head, so pass the commit the report describes.
- `DELETE .../artifacts/<number>` removes one.
- Copilot code review publishes its overview as a pull request artifact.

## HTML documents

GitHub opens an HTML document as source; the reader has to click **Preview**. As of December 2026 the preview has limits that `gh` doesn't warn about ([reports](https://github.com/orgs/community/discussions/214960)):

- `<script>` elements don't run, so a page drawn by JavaScript comes up blank. Inline handlers such as `onclick` do run. Put the content in the HTML itself, and use `<details>` or CSS for simple interaction.
- If the page needs scripts, keep them inline and restart them from a handler at the end of `<body>`. The guard stops them running twice in a normal browser:

  ```html
  <script id="page">
  window.pageStarted = true;
  // page code
  </script>
  <img hidden alt="" src="data:," onerror="
    if (!window.pageStarted) {
      const copy = document.createElement('script');
      copy.textContent = document.getElementById('page').textContent;
      document.body.append(copy);
    }
    this.remove();
  ">
  ```

- External scripts, stylesheets, images and `fetch` are blocked. Inline the CSS and use `data:` URLs for images.
- Links inside the preview may not open, and `#hash` links can navigate the frame away. Handle in-page navigation in a click handler with `preventDefault()`.
- The panel is [at most 768px wide](https://github.com/orgs/community/discussions/210917), so the page needs a narrow layout.
- Keep the file under 1 MiB, the limit reported for pull request artifacts (not in the docs).

The viewer needs a signed-in browser, and `bodyHtml` from `gh issue artifact view` is a Markdown rendering that says nothing about the preview. If you can't open the preview, say so and ask the user to check it.
