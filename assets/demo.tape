# Regenerate with: vhs assets/demo.tape   (run from the repo root)
# Runs the real guard-commit.sh and stop-verify.sh hooks on the JSON Claude Code
# sends them: a PreToolUse payload and a session transcript in the real format.
Output assets/demo.gif

Set Shell "bash"
Set FontSize 20
Set Width 1100
Set Height 400
Set Padding 24
Set Theme "Catppuccin Mocha"
Set TypingSpeed 35ms

Hide
Type `export PS1='$ ' R=$PWD P=$(mktemp -d); export CLAUDE_PROJECT_DIR=$P TMPDIR=$P; H=$R/plugins/baton/hooks; printf 'verify_command=bash check.sh\n' > $P/.baton.conf` Enter
Type `show() { o=$(sed -n 's/.*"permissionDecision":"\([a-z]*\)".*Reason":"\([^"]*\)".*/\1: \2/p; s/.*"decision":"\([a-z]*\)","reason":"\([^"]*\)".*/\1: \2/p'); echo "${o:-(no output: allowed)}" | fold -s -w 72; }` Enter
Type `pre() { printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$1" | bash $H/guard-commit.sh | show; }` Enter
Type `stop() { rm -f $P/baton-kit-stop-*; printf '{"session_id":"s","transcript_path":"%s","stop_hook_active":false}' $P/s.jsonl | bash $H/stop-verify.sh | show; }` Enter
Type `tl() { printf '{"message":{"content":[{"type":"tool_use","id":"t","name":"%s","input":{"command":"%s"}}]},"timestamp":"%s"}\n' "$1" "$2" "$3" >> $P/s.jsonl; }` Enter
Type `agent_edits() { tl Edit "" 2026-01-01T10:00:00.000Z; }` Enter
Type `agent_runs() { tl Bash "$1" 2026-01-01T10:01:00.000Z; }` Enter
Type `clear` Enter
Show

Type "# PreToolUse: the commit guard, on what Claude Code sends"
Enter
Sleep 1s
Type "pre 'git status'"
Enter
Sleep 1.6s
Type "pre 'git commit -m fix'"
Enter
Sleep 2.6s

Hide
Type `clear` Enter
Show
Type "# Stop: files were edited, was the verify command run?"
Enter
Sleep 1s
Type "agent_edits; stop"
Enter
Sleep 3.2s
Type "agent_runs 'bash check.sh'; stop"
Enter
Sleep 3s
