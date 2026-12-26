#!/bin/bash
# Put memento:ship's must-do steps in front of the session at the moment a PR
# is opened or merged, whether or not anyone invoked the skill.
#
# Sessions rarely call named skills, but hooks run every time (memento #65:
# PRs were opened and updated by hand with ship loaded, so its summary,
# reflection and CI watch were skipped). This hook rides on the PR moment.
#
# Runs as a PostToolUse hook, so it fires only after the call succeeded, and it
# never blocks: it only adds context. It recognises:
#   PR opened: `gh pr create`; `gh api` writing to repos/<o>/<r>/pulls (an
#              explicit -X/--method POST, or a field flag, which makes gh POST);
#              an MCP tool named *create_pull_request
#   PR merged: `gh pr merge` (not --auto, which only queues it); `gh api` PUT to
#              repos/<o>/<r>/pulls/<n>/merge; an MCP tool named *merge_pull_request
#
# Needs python3 (for shlex). Never fails the session: without python3, or on
# anything it can't parse, it says nothing.
set -uo pipefail

command -v python3 >/dev/null 2>&1 || exit 0

# Prints "opened", "merged" or nothing for the PostToolUse input on stdin.
# Bash commands are tokenised with shlex, so text inside a quoted PR body or a
# heredoc never counts as a command, and backslash line continuations join up.
DETECT='
import json, os, re, shlex, sys

def commands(cmd):
    cmd = re.sub(r"\\\n", " ", cmd)
    lines, out, delim = cmd.split("\n"), [], None
    for line in lines:                       # drop heredoc bodies
        if delim is not None:
            if line.strip() == delim:
                delim = None
            continue
        m = re.search(r"<<-?\s*[\x27\"]?([A-Za-z_][A-Za-z0-9_]*)", line)
        if m:
            delim = m.group(1)
        out.append(line)
    lex = shlex.shlex(" ; ".join(out), posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    cur = []
    for tok in lex:
        if tok and set(tok) <= set("();<>|&"):
            if cur:
                yield cur
            cur = []
        else:
            cur.append(tok)
    if cur:
        yield cur

VALUE_FLAGS = {"-X", "--method", "-H", "--header", "-f", "-F", "--field",
               "--raw-field", "--input", "-q", "--jq", "-t", "--template",
               "--hostname", "--cache", "-p", "--preview"}
CREATE = re.compile(r"(^|/)repos/[^/]+/[^/]+/pulls/?(\?.*)?$")
MERGE = re.compile(r"(^|/)repos/[^/]+/[^/]+/pulls/\d+/merge/?(\?.*)?$")

def classify(words):
    while words and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0]) or words[0] in ("command", "env", "sudo", "exec")):
        words = words[1:]
    if not words or os.path.basename(words[0]) != "gh":
        return None
    w = words[1:]
    while len(w) >= 2 and w[0] in ("-R", "--repo"):
        w = w[2:]
    if w and re.match(r"^--repo=", w[0]):
        w = w[1:]
    if len(w) >= 2 and w[0] == "pr":
        rest = set(w[2:])
        if rest & {"--help", "-h", "--dry-run"}:
            return None
        if w[1] == "create":
            return "opened"
        if w[1] == "merge" and not rest & {"--auto", "--disable-auto"}:
            return "merged"
        return None
    if not w or w[0] != "api":
        return None
    method, fields, path, i = None, False, None, 1
    while i < len(w):
        a = w[i]
        name, eq, val = a.partition("=")
        if a.startswith("-X") and len(a) > 2:
            method = a[2:]
        elif a.startswith("--") and eq and name in VALUE_FLAGS:
            if name == "--method":
                method = val
            fields = fields or name in ("--field", "--raw-field", "--input")
        elif a in VALUE_FLAGS:
            val = w[i + 1] if i + 1 < len(w) else ""
            if a in ("-X", "--method"):
                method = val
            fields = fields or a in ("-f", "-F", "--field", "--raw-field", "--input")
            i += 1
        elif not a.startswith("-") and path is None:
            path = a
        i += 1
    method = (method or ("POST" if fields else "GET")).upper()
    path = re.sub(r"^https?://[^/]+", "", path or "")
    if method == "POST" and CREATE.search(path):
        return "opened"
    if method == "PUT" and MERGE.search(path):
        return "merged"
    return None

try:
    d = json.load(sys.stdin)
    tool = d.get("tool_name") or ""
    if tool.endswith("create_pull_request"):
        print("opened")
    elif tool.endswith("merge_pull_request"):
        print("merged")
    elif tool == "Bash":
        cmd = (d.get("tool_input") or {}).get("command")
        if isinstance(cmd, str):
            for words in commands(cmd):
                ev = classify(words)
                if ev:
                    print(ev)
                    break
except Exception:
    pass
'
EVENT="$(python3 -c "$DETECT" 2>/dev/null)" || exit 0

case "$EVENT" in
  opened)
    TEXT="memento ship: a pull request was just opened. Do these now, without waiting to be asked (the full procedure is memento:ship):
1. The PR body leads with a plain-language summary of at most 280 characters: what the change gets the reader. If it doesn't, edit the body now.
2. Add one line to the body: \"Kit reflection: <what in the kit helped> / <what got in the way>\". Write \"Kit reflection: skipped, one-line fix\" for a trivial change.
3. Watch CI to the end and fix real failures at the root. If the repo has no CI, say so plainly instead of calling the PR green.
4. Merge only on the user's own word (\"merge\", \"PR and merge\", \"merge if green\")."
    ;;
  merged)
    TEXT="memento ship: a pull request was just merged. Now:
1. List what is left on the branch that didn't ship, and propose for each: PR it, adapt it, or drop it. Act only on the user's choice.
2. If the merge changed the answer, update the PR's Kit reflection line (what in the kit helped, what got in the way) in a comment.
3. If the merge was waiting on the pinned On-you list, tick it there (on-you.sh done <number>).
4. Inside a memento feature, and if this merge wasn't already part of memento:land, run land next: graduate the record, fill PROGRESS.md's Closeout, archive the workspace."
    ;;
  *)
    exit 0
    ;;
esac

ESCAPED="$(printf '%s' "$TEXT" \
           | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\t/ /g' \
           | awk '{ printf "%s\\n", $0 }')" || exit 0

printf '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"%s"}}\n' \
  "$ESCAPED"
exit 0
