#!/usr/bin/env bash
# SessionStart: short reminder injected as context.
set -u
# shellcheck disable=SC1091 # lib.sh is linted as its own file
. "$(dirname "$0")/lib.sh"
cat >/dev/null
cmd="$(wf_conf verify_command)"
mode="$(wf_conf delegation)"
echo "baton plugin active: for non-trivial tasks follow the 'workflow' skill (reader for lookups, planner for plans, implementer for approved tasks)."
case "$mode" in
  ask) echo "Delegation mode: ask - propose the agent that fits and wait for a yes before delegating." ;;
  off) echo "Delegation mode: off - never delegate unless the user names an agent." ;;
  *)   echo "Delegation mode: auto - delegate by the rule below without being asked." ;;
esac
echo "Routing rule: a plan, a decision with trade-offs, a change touching more than 3 files or more than one design decision -> \`planner\`; one approved, well-defined task -> \`implementer\`; a lookup or read spanning more than a few files -> \`reader\`; trivial questions, one-line edits and analysis of one file stay in the main session. After a plan, wait for approval before \`implementer\`."
[ -n "$cmd" ] && echo "Verification command for this project: $cmd (run it before reporting a change as done)."
exit 0
