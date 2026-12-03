---
name: design-guide
description: Use when planning, reviewing or refactoring code, an API or backend, a system's architecture, a database schema or a frontend - to map a concrete smell (repeated guards, state strings, bloated models, denormalized or unconstrained tables, slow queries, duplicated UI or state) to the smallest fitting pattern, principle or practice, and to check when NOT to apply it. A consultation guide, not a catalog to apply.
---

# Design guide: from smell to the smallest fix

A pattern or principle is justified by a **smell found by reading the code, the
schema or the page**, never by its name. Start from the smell, take the smallest
change that removes it, and read the "do not" column before proposing anything.
If the "do not" condition holds, the right answer is usually to change nothing
and say why. Names from a specific framework (policies, gates, traits,
middleware) are examples of the idea, not requirements: use what the project's
stack calls it.

## Read only the file for the area you are touching

| Area                                                                                           | File                                  |
| ---------------------------------------------------------------------------------------------- | ------------------------------------- |
| Code structure: modules, layers, use cases, models, rules, authorization flow, patterns, SOLID | `${CLAUDE_SKILL_DIR}/code.md`         |
| Architecture: monolith vs services, boundaries, messaging, consistency, ADRs, trade-offs       | `${CLAUDE_SKILL_DIR}/architecture.md` |
| Backend: APIs, security, reliability, queues, caching, observability, deploys                  | `${CLAUDE_SKILL_DIR}/backend.md`      |
| Database: normalization, constraints, indexes, history, migrations, multi-tenancy              | `${CLAUDE_SKILL_DIR}/database.md`     |
| Frontend: components, state, data fetching, accessibility, performance, CSS, security          | `${CLAUDE_SKILL_DIR}/frontend.md`     |

A change that crosses areas (a new endpoint, a table and a screen) reads each
file it touches. Read the file with the Read tool before proposing anything;
the files sit next to this `SKILL.md`.

## Brakes first

Apply these before any pattern in any area. They are the usual reason to change nothing.

| Principle           | Look for                                                                             | Brake / do NOT when                                                                                                                    |
| ------------------- | ------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------- |
| KISS                | A mechanism that needs explaining for a problem that is not complicated              | Essential complexity (money, security, concurrency): simple must still be correct. |
| YAGNI               | Hooks, options or layers for a need nobody has today                                 | The need is documented and the later cost of adding it is high (public API, schema).                                                   |
| Rule of three / DRY | The same _rule_ (knowledge) in two places, a bug fixed in one copy but not the other | Code that only looks alike but changes for different reasons. A wrong abstraction costs more than duplication; wait for the third use. |

## Practices that usually pay off more than a pattern

- Validate at the boundary; keep multi-step writes in one transaction and
  validate before opening it.
- Prefer atomic updates (`UPDATE ... WHERE stock >= n`) over read-modify-write.
- Make retried or double-submitted actions idempotent.
- Use soft delete for rows other tables reference.
- Never wrap an indexed column in a function in a filter; check the query plan.
- Avoid one query per row in a loop; batch or join.
- Write characterization tests before changing behavior you do not fully own.
- Prefer deleting dead code to abstracting it.
- For tests, deploys and restores, see `engineering-practices`.

## How to use it

1. Read the code and name the smell with evidence (`path:line`).
2. Pick the smallest row-matching change; check its "do NOT" cell and the
   brakes (KISS, YAGNI, rule of three) before anything else.
3. Say what you would _not_ apply and why. That list is part of the answer.
4. For candidate lists coming from `grep` or counts, verify first with the
   `refactor-audit` skill (from a subagent that cannot load it, ask the main
   session to run it), then come back here to choose the fix.
