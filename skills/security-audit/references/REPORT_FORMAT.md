# Report format

- **Critical/High**: full write-up — severity with the critic's reasoning, source → sink trace with
  file:line, repro (`curl`, job payload, crafted URL, or `postMessage`
  probe), fix, and the test path (or **unconfirmed by test** and why).
- **Medium/Low**: trace and repro optional.
- No empty sections, methodology narration, or passing-check paragraphs.
- No attacker relevance → not a Low; one-line note or drop.
- Critic-cleared candidates appear only in the appendix.
- Glyphs: 🔴 Critical · 🟠 High · 🟡 Medium · ⚪ Low. Tag the package in a mixed repo.

File: `.security-audit/<scope-slug>-<YYYY-MM-DD>.md` (manifest basename for
`@manifest`, branch name for an empty scope).

```markdown
Threat model derived this run — needs owner review: THREAT_MODEL.md   <- only if unconfirmed by the owner

🟠 1 High · 🟡 1 Medium · ⚪ 2 Low                  <- found severities only, or "No findings."

🟠 **High — <claim>** — `file:line`
<full write-up>

🟡 **Medium — <claim>** — `file:line`. <impact>. Fix: <fix>.

<details><summary>⚪ 2 low-severity findings</summary>

- **<claim>** — `file:line` — fix: <fix>
</details>

## Cleared candidates

- <candidate> — cleared by <file:line> <reason>
```

## CI report (`--ci`)

Returned to the caller, no file. Fixed skeleton, nothing else:

```markdown
🟡 1 Medium · ⚪ 2 Low                              <- verdict line, found severities only

🟠 **High — <claim>** — `file:line`
<full write-up, without the test path>

🟡 **Medium — <claim>** — `file:line`. <impact>. Fix: <fix>.   <- max 3 sentences

<details><summary>⚪ 2 low-severity findings</summary>

- **<claim>** — `file:line` — fix: <fix>            <- exactly one line each
</details>
```

- No findings → return exactly "No findings." and nothing else.
- When the caller can post inline PR comments, post one for every Medium and above; its report
  entry then shrinks to one line ending in "(see inline comment)". Never repeat the detail in both.
- Critic-cleared candidates are working notes: drop them. No cleared-candidates appendix or
  equivalent section.
- A threat model drafted this run → add "Threat model derived this run (no THREAT_MODEL.md)." after
  the verdict line.
- Budget: the whole report fits in ~15 lines, Critical/High write-ups excluded.
