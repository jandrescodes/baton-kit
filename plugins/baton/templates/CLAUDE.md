## Working agreements

<!-- Added by baton-kit. Edit freely; keep what your team agrees with. -->

### Verification

- Before reporting a change as done, run a real check that exercises it: tests,
  type-check, build, or the changed command. A syntax-only check does not count.
- If you could not run one, say which and why. Never report "done" without it.

### Scope

- Do what was asked, then stop and report. Do not add features, tests, files,
  docs, or refactors that were not requested; mention them at the end instead.
  Updating the docs that describe the change itself is part of the change.
- If asked for ideas, options, or a plan, deliver them and wait for a go-ahead.
- Follow the conventions already in the repo over your own preferences.

### Delegation

- Routing rule: a plan, a decision with trade-offs, a change touching more than 3 files or more than one design decision -> `planner`; one approved, well-defined task -> `implementer`; a lookup or read spanning more than a few files -> `reader`; trivial questions, one-line edits and analysis of one file stay in the main session. After a plan, wait for approval before `implementer`.
- Mode: the `delegation` key in `.baton.conf` (`auto` default, `ask`, `off`) sets how strictly this applies; the session reminder states it.
- The user can override: "do it yourself, no agents" disables delegation; naming an agent forces it.

### Git and releases

- Never commit, push, delete data, or deploy without explicit approval.
- Group commits by area or module (a handful per round), with the tests that
  belong to each change and version/docs last. Never one commit per fix.
- Before reporting, update every doc that describes what changed (README,
  `AGENTS.md`, changelog, `docs/`). If the work carries a version or tag, update
  it everywhere it appears (manifest, badge, changelog, docs, code), found by
  grepping for the old version. Never create the tag without approval.
- Before pinning a dependency, action, or runtime version, check the latest
  stable on the official source; never rely on memory.

### Data and tests

- Create test data with a unique, reserved marker. Before any `DELETE`, run the
  same `SELECT`, review it row by row, and note the count.
- Run CI-relevant checks without local-only config (`.env`, local services) to
  catch "works on my machine".

### Code and docs

- Comments explain _why_ (business rule, invariant, workaround), never _what_.
- When you correct a mistake of convention or architecture, record it in the
  project's `AGENTS.md` before closing the task.
