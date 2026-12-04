#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2013 # literal ${...} patterns; the greped names contain no spaces
# Structural checks that need no network and no Claude CLI.
set -u
R="$(cd "$(dirname "$0")/.." && pwd)"; P="$R/plugins/baton"
fail=0
bad() { echo "FAIL: $1"; fail=1; }
fm() { sed -n '/^---$/,/^---$/p' "$1" | sed '1d;$d' | grep -E "^$2:" | head -1 | cut -d: -f2- | sed 's/^[[:space:]]*//'; }

for j in "$R/.claude-plugin/marketplace.json" "$P/.claude-plugin/plugin.json" "$P/hooks/hooks.json"; do
  python3 -m json.tool "$j" >/dev/null 2>&1 || bad "invalid JSON: ${j#"$R"/}"
done

bash "$R/install.sh" --print-snippet | python3 -m json.tool >/dev/null 2>&1 || bad "install.sh --print-snippet: invalid JSON"

for a in "$P"/agents/*.md; do
  n="$(basename "$a" .md)"
  [ "$(fm "$a" name)" = "$n" ] || bad "agent $n: frontmatter name must equal file name"
  [ -n "$(fm "$a" description)" ] || bad "agent $n: missing description"
  case "$(fm "$a" model)" in opus|sonnet|haiku|fable|inherit) ;; *) bad "agent $n: model must be an alias (opus|sonnet|haiku|fable|inherit), got '$(fm "$a" model)'";; esac
done

for s in "$P"/skills/*/; do
  n="$(basename "$s")"; f="$s/SKILL.md"
  [ -f "$f" ] || { bad "skill $n: missing SKILL.md"; continue; }
  [ "$(fm "$f" name)" = "$n" ] || bad "skill $n: frontmatter name must equal folder name"
  [ -n "$(fm "$f" description)" ] || bad "skill $n: missing description"
done

for s in "$P"/skills/*/; do
  for ref in $(grep -o '\${CLAUDE_SKILL_DIR}/[A-Za-z0-9._-]*' "$s/SKILL.md" | sed 's|.*/||' | sort -u); do
    [ -f "$s/$ref" ] || bad "skill $(basename "$s"): SKILL.md points to missing file $ref"
  done
  for af in "$s"*.md; do
    an="$(basename "$af")"
    [ "$an" = SKILL.md ] && continue
    grep -qF "\${CLAUDE_SKILL_DIR}/$an" "$s/SKILL.md" || bad "skill $(basename "$s"): area file $an is not referenced from SKILL.md"
  done
done

# Area files cite each other as `file.md` (same skill) or `skill`'s `file.md`.
for f in "$P"/skills/*/*.md; do
  here="$(basename "$(dirname "$f")")"
  while IFS= read -r ref; do
    case "$ref" in
      *"'s "*) sk="${ref%%\`\'s *}"; sk="${sk#\`}"; nm="${ref##*\`\'s \`}"; nm="${nm%\`}" ;;
      *) sk="$here"; nm="${ref#\`}"; nm="${nm%\`}" ;;
    esac
    case "$nm" in AGENTS.md|CLAUDE.md|README.md|CHANGELOG.md) continue ;; esac
    [ -f "$P/skills/$sk/$nm" ] || bad "${f#"$R"/}: reference to missing $sk/$nm"
  done < <(grep -oE "(\`[a-z-]+\`'s )?\`[A-Za-z-]+\.md\`" "$f" | sort -u)
done

for c in "$P"/commands/*.md; do
  [ -n "$(fm "$c" description)" ] || bad "command $(basename "$c" .md): missing description"
done
[ -f "$P/templates/CLAUDE.md" ] || bad "missing templates/CLAUDE.md"
grep -q 'templates/CLAUDE.md' "$P"/commands/init.md || bad "init command no longer references the template"

G="$P/opencode/guarded-commands"
if [ -s "$G" ]; then
  rules="$(grep -vE '^[[:space:]]*(#|$)' "$G")"
  [ -n "$rules" ] || bad "opencode/guarded-commands has no patterns"
  while IFS= read -r l; do
    case "$l" in "git "*|"* git "*|"*/git "*|"bash -c "*|"sh -c "*) ;; *) bad "opencode/guarded-commands: pattern must start with 'git ', '* git ', '*/git ', 'bash -c ' or 'sh -c ': $l";; esac
  done <<< "$rules"
  grep -qxF 'git commit *' <<< "$rules" || bad "opencode/guarded-commands: missing 'git commit *'"
  grep -qxF 'git push *' <<< "$rules" || bad "opencode/guarded-commands: missing 'git push *'"
else
  bad "missing or empty opencode/guarded-commands"
fi

RM="$P/opencode/retaining-models"
if [ -f "$RM" ]; then
  grep -qvE '^[[:space:]]*(#|$)' "$RM" || bad "opencode/retaining-models has no model IDs"
else
  bad "missing opencode/retaining-models"
fi

ver="$(grep -m1 '"version"' "$P/.claude-plugin/plugin.json" | sed -E 's/.*"version"[^"]*"([^"]+)".*/\1/')"
grep -q "badge/plugin-$ver-" "$R/README.md" || bad "README badge does not match plugin.json version $ver"
grep -qE "^\[$ver\]: " "$R/CHANGELOG.md" || bad "CHANGELOG has no link reference for $ver"
grep -qE "^\[Unreleased\]: .*/compare/$ver\.\.\.HEAD\$" "$R/CHANGELOG.md" || bad "CHANGELOG [Unreleased] link must compare $ver...HEAD"
[ "$(grep -m1 -E '^## \[[0-9]' "$R/CHANGELOG.md" | sed -E 's/^## \[([^]]+)\].*/\1/')" = "$ver" ] || bad "top CHANGELOG release does not match plugin.json version $ver"

for cmd in $(grep -o 'hooks/[A-Za-z0-9._-]*\.sh' "$P/hooks/hooks.json" | sort -u); do
  [ -x "$P/$cmd" ] || bad "hook script missing or not executable: $cmd"
done
for sh in "$P"/hooks/*.sh "$R"/tests/*.sh; do bash -n "$sh" || bad "syntax: ${sh#"$R"/}"; done

[ "$fail" -eq 0 ] && echo "validate: ok"
exit "$fail"
