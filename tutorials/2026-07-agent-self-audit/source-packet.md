# Source Packet — Agent Self-Audit

## Source Links

Public source links:

- none

Private source material was reduced into this packet before export. Raw work orders, machine paths,
session traces, and private configuration are excluded.

## What The Source Shows

Four suite entry points were green during one build-and-audit sequence:

- a 44-assertion base suite;
- a historical 40-case adversarial suite, bringing the rewritten guard's combined count to 84;
- a ledger suite that reached 13 checks before its first live firing exposed two more defects;
- an initial 44-assertion result whose independent review was first skipped behind an instruction
  that had not actually been given.

Outside review found 12 defects after the first 44/44 result. A rewrite then passed the combined
84/84 checks, and the next outside review found 30 defects: 22 bypasses and 8 false positives.
After the false positives and three overlapping bypasses were corrected, 19 bypasses remained
accepted and open. Those 19 are executable `KNOWN` fixtures in `suites/codex-cases.txt`.

The first 12 were seven bypasses and five false positives. The bypasses were a quoted executable
name, an absolute executable path, an unmodelled timeout wrapper, a `find -exec` invocation, two
launch-service command forms, and an AppleScript command split across flags. The false positives
were a command lookup, a filename that resembled a terminator, an environment assignment with a
terminator-like name, harmless English prose, and a test harness that carried its own fixture text.

The ledger suite supplies the other concrete failure class. A disable flag was applied to a shell
function without an isolated exported subshell. In that shell, the flag remained set for later
checks, which then passed on empty output. The corrected suite reached 13 checks. Its first live
firing then exposed two defects not covered by those checks: the job label captured setup text
instead of the real command, and the warning claimed more than the ledger could observe. Those are
tests 14 and 15 in the current `suites/check-ledger.sh`.

The same review also caught a runner that printed failures and still returned exit status zero.
The current ledger suite has an explicit non-zero exit on failure and is falsified in the main
README.

## Count Trace

- `44/44 -> 12`: count the 44 assertions in `suites/check-patches.sh`; the 12 historical defect
  cases are enumerated in the header of `guard-hook/guard-user-processes.js`.
- `84/84 -> 30`: 44 base assertions plus the 40 non-`X` cases in `suites/cases.txt`; the three
  `X` regressions were added later. The 30 later findings are the 30 non-comment lines in
  `suites/codex-cases.txt`.
- `13/13 -> 2`: the first 13 checks and the two live-firing regressions are labeled in
  `suites/check-ledger.sh`.
- `19 accepted and open`: count the lines marked `KNOWN` in `suites/codex-cases.txt`.

Useful audit commands:

```sh
grep -v '^#' suites/codex-cases.txt | sed '/^[[:space:]]*$/d' | wc -l
grep -c '|||KNOWN|||' suites/codex-cases.txt
```

Expected output is `30` and `19`.

## The Useful Rule

A suite written by the thing being tested only proves it tested what it already thought of.

Use a checker from a different model lab, because models from the same family can share blind
spots. Treat its report as hypotheses, not truth: reproduce every case yourself before changing
the code.

When a rewrite intended to fix a defect class causes the next independent defect count to rise
from 12 to 30, stop treating the problem as a missing-case list. State the limit and change the
architecture if stronger protection is required.

## What We Are Not Claiming

- The included guard is not a security control.
- The 19 open bypasses are not fixed.
- A silent guard is not proof that a command is safe.
- The suites do not prove the hook is wired into a stranger's harness.
- The defect counts do not predict results for another system.
- No business result or outside-use result is claimed.
- No outside use or reaction is claimed.
