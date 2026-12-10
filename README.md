<div align="center">

<img src="assets/icon.png" alt="baton-kit" width="96">

# baton-kit

**A model-routed working method for [Claude Code](https://claude.com/claude-code)
(and, experimentally, [opencode](https://opencode.ai)): plan with a strong
model, implement with a balanced one, read with a fast one, and keep every
change verified and scoped.**

[![validate](https://github.com/jandrescodes/baton-kit/actions/workflows/validate.yml/badge.svg)](https://github.com/jandrescodes/baton-kit/actions/workflows/validate.yml)
&nbsp;[![plugin](https://img.shields.io/badge/plugin-0.5.0-2f81f7)](./CHANGELOG.md)
&nbsp;![license](https://img.shields.io/badge/license-MIT-blue)

<em>Stack-agnostic. Three subagents, four skills, one command, three hooks. No dependencies beyond bash. Installs into opencode too.</em>

[Install](#install) · [opencode](#opencode) · [What you get](#what-you-get) · [Configure](#configure-per-project) · [Limits](#limits) · [Works with other skills](#works-with-other-skills)

</div>

---

## Why

Out of the box, one model does everything in one context: the most expensive
model reads files it could have skimmed, long searches fill the context you
need for the actual change, and rules written in `CLAUDE.md` are only
suggestions the agent may skip under pressure.

`baton-kit` splits the work by what each model is good at, and moves the
rules that must always hold out of prose and into hooks.

| Problem                                                 | What the plugin does                                                                                                            |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| A strong model spends tokens on `grep` and file reading | `reader` runs on a fast model and returns `path:line` evidence only                                                             |
| Implementation starts before anyone agreed on the plan  | `planner` returns one recommendation and verifiable tasks; the method waits for your approval                                   |
| "Done" without anything having run                      | The `Stop` hook asks for your verify command when files changed and it hasn't run                                               |
| A commit or push you didn't mean to allow               | `git commit` / `git push` ask for explicit confirmation                                                                         |
| Refactors built on unverified `grep` counts             | `refactor-audit` verifies candidates first and records what was rejected                                                        |
| Patterns applied by name instead of by need             | `design-guide` maps a code smell to the smallest fix and says when _not_ to apply it; `planner` has it preloaded                |
| Weak tests, guess-and-patch debugging, risky releases   | `engineering-practices` gives a situation → practice → when-not table for testing, debugging, commits, delivery and performance |

## Install

```text
/plugin marketplace add jandrescodes/baton-kit
/plugin install baton@baton-kit
```

Update with `/plugin update baton`. To try it from a local clone, use
`/plugin marketplace add /path/to/baton-kit`, or load it for one session
with `claude --plugin-dir ./plugins/baton`.

### opencode

Experimental; tested with opencode 2.4.x (the V2 agent and permission format).

```bash
git clone https://github.com/jandrescodes/baton-kit && cd baton-kit
bash install.sh --dry-run          # see what would be installed
bash install.sh                    # global: ~/.config/opencode
bash install.sh --scope project    # or into ./.opencode
bash install.sh --delegation ask   # auto (default), ask or off, fixed at install
bash install.sh --model reader=opencode/deepseek-v4.1-flash-free   # pin a role; repeatable
```

It installs the three agents, the four skills (as `baton-workflow`, …), the
`/baton/init` command and the team template, and prints a `permissions` snippet
to merge into `opencode.json` so the main session asks before commits too. It
never edits your config and never overwrites a file it did not install (unless
`--force`), and refuses a manifest that lists paths outside baton's folders. Re-run it to update; `--prune` removes files a newer version no
longer ships. `install.sh --uninstall` (with the same `--scope`/`--dest`; add
`--dry-run` to preview) deletes only the files the manifest lists and the
folders that end up empty, leaves your own files alone and refuses a bad
manifest without deleting anything. Remove the permissions snippet and the
`instructions` entry from `opencode.json` by hand. See [what differs](#opencode-differences).

By default agents inherit the session model. `--model role=provider/model` pins
one (the role is an agent name such as `reader`); roles you do not name keep
inheriting. Pins are not remembered: re-installing without `--model` drops them
and prints which ones. A pinned model that disappears gives "Model unavailable",
with no fallback to the session model. The installer warns when the model is in
`plugins/baton/opencode/retaining-models`, a dated snapshot (2026-11-28) of
free models that keep data: a model that is not listed is not known to be safe.

Any model opencode can run works, from any provider you have configured, not
only the free Zen ones. Use the ID as `opencode models` prints it (it may
contain a second slash, e.g. `provider/org/model`); a wrong spelling gives
"Model unavailable". The warning list covers only free Zen models, so check
other providers' data policy yourself. Details: [opencode support](./docs/opencode-support.md#pinning-a-model-from-any-provider).

## How a session looks

Illustrative; exact output varies.

```text
you     › Plan and implement a fix for the crash when divide() gets b = 0.

claude  › [reader · haiku]       maps divide() and its callers          → calc.py:5, app.py:12
          [planner · opus]       proposes one fix + 2 tasks, each with a "done when"
you     › Looks good, go ahead.
claude  › [implementer · sonnet] task 1: guard + test, runs `bash check.sh`  → pass
          [implementer · sonnet] task 2: update caller, runs `bash check.sh` → pass
          Stop hook: verify command ran after the last edit, nothing to add.
          Reports what changed, the verification result, and anything left undone.
```

The `workflow` skill guides this when it applies. To be sure, name an agent
directly (`use the reader agent to find where X is defined`).

## What you get

### Subagents

| Agent         | Model    | Tools                                 | Use it for                                                                                                            |
| ------------- | -------- | ------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| `reader`      | `haiku`  | Read, Grep, Glob                      | Finding files and answering "where is X / how does Y work", with evidence. Never edits.                               |
| `planner`     | `opus`   | Read, Grep, Glob, WebFetch, WebSearch | Plans, design decisions and task breakdowns with a verifiable "done when". Has `design-guide` preloaded. Never edits. |
| `implementer` | `sonnet` | all                                   | Implementing one approved task, then running a real verification. No extras.                                          |

Models are aliases, not IDs, so they don't age. If your plan doesn't include
one, change the `model:` line in the agent file or use `inherit`.

### Skills

- **`workflow`** — when to delegate to which agent, the read → plan → approve →
  implement → verify → document → report sequence, and the rules that keep it scoped (no
  unrequested extras, no surprise reviewers, no commits without approval).
- **`refactor-audit`** — before refactoring or applying design patterns: verify
  grep-based candidates by reading the code, measure what you can, order the
  work (characterization tests → static analysis → types → patterns) and write
  down what you decided _not_ to do and why.
- **`design-guide`** — a consultation guide: code smell → smallest fitting pattern →
  when _not_ to apply it (state strings, repeated guards, permission checks, bloated
  models, mixed layers, scattered queries, unreliable external calls…), architecture (monolith or
  services, boundaries, messaging, ADRs…), backend (API
  design, security, observability, safe deploys…), database design
  (normalization, constraints, indexes, ledgers, expand/contract migrations, multi-tenancy…),
  frontend (components, state, data fetching, accessibility, performance, progressive
  enhancement…), principles (KISS, YAGNI, SOLID, DRY, ACID…) as lenses with their brakes, and a short list of
  practices that usually pay off more than a pattern. Framework names are examples,
  not requirements. Not a catalog to apply.
- **`engineering-practices`** — how to work rather than how to design: testing
  (what to test, fakes vs mocks, flaky tests, mutation checks), debugging (a method
  from reproduction to root cause, and a symptom → technique table) and version
  control (atomic commits, review, branching, secrets, releases), delivery
  (pipelines, progressive deploys, rollbacks, runbooks, docs next to the code) and
  performance with concurrency (measure first, bottlenecks, races, backpressure),
  each with when _not_ to apply it.

### Command

- **`/baton:init [verify command]`** — detects the project's verify command, writes
  `.baton.conf`, and optionally appends the team rules below to `AGENTS.md` or
  `CLAUDE.md`. It never overwrites existing content and never commits.

### Team rules

[`templates/CLAUDE.md`](plugins/baton/templates/CLAUDE.md) is a short, editable set
of universal working agreements (verify before "done", stay in scope, no commits
without approval, update docs and version references before reporting, check versions at the source, test data with a unique marker).
`/baton:init` offers to add it; copy it by hand if you prefer.

### Hooks

| Event               | What it does                                                                                                                                                                         |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `PreToolUse` (Bash) | `git commit` and `git push` ask for your explicit confirmation. It asks rather than blocks, so commit skills keep working.                                                           |
| `Stop`              | If files were edited (by the session or by a subagent) and your verify command hasn't run since, blocks once and asks for it. Writing `.baton.conf` itself doesn't count as an edit. |
| `SessionStart`      | Injects a short reminder of the method, the delegation mode with the routing rule, and the project's verify command.                                                                 |

## Configure per project

Run **`/baton:init`** in the project. It reads your manifests and documented
gate (`package.json`, `composer.json`, `Makefile`, `pyproject.toml`, `Cargo.toml`,
`go.mod`, `AGENTS.md`…), shows the verify command it found with the evidence,
and writes `.baton.conf` once you approve. Pass a command to skip detection:
`/baton:init npm test`. Commit the file so the whole team shares it.

By hand, create `.baton.conf` at the project root (template:
[`hooks/baton.conf.example`](plugins/baton/hooks/baton.conf.example)):

```text
verify_command=npm test
commit_guard=ask
delegation=auto
```

| Key              | Default  | Meaning                                                                                                                                                                           |
| ---------------- | -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `verify_command` | _(none)_ | Command that proves a change works. It must appear verbatim in the Bash call for the `Stop` hook to count it. Without it, that hook does nothing.                                 |
| `commit_guard`   | `ask`    | `ask` requires confirmation for `git commit`/`git push`; `off` disables the guard.                                                                                                |
| `delegation`     | `auto`   | `auto` delegates to the agents by the routing rule, `ask` proposes the agent and waits for a yes, `off` never delegates unless you name an agent. Unknown values count as `auto`. |

The file is parsed as `KEY=VALUE` lines and never executed.

## Delegation

Delegation is automatic by default: the `SessionStart` reminder and the
`workflow` skill carry one routing rule, and the model hands work to the agents
without you naming them.

- a plan, a decision with trade-offs, a change touching more than 3 files or
  more than one design decision -> `planner`
- one approved, well-defined task -> `implementer` (after a plan, it waits for
  your approval)
- a lookup or read spanning more than a few files -> `reader`
- trivial questions, one-line edits and analysis of one file stay in the main session

To force or skip it for a task, say so: naming an agent ("use the planner")
forces it; "do it yourself, no agents" disables it. To change the default for the
whole project, set `delegation=ask` (propose the agent and wait for a yes) or
`delegation=off` (never, unless you name an agent) in `.baton.conf`.

The limit is honest: whether to delegate is the model's judgment, and a hook
cannot enforce it, so the manual overrides exist. The rule lives in shared files
(`workflow` skill, team `CLAUDE.md` template, agent descriptions) and does not
depend on the client; each client's adapter (Claude Code hooks, `install.sh` for
opencode) differs in how it applies the mode.

## Planning on a strong model

The plugin routes work through subagents; it does not switch your session's
model. To run the _main_ session on a strong model only while planning, use
`/model opusplan` (strong model in plan mode, balanced one when executing).

## Limits

- Plugin agents ignore `hooks`, `mcpServers` and `permissionMode`. That is why
  hooks live at plugin level. If an agent needs `permissionMode`, copy it to
  `~/.claude/agents/`.
- The `Stop` hook finds edits and the verify command by reading the session and
  subagent transcripts. A different invocation than the configured string won't
  be recognized, and only one `verify_command` is supported.
- The commit guard is a safety net, not a security boundary. It matches the raw
  Bash input, including configured git aliases and `-c alias.*` overrides, without
  parsing shell, so a script that runs `git commit` internally (`make release`)
  is not detected. Your permission rules still apply on top of it.
- The `workflow` skill may not activate on its own for small tasks (it tells the
  model to skip trivial ones). Name the agents or invoke the skill to force it.

## Works with other skills

- **Commit skills.** The commit guard asks, it doesn't block, so a skill that
  commits keeps working. If that skill already asks for approval and the second
  prompt gets in the way, set `commit_guard=off` in `.baton.conf`.
- **Spec-driven flows.** [`sdd-toolkit`](https://github.com/jandrescodes/sdd-toolkit)
  (spec → plan → tasks → implement → validate) fits as is: `planner` writes the
  plan and `implementer` takes one task at a time.
- **Skills from other plugins.** baton's skills are advisory, and agents don't
  load other plugins' skills on their own. Name the skill in the prompt, or run
  one in a baton agent with `context: fork` and `agent: baton:reader` in its
  frontmatter.
- **Other hooks.** Hooks from several plugins run together; when their decisions
  differ, the strictest wins (`deny` > `defer` > `ask` > `allow`).

## opencode differences

| Claude Code                              | opencode                                                                                                                                                                                                                                                                        |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Agents pinned to `opus`/`sonnet`/`haiku` | No model aliases: agents inherit the session model. Pin one with `install.sh --model role=provider/model`.                                                                                                                                                                      |
| `Stop` hook blocks "done" until verified | No stop hook. Verification is advisory: the `implementer` prompt and the `workflow` skill ask for it, nothing enforces it.                                                                                                                                                      |
| Commit guard hook                        | `ask` rules for `git commit`/`git push` (patterns in `plugins/baton/opencode/guarded-commands`). Covers `git -C`, chained commands, and a wrapper or path before git (`env git commit`, `/usr/bin/git commit`); `bash -c '…'` only by best-effort patterns, aliases not at all. |
| Commit guard is a prompt                 | Only `deny` is enforced everywhere. A non-interactive client may resolve an `ask` as allowed, so the guard protects interactive sessions, not unattended runs.                                                                                                                  |
| `delegation` in `.baton.conf`            | No runtime effect: opencode has no `SessionStart` and does not read `.baton.conf`. Use `install.sh --delegation auto\|ask\|off` at install; it sets the rule in the installed skill, template and agent descriptions. Re-run to change it.                                      |
| `commit_guard=off` in `.baton.conf`      | No effect; remove the rules instead.                                                                                                                                                                                                                                            |
| `SessionStart` reminder                  | None. Skills are advertised by their descriptions.                                                                                                                                                                                                                              |

In opencode a restricted agent can load only the skills it is given: the `planner`
has `design-guide`; `engineering-practices` loads from the session or the
`implementer`.

Not verified yet: whether the approval prompt reaches you when the command runs
inside a background subagent.

## Contributing

Principles and conventions are in [`AGENTS.md`](AGENTS.md). Before sending a
change run:

```bash
claude plugin validate ./plugins/baton --strict
shellcheck install.sh tests/*.sh plugins/baton/hooks/*.sh
bash tests/validate.sh   # also checks version, badge and changelog agree
bash tests/hooks.sh
bash tests/opencode.sh
```

Release notes live in [`CHANGELOG.md`](CHANGELOG.md). To check by hand that baton
behaves as promised on a real client, use the [acceptance matrix](docs/acceptance.md).

---

<div align="center">

<sub>[MIT License](LICENSE) · [Changelog](CHANGELOG.md) · Made by [jandrescodes](https://github.com/jandrescodes)</sub>

</div>
