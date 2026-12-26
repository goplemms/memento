#!/usr/bin/env bash
# on-you.sh: the pinned list of asks waiting on the user.
#
#   on-you.sh add "<ask>" [--from "<where it came from>"]
#   on-you.sh done <number | text>   tick an open item: a bare number is its
#                                    position in `list`; other text must match
#                                    exactly one open item
#   on-you.sh list [--all]           open items, numbered; --all adds ticked
#   on-you.sh path                   print the list's file
#
# An ask that outlives the turn (a merge, a commit card, a manual step) used to
# live only in the thread that raised it, so resolving the thread hid it. This
# list belongs to the project instead of a thread: hooks/on-you-context.sh puts
# its open items in front of every new session until someone ticks them.
#
# Where the list lives:
#   1. $MEMENTO_ON_YOU_FILE                 if set
#   2. /mnt/project-files/memento/on-you.md in a Claude Projects thread, shared
#                                           by every thread in the project
#   3. ~/.claude/memento/on-you.md          everywhere else
# It is one list per project, not per repo: an ask in another repo still waits
# on the same person.
set -euo pipefail

SHARED="${MEMENTO_PROJECT_FILES:-/mnt/project-files}"
if [ -n "${MEMENTO_ON_YOU_FILE:-}" ]; then
  FILE="$MEMENTO_ON_YOU_FILE"
elif [ -d "$SHARED/" ] && [ -w "$SHARED/" ]; then
  FILE="$SHARED/memento/on-you.md"
else
  FILE="$HOME/.claude/memento/on-you.md"
fi

usage() {
  sed -n '4,8p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

today() { date -u +%Y-%m-%d; }

# Several sessions write the shared list. Hold a lock (a directory, since flock
# isn't everywhere) around each change so one session's tick can't drop
# another's add. A lock older than a minute is from a crashed run.
lock() {
  local i
  for i in $(seq 50); do
    mkdir "$FILE.lock" 2>/dev/null && { trap 'rmdir "$FILE.lock" 2>/dev/null' EXIT; return; }
    [ -z "$(find "$FILE.lock" -maxdepth 0 -mmin +1 2>/dev/null)" ] || rmdir "$FILE.lock" 2>/dev/null
    sleep 0.1
  done
  echo "error: $FILE is locked by another session; try again" >&2; exit 1
}

# One line, printable: newlines become spaces, other control characters go
# (they would break the hook's JSON), and " · " is the field separator.
clean() {
  printf '%s' "$1" | tr '\n\t' '  ' | tr -d '\000-\037\177' \
    | sed -e 's/ · / - /g' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
}

ensure_file() {
  mkdir -p "$(dirname "$FILE")"
  if [ -f "$FILE" ]; then
    # A hand edit can leave no final newline; the next append would glue on.
    [ ! -s "$FILE" ] || [ -z "$(tail -c1 "$FILE")" ] || echo >> "$FILE"
    return
  fi
  (set -o noclobber; cat > "$FILE") 2>/dev/null <<'EOF' || true
# On you

Asks waiting on the user, across every thread and repo in this project.
Managed by memento's bin/on-you.sh: add an ask when it will outlive the turn,
tick it when it is done. Ticked items stay below as a record.

EOF
}

# Open items, one per line, in file order.
open_items() { [ -f "$FILE" ] && grep -e '^- \[ \] ' "$FILE" || true; }

cmd="${1:-list}"; [ $# -eq 0 ] || shift
case "$cmd" in
  add)
    ASK=""; FROM=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --from) [ $# -ge 2 ] || usage; FROM="$2"; shift 2 ;;
        --)     shift; [ $# -eq 1 ] && [ -z "$ASK" ] || usage; ASK="$1"; shift ;;
        --*)    echo "unknown flag: $1 (use -- before an ask that starts with --)" >&2; usage ;;
        *)      [ -z "$ASK" ] || usage; ASK="$1"; shift ;;
      esac
    done
    ASK="$(clean "$ASK")"; FROM="$(clean "$FROM")"
    [ -n "$ASK" ] || usage
    lock
    ensure_file
    if open_items | ASK="$ASK" awk -F' · ' '$2 == ENVIRON["ASK"] { f = 1 } END { exit !f }'; then
      echo "already open: $ASK"; exit 0
    fi
    LINE="- [ ] $(today) · $ASK"
    [ -z "$FROM" ] || LINE="$LINE · from: $FROM"
    printf '%s\n' "$LINE" >> "$FILE"
    echo "added: $ASK"
    ;;

  done)
    [ $# -ge 1 ] || usage
    KEY="$*"
    [ "$KEY" != 0 ] || { echo "error: items are numbered from 1" >&2; exit 1; }
    lock
    ITEMS="$(open_items)"
    [ -n "$ITEMS" ] || { echo "error: nothing open in $FILE" >&2; exit 1; }
    if [[ "$KEY" =~ ^[0-9]+$ ]]; then
      MATCH="$(printf '%s\n' "$ITEMS" | sed -n "${KEY}p")"
    else
      MATCH="$(printf '%s\n' "$ITEMS" | grep -iF -- "$KEY" || true)"
    fi
    N="$(printf '%s' "$MATCH" | grep -c '^' || true)"
    if [ "$N" -eq 0 ]; then
      echo "error: no open item matches: $KEY" >&2; exit 1
    elif [ "$N" -gt 1 ]; then
      echo "error: $N open items match '$KEY'; use its number from \`on-you.sh list\`:" >&2
      printf '%s\n' "$MATCH" >&2; exit 1
    fi
    # Tick the first line that is exactly this item; write via a temp file so a
    # reader never sees half a list.
    TMP="$(mktemp "$FILE.XXXXXX")"
    trap 'rm -f "$TMP"; rmdir "$FILE.lock" 2>/dev/null' EXIT
    MATCH="$MATCH" STAMP="$(today)" awk '
      !done && $0 == ENVIRON["MATCH"] {
        sub(/^- \[ \] /, "- [x] "); $0 = $0 " · done " ENVIRON["STAMP"]; done = 1
      }
      { print }' "$FILE" > "$TMP"
    chmod --reference="$FILE" "$TMP" 2>/dev/null || chmod 644 "$TMP"
    mv "$TMP" "$FILE"
    echo "done: ${MATCH#- \[ \] }"
    ;;

  list)
    ALL=0
    case "${1:-}" in --all) ALL=1 ;; "") ;; *) usage ;; esac
    ITEMS="$(open_items)"
    if [ -z "$ITEMS" ]; then
      echo "Nothing waiting on you."
    else
      printf '%s\n' "$ITEMS" | sed 's/^- \[ \] //' | awk '{ printf "%d. %s\n", NR, $0 }'
    fi
    if [ "$ALL" -eq 1 ] && [ -f "$FILE" ]; then
      grep -e '^- \[x\] ' "$FILE" | sed 's/^- \[x\] /✓ /' || true
    fi
    ;;

  path) echo "$FILE" ;;
  -h|--help|help) usage ;;
  *) echo "unknown command: $cmd" >&2; usage ;;
esac
