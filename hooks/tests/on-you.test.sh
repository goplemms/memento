#!/bin/bash
# Tests for bin/on-you.sh and hooks/on-you-context.sh.
# Run: bash hooks/tests/on-you.test.sh
# Works on a list in a temp dir, so it touches nothing real.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$HERE/../.."
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
FAIL=0
export MEMENTO_ON_YOU_FILE="$T/on-you.md"

ok()   { echo "ok   $1"; }
bad()  { echo "FAIL $1: $2"; FAIL=1; }
has()  { [[ "$2" == *"$3"* ]] && ok "$1" || bad "$1" "missing '$3' in: $2"; }
lacks(){ [[ "$2" != *"$3"* ]] && ok "$1" || bad "$1" "unexpected '$3' in: $2"; }
oy()   { bash "$ROOT/bin/on-you.sh" "$@" 2>&1; }
ctx()  {
  bash "$ROOT/hooks/on-you-context.sh" </dev/null | python3 -c \
    'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])' \
    2>/dev/null || echo "NOT JSON"
}

# Empty: list says so, hook still teaches the rule but lists nothing.
has   "empty list" "$(oy list)" "Nothing waiting on you."
OUT="$(ctx)"
has   "empty hook: rule" "$OUT" "Resolving a thread does not clear its asks"
lacks "empty hook: no items" "$OUT" "Open asks"

# Add, with and without --from; duplicates of an open ask are refused.
has "add" "$(oy add 'Say "merge" for memento #30' --from 'thread: after-merge loop')" "added"
oy add 'Review averroes #118' >/dev/null
has "duplicate refused" "$(oy add 'Review averroes #118')" "already open"
has "prefix is not a duplicate" "$(oy add 'Review averroes #11')" "added"
[ "$(grep -c '^- \[ \] ' "$MEMENTO_ON_YOU_FILE")" -eq 3 ] && ok "three open lines" || bad "count" "$(cat "$MEMENTO_ON_YOU_FILE")"
has "from recorded" "$(cat "$MEMENTO_ON_YOU_FILE")" '· Say "merge" for memento #30 · from: thread: after-merge loop'

# Hook output is valid JSON and carries the items, quotes and all.
OUT="$(ctx)"
has "hook lists items" "$OUT" '1. '
has "hook keeps quotes" "$OUT" 'Say "merge" for memento #30'

# done: ambiguous text refused, by number and by unique text works.
has "ambiguous refused" "$(oy done averroes)" "2 open items match"
has "done by text" "$(oy done 'merge')" 'done: '
OUT="$(oy done 2)"; [[ "$OUT" == *"Review averroes #11" ]] && ok "done by number" || bad "done by number" "$OUT"
has "no match refused" "$(oy done 9)" "no open item matches"
LIST="$(oy list)"
has   "remaining item" "$LIST" "1. "
lacks "ticked not listed" "$LIST" "memento #30"
has   "--all shows ticked" "$(oy list --all)" "✓ "
grep -q '^- \[x\] .* · done [0-9-]*$' "$MEMENTO_ON_YOU_FILE" && ok "ticked line stamped" || bad "stamp" "$(cat "$MEMENTO_ON_YOU_FILE")"

# Hostile asks: control characters, the separator, a leading --, a list
# hand-edited without a final newline. The hook's JSON must survive all of it.
oy add $'esc\x1bape\fhere' >/dev/null
has "-- terminator" "$(oy add -- '--force push')" "added"
oy add 'a · b' >/dev/null
has "separator ask dedups" "$(oy add 'a · b')" "already open"
printf '%s' '- [ ] 2026-01-01 · hand edited' >> "$MEMENTO_ON_YOU_FILE"
oy add 'after hand edit' >/dev/null
grep -qx -- '- \[ \] 2026-01-01 · hand edited' "$MEMENTO_ON_YOU_FILE" && ok "no glued lines" || bad "glued" "$(tail -3 "$MEMENTO_ON_YOU_FILE")"
lacks "hook JSON with control chars" "$(ctx)" "NOT JSON"
has "done 0 refused" "$(oy done 0)" "numbered from 1"
chmod 664 "$MEMENTO_ON_YOU_FILE"; oy done 'hand edited' >/dev/null
[ "$(stat -c %a "$MEMENTO_ON_YOU_FILE")" = 664 ] && ok "done keeps mode" || bad "mode" "$(stat -c %a "$MEMENTO_ON_YOU_FILE")"
[ ! -e "$MEMENTO_ON_YOU_FILE.lock" ] && ok "lock released" || bad "lock" "left behind"

# Shared folder is the default in a Projects thread.
mkdir -p "$T/shared"
P="$(env -u MEMENTO_ON_YOU_FILE MEMENTO_PROJECT_FILES="$T/shared" bash "$ROOT/bin/on-you.sh" path)"
[ "$P" = "$T/shared/memento/on-you.md" ] && ok "shared path" || bad "shared path" "$P"

# Registered in hooks.json for every session start.
grep -q 'on-you-context.sh' "$ROOT/hooks/hooks.json" && ok "registered" || bad "registered" "hooks.json"

exit $FAIL
