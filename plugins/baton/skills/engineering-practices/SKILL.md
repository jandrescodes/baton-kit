---
name: engineering-practices
description: Use when writing or reviewing tests, hunting a bug or an unexplained failure, deciding how to commit, branch, review, tag or release, building a pipeline or deploy, writing docs and runbooks, or tracking down slowness and concurrency problems. Practices for testing, debugging, version control, delivery and performance, each with when NOT to apply it. A consultation guide, not a checklist to run.
---

# Engineering practices: how to work, not how to design

Habits that decide whether a change is trustworthy and recoverable. Start from
the situation you are in, take the smallest practice that fits, and read its
"do NOT" cell. For how to shape code, a schema or a system, use `design-guide`.

## Read only the file for what you are doing

| You are...                                                                | File                                     |
| ------------------------------------------------------------------------- | ---------------------------------------- |
| Writing, reviewing or fixing tests, or deciding what to test              | `${CLAUDE_SKILL_DIR}/testing.md`         |
| Chasing a bug, a failure that only happens somewhere, or an incident      | `${CLAUDE_SKILL_DIR}/debugging.md`       |
| Committing, branching, reviewing, tagging, releasing or recovering work   | `${CLAUDE_SKILL_DIR}/version-control.md` |
| Building pipelines, deploying, rolling back, or writing docs and runbooks | `${CLAUDE_SKILL_DIR}/delivery.md`        |
| Something is slow, uses too much memory, or races under concurrency       | `${CLAUDE_SKILL_DIR}/performance.md`     |

Read the file with the Read tool before proposing anything.

## Three rules that apply to all of them

- **Evidence before opinion.** A failing test, a log line, a query plan or a
  diff settles an argument; a feeling does not.
- **The smallest change that works.** One thing at a time, so a result can be
  attributed to its cause and undone.
- **Leave a trace.** A regression test, a clear commit message, a note in the
  project's `AGENTS.md`: the next person should not rediscover it.

## How to use it

1. Name the situation with evidence (`path:line`, a failing command, a log).
2. Pick the smallest matching practice and check its "do NOT" cell.
3. Say what you chose not to do and why.
