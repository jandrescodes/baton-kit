# AGENTS.md — baton-kit

Source of truth for conventions in this repo. `CLAUDE.md` only imports it.

## What this is

A Claude Code marketplace with one plugin, `baton`: subagents routed by
model (`planner` → opus, `implementer` → sonnet, `reader` → haiku), four skills
(`workflow`, `refactor-audit`, `design-guide`, `engineering-practices`), one command (`/baton:init`), three hooks
(commit confirmation, verification on Stop, session reminder) and a team
`CLAUDE.md` template. Companion to, not part of, `sdd-toolkit`.

## Principles

1. **Stack-agnostic.** No language, framework, or tool is assumed. Anything
   tied to a stack is an optional example, never core.
2. **No personal data.** No names of private repos, clients, vault paths, or
   personal conventions. Personal rules live in each user's own `CLAUDE.md`.
3. **English toolkit.** Prompts, docs, and identifiers are in English; the
   agents must work in whatever language the user writes in.
4. **Model aliases, never IDs.** In Claude Code use `opus`/`sonnet`/`haiku`/
   `inherit` so nothing ages and each team can swap them (not everyone has
   Opus). In opencode there are no aliases: the generated agents carry no
   `model` and inherit the session's. Never ship a hardcoded model ID.
5. **Enforce, don't just ask.** Rules that must always hold go in hooks;
   prose is for judgment calls. Hooks read the project's commands from
   `.baton.conf` (written by `/baton:init`), never hardcode a stack.
6. **Plugin limits.** Plugin agents ignore `hooks`, `mcpServers`, and
   `permissionMode`; hooks ship at plugin level (`hooks/hooks.json`).
7. **No runtime dependencies.** Hooks and `install.sh` are pure bash plus
   coreutils (no `jq`, no `python`); the project config `.baton.conf` is
   parsed, never sourced. Only `tests/validate.sh` may use `python3` (JSON
   validity check).
8. **Single source.** All editable content lives in `plugins/baton/`. The
   opencode files are generated from it by `install.sh` and never committed.

## opencode support

`install.sh` builds the opencode agents, skills (prefixed `baton-`), command
and template from `plugins/baton/` and copies them with a manifest; it never
edits the user's `opencode.json`. Claude Code behavior is unchanged. What ports,
what does not, and the open questions: [`docs/opencode-support.md`](./docs/opencode-support.md).

- The commit guard is `plugins/baton/opencode/guarded-commands` (one shell
  pattern per line), turned into `ask` rules. There is no stop hook in opencode,
  so verification there is advisory.
- `--uninstall` deletes only manifest entries, after validating all of them with
  the same `check_entry` rule as install/prune, and never edits `opencode.json`.
- `--model role=provider/model` pins an agent; roles come from `$SRC/agents`,
  the value is validated before any write, and `opencode/retaining-models` (a
  dated snapshot) only warns. Never add a catalog lookup (principle 7).
  The model ID is the one `opencode models` prints, which can hold a second
  slash (`provider/org/model`); a pin in a global install also applies in every
  project.
- Generated agent YAML quotes every scalar (`action: "*"`): an unquoted `*` is
  an alias and opencode drops the agent silently. Run `opencode debug agents`
  on the installed files after changing the generator; the tests alone cannot
  tell that an agent failed to load.
- Rewrites of Claude-only wording are anchored: each must match exactly once or
  the install fails. If you edit the source text of `commands/init.md` or the
  `workflow` skill, update the table in `install.sh`.

## Skills with area files

A skill may keep long reference material in `.md` files next to `SKILL.md`
(`design-guide`, `engineering-practices`) so the index stays short and the agent
reads only the area it needs. `SKILL.md` points to them as
`${CLAUDE_SKILL_DIR}/file.md`, and area files cite each other as `file.md` or
`skill`'s `file.md`; `install.sh` copies every `.md` in the skill
folder and drops that prefix for opencode. `tests/validate.sh` fails if a
referenced file is missing. Keep tables with one column count, and write
framework names as examples of an idea, never as requirements (principle 1).

## Verification

All five must pass before any change is considered done:

```
claude plugin validate ./plugins/baton --strict
shellcheck install.sh tests/*.sh plugins/baton/hooks/*.sh   # default severity, no -S
bash tests/validate.sh   # structure, versions, skill area files, hook scripts
bash tests/hooks.sh      # hook behavior against transcript fixtures
bash tests/opencode.sh   # install.sh output: agents, skills, command, manifest
```

CI runs shellcheck and the three scripts (the Claude CLI is not available there).
shellcheck is a dev-only tool, so principle 7 is unaffected. Prefer a targeted
`# shellcheck disable=SCnnnn` with a one-line reason over rewriting tested code.
The scripts are tested only on Linux (no macOS runner). A hook or
installer test must be mutation-checked: break the rule on purpose and confirm
it fails. `tests/opencode.sh` reads `BATON_TEST_SRC` to run against a mutated
copy of `plugins/baton/`.

## Releases

Version lives in `plugins/baton/.claude-plugin/plugin.json`; keep it equal to
the README badge, the top `CHANGELOG.md` entry and its link references
(`tests/validate.sh` checks all of them). Tags have no `v` prefix (`0.1.0`) and
are created on `main` only after CI is green. Before reporting any change, update
the docs that describe it and every place the version appears (grep the old one).

## README recording

`assets/demo.gif` is generated by `assets/demo.tape` (VHS), which runs the real
`guard-commit.sh` and `stop-verify.sh` hooks on a payload and a transcript in the
real format. After changing what those hooks print, run `vhs assets/demo.tape`
from the repo root and check the frames; never edit the GIF by hand or stage a
scene that the hooks do not produce.

## Layout

```
assets/icon.{png,svg}
assets/demo.{gif,tape}
assets/logo-kit/{svg,README.md,social-preview.*}
.claude-plugin/marketplace.json
plugins/baton/{.claude-plugin,agents,skills/<name>/{SKILL.md,*.md},commands,hooks,templates,opencode}
install.sh
docs/{opencode-support,acceptance}.md
tests/{validate,hooks,opencode}.sh
.github/{workflows/validate.yml,dependabot.yml}
```
