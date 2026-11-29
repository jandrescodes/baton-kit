# opencode support: design notes

Status: **implemented** (`install.sh`, `tests/opencode.sh`) and checked end to
end against opencode 2.4.2 (see "End-to-end results"). Verified design and the
open questions. Snapshot of 2026-11-28 against opencode **2.4.2**;
re-check before building. Marks: **V** = confirmed (official docs or a real
run), **U** = not confirmed.

## Goal

- **Claude Code stays exactly as it is.** `plugins/baton/` remains the single
  source and the Claude install path does not change (aliases `opus` / `sonnet`
  / `haiku`, bash hooks, `/plugin install`).
- **opencode is an additional install target**, with no provider-specific
  assumption and no model ID that can rot.

## Target version

opencode 2.x is a separate major line. As of the snapshot, `opencode upgrade`
still installs the 1.x stable (1.19.6); 2.x needs
`opencode upgrade v2.4.2 --major`. V1 and V2 use different field names
(`permission`/`bash`/`task` vs `permissions`/`shell`/`subagent`).

Decision: generate the **V2 format only**. V2 still reads V1 frontmatter but
marks it deprecated, and a file that contains `permissions` is read as V2 and
its V1 fields are silently ignored, so never mix them. Whether 1.x reads the V2
format is U (not needed if 1.x is out of scope).

## What ports and what does not

| Piece                | opencode                                                                                                                                                                                                                                                                                                                                        | Status |
| -------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ |
| Skills (`SKILL.md`)  | Same format. Global: `~/.config/opencode/skills`, `~/.claude/skills`, `~/.agents/skills`. Project: `.opencode/skills`, `.claude/skills`, `.agents/skills`. The Claude plugin cache is not scanned: copy them. Load order, later wins: built-in, `.claude`, `.agents`, global opencode, project `.opencode`, config. The ID comes from the path. | V      |
| Agent files          | Frontmatter fields: `description`, `mode`, `model`, `permissions`, `steps`, `hidden`, `color`, `disabled`, `request`. The body is the system prompt. The ID comes from the file path, so `name:` does not exist.                                                                                                                                | V      |
| Agent locations      | `~/.config/opencode/agents/` and `.opencode/agents/` (searched upward). `.claude/agents` is not documented. Same-ID definitions merge (later scalars win, permission rules are appended); they do not override. Built-ins are `build`, `plan`, `general`, `explore`: no collision with `planner`/`implementer`/`reader`.                        | V      |
| Subagent mode        | `mode: subagent`. Subagents run in a child session, always in the background. The parent's `subagent` permissions say which agents it may launch; the child uses its own.                                                                                                                                                                       | V      |
| `tools:` list        | No equivalent field. Permission actions are `read`, `grep`, `glob`, `edit`, `shell`, `webfetch`, `websearch`, `subagent`, `skill`, `question`. A tool list becomes allow rules for the listed actions plus deny rules for `edit`, `shell`, `subagent`.                                                                                          | V      |
| `skills:` preload    | No field. Add a line to the body telling the agent to load the skill.                                                                                                                                                                                                                                                                           | V      |
| `color:`             | Valid field, accepted values unknown. Drop it.                                                                                                                                                                                                                                                                                                  | U      |
| Model aliases        | None. Models are `provider/model#variant`. A subagent without `model` uses the parent session's model.                                                                                                                                                                                                                                          | V      |
| Model override       | **The `model` in the agent's markdown wins over an `agents.<id>.model` entry in `opencode.json`** (checked with `opencode debug agents`). So ship agents without `model`; a user who wants one adds it to the agent file or defines the agent in config instead.                                                                                | V      |
| `guard-commit` hook  | Native rules, e.g. `{action: shell, resource: "git commit *", effect: ask}`. Whole-value wildcards, last match wins, agent rules are appended after global ones, a trailing ` *` also matches the bare command.                                                                                                                                 | V      |
| `stop-verify` hook   | No blocking stop hook exists in V2 plugins (hooks are `prompt`, `context`, `generate` and similar). Idle events exist in the SDK; re-prompting from one would need a TypeScript plugin on a beta API. Treat verification as advisory (agent prompt + workflow skill).                                                                           | V / U  |
| `session-start` hook | Static text via `instructions` in config or `AGENTS.md`; dynamic text needs a TypeScript plugin.                                                                                                                                                                                                                                                | V      |
| `/baton:init`        | Commands live in `~/.config/opencode/commands/` and `.opencode/commands/`; a nested `baton/init.md` runs as `/baton/init`. `$ARGUMENTS` works. `${CLAUDE_PLUGIN_ROOT}` and `argument-hint` have no equivalent.                                                                                                                                  | V      |
| `CLAUDE.md` template | opencode reads `AGENTS.md` first, falls back to `CLAUDE.md` per directory, and reads `~/.claude/CLAUDE.md` when there is no global `AGENTS.md`. `OPENCODE_DISABLE_CLAUDE_CODE_PROMPT=1` turns that off.                                                                                                                                         | V      |
| npm plugin install   | Possible (`"plugins": [...]`, `opencode plugin add`), but the plugin API is TypeScript and in flux (V1 plugins do not run in V2).                                                                                                                                                                                                               | V      |

The earlier report that `tool.execute.before` does not intercept subagent calls
concerns the V1 plugin API, which no longer runs in V2. It is historical; this
design does not use JS hooks.

## Spike results (opencode 2.4.2, scratch repo)

An agent in the V2 format, with `ask` rules for `git commit *`,
`git * commit *`, `git push *`, `git * push *`, run with `opencode run`:

| Case                                                  | Result                                           |
| ----------------------------------------------------- | ------------------------------------------------ |
| Agent files load, no deprecation warning              | pass                                             |
| `git commit ...`                                      | asked (rejected: non-interactive)                |
| `git -C . commit ...`                                 | asked                                            |
| `git status && git commit ...`                        | split by the shell scanner; the commit was asked |
| `bash -c 'git commit ...'`                            | **not guarded: the commit ran**                  |
| Agent with `shell` and `edit` denied created no files | pass (the model stalled, so partial)             |
| Markdown `model` vs `agents.<id>.model` in config     | markdown wins                                    |

## End-to-end results (generated files, opencode 2.4.2, scratch repo)

Installed with `install.sh --scope project` and run with `opencode run`:

| Case                                                                                                                       | Result                                                                                          |
| -------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `planner`, `implementer`, `reader` load as subagents, no warnings, model inherited                                         | pass                                                                                            |
| `git commit`, `git -C . commit`, `git status && git commit`, `bash -c '...'`, `sh -c '...'`, `git push` from `implementer` | all asked                                                                                       |
| A non-guarded command (`git log`) from `implementer`                                                                       | ran                                                                                             |
| `reader` tool list after install                                                                                           | only `read`, `glob`, `grep`                                                                     |
| `/baton/init`                                                                                                              | found `make test` with its evidence, read the installed template, wrote nothing before approval |

Two defects only this run exposed, both fixed and covered by tests:

- A bare `*` as an unquoted YAML value is an alias: opencode dropped the whole
  agent with no warning. Every rule value is now quoted.
- Denying only `shell` and `edit` left the user's MCP tools and code execution
  open to `reader`, which refused only because of its prompt. Agents with a
  tool list now start from `* deny`.

Still manual: whether the approval prompt reaches the user from a background
subagent in the TUI.

Consequences of the first spike:

- The commit guard is weaker than the Claude hook. It cannot see through
  `bash -c '...'`, and aliases or `-c alias.*` are not covered at all. Add
  `bash -c *commit*`-style patterns as a best effort, and say plainly in the
  README that the guard is advisory against indirection.
- `commit_guard=off` in `.baton.conf` has no effect in opencode.
- U: whether the user is actually prompted when the command comes from a
  background subagent. `opencode run` cannot ask, so this needs a manual check
  in the TUI.

## Design

1. **Generate, do not duplicate.** `install.sh` builds the opencode files in a
   staging folder from `plugins/baton/` and copies them to the destination.
   Nothing generated is committed. Claude files are never modified.
2. **opencode only.** No `--target claude`: a Claude copy would be a hookless
   second install that contradicts the plugin path.
3. **Agents:** drop `name`, `tools`, `model`, `skills`, `color`; add
   `mode: subagent`; turn `tools:` into rules: a `* deny` first (a tool list is
   an allowlist in Claude Code, so MCP tools and code execution must be off
   too), then allow for the listed tools and explicit denies; add the guarded-command
   `ask` rules to any agent whose shell is not denied; add the skill-load line
   to the planner body. An unknown tool name stops the script.
4. **Skills** are copied as `baton-<id>` (folder and `name:`), with exact
   backticked references rewritten, so they cannot be shadowed by or shadow a
   user's own skill of the same ID. Agents keep their names.
5. **Command** installs as `commands/baton/init.md`; the template is copied
   next to it and the path inside the command is rewritten. Claude-only text
   (Stop hook, `opusplan`, `/baton:init`) is rewritten by an anchored table:
   every entry must match exactly once or the script fails.
6. **Guarded patterns** live in a data file (`plugins/baton/opencode/guarded-commands`,
   one pattern per line) so they are editable and testable.
7. **Manifest and safety:** `<dest>/baton/manifest` lists installed files;
   a file that is not in the manifest is never overwritten without `--force`;
   `--dry-run` writes nothing; `--prune` removes only manifest entries no
   longer generated. The installer prints a JSON `permissions` snippet (to
   cover the main `build` session) and never edits the user's `opencode.json`.
8. **Reword principle 4** in `AGENTS.md`: aliases in Claude Code; in opencode
   no `model`, inherited from the session; never a hardcoded ID.

## Models

Free Zen models rotate, so shipped files never name one. Agents carry no
`model` and inherit the session model, which is always valid. Install-time
resolution from the Zen catalog is **out of scope**: parsing its nested JSON
would need `jq` or `python`, against principle 7.

Role fit is still unvalidated and is left to each user:

| Role          | Can a weak or free model do it?                                                      |
| ------------- | ------------------------------------------------------------------------------------ |
| `reader`      | Likely: read-only lookups with `path:line` evidence tolerate a weaker model.         |
| `implementer` | Unknown. Needs reliable tool use and obeying "exactly one task, then verify".        |
| `planner`     | Unknown, and the riskiest to downgrade: a bad plan costs more than the saved tokens. |

Data handling, from the Zen docs (V): several free models may log or train on
prompts (Big Pickle, Tidepool, Seaglass, Iceman, Flint); Beam retains data for
30 days without training; Nemotron logs use. Most free models are labelled
"limited time". Do not point private code at a free model by default. Rate
limits are undocumented (U).

## Open questions

- Is the user prompted when a background subagent hits an `ask` rule? (manual
  TUI check)
- Which `color` values does opencode accept?
- Does opencode honour `XDG_CONFIG_HOME` for the global config dir? Do not rely
  on it; default to `~/.config/opencode`.
- Does a built-in `/init` exist that a custom `init` command would collide
  with? The nested `baton/init` path avoids it either way.
- Is a TypeScript plugin for `session-start` or an idle re-prompt worth a
  second implementation to maintain?

## Out of scope

- Changing Claude Code behavior, aliases, or hooks.
- `--target claude` in the installer.
- Hardcoding any model ID, or resolving models from the Zen catalog.
- A TypeScript plugin (stop gate, dynamic session-start, alias-aware guard).
- Editing the user's `opencode.json` or `AGENTS.md`.
- Committing generated output.
- Role agents for `sdd-toolkit`.

## Sources

opencode docs: agents (`opencode.ai/docs/agents/`, `opencode.ai/v2/agents.md`),
skills, commands, permissions, plugins and server plugins, rules, config,
models, Zen, and migrate-v1; releases at `github.com/sst/opencode/releases`.
