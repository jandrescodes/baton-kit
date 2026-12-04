#!/usr/bin/env bash
# shellcheck disable=SC2015 # "A && B || bad" is intended: bad runs on either failure
# shellcheck disable=SC2016 # single quotes hold literal backticks and ${...} text to match
# Checks the opencode installer's output. Pure bash, runs in a temp folder.
set -u
R="$(cd "$(dirname "$0")/.." && pwd)"; P="$R/plugins/baton"
fail=0
bad() { echo "FAIL: $1"; fail=1; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT

SRC_OVERRIDE="${BATON_TEST_SRC:-$P}"
bash "$R/install.sh" --src "$SRC_OVERRIDE" --dest "$T/out" >/dev/null 2>"$T/err" || bad "install.sh failed: $(cat "$T/err")"

for s in "$SRC_OVERRIDE"/skills/*/; do
  id="$(basename "$s")"; f="$T/out/skills/baton-$id/SKILL.md"
  [ -f "$f" ] || { bad "skill $id: not installed as baton-$id"; continue; }
  [ "$(sed -n 's/^name: //p' "$f" | head -1)" = "baton-$id" ] || bad "skill $id: name must equal folder baton-$id"
  # Stripping the prefix must give back the source: only baton- was added.
  # The workflow skill also gets Claude-only wording rewritten; it is checked below.
  [ "$id" = workflow ] || [ "$(sed 's/baton-//g' "$f")" = "$(sed 's|\${CLAUDE_SKILL_DIR}/||g' "$s/SKILL.md")" ] || bad "skill $id: body differs from source beyond the baton- prefix"
  # Area guides next to SKILL.md must be installed too, with no Claude-only path left.
  for g in "$s"*.md; do
    [ "$(basename "$g")" = SKILL.md ] && continue
    [ -f "$T/out/skills/baton-$id/$(basename "$g")" ] || { bad "skill $id: $(basename "$g") not installed"; continue; }
    [ "$(sed 's/baton-//g' "$T/out/skills/baton-$id/$(basename "$g")")" = "$(sed 's|\${CLAUDE_SKILL_DIR}/||g' "$g")" ] || bad "skill $id: $(basename "$g") differs from source beyond the baton- prefix"
  done
done

grep -q '`baton-refactor-audit`' "$T/out/skills/baton-design-guide/SKILL.md" 2>/dev/null || bad "design-guide: reference to refactor-audit not rewritten"

# Agents: each rule flattened to "action resource effect".
flat() { awk '/^  - action:/{a=$3; gsub(/"/,"",a)} /^    resource:/{r=$0; sub(/^    resource: "/,"",r); sub(/"$/,"",r)} /^    effect:/{print a, r, $2}' "$1"; }
has() { flat "$1" | grep -qxF "$2"; }
fmof() { awk 'NR==1&&$0=="---"{f=1;next} f&&$0=="---"{exit} f' "$1"; }
bodyof() { awk 'c>=2{print} $0=="---"&&c<2{c++}' "$1"; }

for a in "$SRC_OVERRIDE"/agents/*.md; do
  id="$(basename "$a" .md)"; f="$T/out/agents/$id.md"
  [ -f "$f" ] || { bad "agent $id: not installed"; continue; }
  fmof "$f" | grep -qE '^(name|tools|model|skills|color):' && bad "agent $id: frontmatter keeps a Claude-only field"
  fmof "$f" | grep -qx 'mode: subagent' || bad "agent $id: missing mode: subagent"
  [ "$(fmof "$f" | grep '^description:')" = "$(fmof "$a" | grep '^description:')" ] || bad "agent $id: description changed"
  fmof "$a" | grep -q '^description:.*Use proactively' || bad "agent $id: source description lacks the proactive trigger"
  n="$(bodyof "$a" | wc -l)"
  [ "$(bodyof "$f" | head -n "$n")" = "$(bodyof "$a")" ] || bad "agent $id: body changed"
done

# A bare * is a YAML alias: opencode drops the whole agent without any warning.
grep -rnE '^  - (action|resource|effect): [^"a-z]' "$T/out/agents" >"$T/yaml" && bad "agents: unquoted YAML scalar: $(head -2 "$T/yaml" | tr '\n' ' ')"

for id in reader planner; do
  for a in shell edit subagent; do has "$T/out/agents/$id.md" "$a * deny" || bad "agent $id: $a must be denied"; done
done
for a in read grep glob; do has "$T/out/agents/reader.md" "$a * allow" || bad "agent reader: $a must be allowed"; done
for a in webfetch websearch; do
  has "$T/out/agents/reader.md" "$a * deny" || bad "agent reader: $a must be denied"
  has "$T/out/agents/planner.md" "$a * allow" || bad "agent planner: $a must be allowed"
done
for id in reader planner; do has "$T/out/agents/$id.md" '* * deny' || bad "agent $id: missing deny-all rule (MCP and code execution would stay open)"; done
has "$T/out/agents/implementer.md" '* * deny' && bad "agent implementer: must not deny everything"
has "$T/out/agents/planner.md" 'skill baton-design-guide allow' || bad "agent planner: preloaded skill must stay allowed"
grep -q 'load the `baton-design-guide` skill' "$T/out/agents/planner.md" || bad "agent planner: missing skill-load line"

while IFS= read -r g; do
  has "$T/out/agents/implementer.md" "shell $g ask" || bad "agent implementer: missing ask rule for $g"
done < <(grep -vE '^[[:space:]]*(#|$)' "$SRC_OVERRIDE/opencode/guarded-commands")

# Claude-only wording must not survive anywhere in the output.
if grep -rnE 'CLAUDE_PLUGIN_ROOT|CLAUDE_SKILL_DIR|/baton:init|opusplan|`Stop` hook|^argument-hint:|commit_guard|delegation=|`delegation` key' "$T/out" >"$T/leak"; then
  bad "Claude-only text left in the output: $(head -3 "$T/leak" | tr '\n' ' ')"
fi
grep -q '/baton/init' "$T/out/skills/baton-workflow/SKILL.md" || bad "workflow: /baton/init not referenced"
[ -f "$T/out/commands/baton/init.md" ] || bad "command: init not installed as commands/baton/init.md"
tpl="$(grep -o '`[^`]*baton/templates/CLAUDE.md`' "$T/out/commands/baton/init.md" 2>/dev/null | head -1 | tr -d '`')"
[ -n "$tpl" ] && [ -f "$tpl" ] || bad "command: init does not point at an installed template (got '$tpl')"

bash "$R/install.sh" --src "$SRC_OVERRIDE" --dest "$T/dry" --dry-run >/dev/null 2>&1
[ ! -e "$T/dry" ] || bad "--dry-run wrote files"

# Manifest behaviour: no-op rerun, foreign files, --force, --dry-run, --prune.
inst() { bash "$R/install.sh" --src "$SRC_OVERRIDE" "$@" 2>"$T/err"; }
tree() { (cd "$1" && find . -type f | LC_ALL=C sort | xargs -r sha1sum); }

M="$T/m"
inst --dest "$M" >/dev/null || bad "manifest: first install failed"
[ -s "$M/baton/manifest" ] || bad "manifest: not written"
before="$(tree "$M")"
out="$(inst --dest "$M")" || bad "manifest: rerun failed"
[ "$(tree "$M")" = "$before" ] || bad "manifest: rerun changed files"
printf '%s\n' "$out" | grep -qE '^  (new|updated) ' && bad "manifest: rerun is not a no-op"

echo local > "$M/agents/reader.md"
inst --dest "$M" >/dev/null || bad "manifest: owned file must be updated without --force"
grep -q '^mode: subagent' "$M/agents/reader.md" || bad "manifest: modified owned file not restored"

F="$T/f"; mkdir -p "$F/agents"; echo mine > "$F/agents/reader.md"
inst --dest "$F" >/dev/null && bad "foreign file: install must be refused"
[ "$(cat "$F/agents/reader.md")" = mine ] || bad "foreign file: was overwritten"
[ ! -e "$F/skills" ] && [ ! -e "$F/baton" ] || bad "foreign file: refused install still wrote files"
inst --dest "$F" --force >/dev/null || bad "foreign file: --force must overwrite"
grep -q '^mode: subagent' "$F/agents/reader.md" || bad "foreign file: --force did not overwrite"

echo drift > "$M/agents/planner.md"; before="$(tree "$M")"
inst --dest "$M" --dry-run >/dev/null || bad "dry-run on existing install failed"
[ "$(tree "$M")" = "$before" ] || bad "dry-run changed an existing install"

mkdir -p "$M/skills/baton-old"; echo old > "$M/skills/baton-old/SKILL.md"
echo mine > "$M/skills/own.md"
echo skills/baton-old/SKILL.md >> "$M/baton/manifest"
inst --dest "$M" >/dev/null || bad "stale entry: install failed"
[ -f "$M/skills/baton-old/SKILL.md" ] || bad "stale entry removed without --prune"
grep -qxF skills/baton-old/SKILL.md "$M/baton/manifest" || bad "stale entry dropped from the manifest without --prune"
inst --dest "$M" --prune >/dev/null || bad "--prune failed"
[ ! -e "$M/skills/baton-old" ] || bad "--prune left the stale file or folder"
grep -qxF skills/baton-old/SKILL.md "$M/baton/manifest" && bad "--prune kept the entry in the manifest"
[ "$(cat "$M/skills/own.md")" = mine ] || bad "--prune touched a file that is not in the manifest"

# A tampered manifest must not let --prune delete files outside baton's folders.
for evil in opencode.json skills/own.md agents.md commands/mine.md '/etc/hosts' 'agents/../opencode.json'; do
  X="$T/x"; rm -rf "$X"
  inst --dest "$X" >/dev/null || bad "tampered manifest: first install failed"
  echo keep > "$X/opencode.json"; mkdir -p "$X/skills" "$X/commands"
  echo keep > "$X/skills/own.md"; echo keep > "$X/agents.md"; echo keep > "$X/commands/mine.md"
  echo "$evil" >> "$X/baton/manifest"
  inst --dest "$X" --prune >/dev/null 2>&1 && bad "tampered manifest ($evil): install must be refused"
  for k in opencode.json skills/own.md agents.md commands/mine.md; do
    [ -f "$X/$k" ] || bad "tampered manifest ($evil): $k was deleted"
  done
done

# --uninstall: removes only what the manifest lists, validates every entry first.
snap() { (cd "$1" && find . | LC_ALL=C sort && find . -type f | LC_ALL=C sort | xargs -r sha1sum); }
unin() { bash "$R/install.sh" --uninstall "$@" >"$T/uout" 2>"$T/uerr"; }
U="$T/u"
inst --dest "$U" >/dev/null || bad "uninstall: first install failed"
mkdir -p "$U/skills/mine" "$U/agents" "$U/commands/other"
echo keep > "$U/skills/own.md"; echo keep > "$U/skills/mine/SKILL.md"
echo keep > "$U/agents/foreign.md"; echo keep > "$U/commands/other/x.md"; echo keep > "$U/opencode.json"
mkdir -p "$T/ufx"; for k in skills/own.md skills/mine/SKILL.md agents/foreign.md commands/other/x.md opencode.json; do mkdir -p "$T/ufx/$(dirname "$k")"; echo keep > "$T/ufx/$k"; done
before="$(snap "$U")"
unin --dest "$U" --dry-run || bad "uninstall: --dry-run failed: $(cat "$T/uerr")"
[ "$(snap "$U")" = "$before" ] || bad "uninstall: --dry-run changed the tree"
grep -q 'skills/baton-' "$T/uout" || bad "uninstall: --dry-run did not list what it would remove"
unin --dest "$U" || bad "uninstall: failed: $(cat "$T/uerr")"
[ "$(snap "$U")" = "$(snap "$T/ufx")" ] || bad "uninstall: tree is not just the foreign files: $(snap "$U" | tr '\n' ' ')"
[ -z "$(find "$U" -mindepth 1 -type d -empty)" ] || bad "uninstall: empty folders were left"
grep -q 'opencode.json' "$T/uout" && grep -q 'instructions' "$T/uout" || bad "uninstall: missing the opencode.json reminder"
before="$(snap "$U")"
unin --dest "$U" || bad "uninstall: second run must exit 0"
[ "$(snap "$U")" = "$before" ] || bad "uninstall: second run changed the tree"
grep -q 'nothing to uninstall' "$T/uout" || bad "uninstall: second run must say there is nothing to uninstall"
unin --dest "$T/never-installed" && [ ! -e "$T/never-installed" ] || bad "uninstall: a destination without manifest must be a no-op"

# A tampered manifest refuses the uninstall and deletes nothing.
for evil in opencode.json skills/own.md agents.md commands/mine.md '/etc/hosts' 'agents/../opencode.json'; do
  X="$T/ux"; rm -rf "$X"
  inst --dest "$X" >/dev/null || bad "uninstall tampered: first install failed"
  echo keep > "$X/opencode.json"; echo keep > "$X/skills/own.md"; echo keep > "$X/agents.md"
  mkdir -p "$X/commands"; echo keep > "$X/commands/mine.md"
  echo "$evil" >> "$X/baton/manifest"; before="$(snap "$X")"
  unin --dest "$X" && bad "uninstall tampered ($evil): must be refused"
  [ "$(snap "$X")" = "$before" ] || bad "uninstall tampered ($evil): something was deleted"
  [ -s "$T/uerr" ] || bad "uninstall tampered ($evil): no message on stderr"
done

# A symlinked folder below the top-level one would redirect a deletion outside
# the destination: --uninstall and --prune refuse the entry and delete nothing.
for mode in uninstall prune; do
  X="$T/ul-$mode"; O="$T/ul-out-$mode"; rm -rf "$X" "$O"; mkdir -p "$O"
  inst --dest "$X" >/dev/null || bad "symlinked subfolder ($mode): first install failed"
  echo keep > "$O/sentinel"; ln -s "$O" "$X/skills/baton-x"
  echo skills/baton-x/sentinel >> "$X/baton/manifest"; before="$(snap "$X")"
  if [ "$mode" = uninstall ]; then unin --dest "$X"; else inst --dest "$X" --prune >/dev/null; fi && bad "symlinked subfolder ($mode): must be refused"
  [ "$(cat "$O/sentinel" 2>/dev/null)" = keep ] || bad "symlinked subfolder ($mode): the file outside the destination was deleted"
  [ "$(snap "$X")" = "$before" ] || bad "symlinked subfolder ($mode): something was deleted"
  errf="$T/uerr"; [ "$mode" = prune ] && errf="$T/err"
  grep -q 'skills/baton-x/sentinel' "$errf" || bad "symlinked subfolder ($mode): stderr must name the entry"
done

# A symlinked top-level folder (dotfiles setups) still uninstalls normally.
X="$T/ut"; O="$T/ut-real"; rm -rf "$X" "$O"; mkdir -p "$X" "$O"; ln -s "$O" "$X/skills"
inst --dest "$X" >/dev/null || bad "symlinked top-level: install failed"
echo keep > "$O/own.md"
unin --dest "$X" || bad "symlinked top-level: uninstall failed: $(cat "$T/uerr")"
[ -z "$(find "$O" -name 'baton-*')" ] || bad "symlinked top-level: baton skills were left"
[ "$(cat "$O/own.md")" = keep ] || bad "symlinked top-level: a foreign file was deleted"

# A link as the final entry is removed, never followed.
X="$T/uf"; O="$T/uf-out"; rm -rf "$X" "$O"; mkdir -p "$O"
inst --dest "$X" >/dev/null || bad "final symlink: install failed"
echo keep > "$O/target"; ln -s "$O/target" "$X/skills/baton-lnk"
echo skills/baton-lnk >> "$X/baton/manifest"
unin --dest "$X" || bad "final symlink: uninstall failed: $(cat "$T/uerr")"
[ ! -L "$X/skills/baton-lnk" ] || bad "final symlink: the link was not removed"
[ "$(cat "$O/target")" = keep ] || bad "final symlink: the target was touched"

# Flags that make no sense with --uninstall fail before anything is touched.
V="$T/uv"; inst --dest "$V" >/dev/null || bad "uninstall flags: install failed"; before="$(snap "$V")"
for combo in --force --prune "--model reader=acme/fast-1" "--delegation ask" --print-snippet; do
  # shellcheck disable=SC2086 # the combo is split into flag and value on purpose
  unin --dest "$V" $combo; rc=$?
  [ "$rc" -eq 1 ] || bad "uninstall + $combo: must exit 1, got $rc"
  grep -q -e "${combo%% *}" "$T/uerr" || bad "uninstall + $combo: stderr must name the flag"
  [ "$(snap "$V")" = "$before" ] || bad "uninstall + $combo: touched the tree"
done

# --scope project resolves to ./.opencode and leaves the global scope alone.
S="$T/proj"; mkdir -p "$S" "$T/home"
(cd "$S" && HOME="$T/home" bash "$R/install.sh" --src "$SRC_OVERRIDE" --scope project >/dev/null 2>&1) || bad "uninstall scope: project install failed"
[ -s "$S/.opencode/baton/manifest" ] || bad "uninstall scope: project install wrote no manifest"
(cd "$S" && HOME="$T/home" bash "$R/install.sh" --uninstall --scope project >/dev/null 2>&1) || bad "uninstall scope: project uninstall failed"
[ -z "$(find "$S/.opencode" -type f 2>/dev/null)" ] || bad "uninstall scope: project files left"

# --delegation: fixed at install time, validated before anything is written.
dd() { bash "$R/install.sh" --src "$SRC_OVERRIDE" --dest "$1" --delegation "$2" >/dev/null 2>"$T/err"; }
descof() { grep -m1 '^description:' "$1/agents/$2.md"; }
for m in auto ask off; do dd "$T/d-$m" "$m" || bad "delegation $m: install failed"; done
dd "$T/d-default" auto
for id in reader planner implementer; do
  [ "$(descof "$T/d-default" $id)" = "$(descof "$T/out" $id)" ] || bad "delegation: default is not auto ($id)"
  [ "$(descof "$T/d-auto" $id)" = "$(grep -m1 '^description:' "$SRC_OVERRIDE/agents/$id.md")" ] || bad "delegation auto: $id description must equal the source"
  descof "$T/d-ask" $id | grep -q 'Delegation is set to ask, so propose this agent and wait for a yes' || bad "delegation ask: $id description lacks the ask note"
  descof "$T/d-off" $id | grep -q 'Delegation is set to off, so use this agent only when the user names it' || bad "delegation off: $id description lacks the off note"
done
for f in skills/baton-workflow/SKILL.md baton/templates/CLAUDE.md; do
  grep -q 'Delegation is set to auto: delegate by the rule above' "$T/d-auto/$f" || bad "delegation auto: $f lacks the auto text"
  grep -q 'Delegation is set to ask: propose the agent' "$T/d-ask/$f" || bad "delegation ask: $f lacks the ask text"
  grep -q 'Delegation is set to off: never delegate' "$T/d-off/$f" || bad "delegation off: $f lacks the off text"
  [ "$(cat "$T/d-auto/$f")" != "$(cat "$T/d-ask/$f")" ] && [ "$(cat "$T/d-ask/$f")" != "$(cat "$T/d-off/$f")" ] || bad "delegation: $f is the same in two modes"
  grep -q 'more than 3 files' "$T/d-off/$f" || bad "delegation off: $f lost the routing rule"
done
grep -rqE 'delegation=' "$T/d-ask" && bad "delegation: init command still lists the .baton.conf key"
grep -rnE '^  - (action|resource|effect): [^"a-z]' "$T/d-ask/agents" "$T/d-off/agents" >/dev/null && bad "delegation: unquoted YAML scalar"
rm -rf "$T/d-bad"
for v in banana ""; do
  rm -rf "$T/d-bad"
  if [ -n "$v" ]; then args=(--delegation "$v"); else args=(--delegation); fi
  bash "$R/install.sh" --src "$SRC_OVERRIDE" --dest "$T/d-bad" "${args[@]}" >/dev/null 2>"$T/err"; rc=$?
  [ "$rc" -ne 0 ] || bad "delegation: invalid/missing value (${v:-none}) must fail"
  grep -q -e '--delegation' "$T/err" && grep -q 'auto|ask|off' "$T/err" || bad "delegation: error for (${v:-none}) must name the flag and auto|ask|off"
  [ ! -e "$T/d-bad" ] || bad "delegation: invalid/missing value (${v:-none}) wrote files"
done

# --model: pins are validated before anything is written, and only named roles get a model line.
mapfile -t AG < <(for a in "$SRC_OVERRIDE"/agents/*.md; do basename "$a" .md; done)
r1="${AG[0]}"; r2="${AG[1]}"
modelof() { fmof "$1/agents/$2.md" | grep '^model:'; }
for id in "${AG[@]}"; do modelof "$T/out" "$id" >/dev/null && bad "--model: default install must not pin $id"; done
pin() { local d="$1"; shift; bash "$R/install.sh" --src "$SRC_OVERRIDE" --dest "$d" "$@" >"$T/pout" 2>"$T/perr"; }
pin "$T/p1" --model "$r1=acme/fast-1" || bad "--model: one pin failed: $(cat "$T/perr")"
[ "$(modelof "$T/p1" "$r1")" = 'model: "acme/fast-1"' ] || bad "--model: $r1 must carry the quoted model line"
[ "$(fmof "$T/p1/agents/$r1.md" | sed -n 2,3p)" = $'mode: subagent\nmodel: "acme/fast-1"' ] || bad "--model: model must follow mode: subagent"
for id in "${AG[@]}"; do [ "$id" = "$r1" ] || ! modelof "$T/p1" "$id" >/dev/null || bad "--model: $id must not be pinned"; done
[ ! -s "$T/perr" ] || bad "--model: a clean pin printed to stderr: $(cat "$T/perr")"
pin "$T/p2" --model "$r1=acme/fast-1" --model "$r2=zen/other:v2@x#high" || bad "--model: two pins failed: $(cat "$T/perr")"
[ "$(modelof "$T/p2" "$r1")" = 'model: "acme/fast-1"' ] && [ "$(modelof "$T/p2" "$r2")" = 'model: "zen/other:v2@x#high"' ] || bad "--model: two pins not both written"
grep -rnE '^  - (action|resource|effect): [^"a-z]' "$T/p2/agents" >/dev/null && bad "--model: unquoted YAML scalar"

nl=$'\n'
while IFS='|' read -r label want a1 a2; do
  rm -rf "$T/pb"
  case "$label" in
    missing) args=(--model) ;;
    twice) args=(--model "$r1=a/b" --model "$r1=c/d") ;;
    *) args=(--model "$a1"); [ -z "$a2" ] || args+=(--model "$a2") ;;
  esac
  pin "$T/pb" "${args[@]}"; rc=$?
  [ "$rc" -eq 1 ] || bad "--model $label: must exit 1, got $rc"
  grep -q -e "$want" "$T/perr" || bad "--model $label: stderr lacks '$want': $(cat "$T/perr")"
  [ ! -e "$T/pb" ] || bad "--model $label: wrote files"
done <<EOF2
missing|needs a value|
unknown|unknown role|nosuchrole=a/b|
twice|given twice|
empty|empty model|$r1=|
noslash|provider/model|$r1=justmodel|
nosep|role=provider/model|$r1|
space|invalid character|$r1=a/b c|
quote|invalid character|$r1=a/b"c|
squote|invalid character|$r1=a/b'c|
EOF2
rm -rf "$T/pb"
pin "$T/pb" --model "$r1=a/b${nl}x: y"; rc=$?
[ "$rc" -eq 1 ] && grep -q 'invalid character' "$T/perr" && [ ! -e "$T/pb" ] || bad "--model newline: must fail with the character message and write nothing"

# Privacy warning: a retaining model warns (exit 0), others stay quiet.
ret="$(grep -vE '^[[:space:]]*(#|$)' "$SRC_OVERRIDE/opencode/retaining-models" 2>/dev/null | head -1)"
[ -n "$ret" ] || bad "retaining-models: no entry to test with"
pin "$T/pr" --model "$r1=opencode/$ret#fast" || bad "retaining model: install must still succeed"
grep -q "warning: $ret " "$T/perr" || bad "retaining model: no warning on stderr for $ret"
[ "$(modelof "$T/pr" "$r1")" = "model: \"opencode/$ret#fast\"" ] || bad "retaining model: the pin must still be written"
pin "$T/pn" --model "$r1=opencode/not-a-listed-model" && ! grep -q warning "$T/perr" || bad "non-retaining model: must not warn"
cp -r "$SRC_OVERRIDE" "$T/nosrc"; rm -f "$T/nosrc/opencode/retaining-models"
bash "$R/install.sh" --src "$T/nosrc" --dest "$T/pm" --model "$r1=a/$ret" >/dev/null 2>"$T/perr" || bad "missing retaining-models: install must not fail"
grep -q 'check for pinned models was skipped' "$T/perr" || bad "missing retaining-models: no skipped warning"

# Pins are not remembered: re-installing without --model drops the pin and says so.
pin "$T/pr2" --model "$r1=acme/fast-1" --model "$r2=acme/slow-2" || bad "re-install: first install failed"
pin "$T/pr2" --dry-run
grep -qF "agents/$r1.md: model acme/fast-1 dropped; pass --model $r1=acme/fast-1 to keep it" "$T/perr" || bad "re-install: dry run lacks the notice"
modelof "$T/pr2" "$r1" >/dev/null || bad "re-install: dry run removed the pin"
pin "$T/pr2" --model "$r1=acme/fast-1" || bad "re-install: keeping a pin failed"
grep -q "agents/$r1.md: model" "$T/perr" && bad "re-install: a kept pin must not print the notice"
grep -qF "agents/$r2.md: model acme/slow-2 dropped; pass --model $r2=acme/slow-2 to keep it" "$T/perr" || bad "re-install: dropped $r2 pin lacks the notice"
pin "$T/pr2" || bad "re-install: failed"
for id in "${AG[@]}"; do modelof "$T/pr2" "$id" >/dev/null && bad "re-install: $id kept its pin"; done

# Roles come from the agents under test: an added agent is a valid role.
cp -r "$SRC_OVERRIDE" "$T/xsrc"; cp "$T/xsrc/agents/$r1.md" "$T/xsrc/agents/scout.md"
bash "$R/install.sh" --src "$T/xsrc" --dest "$T/px" --model scout=acme/fast-1 >/dev/null 2>"$T/perr" || bad "--model: pin on an added agent failed: $(cat "$T/perr")"
grep -qx 'model: "acme/fast-1"' "$T/px/agents/scout.md" || bad "--model: added agent not pinned"
modelof "$T/px" "$r1" >/dev/null && bad "--model: pin leaked to $r1"
rm -f "$T/xsrc/agents/$r2.md"
bash "$R/install.sh" --src "$T/xsrc" --dest "$T/py" --model "$r2=a/b" >/dev/null 2>&1 && bad "--model: a role missing from the agents under test must be unknown"

bash "$R/install.sh" --bogus >/dev/null 2>&1 && bad "unknown option must fail"

[ "$fail" -eq 0 ] && echo "opencode: ok"
exit "$fail"
