# Changelog

Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Semantic versioning. The canonical version lives in
`plugins/baton/.claude-plugin/plugin.json`; every release carries a git tag
**without the `v` prefix** (`0.1.0`, `0.2.0`, …).

## [Unreleased]

## [0.5.2] - 2026-12-15

### Added

- `docs/opencode-support.md` and `README.md`: in opencode the delegation rule is
  not reliably followed (no proposal under `ask`, no subagent under `auto`);
  naming the agent is the dependable way.
- `docs/acceptance.md`: opencode rows 2b, 3a and 6d observed; row 7 records the
  delegation behavior that was not met.
- `assets/logo-kit`: symbol and horizontal lockup for dark and light surfaces,
  the 1280×640 social preview and the usage guide.
- `assets/demo.gif` and `assets/demo.tape`: README recording of the commit guard
  and the `Stop` hook, made by running the real hook scripts with VHS.

### Changed

- `assets/icon.{svg,png}`: new mark, a lowercase b whose stem is the baton and
  whose ring is split in the three role colours.
- `README.md`: restructured around install, how it works, what is included and
  configuration; the header uses the logo lockup, opencode install details are
  condensed and point to `docs/opencode-support.md`.

## [0.5.1] - 2026-12-10

### Added

- `engineering-practices/delivery.md`: static checks as the first CI stage,
  proving a new check can fail, when to split CI jobs, declaring the minimum
  runtime to the dependency resolver, the newest major as a possible different
  package, and the second use of a scheduled run.
- `refactor-audit`: a subagent's counts and verdicts get the same recount as a
  `grep`.
- `docs/opencode-support.md` and `README.md`: pinning a model from any provider,
  not only Zen free models; the model ID is written as `opencode models` prints
  it (it can hold a second slash, and the short form fails with "Model
  unavailable"); the retaining-models warning covers only Zen free models; a
  global pin also applies in projects.
- `docs/acceptance.md`: results of the Claude Code and opencode runs on
  2026-12-10, with the setup of each (rows still unobserved stay marked).

### Fixed

- The `Stop` hook JSON-escapes `verify_command`: a command with double quotes
  or backslashes produced invalid JSON, so the verification was silently not
  enforced, and the "already ran" check never matched the escaped transcript.

### Changed

- New app icon (`assets/icon.png`, with its source `assets/icon.svg`).
- Aligned the tables in `delivery.md`, `design-guide/backend.md` and
  `design-guide/frontend.md`.

## [0.5.0] - 2026-12-04

### Added

- `tests/validate.sh` fails when a skill folder holds an area `.md` file that
  its `SKILL.md` never references (the opposite of the missing-reference check).
- `docs/acceptance.md`: a manual acceptance matrix per client (Claude Code and
  opencode) covering agent loading, delegation, model, project instructions,
  verification, commit confirmation and delegation modes, with the last observed
  result of each row or `U` when never observed.
- `install.sh --uninstall` for opencode: removes only the files the manifest
  lists (all entries validated first), then the folders left empty and the
  manifest. Honors `--scope`, `--dest` and `--dry-run`; a missing manifest is a
  no-op; combining it with `--force`, `--prune`, `--model`, `--delegation` or
  `--print-snippet` is an error. It reminds you to clean `opencode.json` by hand.
- `shellcheck` lint step in CI (default severity) over `install.sh`, the tests
  and the hooks; the shell code now passes it, with targeted disables where a
  finding is intended.
- Automatic delegation: the `workflow` skill defines one routing rule with
  concrete thresholds, repeated in the team template and the `SessionStart`
  reminder, and the agent descriptions say when to use each one proactively.
- `delegation=auto|ask|off` in `.baton.conf` (default `auto`; unknown values
  count as `auto`), shown in the `SessionStart` reminder and in `/baton:init`.
- `install.sh --delegation auto|ask|off` for opencode, where the mode is fixed
  at install time.
- `install.sh --model role=provider/model` for opencode (repeatable): pins an
  agent to a model, validated before anything is written. Re-installing without
  it drops the pin and says so. Warns, without failing, when the model is in
  `plugins/baton/opencode/retaining-models`, a dated data file of free models
  that keep data.

### Changed

- Agent descriptions reworded to state when to use each agent proactively.
- Docs: the opencode commit guard is a prompt, not a guarantee. A
  non-interactive client may resolve an `ask` as allowed; only `deny` is
  enforced everywhere. Added a check that the permission config is live.

### Fixed

- `install.sh --uninstall` and `--prune` refuse a manifest entry whose path goes
  through a symlinked folder below the top-level one (for example
  `skills/baton-x` pointing outside the destination), which could delete files
  elsewhere. Top-level config folders may still be links, and a link as the
  final file is removed without following it.

## [0.4.0] - 2026-12-03

### Added

- `engineering-practices` skill: an index plus `testing.md`, `debugging.md`,
  `version-control.md`, `delivery.md` and `performance.md`. Each lists
  situations, the practice that fits and when not to apply it, plus principles:
  test strategy and mutation checks, a debugging method and a symptom table,
  commits, review and releases, pipelines, rollbacks and docs, and performance
  with concurrency.
- `design-guide` skill, an index plus `code.md`, `architecture.md`, `backend.md`,
  `database.md` and `frontend.md`, read only for the area touched. It maps a
  smell to the smallest fitting pattern, strategy or principle and says when not
  to apply it: modules and layers, rules and authorization, API design, security
  and operations, normalization, constraints and migrations, components and
  state, accessibility, monolith or services, messaging, ADRs. KISS, YAGNI and
  the rule of three are brakes applied first. The opencode installer copies the
  area files too.
- `workflow` skill and team template: a documentation step before the report.
  Docs that describe the change are updated, and a version or tag is updated
  everywhere it appears. The tag itself is never created without approval.
- `tests/validate.sh` fails when the `plugin.json` version, the README badge,
  the top changelog release or its link references disagree, or when a skill
  points to a missing area file.
- `tests/validate.sh` also fails on a reference between skill files to a file
  that does not exist (`file.md` in the same skill, or `skill`'s `file.md`).
- `tests/opencode.sh` covers a tampered manifest and checks that each installed
  area file equals its source apart from the `baton-` prefix.

### Changed

- The skill `design-patterns` is now `design-guide` (it covers more than
  patterns). Anything that invoked it by the old name must use the new one; the
  `planner` agent preloads the new index.
- opencode guard: unanchored patterns (`* git commit *`, `*/git commit *` and
  the `push` equivalents) also ask for `env git commit`, `sudo git push` or a
  path to git. They can also ask for harmless text that contains the command.
- `workflow` and `refactor-audit` point to `design-guide` and
  `engineering-practices` where they apply.
- Plugin descriptions say four skills; keywords add `design-guide`, `testing`
  and `debugging`.

### Security

- `install.sh` only accepts manifest entries under `agents/`, `skills/baton-`,
  `commands/baton/` and `baton/`, so a tampered manifest cannot make `--prune`
  delete other files.

## [0.3.0] - 2026-11-28

### Added

- opencode support: `install.sh` generates the agents (permission rules instead
  of a tool list, inheriting the session model), the `baton-` prefixed skills,
  the `/baton/init` command and the team template, and copies them with a
  manifest (`--scope`, `--dest`, `--dry-run`, `--force`, `--prune`). It prints a
  `permissions` snippet to merge into `opencode.json` and never edits it.
- `plugins/baton/opencode/guarded-commands`: the commit and push patterns that
  opencode asks about. Best effort against `bash -c`; aliases are not covered.
- `tests/opencode.sh`, run in CI, with mutation checks for the installer.
- Agents with a tool list start from a deny-all rule, so `reader` and `planner`
  cannot reach MCP tools or code execution either.

### Changed

- `workflow` skill and team template: commit proposals are grouped by area
  (tests with their change, version/docs last) instead of one per fix.

## [0.2.0] - 2026-11-18

### Fixed

- Hook `Stop`: writing `.baton.conf` (what `/baton:init` does) no longer counts
  as an edit that needs verification, so the hook stops nagging right after
  setup. Edits to any other file, including files with a similar name, still do.

### Changed

- README: "Pairs well with" became "Works with other skills" (commit skills,
  spec-driven flows, skills from other plugins, combined hooks), and a quick
  index sits under the title.

### Added

- `assets/icon.png`, shown at the top of the README.

### Tests

- `tests/hooks.sh` covers the `.baton.conf` case with an input shape captured
  from a real transcript (`file_path` in the tool call), 39 cases in total.

## [0.1.0] - 2026-11-17

First release: a stack-agnostic working method for Claude Code, packaged as one
plugin (`baton`) in its own marketplace (`baton-kit`).

### Added

- Subagents routed by model alias: `reader` (`haiku`, read-only lookups with
  `path:line` evidence), `planner` (`opus`, plans and task breakdowns, never
  edits) and `implementer` (`sonnet`, one approved task plus a real
  verification).
- Skill `workflow`: when to delegate to which agent, the read → plan →
  approve → implement → verify → report sequence, and the rules that keep work
  scoped.
- Skill `design-patterns`: maps a code smell found by reading to the smallest
  fitting pattern, with a "when NOT to apply" column and a short list of
  practices that usually pay off more; preloaded into `planner`.
- Skill `refactor-audit`: turns a grep-based list of refactoring candidates into
  verified findings, orders the work (characterization tests, static analysis,
  types, patterns) and records what was rejected and why.
- Hook `PreToolUse` (Bash): `git commit` and `git push` ask for explicit
  confirmation instead of running silently; disable with `commit_guard=off`.
- Hook `Stop`: when files were edited, by the main session or by a subagent, and
  `verify_command` has not run since, it blocks once and asks for the check.
- Hook `SessionStart`: injects a short reminder of the method and of the
  project's verify command.
- Command `/baton:init [verify command]`: detects the project's verify command
  from its documented gate or manifests, shows the evidence, writes
  `.baton.conf` after approval, and optionally appends the team rules.
- `templates/CLAUDE.md`: a short, editable set of universal team working
  agreements (verification, scope, delegation, git, data, comments).
- Per-project configuration in `.baton.conf` (`verify_command`,
  `commit_guard`), parsed as plain `KEY=VALUE` lines and never executed.
- `tests/validate.sh` (structure) and `tests/hooks.sh` (hook behavior against
  transcript fixtures in the real format), both run by CI.

### Known limits

- Plugin agents ignore `hooks`, `mcpServers` and `permissionMode`; hooks ship
  at plugin level.
- The `Stop` hook recognizes the verify command only when it appears verbatim
  in a Bash call, and supports a single `verify_command`.
- The commit guard matches the raw Bash input (plus configured git aliases and
  `-c alias.*` overrides) without parsing shell: a script that runs `git commit`
  internally is not detected. It is a safety net, not a security boundary.
- The `workflow` skill is not guaranteed to activate on its own for small tasks;
  name the agents or invoke the skill to force the method.

[Unreleased]: https://github.com/jandrescodes/baton-kit/compare/0.5.2...HEAD
[0.5.2]: https://github.com/jandrescodes/baton-kit/compare/0.5.1...0.5.2
[0.5.1]: https://github.com/jandrescodes/baton-kit/compare/0.5.0...0.5.1
[0.5.0]: https://github.com/jandrescodes/baton-kit/compare/0.4.0...0.5.0
[0.4.0]: https://github.com/jandrescodes/baton-kit/compare/0.3.0...0.4.0
[0.3.0]: https://github.com/jandrescodes/baton-kit/compare/0.2.0...0.3.0
[0.2.0]: https://github.com/jandrescodes/baton-kit/compare/0.1.0...0.2.0
[0.1.0]: https://github.com/jandrescodes/baton-kit/releases/tag/0.1.0
