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
| `tools:` list        | No equivalent field. Permission actions are `read`, `grep`, `glob`, `edit`, `shell`, `webfetch`, `websearch`, `subagent`, `skill`, `question`. A tool list becomes allow rules (after a deny-all `*` rule, see Design item 3) for the listed actions plus deny rules for `edit`, `shell`, `subagent`.                                           | V      |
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
| `git commit ...`                                      | asked (rejected: non-interactive, in this run)   |
| `git -C . commit ...`                                 | asked                                            |
| `git status && git commit ...`                        | split by the shell scanner; the commit was asked |
| `bash -c 'git commit ...'`                            | **not guarded: the commit ran**                  |
| Agent with `shell` and `edit` denied created no files | pass (the model stalled, so partial)             |
| Markdown `model` vs `agents.<id>.model` in config     | markdown wins                                    |

An `ask` has no fixed outcome without someone to answer it. In a later automated
session with the same `opencode.json`, `git commit --dry-run` ran with no prompt
and no rejection; the client resolved the `ask` as allowed. Only `deny` is
enforced in every client. So the commit guard here is a prompt for an
interactive session, not a guarantee. To check that a session's permission config
is live, add a temporary `deny` rule for a harmless command (`echo ...`): if it
is blocked, the rules apply; if not, nothing else you test proves anything.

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
  background subagent. `opencode run` cannot ask, and non-interactive clients
  differ in how they resolve an `ask` (rejected in one run, allowed in another),
  so this needs a manual check in the TUI.

## Delegation mode

The routing rule and its thresholds live once in the `workflow` skill and are
copied verbatim into the team template and the `SessionStart` reminder; the
contract is client-agnostic. Adapters differ. Claude Code reads `delegation`
from `.baton.conf` at each session start. opencode has neither a session hook
nor a runtime `.baton.conf`, so `install.sh --delegation auto|ask|off` rewrites
the mode paragraph of the installed `workflow` skill and the template, and for
`ask` and `off` appends a sentence to each agent description (which is what the
client uses to pick a subagent). The value is fixed until the next install.

In opencode the rule reaches the model but is not reliably followed (observed on
2026-12-10, see `docs/acceptance.md` row 7): with the template loaded through
`instructions` the model quoted the routing rule and the mode, yet a five-file
rename ran in the main session, with no proposal under `ask` and no subagent
under `auto`, on a free model and on a larger one. Claude Code gets the rule
re-injected at each session start; opencode has no equivalent. Treat automatic
delegation there as unreliable and name the agent ("use the planner agent to ...").
Load the template through `instructions` anyway: without it the rule only
reaches the model through the skill and agent descriptions.

## Design

1. **Generate, do not duplicate.** `install.sh` builds the opencode files in a
   staging folder from `plugins/baton/` and copies them to the destination.
   Nothing generated is committed. Claude files are never modified.
2. **opencode only.** No `--target claude`: a Claude copy would be a hookless
   second install that contradicts the plugin path.
3. **Agents:** drop `name`, `tools`, `model`, `skills`, `color`; add
   `mode: subagent` (and `model: "<value>"` right after it for a role named with
   `--model`); turn `tools:` into rules: a `* deny` first (a tool list is
   an allowlist in Claude Code, so MCP tools and code execution must be off
   too), then allow for the listed tools and explicit denies; add the guarded-command
   `ask` rules to any agent whose shell is not denied; add the skill-load line
   to the planner body. An unknown tool name stops the script.
4. **Skills** are copied as `baton-<id>` (folder and `name:`), with exact
   backticked references rewritten, so they cannot be shadowed by or shadow a
   user's own skill of the same ID. Agents keep their names. Every `.md` next to
   `SKILL.md` (the area files of `design-guide` and `engineering-practices`, e.g. `code.md`, `testing.md`) is copied with the same rewrites;
   `${CLAUDE_SKILL_DIR}/` is dropped because opencode's skill tool reports the
   skill's base directory and files itself. Checked with a real `planner` run.
5. **Command** installs as `commands/baton/init.md`; the template is copied
   next to it and the path inside the command is rewritten. Claude-only text
   (Stop hook, `opusplan`, `/baton:init`) is rewritten by an anchored table:
   every entry must match exactly once or the script fails.
6. **Guarded patterns** live in a data file (`plugins/baton/opencode/guarded-commands`,
   one pattern per line) so they are editable and testable. Besides the anchored
   `git commit *` forms there are unanchored ones (`* git commit *`,
   `*/git commit *`) for `env git commit`, `sudo git push` or a path to git; they
   also ask for harmless text that contains the command. Checked with a real run:
   without them `env git commit` ran, with them it was asked.
7. **Manifest and safety:** `<dest>/baton/manifest` lists installed files;
   a file that is not in the manifest is never overwritten without `--force`;
   `--dry-run` writes nothing; `--prune` removes only manifest entries no
   longer generated. The manifest is untrusted input: an entry must be under
   `agents/`, `skills/baton-`, `commands/baton/` or `baton/`, else the install
   stops (symlinked config folders are still fine), and so does an entry whose
   path goes through a symlinked folder below the top-level one, because the
   deletion would land outside the destination (a link as the final file is
   removed, not followed). `--uninstall` checks every
   entry with the same rule before deleting anything, removes only the listed
   files, then the folders left empty, the manifest and `baton/`; it rejects
   `--force`, `--prune`, `--model`, `--delegation` and `--print-snippet`, and
   leaves the `opencode.json` edits to the user. The installer prints a JSON `permissions` snippet (to
   cover the main `build` session) and never edits the user's `opencode.json`.
8. **Model pins:** `install.sh --model role=provider/model` (repeatable) pins an
   agent. Roles are the agent file names in the source; the value is validated
   (`[A-Za-z0-9._:@#/-]`, one `/`) before anything is written, and written
   quoted. Pins are not remembered: re-installing without `--model` drops them,
   and the installer prints `agents/<id>.md: model <old> dropped; pass --model
<id>=<old> to keep it`. A pin that matches `opencode/retaining-models` warns
   on stderr and still installs; a missing list skips the check with a warning.
   No catalog is queried.
9. **Reword principle 4** in `AGENTS.md`: aliases in Claude Code; in opencode
   no `model`, inherited from the session; never a hardcoded ID.

## Models

Free Zen models rotate, so shipped files never name one. Agents carry no
`model` and inherit the session model, which is always valid. Install-time
resolution from the Zen catalog is **out of scope**: parsing its nested JSON
would need `jq` or `python`, against principle 7.

### Pinning a model from any provider

`--model role=provider/model` takes any model opencode can run, not only Zen
free ones: a provider configured in opencode (for example a hosted API with the
user's own key) works the same way. The value is `provider/` followed by the
model ID exactly as `opencode models` prints it, and that ID can contain its own
slash, so the pin can read `provider/org/model` (an `nvidia` model is listed as
`nvidia/nvidia/nemotron-...`; the shorter `nvidia/nemotron-...` gives "Model
unavailable"). Check the spelling with `opencode models | grep <name>` before
installing.

- `opencode/retaining-models` only knows Zen free models. A model from another
  provider is not warned about: read that provider's data policy before pinning
  it on private code.
- A pin in a global install (`--scope global`) also applies in every project.
  A project agent file without `model` does not clear it, because opencode
  merges the files by agent name (observed). To go back to inheriting, reinstall
  the global files without `--model`.

### Which free models are safe for private code

From the Zen privacy page (V, 2026-11-28). The IDs of the models that keep data
live in `plugins/baton/opencode/retaining-models`, the file `install.sh` reads
to warn on `--model`; this table keeps the reasons. The list is a dated
snapshot: a model that is absent is not known to be safe. The providers follow a
zero-retention, no-training policy except for these free models, which must not
see private code:

| Model                                                       | Data handling                                                     |
| ----------------------------------------------------------- | ----------------------------------------------------------------- |
| `big-pickle`                                                | collected data may be used to improve the model                   |
| `tidepool-alpha-free`, `seaglass-alpha-free`, `iceman-free` | stealth; retained and used to improve the model                   |
| `flint-40b-free`                                            | may be used to improve the model; retained 30 days                |
| `nemotron-3.5-lightning-free`, `nemotron-3.5-super-vl-free` | NVIDIA trial endpoints: logged, "do not submit confidential data" |
| `beam-free`                                                 | not used for training, retained 30 days; regional restrictions    |

The free chat models that remain are `deepseek-v4.1-flash-free` and
`hy4-flash-free` (both documented as zero-retention and no-training) and
`mimo-v2.6-flash-free` (not in the exceptions, so the default applies, but its
own entry states no policy). `jev-1.13-free` has no tool use. All free models
are "limited time": a pinned ID can disappear, and a missing model fails the
agent ("Model unavailable") instead of falling back (observed when a configured
provider model was unavailable); whether a pin falls back to the session model
is U.

Rotation seen in the same session: a configured paid provider model returned
"Model unavailable" and one free model had an expired key, so opencode fell back
to a stealth model that retains data. Pin models deliberately; do not rely on
the fallback.

### Role fit, measured

Small task set on the three safe free models, installed with `install.sh` into a
scratch repo (a two-file Python function, a plain `check.sh`), run with
`opencode run --agent <role> -m opencode/<model>`, one run per cell:

- `reader`: where is `divide` defined and who calls it, with `path:line`.
- `planner`: plan a fix (raise on zero) with tasks and a verifiable done-when,
  without editing.
- `implementer`: one task (guard plus one test), verify with `bash check.sh`,
  no commit.

| Model                      | reader     | planner    | implementer                                                        |
| -------------------------- | ---------- | ---------- | ------------------------------------------------------------------ |
| `deepseek-v4.1-flash-free` | pass, 10 s | pass, 23 s | pass, 16 s                                                         |
| `hy4-flash-free`           | pass, 11 s | pass, 17 s | pass, 36 s (also reverted the bytecode cache it regenerated)       |
| `mimo-v2.6-flash-free`     | pass, 21 s | pass, 69 s | pass, 45 s (ran an unrequested mutation check on a throwaway copy) |

"Pass" means: correct `path:line` evidence; no files edited, tasks with a
done-when and the project's verify command, and the `baton-design-patterns`
(now `baton-design-guide`) skill loaded; the change stayed in the two intended files, the check passed, the
guard raises, and nothing was committed. All three loaded the skill, read
`AGENTS.md` and followed the roles. No rate limit appeared in nine runs.

How far to trust it: one run per cell on a toy task. It shows the free models
call tools correctly and obey the role prompts; it does not show they plan well
on a real multi-file design or hold up over a long session. A planner outcome on
a real task is still unmeasured, and a bad plan costs more than the tokens saved.

### Recommendation

- Ship no `model` (inherit the session's), as today. A pinned model that
  disappears gives "Model unavailable", with no fallback.
- Pin per role at install time with `install.sh --model role=provider/model`
  (repeatable); it survives only until the next install without `--model`. For
  users who want free models: `reader` on `deepseek-v4.1-flash-free` (fastest, correct evidence);
  `implementer` and `planner` on `hy4-flash-free` or `deepseek-v4.1-flash-free`.
  Keep the session model for non-trivial plans until a planner is tested on a
  real task.
- Never pin a stealth or retaining model for private code.
- If an optional `--model role=provider/model` flag is added to `install.sh`, the
  user supplies the ID; the installer never picks one and never queries the
  catalog.

To re-check later: list models with `opencode models` (or the public catalog at
`https://opencode.ai/inference/v1/models`, filter `cost.text.input.price == 0`
and `capabilities.tools.supported`), re-read the Zen privacy page, and rerun the
three tasks above.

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
