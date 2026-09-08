# Do Not Let AI Check Its Own Work

I use AI to build things. Apps, workflows, writing, agents.

After a while you start trusting it. Then you ask it to check its own work, which is a bad idea.

It will tell you everything is fine. Everything is not fine. There are bugs in it. There are
mistakes. It skips things it overlooked or just ignored, even with clear instructions you gave it.

So ask a different AI to check the work.

That usually finds problems the first one missed. It took minutes.

## Why this matters to you

If you use AI for real work — getting things done, starting a business, writing, problem solving,
images, whatever it is — when it says it is done, it is usually not done.

Get a second AI to check it.

## The more AI you have, the better

Use different models to verify each other. If you pay for a few, use them. If you pay for none,
there are free and local ones that work fine. There is no excuse there.

And you still have to think. You cannot assume the AI got it right. You check what is going on.
You verify it yourself.

**You are the final gate.**

## What happened when I did this

I had four sets of tests. All four passed. All four were hiding real bugs.

![The tests all passed. The tests were wrong. 44 passed hid 12 bugs, 84 passed hid 30 bugs, 13 passed hid 2 bugs.](tests-were-wrong.png)

The full count and where every number came from is in `source-packet.md`.

## Try it yourself

Everything I used is in this folder. You need Node.js, Python 3, and a shell. Nothing to install.

```sh
sh suites/check-patches.sh
sh suites/run-cases.sh
sh suites/check-ledger.sh
sh suites/run-codex-cases.sh
```

A clean copy prints this:

```text
PASS=44  FAIL=0
failures=0
final failures=0
failures=0  accepted_gaps=19
```

Now break it on purpose. A test that passes proves nothing until you have watched it fail.

```sh
BG_LEDGER=off sh suites/check-ledger.sh
```

That has to end with `final failures=8` and exit 1. If it stays green, the test is not testing.

## Before you use any of this

`guard-hook/guard-user-processes.js` catches mistakes. It does not stop anyone who is trying.
There are 19 known ways around it, listed in `guard-hook/accepted-open-bypasses.md`.

## What this does not prove

One build, one machine, one day. It does not prove the guard is safe. It does not prove a second
AI always finds more. No claim here about speed, money, or anyone else using it.

## The details

**What you learn:** how to check work an AI built, using a second AI, without taking either one's
word for it. Run the tests, break them on purpose to prove they still catch things, send the work
to a model from a different company, then check each thing it flags yourself before you change
anything.

**What is in here:**

- `README.md` — this page.
- `source-packet.md` — where every number came from, and what it does not prove.
- `guard-hook/guard-user-processes.js` — the guard, with its limits written in the file.
- `guard-hook/background-job-ledger.js` — the job log the ledger tests need.
- `guard-hook/accepted-open-bypasses.md` — the 19 known ways around the guard.
- `guard-hook/settings.example.json` — example wiring.
- `suites/` — the four test suites and their case files.
- `tests-were-wrong.png` — the picture above.

**What I left out, on purpose:** private files and raw session logs · anything with my machine's
paths or settings in it · passwords, accounts and keys · my own operating rules and unrelated hooks
· full copies of other people's articles or transcripts · any claim about money, results, or other
people using this. Nothing here says anyone but me has run it.

**One thing the public copy cannot check:** `suites/check-patches.sh` keeps its 44 checks, but the
ones that tested my own wiring were swapped for checks that the files here are intact. It cannot
prove your setup actually calls the guard. Test that yourself — feed it a harmless command that
should be blocked, and confirm your setup blocks it before the shell runs.

**Where this came from:** one build-and-check session on a 2015 MacBook Pro, 2026-07. No outside
sources are copied here.
