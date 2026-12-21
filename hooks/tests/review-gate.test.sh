#!/bin/bash
# Tests for hooks/review-gate.sh and how hooks.json wires it.
# Run: bash hooks/tests/review-gate.test.sh
# Builds a fake repo and workspace in a temp dir, so it touches nothing real.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
FAIL=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; FAIL=1; }

# The gate fails closed, and only git commands can be blocked by a broken gate.
python3 - "$ROOT/hooks/hooks.json" <<'EOF' && ok "hooks.json: only the gate fails closed, on git" || bad "hooks.json wiring"
import json, sys
groups = json.load(open(sys.argv[1]))["hooks"]["PreToolUse"]
gate = [h for g in groups for h in g["hooks"] if "review-gate.sh" in h.get("command", "")]
assert len(gate) == 1, gate
assert gate[0].get("onFailure") == "block", gate
assert gate[0].get("if") == "Bash(git *)", gate
group = [g for g in groups if any(h in gate for h in g["hooks"])][0]
assert group.get("matcher") == "Bash", group
# onFailure does nothing on background hooks, and a short timeout would block real commits.
assert not gate[0].get("async") and not gate[0].get("asyncRewake"), gate
assert gate[0].get("timeout", 600) >= 10, gate
# Every other hook stays on the default, so a broken banner never stops a session.
hooks = json.load(open(sys.argv[1]))["hooks"]
for ev, groups in hooks.items():
    for g in groups:
        for h in g["hooks"]:
            if "review-gate.sh" not in h.get("command", ""):
                assert "onFailure" not in h, (ev, h)
EOF

# A repo with one active feature whose M1 is in progress.
REPO="$T/repo"; mkdir -p "$REPO"; git -C "$REPO" init -q
export MEMENTO_WORKSPACE_ROOT="$T/ws"
WS="$T/ws/repo/feat"; mkdir -p "$WS"
sed -e 's/<FEATURE_NAME>/feat/' -e 's/^- \*\*Milestone:\*\* .*/- **Milestone:** M1/' \
    -e 's/^| M1 — <name> | todo |/| M1 — thing | in-progress |/' \
    "$ROOT/templates/workflow/PROGRESS.md" > "$WS/PROGRESS.md"

gate() {  # gate <command>; prints the hook's stdout, then "exit=<code>"
  local input
  printf '%s' "$1" > "$T/cmd"   # a file, not argv: the long-command test is over the argv limit
  input="$(python3 -c 'import json,sys; print(json.dumps({"tool_input":{"command":open(sys.argv[1]).read()},"cwd":sys.argv[2]}))' "$T/cmd" "$REPO")"
  local out
  out="$(printf '%s' "$input" | bash "$ROOT/hooks/review-gate.sh")"
  local rc=$?
  [ -n "$out" ] && echo "$out"; echo "exit=$rc"
}
# Every path must exit 0: with onFailure block, any other exit refuses the command.
expect_allow() {
  local r; r="$(gate "$2")"
  [ "$r" = "exit=0" ] && ok "$1" || bad "$1: $r"
}
expect_deny() {
  local r; r="$(gate "$2")"
  [[ "$r" == *'"permissionDecision":"deny"'* && "$r" == *M1* && "$r" == *"exit=0" ]] \
    && printf '%s' "${r%$'\n'exit=0}" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null \
    && ok "$1" || bad "$1: $r"
}

expect_allow "git status passes" "git status"
expect_allow "git log mentioning commit passes" "git log --oneline -1 commit"
expect_deny  "commit without a ledger row is refused" "git commit -m x"
expect_deny  "git -C dir commit is refused" "git -C . commit -m x"
expect_deny  "chained commit is refused" "git add a && git commit -m x"
# A long heredoc message used to kill the matcher with SIGPIPE and read as "allow".
BIG="git commit -F - <<'M'"$'\n'"$(yes 'a line of a long commit message' | head -20000)"$'\nM'
expect_deny  "long heredoc commit is refused" "$BIG"

# With neither jq nor python3, the gate still reads the command.
NOPARSE="$T/bin"; mkdir -p "$NOPARSE"
for c in bash env cat dirname basename grep sed awk tr find head git; do
  p="$(command -v "$c")" && ln -sf "$p" "$NOPARSE/$c"
done
noparse() { (cd "$REPO" && printf '{"tool_input":{"command":"%s"}}' "$1" \
             | PATH="$NOPARSE" bash "$ROOT/hooks/review-gate.sh"; echo "exit=$?"); }
R="$(noparse "git commit -m x")"
[[ "$R" == *'"permissionDecision":"deny"'* && "$R" == *"exit=0" ]] \
  && ok "no jq or python3: commit still refused" || bad "no jq or python3: $R"
R="$(noparse "git status")"
[ "$R" = "exit=0" ] && ok "no jq or python3: git status passes" || bad "no jq or python3, status: $R"

# Windows line endings in PROGRESS.md must not hide the milestone.
cp "$WS/PROGRESS.md" "$T/lf.md"; sed -i 's/$/\r/' "$WS/PROGRESS.md"
expect_deny  "CRLF PROGRESS.md: commit is refused" "git commit -m x"
cp "$T/lf.md" "$WS/PROGRESS.md"

sed -i '/^|-----------|-------------|/a | M1 — thing | reviewer | nothing | - |' "$WS/PROGRESS.md"
expect_allow "commit with a ledger row passes" "git commit -m x"

# Outside any repo there is no workspace, so nothing to gate.
R="$(printf '{"tool_input":{"command":"git commit -m x"},"cwd":"%s"}' "$T" \
      | (cd "$T" && bash "$ROOT/hooks/review-gate.sh"); echo "exit=$?")"
[ "$R" = "exit=0" ] && ok "no repo: passes" || bad "no repo: $R"
R="$(printf 'not json' | bash "$ROOT/hooks/review-gate.sh"; echo "exit=$?")"
[ "$R" = "exit=0" ] && ok "unreadable input: passes silently" || bad "unreadable input: $R"

[ "$FAIL" = 0 ] && echo "all passed" || { echo "some failed"; exit 1; }
