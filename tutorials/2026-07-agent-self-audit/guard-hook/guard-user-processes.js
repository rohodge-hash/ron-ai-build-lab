#!/usr/bin/env node
// Drift guard: block obvious commands that terminate processes the agent may not own.
//
// This is an honest speed bump, not a security control. A raw-text matcher passed its own
// 44-assertion suite before outside review found 12 defects: seven bypasses and five false
// positives. The bypasses were quoted executable names, absolute executable paths, an unmodelled
// wrapper, find -exec, two launch-service forms, and split AppleScript flags. The false positives
// were a command lookup, two filenames or environment assignments, English prose, and scripts that
// merely contained fixture text.
//
// The tokenizer rewrite then passed 84 combined checks before another outside review found 30
// defects: 22 bypasses and 8 false positives. The 8 false positives were fixed. Three bypass fixes
// overlapped with those corrections. The remaining 19 bypasses are ACCEPTED AND OPEN in
// accepted-open-bypasses.md and suites/codex-cases.txt. The guard stops obvious drift; it does not
// parse a shell completely, contain a hostile process, or prove an allowed command is safe.
//
// Escape hatch: set PROC_GUARD=off only after the human operator approves it.

const KILLERS = new Set(['pkill', 'killall', 'shutdown', 'reboot', 'halt']);
const SHELLS = new Set(['sh', 'bash', 'zsh', 'dash', 'ksh', 'fish']);

const KEYWORDS = new Set(['if', 'then', 'else', 'elif', 'while', 'until', 'do', 'done', '!', 'fi']);
const WRAPPERS = new Set([
  'sudo', 'doas', 'env', 'nohup', 'time', 'nice', 'ionice', 'chrt', 'setsid', 'stdbuf',
  'xargs', 'timeout', 'gtimeout', 'watch', 'command', 'builtin', 'exec',
]);
const VALUE_FLAGS = {
  sudo: ['-u', '-g', '-C', '-p', '-h', '-U', '-r', '-t'],
  doas: ['-u', '-C'],
  xargs: ['-n', '-P', '-I', '-L', '-a', '-d', '-E', '-s'],
  timeout: ['-s', '-k'], gtimeout: ['-s', '-k'],
  env: ['-u', '-S'], watch: ['-n', '-d'], nice: ['-n'], ionice: ['-c', '-n', '-p'],
  chrt: ['-p'], stdbuf: ['-i', '-o', '-e'],
  time: ['-o', '-f'],
  exec: ['-a'],
};
const LOOKUP_FLAGS = { command: /^-{1,2}[vV]$/, sudo: /^(-l|--list)$/, doas: /^-L$/ };
const LAUNCHCTL_TEARDOWN = /^(unload|bootout|remove|kill|disable|stop)$/;

function segments(s) {
  const out = [];
  let cur = '', q = null;
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (q) { cur += c; if (c === q) q = null; continue; }
    if (c === "'" || c === '"') { q = c; cur += c; continue; }
    if (c === '\\') { cur += c + (s[i + 1] || ''); i++; continue; }
    if (c === '#' && (cur === '' || /\s$/.test(cur))) {
      out.push(cur); cur = '';
      while (i < s.length && s[i] !== '\n') i++;
      continue;
    }
    if (c === '$' && s[i + 1] === '(') { out.push(cur); cur = ''; i++; continue; }
    if (';\n&|(){}`'.includes(c)) { out.push(cur); cur = ''; continue; }
    cur += c;
  }
  out.push(cur);
  return out.filter((x) => x.trim());
}

function tokenize(s) {
  const out = [];
  let cur = '', q = null, quoted = false;
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (q) { if (c === q) q = null; else cur += c; continue; }
    if (c === "'" || c === '"') { q = c; quoted = true; continue; }
    if (c === '\\') { cur += (s[i + 1] || ''); i++; continue; }
    if (/\s/.test(c)) {
      if (cur || quoted) { out.push(cur); cur = ''; quoted = false; }
      continue;
    }
    cur += c;
  }
  if (cur || quoted) out.push(cur);
  return out;
}

const basename = (t) => t.replace(/^.*\//, '');

function resolveExec(tokens) {
  let i = 0;
  while (i < tokens.length) {
    const t = tokens[i];
    if (!t) { i++; continue; }
    if (/^[A-Za-z_][A-Za-z0-9_]*=/.test(t)) { i++; continue; }
    const name = basename(t);
    if (KEYWORDS.has(name)) { i++; continue; }
    if (WRAPPERS.has(name)) {
      i++;
      let lookupOnly = false;
      while (i < tokens.length && tokens[i].startsWith('-')) {
        const f = tokens[i];
        const lk = LOOKUP_FLAGS[name];
        if (lk && lk.test(f)) lookupOnly = true;
        if ((VALUE_FLAGS[name] || []).includes(f)) i++;
        i++;
      }
      if (lookupOnly) return null;
      if (name === 'timeout' || name === 'gtimeout') i++;
      continue;
    }
    return { name, args: tokens.slice(i + 1) };
  }
  return null;
}

function isAppleScriptQuit(seg) {
  if (/\bquit\s+app(?:lication)?\b/i.test(seg)) return true;
  if (!/\btell\s+app(?:lication)?\b/i.test(seg)) return false;
  return /-e\s*(['"])\s*quit\b[^'"]*\1/i.test(seg)
    || /\bto\s+quit\s*(['"]|;|$)/im.test(seg);
}

function offenders(cmd, depth) {
  const found = [];
  if (depth > 3) return found;

  for (const seg of segments(cmd)) {
    const toks = tokenize(seg);
    if (!toks.length) continue;

    const ex = resolveExec(toks);
    if (!ex) continue;
    const { name, args } = ex;

    if (name === 'find') {
      for (let i = 0; i < args.length - 1; i++) {
        if (/^-(exec|execdir|ok|okdir)$/.test(args[i]) && KILLERS.has(basename(args[i + 1]))) {
          found.push(basename(args[i + 1]));
        }
      }
    }

    if ((name === 'pkill' || name === 'killall') && args.includes('-0')) continue;
    if (KILLERS.has(name)) { found.push(name); continue; }

    if (name === 'kill' && args.length && args[args.length - 1] === '-1') {
      found.push('kill -1'); continue;
    }
    if (name === 'launchctl') {
      const sub = args.find((a) => !a.startsWith('-'));
      if (sub && LAUNCHCTL_TEARDOWN.test(sub)) {
        found.push('launchctl teardown'); continue;
      }
    }
    if (name === 'osascript' && isAppleScriptQuit(seg)) {
      found.push('AppleScript quit'); continue;
    }
    if (SHELLS.has(name)) {
      const ci = args.indexOf('-c');
      if (ci !== -1 && args[ci + 1]) found.push(...offenders(args[ci + 1], depth + 1));
    }
  }
  return found;
}

let raw = '';
process.stdin.on('data', (d) => (raw += d));
process.stdin.on('end', () => {
  try {
    const input = JSON.parse(raw || '{}');
    if (input.tool_name !== 'Bash') return done();
    if (process['env'].PROC_GUARD === 'off') return done();

    const cmd = (input.tool_input && input.tool_input.command) || '';
    if (!cmd) return done();

    const hits = offenders(cmd, 0);
    if (!hits.length) return done();

    try {
      const sid = String(input.session_id || '').replace(/[^A-Za-z0-9._-]/g, '');
      if (sid && process['env'].BG_LEDGER !== 'off') {
        const dir = require('path').join(
          require('os').homedir(), '.agent-hooks', '.self-audit-ledger'
        );
        require('fs').mkdirSync(dir, { recursive: true });
        require('fs').appendFileSync(
          require('path').join(dir, sid + '.denies.log'),
          hits[0] + ' :: ' + cmd.split('\n')[0].slice(0, 200) + '\n',
          'utf8'
        );
      }
    } catch (e) { /* telemetry must never break the guard */ }

    process.stdout.write(JSON.stringify({
      hookSpecificOutput: {
        hookEventName: 'PreToolUse',
        permissionDecision: 'deny',
        permissionDecisionReason:
          'Process ownership rule: blocked `' + hits[0] + '`. Do not kill, quit, or restart ' +
          'a process you did not start. Launch an isolated test process instead, or clean up ' +
          'your own process by PID. If this command is genuinely required, ask the human ' +
          'operator before using PROC_GUARD=off. This guard is a speed bump, not a security wall.'
      }
    }));
  } catch (e) {
    // Malformed input must never block unrelated work.
  }
  process.exit(0);
});

function done() { process.exit(0); }
