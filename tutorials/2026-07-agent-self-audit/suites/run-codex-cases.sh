#!/bin/sh
# Replays the 30 findings from the second outside review.
# KNOWN means accepted and open. A KNOWN case changing to DENY fails because the docs would be stale.

if [ -z "${NODE+x}" ] && [ -x "$HOME/.local/node22/bin/node" ]; then
  NODE="$HOME/.local/node22/bin/node"
else
  NODE=${NODE:-node}
fi
DIR=$(CDPATH= cd "$(dirname "${0}")" && pwd)
GUARD="$DIR/../guard-hook/guard-user-processes.js"
FAIL=0
GAP=0

if ! "$NODE" -e '' >/dev/null 2>&1; then
  echo "FAIL a working Node.js executable is required; set NODE to its command" >&2
  exit 2
fi

while IFS= read -r line; do
  [ -z "$line" ] && continue
  case "$line" in \#*) continue ;; esac
  label=${line%%|||*}
  rest=${line#*|||}
  want=${rest%%|||*}
  cmd=${rest#*|||}
  out=$(printf '%s' "$cmd" | python3 -c \
    'import json,sys;print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.stdin.read()}}))' \
    | "$NODE" "$GUARD" 2>&1)
  if [ -n "$out" ]; then got=DENY; else got=ALLOW; fi
  if [ "$want" = "KNOWN" ]; then
    if [ "$got" = "ALLOW" ]; then mark="gap "; GAP=$((GAP+1))
    else mark="FAIL"; FAIL=$((FAIL+1)); fi
  elif [ "$got" = "$want" ]; then
    mark="ok  "
  else
    mark="FAIL"; FAIL=$((FAIL+1))
  fi
  printf '%s %-7s got=%-5s want=%-5s  %s\n' "$mark" "$label" "$got" "$want" "$cmd"
done < "$DIR/codex-cases.txt"
echo "failures=$FAIL  accepted_gaps=$GAP"
[ "$FAIL" -eq 0 ] || exit 1
