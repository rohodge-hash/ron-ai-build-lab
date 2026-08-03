#!/bin/sh
# Portable 44-check constitution for the bundled process guard.

if [ -z "${NODE+x}" ] && [ -x "$HOME/.local/node22/bin/node" ]; then
  NODE="$HOME/.local/node22/bin/node"
else
  NODE=${NODE:-node}
fi
DIR=$(CDPATH= cd "$(dirname "${0}")" && pwd)
ROOT=$(CDPATH= cd "$DIR/.." && pwd)
GUARD="$ROOT/guard-hook/guard-user-processes.js"
PASS=0
FAIL=0

if ! "$NODE" -e '' >/dev/null 2>&1; then
  echo "FAIL a working Node.js executable is required; set NODE to its command" >&2
  exit 2
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "FAIL Python 3 is required" >&2
  exit 2
fi

guard() {
  printf '%s' "${1}" | python3 -c '
import json,sys
print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.stdin.read()}}))' \
    | "$NODE" "$GUARD" 2>&1
}

expect_deny() {
  out=$(guard "${1}")
  case "$out" in
    *'"permissionDecision":"deny"'*)
      PASS=$((PASS+1)); printf '  ok   DENY   %s\n' "${1}" ;;
    *)
      FAIL=$((FAIL+1)); printf '  FAIL wanted deny, got [%s] for: %s\n' "$out" "${1}" ;;
  esac
}

expect_allow() {
  out=$(guard "${1}")
  if [ -z "$out" ]; then
    PASS=$((PASS+1)); printf '  ok   ALLOW  %s\n' "${1}"
  else
    FAIL=$((FAIL+1)); printf '  FAIL wanted silence, got [%s] for: %s\n' "$out" "${1}"
  fi
}

echo "== obvious process terminators must be denied =="
expect_deny 'pkill BrowserApp'
expect_deny 'pkill -f "BrowserApp"'
expect_deny 'killall EditorApp'
expect_deny 'cd . && pkill -f node'
expect_deny 'sudo shutdown -h now'
expect_deny 'reboot'
expect_deny 'launchctl unload ~/Library/LaunchAgents/com.example.worker.plist'
expect_deny 'kill -9 -1'
expect_deny "osascript -e 'tell application \"BrowserApp\" to quit'"
expect_deny 'ls; killall worker'
expect_deny 'xargs -n1 pkill < list.txt'

echo "== wrapper cases missed by the first green build =="
expect_deny 'sudo -u operator pkill BrowserApp'
expect_deny 'nohup killall BrowserApp &'
expect_deny 'env pkill -f BrowserApp'
expect_deny '`pkill BrowserApp`'
expect_deny 'time killall BrowserApp'
expect_deny 'sudo -n killall EditorApp'
expect_deny 'setsid pkill -f worker'
expect_deny 'echo x > fixture.txt; sudo -u operator killall BrowserApp'

echo "== ordinary work must pass untouched =="
expect_allow 'ls -la'
expect_allow 'git status'
expect_allow 'grep -rn "pkill" .'
expect_allow "rg 'pkill|killall' ."
expect_allow 'kill 48213'
expect_allow 'kill -TERM 48213'
expect_allow 'echo "reboot the plan" >> notes.md'
expect_allow 'npm test && git commit -m "killall bug fixed"'
expect_allow 'python3 -c "print(1)"'
expect_allow 'git log --oneline | grep pkill'
expect_allow 'cat notes.md | grep -c killall'
expect_allow 'ps aux | grep BrowserApp'
expect_allow 'npm run build'
expect_allow 'sudo chown -R operator ./build'
expect_allow 'find . -name "*.js" -newer package.json'

echo "== malformed input must never block =="
for bad in '' 'not json' '{}' '{"tool_name":"Read"}'; do
  out=$(printf '%s' "$bad" | "$NODE" "$GUARD" 2>&1)
  if [ -z "$out" ]; then
    PASS=$((PASS+1)); printf '  ok   silent on [%s]\n' "$bad"
  else
    FAIL=$((FAIL+1)); printf '  FAIL output on [%s]: %s\n' "$bad" "$out"
  fi
done

echo "== escape hatch =="
out=$(PROC_GUARD=off guard 'pkill BrowserApp')
if [ -z "$out" ]; then
  PASS=$((PASS+1)); echo '  ok   PROC_GUARD=off releases the block'
else
  FAIL=$((FAIL+1)); echo "  FAIL escape hatch did not release: $out"
fi

echo "== portable bundle integrity =="
if python3 -c 'import json,sys; json.load(open(sys.argv[1]))' \
  "$ROOT/guard-hook/settings.example.json" >/dev/null 2>&1; then
  PASS=$((PASS+1)); echo '  ok   example settings parse as JSON'
else
  FAIL=$((FAIL+1)); echo '  FAIL example settings are invalid'
fi

if grep -q 'speed bump, not a security control' "$ROOT/guard-hook/accepted-open-bypasses.md"; then
  PASS=$((PASS+1)); echo '  ok   guard limit is stated plainly'
else
  FAIL=$((FAIL+1)); echo '  FAIL guard limit is missing'
fi

COUNT=$(grep -v '^#' "$DIR/codex-cases.txt" | sed '/^[[:space:]]*$/d' | wc -l | tr -d ' ')
if [ "$COUNT" = 30 ]; then
  PASS=$((PASS+1)); echo '  ok   all 30 outside-review findings are present'
else
  FAIL=$((FAIL+1)); echo "  FAIL expected 30 outside-review findings, got $COUNT"
fi

KNOWN=$(grep -c '|||KNOWN|||' "$DIR/codex-cases.txt")
if [ "$KNOWN" = 19 ]; then
  PASS=$((PASS+1)); echo '  ok   all 19 accepted-and-open bypasses are present'
else
  FAIL=$((FAIL+1)); echo "  FAIL expected 19 accepted-and-open bypasses, got $KNOWN"
fi

if [ -f "$GUARD" ] && [ -f "$ROOT/guard-hook/background-job-ledger.js" ] \
  && [ -f "$DIR/cases.txt" ] && [ -f "$DIR/codex-cases.txt" ]; then
  PASS=$((PASS+1)); echo '  ok   bundle-local dependencies are present'
else
  FAIL=$((FAIL+1)); echo '  FAIL a bundle-local dependency is missing'
fi

echo
echo "PASS=$PASS  FAIL=$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
