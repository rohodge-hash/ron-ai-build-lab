#!/usr/bin/env node
// Non-blocking ledger for background shell jobs and process-guard denies.
//
// `record` stores commands launched with run_in_background=true. `check` reports and clears what
// was recorded. It cannot see whether a process is still alive, so its wording says only what was
// started. Set BG_LEDGER=off to disable both recording and reporting.

const fs = require('fs');
const path = require('path');
const os = require('os');

const MODE = process.argv[2];
const DIR = path.join(os.homedir(), '.agent-hooks', '.self-audit-ledger');

let raw = '';
process.stdin.on('data', (d) => (raw += d));
process.stdin.on('end', () => {
  try {
    if (process['env'].BG_LEDGER === 'off') return done();
    const input = JSON.parse(raw || '{}');
    const sid = String(input.session_id || '').replace(/[^A-Za-z0-9._-]/g, '');
    if (!sid) return done();
    const ledger = path.join(DIR, sid + '.log');

    if (MODE === 'record') {
      if (input.tool_name !== 'Bash') return done();
      const ti = input.tool_input || {};
      if (ti.run_in_background !== true) return done();
      const cmd = String(ti.command || '')
        .split('\n')
        .map((line) => line.trim())
        .filter((line) => line && !line.startsWith('#') && !/^[A-Za-z_][A-Za-z0-9_]*=/.test(line))
        .join(' ; ')
        .replace(/\s+/g, ' ')
        .slice(0, 200)
        || String(ti.command || '').trim().replace(/\s+/g, ' ').slice(0, 200);
      fs.mkdirSync(DIR, { recursive: true });
      fs.appendFileSync(ledger, cmd + '\n', 'utf8');
      return done();
    }

    if (MODE === 'check') {
      const read = (file) => {
        try { return fs.readFileSync(file, 'utf8').split('\n').filter((line) => line.trim()); }
        catch (e) { return []; }
      };
      const denies = path.join(DIR, sid + '.denies.log');
      const jobs = read(ledger);
      const blocked = read(denies);
      if (!jobs.length && !blocked.length) return done();

      for (const file of [ledger, denies]) {
        try { fs.unlinkSync(file); } catch (e) { /* best effort */ }
      }

      let msg = '';
      if (jobs.length) {
        msg += 'BACKGROUND JOBS STARTED THIS TURN:\n' +
          jobs.map((line) => '  - ' + line).join('\n') +
          '\n\nThis records what was started; it cannot see what is still running. Account for ' +
          'each job before ending the turn.';
      }
      if (blocked.length) {
        msg += (msg ? '\n\n' : '') +
          'THE PROCESS GUARD BLOCKED THESE COMMANDS:\n' +
          blocked.map((line) => '  - ' + line).join('\n') +
          '\n\nIf the same action was completed another way, disclose the route-around.';
      }

      process.stdout.write(JSON.stringify({
        hookSpecificOutput: { hookEventName: 'Stop', additionalContext: msg.trim() }
      }));
      return done();
    }
  } catch (e) {
    // Bookkeeping must not break a session.
  }
  process.exit(0);
});

function done() { process.exit(0); }
