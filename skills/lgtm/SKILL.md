---
name: lgtm
description: >-
  Final pre-merge pass on a PR, branch or uncommitted diff: runs the repo's build checks and the
  security-audit, dont-reinvent-the-wheel, architecture-audit, code-review and taste skills plus
  the repo's own rules in parallel, then applies the strongest fixes in one pass. Use when the
  user asks for final checks, a pre-merge review or "is this PR ready".
argument-hint: "[pr-number | branch | git-ref]"
---

# LGTM

## 1. Scope

The target is `$ARGUMENTS`: a PR number, a branch or ref, or, when empty, the current branch's
open PR, else `<default-branch>...HEAD` plus uncommitted changes. List the changed files once.
Empty diff: stop and say so.

## 2. Run every check in parallel

Launch all of these in one message, each in its own fresh context, all report-only:

| Check | How |
|---|---|
| build | one background shell command: the repo's own typecheck, lint, unused-code, circular-dependency check and the tests of the changed files, each run even when another fails |
| security | `security-audit` skill, args `<scope> --ci` |
| reuse | `dont-reinvent-the-wheel` skill: anything the diff adds that already exists |
| architecture | `architecture-audit` skill, audit step only |
| correctness | `code-review` skill, `<target> high`, no `--comment` or `--fix` |
| taste | `taste` skill, as an open request to propose refactors, comment pass included |
| repo rules | an agent that checks the diff against the repo's own rules (CLAUDE.md, AGENTS.md, rule folders, READMEs near the changed files) |

Give each agent only the scope and the changed files: no summary of the change and no view on
what is safe. Each returns its findings as `severity | file:line | claim | fix`, or none.

## 3. Apply the strongest fixes

When every check has returned:

1. Merge duplicates: same place and claim is one finding, at the higher severity.
2. Fix, in one pass, what an attacker, a user or the build would hit: failing build checks,
   security findings Medium and above, correctness bugs, duplicated code and broken repo rules.
   Apply taste proposals and nits only when they are clear wins, low-value comments included.
   Read the cited code before each fix and skip any finding the code shows is wrong.
3. Re-run the build checks.

## 4. Report

One short list: what was fixed (`file:line`, one line each), what was left and why, and the build
check result. Then offer to commit.
