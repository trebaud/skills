---
name: handoff
description: >-
  Takes one task from input to reviewed code in a fresh mori worktree, then stops for approval
  before any PR. Input is a spec file, a short description or a link to a task in a task
  management app (ClickUp, Linear, Jira, GitHub issue). Use when the user says "handoff",
  "implement this task", "take this ticket" or gives a task link and wants it built.
argument-hint: "<spec-file | description | task-url>"
---

# Handoff

Implement `$ARGUMENTS` in a new worktree, review it with `lgtm`, report, and wait.

## 1. Read the task

| Input | How to read it |
|---|---|
| Path to a file | Read the file |
| URL | The matching MCP tool or CLI (ClickUp, Linear, Jira, `gh issue view`): title, description, comments, subtasks, linked docs |
| Anything else | It is the description |

State the task in one or two sentences with its acceptance criteria. Ask only when the task
cannot be built as written. A link that cannot be read is a blocker: say so and stop.

## 2. Pick the repos

Find the repos the task changes: the current repo, or, when the current directory holds several
repos, the ones the task names or whose code it touches. Search before choosing. Take the
fewest repos that complete the task. Ask when two candidates are equally likely.

## 3. Create the worktrees

Branch name: `<task-id>-<short-slug>` when the task has an id, else `<short-slug>`. Follow the
repo's own branch convention when it documents one.

In each chosen repo:

```bash
git fetch origin
mori new <branch>   # prints the worktree path
```

Use the same branch name in every repo. Do all further work inside the printed paths. Never
edit the original checkouts.

## 4. Implement

- Read the repo's rules (CLAUDE.md, AGENTS.md) and the code around the change first.
- Build the task and nothing else. Add or update tests for the new behaviour.
- Run the repo's typecheck, lint and the affected tests until they pass.
- Commit in small logical commits, in the repo's commit style. Do not push.

## 5. Review

Run the `lgtm` skill in each worktree, with no arguments. Commit the fixes it applies.

## 6. Report and wait

Print, for each repo:

- **Worktree**: full absolute path
- **Branch** and its commits (`git log --oneline <default-branch>..HEAD`)
- **Main diffs**: `git diff --stat <default-branch>...HEAD`, then the few hunks that carry the
  change, each as `file:line` with one line on what it does
- **Checks**: build and test result, what `lgtm` fixed, what it left and why
- **Open points**: assumptions made, criteria not met

Then stop. Do not push and do not open a PR. Create the PR only after the user approves, with
the repo's PR skill or `gh pr create`.
