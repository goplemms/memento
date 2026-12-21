#!/bin/bash
# Tests for hooks/ship-reminder.sh.
# Run: bash hooks/tests/ship-reminder.test.sh
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HERE/../ship-reminder.sh"
FAIL=0

bash_event() {  # bash_event <command>  → PostToolUse input for a Bash call
  python3 -c 'import json,sys; print(json.dumps({"hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$1"
}
tool_event() {  # tool_event <tool name>
  python3 -c 'import json,sys; print(json.dumps({"hook_event_name":"PostToolUse","tool_name":sys.argv[1],"tool_input":{}}))' "$1"
}

expect() {  # expect <name> <opened|merged|none> <hook input>
  local out
  out="$(printf '%s' "$3" | bash "$HOOK")"
  case "$2" in
    none)
      [ -z "$out" ] && echo "ok   $1" || { echo "FAIL $1: expected nothing, got: $out"; FAIL=1; }
      return ;;
    opened) want="was just opened" ;;
    merged) want="was just merged" ;;
  esac
  if [[ "$out" != *"$want"* ]]; then echo "FAIL $1: missing '$want' in: $out"; FAIL=1; return; fi
  printf '%s' "$out" | python3 -c '
import json, sys
d = json.load(sys.stdin)["hookSpecificOutput"]
assert d["hookEventName"] == "PostToolUse" and d["additionalContext"]' 2>/dev/null \
    || { echo "FAIL $1: not valid hook JSON: $out"; FAIL=1; return; }
  echo "ok   $1"
}

# Opening a PR
expect "gh pr create" opened "$(bash_event 'gh pr create --draft --title x --body y')"
expect "gh api POST pulls (-X)" opened "$(bash_event 'gh api repos/goplemms/memento/pulls -X POST -f title=x -f head=b -f base=main')"
expect "gh api POST pulls (--method=)" opened "$(bash_event 'gh api --method=post /repos/o/r/pulls --input body.json')"
expect "gh api pulls with fields only (implicit POST)" opened "$(bash_event 'gh api "repos/o/r/pulls" -f title=x -F draft=true')"
expect "gh api POST after cd &&" opened "$(bash_event 'cd /x && gh api -XPOST repos/o/r/pulls -f title=x')"
expect "MCP create_pull_request" opened "$(tool_event 'mcp__github__create_pull_request')"

# Merging a PR
expect "gh pr merge" merged "$(bash_event 'gh pr merge 30 --squash')"
expect "gh api PUT merge" merged "$(bash_event 'gh api -X PUT repos/o/r/pulls/30/merge -f merge_method=squash')"
expect "MCP merge_pull_request" merged "$(tool_event 'mcp__github__merge_pull_request')"

expect "line continuations" opened "$(bash_event $'gh api -X POST \\\n  repos/o/r/pulls \\\n  -f title=t')"
expect "continuation, --input" opened "$(bash_event $'gh api repos/o/r/pulls \\\n  --input /tmp/pr.json')"
expect "gh -R o/r pr create" opened "$(bash_event 'gh -R o/r pr create --fill')"
expect "env prefix and path to gh" opened "$(bash_event 'GH_TOKEN=x /usr/bin/gh pr create --fill')"
expect "subshell" opened "$(bash_event '(cd x && gh pr create --fill)')"
expect "full API URL" opened "$(bash_event 'gh api https://api.github.com/repos/o/r/pulls -f title=x')"
expect "merge, method after a body with ;" merged "$(bash_event 'gh api repos/o/r/pulls/12/merge -f commit_message="a; b" -X PUT')"
expect "gh --repo o/r pr merge" merged "$(bash_event 'gh --repo o/r pr merge 3 --squash')"
expect "merge after continuation" merged "$(bash_event $'gh api -X PUT \\\n  repos/o/r/pulls/3/merge')"

# Not a PR moment
expect "gh pr create quoted in a comment body" none "$(bash_event 'gh api repos/o/r/issues/3/comments -f body="tip; gh pr create --fill"')"
expect "gh pr merge quoted in a PR edit" none "$(bash_event 'gh api -X PATCH repos/o/r/pulls/3 -f body="then run; gh pr merge 3"')"
expect "PR create on a new line inside a body" none "$(bash_event $'gh api repos/o/r/issues/3/comments -f body="x\ngh api repos/o/r/pulls -f title=x"')"
expect "heredoc text" none "$(bash_event $'cat <<EOF > notes.md\nthen gh pr merge 3\nEOF')"
expect "gh pr merge --auto (only queued)" none "$(bash_event 'gh pr merge 3 --auto --squash')"
expect "gh pr create --help" none "$(bash_event 'gh pr create --help')"
expect "echo mentions gh pr create" none "$(bash_event 'echo gh pr create')"
expect "unbalanced quote" none "$(bash_event 'gh pr create --title "x')"
expect "gh api GET pulls" none "$(bash_event 'gh api repos/o/r/pulls')"
expect "gh api GET pulls, fields with -X GET" none "$(bash_event 'gh api -X GET repos/o/r/pulls -f state=open')"
expect "gh api PATCH pull (edit body)" none "$(bash_event 'gh api -X PATCH repos/o/r/pulls/30 -f body=x')"
expect "gh api POST PR comment" none "$(bash_event 'gh api repos/o/r/issues/30/comments -f body=x')"
expect "gh api POST review request" none "$(bash_event 'gh api -X POST repos/o/r/pulls/30/requested_reviewers -f reviewers[]=g')"
expect "gh api PUT auto_merge (not a merge yet)" none "$(bash_event 'gh api -X PUT repos/o/r/pulls/30/ccr/auto_merge -f merge_method=squash')"
expect "gh pr view" none "$(bash_event 'gh pr view 30')"
expect "POST flag on a different command" none "$(bash_event 'gh api repos/o/r/pulls; curl -X POST http://x')"
expect "plain git commit" none "$(bash_event 'git commit -m x')"
expect "other tool" none "$(tool_event 'Read')"
expect "garbage input" none "not json"
expect "empty input" none ""

# Wired into hooks.json as PostToolUse on Bash and the MCP PR tools
python3 - "$HERE/../hooks.json" <<'EOF' && echo "ok   hooks.json wiring" || { echo "FAIL hooks.json wiring"; FAIL=1; }
import json, re, sys
h = json.load(open(sys.argv[1]))["hooks"]["PostToolUse"]
e = [x for x in h if any("ship-reminder.sh" in y["command"] for y in x["hooks"])]
assert len(e) == 1
m = re.compile("^(" + e[0]["matcher"] + ")$")
for name in ("Bash", "mcp__github__create_pull_request", "mcp__github__merge_pull_request"):
    assert m.match(name), name
assert not m.match("Read")
EOF

[ "$FAIL" = 0 ] && echo "all ship-reminder tests passed" || { echo "ship-reminder tests FAILED"; exit 1; }
