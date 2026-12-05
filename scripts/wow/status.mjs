#!/usr/bin/env node
// WoW v2 — derived status. There is no persistent narrative state: everything
// here is computed from the repo on each run. Continuity is runs/<id>/HANDOFF.md;
// history is git.
//
// Patterns, vocabulary, paths and schemas come from formats.json — the same file
// gates.sh consumes, so enforcement and status derivation cannot disagree about a
// format. Nothing here may hardcode a path or a section name that lives there.
//
//   status.mjs              human summary
//   status.mjs --json       machine output
//   status.mjs --run <id>   scope counters to one run

import { readFileSync, existsSync, readdirSync, statSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { join, dirname, isAbsolute, relative } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const F = (() => {
  // F-46/F-39 (v0.7.1): {run_core} and {task_tail} are the single source of
  // the run-id grammar, expanded identically by both engines at load.
  const raw = JSON.parse(readFileSync(join(HERE, 'formats.json'), 'utf8'));
  const subs = [['{run_date}', raw.ids.run_date], ['{run_slug}', raw.ids.run_slug],
    ['{run_iter}', raw.ids.run_iter]];
  const sub = (str, pairs) => pairs.reduce((acc, [k, v]) => acc.split(k).join(v), str);
  subs.push(['{run_core}', sub(raw.ids.run_core, subs)], ['{task_tail}', raw.ids.task_tail]);
  const walk = (n) => typeof n === 'string' ? sub(n, subs)
    : Array.isArray(n) ? n.map(walk)
    : (n && typeof n === 'object') ? Object.fromEntries(Object.entries(n).map(([k, v]) => [k, walk(v)]))
    : n;
  return walk(raw);
})();
const P = F.paths;

let ROOT = HERE;
try {
  ROOT = execFileSync('git', ['rev-parse', '--show-toplevel'],
    { cwd: HERE, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
} catch { ROOT = join(HERE, '..', '..'); }

function git(...args) {
  try { return execFileSync('git', args, { cwd: ROOT, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }); }
  catch { return ''; }
}
const rp = (...p) => join(ROOT, ...p);
const read = (p) => { try { return readFileSync(p, 'utf8'); } catch { return ''; } };
const lsdir = (p) => { try { return readdirSync(p); } catch { return []; } };
// formats.json holds python-flavoured named groups; JS wants plain groups.
const rx = (pat, flags) => new RegExp(String(pat).replace(/\(\?P<\w+>/g, '('), flags);
// platform/F-109 (v0.7.7): the code-span mask is ONE pattern in formats.json
// (mention_mask.code_span), shared with gates.py — the private single-backtick
// copies here read a ``double-backtick`` span's content as live text.
const maskSpans = (s) => s.replace(new RegExp(F.mention_mask.code_span, 'g'), '');
const fill = (tpl, vars) => Object.entries(vars)
  .reduce((s, [k, v]) => s.split(`{${k}}`).join(v), tpl);
// ADV-R9-02 (v0.7.3 R9): `split('|').slice(1,-1)` dropped the LAST cell of a
// row without a trailing pipe (legal GFM) and split on escaped pipes Python's
// _cells honors (F-18) — two BLOCKED rows counted as one and AT-3 reported a
// real hit green. Same semantics as gates.py _cells: strip outer pipes, split
// on unescaped |, keep every field, unescape \| into cell content.
const cellsOf = (l) => l.trim().replace(/^\|+|\|+$/g, '')
  .split(/(?<!\\)\|/).map(c => c.trim().replace(/\\\|/g, '|'));
// ADV-R10-03 (v0.7.3 R9b): blank the content of fenced code blocks (``` and
// ~~~, the opener token closing only its own kind) so a fenced '# comment'
// cannot terminate a section regex at either consumer — same discipline as
// gates.py _strip_fenced_blocks.
const stripFencedBlocks = (t) => {
  const out = []; let fence = null;
  for (const ln of t.split('\n')) {
    const m = ln.match(/^\s{0,3}(`{3,}|~{3,})/);
    if (fence === null) {
      if (m) { fence = m[1][0]; out.push(''); continue; }
      out.push(ln);
    } else {
      if (m && m[1][0] === fence) fence = null;
      out.push('');
    }
  }
  return out.join('\n');
};

// wow.config.json is repo-local truth (never overwritten by install). PF-d:
// `requirement_id` may override ids.requirement — status.mjs is GATE-2's dual
// consumer and must honor the same effective pattern, or enforcement and
// status derivation disagree about what a requirement row is.
let CFG = {};
try { CFG = JSON.parse(readFileSync(join(HERE, 'wow.config.json'), 'utf8')); } catch { CFG = {}; }
const reqIdPattern = () => CFG.requirement_id || F.ids.requirement;

const args = process.argv.slice(2);
const asJson = args.includes('--json');
const runFilter = args.includes('--run') ? args[args.indexOf('--run') + 1] : null;

// ---------------------------------------------------------------- installation
function hooksDir() {
  // The directory git ACTUALLY reads. Reporting on .git/hooks while the repo set
  // core.hooksPath is how a repo with zero enforcement reported a healthy install.
  const configured = git('config', '--get', 'core.hooksPath').trim();
  if (configured) {
    return { dir: isAbsolute(configured) ? configured : rp(configured), why: 'core.hooksPath' };
  }
  const common = git('rev-parse', '--git-common-dir').trim() || '.git';
  return { dir: isAbsolute(common) ? join(common, 'hooks') : rp(common, 'hooks'),
           why: 'common git dir (inherited by worktrees)' };
}

// ADV-R10-01's rule, ported (audit B1): a 4-space/tab INDENTED code block is a
// mention channel too — starts at an indented line after a blank line, runs
// while lines stay indented or blank. Same shape as gates.py _blank_indented_code.
function blankIndentedCode(t) {
  const out = []; let prevBlank = true, inBlock = false;
  for (const ln of t.split('\n')) {
    const indented = /^(?: {4}|\t)/.test(ln); const blank = !ln.trim();
    if (inBlock) {
      if (blank) { out.push(ln); prevBlank = true; continue; }
      if (indented) { out.push(''); prevBlank = false; continue; }
      inBlock = false;
    }
    if (indented && prevBlank && !blank) { inBlock = true; out.push(''); prevBlank = false; continue; }
    out.push(ln); prevBlank = blank;
  }
  return out.join('\n');
}

// advisor/F-207 (v0.7.7): HANDOFF is OVERWRITTEN at every step, and a rewrite
// that dropped a section, cut a heading or lost the p0-record lines GATE-6
// reads was seen by nothing — the only bound was a line count. A structural
// ADVISORY (reported here, acted on by no gate): every runs_layout.
// handoff_sections heading present exactly once as a whole line (fence-
// stripped), and — against the previous git version of the file (HEAD's when
// the worktree differs, else the one before the last commit touching it) —
// no `p0-record:` line and no `## ` heading silently gone.
function handoffStructure(runId, handoff) {
  const rl = F.runs_layout;
  const problems = [];
  if (!handoff) return problems;
  const headings = (t) => stripFencedBlocks(t).split('\n')
    .map(l => l.match(new RegExp(rl.handoff_heading_line))).filter(Boolean).map(m => m[1].trim());
  const now = headings(handoff);
  for (const sec of rl.handoff_sections) {
    const n = now.filter(h => h === sec).length;
    if (n === 0) problems.push(`no '## ${sec}' section`);
    else if (n > 1) problems.push(`'## ${sec}' appears ${n} times`);
  }
  const rel = fill(rl.handoff, { run_id: runId });
  let prev = git('show', 'HEAD:' + rel), label = 'HEAD';
  if (!prev || prev === handoff) {
    const shas = git('log', '-2', '--format=%H', '--', rel).split(/\s+/).filter(Boolean);
    prev = shas.length === 2 ? git('show', shas[1] + ':' + rel) : '';
    label = shas.length === 2 ? shas[1].slice(0, 7) : '';
  }
  if (prev) {
    const p0 = F.codebase_frontmatter.p0_record;
    const recRe = new RegExp(fill(p0.pattern, { area: p0.any_area, values: p0.values.join('|') }), 'gm');
    const recs = (t) => (stripFencedBlocks(t).match(recRe) || []).map(x => x.trim());
    const have = new Set(recs(handoff));
    const lostRecs = recs(prev).filter(x => !have.has(x));
    if (lostRecs.length) problems.push(`${lostRecs.length} p0-record line(s) present at ${label} are missing: ${lostRecs.slice(0, 3).join('; ')}${lostRecs.length > 3 ? ' …' : ''}`);
    const haveH = new Set(now);
    const lostH = headings(prev).filter(h => !haveH.has(h) && !rl.handoff_sections.includes(h));
    if (lostH.length) problems.push(`heading(s) present at ${label} are gone: ${lostH.slice(0, 4).map(h => '## ' + h).join(', ')}${lostH.length > 4 ? ' …' : ''}`);
  }
  return problems;
}

// v0.7.5 R13b: the `## resume` section and its `clears:` line, located on
// fence-stripped text; the resume text is the first line that is not the
// clears line; the LAST clears line wins (HANDOFF is overwritten, and an
// appended resume is the likely shape).
function resumeOf(handoff) {
  const clean = stripFencedBlocks(handoff);
  const m = clean.match(new RegExp(fill(F.runs_layout.handoff_section_heading, { name: F.runs_layout.handoff_resume_section }), 'm'));
  if (!m) return { text: null, clears: null };
  const clearsRe = new RegExp(F.runs_layout.handoff_clears_field, 'i');
  let clears = null; let text = null;
  for (const ln of m[1].split('\n')) {
    if (!ln.trim()) continue;
    const c = ln.match(clearsRe);
    if (c) { clears = parseInt(c[1], 10); continue; }
    if (text === null) text = ln.trim();
  }
  return { text: text === null ? '(empty)' : text, clears };
}

// v0.7.5 R13b (ADV-R13-11): a report "opens with ## hand-back" by the same
// predicate GATE-15 grades — heading on fence-stripped text within the first
// lines, every required field present — not by the heading occurring anywhere.
// v0.7.7 (advisor/F-210, advisor/F-213, prodsim/F-135): the delegate set is
// GATE-15's (`_delegate_partition` in gates.py) — a file under the delegate
// home (`handback.delegate_files`) counts as an agent report when its name
// carries a listed role (`delegate_role_file` × `delegate_roles`) OR it carries
// a hand-back heading / near-miss; any other file there is an ORCH record,
// counted as `ungraded` and named so it is never invisible.
function globToRe(g) {
  return new RegExp('^' + g.replace(/[.+^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '[^/]*') + '$');
}
function handbacksOf(rd) {
  const hb = F.handback;
  const files = lsdir(join(rd, 'reports')).filter(f => f.endsWith('.md')).map(f => join(rd, 'reports', f));
  const head = new RegExp(hb.heading_pattern, 'i');
  const near = new RegExp(hb.heading_near_miss, 'i');
  const roleRes = hb.delegate_roles.map(r => globToRe(fill(hb.delegate_role_file, { role: r })));
  const ungraded = [];
  for (const g of hb.delegate_files) {
    // the glob's tail after the run segment (`runs/*/orch/*.md` → dir `orch`, name `*.md`)
    const tail = g.split('/').slice(2);
    const name = globToRe(tail.pop());
    const dir = join(rd, ...tail);
    for (const f of lsdir(dir)) {
      if (!name.test(f)) continue;
      const p = join(dir, f);
      if (roleRes.some(r => r.test(f))) { files.push(p); continue; }
      const clean = stripFencedBlocks(read(p)).replace(/<!--[\s\S]*?-->/g, m => m.replace(/[^\n]/g, '')).split('\n');
      // ADV-R15a-09 (R15b), same rule as gates.py _delegate_partition: the exact
      // heading claims the file anywhere; a NEAR-MISS claims it only where a
      // hand-back may open (must_start_within_lines non-blank lines, a leading
      // front-matter block not counted).
      const nearAt = clean.findIndex(ln => near.test(ln));
      let from = 0;
      if (nearAt > 0 && clean[0].trim() === '---') {
        const j = clean.findIndex((l, k) => k > 0 && l.trim() === '---');
        if (j > 0 && j < nearAt) from = j + 1;
      }
      const above = nearAt < 0 ? 0 : clean.slice(from, nearAt).filter(l => l.trim()).length;
      if (clean.some(ln => head.test(ln)) || (nearAt >= 0 && above < hb.must_start_within_lines)) files.push(p);
      else ungraded.push(f);
    }
  }
  const opens = (p) => {
    const lines = stripFencedBlocks(read(p)).split('\n');
    let above = 0, start = -1;
    for (let i = 0; i < lines.length; i++) {
      if (head.test(lines[i])) { start = i; break; }
      if (lines[i].trim()) above++;
    }
    if (start < 0 || above >= hb.must_start_within_lines) return false;
    const body = [];
    for (let i = start + 1; i < lines.length && !/^#{1,6}\s/.test(lines[i]); i++) body.push(lines[i]);
    return hb.required_fields.every(f => body.some(ln => new RegExp(fill(hb.field_pattern, { name: f }), 'i').test(ln)));
  };
  return { reports: files.length, withHandback: files.filter(opens).length, ungraded };
}

function installation() {
  const inst = F.install;
  const want = {};
  for (const f of inst.engine_files) want[f] = f;
  for (const d of inst.engine_dirs) want[d + '/'] = d;
  want[inst.config_file] = inst.config_file;
  const present = {}, missing = [];
  for (const [label, path] of Object.entries(want)) {
    present[label] = existsSync(rp(path));
    if (!present[label]) missing.push(label);
  }
  const { dir, why } = hooksDir();
  const hooks = {}, hookState = {};
  for (const h of inst.hooks) {
    const p = join(dir, h);
    const body = read(p);
    // prodsim/F-77 (v0.7.4): 'MISSING' conflated two states and sent an
    // investigation the wrong way — a mechanism states its subject: ABSENT
    // means no file; FOREIGN means a hook exists and carries no WoW marker
    // (a second installer clobbered ours — the class an old checkout's
    // lifecycle script reproduces at will, since .git/hooks is untracked).
    const state = existsSync(p)
      ? (body.includes(inst.hook_marker) ? 'installed' : 'FOREIGN')
      : 'ABSENT';
    hooks[h] = state === 'installed';        // ADV-R11-10: the boolean API stays
    hookState[h] = state;                    // the subject lives beside it
    if (state !== 'installed') missing.push(`hook:${h} (${state})`);
  }
  const gateIds = Object.keys(F.gates).filter(k => !k.startsWith('$'));
  const untested = gateIds.filter(g =>
    !existsSync(rp(fill(F.non_vacuity.gate_test_file, { gate: g.toLowerCase() }))));
  const wiringTest = existsSync(rp(F.non_vacuity.install_test_file));
  if (!wiringTest) missing.push('tests/' + F.non_vacuity.install_test_file.split('/').pop());
  // engine/F-154 (v0.7.7): "modified since install" lived only in the FULL
  // parity output, which the ORCH is told not to read — the one actor with a
  // routing duty never saw it. Same comparison as gates.py check_parity
  // (sha256 of content against install.digest_manifest).
  let modified = null;
  if (inst.digest_manifest && existsSync(rp(inst.digest_manifest))) {
    try {
      const rec = JSON.parse(read(rp(inst.digest_manifest))).digests || {};
      modified = [];
      for (const rel of Object.keys(rec).sort()) {
        if (!existsSync(rp(rel))) modified.push(rel + ' (missing)');
        else if (createHash('sha256').update(readFileSync(rp(rel))).digest('hex') !== rec[rel]) modified.push(rel);
      }
    } catch { modified = null; }
  }
  return { present, hooks, hookState, hooksDir: relative(ROOT, dir) || dir, hooksWhy: why,
           modifiedSinceInstall: modified,
           missing, gates: gateIds.length, untested, wiringTest,
           node: process.version, recovery: F.gate_failure_recovery };
}

// ---------------------------------------------------------------- requirements
function requirements() {
  const schema = F.requirements_row_schema;
  const rowRe = rx(fill(schema.row, { req: reqIdPattern().replace(/^\^|\$$/g, '') }));
  const vocab = F.status_vocab.allowed;
  const evRe = new RegExp(F.evidence.any);
  const deco = new RegExp(F.status_vocab.cell_decoration, 'g');
  const counts = Object.fromEntries(vocab.map(v => [v, 0]));
  const rows = [];
  let uncited = 0;
  for (const line of read(rp(schema.file)).split('\n')) {
    const m = line.match(rowRe);
    if (!m) continue;
    const id = m[1];
    const cells = cellsOf(line);   // ADV-R10-12: _cells semantics everywhere
    const status = cells.find(c => vocab.includes(c.replace(deco, '').toUpperCase()));
    const s = status ? status.replace(deco, '').toUpperCase() : null;
    if (s) counts[s]++;
    // platform/F-109 class: a backticked citation is a MENTION here too — the
    // count said 'cited' for a row GATE-3 refuses as uncited.
    if (s && schema.evidence_required_for.includes(s) && !evRe.test(maskSpans(line))) uncited++;
    rows.push({ id, status: s });
  }
  return { total: rows.length, counts, uncited, rows };
}

// ----------------------------------------------------------------------- specs
function specs() {
  const jm = F.jira_mapping;
  const dir = rp(P.specs_dir);
  const signRe = new RegExp(jm.signoff_record, 'm');
  const statusRe = new RegExp(jm.status_header, 'm');
  const acRe = new RegExp(F.ids.acceptance_criterion);
  return lsdir(dir).filter(f => f.endsWith('.md')).map(f => {
    const txt = read(join(dir, f));
    const head = txt.split('\n').slice(0, jm.header_lines).join('\n');
    const st = head.match(statusRe);
    const acs = new Set();
    for (const line of txt.split('\n')) {
      if ((line.match(/\|/g) || []).length >= 2) {
        const c = cellsOf(line);   // ADV-R10-12: _cells semantics everywhere
        if (c[0] && acRe.test(c[0])) acs.add(c[0]);
      }
    }
    return { file: f, status: st ? st[1].trim() : '(none)', signed: !!head.match(signRe),
             acs: acs.size, nameValid: new RegExp(F.ids.spec_file).test(f) };
  });
}

// ------------------------------------------------------------------ claim labels
function claimLabels() {
  // FORMATS §2 is a CONVENTION: reported, never gated. formats.json says so, and
  // this is the report it exists for.
  const counts = {};
  const files = [];
  for (const g of F.scan_targets.gated_docs) {
    const dir = g.includes('/') ? g.slice(0, g.lastIndexOf('/')) : '.';
    if (dir.includes('*')) {
      const base = dir.slice(0, dir.indexOf('*')).replace(/\/$/, '');
      for (const sub of lsdir(rp(base))) files.push(join(rp(base), sub));
    } else if (existsSync(rp(g))) files.push(rp(g));
  }
  const texts = files.flatMap(f => {
    try { return statSync(f).isDirectory()
      ? lsdir(f).filter(x => x.endsWith('.md')).map(x => read(join(f, x)))
      : [read(f)]; } catch { return []; }
  });
  for (const [k, pat] of Object.entries(F.claim_labels.patterns)) {
    counts[k] = texts.reduce((a, t) => a + (t.match(new RegExp(pat, 'g')) || []).length, 0);
  }
  return { gated: F.claim_labels.gated, counts };
}

// ------------------------------------------------------------------------ runs
function runs() {
  const rl = F.runs_layout;
  const dir = rp(P.runs_dir);
  const runRe = new RegExp(F.ids.run);
  const out = [];
  for (const d of lsdir(dir)) {
    if (rl.reserved_dirs.includes(d) || d.startsWith('.')) continue;
    if (!runRe.test(d)) continue;
    if (runFilter && d !== runFilter) continue;
    const rd = join(dir, d);
    // frisbii S-6 + its v0.6.4 addendum: one git question is not enough.
    // Tracked file => a run. No tracked but an untracked-UNIGNORED file => a
    // run somebody is mid-creating (must stay listed). Neither => a leftover
    // from archiving — a stray .DS_Store or ignored scratch must not keep a
    // phantom listed (the reported defect wearing a new label).
    const relRun = relative(ROOT, rd);
    if (!git('ls-files', '--', relRun).trim()
        && !git('ls-files', '--others', '--exclude-standard', '--', relRun).trim()) continue;
    const handoff = read(rp(fill(rl.handoff, { run_id: d })));
    const report = read(rp(fill(F.report_row_schema.file, { run_id: d })));
    const posRe = new RegExp(fill(rl.handoff_section_heading, { name: rl.handoff_sections[0] }), 'm');
    const pos = handoff.match(posRe);
    // Count as wc -l does: a POSIX text file ends with a newline, and the
    // split's trailing empty element is that newline, not an 81st line —
    // pre-fix, "80" meant 79 and no conforming file could reach the stated
    // limit (frisbii off-by-one, v0.6.2). The limit itself is ADVISORY (PO
    // 2026-08-24): reported here, acted on by no gate.
    const hLines = handoff ? handoff.split('\n') : [];
    if (hLines.length && hLines[hLines.length - 1] === '') hLines.pop();
    const handoffLines = hLines.length;
    // prodsim/F-122 (v0.7.7): a line bound alone is met by a 40 KB file of
    // eleven long lines — the shape the limit exists for. Bytes are bounded
    // too (runs_layout.handoff_max_bytes), as the hand-back already is
    // (ADV-R13-02). Still ADVISORY.
    const handoffBytes = Buffer.byteLength(handoff, 'utf8');
    // prodsim/F-75 (v0.7.3, ADV-4): a document-wide word match made writing
    // ABOUT a status change the count of it — an amendment explaining what
    // AT-3 counts flipped AT-3 to HIT, and quoting prior text (the honesty
    // contract) inflated the metric being amended. Statuses are counted in
    // TABLE ROWS (status column by header where one resolves — gate-3's own
    // convention; whole row otherwise; blockquoted rows excluded by the
    // ^\s*\| anchor) plus status_prefix sentences outside fences and code
    // spans, which FORMATS sanctions as claims.
    const counts = {};
    for (const v of F.status_vocab.allowed) counts[v] = 0;
    // engine/F-152 (v0.7.7): AT-3 summed BLOCKED cells, so one park that
    // cascaded to seven rows read as seven blockers. A blocker is a ROOT:
    // every BLOCKED(cascade:<src>) contributes its <src> once; a plain
    // BLOCKED row is its own root. The row count stays in statuses.BLOCKED.
    const blockedRoots = new Set();
    const cascadeSrc = new RegExp(F.status_vocab.cascade_source);
    let blockedSeq = 0;
    const noteBlocked = (text) => {
      const c = text.match(cascadeSrc);
      blockedRoots.add(c ? 'cascade:' + c[1] : 'row:' + (++blockedSeq));
    };
    {
      let statusIdx = null, headerCells = null;
      const statusCols = F.status_vocab.status_columns.map(c => c.toLowerCase());
      const prefixRe = new RegExp(F.status_vocab.status_prefix, 'i');
      const stripSpans = maskSpans;
      // platform/F-99 (v0.7.5): the '## audit triggers' section RECORDS
      // counts and never states a status — its own AT-3 row ('0 — no
      // BLOCKED rows') was counted as a BLOCKED and derived AT-3 = HIT.
      // The section is skipped for status counting.
      const atHeadRe = new RegExp('^#{1,6}\\s*' + F.audit_triggers.report_section + '\\b', 'i');
      let inAtSection = false;
      // AUDIT 2026-10-06 §6.1 / B1 (v0.7.5): the counter kept a ```-only
      // toggle while the escrow learned ~~~ fences and indented code (ADV-R10-
      // 01/-03) — a ~~~-fenced example status table inflated AT-3. One helper,
      // both engines: fences of either kind are blanked by their own closer,
      // and an indented code block is blanked too.
      const countable = blankIndentedCode(stripFencedBlocks(report));
      for (const rawLine of countable.split('\n')) {
        const line = rawLine;
        if (/^#{1,6}\s/.test(line)) inAtSection = atHeadRe.test(line);
        if (inAtSection) continue;
        if (!line.trim()) { statusIdx = null; headerCells = null; continue; }
        if (/^\s*\|/.test(line)) {
          const cells = cellsOf(line);
          if (/^\s*\|[\s:|-]+\|\s*$/.test(line)) {
            if (headerCells) {
              statusIdx = headerCells.findIndex(h => statusCols.includes(h.toLowerCase()));
              if (statusIdx < 0) statusIdx = null;
            }
            continue;
          }
          const scope = statusIdx !== null && statusIdx < cells.length
            ? [cells[statusIdx]] : cells;
          for (const cell of scope) {
            const bare = stripSpans(cell);
            for (const v of F.status_vocab.allowed) {
              if (new RegExp(`\\b${v}\\b`).test(bare)) {
                counts[v] += 1;
                if (v === 'BLOCKED') noteBlocked(bare);
              }
            }
          }
          headerCells = cells;
          continue;
        }
        const m = stripSpans(line).match(prefixRe);
        if (m) {
          const word = (m[2] || '').toUpperCase();
          if (word in counts) counts[word] += 1;
          if (word === 'BLOCKED') noteBlocked(stripSpans(line).slice(m.index));
        }
      }
    }
    const missingSections = F.report_row_schema.sections.filter(
      s => report && !new RegExp(`^#+\\s*${s}\\b`, 'mi').test(report));
    const ids = {};
    for (const k of ['deviation', 'park', 'verifier_finding', 'plan_defect', 'cannot_validate']) {
      // prodsim/F-115 (v0.7.7): the id tails were `[0-9]{2}` and are read here
      // with the anchors stripped — CV-…-U4-100/-101/-109 counted as ONE id
      // (their shared two-digit prefix). The tails are `{2,}` in formats.json
      // now; greedy, so nothing truncates. prodsim/F-118: a CV id of ANOTHER
      // run quoted in this run's report is not this run's id — the count is
      // bound to `CV-<this run>-`, the rule the escrow (gates.py gate_7) uses.
      let all = (report + handoff).match(new RegExp(F.ids[k].replace(/^\^|\$$/g, ''), 'g')) || [];
      if (k === 'cannot_validate') all = all.filter(x => x.startsWith(`CV-${d}-`));
      ids[k] = new Set(all).size;
    }
    out.push({
      id: d,
      position: pos ? pos[1].trim().split('\n').filter(Boolean)[0] : '(no position recorded)',
      handoffLines,
      handoffBytes,
      handoffOverLimit: handoffLines > rl.handoff_max_lines || handoffBytes > rl.handoff_max_bytes,
      handoffProblems: handoffStructure(d, handoff),
      blockedRoots: blockedRoots.size,
      hasPlan: existsSync(rp(fill(F.plan_schema.file, { run_id: d }))),
      // platform/F-97 fix 3 (v0.7.5): review rounds live in a field the deriver reads
      reviews: (read(rp(fill(F.plan_schema.file, { run_id: d }))).match(/^reviews:\s*(\S+)/m) || [])[1] || null,
      // v0.7.5: the resume point a fresh ORCH restarts from, and the clears
      // count — read INSIDE the `## resume` section of the fence-stripped
      // HANDOFF, last `clears:` wins (R13b, ADV-R13-05/06, DEV-R13-09: a
      // fenced template beat the real section; a `clears:` under
      // `## position` counted; the bullet/bold spellings read UNRECORDED).
      resume: resumeOf(handoff).text,
      clears: resumeOf(handoff).clears,
      handbacks: handbacksOf(rd),
      hasReport: !!report,
      missingReportSections: report ? missingSections : [],
      constraintsOpen: (handoff.match(new RegExp(rl.open_checkbox, 'gm')) || []).length,
      statuses: counts,
      ids,
      branches: ['base', 'unit', 'integration'].filter(k =>
        git('branch', '--list', '--format=%(refname:short)').split('\n')
          .some(b => new RegExp(F.branch_patterns[k]).test(b.trim()) && b.includes(d))).join(','),
      reports: lsdir(join(rd, 'reports')).filter(f => f.endsWith('.md')).length,
    });
  }
  return out;
}

// ---------------------------------------------------------------- quick / debug
function lanes() {
  const rl = F.runs_layout;
  const q = [];
  const qd = rp(rl.quick_dir);
  const resultRe = new RegExp(rl.quick_result_section, 'mi');
  // DEV-R11-09 (v0.7.4 R11b): a stub a registry row CITES as its proof is not
  // a stale stub whatever its result cell says (platform/F-80's rule, applied
  // to the tool that builds the candidate list — the doc said 'excluded' while
  // the tool still listed it, then refused the deletion it had suggested).
  const registries = [F.gap_row.file, F.paths.requirements].map(f => read(rp(f))).join('\n');
  const citedBy = (path) => {
    const hits = [];
    for (const [i, ln] of registries.split('\n').entries()) {
      if (maskSpans(ln).includes('ev:file{' + path)) hits.push(i + 1);
    }
    return hits;
  };
  for (const slug of lsdir(qd)) {
    const note = rp(fill(rl.quick, { slug }));
    if (!existsSync(note)) continue;
    const cited = citedBy(fill(rl.quick, { slug }));
    const m = read(note).match(resultRe);
    // platform/F-62 residual (v0.7.2): a pattern that fails to match is an UNREADABLE
    // section, never an empty one — collapsing the two turned a JS-dialect
    // regex miss into a 62-record deletion list a PO had already approved.
    // The subject-absent rule GATES-SPEC states for gates, applied to the
    // deriver: unreadable is reported as its own state and is never stale.
    const unreadable = !m;
    const empty = m ? m[1].trim() === '' : false;
    // prodsim/F-114 (v0.7.5): age from the DIRECTORY DATE (YYMMDD), not the
    // note's mtime, which a fresh clone resets to now — same rule as gates.py.
    const dm = slug.match(/^(\d{2})(\d{2})(\d{2})-/);
    const born = dm ? new Date(2000 + +dm[1], +dm[2] - 1, +dm[3]).getTime() : statSync(note).mtimeMs;
    const ageDays = (Date.now() - born) / 86400000;
    q.push({ slug, empty, unreadable, ageDays: Math.round(ageDays), cited,
             stale: empty && ageDays > rl.quick_stale_days && cited.length === 0 });
  }
  const decisionName = rl.debug_decision ? rl.debug_decision.split('/').pop() : null;
  const open = lsdir(rp(rl.debug_dir)).filter(f => f.endsWith('.md') && f !== decisionName);
  const resolved = lsdir(rp(rl.debug_resolved_dir)).filter(f => f.endsWith('.md'));
  // platform/F-81 (v0.7.4): a debug record RENAMED into resolved/ was later
  // "restored" from history as if deleted — two live copies, one slug counted
  // once as open and once as resolved, and the derived view wrong for a day.
  // Two directories holding one lane's records get an intersection test.
  const both = open.filter(f => resolved.includes(f));
  // prodsim/F-80 (v0.7.4): a batch of open records needs a DECISION SURFACE
  // the PO reads instead of the records; its absence is mechanically visible.
  const decision = rl.debug_decision ? rp(rl.debug_decision) : null;
  const decisionPresent = decision ? existsSync(decision) : null;
  return { quick: q, debugOpen: open, debugResolved: resolved.length,
           debugBoth: both, decisionSurface: rl.debug_decision || null, decisionPresent };
}

// -------------------------------------------------------------- audit triggers
function at4Count() {
  // Derived by the gate that owns the citation rule, not re-implemented here.
  const t = F.audit_triggers['AT-4'];
  if (!t.source_command) return null;
  const [cmd, ...rest] = t.source_command;
  if (!existsSync(rp(cmd))) return null;
  try {
    const out = execFileSync(rp(cmd), runFilter ? [...rest, '--run', runFilter] : rest,
      { cwd: ROOT, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
    const m = out.match(new RegExp(t.count_pattern));
    return m ? parseInt(m[1], 10) : null;
  } catch (e) {
    const out = (e.stdout || '') + (e.stderr || '');
    const m = out.match(new RegExp(t.count_pattern));
    return m ? parseInt(m[1], 10) : null;
  }
}

function auditTriggers(rs) {
  const t = F.audit_triggers;
  const notes = {
    orch: 'recorded by the ORCH in RUN-REPORT — not derivable from files alone',
    po: 'a judgment call recorded by the PO at G4 — never derived',
  };
  const derived = {};
  // F-34 (v0.6.4): the AT-3 sum was cross-run — BLOCKED tokens accumulated in
  // reports that are never rewritten, so the first run to block twice pinned
  // the trigger HIT forever, and archiving a run CHANGED the number. Scope to
  // the run in question: --run when given, else the newest active run, as the
  // metric's own name (blockers_this_run) and P4's wording both promise.
  const scopeRun = runFilter ? rs.filter(r => r.id === runFilter)
                             : rs.slice(-1);
  // F-33 (v0.6.4): derived_by 'orch' means READ THE DURABLE HOME — the run's
  // RUN-REPORT '## audit triggers' table — never 'give up'. Three of five
  // triggers rendered 'not derived' against numbers that were derived,
  // recorded and cited: PF-03's founding gap, recurring in the file that
  // fixed it.
  // ADV-R9-07 (v0.7.3 R9): this regex was INLINED here (#+) while gate-7's
  // escrow used the ##-only handoff template — '### audit triggers' derived a
  // hit with no escrow row demanded. Both consumers now read the one home.
  const atSec = new RegExp(fill(t.section_heading, { name: t.report_section }), 'mi');
  const atRow = new RegExp(t.report_row, 'm');
  const reported = {};
  // prodsim/F-74 fix 3 (v0.7.3): the deriver states what it SAW, not only
  // what it wanted — 'not recorded, record it there' pointed the operator at
  // a file where the record already was, in a shape the old pattern refused.
  let atRowsSeen = 0, atRowsParsed = 0, atSectionsSeen = 0;
  for (const r of scopeRun) {
    const rep = stripFencedBlocks(read(rp(fill(F.report_row_schema.file, { run_id: r.id }))));
    const sec = rep.match(atSec);   // ADV-R10-03: fenced '#' is not a heading
    if (!sec) continue;
    atSectionsSeen += 1;
    const secLines = sec[1].split('\n');
    for (let i = 0; i < secLines.length; i++) {
      const line = secLines[i];
      const isPipe = /^\s{0,3}\|/.test(line) && !/^\s*\|[\s:|-]+\|\s*$/.test(line);
      // ADV-R9-12 (R9): a header row (the pipe line a separator follows) is
      // not a failed data row — counting it as 'seen' made every healthy
      // table read as one row short of parsing.
      const isHeader = isPipe && /^\s*\|[\s:|-]+\|\s*$/.test(secLines[i + 1] || '');
      if (isPipe && !isHeader) atRowsSeen += 1;
      const m = line.match(atRow);
      if (m) { reported[m[1]] = parseInt(m[2], 10); atRowsParsed += 1; }
    }
  }
  // platform/F-87 fix 3 + F-88 fix 2 (v0.7.5): a section SEEN with zero pipe
  // rows is its own state; an archived run named with --run is read back.
  let atSectionNoRows = false;
  if (atSectionsSeen > 0 && atRowsSeen === 0) atSectionNoRows = true;
  const archivedReported = {};
  if (runFilter && scopeRun.length === 0) {
    const arep = stripFencedBlocks(read(rp(join(F.runs_layout.archive_dir, runFilter, 'RUN-REPORT.md'))));
    const asec = arep.match(atSec);
    if (asec) for (const line of asec[1].split('\n')) {
      const m = line.match(atRow);
      if (m) archivedReported[m[1]] = parseInt(m[2], 10);
    }
  }
  for (const [k, cfgT] of Object.entries(t)) {
    if (k.startsWith('$') || typeof cfgT !== 'object' || !cfgT.metric) continue;
    let value = null, note = notes[cfgT.derived_by] || null;
    if (cfgT.derived_by === 'orch') {
      if (k in reported) { value = reported[k]; note = 'read from RUN-REPORT ## audit triggers (F-33)'; }
      else if (k in archivedReported) { value = archivedReported[k]; note = 'read back from the ARCHIVED run\'s RUN-REPORT §audit triggers (platform/F-88)'; }
      // DEV-R9-09 (v0.7.3 R9): on a repo with no run this diagnostic implied a
      // parse failure the operator should fix — rows-seen/parsed is only said
      // when there was a table to parse.
      else if (scopeRun.length === 0) note = 'no ACTIVE run — the ORCH records it in RUN-REPORT §audit triggers at P4; archived runs are not re-derived (F-36)';
      else if (atSectionsSeen === 0) note = `run has no RUN-REPORT ${t.report_section} section yet — the ORCH records it there at P4 (F-33)`;
      else if (atSectionNoRows) note = `section present, 0 table rows — triggers are recorded as | AT-n | <int> | rows, not bullets (platform/F-87)`;
      else note = `not parsed from the run RUN-REPORT ## audit triggers table (${atRowsSeen} data row(s) seen, ${atRowsParsed} parsed — a row parses when it starts within 3 spaces of column 0, the AT-id leads cell 1 and an integer leads cell 2; prodsim/F-74)`;
    }
    if (cfgT.derived_by === 'po') {
      // prodsim/F-87e (v0.7.4): F-33's own defect, fixed for orch and left in
      // the po branch of the same function — a PO ruling recorded exactly
      // where the format asks for it (the RUN-REPORT audit-triggers table)
      // was invisible to the tool that reports triggers. A recorded po value
      // is read back; only an UNrecorded one awaits the PO.
      if (k in reported) { value = reported[k]; note = 'PO ruling read from RUN-REPORT §audit triggers (recorded at G4; F-33/F-87e)'; }
      else if (k in archivedReported) { value = archivedReported[k]; note = 'PO ruling read back from the ARCHIVED run\'s RUN-REPORT (platform/F-88)'; }
      else if (atSectionNoRows) note = `section present, 0 table rows — a ruling is recorded as a | AT-n | <int> | row (platform/F-87)`;
      else note = 'awaiting PO at G4 — a judgement, never derived';
    }
    if (k === 'AT-3') {
      // platform/F-88 (v0.7.5): for an ARCHIVED run scopeRun is empty and the
      // reduce printed a bare 0 beside three triggers that said "not derived"
      // — one number, three absences, about one run. Read the recorded value
      // back when the run is archived; derive only from an active run.
      // engine/F-152 (v0.7.7): the value is ROOT blockers; the row count is said beside it.
      if (scopeRun.length) {
        value = scopeRun.reduce((a, r) => a + (r.blockedRoots || 0), 0);
        const rowsN = scopeRun.reduce((a, r) => a + (r.statuses.BLOCKED || 0), 0);
        note = `${value} root blocker(s) across ${rowsN} BLOCKED row(s) — every BLOCKED(cascade:<src>) counts its source once, a plain BLOCKED row counts itself (engine/F-152)`;
      }
      else if (k in archivedReported) { value = archivedReported[k]; note = 'read back from the ARCHIVED run\'s RUN-REPORT §audit triggers (platform/F-88)'; }
      else { value = null; note = 'not derived — no ACTIVE run; archived runs are not re-derived (F-36, platform/F-88)'; }
    }
    if (k === 'AT-6' && !(k in reported)) {
      // v0.7.5 (PO trait, router-not-reader): the ORCH's context clears this
      // run — a SELF-REPORT (ADV-R13-09, DEV-R13-11): the RUN-REPORT row once
      // recorded at P4 (the orch branch above), else HANDOFF `## resume`
      // `clears: <n>` (inside the section, last wins — R13b); an archived run
      // reads back its row; a HANDOFF with no clears line is UNRECORDED.
      if (scopeRun.length) {
        const r = scopeRun[scopeRun.length - 1];
        const c = resumeOf(read(rp(fill(F.runs_layout.handoff, { run_id: r.id })))).clears;
        if (c !== null) { value = c; note = 'read from HANDOFF ## resume `clears:` — the ORCH\'s own count of forced restarts inside a phase (self-reported; a phase entry in a new session is not a clear)'; }
        else { value = null; note = 'HANDOFF `## resume` carries no `clears: <n>` line — the ORCH writes it before every delegation batch (FORMATS §8, v0.7.5); unrecorded is not zero, and GATE-7 refuses a publish without the row'; }
      } else if (k in archivedReported) { value = archivedReported[k]; note = 'read back from the ARCHIVED run\'s RUN-REPORT §audit triggers'; }
      else { value = null; note = 'no ACTIVE run'; }
    }
    if (k === 'AT-4') {
      value = at4Count();
      if (value === null) note = `${t['AT-4'].source_command[0]} did not run (python3 missing?)`;
      else note = 'stale file:line refs in docs this run did not modify (gates.sh gate-5 --sweep)';
    }
    derived[k] = { metric: cfgT.metric, value, note,
                   threshold: cfgT.threshold, comparator: cfgT.comparator,
                   hit: value === null ? null
                     : (cfgT.comparator === '>' ? value > cfgT.threshold : value >= cfgT.threshold) };
  }
  return derived;
}

// ---------------------------------------------------------------------- render
// ------------------------------------------------------------ obligations (§12)
// status.mjs answers "what does this state require next", not only "what is the
// state" — the founding gap of PF-03/F-6: an owed audit lived in a signed
// spec's prose, and nothing derived read it.
function obligations() {
  const gr = F.gap_row;
  const p = join(ROOT, gr.file);
  if (!existsSync(p)) return { registry: false, open: [], discharged: 0, problems: [`no ${gr.file}`] };
  const rows = [], problems = [];
  const rowRe = new RegExp(gr.row_start.replace(/^\^/, ''));
  const effRe = new RegExp(gr.effect_cell);
  for (const ln of readFileSync(p, 'utf8').split('\n')) {
    if (!/^\|/.test(ln) || !rowRe.test(ln)) continue;
    const cells = cellsOf(ln);   // ADV-R9-02: same _cells semantics as gates.py
    if (cells.length < gr.columns.length) { problems.push(`short row: ${cells[0] ?? ''}`); continue; }
    const row = Object.fromEntries(gr.columns.map((c, i) => [c, cells[i]]));
    row.open = !new RegExp(gr.discharged_id).test(row.id);
    row.id_plain = row.id.replace(/~~/g, '');
    const m = effRe.exec(row.effect);
    if (!m) { problems.push(`${row.id_plain}: effect outside closed vocabulary: ${row.effect.slice(0, 40)}`); continue; }
    row.effect_value = m[1];
    rows.push(row);
  }
  return {
    registry: true,
    open: rows.filter(r => r.open).map(r => ({ id: r.id_plain, effect: r.effect_value, owner: r.owner, tag: r.tag })),
    discharged: rows.filter(r => !r.open).length,
    problems,
  };
}

const data = {
  repo: relative(dirname(ROOT), ROOT),
  install: installation(),
  requirements: requirements(),
  specs: specs(),
  claimLabels: claimLabels(),
  runs: runs(),
  lanes: lanes(),
  obligations: obligations(),
};
data.auditTriggers = auditTriggers(data.runs);

// prodsim/F-84 (v0.7.4): status.mjs is an engine file the installer
// overwrites, and a consumer with a fact the framework does not model had
// nowhere to surface it but inside this file — lost silently on upgrade.
// Repo-owned extensions live in files the installer never touches:
// wow.config.json `status_extensions` (a list of module paths, default
// ["scripts/status-extras.mjs"] when that file exists), each exporting
// { section, lines } or an async function returning that. A failing
// extension is reported, never swallowed.
const extPaths = Array.isArray(CFG.status_extensions) ? CFG.status_extensions
  : (existsSync(rp('scripts/status-extras.mjs')) ? ['scripts/status-extras.mjs'] : []);
data.extensions = {};
for (const ext of extPaths) {
  const p = rp(ext);
  if (!existsSync(p)) { data.extensions[ext] = { error: 'MISSING — named in wow.config.json status_extensions but not on disk' }; continue; }
  // contract: `export default { section, lines }`, `export default async (ctx) => ({ section, lines })`,
  // or named `export const section = …; export const lines = […]`. Anything else is an ERROR, never an
  // empty section (DEV-R11-10). A module that never settles is a reported timeout, not a hung status
  // (ADV-R11-12); stdout an extension writes is captured so --json stays parseable.
  const realLog = console.log; const swallowed = [];
  console.log = (...a) => { swallowed.push(a.join(' ')); };
  try {
    const timeout = new Promise((_, rej) => setTimeout(() => rej(new Error('extension did not settle within 5s')), 5000).unref());
    const mod = await Promise.race([import(pathToFileURL(p).href), timeout]);
    let val = mod.default;
    if (typeof val === 'function') val = await Promise.race([val({ F, CFG, ROOT, data }), timeout]);
    if (val === undefined && (mod.section !== undefined || mod.lines !== undefined)) val = { section: mod.section, lines: mod.lines };
    if (!val || typeof val !== 'object' || !Array.isArray(val.lines)) {
      throw new Error('no usable export — expected default { section, lines } (or a function returning it), or named `section`/`lines` exports');
    }
    data.extensions[ext] = { section: val.section || ext, lines: val.lines.map(String) };
    if (swallowed.length) data.extensions[ext].note = `extension wrote ${swallowed.length} line(s) to stdout — captured, not rendered`;
  } catch (e) {
    data.extensions[ext] = { error: `FAILED: ${e && e.message ? e.message : e} (reported, not swallowed — prodsim/F-84)` };
  } finally {
    console.log = realLog;
  }
}

if (asJson) {
  console.log(JSON.stringify(data, null, 2));
  process.exit(0);
}

const B = (s) => `\x1b[1m${s}\x1b[0m`;
const dim = (s) => `\x1b[2m${s}\x1b[0m`;
const out = [];
out.push(B(`WoW v2 status — ${data.repo}`));
out.push('');

out.push(B('Installation'));
const i = data.install;
// A6 (audit 2026-09-13): pilots ran v0.6.1 for four releases and every finding
// they filed was against dead code — nothing in their daily loop ever showed
// the installed version, let alone that a newer one existed. This line cannot
// know what upstream has, but it makes the installed version and the check
// command impossible to not see.
out.push(`  engine v${F.version} installed — newer? run install.sh --check from a clone of the package repo`);
// prodsim/F-73 (v0.7.3): every number below is derived from the CURRENT
// CHECKOUT, and a run's state lives on its own branches — the same command on
// two branches gave a resuming agent confident, opposite answers with nothing
// saying which branch either read. The deriver names its subject; when a live
// run owns branches and the checkout is none of them, it says so.
const curBranch = git('rev-parse', '--abbrev-ref', 'HEAD').trim();
out.push(dim(`  derived from checkout: ${curBranch} — figures describe THIS branch only (prodsim/F-73)`));
for (const r of data.runs) {
  if (r.branches && !r.hasReport) {
    const owned = git('branch', '--list', '--format=%(refname:short)').split('\n')
      .filter(b => b.includes(r.id)).map(b => b.trim());
    if (owned.length && !owned.includes(curBranch)) {
      out.push(`  ⚠ run ${r.id} lives on ${owned.join(', ')}; you are on '${curBranch}' — ` +
        `the run's artifacts are NOT in these figures (prodsim/F-73)`);
    }
  }
}
if (i.missing.length === 0) out.push(`  complete — ${i.gates} gates, all with negative tests`);
else out.push(`  INCOMPLETE — missing: ${i.missing.join(', ')}`);
if (i.untested.length) out.push(`  gates with NO negative test (inert-gate risk): ${i.untested.join(', ')}`);
if (!i.wiringTest) out.push(`  NO wiring test — gate logic is proved, gate wiring is not`);
out.push(`  hooks in ${i.hooksDir} ${dim('(' + i.hooksWhy + ')')}: ` +
  Object.entries(i.hookState).map(([k, v]) => `${k}=${v}${v === 'FOREIGN' ? ' (a hook exists and it is not ours — a second installer clobbered the WoW hook; run `scripts/wow/gates.sh hooks --install`, it chains; prodsim/F-77)' : v === 'ABSENT' ? ' (no file — a fresh clone? run `scripts/wow/gates.sh hooks --install`)' : ''}`).join('  '));
if (i.modifiedSinceInstall && i.modifiedSinceInstall.length)
  out.push(`  ⚠ ${i.modifiedSinceInstall.length} package-owned file(s) modified since install (content digest differs): ${i.modifiedSinceInstall.slice(0, 4).join(', ')}${i.modifiedSinceInstall.length > 4 ? ' …' : ''} — the ORCH routes each: a ${F.feedback.log} row (file it upstream) or restore the file; the next install refuses to overwrite it without --force-package (engine/F-154, engine/F-136)`);
// platform/F-96 + prodsim/F-103 (v0.7.5): who classifies ORCH bookkeeping is a
// config choice; the deriver names it so nobody is asked a question by surprise.
out.push(dim(`  orch_classification: ${(CFG.orch_classification || 'verifier')} — ${(CFG.orch_classification || 'verifier') === 'po' ? 'the PO classifies ORCH amendments\' findings and DEV-ORCH per item' : 'a fresh-context verifier classifies ORCH bookkeeping; the PO may overrule by row at the gate (FORMATS §7)'}`));
out.push(dim(`  recovery: max ${i.recovery.max_fix_forward_attempts} fix-forward attempts, then ${i.recovery.then}` +
  (i.recovery.bypass_allowed ? '' : ' — bypass is never allowed')));
out.push('');

out.push(B('Requirements') + dim('  (technical status — Jira holds workflow status)'));
const r = data.requirements;
out.push(`  ${r.total} row(s): ` + Object.entries(r.counts).filter(([, v]) => v)
  .map(([k, v]) => `${k}=${v}`).join('  ') || '  none');
if (r.uncited) out.push(`  ${r.uncited} row(s) needing evidence with NO ev: citation — GATE-3 blocks`);
out.push('');

out.push(B('Specs'));
for (const s of data.specs) {
  out.push(`  ${s.file}  ${s.status}  ${s.signed ? 'signed' : dim('unsigned')}  ${s.acs} AC(s)` +
    (s.nameValid ? '' : '  NAME DOES NOT MATCH SCHEMA'));
}
if (!data.specs.length) out.push(dim('  none'));
const cl = Object.entries(data.claimLabels.counts).filter(([, v]) => v);
out.push(dim(`  claim labels (convention, not gated): ` +
  (cl.length ? cl.map(([k, v]) => `${k}=${v}`).join('  ') : 'none')));
out.push('');

out.push(B('Runs'));
for (const rr of data.runs) {
  out.push(`  ${rr.id}${rr.branches ? dim('  branches: ' + rr.branches) : ''}`);
  out.push(`    position: ${rr.position}`);
  if (rr.reviews !== null) out.push(`    reviews: ${rr.reviews} G2a round(s) recorded in PLAN.md (platform/F-97)`);
  out.push(rr.resume !== null ? `    resume: ${rr.resume}  (clears: ${rr.clears === null ? 'UNRECORDED — write clears: <n> under ## resume' : rr.clears})`
                              : `    resume: NO ## resume section in HANDOFF — a fresh ORCH has nowhere to restart from (FORMATS §8, v0.7.5)`);
  if (rr.handbacks.reports) out.push(`    hand-backs: ${rr.handbacks.withHandback}/${rr.handbacks.reports} agent report(s) open with a ## hand-back carrying all four fields (GATE-15 grades the rest)`);
  if (rr.handbacks.ungraded.length) out.push(`    hand-backs: ${rr.handbacks.ungraded.length} file(s) under orch/ carry no hand-back and are NOT graded as delegate reports: ${rr.handbacks.ungraded.slice(0, 8).join(', ')}${rr.handbacks.ungraded.length > 8 ? ' …' : ''} (an ORCH record needs none; advisor/F-210, prodsim/F-135)`);
  out.push(`    PLAN=${rr.hasPlan ? 'yes' : 'no'}  RUN-REPORT=${rr.hasReport ? 'yes' : 'no'}  ` +
    `reports=${rr.reports}  open constraints=${rr.constraintsOpen}`);
  const idbits = Object.entries(rr.ids).filter(([, v]) => v).map(([k, v]) => `${k}=${v}`);
  if (idbits.length) out.push(`    ${idbits.join('  ')}  (distinct ids MENTIONED in RUN-REPORT + HANDOFF — not a count of records; prodsim/F-115)`);
  if (rr.missingReportSections.length)
    out.push(`    RUN-REPORT is missing section(s): ${rr.missingReportSections.join(', ')}`);
  if (rr.handoffOverLimit)
    out.push(`    HANDOFF is ${rr.handoffLines} lines / ${rr.handoffBytes} bytes, over the ${F.runs_layout.handoff_max_lines}-line / ${F.runs_layout.handoff_max_bytes}-byte limit (advisory; long lines are not a shorter file — prodsim/F-122)`);
  if (rr.handoffProblems.length)
    out.push(`    HANDOFF structure: ${rr.handoffProblems.join('; ')} — missing from HANDOFF: if a rewrite dropped it, restore it from git; if it was never written, write it before the next delegation (advisory; advisor/F-207)`);
}
if (!data.runs.length) out.push(dim('  none'));
out.push('');

out.push(B('Lanes'));
const l = data.lanes;
out.push(`  quick: ${l.quick.length}` + (l.quick.filter(q => q.stale).length
  ? `  STALE STUBS: ${l.quick.filter(q => q.stale).map(q => q.slug).join(', ')}` : '')
  + (l.quick.filter(q => q.empty && q.cited.length).length
  ? `  CITED (retain, not stale — platform/F-80): ${l.quick.filter(q => q.empty && q.cited.length).map(q => `${q.slug} by registry line ${q.cited.join('/')}`).join(', ')}` : '')
  + (l.quick.filter(q => q.unreadable).length
  ? `  UNREADABLE result sections (not graded, not stale — platform/F-62): ${l.quick.filter(q => q.unreadable).map(q => q.slug).join(', ')}` : ''));
out.push(`  debug: ${l.debugOpen.length} open, ${l.debugResolved} resolved`
  + (l.debugBoth.length ? `  PHANTOM: ${l.debugBoth.join(', ')} present at BOTH the open and resolved paths — a rename restored as a deletion; delete the open copy (platform/F-81)` : ''));
if (l.debugOpen.length && l.decisionSurface) {
  out.push(l.decisionPresent
    ? `  decision surface: ${l.decisionSurface} (PO decides from this page, not from the records — prodsim/F-80)`
    : `  NO decision surface: ${l.debugOpen.length} open record(s) and no ${l.decisionSurface} — the ORCH owes the PO a one-page classification request (LANES.md, prodsim/F-80)`);
}
out.push('');

out.push(B('Audit triggers') + dim('  (P4 — any hit schedules an audit before new feature work)'));
for (const [k, v] of Object.entries(data.auditTriggers)) {
  const val = v.value === null ? dim('not derived') : `${v.value} (${v.comparator}${v.threshold})`;
  out.push(`  ${k} ${v.metric}: ${val}${v.hit ? '  HIT' : ''}`);
  if (v.note) out.push(dim(`       ${v.note}`));
}

out.push(B('Obligations') + dim('  (docs/GAPS.md — what this state requires next)'));
const ob = data.obligations;
if (!ob.registry) out.push('  NO REGISTRY — gate-12 refuses new feature work until docs/GAPS.md exists');
else {
  const blockingF = ob.open.filter(o => o.effect === 'blocks-new-feature-work');
  const blockingI = ob.open.filter(o => o.effect === 'blocks-install');
  const advisory  = ob.open.filter(o => o.effect === 'advisory');
  if (blockingF.length) out.push(`  BLOCKING new feature work: ${blockingF.map(o => o.id).join(', ')}`);
  if (blockingI.length) out.push(`  BLOCKING install/upgrade: ${blockingI.map(o => o.id).join(', ')}`);
  out.push(`  advisory open: ${advisory.length}   discharged: ${ob.discharged}`);
  for (const pr of ob.problems) out.push(`  MALFORMED: ${pr}`);
  if (!blockingF.length && !blockingI.length && !ob.problems.length)
    out.push(dim('  nothing blocks the next spec or install'));
}
out.push('');

for (const [ext, x] of Object.entries(data.extensions)) {
  if (x.error) { out.push(B(`Extension ${ext}`) + `  ${x.error}`); out.push(''); continue; }
  out.push(B(x.section) + dim('  (repo-owned extension: ' + ext + ')'));
  for (const ln of x.lines) out.push('  ' + ln);
  out.push('');
}

console.log(out.join('\n'));
