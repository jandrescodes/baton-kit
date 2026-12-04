#!/usr/bin/env bash
# shellcheck disable=SC2016 # single quotes hold literal backticks and ${...} text to match or emit
# Install baton into opencode. Builds the opencode files from plugins/baton/ in
# a staging folder, then copies them to the destination. Claude Code files are
# never touched; nothing generated is kept in the repo.
set -eu

R="$(cd "$(dirname "$0")" && pwd)"
SRC="$R/plugins/baton"
SCOPE=global
DEST=""
DRY=0
FORCE=0
PRUNE=0
SNIPPET=0
UNINSTALL=0
DELEG_SET=0
DELEGATION=auto
PINS=""

usage() {
  cat <<USAGE
Usage: install.sh [--scope global|project] [--dest DIR] [--src DIR]
                  [--dry-run] [--force] [--prune] [--print-snippet] [--uninstall]
                  [--delegation auto|ask|off] [--model ROLE=PROVIDER/MODEL]...

  --scope   global (default): ~/.config/opencode; project: ./.opencode
  --dest    install into DIR instead (overrides --scope)
  --src     plugin source folder (default: plugins/baton)
  --dry-run list what would be installed and write nothing
  --force   overwrite files at the destination that baton did not install
  --prune   remove files baton installed earlier that are no longer generated
  --delegation  auto (default), ask or off: how the agents are used, fixed at
                install time because opencode reads no .baton.conf
  --model   pin an agent to a model, e.g. reader=opencode/deepseek-v4.1-flash-free;
            repeatable, ROLE is an agent name; without it an agent inherits the
            session model. A pin that disappears fails the agent: there is no
            fallback. Warns when the model is in opencode/retaining-models.
  --print-snippet  print only the JSON permissions to merge into opencode.json
  --uninstall  remove what the manifest lists, then the folders left empty and
            the manifest; files that are not in it stay. Honors --scope, --dest
            and --dry-run; cannot be combined with --force, --prune, --model,
            --delegation or --print-snippet. opencode.json is never edited.
USAGE
}

die() { echo "install.sh: $1" >&2; exit 1; }

# Replace one literal (possibly multi-line) text in a file. The text must occur
# exactly once, so a source edit that moves it fails the install instead of
# silently leaving Claude-only wording behind.
rewrite() {
  local file="$1" old="$2" new="$3" c rest n
  c="$(cat "$file"; printf x)"; c="${c%x}"
  rest="${c//"$old"/}"
  n=$(( (${#c} - ${#rest}) / ${#old} ))
  [ "$n" -eq 1 ] || die "rewrite: expected 1 match, found $n, in ${file#"$STAGE"/}: ${old%%$'\n'*}"
  printf '%s' "${c/"$old"/"$new"}" > "$file"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --scope) [ $# -ge 2 ] || die "--scope needs a value"; SCOPE="$2"; shift 2 ;;
    --dest)  [ $# -ge 2 ] || die "--dest needs a value"; DEST="$2"; shift 2 ;;
    --src)   [ $# -ge 2 ] || die "--src needs a value"; SRC="$2"; shift 2 ;;
    --delegation) [ $# -ge 2 ] || die "--delegation needs a value: auto|ask|off"; DELEGATION="$2"; DELEG_SET=1; shift 2 ;;
    --model) [ $# -ge 2 ] || die "--model needs a value: role=provider/model"; case "$2" in *$'\n'*) die "--model: invalid character in model (allowed: A-Z a-z 0-9 . _ : @ # / -)" ;; esac; PINS="$PINS$2"$'\n'; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --force) FORCE=1; shift ;;
    --prune) PRUNE=1; shift ;;
    --print-snippet) SNIPPET=1; shift ;;
    --uninstall) UNINSTALL=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown option: $1" ;;
  esac
done

if [ "$UNINSTALL" -eq 1 ]; then
  bad=""
  [ "$FORCE" -eq 0 ] || bad="$bad --force"
  [ "$PRUNE" -eq 0 ] || bad="$bad --prune"
  [ -z "$PINS" ] || bad="$bad --model"
  [ "$DELEG_SET" -eq 0 ] || bad="$bad --delegation"
  [ "$SNIPPET" -eq 0 ] || bad="$bad --print-snippet"
  [ -z "$bad" ] || die "--uninstall cannot be combined with:$bad"
fi

# The manifest is untrusted input: prune and uninstall delete what it lists, so
# an entry must not point outside the folders baton generates.
check_entry() {
  case "$1" in
    /*|*..*) die "manifest lists an unsafe path: $1" ;;
    agents/*|skills/baton-*|commands/baton/*|baton/*) ;;
    *) die "manifest lists a path baton does not own: $1" ;;
  esac
}

# Deleting follows directories, so a symlinked folder below the top-level one
# would redirect a deletion outside DEST. The top-level folders may be links
# (dotfiles setups) and the final file may be a link (it is removed, not followed).
check_links() {
  local rest="${1#*/}" cur="${1%%/*}" part
  while [ "${rest#*/}" != "$rest" ]; do
    part="${rest%%/*}"; rest="${rest#*/}"; cur="$cur/$part"
    [ ! -L "$DEST/$cur" ] || die "manifest entry goes through a symlinked folder, refusing: $1 ($cur)"
  done
}

# Remove the folders that became empty above a deleted entry, stopping at the
# first one that still holds something.
rmdir_up() {
  local d
  d="$(dirname "$1")"
  while [ "$d" != . ]; do rmdir "$DEST/$d" 2>/dev/null || break; d="$(dirname "$d")"; done
}

case "$DELEGATION" in auto|ask|off) ;; *) die "--delegation must be auto|ask|off, got: $DELEGATION" ;; esac

case "$SCOPE" in
  global) : "${DEST:=$HOME/.config/opencode}" ;;
  project) : "${DEST:=$PWD/.opencode}" ;;
  *) die "--scope must be global or project" ;;
esac

if [ "$UNINSTALL" -eq 1 ]; then
  MAN="$DEST/baton/manifest"
  if [ ! -f "$MAN" ]; then echo "nothing to uninstall: no manifest at $MAN"; exit 0; fi
  # Every entry is checked before the first deletion.
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    check_entry "$f"
    check_links "$f"
  done < "$MAN"
  verb=""; [ "$DRY" -eq 1 ] && verb="dry run: "
  echo "${verb}uninstalling from $DEST"
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    # Directories are never removed here, only files and links, so a folder
    # that holds someone else's files survives.
    if [ -L "$DEST/$f" ] || [ -f "$DEST/$f" ]; then
      printf '  %-9s %s\n' removed "$f"
      if [ "$DRY" -eq 0 ]; then rm -f "$DEST/$f"; rmdir_up "$f"; fi
    fi
  done < "$MAN"
  if [ "$DRY" -eq 0 ]; then
    rm -f "$MAN"
    rmdir_up baton/manifest
    echo
    echo "opencode.json was not edited. Remove by hand the permissions snippet you"
    echo "merged and the \"instructions\" entry that points at baton's template."
  fi
  exit 0
fi

[ -d "$SRC/skills" ] || die "no skills folder in source: $SRC"

# --model pins are checked before anything is staged or written. Roles are the
# agent file names of the source, not a fixed list. The value ends up inside a
# quoted YAML scalar, so only a conservative character set is accepted.
roles=""
for f in "$SRC"/agents/*.md; do [ -f "$f" ] && roles="$roles $(basename "$f" .md)"; done
seen=" "
while IFS= read -r p; do
  [ -n "$p" ] || continue
  case "$p" in *=*) ;; *) die "--model: expected role=provider/model, got: $p" ;; esac
  r="${p%%=*}"; v="${p#*=}"
  case "$roles " in *" $r "*) ;; *) die "--model: unknown role '$r' (roles:$roles)" ;; esac
  case "$seen" in *" $r "*) die "--model: role '$r' given twice" ;; esac
  seen="$seen$r "
  [ -n "$v" ] || die "--model: empty model for role '$r'"
  case "$v" in *[!A-Za-z0-9._:@#/-]*) die "--model: invalid character in model for '$r' (allowed: A-Z a-z 0-9 . _ : @ # / -)" ;; esac
  case "$v" in */*) ;; *) die "--model: model for '$r' must be provider/model, got: $v" ;; esac
done <<< "$PINS"

pin_of() {
  local p
  while IFS= read -r p; do
    [ "${p%%=*}" = "$1" ] && { printf '%s' "${p#*=}"; return; }
  done <<< "$PINS"
  return 0
}

# A pinned model that keeps data is allowed, with a warning. The list is a
# dated snapshot read from a file; no catalog is queried.
if [ -n "$PINS" ]; then
  RET="$SRC/opencode/retaining-models"
  if [ -r "$RET" ]; then
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      m="${p#*=}"; m="${m#*/}"; m="${m%%#*}"
      if grep -vE '^[[:space:]]*(#|$)' "$RET" | grep -qxF -- "$m"; then
        echo "install.sh: warning: $m is listed in opencode/retaining-models: its provider may keep prompts or train on them, so do not use it on private code" >&2
      fi
    done <<< "$PINS"
  else
    echo "install.sh: warning: cannot read $RET; the privacy check for pinned models was skipped" >&2
  fi
fi

# The same guarded patterns as the agents, as global rules, so the main session
# asks too. It is printed, never merged: opencode.json belongs to the user.
GUARD="$SRC/opencode/guarded-commands"
[ -s "$GUARD" ] || die "missing or empty $GUARD"
guards="$(grep -vE '^[[:space:]]*(#|$)' "$GUARD")"
# shellcheck disable=SC1003 # the backslash in the pattern is a literal character to reject
case "$guards" in *'"'*|*'\'*) die "guarded-commands: quotes and backslashes are not supported" ;; esac

snippet() {
  local sep=""
  printf '{\n  "$schema": "https://opencode.ai/config.json",\n  "permissions": ['
  while IFS= read -r g; do
    printf '%s\n    { "action": "shell", "resource": "%s", "effect": "ask" }' "$sep" "$g"
    sep=","
  done <<< "$guards"
  printf '\n  ]\n}\n'
}
if [ "$SNIPPET" -eq 1 ]; then snippet; exit 0; fi

STAGE="$(mktemp -d)"; LISTS="$(mktemp -d)"
trap 'rm -rf "$STAGE" "$LISTS"' EXIT

# Skills are installed as baton-<id> so they never shadow, or get shadowed by,
# a user's own skill with the same ID; references to sibling skills follow.
ids=""
for d in "$SRC"/skills/*/; do ids="$ids $(basename "$d")"; done

for id in $ids; do
  [ -f "$SRC/skills/$id/SKILL.md" ] || die "skill $id: missing SKILL.md"
  out="$STAGE/skills/baton-$id"
  mkdir -p "$out"
  expr=""
  for other in $ids; do expr="$expr;s/\`$other\`/\`baton-$other\`/g"; done
  # Files next to SKILL.md (area guides) are copied too, with the same sibling
  # rewrites. ${CLAUDE_SKILL_DIR}/ is Claude Code only: opencode lists the
  # skill's files and its base directory itself, so a bare file name is enough.
  for sf in "$SRC/skills/$id"/*.md; do
    n="$(basename "$sf")"
    sed -e "s/^name: $id\$/name: baton-$id/" -e "${expr#;}" -e 's|\${CLAUDE_SKILL_DIR}/||g' "$sf" > "$out/$n"
  done
  grep -qx "name: baton-$id" "$out/SKILL.md" || die "skill $id: frontmatter name not rewritten"
done

# What the delegation mode says in opencode, where it is fixed at install time.
case "$DELEGATION" in
  auto) mode_text='Delegation is set to auto: delegate by the rule above without being asked.'
        agent_note='' ;;
  ask)  mode_text='Delegation is set to ask: propose the agent that fits and wait for a yes before delegating.'
        agent_note=' Delegation is set to ask, so propose this agent and wait for a yes before using it.' ;;
  off)  mode_text='Delegation is set to off: never delegate unless the user names an agent.'
        agent_note=' Delegation is set to off, so use this agent only when the user names it.' ;;
esac

# Claude-only wording in the workflow skill: the command name, the Stop hook
# (opencode has no blocking stop hook) and the opusplan model setting.
wf="$STAGE/skills/baton-workflow/SKILL.md"
if [ -f "$wf" ]; then
  rewrite "$wf" '`/baton:init` once: it finds
the verify command so the `Stop` hook can enforce step 4.' '`/baton/init` once: it finds
the verify command that step 4 uses. opencode has no blocking stop hook, so
nothing enforces step 4 automatically: check it yourself before reporting.'
  rewrite "$wf" 'Delegation mode: the `delegation` key in `.baton.conf` sets how the rule applies and the session reminder states it. `auto` (default) delegates by the rule, `ask` proposes the agent and waits for a yes, `off` never delegates unless the user names an agent.' "$mode_text"
  rewrite "$wf" '- To run the _main_ session on a strong model while planning, the user can set
  `/model opusplan` (strong model in plan mode, balanced one when executing).
  This skill does not change the session model.
' ''
fi

# Template and command. The command points at the installed template, relative
# to the working directory for a project install so the path stays portable.
if [ -f "$SRC/templates/CLAUDE.md" ]; then
  mkdir -p "$STAGE/baton/templates"
  cp "$SRC/templates/CLAUDE.md" "$STAGE/baton/templates/CLAUDE.md"
  rewrite "$STAGE/baton/templates/CLAUDE.md" '- Mode: the `delegation` key in `.baton.conf` (`auto` default, `ask`, `off`) sets how strictly this applies; the session reminder states it.' "- Mode: $mode_text"
fi
case "$DEST" in
  "$PWD"/*) tpl="${DEST#"$PWD"/}/baton/templates/CLAUDE.md" ;;
  *) tpl="$DEST/baton/templates/CLAUDE.md" ;;
esac
for c in "$SRC"/commands/*.md; do
  [ -f "$c" ] || continue
  name="$(basename "$c" .md)"
  mkdir -p "$STAGE/commands/baton"
  out="$STAGE/commands/baton/$name.md"
  grep -v '^argument-hint:' "$c" > "$out"
  if [ "$name" = init ]; then
    rewrite "$out" '`${CLAUDE_PLUGIN_ROOT}/templates/CLAUDE.md`' "\`$tpl\`"
    rewrite "$out" 'Prefer one command that exercises the whole change. The `Stop` hook supports a
single `verify_command` and only recognizes it when the Bash call contains it
verbatim, so write it exactly as it will be run. If the project documents
several required commands, pick the main one and tell the user about the rest.' 'Prefer one command that exercises the whole change and write it exactly as it
will be run. If the project documents several required commands, pick the main
one and tell the user about the rest. opencode does not enforce it
automatically; the implementer and the workflow skill use it as the check.'
    rewrite "$out" 'verify_command=<command>
commit_guard=ask
delegation=auto
```

`delegation` is `auto` (delegate to the agents by the `workflow` thresholds),
`ask` (propose the agent and wait for a yes) or `off` (never delegate unless the
user names an agent). Write `auto` unless the user asks for another mode.
' 'verify_command=<command>
```
'
  fi
done

# Agents: opencode has no model aliases, tool lists, or skill preloading, and
# the agent ID is the file name. So `name`, `tools`, `model`, `skills` and
# `color` are dropped (no `model` means the session model is inherited, unless
# --model pins one) and the tool list becomes permission rules. Rules are last-match-wins.
rule() { printf '  - action: "%s"\n    resource: "%s"\n    effect: %s\n' "$1" "$2" "$3"; }

for f in "$SRC"/agents/*.md; do
  id="$(basename "$f" .md)"
  fm="$(awk 'NR==1&&$0=="---"{f=1;next} f&&$0=="---"{exit} f' "$f")"
  desc="$(printf '%s\n' "$fm" | grep -m1 '^description:')" || die "agent $id: missing single-line description"
  tools="$(printf '%s\n' "$fm" | sed -n 's/^tools:[[:space:]]*//p')"
  skills="$(printf '%s\n' "$fm" | awk '/^skills:/{s=1;next} s&&/^  - /{print $2;next} {s=0}')"

  allowed=" "
  if [ -n "$tools" ]; then
    for t in $(printf '%s' "$tools" | tr ',' ' '); do
      case "$t" in
        Read) a="read" ;; Grep) a="grep" ;; Glob) a="glob" ;;
        WebFetch) a=webfetch ;; WebSearch) a=websearch ;;
        Bash) a=shell ;; Edit|Write) a=edit ;;
        *) die "agent $id: tool '$t' has no opencode equivalent" ;;
      esac
      allowed="$allowed$a "
    done
  else
    # No tool list means every tool; only the guarded commands are restricted.
    allowed=" read grep glob webfetch websearch shell edit subagent "
  fi

  out="$STAGE/agents/$id.md"
  mkdir -p "$STAGE/agents"
  {
    echo "---"
    echo "$desc$agent_note"
    echo "mode: subagent"
    pin="$(pin_of "$id")"
    [ -z "$pin" ] || echo "model: \"$pin\""
    echo "permissions:"
    # A tool list is an allowlist in Claude Code: everything not named is off,
    # MCP tools and code execution included. Deny all first; later rules win.
    [ -n "$tools" ] && rule "*" "*" deny
    for a in read grep glob webfetch websearch shell edit subagent; do
      case "$allowed" in *" $a "*) rule "$a" "*" allow ;; *) rule "$a" "*" deny ;; esac
    done
    case "$allowed" in
      *" shell "*) while IFS= read -r g; do rule shell "$g" ask; done <<< "$guards" ;;
    esac
    # A preloaded skill must stay loadable under the deny-all rule above.
    [ -n "$tools" ] && for sk in $skills; do rule skill "baton-$sk" allow; done
    echo "---"
    awk 'c>=2{print} $0=="---"&&c<2{c++}' "$f"
    for sk in $skills; do
      [ -f "$SRC/skills/$sk/SKILL.md" ] || die "agent $id: skill '$sk' not found"
      printf '\nBefore starting, load the `baton-%s` skill.\n' "$sk"
    done
  } > "$out"
done

# Copy with a manifest of what this installer owns. A file already at the
# destination that is not in the manifest belongs to someone else: it is never
# overwritten without --force. Everything is checked before anything is written.
MAN="$DEST/baton/manifest"
GEN="$LISTS/generated"; OLD="$LISTS/old"; KEEP="$LISTS/keep"
(cd "$STAGE" && find . -type f | sed 's|^\./||' | LC_ALL=C sort) > "$GEN"
: > "$OLD"
if [ -f "$MAN" ]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    # --prune deletes what the manifest lists, so a tampered manifest must not
    # be able to point outside the folders baton generates.
    check_entry "$f"
    check_links "$f"
    printf '%s\n' "$f" >> "$OLD"
  done < "$MAN"
fi

conflicts=0
while IFS= read -r f; do
  if { [ -e "$DEST/$f" ] || [ -L "$DEST/$f" ]; } && ! grep -qxF -- "$f" "$OLD"; then
    if [ "$FORCE" -eq 1 ]; then continue; fi
    echo "refusing to overwrite a file that is not baton's: $DEST/$f" >&2
    conflicts=1
  fi
done < "$GEN"
[ "$conflicts" -eq 0 ] || die "nothing was written; use --force to overwrite"

: > "$KEEP"
verb=""; [ "$DRY" -eq 1 ] && verb="dry run: "
echo "${verb}installing into $DEST"
while IFS= read -r f; do
  if [ ! -e "$DEST/$f" ] && [ ! -L "$DEST/$f" ]; then st=new
  elif cmp -s "$STAGE/$f" "$DEST/$f"; then st=unchanged
  else st=updated; fi
  # Pins are not remembered: re-installing without --model drops them.
  case "$f" in
    agents/*.md)
      if [ "$st" = updated ] && grep -qxF -- "$f" "$OLD"; then
        oldm="$(awk 'NR==1&&$0=="---"{f=1;next} f&&$0=="---"{exit} f' "$DEST/$f" | sed -n 's/^model: "\(.*\)"$/\1/p')"
        newm="$(awk 'NR==1&&$0=="---"{f=1;next} f&&$0=="---"{exit} f' "$STAGE/$f" | sed -n 's/^model: "\(.*\)"$/\1/p')"
        if [ -n "$oldm" ] && [ "$oldm" != "$newm" ]; then
          aid="$(basename "$f" .md)"
          echo "$f: model $oldm dropped; pass --model $aid=$oldm to keep it" >&2
        fi
      fi ;;
  esac
  printf '  %-9s %s\n' "$st" "$f"
  if [ "$DRY" -eq 0 ] && [ "$st" != unchanged ]; then
    mkdir -p "$(dirname "$DEST/$f")"
    rm -f "$DEST/$f"
    cp "$STAGE/$f" "$DEST/$f"
  fi
done < "$GEN"

while IFS= read -r f; do
  grep -qxF -- "$f" "$GEN" && continue
  if [ "$PRUNE" -eq 1 ]; then
    printf '  %-9s %s\n' removed "$f"
    if [ "$DRY" -eq 0 ]; then
      rm -f "$DEST/$f"
      rmdir_up "$f"
    fi
  else
    printf '  %-9s %s\n' stale "$f (no longer generated; --prune removes it)"
    printf '%s\n' "$f" >> "$KEEP"
  fi
done < "$OLD"

if [ "$DRY" -eq 0 ]; then
  mkdir -p "$DEST/baton"
  cat "$GEN" "$KEEP" | LC_ALL=C sort -u > "$MAN"
fi

if [ "$DRY" -eq 0 ]; then
  echo
  echo "To make the main session ask before commits and pushes too, merge this"
  echo "into opencode.json (agents already carry it; nothing was edited):"
  echo
  snippet
  echo
  echo "Optional, to load baton's team rules in every session, add to opencode.json:"
  echo "  \"instructions\": [\"$tpl\"]"
fi
