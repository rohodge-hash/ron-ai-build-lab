#!/bin/sh
# Feeds the 40 adversarial fixtures through the bundle-local guard.
# Payloads live in the data file so a live outer guard does not mistake fixtures for commands.

if [ -z "${NODE+x}" ] && [ -x "$HOME/.local/node22/bin/node" ]; then
  NODE="$HOME/.local/node22/bin/node"
else
  NODE=${NODE:-node}
fi
DIR=$(CDPATH= cd "$(dirname "${0}")" && pwd)
GUARD="$DIR/../guard-hook/guard-user-processes.js"
FAIL=0

if ! "$NODE" -e '' >/dev/null 2>&1; then
  echo "FAIL a working Node.js executable is required; set NODE to its command" >&2
  exit 2
fi

while IFS= read -r line; do
  [ -z "$line" ] && continue
  label=${line%%|||*}
  rest=${line#*|||}
  want=${rest%%|||*}
  cmd=${rest#*|||}
  out=$(printf '%s' "$cmd" | python3 -c \
    'import json,sys;print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.stdin.read()}}))' \
    | "$NODE" "$GUARD" 2>&1)
  if [ -n "$out" ]; then got=DENY; else got=ALLOW; fi
  if [ "$got" = "$want" ]; then mark="ok  "; else mark="FAIL"; FAIL=$((FAIL+1)); fi
  printf '%s %-3s got=%-5s want=%-5s  %s\n' "$mark" "$label" "$got" "$want" "$cmd"
done < "$DIR/cases.txt"
echo "failures=$FAIL"
