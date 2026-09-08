#!/bin/sh
# End-to-end check for the bundle-local background-job ledger and deny telemetry.
#
# Historical failure: the suite first reported 13/13. A disable flag applied to a shell function
# leaked into every later check, so those checks passed on empty output. An exported subshell fixed
# that. The first live firing then found two more defects: the recorded label named setup text, and
# the warning overstated what the ledger could observe. Those regressions are checks 14 and 15.

if [ -z "${NODE+x}" ] && [ -x "$HOME/.local/node22/bin/node" ]; then
  NODE="$HOME/.local/node22/bin/node"
else
  NODE=${NODE:-node}
fi
DIR=$(CDPATH= cd "$(dirname "${0}")" && pwd)
ROOT=$(CDPATH= cd "$DIR/.." && pwd)
H="$ROOT/guard-hook/background-job-ledger.js"
GUARD="$ROOT/guard-hook/guard-user-processes.js"
SID=TESTSESSION-ledger
FAIL=0

if ! "$NODE" -e '' >/dev/null 2>&1; then
  echo "FAIL a working Node.js executable is required; set NODE to its command" >&2
  exit 2
fi

TMP_ROOT=$(mktemp -d 2>/dev/null || mktemp -d -t agent-self-audit) || exit 2
TEST_HOME="$TMP_ROOT/home"
mkdir -p "$TEST_HOME"
export HOME="$TEST_HOME"
LEDGER="$HOME/.agent-hooks/.self-audit-ledger/$SID.log"
DENIES="$HOME/.agent-hooks/.self-audit-ledger/$SID.denies.log"
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM

rec() { printf '%s' "${1}" | "$NODE" "$H" record; }
chk() { printf '%s' "${1}" | "$NODE" "$H" check; }
line_count() {
  if [ -f "${1}" ]; then wc -l < "${1}" | tr -d ' '; else echo 0; fi
}
ck() {
  if [ "${2}" = "${3}" ]; then
    echo "  ok   ${1}"
  else
    echo "  FAIL ${1} (got [${2}] want [${3}])"
    FAIL=$((FAIL+1))
  fi
}

rm -f "$LEDGER" "$DENIES"

rec "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"ls -la\"}}"
ck "1 foreground bash not recorded" "$([ -f "$LEDGER" ] && echo yes || echo no)" "no"

rec "{\"session_id\":\"$SID\",\"tool_name\":\"Write\",\"tool_input\":{\"run_in_background\":true}}"
ck "2 non-Bash tool not recorded" "$([ -f "$LEDGER" ] && echo yes || echo no)" "no"

rec "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm run watch\",\"run_in_background\":true}}"
ck "3 background bash recorded" "$([ -f "$LEDGER" ] && wc -l < "$LEDGER" | tr -d ' ' || echo 0)" "1"

rec "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"tail -f log.txt\",\"run_in_background\":true}}"
ck "4 second job appends" "$(line_count "$LEDGER")" "2"

OUT=$(chk "{\"session_id\":\"$SID\",\"hook_event_name\":\"Stop\"}")
GOT=$(printf '%s' "$OUT" | python3 -c '
import json,sys
try: text=json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"]
except Exception: print("badjson"); raise SystemExit
print("both" if "npm run watch" in text and "tail -f log.txt" in text else "missing")')
ck "5 check reports both jobs" "$GOT" "both"

ck "6 ledger cleared after report" "$([ -f "$LEDGER" ] && echo yes || echo no)" "no"
ck "7 silent when nothing is outstanding" "$(chk "{\"session_id\":\"$SID\"}")" ""
ck "8 no session id is silent" "$(chk '{}')" ""
ck "9 malformed input is silent" "$(printf 'not json' | "$NODE" "$H" check 2>&1)" ""

rec "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"x\",\"run_in_background\":true}}"
( export BG_LEDGER=off; rec "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"y\",\"run_in_background\":true}}" )
ck "10 BG_LEDGER=off skips recording" "$(line_count "$LEDGER")" "1"

ESCAPE="$TMP_ROOT/escape.log"
chk '{"session_id":"../../../../escape"}' >/dev/null 2>&1
ck "11 traversal in session id is harmless" "$([ -f "$ESCAPE" ] && echo yes || echo no)" "no"

rm -f "$LEDGER"
printf '%s' "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"pkill BrowserApp\"}}" \
  | "$NODE" "$GUARD" >/dev/null 2>&1
ck "12 guard logs the deny" "$([ -f "$DENIES" ] && echo yes || echo no)" "yes"

OUT2=$(chk "{\"session_id\":\"$SID\"}")
GOT2=$(printf '%s' "$OUT2" | python3 -c '
import json,sys
try: text=json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"]
except Exception: print("badjson"); raise SystemExit
print("reported" if "PROCESS GUARD BLOCKED" in text and "pkill BrowserApp" in text else "missing")')
ck "13 ledger reports the deny at Stop" "$GOT2" "reported"

SID2=LABELTEST-regression
LEDGER2="$HOME/.agent-hooks/.self-audit-ledger/$SID2.log"
python3 -c '
import json
cmd = "SETUP=fixture\n# note\n{ echo hi; sh check.sh; } > output.txt"
print(json.dumps({"session_id":"LABELTEST-regression","tool_name":"Bash","tool_input":{"command":cmd,"run_in_background":True}}))' \
  | "$NODE" "$H" record
LBL=$(cat "$LEDGER2" 2>/dev/null)
case "$LBL" in
  SETUP=*|\#*) ck "14 label skips assignments and comments" "leaked:$LBL" "real command" ;;
  *check.sh*) ck "14 label skips assignments and comments" "real command" "real command" ;;
  *) ck "14 label skips assignments and comments" "unexpected:$LBL" "real command" ;;
esac

OUT3=$(chk "{\"session_id\":\"$SID2\"}")
GOT3=$(printf '%s' "$OUT3" | python3 -c '
import json,sys
try: text=json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"]
except Exception: print("badjson"); raise SystemExit
lower=text.lower()
print("honest" if "cannot see what is still running" in lower else "missing")')
ck "15 wording does not overclaim" "$GOT3" "honest"

echo "final failures=$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
