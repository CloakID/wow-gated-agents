#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""WoW v2 mechanical gates. Entry point is gates.sh; this is its engine.

Every pattern, vocabulary, path and schema comes from formats.json — the single
machine home shared with status.mjs. Nothing is inlined here. If you find
yourself adding a literal regex, path or status word to this file, put it in
formats.json instead: two consumers with private copies of a format is exactly
how enforcement and status derivation drift apart.

Each gate returns (ok: bool, messages: list[str]). A gate that cannot fail is a
defect (inert-gate class); scripts/wow/tests/ holds one negative test per gate,
and tests/test-install.sh proves the WIRING is live — a gate nothing calls is
inert however good its logic.
"""
import fnmatch
import hashlib
import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))


def repo_root():
    try:
        out = subprocess.check_output(["git", "rev-parse", "--show-toplevel"],
                                      stderr=subprocess.DEVNULL)
        return out.decode().strip()
    except Exception:
        return os.path.abspath(os.path.join(HERE, "..", ".."))


ROOT = repo_root()
F = json.load(open(os.path.join(HERE, "formats.json")))


def _expand_run_core(node, subs):
    """F-46/F-39 (v0.7.1): {run_core} (and the {task_tail} it carries) is the
    ONE source of the run-id grammar; every pattern that embeds it derives
    from it here, at load — the same keys, expanded identically by gates.py
    and status.mjs, so a widening of the slug cap or the task tail can never
    silently narrow a sibling."""
    if isinstance(node, dict):
        return {k: _expand_run_core(v, subs) for k, v in node.items()}
    if isinstance(node, list):
        return [_expand_run_core(v, subs) for v in node]
    if isinstance(node, str):
        for key, val in subs:
            node = node.replace(key, val)
        return node
    return node


_parts = [("{run_date}", F["ids"]["run_date"]),
          ("{run_slug}", F["ids"]["run_slug"]),
          ("{run_iter}", F["ids"]["run_iter"])]
_core = _expand_run_core(F["ids"]["run_core"], _parts)
F = _expand_run_core(F, _parts + [("{run_core}", _core),
                                  ("{task_tail}", F["ids"]["task_tail"])])
P = F["paths"]

_SLUG_CAP = None


def _slug_cap():
    """Audit A1 (engine round 6): the slug cap is DERIVED by probing ids.run_slug,
    never restated — the diagnosis that hardcoded 'cap 48' would lie the day
    the single source moved. Binary search the longest all-'a' slug admitted."""
    global _SLUG_CAP
    if _SLUG_CAP is None:
        lo, hi = 1, 4096
        while lo < hi:
            mid = (lo + hi + 1) // 2
            if re.fullmatch(F["ids"]["run_slug"], "a" * mid):
                lo = mid
            else:
                hi = mid - 1
        _SLUG_CAP = lo
    return _SLUG_CAP


def _run_anatomy(candidate):
    """Match a run-id-SHAPED string against the anatomy with the slug length
    relaxed — composed from the same ids.run_* parts the strict pattern uses
    (audit A1: zero inline restatements). Returns the slug or None."""
    relaxed = re.sub(r"\{\d+,\d+\}|\{0,\d+\}", "*", F["ids"]["run_slug"])
    m = re.match("^%s-(%s)-%s" % (F["ids"]["run_date"], relaxed, F["ids"]["run_iter"]),
                 candidate)
    return m.group(1) if m else None


def fill(tpl, **kw):
    """Substitute {name} placeholders. Deliberately not str.format: these
    templates are regexes, and {6} in [0-9]{6} is a quantifier, not a field."""
    out = tpl
    for k, v in kw.items():
        out = out.replace("{%s}" % k, v)
    return out


def cfg():
    p = os.path.join(HERE, "wow.config.json")
    if os.path.exists(p):
        try:
            return json.load(open(p))
        except Exception:
            return {}
    return {}


def rp(*parts):
    return os.path.join(ROOT, *parts)


def read(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except Exception:
        return ""


def lines_of(path):
    t = read(path)
    return t.split("\n") if t else []


def git(*args, **kw):
    """rc=True returns the boolean success of the command instead of its
    output — for predicates like merge-base --is-ancestor whose answer IS the
    exit code (output-based calls cannot distinguish 'no' from 'no output')."""
    if kw.get("rc"):
        try:
            subprocess.check_call(["git"] + list(args), cwd=ROOT,
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return True
        except Exception:
            return False
    try:
        return subprocess.check_output(["git"] + list(args), cwd=ROOT,
                                       stderr=subprocess.DEVNULL).decode()
    except Exception:
        return ""


def staged_files(include_deleted=False):
    """Paths in the index. Deletions are excluded by default (a deleted file has
    no citations to preflight) and included where the gate is about the commit
    touching a path at all — GATE-11's freeze is the case that matters."""
    flt = "ACMRD" if include_deleted else "ACMR"
    out = git("diff", "--cached", "--name-only", "--diff-filter=" + flt)
    return [f for f in out.split("\n") if f.strip()]


def tracked_files():
    out = git("ls-files")
    return [f for f in out.split("\n") if f.strip()]


def read_staged(path):
    """File content as it will be committed, not as it sits in the worktree.
    Staging a broken citation and then fixing only the worktree used to let the
    broken content land."""
    out = git("show", ":%s" % path)
    return out


def staged_lines(path):
    t = read_staged(path)
    return t.split("\n") if t else []


def modified_in_run(run_id=None):
    """What did this run modify? Union of, in order of authority:
      - the working tree (staged, unstaged and untracked),
      - the run base branch to HEAD, when FORMATS §1's base branch exists,
      - failing that, the commits whose messages carry this run's lane refs.
    A run with none of these has modified nothing, which is a legitimate answer."""
    # platform/F-94 (v0.7.5): two blind spots in the idiom, inherited by three
    # consumer copies that cited this line as the authority. (1) RENAMES: git's
    # default rename detection prints only the destination, so a file moved
    # OUT of a guarded surface never appears under its old path — --no-renames
    # lists both ends. (2) QUOTING: with core.quotePath=true (default) a
    # non-ASCII path prints as "helm/\303\274-values.yaml", quoted and
    # octal-escaped, and never equals itself — core.quotePath=false prints the
    # bytes. Both flags on every call site; consumers copying this idiom copy
    # both.
    out = set()
    for line in git("-c", "core.quotePath=false", "status", "--porcelain", "--no-renames").split("\n"):
        if len(line) > 3:
            p = line[3:].strip()
            if " -> " in p:
                p = p.split(" -> ")[-1]
            out.add(p.strip('"'))
    if run_id:
        base = fill(F["branch_patterns"]["base_ref"], run_id=run_id)
        if git("rev-parse", "--verify", "--quiet", base).strip():
            for f in git("-c", "core.quotePath=false", "diff", "--no-renames", "--name-only",
                         "%s...HEAD" % base).split("\n"):
                if f.strip():
                    out.add(f.strip())
        # engine/F-144 (v0.7.7): UNION, not either/or — with HEAD on the run
        # base the diff above is empty and the run's own commits were invisible
        # because the ref exists (see _run_commits).
        # ADV-R15b-01 (R15b): attributed by trailer and bounded to the run's
        # execution window; with NO plan anchor this caller keeps every
        # trailer-attributed commit (here seeing more is the strict side — a
        # modified doc's drift BLOCKS), where GATE-2 keeps none.
        for s in _run_commits(run_id, unanchored=True):
            for f in git("-c", "core.quotePath=false", "show", "--no-renames",
                         "--pretty=format:", "--name-only", s).split("\n"):
                if f.strip():
                    out.add(f.strip())
    return out


def _run_window_anchor(run_id):
    """ADV-R15b-01 (v0.7.7 R15b): where this run's EXECUTION starts in git —
    the oldest commit that put a `signed:` line into the run's PLAN (the G2
    signature, the anchor GATE-9's iteration binding uses), else the commit
    that created the PLAN (active or archived path). '' when the PLAN was
    never committed: the run's commits then cannot be told from its P1/P2
    bookkeeping and the message source contributes nothing."""
    if not run_id:
        return ""
    paths = _archive_rewrites(fill(F["plan_schema"]["file"], run_id=run_id))
    for extra in (["-G", F["jira_mapping"]["signoff_line_grep"]], []):
        shas = [x for x in git("log", "--format=%H", "--no-renames", *(extra + ["--"] + paths)).split("\n")
                if x.strip()]
        if shas:
            return shas[-1]
    return ""


def _run_commits(run_id, unanchored=False):
    """engine/F-144 (v0.7.7): the run's OWN commits reachable from HEAD — the
    second source of 'what did this run modify', unioned with the base...HEAD
    diff by both callers (GATE-2 --close, GATE-5). P3 puts ORCH commits on the
    run base itself, so base...HEAD alone is empty exactly when the ORCH did
    its P4 bookkeeping there.

    ADV-R15b-01 (R15b): the first cut of this read EVERY commit whose message
    named the run, which opened the gate it repaired — the P1 commit that
    REGISTERS a requirement row under `[T:<run-id>]` discharged the close
    form's updated-row check, and so did another run's commit that merely
    mentioned this run in its body. A commit is the run's own work when BOTH
    hold: (1) ATTRIBUTION — its message carries this run's lane trailer,
    `[T:<run-id>]` or `[T:<run-id>.T…]`, the run id a whole token
    (branch_patterns.run_commit_grep; `…-r1` is not `…-r10`), read on
    mention-masked text like GATE-1 reads it (a backticked trailer is a
    mention); (2) WINDOW — it is newer than the run's plan anchor
    (_run_window_anchor): what a run commits before its plan is signed is
    registration, not execution. With no anchor (the PLAN was never
    committed) the answer is nothing — unless the caller says seeing MORE is
    its strict side (`unanchored`, GATE-5's blocking half)."""
    if not run_id:
        return []
    anchor = _run_window_anchor(run_id)
    if not anchor and not unanchored:
        return []
    if re.match(F["ids"]["run"], run_id):
        pat = fill(F["branch_patterns"]["run_commit_grep"], run_id=run_id)
    else:
        # not a well-formed run id: the same trailer shape around the literal
        pat = fill(F["branch_patterns"]["run_commit_grep"], run_id=re.escape(run_id))
    out = git("log", "--format=%H", "-E", "--grep", pat, *(["%s..HEAD" % anchor] if anchor else []))
    rx = re.compile(pat)
    return [s for s in (x.strip() for x in out.split("\n")) if s
            and rx.search("\n".join(_mask_inline_code_doc(
                _strip_fenced_blocks(git("show", "-s", "--format=%B", s)))))]


def gate_log_path():
    """prodsim/F-97 (v0.7.5): the rejection log was resolved against ROOT —
    the WORKTREE the gate ran in — so every unit/verifier/int worktree logged
    to its own untracked runs/.gate-log and P5 deleted the log with the
    worktree; an audit that had to count the audited run's gate rejections
    found none from P3 or P4. The log lives in the COMMON git directory
    (shared by every worktree of one repository, survives worktree removal):
    paths.gate_log_common, relative to `git rev-parse --git-common-dir`. The
    per-worktree runs/.gate-log is retired; nothing writes it since v0.7.5."""
    common = git("rev-parse", "--git-common-dir").strip() or ".git"
    common = common if os.path.isabs(common) else rp(common)
    return os.path.join(common, P.get("gate_log_common", "wow/gate-log"))


def log_rejection(gate, messages):
    lp = gate_log_path()
    d = os.path.dirname(lp)
    if not os.path.isdir(d):
        try:
            os.makedirs(d)
        except Exception:
            return
    stamp = time.strftime("%Y-%m-%dT%H:%M:%S")
    # each line records WHERE it came from (worktree path, branch), so one
    # shared log can still be split by unit (F-97 fix 2).
    branch = git("rev-parse", "--abbrev-ref", "HEAD").strip() or "-"
    try:
        with open(lp, "a", encoding="utf-8") as fh:
            for m in messages:
                fh.write("%s\t%s\t%s\t%s\t%s\n" % (stamp, gate, ROOT, branch, m))
    except Exception:
        pass


def excluded(path):
    return any(fnmatch.fnmatch(path, pat) for pat in F.get("citation_scan_exclude", []))


def _untracked_matching(pats):
    out = []
    skip = {".git", "node_modules", ".venv", "__pycache__"}
    for base, dirs, files in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in skip]
        for fn in files:
            rel = os.path.relpath(os.path.join(base, fn), ROOT)
            for p in pats:
                if fnmatch.fnmatch(rel, p):
                    out.append(rel)
    return out


def matching_docs(globs):
    out = [f for f in tracked_files() for g in globs if fnmatch.fnmatch(f, g)]
    out += _untracked_matching(tuple(globs))
    return sorted(set(out))


def gated_docs():
    return matching_docs(F["scan_targets"]["gated_docs"])


def discover_run():
    """The run a sweep is about, when the caller named none: the newest run dir
    matching ids.run. A gate that silently checks nothing because no --run was
    passed is inert, and 'the operator forgot a flag' is not a pass."""
    d = rp(P["runs_dir"])
    if not os.path.isdir(d):
        return None
    runs = [x for x in sorted(os.listdir(d)) if re.match(F["ids"]["run"], x)]
    return runs[-1] if runs else None


# --------------------------------------------------------------------------
# GATE-1 — commit message carries exactly one lane ref, and it resolves
# --------------------------------------------------------------------------
def gate_1(msgfile):
    ct = F["commit_trailers"]
    lines = read(msgfile).split("\n")
    cut = len(lines)
    marker = ct.get("strip_from_marker")
    if marker:
        for i, l in enumerate(lines):
            if re.match(marker, l):
                cut = i
                break
    prefix = ct.get("strip_comment_prefix")
    body = "\n".join(l for l in lines[:cut] if not (prefix and l.startswith(prefix)))
    # F-07 (v0.6.3): a body that MENTIONS a trailer was counted as carrying it,
    # so the most relevant commits — the ones about lane behaviour — were the
    # hardest to write. Same mention-vs-claim rule as GATE-3: backticked spans
    # and fenced/indented blocks do not count. A trailer meant to bind is
    # written bare.
    # platform/F-109 (v0.7.7): this was a PRIVATE copy of the mask (a
    # single-backtick regex and a ```-only fence toggle), so a double-backtick
    # mention and a ~~~-fenced example were both counted as trailers. GATE-1
    # reads through the shared helpers now: fences of either kind are blanked
    # by their own closer, then code spans of any backtick-run length.
    scan = "\n".join(l for l in _mask_inline_code_doc(_strip_fenced_blocks(body))
                     if not l.startswith("    "))

    hits = []
    for name, spec in ct["kinds"].items():
        for m in re.finditer(spec["pattern"], scan):
            hits.append((name, m.group(1)))
    if len(hits) == 0:
        # F-46/F-39 (v0.7.1): "no lane reference" about a lane reference the
        # operator HAD written cost days of misdiagnosis. A trailer-shaped
        # token that resolves to no pattern gets the real cause named.
        shaped = re.findall(r"\[(?:T|Q|D|WOW)[^\]]*\]", scan)
        if shaped:
            hints = []
            for tok in shaped[:3]:
                inner = tok[1:-1].split(":", 1)[-1]
                run_part = inner.split(".")[0]
                slug = _run_anatomy(run_part)
                if tok.startswith("[T:") and slug is not None \
                        and not re.match(F["ids"]["run"], run_part):
                    if len(slug) > _slug_cap():
                        hints.append("%s: run id fails ids.run — slug '%s' is %d chars (cap %d)"
                                     % (tok, slug, len(slug), _slug_cap()))
                    else:
                        hints.append("%s: run id fails ids.run (shape, not length)" % tok)
                elif tok.startswith("[T:") and "." in inner \
                        and not re.match(F["ids"]["task"], inner):
                    hints.append("%s: task tail must be .T<nn> or .T<nn><letter> (ids.task)" % tok)
                else:
                    hints.append("%s matches no trailer kind" % tok)
            # prodsim/F-79: state the total before the sample
            more = " (+%d more token(s) not shown)" % (len(shaped) - 3) if len(shaped) > 3 else ""
            return False, ["%d trailer-shaped token(s) present but resolving to NO pattern — "
                           "this is not a missing lane ref (F-46/F-39): %s%s"
                           % (len(shaped), "; ".join(hints), more)]
        return False, ["no lane reference. Expected exactly one of "
                       "[T:<task-id>] [Q:runs/quick/<dir>] [D:<debug-slug>] [WOW:publish] (or [WOW:migrate] mid-migration)"]
    if len(hits) > 1:
        return False, ["%d lane references, expected exactly one: %s"
                       % (len(hits), ", ".join(h[1] for h in hits))]
    name, value = hits[0]
    how = ct["kinds"][name]["resolves"]

    if how == "none":
        return True, []
    if how == "mid_migration":
        # [WOW:migrate] is legal only in the migration window: legacy tree
        # present AND the freeze not yet flipped (review PR-4).
        legacy_dir = F["legacy_freeze"]["paths"][0].split("/")[0]
        if not os.path.isdir(rp(legacy_dir)):
            return False, ["[WOW:migrate] outside a migration: no %s/ here — use a task, quick "
                           "or debug lane ref" % legacy_dir]
        if cfg().get(F["legacy_freeze"]["config_key"]):
            return False, ["[WOW:migrate] after the freeze flipped — migration is over; use a "
                           "task, quick or debug lane ref"]
        return True, []
    if how == "dir_exists":
        return (True, []) if os.path.isdir(rp(value)) else \
            (False, ["lane ref [Q:%s] names a directory that does not exist" % value])
    if how == "run_dir_exists":
        # F-08/F-10 (v0.6.3): the bare form [T:<run-id>] carries a run's
        # PHASE-level artifacts (P1 spec + HANDOFF, P4 reconciled spec /
        # divergence / RUN-REPORT) — the run directory may exist before its
        # plan, so the artifact a PO signs is in git at the moment of signing.
        d = os.path.join(rp(P["runs_dir"]), value)
        d_arch = os.path.join(rp(F["runs_layout"]["archive_dir"]), value)
        if not os.path.isdir(d) and not os.path.isdir(d_arch):
            # DEV-R11-06: an ARCHIVED run's phase artifacts (an ADR tweak after
            # P5 step 3) commit under the bare form too — and the old remedy
            # ("create runs/<id>/") manufactured a phantom dir GATE-7 refuses.
            return (False, ["lane ref [T:%s] (bare run form) names a run directory that does "
                            "not exist under runs/ or runs/archive/ — a run directory is created "
                            "at P1 (`/wow-spec`); do not create one by hand for a run that "
                            "never existed" % value])
        # ADV-R11-02: a MERGE commit's staged set is the merged product — not
        # authored work — and every ORCH merge in P3 (unit into int; the named
        # merges LANES lists) and P5 step 0 (main in) commits under the
        # bare form. The scope rule is for authored commits.
        git_dir = git("rev-parse", "--git-dir").strip() or ".git"
        merge_head = os.path.join(git_dir if os.path.isabs(git_dir) else rp(git_dir), "MERGE_HEAD")
        if os.path.exists(merge_head):
            return (True, [])
        # platform/F-72 (v0.7.4): the bare form is for PHASE artifacts, and
        # the gate never looked at what was actually being committed — a
        # phase trailer rode five task-output files and the lane answer in
        # `git log` became self-reported metadata with a syntax check on top.
        # The staged set is right there; phase artifacts live in known places.
        scope = [fill(g, run_id=value)
                 for g in ct["kinds"]["run"].get("staged_scope", [])]
        scope += [fill(str(x), run_id=value)
                  for x in (cfg().get("run_staged_scope_extra") or [])]   # DEV-R11-19
        if scope:
            staged = [f for f in git("diff", "--cached", "--name-only").split("\n")
                      if f.strip()]
            out_of_scope = [f for f in staged
                            if not any(fnmatch.fnmatch(f, g)
                                       or fnmatch.fnmatch(f, g.rstrip("*").rstrip("/") + "/*")
                                       for g in scope)]
            if out_of_scope:
                return (False, ["bare [T:%s] is a PHASE-artifact trailer and %d staged file(s) "
                                "are outside every phase-artifact home: %s%s — task output "
                                "commits under its task id [T:%s.T<nn>] (the plan declares its "
                                "ownership); phase homes are commit_trailers.kinds.run."
                                "staged_scope, extendable via wow.config.json "
                                "run_staged_scope_extra (platform/F-72)"
                                % (value, len(out_of_scope), ", ".join(out_of_scope[:4]),
                                   " …" if len(out_of_scope) > 4 else "", value)])
        return (True, [])
    if how == "debug_file_exists":
        rl = F["runs_layout"]
        for tpl in (rl["debug"], rl["debug_resolved"]):
            if os.path.isfile(rp(fill(tpl, slug=value))):
                return True, []
        return False, ["lane ref [D:%s] has no file at %s"
                       % (value, fill(rl["debug"], slug=value))]
    if how == "task_in_plan":
        run_id = value.split(".")[0]
        rel = fill(F["plan_schema"]["file"], run_id=run_id)
        plan_path = rp(rel)
        if not os.path.isfile(plan_path):
            return False, ["lane ref [T:%s] names run %s, which has no %s"
                           % (value, run_id, rel)]
        plan = _parse_plan(plan_path)
        ids = [t["id"] for u in plan["units"] for t in u["tasks"]]
        if value in ids:
            return True, []
        return False, ["lane ref [T:%s] is not a task row in %s (rows there: %s). A task id "
                       "mentioned in prose or a comment is not a task."
                       % (value, rel, ", ".join(ids[:5]) or "none")]
    return False, ["unknown resolver %s" % how]


# --------------------------------------------------------------------------
# GATE-5 — file:line citations pass preflight, against the content that lands
# --------------------------------------------------------------------------
def _citations(lines):
    pat = F["evidence"]["file_line_citation"]
    return [(m.group(1), int(m.group(2)), i + 1)
            for i, line in enumerate(lines)
            for m in re.finditer(pat, line)]


def _archive_rewrites(target):
    """platform/F-77/F-80 + ADV-R11-01/-08 (v0.7.4): the engine MODELS two moves
    — a run archived to runs/archive/<id>/ at P5 step 3 and a debug record
    resolved into runs/debug/resolved/ — so a citation to the pre-move path is
    a citation to a file that moved, not to one that died. Every resolver that
    asks 'does this target exist' asks the same question the same way; gate-5
    and gate-7 once gave one sweep two verdicts about one row."""
    rl = F["runs_layout"]
    out = [target]
    runs_prefix = P["runs_dir"].rstrip("/") + "/"
    if target.startswith(runs_prefix):
        rest = target[len(runs_prefix):]
        out.append(os.path.join(rl["archive_dir"], rest))
    dbg = rl["debug_dir"].rstrip("/") + "/"
    res = rl["debug_resolved_dir"].rstrip("/") + "/"
    if target.startswith(dbg) and not target.startswith(res):
        out.append(res + target[len(dbg):])
    return out


def _resolve_target(target, staged=False):
    """The first existing candidate among the target and its modeled rewrites,
    or None."""
    for cand in _archive_rewrites(target):
        if staged and read_staged(cand):
            return cand
        full = rp(cand) if not os.path.isabs(cand) else cand
        if os.path.exists(full):
            return cand
    return None


def _target_length(target, staged):
    """Line count of a citation target, read from the index when the citing file
    is being committed, so preflight judges the same snapshot git will store."""
    target = _resolve_target(target, staged) or target
    if staged:
        t = read_staged(target)
        if t:
            return len(t.split("\n"))
    full = rp(target) if not os.path.isabs(target) else target
    if not os.path.exists(full):
        return None
    return len(lines_of(full))


def _target_exists(target, staged):
    return _resolve_target(target, staged) is not None


def _dangling_commit_citations(p, lines):
    """prodsim/F-68 / OBL-PKG-23 (v0.7.3): ev:commit is the one citation kind
    whose truth one command settles — git cat-file -e <sha>^{commit} — and
    four well-formed false ones shipped in a single pilot run (the habit: the
    citation is drafted before the commit it names exists, and the
    placeholder is never revisited). BLOCKING for the run tree and staged
    run files; ADVISORY for durable docs, where a dangling sha is legitimate
    history (platform/F-63's own branch GC, shallow clones, squash-merge publish
    policies, a history rewrite). Ambiguous short shas fail resolution and
    the message says which failure it was."""
    out = []
    doc = "\n".join(lines)
    # order matters (platform/F-75): fences are stripped BEFORE the span mask,
    # or the `*` span regex eats two of a fence line's three backticks and the
    # fence stops being recognizable as one.
    masked = "\n".join(_mask_inline_code_doc(_strip_fenced_blocks(doc)))
    # ADV-R9-03 (v0.7.3 R9, hardened R9b/ADV-R10-07): fenced (``` and ~~~) and
    # indented code blocks are MENTIONS here as everywhere — the F-43 paste
    # rule tells operators to quote gate output verbatim, and this gate's own
    # refusal message contains a literal ev:commit{...}, so a resolver without
    # fence tracking blocked the commit that quoted it (the runs/.gate-log
    # exclusion was this same defect, patched one file wide). Known residual
    # (ADV-R10-07b, structural to toggle-tracking): one UNCLOSED fence marks
    # the rest of the file as mention, so a dangling sha below it is not
    # resolved — the falsifier is the verifier's re-run, not this arm.
    claimable = _blank_indented_code(masked)
    for i, line in enumerate(claimable.split("\n"), 1):
        for m in re.finditer(r"ev:commit\{([0-9a-f]{7,40})\}", line):
            sha = m.group(1)
            if not git("cat-file", "-e", sha + "^{commit}", rc=True):
                out.append((i, sha))
    return out


def _anchor_slug(heading):
    """GitHub-style heading anchor: lowercase, punctuation dropped, spaces → -."""
    h = re.sub(r"[`*_]", "", heading.strip()).lower()
    h = re.sub(r"[^\w\s-]", "", h)
    return re.sub(r"\s", "-", h.strip())


def _moved_advisories(moved):
    """prodsim/F-120 (v0.7.7): P5 step 3 promises that an un-repointed
    citation into an archived run is 'advisory drift' — and the engine printed
    nothing: the resolver returned the candidate it used and every caller
    discarded WHICH one, so 259 registry citations passed three publishes
    with no signal. One advisory line per document (count before sample),
    never blocking, never counted into AT-4 (ADV-R12-05: AT-4 is line refs),
    plus ONE aggregate line carrying `subject:` so `sweep --summary` shows it."""
    by_doc = {}
    for doc, at, cited, resolved in moved:
        by_doc.setdefault(doc, []).append((at, cited, resolved))
    out = []
    for doc in sorted(by_doc):
        hits = by_doc[doc]
        at, cited, resolved = hits[0]
        out.append("advisory (not blocking): %s holds %d citation(s) that resolve only at their "
                   "archive/resolved rewrite (first: line %d ev:file{%s} → %s) — re-point them at "
                   "P5 step 3; the cited path no longer exists (prodsim/F-120)"
                   % (doc, len(hits), at, cited, resolved))
    if by_doc:
        out.append("subject: %d citation(s) in %d document(s) resolve only at the archive/resolved "
                   "rewrite — advisory drift, re-point at P5 step 3 (prodsim/F-120)"
                   % (len(moved), len(by_doc)))
    return out


def _preflight(paths, staged, line_only=False, moved=None):
    msgs = []
    bare = re.compile(r"ev:file\{([^}:#]+?)(?:#([^}]+))?\}")
    for p in paths:
        if excluded(p):
            continue
        lines = staged_lines(p) if staged else (
            lines_of(rp(p)) if os.path.isfile(rp(p)) else [])
        if not lines:
            continue
        for target, lineno, at in _citations(lines):
            if not _target_exists(target, staged):
                msgs.append("%s:%d cites %s:%d — GONE (no such file)" % (p, at, target, lineno))
                continue
            n = _target_length(target, staged)
            if n is None:
                continue
            if lineno < 1 or lineno > n:
                msgs.append("%s:%d cites %s:%d — DRIFTED (file has %d lines)"
                            % (p, at, target, lineno, n))
        # prodsim/F-112 (v0.7.5): the preflight read only ev:file{path:line};
        # a bare ev:file{path} or ev:file{path#anchor} in a DURABLE document
        # was read by no gate, so P5's archive move left registry citations
        # dangling for weeks. Bare and anchored forms resolve through the same
        # archive-rewrite resolver (a moved target is not a dead one); an
        # anchored form also needs the heading to exist in the target. Mentions
        # (backticked) and placeholders (<…>) are skipped.
        if line_only or not p.endswith(".md"):
            continue   # the citation discipline is a markdown one; source files quote templates
        # DEV-R12-02 (R12b): the bare/anchored arm is F-112's case — a DURABLE
        # document citing into a run. A run's own documents (a new plan whose
        # Non-vacuity cells cite evidence the run will produce) are promises,
        # not dangling citations; GATE-13 and the verifier's re-run judge them.
        if p.replace(os.sep, "/").startswith(P["runs_dir"].rstrip("/") + "/"):
            continue
        masked = _mask_inline_code_doc(_strip_fenced_blocks("\n".join(lines)))
        for at, line in enumerate(masked, 1):
            for m in bare.finditer(line):
                target, anchor = m.group(1).strip(), (m.group(2) or "").strip()
                if not target or any(ch in target for ch in "<>…%$*()|") or target == "path":
                    continue
                resolved = _resolve_target(target, staged)
                if resolved is not None and resolved != target and moved is not None:
                    moved.append((p, at, target, resolved))   # prodsim/F-120
                if resolved is None:
                    msgs.append("%s:%d cites ev:file{%s} — GONE at its cited path and at the "
                                "archive rewrite (runs/<id>/x → runs/archive/<id>/x); a durable "
                                "document's citation into an archived run is re-pointed at P5, "
                                "not left to dangle (prodsim/F-112)"
                                % (p, at, m.group(1) + ("#" + anchor if anchor else "")))
                    continue
                if anchor:
                    ttxt = read_staged(resolved) if staged else ""
                    if not ttxt:
                        full = rp(resolved)
                        ttxt = read(full) if os.path.isfile(full) else ""
                    heads = [_anchor_slug(h) for h in re.findall(r"^#{1,6}\s+(.+)$", ttxt or "", re.M)]
                    want = _anchor_slug(anchor)
                    # ADV-R12-05 / DEV-R12-19 (R12b): FORMATS §3 promises CONTENT
                    # anchors — a heading slug (a fragment is enough; the
                    # hyphen-collapsed form too, so `--` from an em dash and
                    # `-` both resolve) OR the anchor text as a bare token or a
                    # table-row first cell anywhere in the target.
                    squash = lambda x: re.sub(r"-+", "-", x)
                    in_heads = any(want in h or squash(want) in squash(h) for h in heads)
                    in_body = re.search(r"(?<![\w-])" + re.escape(anchor) + r"(?![\w-])", ttxt or "") is not None
                    if want and not in_heads and not in_body:
                        msgs.append("%s:%d cites ev:file{%s#%s} — the target exists (%s) but no heading "
                                    "slugs to '%s' and the text '%s' appears nowhere in it; headings "
                                    "there: %s (prodsim/F-112)"
                                    % (p, at, m.group(1), anchor, resolved, want, anchor,
                                       ", ".join(heads[:6]) + (" …" if len(heads) > 6 else "") or "none"))
    return msgs


def gate_5(paths=None, staged=False, sweep=False, run_id=None):
    """Pre-commit: staged files, blocking. Sweep: docs modified by this run are
    blocking; drift in unmodified docs is advisory and feeds AT-4 (GATES-SPEC)."""
    if staged:
        sf = staged_files()
        msgs = _preflight(sf, True)
        for p in sf:
            if excluded(p) or not p.startswith(P["runs_dir"].rstrip("/") + "/"):
                continue
            for lineno, sha in _dangling_commit_citations(p, staged_lines(p)):
                msgs.append("%s:%d cites ev:commit{%s} which does NOT resolve in this "
                            "repository — commit first, then cite (the citation was written "
                            "before the commit it names existed; prodsim/F-68, OBL-PKG-23)"
                            % (p, lineno, sha))
        return (len(msgs) == 0), msgs + _subject_note("GATE-5", len([p for p in sf
                                                                     if not excluded(p)]))
    named_msgs, named_notes = [], []
    moved = []
    if paths:
        # prodsim/F-133 + prodsim/F-142 + engine/F-125 (v0.7.7): `gate-5
        # --paths <archived|missing>` printed `GATE-5 PASS` and no other line.
        # A named path that is missing is refused, an excluded one is named,
        # and the subject is stated. (--staged never comes here: a staged
        # deletion is legitimate and is the index's business.)
        named = list(paths)
        paths, named_notes, named_msgs = _named_paths("gate-5", named, _excluded_by)
        if not sweep or not paths:
            m = named_msgs + _preflight(paths, False, moved=moved)
            return (len(m) == 0), m + named_notes + _moved_advisories(moved) + _subject_note("GATE-5", len(paths))
    if not sweep:
        m = _preflight(gated_docs(), False, moved=moved)
        return (len(m) == 0), m + _moved_advisories(moved)

    docs = paths or gated_docs()
    changed = modified_in_run(run_id)
    hot = [p for p in docs if p in changed]
    cold = [p for p in docs if p not in changed]
    blocking = _preflight(hot, False, moved=moved)
    advisory = _preflight(cold, False, moved=moved)
    # ADV-R12-05 (R12b): AT-4 is "stale file:LINE refs" — the bare/anchored
    # arm's findings are advisory here but never counted into the trigger.
    at4 = len(_preflight(cold, False, line_only=True))
    blocking = named_msgs + list(blocking)
    msgs = list(blocking)
    for a in advisory:
        msgs.append("advisory (unmodified doc, not blocking — feeds AT-4): %s" % a)
    msgs.extend(named_notes)
    msgs.append("AT-4 count this sweep: %d stale file:line ref(s) in unmodified docs "
                "(threshold %s%d)" % (at4,
                                      F["audit_triggers"]["AT-4"]["comparator"],
                                      F["audit_triggers"]["AT-4"]["threshold"]))
    return (len(blocking) == 0), msgs + _moved_advisories(moved)


# --------------------------------------------------------------------------
# GATE-11 — legacy-framework freeze (inert unless migrated_from_gsd)
# --------------------------------------------------------------------------
def _cfg_at(ref):
    """Parse wow.config.json as a git revision sees it (':path' = index,
    'HEAD:path' = last commit). Empty dict when the file is genuinely absent
    from that revision; the sentinel {'$read_failed': True} when git could
    not answer at all.

    prodsim/F-82 (v0.7.4): the old path arithmetic — relpath(HERE, ROOT) —
    compared a module path against git's PHYSICAL toplevel, and on a
    symlinked checkout (macOS /tmp, some CI layouts) the relpath escaped the
    repo, git show failed, and the silent {} emptied the exclude list: the
    freeze failed closed with a hint telling the operator to commit a file
    that was already committed. The config path is now taken from
    install.config_file — the literal repo-relative path, no arithmetic —
    and a FAILED read is distinguished from an absent file (F-12's rule:
    a failed invocation must never report as a passing check)."""
    rel = F["install"]["config_file"]
    if not git("cat-file", "-e", "%s:%s" % (ref, rel), rc=True):
        # no such blob at that revision (or unborn HEAD) — genuinely absent
        return {}
    blob = git("show", "%s:%s" % (ref, rel))
    try:
        return json.loads(blob) if blob.strip() else {"$read_failed": True}
    except Exception:
        return {"$read_failed": True}


def gate_11(paths):
    """ADV-R9-09 (v0.7.3 R9) + ADV-R10-02 (R9b): gate-11 read the WORKTREE
    config at pre-commit, so an uncommitted `legacy_freeze_exclude` edit
    disarmed the freeze for one commit and was reverted after — and the R9
    index read was defeated by commit-then-amend in two plain commands, zero
    committed trace either way. The carve-out therefore honors only the
    COMMITTED config (HEAD): an exclusion disarms nothing until it has landed
    as its own reviewable commit, which raises the bypass bar to overt
    history rewriting, past what any hook can police. The freeze FLAG is
    sticky the other way (fail-safe is freezing more): true in HEAD, index or
    worktree arms the gate."""
    lf = F["legacy_freeze"]
    head_cfg = _cfg_at("HEAD")
    live_cfg = _cfg_at("") or cfg()   # index copy, else worktree (fresh repo)
    # prodsim/F-82: a freeze that silently loses its carve-out list is the
    # F-12 class — a failed read must be loud, never an empty-and-frozen set.
    armed = (head_cfg.get(lf["config_key"]) is True
             or live_cfg.get(lf["config_key"]) is True
             or cfg().get(lf["config_key"]) is True)
    # prodsim/F-82 + ADV-R11-07: a freeze that silently loses its carve-out
    # list is the F-12 class — but a read failure only MATTERS when the
    # freeze is armed by some readable copy, and a readable staged copy is
    # the repair commit for a corrupt HEAD (refusing that made the fix
    # un-committable without --no-verify, which is never allowed).
    if live_cfg.get("$read_failed"):
        return False, ["wow.config.json in the index could not be READ or parsed — gate-11 "
                       "refuses to guess whether the freeze or its exclude list applies "
                       "(a failed invocation is not a passing check, F-12; prodsim/F-82)"]
    if not armed:
        return True, ["inert: wow.config.json %s is not true" % lf["config_key"]]
    if head_cfg.get("$read_failed"):
        return False, ["wow.config.json at HEAD could not be READ or parsed while the freeze is "
                       "armed — its committed exclude list is unknowable, so nothing frozen "
                       "may land until a readable config is committed (a failed invocation is "
                       "not a passing check, F-12; prodsim/F-82)"]
    # prodsim/F-60 (v0.7.3): a brownfield legacy tree can hold LIVE runtime
    # paths; the committed wow.config.json fnmatch list carves them out of
    # the freeze. Everything else stays frozen in every direction.
    excludes = head_cfg.get("legacy_freeze_exclude") or []
    pending = [e for e in (live_cfg.get("legacy_freeze_exclude") or [])
               if e not in excludes]
    bad = []
    for p in paths or []:
        if any(fnmatch.fnmatch(p, e) for e in excludes):
            continue
        for frozen in lf["paths"]:
            if p == frozen or p.startswith(frozen.rstrip("/") + "/"):
                bad.append(p)
    if bad:
        frozen = ", ".join(x.rstrip("/") + "/" for x in lf["paths"])
        hint = ""
        if pending and any(fnmatch.fnmatch(p, e) for p in bad for e in pending):
            hint = (" — a matching legacy_freeze_exclude exists in the staged/worktree "
                    "config but NOT in HEAD: commit the exclusion first, as its own "
                    "reviewable commit (ADV-R10-02)")
        return False, ["commit touches frozen %s (%d file(s)): %s — it is history, in every "
                       "direction including deletion%s"
                       % (frozen, len(bad), ", ".join(sorted(set(bad))[:5]), hint)]
    # ADV-R9-09: an active carve-out is stated on the PASS — a silent exclude
    # list is exactly the deniable knob the finding demonstrated.
    if excludes:
        return True, ["active legacy_freeze_exclude (from the COMMITTED config): %s"
                      % ", ".join(excludes)]
    return True, []


# --------------------------------------------------------------------------
# GATE-3 — completion statuses and done-words carry well-formed evidence
# --------------------------------------------------------------------------
def _evidence_problems(line):
    """Every ev: on the line must match its own type pattern. `any` alone let
    ev:cmd{i ran it and it was fine} satisfy the evidence rule.

    frisbii braces finding (v0.6.2): the body admits one level of balanced
    braces. An ev: opener the kind regex cannot parse (deeper nesting, or an
    unterminated body) is reported as THE FORMAT being unable to express it —
    a diagnostic that misnames the cause sends the writer to fix the wrong
    thing, and in pilot #1 it did."""
    ev = F["evidence"]
    if not ev.get("validate_shape"):
        return []
    bad = []
    spans = []
    for m in re.finditer(ev["kind"], line):
        spans.append(m.span())
        kind = m.group(1)
        whole = m.group(0)
        pat = ev["types"].get(kind)
        if pat and not re.search(pat, whole):
            bad.append(whole)
    for pm in re.finditer(ev["opener"], line):
        # F-27 (v0.6.3): the opener is generic, so an INVENTED kind is caught
        # here too — previously ev:po-attest{...} was not a malformed citation
        # but no citation at all, and the scan simply did not see it.
        if not any(s <= pm.start() < e for s, e in spans):
            bad.append(line[pm.start():pm.start() + 60])
    return bad


def _has_evidence(line):
    return re.search(F["evidence"]["any"], line) is not None and not _evidence_problems(line)


def _has_reference(line, skip_first_cell=False):
    """A blocker/park/successor reference, or evidence. The row's own subject id
    does not count as a reference to anything — a PARKED row whose only id is the
    REQ it is about carries no park record, so the first cell is dropped."""
    scope = line
    if skip_first_cell and line.count("|") >= 2:
        parts = line.strip().strip("|").split("|")
        scope = "|".join(parts[1:])
    if _has_evidence(scope):
        return True
    for key in F["status_vocab"]["reference_id_patterns"]:
        pat = F["ids"][key].strip("^$")
        if re.search(pat, scope):
            return True
    return False


# platform/F-109 (v0.7.7): ONE code-span pattern for both engines — a run of N
# backticks closes on the next run of exactly N (CommonMark), so ``a ` b`` is
# one span and an unpaired run masks nothing.
_CODE_SPAN = re.compile(F["mention_mask"]["code_span"])


def _mask_inline_code(line):
    """PF-a (pilot #2, v0.6.0): a citation inside backticks is a MENTION, not a
    claim. GATE-3 neither flags a backticked template as malformed nor accepts
    a backticked citation as satisfying evidence — fail-safe in both
    directions. Only the evidence/reference scans use the masked line; cell and
    status parsing still see the original (backticks there are decoration,
    handled by cell_decoration)."""
    return _CODE_SPAN.sub("", line)


def _mask_inline_code_doc(text):
    """F-05 (pilot #2, v0.6.1): the per-line mask leaked on a code span that
    wraps a line break, which CommonMark permits — the closer paired forward
    with the next opener and every subsequent span shifted by one. Mask across
    the whole document instead, replacing each span with its own newlines so
    line numbering is preserved. A candidate containing a blank line is left
    alone (CommonMark: a code span cannot contain one), which also keeps a
    stray unpaired backtick from masking half the file."""
    def repl(m):
        if re.search(r"\n\s*\n", m.group(0)):
            return m.group(0)
        # prodsim/F-72 (v0.7.3): document-wide pairing crossed TABLE ROW
        # boundaries — one stray tick in a cell paired with the next row's
        # opener and blanked the intervening row's citations, so GATE-3
        # reported real evidence as missing (a false negative wearing a false
        # positive's clothes). CommonMark itself would refuse a code span
        # containing a table row separator; a candidate whose interior crosses
        # onto a line beginning a table row is left alone. Boundary is
        # ^\s*\| — the F-05 blockquote-wrapped-span case ('> span ... > more')
        # must keep masking, and its lines do not begin with a pipe. A table
        # quoted inside a blockquote remains crossable; accepted residual.
        # ADV-R9-08 (v0.7.3 R9): begins-with-a-pipe alone also matched a
        # WRAPPED SHELL PIPELINE inside a legitimate span — the span was left
        # unmasked and its citation template scanned as a claim (a mention
        # became a claim, PF-a inverted). The crossing line must look like a
        # table ROW: a second unescaped pipe after the first.
        if re.search(r"\n\s*\|[^\n]*(?<!\\)\|", m.group(0)):
            return m.group(0)
        return "\n" * m.group(0).count("\n")
    # platform/F-75 (v0.7.4): `+` here where the per-line mask uses `*` was a
    # one-character regression from F-05's own rewrite — an EMPTY code span
    # (two adjacent backticks) did not match, the scanner resumed one backtick
    # later, and every span in the rest of the document paired one position
    # out: mentions exposed, claims masked, and GATE-3 naming a correct line.
    # The two functions are two implementations of ONE rule; the suite now
    # asserts their patterns agree.
    # platform/F-109 (v0.7.7): the pattern itself lived here twice (and three
    # more times in GATE-1 and status.mjs) and read a DOUBLE backtick as an
    # empty span — the content of a ``…`` span stayed live text. One pattern,
    # one home (formats.json mention_mask.code_span), pairing runs by length.
    return _CODE_SPAN.sub(repl, text).split("\n")


def _is_separator(line):
    return re.match(r"^\s*\|[\s:|-]+\|\s*$", line) is not None


def _cells(line):
    r"""F-18 (v0.6.4): an escaped pipe `\|` is cell CONTENT anywhere — a field
    that carries a shell command must not be delimited by a character shells
    use. This retires FORMATS §12's old 'escape only in the trailing ev cell'
    caveat: earlier-cell escapes no longer shift columns, because the split
    honors them."""
    parts = re.split(r"(?<!\\)\|", line.strip().strip("|"))
    return [c.strip().replace("\\|", "|") for c in parts]


_FENCE_OPEN = re.compile(r"^\s{0,3}(`{3,}|~{3,})")


def _strip_fenced_blocks(t):
    """ADV-R10-03 (v0.7.3 R9b): blank the CONTENT of fenced code blocks —
    both ``` and ~~~ spellings (CommonMark), the opener token closing only
    its own kind — while keeping every other line intact. For locating
    sections and rows on text where a fenced '# comment' must not read as a
    heading. Fence state is per-document; callers aggregating files strip
    each file separately (ADV-R10-04: one unclosed fence in RUN-REPORT used
    to mark every subsequent verify report as fenced)."""
    out, fence = [], None
    for ln in t.split("\n"):
        m = _FENCE_OPEN.match(ln)
        if fence is None:
            if m:
                fence = m.group(1)[0]
                out.append("")
                continue
            out.append(ln)
        else:
            if m and m.group(1)[0] == fence:
                fence = None
            out.append("")
    return "\n".join(out)


def _blank_indented_code(t):
    """ADV-R10-01: a 4-space/tab INDENTED code block is a mention channel too
    (CommonMark) — the forged 'record format, for reference' re-ran through it
    the day the ``` channel closed. Faithful enough to CommonMark to stay
    safe in both directions: a block starts at an indented line after a blank
    line (so a 2-space CV continuation line, or a lazy 4-space continuation
    directly under its CV line, is NOT code) and runs while lines stay
    indented or blank."""
    out, prev_blank, in_block = [], True, False
    for ln in t.split("\n"):
        indented = re.match(r"^(?: {4}|\t)", ln) is not None
        blank = not ln.strip()
        if in_block:
            if blank:
                out.append(ln)
                prev_blank = True
                continue
            if indented:
                out.append("")
                prev_blank = False
                continue
            in_block = False
        if indented and prev_blank and not blank:
            in_block = True
            out.append("")
            prev_blank = False
            continue
        out.append(ln)
        prev_blank = blank
    return "\n".join(out)


def _claim_text(t):
    """ADV-R9-01/R10-01: the text a gate may SATISFY itself on — fenced blocks
    (``` and ~~~), indented code blocks and inline code are mentions, blanked
    with line structure preserved. Discovery scans stay on the raw text
    (fail-safe there is seeing more; here it is seeing less)."""
    return "\n".join(_mask_inline_code(ln)
                     for ln in _blank_indented_code(_strip_fenced_blocks(t)).split("\n"))


def _cv_tail():
    """engine/F-120 + prodsim/F-115/F-118 (v0.7.7): the part of a cannot-validate
    id AFTER `CV-<run-id>-` — `[<segment>-]<nn>` — DERIVED from
    ids.cannot_validate, never restated (the escrow's shorthand resolver used
    to spell the segment alternation inline, so a new allocator segment or a
    wider tail would have been a silent narrowing there). Fails loudly when
    the key stops having the shape the derivation assumes."""
    key = F["ids"]["cannot_validate"]
    head = "^CV-%s-" % F["ids"]["run_core"]
    if not (key.startswith(head) and key.endswith("$")):
        raise SystemExit("formats.json ids.cannot_validate no longer reads ^CV-{run_core}-<tail>$ "
                         "— gates.py _cv_tail derives the escrow's run binding from that shape "
                         "(engine/F-120)")
    return key[len(head):-1]


def _id_cell(cell):
    """prodsim/F-116 (v0.7.7): the id a table's first cell names, with a list
    marker (`- `, `* `, `1. `) and bold/italic/code decoration removed."""
    es = F["escrow"]
    return re.sub(es["id_cell_marker"], "", cell.strip()).strip(es["id_cell_decoration"])


def _is_verify_report(name):
    """prodsim/F-115 (v0.7.7): one predicate for 'this file is a verify report'
    — `-verify.md`, `-verify-<n>.md`, `-reverify.md` (escrow.verify_report_name)."""
    return re.search(F["escrow"]["verify_report_name"], os.path.basename(name)) is not None


def _names_id(id_, text):
    """ADV-R15a-05 (R15b): does `text` name `id_` as a WHOLE token
    (escrow.id_token)? The escrow bound a registry row to its subject by raw
    substring — `…-r1` was satisfied by a row about `…-r10`, `.T02` by `.T02b`."""
    return re.search(fill(F["escrow"]["id_token"], id=re.escape(id_)), text) is not None


def _foreign_cv_records(text, this_run):
    """ADV-R15a-01 (R15b): the cannot-validate ids of OTHER runs that `text` — a
    report of `this_run` — RECORDS rather than quotes: [(id, how)]. prodsim/F-118
    exempted every foreign-run id as a mention, so a record written under a
    mistyped run id (`-r2` for `-r1`) was judged 'at its own run's P5', which
    never happens. A foreign id is a record HERE when it opens a FORMATS §5
    block — the id heading a line that is followed by an indented field line
    (escrow.cv_foreign_record) — or is listed on a hand-back `ids:` line
    (escrow.cv_record_field: `ids:` is what this report allocates). Read on
    CLAIM text: a fenced or backticked block is a quotation, as is the id in a
    sentence, on a one-line bullet or in a table row."""
    es = F["escrow"]
    own = re.compile("CV-%s-(?:%s)" % (re.escape(this_run), _cv_tail()))
    claim = _claim_text(text)
    out, seen = [], set()
    for m in re.finditer(F["ids"]["cannot_validate"].strip("^$"), claim):
        cv = m.group(0)
        if cv in seen or own.fullmatch(cv):
            continue
        seen.add(cv)
        esc = re.escape(cv)
        if re.search(fill(es["cv_foreign_record"], id=esc), claim, re.M):
            out.append((cv, "as a FORMATS §5 block"))
        elif re.search(fill(es["cv_record_field"], id=esc), claim, re.M):
            out.append((cv, "on its hand-back `ids:` line"))
    return out


def _foreign_cv_message(src, cv, how, this_run):
    return ("%s records %s %s under another run's id — this report belongs to run %s, and a "
            "record written here is this run's claim whatever run id it spells: correct the id "
            "(CV-%s-<segment>-<nn>) and give it its registry row; to QUOTE another run's record, "
            "name it in a sentence, a table row or a fenced block (ADV-R15a-01)"
            % (src, cv, how, this_run, this_run))


def _escrow_report_files(run_dir):
    """ADV-R15a-02 (R15b): every file of the run that GATE-15 grades as an agent
    report — `handback.files` and the delegate reports among
    `handback.delegate_files` (_delegate_partition) — as repo-relative paths.
    The escrow read RUN-REPORT.md and verify-named reports only, while
    handback.allocator_scope lets an executor's report, a `reports/U<n>-<word>.md`
    and an `orch/` delegate report carry a CV record: prodsim/F-69 again."""
    hb = F["handback"]
    def _under(globs):
        out = []
        for g in globs:
            sub = g.split("*/", 1)[1] if "*/" in g else g
            d_, _, name_pat = sub.rpartition("/")
            dd = os.path.join(run_dir, d_) if d_ else run_dir
            for fn in (sorted(os.listdir(dd)) if os.path.isdir(dd) else []):
                fp = os.path.join(dd, fn)
                if fnmatch.fnmatch(fn, name_pat) and os.path.isfile(fp):
                    out.append(os.path.relpath(fp, ROOT))
        return out
    graded, _ungraded = _delegate_partition(hb, _under(hb["delegate_files"]))
    return _under(hb["files"]) + graded


def _proof_paths(proof, rel_doc=None):
    """prodsim/F-128 + F-134 (v0.7.7): the path tokens of a non-vacuity proof
    that RESOLVE — through the shared resolver (_resolve_target: cited path,
    then the archive / debug-resolved rewrite), from the repository root.
    GATE-4 and GATE-13 both tested `os.path.exists(rp(token))`, so archiving a
    cited earlier run (P5 step 3) or moving a cited debug record to resolved/
    (LANES) turned an unedited, previously green report red while GATE-5
    accepted the same path. Returns (resolving tokens, hint): the hint names
    the run-relative spelling when a token exists under the citing document's
    own run directory (the base was stated nowhere — F-134)."""
    toks = re.findall(F["non_vacuity"]["proof_path_hint"], proof)
    cited = [t for t in toks if _resolve_target(t) is not None]
    hint = ""
    if not cited and rel_doc:
        parts = rel_doc.replace(os.sep, "/").split("/")
        runs = P["runs_dir"].rstrip("/")
        if len(parts) > 2 and parts[0] == runs:
            run_dir = "/".join(parts[:3] if parts[1] == os.path.basename(
                F["runs_layout"]["archive_dir"]) and len(parts) > 3 else parts[:2])
            near = [t for t in toks if os.path.exists(rp(run_dir, t))]
            if near:
                hint = " (it exists at %s/%s: write that)" % (run_dir, near[0])
    return cited, hint


def _subject_note(gate_id, n):
    """prodsim/F-70 fix 2 (v0.7.3): a PASS states its subject count, and zero
    says vacuous — '6/6 passed' over an empty set survived two wave
    boundaries in a pilot as a green check. Labels live in the gate registry
    (gates.<id>.subject); gates with no label report nothing (always-one
    subjects, ADV-12)."""
    label = F["gates"].get(gate_id, {}).get("subject")
    if not label:
        return []
    if n == 0:
        return ["subject: 0 %s — VACUOUS for this checkout (a green over an empty set "
                "certifies nothing; prodsim/F-70)" % label]
    return ["subject: %d %s" % (n, label)]


def gate_3(paths=None, run_id=None):
    sv = F["status_vocab"]
    ev_required = set(sv["evidence_required"])
    ref_required = dict(sv["reference_required"])
    done_words = set(w.lower() for w in sv["done_words"])
    forbidden = set(w.upper() for w in sv["forbidden_synonyms"])
    allowed = set(sv["allowed"])
    status_cols = set(c.lower() for c in sv["status_columns"])
    # F-10 (v0.6.2): a status describes the work; a verdict is an independent
    # judgement ABOUT it. P3 mandates the verifier grade and this gate was
    # rejecting it. A Grade/Verdict column is checked against verdict_vocab
    # instead — with its own evidence discipline (FAIL needs a VF id,
    # PASS-with-carry-forwards a CV id, in the same row).
    verdict_cols = set(c.lower() for c in sv.get("verdict_columns", []))
    verdict_vocab = list(sv.get("verdict_vocab", []))
    verdict_refs = dict(sv.get("verdict_reference_required", {}))
    closure_cols = set(c.lower() for c in sv.get("closure_columns", []))
    closure_vocab = set(w.upper() for w in sv.get("closure_vocab", ["CLOSED"]))
    ruling_cols = set(c.lower() for c in sv.get("ruling_columns", []))
    attest_ruling = F["evidence"].get("attest_ruling")
    targets = paths if paths else gated_docs()
    # prodsim/F-94 item 1 (v0.7.5): `gate-3 --run <id>` was accepted by the
    # dispatcher and READ BY NOTHING — the executor and the verifier (three
    # times) saw "PASS, 20 documents" over a scan that never opened the run's
    # findings file. A named run adds every .md under its directory, active
    # or archived (the named run is under judgment, so the archive exclusion
    # does not apply to it; F-36 keeps every OTHER archived run out).
    run_docs = set()
    msgs, notes = [], []
    if paths:
        # prodsim/F-133 + prodsim/F-142 + engine/F-125 (v0.7.7): a NAMED path
        # that is excluded or missing was dropped unnamed and the gate passed
        # on what was left (or on zero).
        targets, named_notes, refusals = _named_paths("gate-3", paths, _excluded_by)
        notes.extend(named_notes)
        msgs.extend(refusals)
    if run_id:
        rdir = rp(P["runs_dir"], run_id)
        archived = False
        if not os.path.isdir(rdir):
            rdir = os.path.join(rp(F["runs_layout"]["archive_dir"]), run_id)
            archived = True
        if not os.path.isdir(rdir):
            return False, ["--run %s names no directory under %s/ (active or archived) — a scan "
                           "over a missing run judges nothing, and that is not a pass "
                           "(prodsim/F-94, ADV-R9-06)" % (run_id, P["runs_dir"])]
        if archived:
            # platform/F-65: archived runs are graded under the vocabulary of
            # their time; the named run adds nothing (ADV-R12-02 / DEV-R12-01).
            notes.append("note: --run %s is ARCHIVED — graded at its own publish under the "
                         "vocabulary of its time (platform/F-65); nothing added to the scan"
                         % run_id)
        else:
            # ADV-R12-02 / DEV-R12-01 (R12b): the first cut walked EVERY .md
            # under the run — PLAN.md (gate-8's subject: a Done-means `PASS`
            # is not a status), divergence records (FORMATS §10's Jira words
            # by design), HANDOFF, orch/ notes, pasted evidence. The run's
            # gated documents are the gated-doc globs applied to THIS run.
            for g in F["scan_targets"]["gated_docs"]:
                if not g.startswith(P["runs_dir"].rstrip("/") + "/*/"):
                    continue
                for cand in _untracked_matching((g.replace("*/", run_id + "/", 1),)):
                    run_docs.add(cand)
            targets = sorted(set(targets) | run_docs)
    scanned = 0

    for p in targets:
        if excluded(p) and p not in run_docs:
            continue
        full = rp(p)
        if not os.path.isfile(full):
            continue
        in_fence = None        # prodsim/F-113 case o: the fence CHAR (` or ~), closed only by its kind
        status_idx = None      # which column of the current table holds status
        verdict_idx = None     # which column holds the verifier verdict (F-10)
        closure_idx = None     # which column records a finding's closure (prodsim/F-94 item 4)
        ruling_idx = None      # which column holds a PO ruling (prodsim/F-110)
        verdict_hdr = None     # the header text that made the column a verdict column (platform/F-91)
        verdict_reported = False
        prev_cells = None
        # F-14 addendum (v0.7.2): a report section DECLARED to hold status
        # rows, holding a table with no status column at all, was graded by
        # nothing — the cheapest silent shape, written by giving the table
        # the columns that read most naturally. The gate knows the section is
        # a status section before it reads a row: subject-absent, one level
        # down.
        rs = F["report_row_schema"]
        is_report = (os.path.basename(p) == os.path.basename(rs["file"])
                     or "/reports/" in p.replace(os.sep, "/"))
        cur_sec = None
        scanned += 1
        # F-05: spans may wrap lines; ADV-R11-05: fences stripped FIRST, or a
        # fenced paste with an odd tick count desyncs every span after it
        # (the original lines below still drive fence tracking and cells).
        doc_masked = _mask_inline_code_doc(_strip_fenced_blocks(read(full)))
        # prodsim/F-68 / OBL-PKG-23 (v0.7.3): resolve ev:commit citations —
        # blocking in the run tree (where the write-before-commit habit
        # bites), advisory in durable docs (dangling shas there are
        # legitimate history: branch GC, shallow clones, rewrites).
        in_runs = p.replace(os.sep, "/").startswith(P["runs_dir"].rstrip("/") + "/")
        for lineno, sha in _dangling_commit_citations(p, lines_of(full)):
            if in_runs:
                msgs.append("%s:%d cites ev:commit{%s} which does NOT resolve in this "
                            "repository — commit first, then cite (prodsim/F-68, OBL-PKG-23)"
                            % (p, lineno, sha))
            else:
                notes.append("note: %s:%d cites ev:commit{%s} which does not resolve here — "
                             "advisory outside runs/ (legitimate for pre-rewrite or GC'd "
                             "history; prodsim/F-68)" % (p, lineno, sha))
        # prodsim/F-96 (v0.7.5): `capture: <path>` above a fence binds the
        # fence body to the capture file, byte for byte, AFTER any formatter.
        cap_re = re.compile(F["evidence"].get("capture_line") or r"^\s*capture:\s*(\S+)\s*$")
        doc_lines = lines_of(full)
        # ADV-R12-10 (R12b): a `capture:` line inside a fence is a template
        # (a mention); the comparison is byte-for-byte on raw bytes.
        unfenced = _strip_fenced_blocks("\n".join(doc_lines)).split("\n")
        raw_bytes = open(full, "rb").read().split(b"\n")
        for ci, cl in enumerate(doc_lines):
            cm = cap_re.match(unfenced[ci] if ci < len(unfenced) else "")
            if not cm:
                continue
            j = ci + 1
            while j < len(doc_lines) and not doc_lines[j].strip():
                j += 1
            if j >= len(doc_lines) or not _FENCE_OPEN.match(doc_lines[j]):
                msgs.append("%s:%d `capture: %s` is not followed by a fenced paste — the line "
                            "binds a fence to its capture file and binds nothing here "
                            "(prodsim/F-96)" % (p, ci + 1, cm.group(1)))
                continue
            fence_tok = _FENCE_OPEN.match(doc_lines[j]).group(1)[0]
            body = []
            k = j + 1
            while k < len(doc_lines):
                fm2 = _FENCE_OPEN.match(doc_lines[k])
                if fm2 and fm2.group(1)[0] == fence_tok:
                    break
                body.append(doc_lines[k])
                k += 1
            # DEV-R12-04 (R12b): the path resolves through the archive rewrite
            # like every other citation — a repo-relative capture line went
            # red at P5 step 6 once the run was archived.
            resolved_cap = _resolve_target(cm.group(1))
            cand = ([rp(resolved_cap)] if resolved_cap else []) + \
                   [os.path.join(os.path.dirname(full), cm.group(1))]
            cap_path = next((c for c in cand if os.path.isfile(c)), None)
            if cap_path is None:
                msgs.append("%s:%d `capture: %s` names no file (tried repo-relative and "
                            "document-relative) — a paste that cites a capture it does not "
                            "have is an assertion (prodsim/F-96)" % (p, ci + 1, cm.group(1)))
                continue
            cap_lines = open(cap_path, "rb").read().split(b"\n")
            if cap_lines and cap_lines[-1] == b"":
                cap_lines = cap_lines[:-1]
            body = raw_bytes[j + 1:k] if k <= len(raw_bytes) else [b.encode("utf-8") for b in body]
            if cap_lines != body:
                n = next((x for x, (a, b) in enumerate(zip(cap_lines, body)) if a != b),
                         min(len(cap_lines), len(body)))
                msgs.append("%s:%d pasted fence differs from its capture %s at paste line %d "
                            "(%d capture line(s), %d pasted) — the formatter or a hand edit "
                            "rewrote the evidence after the paste; re-paste from the capture or "
                            "wrap it in prettier-ignore (FORMATS §3, prodsim/F-96)"
                            % (p, j + 1, cm.group(1), n + 1, len(cap_lines), len(body)))
        for i, line in enumerate(doc_lines, 1):
            s = line.strip()
            fm = _FENCE_OPEN.match(line)
            # ADV-R12-15 (R12b): a closer is the same character AND at least
            # the opener's length (CommonMark) — a ```-line inside a ````
            # fence is content.
            if fm and (in_fence is None or (fm.group(1)[0] == in_fence[0]
                                            and len(fm.group(1)) >= len(in_fence))):
                in_fence = None if in_fence is not None else fm.group(1)
                continue
            if in_fence is not None:
                continue
            if s.startswith("#"):
                cur_sec = s.lstrip("#").strip().lower()
            if not s:
                status_idx, verdict_idx, closure_idx, ruling_idx, prev_cells = None, None, None, None, None
                verdict_hdr, verdict_reported = None, False
                continue

            is_row = line.count("|") >= 2
            if is_row and _is_separator(line):
                if prev_cells:
                    for idx, h in enumerate(prev_cells):
                        if h.lower() in status_cols:
                            status_idx = idx
                        if h.lower() in verdict_cols:
                            verdict_idx = idx
                            verdict_hdr = h
                        if h.lower() in closure_cols:
                            closure_idx = idx
                        if h.lower() in ruling_cols:
                            ruling_idx = idx
                    if is_report and cur_sec in rs["sections"] \
                            and status_idx is None and verdict_idx is None:
                        msgs.append("%s:%d section '%s' is a DECLARED status section "
                                    "(report_row_schema.sections) and this table resolves no "
                                    "Status or Grade column — its rows would be graded by "
                                    "NOTHING. A status section with no gradeable column is "
                                    "subject-absent, not clean (F-14 addendum)"
                                    % (p, i, cur_sec))
                continue

            # PF-a: mentions are not claims; F-05: mask document-wide so spans
            # wrapping a line break stay masked.
            masked = doc_masked[i - 1] if i - 1 < len(doc_masked) else _mask_inline_code(line)
            for bad in _evidence_problems(masked):
                kind = bad.split("{")[0].split(":")[-1]
                body = bad.split("{", 1)[1] if "{" in bad else ""
                if kind not in F["evidence"]["types"]:
                    msgs.append("%s:%d unknown evidence kind '%s' in '%s' — the vocabulary is "
                                "%s. An invented kind is not a citation and satisfies nothing "
                                "(F-27)" % (p, i, kind, bad,
                                            "|".join(sorted(F["evidence"]["types"]))))
                elif "{" in body:
                    msgs.append("%s:%d citation '%s' — the citation format admits ONE level of "
                                "balanced braces; deeper nesting cannot be expressed. Restructure "
                                "the command or cite a file (frisbii braces finding)"
                                % (p, i, bad))
                else:
                    msgs.append("%s:%d malformed citation '%s' — does not match the %s shape in "
                                "formats.json" % (p, i, bad, kind))

            has_ev = _has_evidence(masked)
            has_ref = _has_reference(masked, skip_first_cell=is_row)
            cells = _cells(line) if is_row else []
            # prodsim/F-110 (v0.7.5): a ruling quotes the question it answered.
            if ruling_idx is not None and ruling_idx < len(cells) and attest_ruling:
                # DEV-R12-13 (R12b): the attest usually sits in the row's ev
                # cell beside the Decision cell — the whole ROW is read.
                rcell = masked
                for am in re.finditer(F["evidence"]["types"]["attest"], rcell):
                    if not re.search(attest_ruling, am.group(0)):
                        msgs.append("%s:%d attest in a ruling column (%s) carries no question — a "
                                    "ruling records the question as put AND the words given: "
                                    "ev:attest{PO: Q \"…\" A \"…\" @<date>}; a correct answer "
                                    "beside the wrong question reads as a ruling on the reverse "
                                    "case (prodsim/F-110)" % (p, i, ", ".join(sorted(ruling_cols))))
            prev_cells = cells if is_row else None
            if status_idx is not None:
                checked = [cells[status_idx]] if status_idx < len(cells) else []
            elif verdict_idx is not None:
                checked = [c for idx, c in enumerate(cells) if idx != verdict_idx]
            else:
                checked = cells
            # ADV-R12-03 (R12b): the first cut dropped the closure column from
            # every check — `| Outcome |` became a one-word fail-open escape for
            # COMPLETED-without-evidence. Only the closure VOCABULARY is exempt
            # in that column; a status word there is still a status.
            if closure_idx is not None and closure_idx < len(cells) and status_idx is None:
                cv = re.sub(sv["cell_decoration"], "", cells[closure_idx]).strip().upper()
                if cv in closure_vocab:
                    checked = [c for idx, c in enumerate(cells)
                               if idx != verdict_idx and idx != closure_idx]
            # platform/F-102 (v0.7.5): in a table with NO status header every
            # cell is scanned, and a counts table whose first cell is a reading
            # word a signed plan contracted (`live`) was refused as the status
            # synonym LIVE. In that headerless shape the synonym check binds
            # only where a status would be WRITTEN: the token in uppercase, or
            # a row that also carries a task/requirement id (a status row).
            # A named Status column is checked as before.
            first_cell = (cells[0].strip().strip("`") if cells else "")
            row_is_status_shaped = status_idx is not None or bool(
                re.search(F["ids"]["task"].strip("^$"), line)
                or re.search(_req_id_pattern().strip("^$"), line)
                # ADV-R12-08 (R12b): an AC-/U-/VF-/PARK-/CV-keyed row is a
                # status row too — `| AC-3 | Passed |` is the F-20 claim.
                or any(re.fullmatch(F["ids"][k].strip("^$"), first_cell)
                       for k in list(sv["reference_id_patterns"]) + ["acceptance_criterion", "unit", "obligation"]))

            if verdict_idx is not None and verdict_idx < len(cells):
                v = re.sub(sv["cell_decoration"], "", cells[verdict_idx]).strip()
                if v:
                    if v not in verdict_vocab:
                        # platform/F-91 (v0.7.5): the refusal named the VALUE and
                        # never the HEADER that made the column a verdict column
                        # — eleven lines about one header read as eleven defects
                        # when the fix was one rename. Once per table.
                        if not verdict_reported:
                            msgs.append("%s:%d column '%s' is a verdict column (status_vocab."
                                        "verdict_columns) — its value '%s' is not in the verdict "
                                        "vocabulary (%s); rename the column, or use the vocabulary "
                                        "(F-10; further rows of this table share the header and "
                                        "are not listed, platform/F-91)"
                                        % (p, i, verdict_hdr, v, ", ".join(verdict_vocab)))
                            verdict_reported = True
                    else:
                        need = verdict_refs.get(v)
                        if need and not re.search(F["ids"][need].strip("^$"), line):
                            msgs.append("%s:%d verdict %s without a %s reference in the same row "
                                        "(F-10: a judgement carries its record)"
                                        % (p, i, v, need.replace("_", "-")))

            # F-19 residual: when a row fails for a missing citation but an ev:
            # opener IS on the line, the real defect is usually a citation the
            # row was mangled around — say so instead of naming the wrong fix.
            ev_hint = ("" if not re.search(F["evidence"]["opener"], masked) else
                       " (an ev: token IS present on this row — an unescaped '|' inside a "
                       "citation splits the table cell, and an invalid shape satisfies nothing; "
                       "see FORMATS §3)")
            for c in checked:
                # F-41 (v0.6.1's mention-vs-claim rule, applied to the third
                # place that lacked it): a backtick-wrapped cell in a
                # checked-in-full table is a MENTION — a verdict-comparison
                # table must be able to say `PASS` about the thing it reports
                # on. A Status/Grade COLUMN's content stays a claim by
                # position (status_idx/verdict_idx paths), so there is no
                # evasion route for real statuses.
                raw = c.strip()
                if status_idx is None and len(raw) > 1 \
                        and raw.startswith("`") and raw.endswith("`"):
                    continue
                bare = re.sub(sv["cell_decoration"], "", c).strip()
                if not bare:
                    continue
                up = bare.upper()
                if bare.startswith(sv["cascade_prefix"]):
                    if not re.match(sv["cascade_form"], bare):
                        msgs.append("%s:%d '%s' is not the cascade form %s"
                                    % (p, i, bare, sv["cascade_form"]))
                    elif not has_ref:
                        msgs.append("%s:%d cascade status '%s' with no blocker reference"
                                    % (p, i, bare))
                elif up in ev_required and not has_ev:
                    msgs.append("%s:%d status %s without an ev: citation%s"
                                % (p, i, bare, ev_hint))
                elif up in ref_required and not has_ref:
                    msgs.append("%s:%d status %s without a %s in the same row"
                                % (p, i, bare, ref_required[up]))
                elif bare.lower() in done_words and len(bare.split()) == 1 and not has_ev:
                    msgs.append("%s:%d done-word '%s' used as a status without an ev: citation"
                                % (p, i, bare))
                elif up in forbidden and up not in allowed \
                        and (row_is_status_shaped or bare.isupper()):
                    hint = (" — a verdict belongs under a Grade/Verdict header, not a status "
                            "column (F-20)" if up in [v.upper() for v in verdict_vocab] else "")
                    msgs.append("%s:%d '%s' is not in the status vocabulary (%s)%s"
                                % (p, i, bare, ", ".join(sorted(allowed)), hint))
                else:
                    # F-14 (v0.6.3): a cell that BEGINS with a status token and
                    # is not a bare status equalled no vocabulary member and
                    # fell through every branch in silence — 'COMPLETED —
                    # verdict NO' was the run's most consequential claim and
                    # the gate said nothing. Trailing evidence or a reference
                    # id is the sanctioned shape; trailing prose is not.
                    parts = bare.split(None, 1)
                    # Only a token WRITTEN as a status (uppercase) opens the
                    # F-14 branch — 'blocked by PARK-U1-01' in a prose cell is
                    # description, 'COMPLETED — verdict NO' is an ungradeable
                    # claim.
                    w = parts[0] if parts and parts[0].isupper() else ""
                    if w and (w in allowed or w in forbidden or w.lower() in done_words):
                        rest = parts[1] if len(parts) > 1 else ""
                        rest = re.sub(F["evidence"]["any"], "", rest)
                        for key in sv["reference_id_patterns"]:
                            rest = re.sub(F["ids"][key].strip("^$"), "", rest)
                        rest = rest.strip(" .,;:—–-")
                        if rest:
                            msgs.append("%s:%d cell '%s' begins with status token '%s' but is "
                                        "not a bare status — a row that looks like a status row "
                                        "and is not gradeable must not pass quietly (F-14)"
                                        % (p, i, bare[:60], w))
                        elif w in ev_required and not has_ev:
                            msgs.append("%s:%d status %s without an ev: citation%s"
                                        % (p, i, w, ev_hint))
                        elif w in ref_required and not has_ref:
                            msgs.append("%s:%d status %s without a %s in the same row"
                                        % (p, i, w, ref_required[w]))
                        elif w in forbidden and w not in allowed:
                            msgs.append("%s:%d '%s' is not in the status vocabulary (%s)"
                                        % (p, i, w, ", ".join(sorted(allowed))))

            m = re.search(sv["status_prefix"], line, re.I)
            if m:
                word = m.group(2)
                if (word.upper() in ev_required or word.lower() in done_words) and not has_ev:
                    msgs.append("%s:%d '%s: %s' without an ev: citation" % (p, i, m.group(1), word))
                elif word.upper() in ref_required and not has_ref:
                    msgs.append("%s:%d '%s: %s' without a %s"
                                % (p, i, m.group(1), word, ref_required[word.upper()]))
    return (len(msgs) == 0), msgs + notes + _subject_note("GATE-3", scanned)


# --------------------------------------------------------------------------
# GATE-2 — REQ ids named by the active spec/plan have UPDATED rows
# --------------------------------------------------------------------------
def _req_id_pattern():
    """PF-d (pilot #2, v0.6.0): the requirement id shape is repo-local truth.
    wow.config.json may set `requirement_id`; `ids.requirement` is the default.
    A brownfield repo keeps its stable, non-renumberable identities instead of
    choosing between breaking every citation and a permanently-green GATE-2."""
    return cfg().get("requirement_id") or F["ids"]["requirement"]


def _req_row_re():
    """The row regex is DERIVED from the effective id pattern by substituting
    into requirements_row_schema.row (placeholder `{req}`), so gate-2's
    discovery and the row parser can never disagree about the id shape."""
    return re.compile(F["requirements_row_schema"]["row"]
                      .replace("{req}", _req_id_pattern().strip("^$")))


def _req_rows():
    """Returns (rows, unreadable). `unreadable` lists REQUIREMENTS.md table
    rows whose first cell is id-shaped but which the effective row regex
    cannot read — FR-1's rule applied to gate-2 (PF-d): a registry whose rows
    the schema cannot read must fail LOUDLY, never parse as empty. First
    cells wrapped in backticks are mentions, not rows (PF-a convention)."""
    schema = F["requirements_row_schema"]
    row_re = _req_row_re()
    idish = re.compile(r"^\|\s*~{0,2}([A-Za-z][A-Za-z0-9]*(?:-[A-Za-z0-9]+)+)\s*~{0,2}\s*\|")
    rows, unreadable = {}, []
    for i, line in enumerate(lines_of(rp(schema["file"])), 1):
        m = row_re.match(line)
        if m:
            rows[m.group("req")] = line
            continue
        if _is_separator(line):
            continue
        im = idish.match(line)
        if im and any(ch.isdigit() for ch in im.group(1)):
            unreadable.append("%s:%d first cell %r is id-shaped but the effective "
                              "requirement pattern %r cannot read this row"
                              % (schema["file"], i, im.group(1), _req_id_pattern()))
    return rows, unreadable


def _req_rows_touched(run_id):
    """REQ ids whose REQUIREMENTS row appears among this run's added/changed
    lines. 'A row exists' is not what GATE-2 asks for — it asks for an updated
    row, and a row untouched since a previous milestone is the failure case."""
    schema = F["requirements_row_schema"]
    diffs = []
    base = fill(F["branch_patterns"]["base_ref"], run_id=run_id) if run_id else None
    if base and git("rev-parse", "--verify", "--quiet", base).strip():
        diffs.append(git("diff", "-U0", "%s...HEAD" % base, "--", schema["file"]))
    # engine/F-144 (v0.7.7): the run's own commits are ALWAYS read, not only
    # when the base ref is missing — with HEAD = wow/<run>/base (the ORCH
    # commits there, P3) base...HEAD is empty and a committed row update was
    # reported "never updated in run"; the only green path was running the
    # gate on an uncommitted edit.
    for s in _run_commits(run_id):
        diffs.append(git("show", "-U0", "--pretty=format:", s, "--", schema["file"]))
    diffs.append(git("diff", "-U0", "HEAD", "--", schema["file"]))
    diffs.append(git("diff", "-U0", "--cached", "HEAD", "--", schema["file"]))
    # frisbii/F-15 (v0.7.7): the discharge set was every id-shaped token on
    # ANY added line — `REQ-058 | … does not cover `REQ-043` <!-- nor
    # REQ-0441 -->` discharged REQ-043 and (by substring) REQ-044. An updated
    # row is an added line that PARSES AS that id's row (the same row regex
    # _req_rows reads the registry with); a mention is not a claim.
    row_re = _req_row_re()
    touched = set()
    for d in diffs:
        for line in d.split("\n"):
            if line.startswith("+") and not line.startswith("+++"):
                m = row_re.match(line[1:])
                if m:
                    touched.add(m.group("req"))
    return touched


def _governing_sources(run_id):
    """GATE-2's scope: the run's GOVERNING spec and its PLAN.

    GATES-SPEC's GATE-2 row says "every REQ ID named by *the active spec/plan*"
    — singular and definite. It never authorised following references out to
    other specs. Walking every .md under runs/<id>/ and appending every spec
    path any of them mentioned did exactly that, so a HANDOFF pointer to an
    unsigned draft pulled that draft's requirement ids into the set this run
    was required to have updated — including ids belonging to its "owned
    elsewhere" table, which have no technical status to update. `G-11`.

    The governing spec is already declared and already machine-parsed:
    plan_schema.spec_header, which GATE-8 validates. This reads that
    declaration instead of guessing from prose.
    """
    srcs, notes = [], []
    plan_rel = fill(F["plan_schema"]["file"], run_id=run_id)
    if not os.path.isfile(rp(plan_rel)):
        # F-36 (v0.6.4): archiving moved the plan and the gate reported
        # "nothing to check" — a failing gate laundered into a passing one at
        # the last gate a run ever faces. The archived plan is still the
        # governing record; read it from where it lives.
        arch_rel = os.path.join(F["runs_layout"]["archive_dir"], run_id,
                                os.path.basename(plan_rel))
        if os.path.isfile(rp(arch_rel)):
            plan_rel = arch_rel
            notes.append("run %s is archived — governing plan read from %s (F-36)"
                         % (run_id, arch_rel))
        else:
            notes.append("run %s has no %s — no governing spec to resolve; "
                         "REQ scope is empty rather than guessed from run prose"
                         % (run_id, plan_rel))
            return srcs, notes
    srcs.append(plan_rel)
    m = re.search(F["plan_schema"]["spec_header"], read(rp(plan_rel)), re.M)
    if m:
        srcs.append(m.group(1))
    else:
        notes.append("%s declares no 'spec:' header — GATE-2 scope is the plan "
                     "alone (plan structure is GATE-8's)" % plan_rel)
    return srcs, notes


def gate_2(run_id=None, spec=None, close=False):
    """F-09 (v0.6.3): two forms, mirroring GATE-9's own design. The SWEEP form
    is a consistency lint — every named requirement id has a row at all, and
    unreadable rows fail loudly. The CLOSE form (--close, at G4/P4) adds the
    updated-row requirement. Pre-split, the updated-row check fired the moment
    PLAN.md landed: at G2 no work has run, so the gate had no phase where it
    was both in scope and satisfiable before P4 — and updating the row at G2
    to appease it would claim a technical status the run has not earned."""
    schema = F["requirements_row_schema"]
    req_pat = _req_id_pattern().strip("^$")
    scoped = bool(run_id or spec)
    pre_msgs = []
    if not scoped:
        run_id = discover_run()
        if not run_id:
            # DEV-R9-10: same condition, same vocabulary — gate-3 said VACUOUS
            # here while this gate said 'nothing to check', unmarked.
            return True, ["no runs and no --spec: nothing to check — VACUOUS for this "
                          "checkout (a green over an empty set certifies nothing; "
                          "prodsim/F-70)"]

    named, sources = set(), []
    if spec:
        sources.append(spec)
    if run_id:
        srcs, notes = _governing_sources(run_id)
        sources.extend(srcs)
        pre_msgs.extend(notes)
    # F-17 (v0.6.4): declarations over scan. A literal text scan made the
    # obligation set "the ids that happen to be spelled out" — a range enrolled
    # two of five rows, and any scanned doc that DISCUSSED an id adopted it,
    # so a repo's own record of its gate defects was unwritable. When the spec
    # header declares `requirements:` or any unit declares `governs:`, those
    # declarations ARE the set; mention is no longer claim.
    declared = set()
    # platform/F-100 + prodsim/F-90 (v0.7.5, two pilots): a declaration that
    # names NOTHING (`requirements: none` — an audit delivers findings, not
    # product) yielded an empty set, and `if declared:` read empty as absent,
    # so the gate fell back to the text scan F-17 retired and enrolled a
    # requirement the spec merely cited as background. The close form then
    # demanded that row be updated by a run that never governed it — and the
    # only green paths edited the record to satisfy the instrument. A present
    # declaration IS the set, even when empty: the sentinel in
    # requirements_row_schema.empty_declaration says so explicitly; any other
    # id-less value is refused loudly, so a typo is never read as "none".
    declaration_present = False
    for s in sorted(set(sources)):
        txt = read(rp(s))
        m = re.search(schema["spec_declaration"],
                      "\n".join(txt.split("\n")[:F["jira_mapping"]["header_lines"]]), re.M)
        if m:
            declaration_present = True
            # DEV-R12-05 (R12b): the sentinel ENDS the declaration — an id the
            # `<why>` mentions as background is not declared.
            if re.match(schema["empty_declaration"], m.group(1).strip(), re.I):
                found = []
            else:
                found = [dm.group(0) for dm in re.finditer(req_pat, m.group(1))]
            if not found and not re.match(schema["empty_declaration"], m.group(1).strip(), re.I):
                return False, pre_msgs + [
                    "%s declares `requirements: %s` — no id matches %s and the value is not "
                    "the empty-set sentinel (%s); a declaration that yields nothing is either "
                    "the empty set, written as the sentinel, or a typo — it is never read as "
                    "absent (platform/F-100, prodsim/F-90)"
                    % (s, m.group(1).strip()[:60], _req_id_pattern(), schema["empty_declaration"])]
            declared.update(found)
        for pat_name in ("inline_list_field", "list_field"):
            for gm in re.finditer(fill(F["plan_schema"][pat_name], name="governs"), txt, re.M):
                for dm in re.finditer(req_pat, gm.group(1)):
                    declared.add(dm.group(0))
    if declared or declaration_present:
        named = declared
        pre_msgs.append("obligation set from declarations (requirements:/governs:) — %d id(s); "
                        "mention is not claim (F-17%s)"
                        % (len(named), "; an explicit empty set, platform/F-100" if not named else ""))
    else:
        for s in sorted(set(sources)):
            for m in re.finditer(req_pat, read(rp(s))):
                named.add(m.group(0))
        if named:
            pre_msgs.append("obligation set built by TEXT SCAN — a range or prose reference "
                            "does not enroll a row; declare requirements:/governs: to make the "
                            "set explicit (F-17)")
    if scoped and run_id and not sources:
        if not os.path.isdir(rp(P["runs_dir"], run_id)):
            return False, pre_msgs + [
                "run %s exists neither active nor archived — a closing gate whose scope "
                "resolves to nothing reports UNGRADED, never passed (F-36)" % run_id]
    rows, unreadable = _req_rows()
    if unreadable:
        # PF-d / FR-1: id-shaped rows the pattern cannot read must fail loudly,
        # never contribute to an empty-and-therefore-permissive named set.
        return False, pre_msgs + unreadable + [
            "%d requirement row(s) exist that GATE-2 cannot read — if this repo's "
            "requirement ids are not %s, set `requirement_id` in wow.config.json "
            "(repo-local truth, never overwritten by install)"
            % (len(unreadable), F["ids"]["requirement"])]
    if not named:
        # platform/F-83 (v0.7.5): the label was declared in the registry and
        # never emitted — a PASS over zero requirement rows read like a PASS.
        # The close form's WALK still binds over an empty requirement set (an
        # audit run with `requirements: none` has failed/parked items too —
        # the early return here used to skip the walk entirely).
        if declaration_present:
            # ADV-R12-16 (R12b): a DECLARED empty set is graded, not vacuous —
            # the sweep must not count an audit publish as green-over-nothing.
            msgs = pre_msgs + ["subject: 0 requirement row(s) — a declared empty set, graded as "
                               "such (platform/F-100); not vacuous"]
        else:
            msgs = pre_msgs + ["no requirement ids (pattern %s) named by the "
                               "active spec/plan" % _req_id_pattern()] + _subject_note("GATE-2", 0)
        if not close:
            return True, msgs
    else:
        missing = sorted(r for r in named if r not in rows)
        if missing:
            return False, pre_msgs + ["REQ id named by the active spec/plan has no row in %s: %s"
                                      % (schema["file"], ", ".join(missing))]
        msgs = pre_msgs + ["%d REQ id(s) checked, all have rows" % len(named)] + _subject_note("GATE-2", len(named))
    if not close:
        msgs.append("consistency form: updated-row check binds at phase close "
                    "(gate-2 --close, at G4/P4) — F-09")
        return True, msgs
    # DEV-R15-01 (R15b): the close form reports EVERY close refusal, not the
    # first — the walk refusal sat behind "never updated in run" (always red
    # mid-run), so neither the operator nor install.sh --check's old-engine /
    # new-engine comparison could see it until the row was updated.
    close_fails = []
    if named and run_id and schema.get("must_be_updated_in_run"):
        touched = _req_rows_touched(run_id)
        stale = sorted(r for r in named if r not in touched)
        if stale:
            # ADV-R15b-01 (R15b): say what counts, so the refusal is actionable
            # for a row the run itself registered at P1.
            anchor = _run_window_anchor(run_id)
            how = ("counted: the working tree, %s...HEAD, and this run's commits (trailer "
                   "`[T:%s]` / `[T:%s.T…]`) made after its plan anchor %s — a row the run "
                   "REGISTERED at P1, before the plan, is a row that exists, and another "
                   "run's commit is not this run's update (ADV-R15b-01)"
                   % (fill(F["branch_patterns"]["base_ref"], run_id=run_id), run_id, run_id,
                      anchor[:7])) if anchor else \
                  ("counted: the working tree and %s...HEAD only — %s has no commit, so the "
                   "run's own commits cannot be bounded to its execution; commit the plan "
                   "(ADV-R15b-01)"
                   % (fill(F["branch_patterns"]["base_ref"], run_id=run_id),
                      fill(F["plan_schema"]["file"], run_id=run_id)))
            close_fails.append(
                "REQ row(s) never updated in run %s — GATE-2 requires an updated technical-status "
                "row at phase close, not merely a row that exists: %s — %s"
                % (run_id, ", ".join(stale), how))
        else:
            msgs.append("%d row(s) updated in this run" % len(touched & named))
    # prodsim/F-86 (v0.7.4, moved here in R11b — ADV-R11-04/DEV-R11-04): the
    # walk artifact is a CLOSE-form requirement; demanding it from gate-10 at
    # P4 step 1 refused the gate before step 2 had written it, F-77's own
    # ordering class one phase earlier.
    if run_id:
        walk, stats = _walk_check(run_id)
        if walk or close_fails:
            return False, msgs + close_fails + walk
        # prodsim/F-127 + engine/F-132 (v0.7.7): the numerator is COUNTED —
        # it was len(items) on both sides, a sentence the gate never checked.
        if stats and stats["enrolled"]:
            # DEV-R15-02 (R15b): the line says WHOSE classes these are — it
            # read "classified" over proposals no PO had seen.
            if stats["archived"]:
                who = (" — ARCHIVED run: class cells are reported, not re-graded "
                       "(prodsim/F-127)")
            elif stats.get("po_rows"):
                who = (" — %d PO-tier row(s), each carrying the PO's decision in its overrule "
                       "cell; the other classes stand as proposed (DEV-R15-02)" % stats["po_rows"])
            else:
                who = (" — no row is marked PO-tier: the classes are the preparer's/ORCH's "
                       "proposals and no PO decision is recorded in this walk (DEV-R15-02)")
            msgs.append("walk: %d/%d RUN-REPORT item(s) classified in %s%s"
                        % (stats["classified"], stats["enrolled"], stats["walk"], who))
        else:
            msgs.append("walk: 0 failed/blocked/parked/defect items — no walk artifact owed")
    return True, msgs


# --------------------------------------------------------------------------
# GATE-4 — invariants/checks carry a recorded, citing non-vacuity proof
# --------------------------------------------------------------------------
def gate_4(run_id=None):
    nv = F["non_vacuity"]
    msgs = []
    for gate_id in F["gates"]:
        if gate_id.startswith("$"):
            continue
        want = fill(nv["gate_test_file"], gate=gate_id.lower())
        if not os.path.isfile(rp(want)):
            msgs.append("%s has no negative test at %s" % (gate_id, want))
    wiring = nv.get("install_test_file")
    if wiring and not os.path.isfile(rp(wiring)):
        msgs.append("no wiring test at %s — gate logic and gate wiring are different claims"
                    % wiring)

    # platform/F-84 (v0.7.5): the inventory arm is never empty and the per-run
    # arm was empty in 14 of 14 pilot runs; one bare PASS covered both. The
    # arms report separately, and the per-run arm carries the subject label.
    n_gates = len([g for g in F["gates"] if not g.startswith("$")])
    notes = ["inventory: %d/%d gate(s) carry a negative test"
             % (n_gates - len([m for m in msgs if "negative test" in m]), n_gates)]
    if run_id is None:
        run_id = discover_run()
    inv_total = 0
    if run_id:
        d = rp(P["runs_dir"], run_id)
        for base, _dirs, files in os.walk(d):
            for fn in files:
                if not fn.endswith(".md"):
                    continue
                p = os.path.join(base, fn)
                rel = os.path.relpath(p, ROOT)
                txt = read(p)
                n_inv = len(re.findall(nv["invariant_marker"], txt, re.M))
                inv_total += n_inv
                proofs = re.findall(nv["proof_marker"], txt, re.M)
                if n_inv > len(proofs):
                    msgs.append("%s declares %d invariant(s) but records %d non-vacuity proof(s)"
                                % (rel, n_inv, len(proofs)))
                if nv.get("proof_must_cite"):
                    for proof in proofs:
                        if re.search(F["evidence"]["any"], proof):
                            continue
                        cited, hint = _proof_paths(proof, rel)
                        if not cited:
                            msgs.append("%s non-vacuity proof cites nothing runnable: '%s' — a "
                                        "proof names an ev: citation or an existing file; paths "
                                        "were tried from the REPOSITORY ROOT (proof paths are "
                                        "repo-root-relative, like ev:file targets) and at the "
                                        "archive/resolved rewrite%s (prodsim/F-134, prodsim/F-128)"
                                        % (rel, proof.strip(), hint))
    return (len(msgs) == 0), msgs + notes + _subject_note("GATE-4", inv_total)


# --------------------------------------------------------------------------
# GATE-6 — codebase-map freshness (git) + external-dep freshness (probe hash)
# --------------------------------------------------------------------------
def _frontmatter(path):
    """F-12 (v0.6.3): the YAML block-list form is what a YAML-literate author
    writes by default, and the parser used to read it as an empty scalar —
    which downstream became a freshness gate that could never go stale. Block
    lists now parse; the empty-value case is handled loudly by the callers."""
    fmspec = F["frontmatter"]
    ls = lines_of(path)
    if not ls or ls[0].strip() != fmspec["fence"]:
        return None
    fm, i, last_key = {}, 1, None
    while i < len(ls) and ls[i].strip() != fmspec["fence"]:
        raw = ls[i]
        item = re.match(r"^\s+-\s+(.*)$", raw)
        if item and last_key is not None:
            if not isinstance(fm[last_key], list):
                fm[last_key] = [fm[last_key]] if str(fm[last_key]).strip() else []
            fm[last_key].append(item.group(1).strip().strip('"\''))
            i += 1
            continue
        m = re.match(fmspec["key_value"], raw.strip())
        if m:
            v = m.group(2).strip()
            if v.startswith("["):
                v = [x.strip().strip('"\'') for x in v.strip("[]").split(",") if x.strip()]
            fm[m.group(1)] = v
            last_key = m.group(1)
        i += 1
    return fm


def _dep_fresh(name, probe=True):
    """FORMATS §11. Fresh iff the probe's output hash matches; where no probe
    surface is definable, iff `verified` is within max_age_days."""
    spec = F["dep_frontmatter"]
    rel = fill(spec["file"], name=name)
    mp = rp(rel)
    if not os.path.isfile(mp):
        return False, "no dependency map at %s" % rel
    fm = _frontmatter(mp)
    if not fm:
        return False, "%s has no front-matter" % rel
    for k in spec["required"]:
        if k not in fm:
            return False, "%s front-matter missing '%s'" % (rel, k)
    if fm.get("kind") and fm["kind"] not in spec["kinds"]:
        return False, "%s kind '%s' is not one of %s" % (rel, fm["kind"], spec["kinds"])
    cmd = fm.get("probe")
    if cmd and probe:
        # frisbii S-2 (v0.6.2): the probe is executed as shell, so what it may
        # BE is part of the schema. Checked BEFORE execution — a gate that
        # rejects the map after running the command has prevented nothing —
        # and with NO fall-through to the calendar branch: a rejected probe
        # silently reporting fresh is exactly the failure mode.
        allowed = cfg().get("probe_command_pattern") or spec["probe_allowed"]
        if not re.match(allowed, cmd.strip()):
            return False, ("%s probe %r is outside the allowed command pattern %r — probes route "
                           "through the repo's request wrapper; not executed. Repo-local override: "
                           "probe_command_pattern in wow.config.json (frisbii S-2)"
                           % (name, cmd.strip()[:60], allowed))
        want = fm.get("verified_against_hash")
        if not want:
            return False, "%s defines a probe but no verified_against_hash" % name
        try:
            out = subprocess.check_output(
                cmd, shell=True, cwd=ROOT, stderr=subprocess.DEVNULL,
                timeout=spec["freshness"]["probe_timeout_seconds"])
        except Exception as e:
            return False, "%s probe failed to run (%s) — cannot establish freshness" % (
                name, type(e).__name__)
        algo = spec["freshness"]["hash_algorithm"]
        got = hashlib.new(algo, out).hexdigest()
        if got != want:
            return False, ("%s is STALE: probe hash %s != recorded %s. The vendor surface moved "
                           "since verification — re-verify the map's claims, do not just restamp "
                           "the hash" % (name, got[:12], str(want)[:12]))
        return True, "%s is fresh (probe hash matches)" % name
    why = "no probe defined" if not cmd else "--no-probe"
    max_age = int(fm.get("max_age_days") or spec["freshness"]["default_max_age_days"])
    try:
        v = time.strptime(str(fm["verified"])[:10], "%Y-%m-%d")
    except Exception:
        return False, "%s has an unparseable verified: '%s'" % (name, fm.get("verified"))
    age = (time.time() - time.mktime(v)) / 86400.0
    if age > max_age:
        return False, "%s is STALE: verified %.0f days ago, max_age_days is %d (%s)" % (
            name, age, max_age, why)
    return True, "%s is fresh (verified %.0f days ago, within %d — %s)" % (
        name, age, max_age, why)


def _plan_field_list(run_id, field):
    ps = F["plan_schema"]
    txt = read(rp(fill(ps["file"], run_id=run_id)))
    vals = []
    for m in re.finditer(fill(ps["list_field"], name=field), txt, re.M):
        vals += [l.strip().lstrip("-").strip().strip("`")
                 for l in m.group(1).split("\n") if l.strip()]
    for m in re.finditer(fill(ps["inline_list_field"], name=field), txt, re.M):
        vals += [x.strip().strip('"\'') for x in m.group(1).split(",") if x.strip()]
    return sorted(set(vals))


def _area_fresh(area, run_id):
    cb = F["codebase_frontmatter"]
    rel = fill(cb["file"], area=area)
    mp = rp(rel)
    if not os.path.isfile(mp):
        rec = None
        if run_id:
            p0 = cb["p0_record"]
            h = read(rp(fill(p0["file"], run_id=run_id)))
            pat = fill(p0["pattern"], area=re.escape(area), values="|".join(p0["values"]))
            m = re.search(pat, h, re.M)
            rec = m.group(1) if m else None
        if rec:
            return True, "no map for '%s'; HANDOFF records p0-record = %s" % (area, rec)
        return False, "no codebase map at %s and no p0-record in HANDOFF" % rel
    fm = _frontmatter(mp)
    if not fm:
        return False, "%s has no front-matter" % rel
    for k in cb["required"]:
        if k not in fm:
            return False, "%s front-matter missing '%s'" % (rel, k)
    paths = fm["paths"] if isinstance(fm["paths"], list) else [fm["paths"]]
    paths = [x for x in paths if str(x).strip()]
    # F-12 (v0.6.3): an empty paths list ran `git log -- ''`, git REFUSED the
    # command, the helper swallowed stderr, and the gate reported fresh — it
    # was not observing "no commits touched the map", it was observing a
    # failed invocation and could not tell the two apart. A gate that cannot
    # run its own check must not report the result of having passed it.
    if not paths:
        return False, ("map '%s' resolves to an EMPTY paths list — the freshness check cannot "
                       "run, and that is not fresh. Front-matter paths take the inline "
                       "[a, b] or block-list form (F-12)" % area)
    if not git("rev-parse", "--verify", "--quiet", "%s^{commit}" % fm["verified_against"]).strip():
        return False, ("map '%s' verified_against %r is not a commit this repo can resolve — "
                       "the freshness check cannot run, and that is not fresh (F-12)"
                       % (area, fm["verified_against"]))
    # F-45 (v0.7.1): the verdict follows the DIFF, not the commit list — a
    # content-neutral merge (normal at every run's end) made a fresh map
    # report stale, and a grounding phase whose delta is routinely nothing
    # teaches its reader that the stamp is a formality. Commits still inform
    # the message; only content decides.
    clean = git("diff", "--quiet", fm["verified_against"], "HEAD", "--", *paths, rc=True)
    out = git("log", "--oneline", "%s..HEAD" % fm["verified_against"], "--", *paths)
    n = len(out.strip().split("\n")) if out.strip() else 0
    if not clean:
        return False, "map '%s' is STALE: content under %s differs since %s (%d commit(s))" % (
            area, paths, fm["verified_against"], n)
    if n:
        return True, "map '%s' is fresh (%d commit(s) touch its paths but the tree is "                      "unchanged — F-45)" % (area, n)
    return True, "map '%s' is fresh" % area


def gate_6(area=None, run_id=None, deps=None, probe=True):
    """(a) codebase-map freshness per FORMATS §6 — git rule, for the areas the
       plan declares (or --area). (b) external-dep freshness per FORMATS §11."""
    msgs, ok = [], True
    areas = [area] if area else (_plan_field_list(run_id, "areas") if run_id else [])
    if deps is None:
        deps = _plan_field_list(run_id, "deps") if run_id else []

    if not areas and not deps and not run_id:
        return False, ["nothing to check: pass --area, --deps or --run. A gate invoked with no "
                       "scope is not a pass."]
    if run_id and not area and not areas:
        ps = F["plan_schema"]
        plan_rel = fill(ps["file"], run_id=run_id)
        if not os.path.isfile(rp(plan_rel)):
            # OBL-PKG-02 / PF-04: a run with no plan is not an empty check — it
            # is the subject-absent case, and an absent subject is never a pass.
            ok = False
            msgs.append("no %s — GATE-6 has nothing to check, and that is not a pass "
                        "(subject-absent, GATES-SPEC v0.5.3)" % plan_rel)
        elif not _parse_plan(rp(plan_rel))["units"]:
            ok = False
            msgs.append("%s parses into no units — GATE-6 cannot resolve areas. A plan the "
                        "schema cannot read is not a plan that declares no areas." % plan_rel)
        else:
            ok = False
            msgs.append("PLAN.md declares no 'areas:' for any unit — GATE-6(a) then has nothing "
                        "to check. Declare the codebase areas each unit touches (FORMATS §6).")

    for a in areas:
        good, why = _area_fresh(a, run_id)
        msgs.append(why)
        if not good:
            ok = False
    for d in deps:
        good, why = _dep_fresh(d, probe=probe)
        msgs.append(why)
        if not good:
            ok = False
    # platform/F-83 (v0.7.5): label declared, never emitted.
    return ok, msgs + _subject_note("GATE-6", len(areas) + len(deps))


# --------------------------------------------------------------------------
# GATE-12 — obligation block at /wow-spec (FORMATS §12, OBL-PKG-01)
# --------------------------------------------------------------------------
def _gap_rows():
    """Parse docs/GAPS.md per formats.json gap_row. Returns (rows, problems).

    A malformed effect cell is a PROBLEM, never a silently non-blocking row —
    the enum is closed (v0.5.6, pilot N3: an unrecognized effect downgrading to
    non-blocking would silently disarm the one row guarding a reinstall)."""
    gr = F["gap_row"]
    path = rp(gr["file"])
    if not os.path.isfile(path):
        # DEV-R9-02 (v0.7.3 R9): a fresh adopter dead-ended here — the refusal
        # named the missing registry and no doc the consumer receives carries
        # the row schema. The message hands over the exact header to paste.
        hdr = "| " + " | ".join(gr["columns"]) + " |"
        sep = "|" + "|".join("---" for _ in gr["columns"]) + "|"
        return None, ["no %s — the obligation registry does not exist; an empty table is a "
                      "valid registry — create the file with exactly this header:\n  %s\n  %s"
                      % (gr["file"], hdr, sep)]
    rows, problems = [], []
    for ln in lines_of(path):
        if not re.match(gr["row_start"], ln):
            continue
        cells = _cells(ln)
        if len(cells) > len(gr["columns"]):
            # F-44 (v0.7.1): zip() silently DISCARDED every cell past the
            # seventh — an unescaped pipe in a citation deleted evidence from
            # the registry the gates read, while the rendered file still
            # showed it. Too-many is as loud as too-few.
            problems.append("gap row has %d cells, schema needs exactly %d: %s — an unescaped "
                            "'|' inside a cell (a pipe in an ev:cmd?) splits the row; escape it "
                            "as \\| so the evidence survives (F-44)"
                            % (len(cells), len(gr["columns"]), cells[0] if cells else ln[:40]))
            continue
        if len(cells) < len(gr["columns"]):
            problems.append("gap row has %d cells, schema needs %d: %s — note %s holds exactly "
                            "ONE table (FORMATS §12): any table whose first cell is id-shaped is "
                            "read as gap rows, so non-obligation tables belong in a sibling "
                            "document (or backtick their ids: a backticked id is a mention)"
                            % (len(cells), len(gr["columns"]),
                               cells[0] if cells else ln[:40], gr["file"]))
            continue
        row = dict(zip(gr["columns"], cells))
        _idp = cells[0].strip().strip("~")
        if _idp.startswith("OBL-") and not re.match(F["ids"]["obligation"], _idp):
            # F-55 (v0.7.2): ids.obligation was wrong (two-digit ceiling, a
            # pilot is at 134) AND unconsumed — an inert-and-wrong declaration
            # is worse than an absent one, because the next author to wire it
            # up reasonably assumes it was true. It is consumed HERE now, so
            # it can never again be wrong in silence.
            problems.append("gap row id %r does not match ids.obligation (%s) — fix the id or "
                            "the pattern; a declared shape the live ids violate is a trap for "
                            "the next consumer (F-55)" % (_idp, F["ids"]["obligation"]))
            continue
        row["open"] = not re.match(gr["discharged_id"], row["id"].strip())
        row["id_plain"] = row["id"].strip().strip("~")
        m = re.match(gr["effect_cell"], row["effect"].strip())
        if not m:
            problems.append("row %s: effect %r is outside the closed vocabulary %s — an "
                            "unrecognized effect FAILS loudly, it is never non-blocking"
                            % (row["id_plain"], row["effect"].strip()[:40], gr["effect_enum"]))
            continue
        row["effect_value"] = m.group(1)
        sm = re.search(gr["scope_parse"], row["effect"])
        row["scope"] = sm.group(1) if sm else "*"
        rows.append(row)
    if not rows and not problems:
        # verifier F9: FR-1's loudness covered only uppercase id-shaped rows.
        # A table whose data rows the schema cannot see at all (lowercase ids,
        # numeric ids), or a registry with no table, must not parse as empty.
        text_lines = [l for l in lines_of(path)]
        seps = [l for l in text_lines if re.match(r"^\|[\s:|-]+\|\s*$", l)]
        pipe_rows = [l for l in text_lines if l.lstrip().startswith("|")
                     and not re.match(r"^\|[\s:|-]+\|\s*$", l)]
        if seps and len(pipe_rows) > len(seps):  # header rows pair 1:1 with separators
            problems.append("%s contains a table with %d data-looking row(s) the gap_row schema "
                            "cannot read — an unreadable registry is never an empty one (F9)"
                            % (F["gap_row"]["file"], len(pipe_rows) - len(seps)))
        elif not seps and any(l.strip() for l in text_lines):
            problems.append("%s has content but no table — FORMATS \u00a712 defines the registry AS "
                            "a table; prose obligations are the failure mode this file exists to "
                            "end (F9)" % F["gap_row"]["file"])
    return rows, problems


def _gap_effects(text):
    """{plain id: (effect value, open?, line)} of every registry row in `text`
    - the minimum of _gap_rows a historical version is compared on. A row the
    schema cannot read (wrong cell count, effect outside the vocabulary) is a
    STATE, (None, None, line), never a skip: the walk carries the row's last
    readable version across it (audit cycle 3, 6.1 and C8). Read through
    _table_scan; of two readable rows with one id the last is kept, except
    that an OPEN row is not displaced by a struck twin (the gate reads the
    open one - ADV-R23-02), and a readable row is not displaced by an
    unreadable one."""
    gr = F["gap_row"]
    out = {}
    lines = text.split("\n")
    rows = [(cells, ln) for _k, cells, _c, _h, ln in _table_scan(lines, with_line=True)]
    rows += [(_cells(ln), ln) for ln in lines if ln.count("|") < 2]   # a line the table walk does not see
    for cells, ln in rows:
        if not re.match(gr["row_start"], ln):
            continue
        rid = cells[0].strip().strip("~")
        m = re.match(gr["effect_cell"], cells[gr["columns"].index("effect")].strip()) \
            if len(cells) == len(gr["columns"]) else None
        if m:
            is_open = not re.match(gr["discharged_id"], cells[0].strip())
            if is_open or not (out.get(rid) or (None, None))[1]:
                out[rid] = (m.group(1), is_open, ln)
        else:
            out.setdefault(rid, (None, None, ln))
    return out


def _unwitnessed_effect_releases():
    """GATE-12's effect-witness walk (FORMATS §12; formats.json
    gap_row.$effect_witness_*_comment hold the history). Returns (refusals,
    notes); what could not be checked is a note, printed on the PASS line.

    Versions graded: the registry as committed just before the rule arrived
    (the parent of the oldest commit in which formats.json gained
    gap_row.effect_witness_rule_marker; HEAD while no commit carries it, so
    the same edits are graded on both sides of the upgrade commit), every
    later registry commit (the newest effect_witness_depth), the worktree.
    The rule, per row, is stated in the loop below. It is built against an
    exhaustive model, tests/model-gate-12.py: change the walk and the model's
    pins change in the same commit."""
    gr = F["gap_row"]
    rel = gr["file"]
    cur_txt = read(rp(rel))
    notes = []
    skip = "effect-witness check %s (prodsim/F-143, ADV-R15b-04)"
    head_txt = git("show", "HEAD:" + rel)
    # ADV-R23-01 (v0.7.8): an EMPTY committed registry is a committed version -
    # `git show` prints nothing for it, and "nothing printed" was read as "not
    # tracked", so a registry committed at zero bytes deleted every open
    # blocking row unseen. Tracked is asked of git, not of the text.
    if not git("rev-parse", "--verify", "-q", "HEAD:" + rel).strip():
        return [], [skip % ("NOT RUN: %s has no committed version — there is no earlier state "
                            "to compare an open row's effect with" % rel)]
    # macOS run 2026-12-04: `git rev-parse --show-toplevel` resolves symlinks
    # and __file__ does not (a temp dir under /var → /private/var; any repo
    # reached through a linked path), so the relative path left the repo, the
    # marker commit was never found and committed releases were not graded.
    fmt_rel = os.path.relpath(os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                            "formats.json")), os.path.realpath(ROOT))
    since = [x for x in git("log", "--format=%H", "-S", gr["effect_witness_rule_marker"],
                            "--", fmt_rel).split("\n") if x.strip()]
    shallow = git("rev-parse", "--is-shallow-repository").strip() == "true"
    if since:
        # the rule's commit itself is graded (a flip made IN the upgrade commit
        # is a flip made under the rule); a root commit has no parent and the
        # baseline is then the empty registry
        base_ref = "%s~1" % since[-1]
        has_parent = bool(git("rev-parse", "--verify", "-q", base_ref + "^{commit}").strip())
        rng = ["%s..HEAD" % base_ref] if has_parent else ["HEAD"]
        shas = [x for x in git("log", "--format=%H", *(rng + ["--", rel])).split("\n") if x.strip()]
    else:
        base_ref, has_parent, shas = "HEAD", True, []
    depth = gr["effect_witness_depth"]
    if len(shas) > depth:
        notes.append(skip % ("INCOMPLETE: only the newest %d of %d registry commits were read "
                             "— an unwitnessed release older than that is not seen"
                             % (depth, len(shas))))
        shas = shas[:depth]
        base_ref, has_parent = "%s~1" % shas[-1], True
    if not since and not shallow:
        notes.append(skip % ("compared the worktree with HEAD only: this rule is installed but "
                             "not committed yet (%s carries it in no commit) — the registry as "
                             "committed BEFORE the rule is the baseline and is not graded, now "
                             "or after the upgrade commit (ADV-R16-05)" % fmt_rel))
    if shallow:
        notes.append(skip % ("INCOMPLETE: this is a SHALLOW clone — %d registry commit(s) "
                             "visible; an effect cell edited in history this clone does not "
                             "hold is not seen. Run GATE-12 on a full clone (`git fetch "
                             "--unshallow`) before relying on this PASS" % len(shas)))
    shas.reverse()                                    # oldest → newest
    base_txt = git("show", "%s:%s" % (base_ref, rel)) if has_parent else ""
    base_lbl = "HEAD" if not since else ("%s~1" % base_ref[:7] if has_parent else
                                         "the repository's first commit")
    versions = [(base_lbl, _gap_effects(base_txt))]
    for s in shas:
        versions.append((s[:7], _gap_effects(git("show", "%s:%s" % (s, rel)))))
    after = _gap_effects(cur_txt)
    if head_txt != cur_txt:
        if shas:                                      # the newest commit read IS HEAD's version
            versions[-1] = ("HEAD", versions[-1][1])
        versions.append(("worktree", after))
    out = []
    for rid in sorted(set(k for _lbl, ver in versions for k in ver)):
        # The rule FORMATS §12 states, per change, on the path the row took:
        #   - every step that LEAVES a witnessed_from value is a release and is
        #     kept, in order (a step off any other value is free and not kept);
        #   - a step that brings the row BACK to a blocking value it left drops
        #     that release and every release after it - the restore, and the
        #     only thing that cancels a release, witnessed or not (PO ruling
        #     2026-12-05 on the model; the limit it accepts is ADV-R19-01);
        #   - each release still kept owes ITS OWN note `effect: <old>→<new>
        #     <date>` + citation in the row AS IT STANDS, so the note of an
        #     earlier ruling stays in the row beside the next one (an identical
        #     earlier note still satisfies an identical later release).
        # v0.7.8, by the model (tests/model-gate-12.py), three PO rules:
        #   1. a version in which the row is unreadable or absent CARRIES its
        #      last readable version - a step is taken between two readable
        #      versions, however many others lie between (a release made
        #      through a mis-celled or deleted row passed unseen);
        #   2. a row that is gone is graded as the row it carries, and an open
        #      blocking row may not be deleted at all (a renamed id is a
        #      deleted row and a new one);
        #   3. a STRUCK version carries the last open one in the same way - a
        #      row struck and un-struck at another value is a step from the
        #      value it had when it was last open. A row that stands struck,
        #      or was struck when it went, is not graded.
        # The first unwitnessed release is the one named, and its restore the
        # one printed (it cancels every later release too); every OTHER release
        # still owed is listed with it, so the notes the refusal prints, all
        # written, end green in one step (ADV-R23-04).
        kept = []                                    # [(old, new, label of the version left)]
        prev = None                                  # (label, effect, line): last readable OPEN version
        struck = False                               # the last readable version is struck
        for lbl, ver in versions:
            cur = ver.get(rid)
            if cur is None or cur[0] is None:
                continue
            struck = not cur[1]
            if struck:
                continue
            if prev is not None and prev[1] != cur[0]:
                back = next((i for i, r in enumerate(kept) if r[0] == cur[0]), None)
                if back is not None:
                    del kept[back:]                  # back at a value it left
                elif prev[1] in gr["witnessed_from"]:
                    kept.append((prev[1], cur[0], prev[0]))
            prev = (lbl, cur[0], cur[2])
        now = after.get(rid)
        if now is not None and now[0] is None:
            continue                                 # unreadable as it stands: the row schema refuses it
        if prev is None or struck:
            continue                                 # never open and readable, or struck
        gone = now is None
        claim = _mask_inline_code(prev[2])

        def _noted(a, b):
            note = re.search(fill(gr["effect_witness"], old=re.escape(a),
                                  new=re.escape(b)), claim)
            return bool(note and _has_evidence(claim[note.end():].split("|")[0]))
        owed_all = [r for r in kept if not _noted(r[0], r[1])]
        owed = owed_all[0] if owed_all else None
        if owed is None:
            if gone and prev[1] in gr["witnessed_from"]:
                out.append("%s row %s: the row is gone from the registry - it was open with effect "
                           "%s at %s. An open blocking row leaves the registry by discharge (strike "
                           "the id, cite the discharge), never by deleting or renaming the line: put "
                           "the row back as it stood, then discharge it if the obligation is met "
                           "(OBL-PKG-38)" % (rel, rid, prev[1], prev[0]))
            continue
        old_eff, eff, base = owed
        out.append("%s row %s: effect changed %s → %s since %s without a witness%s — an "
                   "open row's block is released by discharging the row (strike the id, "
                   "cite the discharge), not by editing its effect cell. If the PO did "
                   "re-classify it, say so IN THE ROW, in plain text (a backticked note is a "
                   "mention): `effect: %s→%s <YYYY-MM-DD>` followed, "
                   "in the same cell, by the ev: citation of the ruling (ev:attest{…}; each "
                   "release owes its own note when the row moved in steps) — the "
                   "row's own evidence citation is not the ruling's, and a later commit to "
                   "the registry does not forgive the release; otherwise restore the "
                   "cell to %s — a restored row is clean again (prodsim/F-143, OBL-PKG-16, "
                   "ADV-R15b-04, ADV-R16-01, ADV-R17-01, ADV-R18-01)%s"
                   % (rel, rid, old_eff, eff, base,
                      " (the row was since removed from the registry: put it back first)" if gone else "",
                      old_eff, eff, old_eff,
                      "" if len(owed_all) < 2 else ". ALSO OWED by this row, each with its own "
                      "citation: " + ", ".join("`effect: %s\u2192%s <YYYY-MM-DD>`" % (r[0], r[1])
                                               for r in owed_all[1:])))
    return out, notes


def gate_12(kind=None, ref=None):
    """Refuse /wow-spec for a NEW FEATURE while a blocks-new-feature-work
    obligation is open. Audit/fix/probe specs are exempt from the block when
    they reference an open blocking obligation — a reference is not a
    discharge: the row stays open until its own discharge condition is met
    (engine/F-129)."""
    gr = F["gap_row"]
    kind = kind or "feature"
    if kind not in gr["spec_kinds"]:
        return False, ["unknown --kind %r (one of %s)" % (kind, "|".join(gr["spec_kinds"]))]
    rows, problems = _gap_rows()
    if rows is None:
        # Subject-absent is never a pass: absence of the registry is not
        # absence of obligations. An EMPTY registry file is a valid pass.
        return False, problems + ["cannot prove no blocking obligations — create the registry "
                                  "(an empty table is a valid registry), and that is not a pass"]
    if problems:
        return False, problems
    released, wnotes = _unwitnessed_effect_releases()
    if released:
        return False, released + wnotes
    # ADV-R15b-04: what the witness check could not read rides every verdict
    sub = wnotes + _subject_note("GATE-12", len(rows))   # platform/F-83 (v0.7.5)
    blocking = [r for r in rows if r["open"] and r["effect_value"] == "blocks-new-feature-work"]
    if not blocking:
        return True, ["no open blocks-new-feature-work obligation (%d open row(s) total)"
                      % sum(1 for r in rows if r["open"])] + sub
    ids = [r["id_plain"] for r in blocking]
    if kind == "feature":
        return False, ["open blocks-new-feature-work obligation(s): %s — new feature work is "
                       "refused until discharged; audit/fix/probe specs referencing the "
                       "obligation (or a remediation spec referencing the defect it repairs) "
                       "are the way through" % ", ".join(ids)]
    if kind == "remediation":
        # F-53 (v0.7.2): repairing a regression a prior run shipped discharges
        # NO blocker, so keying the exemption to blocking rows left only a PO
        # overrule — the route the framework most wants rare. A remediation
        # spec's proof points at the DEFECT RECORD it repairs instead.
        return _remediation_ref_ok(ref)
    if not ref or ref not in ids:
        return False, ["--kind %s is exempt only when it references an open blocking "
                       "obligation: pass --ref with one of %s (engine/F-129)"
                       % (kind, ", ".join(ids))]
    # engine/F-129 + advisor/F-214 (v0.7.7): this line said the spec was
    # "discharging" the obligation — pasted into a spec header as evidence it
    # read as the blocker being gone, and for a probe it was never true.
    return True, ["%s spec references open obligation %s — exempt from the block; the "
                  "obligation stays open until its own discharge condition is met "
                  "(engine/F-129)" % (kind, ref)] + sub


def _remediation_ref_ok(ref):
    """--kind remediation: the ref must be a defect-record id (park, verifier
    finding, plan defect, cannot-validate, or registry row) AND that record
    must exist somewhere durable or in the runs tree — a claim, not a mention
    (backticked occurrences do not count)."""
    if not ref:
        return False, ["--kind remediation requires --ref <defect-record-id> — the park, "
                       "verifier finding, plan defect, CV or registry row this spec repairs "
                       "(F-53)"]
    shapes = ["park", "verifier_finding", "plan_defect", "cannot_validate", "obligation"]
    if not any(re.match(F["ids"][k], ref) for k in shapes):
        return False, ["--ref %r matches no defect-record shape (%s) — a remediation is "
                       "justified by a recorded defect, and this id cannot be one (F-53)"
                       % (ref, ", ".join("ids." + k for k in shapes))]
    homes = [rp(F["gap_row"]["file"])]
    runs_dir = rp(P["runs_dir"]) if "runs_dir" in P else rp("runs")
    for root, _dirs, files in os.walk(runs_dir):
        for fn in files:
            if fn.endswith(".md"):
                homes.append(os.path.join(root, fn))
    for h in homes:
        if not os.path.isfile(h):
            continue
        if re.search(r"(?<![`\w-])" + re.escape(ref) + r"(?![\w-])",
                     "\n".join(_mask_inline_code_doc(read(h)))):
            return True, ["remediation spec repairing recorded defect %s (found in %s) — "
                          "exemption applies (F-53)" % (ref, os.path.relpath(h, ROOT))]
    return False, ["--ref %s resolves to NO recorded defect in runs/ or %s — a remediation "
                   "justified by a record nobody can read is a feature spec wearing a flag "
                   "(F-53)" % (ref, F["gap_row"]["file"])]


# --------------------------------------------------------------------------
# GATE-13 — plan Verify non-vacuity (F-9, pilot #1; their local GATE-12)
# --------------------------------------------------------------------------
def _signed_frozen_rows(plan_rel):
    """prodsim/F-107 (v0.7.5) / DEV-R12-09 (R12b): the task rows a SIGNED plan
    carried at its signing commit, keyed by task id → (verify, nonvac, action).
    None when the plan is unsigned or the signature is not yet committed (an
    uncommitted signature freezes nothing)."""
    # v0.7.7 (engine/F-123 family): every record is read and the freeze is
    # anchored on the OLDEST one's commit — a second `signed:` line listed
    # first must not re-freeze rows amended since G2.
    signed = _signed_records(read(rp(plan_rel)))
    if not signed:
        return None
    intro = _record_baseline(plan_rel, signed)
    signed_txt = git("show", "%s:%s" % (intro, plan_rel)) if intro else ""
    if not signed_txt:
        return None
    import tempfile
    frozen = {}
    with tempfile.NamedTemporaryFile("w", suffix=".md", delete=False) as tf:
        tf.write(signed_txt)
    try:
        for u0 in _parse_plan(tf.name)["units"]:
            for t0 in u0["tasks"]:
                frozen[t0["id"]] = ((t0.get("verify") or "").strip(), (t0.get("nonvac") or "").strip(),
                                    (t0.get("action") or "").strip())
    finally:
        os.unlink(tf.name)
    return frozen


def _marker_tail(t):
    """advisor/F-204 (v0.7.7): the text a task row writes AFTER its `lint-ok:`
    marker(s) — in the Action, Verify or Non-vacuity cell, the same three
    cells for GATE-8 and GATE-13 (they used to read different ones). The
    marker exempts what this text NAMES: a path token or id (GATE-8), an
    idiom key (GATE-13). It no longer exempts the row."""
    marker = F["verify_lint"]["accept_marker"]
    out = []
    for k in ("action", "verify", "nonvac"):
        c = t.get(k) or ""
        if marker in c:
            out.append(c[c.index(marker) + len(marker):])
    return " ".join(out)


def gate_13(run_id=None):
    """A task's Verify command is the sole mechanical arbiter of COMPLETED,
    and GATE-4's scope predicate (invariant_marker) cannot see a markdown task
    row — so the highest-volume checks in the system were the only ones never
    required to be shown failing. Nine inert verifies shipped in one pilot
    run; adversarial review caught six and missed three.

    Two halves: (1) a Non-vacuity cell per task naming a plausible wrong
    answer the Verify rejects, citing something runnable (gate-4's own proof
    rule) or MANUAL; (2) a lint over Verify cells for idioms that each
    shipped a real inert check, accepted only deliberately and visibly via
    the lint-ok marker. Binds while the plan is UNSIGNED: a signed plan is
    frozen, and a retroactive rule would demand exactly the edit the
    framework prohibits."""
    ps = F["plan_schema"]
    vl = F["verify_lint"]
    if not run_id:
        run_id = discover_run()
    if not run_id:
        return False, ["nothing to check: pass --run or create a run. A gate invoked with no "
                       "scope is not a pass."]
    plan_rel = fill(ps["file"], run_id=run_id)
    if not os.path.isfile(rp(plan_rel)):
        return False, ["no %s — GATE-13 has nothing to check, and that is not a pass" % plan_rel]
    signed = _signed_records(read(rp(plan_rel)))
    # prodsim/F-107 (v0.7.5): a signed plan was skipped WHOLE — but P3 step
    # 10 lets a mid-run amendment add or change task rows, and those rows were
    # never at G2, so no lint ever read them (eight amendments, four inert
    # verifies, every amendment commit reporting gate-13 green). Rows signed
    # at G2 stay frozen; rows added or changed since the signing commit are
    # linted, and a signed plan with no such rows says so with a zero subject.
    amended_only = None
    if signed:
        fr = _signed_frozen_rows(plan_rel)
        amended_only = {k: v[:2] for k, v in fr.items()} if fr is not None else {}
    plan = _parse_plan(rp(plan_rel))
    if not plan["units"]:
        return False, ["%s parses into no units — a plan the schema cannot read is not a plan "
                       "with proven verifies" % plan_rel]
    if sum(len(u["tasks"]) for u in plan["units"]) == 0:
        return False, ["%s parses into units but ZERO task rows — GATE-13 cannot lint verifies "
                       "it cannot see; task ids must be fully qualified (%s) (F-13's shape, "
                       "applied here before it applied)" % (plan_rel, F["ids"]["task"])]
    msgs = []
    exempt = ps["task_verify_exempt_marker"]
    nv_name = ps["non_vacuity_column"]
    linted_amended = 0
    for u in plan["units"]:
        if amended_only is not None and not any(
                amended_only.get(t["id"]) != ((t.get("verify") or "").strip(),
                                              (t.get("nonvac") or "").strip())
                for t in u["tasks"]):
            continue   # F-107: no row of this unit changed since signing
        if u["tasks"] and not u.get("nv_header_seen"):
            msgs.append("unit %s's task table has no '%s' column — every Verify states the "
                        "wrong answer it rejects, or the check is only believed to check (F-9)"
                        % (u["id"], nv_name))
        for t in u["tasks"]:
            if amended_only is not None:
                cur = ((t.get("verify") or "").strip(), (t.get("nonvac") or "").strip())
                if amended_only.get(t["id"]) == cur:
                    continue   # F-107: signed at G2 and unchanged since — frozen
                linted_amended += 1
            # DEV-R9-05 (v0.7.3 R9): a row whose cell count disagrees with its
            # header parses into a DIFFERENT table (F-18) — GATE-8 said so
            # while GATE-13, reading the same shifted row at the same G2
            # moment, blamed a healthy Non-vacuity cell under the wrong rule.
            # Same guard, same wording, then stop reading the broken row.
            if t.get("header_n") and t.get("cells_n") != t["header_n"]:
                msgs.append("task %s: %d columns expected, %d found — an unescaped '|' in a "
                            "cell (a shell pipe?). Escape it as \\| or route the command "
                            "through a file (F-18); GATE-13 reads no cell of a shifted row"
                            % (t["id"], t["header_n"], t["cells_n"]))
                continue
            nv = (t.get("nonvac") or "").strip()
            ver = (t.get("verify") or "").strip()
            if u.get("nv_header_seen"):
                if not nv:
                    msgs.append("task %s has an empty %s cell — name the plausible wrong answer "
                                "its Verify rejects, or mark it %s" % (t["id"], nv_name, exempt))
                elif nv != exempt:
                    if not (re.search(F["evidence"]["any"], nv) or _proof_paths(nv)[0]):
                        # prodsim/F-128 (v0.7.7): the shared resolver, as in gate-4.
                        msgs.append("task %s %s cell cites nothing runnable: '%s' — a proof "
                                    "names an ev: citation or an existing file (gate-4's rule; "
                                    "paths are repo-root-relative and are also tried at the "
                                    "archive/resolved rewrite, prodsim/F-134, prodsim/F-128)"
                                    % (t["id"], nv_name, nv[:60]))
            # advisor/F-204 (v0.7.7): the marker accepts the idiom it NAMES
            # (`lint-ok: <idiom-key> — <reason>`), not every idiom of the cell.
            marker_tail = _marker_tail(t)
            has_marker = vl["accept_marker"] in " ".join(
                (t.get(k) or "") for k in ("action", "verify", "nonvac"))
            for idiom, pat in vl["idioms"].items():
                if idiom.startswith("$"):
                    continue
                marker_ok = idiom in marker_tail
                unnamed = (" — the row carries '%s' and does not name this idiom's key after it: "
                           "the marker accepts only the idiom it names (advisor/F-204)"
                           % vl["accept_marker"]) if has_marker else ""
                if re.search(pat, ver) and not marker_ok:
                    if idiom == "credential-default-expansion":
                        # platform/F-69 (v0.7.3): not vacuity — disclosure. A
                        # default-substitution of a credential-named variable
                        # returns the VALUE when set, which is the state a
                        # residue probe exists to detect.
                        msgs.append("task %s Verify expands a credential-named variable in a "
                                    "default-substitution form reaching echo/printf: %r — when "
                                    "the variable IS set this prints its value into a committed, "
                                    "gate-swept document. Safe forms: ${V+word} or ${#V}. Or "
                                    "accept deliberately and visibly with '%s %s — <reason>' "
                                    "(platform/F-69)%s"
                                    % (t["id"], ver[:60], vl["accept_marker"], idiom, unnamed))
                        continue
                    msgs.append("task %s Verify matches inert idiom '%s' (each of these shipped "
                                "a real vacuous check in pilot #1): %r — fix it, or accept THIS "
                                "idiom deliberately and visibly with '%s %s — <reason>' (F-9)%s"
                                % (t["id"], idiom, ver[:60], vl["accept_marker"], idiom, unnamed))
    n = sum(len(u["tasks"]) for u in plan["units"])
    if amended_only is not None:
        note = ["plan is signed — rows signed at G2 are frozen; %d row(s) added or changed "
                "since the signing commit were linted (prodsim/F-107)%s"
                % (linted_amended, "" if linted_amended else " — signed, nothing amended")]
        if not msgs:
            return True, note + _subject_note("GATE-13", linted_amended)
        return False, msgs + note + _subject_note("GATE-13", linted_amended)
    if not msgs:
        return True, ["no inert idioms; non-vacuity statements present"] + \
            _subject_note("GATE-13", n)
    return False, msgs + _subject_note("GATE-13", n)


# --------------------------------------------------------------------------
# GATE-14 — personal data in staged run evidence (frisbii PII composition)
# --------------------------------------------------------------------------
def _pii_field_hit(ps, pats, line):
    """The first personal-data field POPULATED on this line, or None.

    platform/F-108 + engine/F-158 (v0.7.7): the scan was a bare substring
    match on the key and looked at nothing of the value, so `unzip: yes`,
    `MIMIR_ADDRESS: ${{ vars.X }}`, `ip_address: 10.0.0.1` and a scratch
    committer on a reserved domain were all refused as third-party data, and
    the only exit was the FILE-wide marker — which stops the scan for every
    other line of the file. The gate stays a heuristic that errs toward
    catching: long field names keep the substring match (it is what catches
    `billing_address`, `emailAddress`, `telephone`); only
      - a SHORT name (pii_scan.segment_start_fields) sitting inside a
        lowercase word (`unzip`, `gzip`, `adobe`) is not a key, and
      - a value that cannot be personal data (pii_scan.value_exemptions: a
        variable/template reference, an address on a reserved TLD, a network
        address in an `address` field) is not a populated field."""
    for fld, pat in pats:
        for m in pat.finditer(line):
            s = m.start(1)
            if fld in ps["segment_start_fields"] and s > 0 \
                    and re.match(ps["inside_lowercase_word"], line[s - 1:s + 1]):
                continue
            vm = re.match(ps["value_token"], line[m.end() - 1:])
            token = vm.group(0) if vm else ""
            if any((ex["fields"] == "*" or fld in ex["fields"])
                   and re.search(ex["pattern"], token) for ex in ps["value_exemptions"]):
                continue
            return fld
    return None


def gate_14(paths=None, staged=False):
    """Two correct rules composed into committing 159 third-party customer
    records with every gate green: capture-the-response-whole (evidence
    discipline) + a legitimately widened spec scope. The framework had a rule
    about what must be captured and none about what may be COMMITTED.

    Scans staged files under a run's evidence path for populated
    personal-data field names. Heuristic by design — the visible escape
    markers (`pii-ok-line: <reason>` for one line, `pii-ok: <reason>` for a
    whole deliberate capture) make an exception possible and visible, and
    P3's declared-trim convention keeps a scrubbed capture honest about
    having been trimmed."""
    ps = F["pii_scan"]
    if staged:
        paths = staged_files()
    if paths is None:
        return False, ["gate-14 needs --staged or --paths: a gate invoked with no scope is "
                       "not a pass"]
    pats = [(fld, re.compile(ps["field_pattern"].replace("{field}", re.escape(fld))))
            for fld in ps["field_names"]]
    msgs, in_scope = [], 0
    named_notes = []
    if not staged:
        # prodsim/F-142 + prodsim/F-133 (v0.7.7): a named path that does not
        # exist, or lies outside the evidence globs the scan reads, was
        # skipped in silence and the gate passed on zero.
        paths, named_notes, refusals = _named_paths(
            "gate-14", paths,
            lambda q: None if any(fnmatch.fnmatch(q, g) for g in ps["paths"])
            else "outside pii_scan.paths: %s" % ", ".join(ps["paths"]), refuse_zero=False)
        if refusals:
            return False, refusals + named_notes
    for p in paths:
        if not any(fnmatch.fnmatch(p, g) for g in ps["paths"]):
            continue
        in_scope += 1
        txt = read_staged(p) if staged else read(rp(p))
        if not txt:
            continue
        if ps["accept_marker"] in txt:
            continue
        for i, line in enumerate(txt.split("\n"), 1):
            if ps["accept_line_marker"] in line:
                continue
            fld = _pii_field_hit(ps, pats, line)
            if fld:
                msgs.append("%s:%d populated personal-data field '%s' in run evidence — "
                            "third-party data does not land in git by default. Scrub it "
                            "(record the trim, P3). If THIS line is not personal data, put "
                            "'%s <reason>' on the line (it exempts that line only); "
                            "'%s <reason>' still admits a deliberate capture, visibly, by "
                            "exempting the whole FILE — every other line of it stops being "
                            "scanned (platform/F-108, engine/F-158)"
                            % (p, i, fld, ps["accept_line_marker"], ps["accept_marker"]))
    return (len(msgs) == 0), msgs + named_notes + _subject_note("GATE-14", in_scope)


# --------------------------------------------------------------------------
# GATE-15 — agent-report hand-back (v0.7.5: the ORCH is a router, not a reader)
# --------------------------------------------------------------------------
def _blank_html_comments(t):
    """ADV-R13-13 (v0.7.5 R13b): a `<!-- … -->` block renders as nothing and
    is a mention channel like a fence; blanked with line structure kept."""
    out, inside = [], False
    for ln in t.split("\n"):
        cur = ln
        if not inside:
            if "<!--" in cur and "-->" not in cur[cur.index("<!--"):]:
                inside = True
                out.append(cur[:cur.index("<!--")])
                continue
            out.append(re.sub(r"<!--.*?-->", "", cur))
        else:
            if "-->" in cur:
                inside = False
                out.append(cur[cur.index("-->") + 3:])
            else:
                out.append("")
    return "\n".join(out)


def _named_paths(gate, paths, dropped_by=None, refuse_zero=True):
    """engine/F-125 + prodsim/F-133 + prodsim/F-142 (v0.7.7): the paths a
    --paths call NAMED, partitioned. Returns (graded, notes, refusals):
    a named path that is not a file is a refusal; one the gate's own scope
    rule drops (`dropped_by(p)` returns the rule's name) is NAMED in a note;
    and a call that graded none of the files it named is a refusal — an
    explicit request judged on nothing is not a pass (`refuse_zero=False`
    for GATE-14, whose "non-evidence paths are out of scope" is a designed
    answer: the drop is named and the VACUOUS subject line stands). Hooks
    never come here (they call --staged; a staged deletion is the index's
    business)."""
    graded, notes, refusals = [], [], []
    if gate not in F["scan_targets"]["named_paths"]["gates"]:
        return list(paths), notes, refusals
    for p in paths:
        if not os.path.isfile(rp(p)):
            refusals.append("%s --paths names %s, which does not exist — a misspelled path is not "
                            "a smaller subject; correct the path or drop it from the call "
                            "(prodsim/F-142)" % (gate, p))
            continue
        why = dropped_by(p) if dropped_by else None
        if why:
            notes.append("note: --paths named %s and %s does NOT grade it (%s) — nothing in this "
                         "result is about that file (prodsim/F-133)" % (p, gate, why))
            continue
        graded.append(p)
    if not graded and not refusals and refuse_zero:
        refusals.append("%s --paths named %d file(s) and graded 0 — an explicit request judged on "
                        "nothing is not a pass; name a file this gate grades (prodsim/F-133, "
                        "engine/F-125)" % (gate, len(paths)))
    return graded, notes, refusals


def _excluded_by(p):
    """The citation_scan_exclude glob that drops `p`, as a reason, or None."""
    for pat in F.get("citation_scan_exclude", []):
        if fnmatch.fnmatch(p, pat):
            return ("citation_scan_exclude '%s'%s"
                    % (pat, " — archived runs are graded under the vocabulary of their time, "
                            "platform/F-65" if fnmatch.fnmatch(
                                p, F["runs_layout"]["archive_dir"].rstrip("/") + "/*") else ""))
    return None


def _run_of_path(p):
    """The run id a report path lives under (active or archived), or None."""
    q = os.path.normpath(p).replace(os.sep, "/")
    for base in (F["runs_layout"]["archive_dir"], P["runs_dir"]):
        base = base.rstrip("/") + "/"
        i = q.find(base) if not q.startswith(base) else 0
        if i == 0 or (i > 0 and q[i - 1] == "/"):
            head = q[i + len(base):].split("/")[0]
            if re.match(F["ids"]["run"], head):
                return head
    return None


def _allocator_scope(p):
    """engine/F-130 (v0.7.7): what a report can ALLOCATE, read from its path —
    {segment, role, families, row_ref, run} (handback.allocator_scope). A path
    matching no entry has segment/role None: only the run rule applies."""
    sc = F["handback"]["allocator_scope"]
    q = os.path.normpath(p).replace(os.sep, "/")
    out = {"segment": None, "role": None, "families": None, "row_ref": False,
           "row_ref_own": False, "run": _run_of_path(p)}
    for ent in sc["reports"]:
        m = re.search(ent["file"], q)
        if m:
            out["segment"] = fill(ent["segment"], **{"1": m.group(1)}) if m.groups() else ent["segment"]
            out["role"] = ent["role"]
            out["families"] = set(sc["role_families"][ent["role"]])
            out["row_ref"] = ent["role"] in sc["row_head_is_reference"]
            # ADV-R15a-03 (R15b): only the listed CITING delegates tabulate ids
            # of their own segment as references (a walk / reconciliation table).
            base = os.path.basename(q)
            out["row_ref_own"] = out["row_ref"] and any(
                fnmatch.fnmatch(base, fill(F["handback"]["delegate_role_file"], role=r))
                for r in sc["row_head_is_reference_own_segment"])
            break
    return out


def _id_segment(id_):
    """The allocator segment of a segmented id (U<n> / AM<nn> / ORCH), or None."""
    m = re.search(fill(F["handback"]["allocator_scope"]["id_segment"],
                       segment=F["ids"]["allocator_segment"]), id_)
    return m.group(1) if m else None


def _allocated_here(scope, id_, family, is_row=False):
    """Is a line-head occurrence of `id_` in this report a DEFINITION — an id
    the report could have allocated? Run, then segment, then role, then the
    row rule (handback.allocator_scope.$comment)."""
    if family == "cannot_validate" and scope["run"]:
        if not id_.startswith("CV-%s-" % scope["run"]):
            return False
    if scope["role"] is None:
        return True
    if family not in scope["families"]:
        return False
    seg = _id_segment(id_)
    if is_row and scope["row_ref"]:
        # advisor/F-212: a delegate's table carries the walked id whole in its
        # first cell — a reference. ADV-R15a-03 (R15b): that was true of every
        # row, so a reviewer's OWN `VF-ORCH-<nn>` in its findings table passed
        # with `ids: none`. An own-segment id of a family the role allocates is
        # a definition at a row head too, except in the citing delegates'
        # files (row_head_is_reference_own_segment).
        return seg is not None and seg == scope["segment"] and not scope["row_ref_own"]
    return seg is None or seg == scope["segment"]


def _sibling_allocates(p, id_):
    """ADV-R16-06 (R16b): does ANOTHER report in `p`'s directory name `id_` on
    an `ids:` line (escrow.cv_record_field — the line that says what a report
    allocates)? Fenced text is not read. Used for the shared ORCH segment,
    where the segment cannot say which delegate file allocated an id."""
    d = os.path.dirname(rp(p))
    pat = re.compile(fill(F["escrow"]["cv_record_field"], id=re.escape(id_)), re.M)
    me = os.path.basename(p)
    try:
        names = sorted(os.listdir(d))
    except OSError:
        return False
    for n in names:
        if n == me or not n.endswith(".md"):
            continue
        if pat.search(_strip_fenced_blocks(read(os.path.join(d, n)))):
            return True
    return False


def _handback_targets(hb, paths, run_id, p5):
    """The files GATE-15 grades: --paths as named; --run the named run's
    `handback.files` (ARCHIVED: graded from the archive at --p5 — the publish
    sweep is the one that runs after P5 step 3 moved it, DEV-R13-13 — and
    exempt otherwise, platform/F-65); unscoped, every active run's.
    v0.7.7 (advisor/F-210, prodsim/F-135): `handback.delegate_files` are
    partitioned by _delegate_partition — returned as the 4th value is the
    list of delegate-shaped files that carry no hand-back and are NOT graded."""
    if paths:
        return list(paths), None, False, []
    globs = list(hb["files"])
    dglobs = list(hb["delegate_files"])
    if run_id:
        rdir = rp(P["runs_dir"], run_id)
        if not os.path.isdir(rdir):
            adir = os.path.join(rp(F["runs_layout"]["archive_dir"]), run_id)
            if os.path.isdir(adir):
                if p5:
                    arch = os.path.relpath(F["runs_layout"]["archive_dir"], P["runs_dir"])
                    globs = [g.replace("*/", "%s/%s/" % (arch, run_id), 1) for g in globs]
                    dglobs = [g.replace("*/", "%s/%s/" % (arch, run_id), 1) for g in dglobs]
                    graded, ungraded = _delegate_partition(hb, matching_docs(dglobs))
                    return sorted(set(matching_docs(globs) + graded)), None, True, ungraded
                return [], ["--run %s is ARCHIVED — graded at its last sweep before archival and "
                            "at its own `sweep --p5 --run` (platform/F-65, DEV-R13-13); nothing "
                            "to check outside --p5" % run_id], False, []
            return None, ["--run %s names no directory under %s/ — a scan over a missing run "
                          "judges nothing, and that is not a pass (ADV-R9-06)"
                          % (run_id, P["runs_dir"])], False, []
        globs = [g.replace("*/", run_id + "/", 1) for g in globs]
        dglobs = [g.replace("*/", run_id + "/", 1) for g in dglobs]
    graded, ungraded = _delegate_partition(hb, [d for d in matching_docs(dglobs) if not excluded(d)])
    return sorted(set(matching_docs(globs) + graded)), None, False, ungraded


def _delegate_partition(hb, cands):
    """advisor/F-210 + advisor/F-213 + prodsim/F-135 (v0.7.7): GATE-15 graded
    `orch/<role>-*.md` for eight listed role words only — a hand-backed
    delegate report under any other word (`precedent-1.md`, `orchclass-2.md`,
    `review-1.md`: 14 of 20 in one run) was never graded and the subject count
    did not say so. A file under the delegate home is a delegate REPORT when
    its name carries a listed role (it must open with a hand-back) or when it
    carries a hand-back heading or a near-miss of one (it claims to be one);
    anything else is an ORCH record — not graded, returned to be NAMED."""
    head_re = re.compile(hb["heading_pattern"], re.I)
    near_re = re.compile(hb["heading_near_miss"], re.I)
    graded, ungraded = [], []
    for p in cands:
        base = os.path.basename(p)
        if any(fnmatch.fnmatch(base, fill(hb["delegate_role_file"], role=r))
               for r in hb["delegate_roles"]):
            graded.append(p)
            continue
        if not os.path.isfile(rp(p)):
            continue
        clean = _blank_html_comments(_strip_fenced_blocks(read(rp(p)))).split("\n")
        # ADV-R15a-09 (R15b): a NEAR-MISS anywhere claimed the file — an ORCH
        # record with a `### Hand-back review notes` heading deep in its body
        # was refused for having no hand-back. The exact heading claims the
        # file wherever it stands (it is then graded, position included); a
        # near-miss claims it only where a hand-back may open
        # (must_start_within_lines).
        # Counted on the fence-blanked lines: status.mjs (handbacksOf) applies
        # the same rule to the same text.
        near = next((i for i, ln in enumerate(clean) if near_re.match(ln)), None)
        if any(head_re.match(ln) for ln in clean) or (
                near is not None
                and _handback_position(clean, near) < hb["must_start_within_lines"]):
            graded.append(p)
        else:
            ungraded.append(p)
    return graded, ungraded


def _handback_section(raw_lines, hb):
    """Locate the hand-back on text with fences and HTML comments blanked
    (ADV-R13-13); position counts NON-BLANK lines after a leading front-matter
    block (ADV-R13-12); the section ends at the next heading (ATX or setext)
    or at the first blank line not followed by another field or list line
    (DEV-R13-01 — the conventional report shape puts a table right after the
    fields). Returns (start_index, end_index, near_miss_line) on the RAW lines;
    start is None when there is no heading."""
    clean = _blank_html_comments(_strip_fenced_blocks("\n".join(raw_lines))).split("\n")
    head_re = re.compile(hb["heading_pattern"], re.I)
    near_re = re.compile(hb["heading_near_miss"], re.I)
    start = next((i for i, ln in enumerate(clean) if head_re.match(ln)), None)
    near = next((i for i, ln in enumerate(clean) if near_re.match(ln)), None) if start is None else None
    if start is None:
        return None, None, near
    field_re = re.compile(fill(hb["field_pattern"], name="[a-z-]+"), re.I)
    list_re = re.compile(r"^\s*(?:[-*]\s+|[0-9]+\.\s+)")
    end = len(raw_lines)
    i = start + 1
    while i < len(raw_lines):
        ln = raw_lines[i]
        if re.match(r"^#{1,6}\s", ln):
            end = i
            break
        if i + 1 < len(raw_lines) and ln.strip() and re.match(r"^\s{0,3}(=+|-+)\s*$", raw_lines[i + 1]):
            end = i   # setext heading: its text line is not part of the section
            break
        if not ln.strip():
            nxt = next((raw_lines[j] for j in range(i + 1, len(raw_lines)) if raw_lines[j].strip()), None)
            if nxt is None or not (field_re.match(nxt) or list_re.match(nxt)):
                end = i
                break
        i += 1
    return start, end, None


def _handback_position(raw_lines, start):
    """Non-blank lines above the heading, a leading `---` front-matter block
    counted as none (ADV-R13-12)."""
    i = 0
    if raw_lines and raw_lines[0].strip() == "---":
        j = next((k for k in range(1, len(raw_lines)) if raw_lines[k].strip() == "---"), None)
        if j is not None and j < start:
            i = j + 1
    return sum(1 for ln in raw_lines[i:start] if ln.strip())


def gate_15(paths=None, run_id=None, p5=False):
    """v0.7.5 (PO trait, router-not-reader): the ORCH consumes an agent's
    report through a BOUNDED hand-back section — verdict, ids, pointers,
    parked — and never reads the body; evidence and pastes live below for the
    verifier. A report without the section, over the bound, missing a field,
    or carrying a paste in it is refused. R13b: the hand-back must also be
    FAITHFUL to the rows beneath it (ADV-R13-01, DEV-R13-03): every id the
    body defines is in `ids:`, every id `ids:` names is in the body, a FAIL
    grade or a FAILED/BLOCKED/PARKED status row is named in `verdict:`; the
    bound is bytes as well as lines (ADV-R13-02); field values are read, not
    only their presence (ADV-R13-04). Scope: the named run's reports and
    delegate files; with no --run, every active run's; --paths names files
    directly (the agent's self-check)."""
    hb = F["handback"]
    msgs = []
    targets, note, from_archive, ungraded = _handback_targets(hb, paths, run_id, p5)
    if targets is None:
        return False, note
    if note:
        return True, note + _subject_note("GATE-15", 0)
    named_notes = []
    if paths:
        # engine/F-125 (v0.7.7): a NAMED path is graded wherever it lives — a
        # P5 delegate's report is under runs/archive/ and its self-check
        # dropped it and passed on zero; a named path that does not exist is
        # refused (prodsim/F-142).
        targets, named_notes, refusals = _named_paths("gate-15", targets)
        msgs.extend(refusals)
        from_archive = True
    scanned = 0
    fam = {k: re.compile(F["ids_expanded"][k].strip("^$")) for k in hb["id_families"]}
    any_id = re.compile(r"(?<![\w-])(" + "|".join(v.pattern for v in fam.values()) + r")(?![\w-])")
    idish = re.compile(hb["id_shaped_token"])
    defn = re.compile(r"^\s*(?:#{1,6}\s+|[-*]\s+|[0-9]+\.\s+|(\|)\s*)[*_`]*(" +
                      "|".join(v.pattern for v in fam.values()) + r")(?![\w-])")
    vcols = [c.lower() for c in F["status_vocab"]["verdict_columns"]]
    scols = [c.lower() for c in F["status_vocab"]["status_columns"]]
    fail_verdict = hb["verdict_must_name"]["verdict"]
    fail_status = hb["verdict_must_name"]["status"]
    empty = hb["empty_value"]
    for p in targets:
        if (excluded(p) and not from_archive) or not os.path.isfile(rp(p)):
            continue
        scanned += 1
        lines = lines_of(rp(p))
        start, end, near = _handback_section(lines, hb)
        if start is None:
            msgs.append("%s has no `## %s` section%s — the ORCH reads an agent report THROUGH its "
                        "hand-back (%s), never the body; open the report with one, ≤%d lines "
                        "(FORMATS §4, v0.7.5 router-not-reader)"
                        % (p, hb["heading"],
                           " (line %d `%s` resembles one but does not match `%s`)"
                           % (near + 1, lines[near].strip(), hb["heading_pattern"]) if near is not None else "",
                           " · ".join(hb["required_fields"]), hb["max_lines"]))
            continue
        above = _handback_position(lines, start)
        if above >= hb["must_start_within_lines"]:
            msgs.append("%s:%d `## %s` is not at the top — %d non-blank line(s) precede it and at most %d "
                        "may (a title line; front matter does not count), so the ORCH reads nothing "
                        "before it" % (p, start + 1, hb["heading"], above, hb["must_start_within_lines"] - 1))
        body = lines[start + 1:end]
        content = [ln for ln in body if ln.strip()]
        if len(content) > hb["max_lines"]:
            msgs.append("%s hand-back is %d non-blank line(s), over the %d-line bound — a hand-back "
                        "is a summary the ORCH can afford to read; the material belongs below it, "
                        "after a blank line or under a heading"
                        % (p, len(content), hb["max_lines"]))
        nbytes = len("\n".join(body).encode("utf-8"))
        if nbytes > hb["max_chars"]:
            msgs.append("%s hand-back is %d bytes, over the %d-byte bound — twenty long lines are a "
                        "body with a heading on it (ADV-R13-02)" % (p, nbytes, hb["max_chars"]))
        if any(_FENCE_OPEN.match(ln) for ln in body):
            msgs.append("%s hand-back carries a fenced block — pastes and evidence live in the body, "
                        "below the hand-back; the ORCH must not have to read a paste to route"
                        % p)
        # ADV-R13-03 (indented code as a paste) is unreachable here by
        # construction since the DEV-R13-01 end rule: an indented block needs a
        # blank line before it, and a blank line not followed by a field or
        # list line ENDS the section — the paste is body, below the hand-back.
        values = {}
        for fld in hb["required_fields"]:
            fp = re.compile(fill(hb["field_pattern"], name=re.escape(fld)) + r"\s*(.*)$", re.I)
            hit = next((fp.match(ln) for ln in body if fp.match(ln)), None)
            if hit is None:
                msgs.append("%s hand-back has no `%s:` line (write `%s: %s` when there is "
                            "nothing) — the ORCH routes on these four fields and reads no other"
                            % (p, fld, fld, empty))
                continue
            val = hit.group(1).strip().strip("*_ ").strip()
            values[fld] = val
            if not val:
                msgs.append("%s hand-back `%s:` is empty — write `%s: %s` when there is nothing "
                            "(ADV-R13-04)" % (p, fld, fld, empty))
        # ADV-R13-04: ids and parked are id lists or `none`, not prose
        for fld, fams in (("ids", list(fam)), ("parked", hb["parked_families"])):
            val = values.get(fld)
            if not val or val.lower() == empty:
                continue
            toks = [m_.group(0) for m_ in any_id.finditer(val)]
            ok_fams = [k for k in fams if any(fam[k].fullmatch(t) for t in toks)]
            bad = [m_.group(0) for m_ in idish.finditer(val)
                   if not any(v.fullmatch(m_.group(0)) for v in fam.values())]
            if not ok_fams:
                msgs.append("%s hand-back `%s:` names no %s id (%s) — write `%s: %s` or the full ids "
                            "(ADV-R13-04)" % (p, fld, "/".join(fams), val[:60], fld, empty))
            if bad:
                msgs.append("%s hand-back `%s:` carries id-shaped token(s) that match no id family: %s "
                            "— shorthands and placeholders are not ids (ADV-R13-04)"
                            % (p, fld, ", ".join(sorted(set(bad)))))
        # ADV-R13-01 / DEV-R13-03: fidelity to the rows beneath
        rest = _claim_text("\n".join(lines[end:]))
        # rows that sit INSIDE the section (no blank line before a table) are
        # still rows: definitions and grade/status cells are scanned from the
        # heading down, while "listed id occurs in the body" reads below the
        # section only (else the ids: line satisfies itself).
        below_heading = _claim_text("\n".join(lines[start + 1:]))
        # engine/F-130 + engine/F-138 + advisor/F-212 (v0.7.7): a line-head id
        # is a DEFINITION only when this report could have allocated it — its
        # run, segment and family are the report's own, read from the path
        # (handback.allocator_scope); anything else at a line head is a
        # citation and `ids: none` over it is the truthful value.
        scope = _allocator_scope(p)
        if scope["run"]:
            for cv_, how_ in _foreign_cv_records("\n".join(lines), scope["run"]):
                msgs.append(_foreign_cv_message(p, cv_, how_, scope["run"]))
        defined, row_only = set(), {}
        for ln in below_heading.split("\n"):
            m = defn.match(ln)
            if not m:
                continue
            id_ = m.group(2)
            family = next((k for k, v in fam.items() if v.fullmatch(id_)), None)
            if _allocated_here(scope, id_, family, is_row=bool(m.group(1))):
                defined.add(id_)
                row_only[id_] = row_only.get(id_, True) and bool(m.group(1))
        listed = (set(m_.group(0) for m_ in any_id.finditer(values.get("ids", "")))
                  if values.get("ids", "").lower() != empty else set())
        # ADV-R16-06 (R16b): every delegate file shares the ONE `ORCH` segment,
        # so "own segment" does not say WHICH delegate allocated a `VF-ORCH-<nn>`
        # — a reviewer or a later classifier that TABULATED classify-1's id was
        # told to list it, and listing it (a second allocator) passed. Decided
        # from the files: an id this report carries only at TABLE-ROW heads and
        # does not list is a reference when another report beside it (the run's
        # other `orch/` files) names it on its own `ids:` line — that report is
        # the allocator. A list-item / heading head stays a definition, and a
        # tabulated id nobody else allocates stays this report's (ADV-R15a-03).
        if scope["role"] in F["handback"]["allocator_scope"]["row_head_is_reference"]:
            for i_ in sorted(i for i in defined - listed if row_only.get(i)):
                if _sibling_allocates(p, i_):
                    defined.discard(i_)
        for i_ in sorted(defined - listed):
            msgs.append("%s body defines %s and the hand-back `ids:` does not name it — the ORCH "
                        "routes on `ids:` and never sees the body; every id this report allocates "
                        "goes there (ADV-R13-01); an id of another unit, run or role at a line head "
                        "is read as a citation and is not asked for (engine/F-130), and neither is "
                        "a table row carrying an id that another report beside this one names on "
                        "its `ids:` line (ADV-R16-06)" % (p, i_))
        body_text = rest
        for i_ in sorted(listed):
            if not re.search(r"(?<![\w-])%s(?![\w-])" % re.escape(i_), body_text):
                msgs.append("%s hand-back `ids:` names %s and the body never carries it — a hand-back "
                            "summarises the rows below it, it does not allocate (ADV-R13-01)" % (p, i_))
        verdict = values.get("verdict", "")
        need = set()
        for kind, cells, colmap, header in _table_scan(below_heading.split("\n")):
            if kind != "row":
                continue
            for c in colmap:
                if c in vcols:
                    cell = cells[colmap[c]].strip("*_` ") if colmap[c] < len(cells) else ""
                    for w in fail_verdict:
                        if cell.split(" ")[0] == w:
                            need.add(w)
                if c in scols:
                    cell = cells[colmap[c]].strip("*_` ") if colmap[c] < len(cells) else ""
                    for w in fail_status:
                        if re.match(r"^%s\b" % w, cell):
                            need.add(w)
        for w in sorted(need):
            if not re.search(r"(?<![\w-])%s(?![\w-])" % re.escape(w), verdict):
                msgs.append("%s body carries a %s row and the hand-back `verdict:` (%s) does not say %s — "
                            "a hand-back that contradicts its rows routes the ORCH wrong (ADV-R13-01, "
                            "DEV-R13-03)" % (p, w, verdict[:60] or "empty", w))
    tail = named_notes + _subject_note("GATE-15", scanned)
    if ungraded:
        # advisor/F-210 / prodsim/F-135: an ungraded delegate-shaped file is
        # VISIBLE — on a `subject:` line, so `sweep --summary` keeps it.
        tail.append("subject: %d file(s) under the delegate home carry no hand-back and were NOT "
                    "graded: %s%s — an ORCH record needs none; a delegate's report opens with "
                    "`## %s` (then it is graded whatever its role word), FORMATS §9/§14 "
                    "(advisor/F-210, prodsim/F-135)"
                    % (len(ungraded), ", ".join(ungraded[:8]),
                       " … (+%d)" % (len(ungraded) - 8) if len(ungraded) > 8 else "",
                       hb["heading"]))
    return (len(msgs) == 0), msgs + tail


# --------------------------------------------------------------------------
# GATE-7 — P5 sweep
# --------------------------------------------------------------------------
def _quick_stub_age_days(slug, note):
    """prodsim/F-114 (v0.7.5): stub age was read from the NOTE's mtime, which
    a fresh clone or checkout resets to now — so on exactly the machine most
    likely to run GC (a new checkout, a CI runner) every stale stub read as 0
    days old and went unlisted. The directory name carries the stub's date
    (YYMMDD, the ids anatomy); that is the age LANES means. mtime is the
    fallback only when the slug carries no parseable date."""
    dm = re.match(r"^(\d{2})(\d{2})(\d{2})-", slug)
    if dm and 1 <= int(dm.group(2)) <= 12 and 1 <= int(dm.group(3)) <= 31:
        try:
            born = time.mktime((2000 + int(dm.group(1)), int(dm.group(2)), int(dm.group(3)),
                                0, 0, 0, 0, 0, -1))
            if born <= time.time():   # ADV-R12-12: a date in the future is not a date
                return (time.time() - born) / 86400.0
        except (ValueError, OverflowError):
            pass
    return (time.time() - os.path.getmtime(note)) / 86400.0


def gate_7(p5=False, run_id=None):
    rl = F["runs_layout"]
    msgs = []
    notes_extra = []
    # frisbii S-6 (v0.6.2): archiving moves tracked paths; git tracks no empty
    # directory, so runs/<id>/ can survive EMPTY in the publisher's tree and
    # status derivation lists a phantom active run — visible to exactly one
    # person, reproducible by nobody they ask. A run-id directory holding no
    # files at all is refused. (Predicate is files-on-disk, not git-tracked:
    # a brand-new run before its first commit is real, not phantom.)
    rd = rp(P["runs_dir"])
    if os.path.isdir(rd):
        for entry in sorted(os.listdir(rd)):
            if not re.match(F["ids"]["run"], entry):
                continue
            # frisbii S-6 addendum (v0.6.4): one git question is not enough.
            # Tracked file => a run. No tracked but untracked-unignored file
            # => a run somebody is mid-creating (the reported defect read
            # backwards). Neither => a leftover — and the WORDING must not
            # depend on ignore configuration: never say "commit it" about an
            # ignored path (git add refuses one outright).
            rel = os.path.join(P["runs_dir"], entry)
            tracked = git("ls-files", "--", rel).strip()
            if tracked:
                continue
            unignored = git("ls-files", "--others", "--exclude-standard", "--", rel).strip()
            if unignored:
                continue
            any_untracked = git("ls-files", "--others", "--", rel).strip()
            if any_untracked:
                msgs.append("%s holds only git-IGNORED files — a leftover from archiving, not a "
                            "run; remove the directory (frisbii S-6 addendum)" % rel)
            else:
                msgs.append("%s holds no files at all — a phantom run left by archiving "
                            "(git tracks no empty directory); prune it or status derivation "
                            "reports it active (frisbii S-6)" % rel)
    # F-11 (v0.6.2), at --p5 only: P5 step 5 regenerates permissions
    # DESTRUCTIVELY from the tree it runs in. A run branch behind main would
    # silently drop grants that landed on main through another lane, so the
    # publish is refused until main is merged in (P5 step 0).
    if p5:
        # platform/F-63 (v0.7.2): P5 archived the run DIRECTORY and nothing ever
        # deleted the run's branches — eleven remote and fourteen local refs
        # accumulated over five months in one pilot. A surviving
        # wow/<run-id>/int is a second, MORE discoverable home for content
        # the archive owns (it shows in branch pickers; runs/archive does
        # not). Local refs are graded here; the P5 clause says local AND
        # remote, because an operator who deletes one assumes the other
        # followed and each side is invisible from the other.
        arch = rp(rl["archive_dir"])
        if os.path.isdir(arch):
            archived = [e for e in sorted(os.listdir(arch))
                        if re.match(F["ids"]["run"], e)]
            refs = git("for-each-ref", "--format=%(refname:short)", "refs/heads/wow/")
            for run in archived:
                leaked = [r for r in refs.split("\n")
                          if r.strip().startswith("wow/%s/" % run)]
                if leaked:
                    # prodsim/F-79 (v0.7.4): the module's own convention — count
                    # BEFORE sample — applied to its two silent truncations; a
                    # clipped list with no marker read as complete, and the
                    # omitted ref was `int`, the load-bearing one.
                    msgs.append("run %s is archived but its branch refs survive (%d): %s%s — a "
                                "second home for content the archive owns; delete local and "
                                "remote wow/%s/* after the merge is confirmed (P5 step 3, "
                                "platform/F-63)"
                                % (run, len(leaked), ", ".join(leaked[:4]),
                                   " …" if len(leaked) > 4 else "", run))
        candidates = [cfg().get("main_branch")] if cfg().get("main_branch") \
            else F["branch_patterns"]["main_candidates"]
        main_ref = next((c for c in candidates
                         if c and git("rev-parse", "--verify", "--quiet", c).strip()), None)
        if main_ref is None:
            msgs.append("no published branch found (tried %s) — gate-7 --p5 cannot prove the run "
                        "branch is not behind it, and that is not a pass; set main_branch in "
                        "wow.config.json (F-11)" % ", ".join(candidates))
        elif not git("merge-base", "--is-ancestor", main_ref, "HEAD", rc=True):
            msgs.append("this branch is BEHIND %s — P5 step 5 regenerates permissions from this "
                        "tree and would silently drop grants that landed on %s via another lane; "
                        "merge it in first (P5 step 0, F-11)" % (main_ref, main_ref))
    for base, _dirs, files in os.walk(rp(P["runs_dir"])):
        if rl["jira_queue"] in files:
            p = os.path.join(base, rl["jira_queue"])
            open_items = len(re.findall(rl["open_checkbox"], read(p), re.M))
            if open_items:
                msgs.append("%s has %d unresolved queued op(s)"
                            % (os.path.relpath(p, ROOT), open_items))
    qd = rp(rl["quick_dir"])
    if os.path.isdir(qd):
        for slug in sorted(os.listdir(qd)):
            note = rp(fill(rl["quick"], slug=slug))
            if not os.path.isfile(note):
                continue
            m = re.search(rl["quick_result_section"], read(note), re.M | re.I)
            if (m is None) or (m.group(1).strip() == ""):
                age = _quick_stub_age_days(slug, note)
                if age > rl["quick_stale_days"]:
                    # DEV-R11-09 (platform/F-80's rule at the tool that builds
                    # the candidate list): a stub a registry row CITES is not
                    # a stale stub — the gate once listed it for deletion and
                    # then refused the deletion it had suggested.
                    rel_note = fill(rl["quick"], slug=slug)
                    citing = []
                    for reg in (F["gap_row"]["file"], F["paths"]["requirements"]):
                        for i, ln in enumerate(lines_of(rp(reg)) if os.path.isfile(rp(reg)) else [], 1):
                            if "ev:file{" + rel_note in _mask_inline_code(ln):
                                citing.append("%s:%d" % (reg, i))
                    if citing:
                        notes_extra.append("%s is empty and %.0f days old but CITED by %s — retained, "
                                           "not a stale stub (platform/F-80)" % (rel_note, age, ", ".join(citing[:3])))
                        continue
                    msgs.append("%s has an empty result and is %.0f days old — stale stub, PO "
                                "confirms deletion" % (rel_note, age))
    ad = rp(rl["archive_dir"])
    if os.path.isdir(ad):
        for run in sorted(os.listdir(ad)):
            if os.path.isfile(os.path.join(ad, run, rl["active_marker"])):
                msgs.append("%s/%s is archived but still marked active" % (rl["archive_dir"], run))
    # Obligation escrow (FORMATS §12, OBL-PKG-01): nothing obligation-shaped may
    # live only in the runs/ tree being archived. Every CV id and DEFERRED row
    # in a RUN-REPORT must exist in the durable registry status.mjs reads.
    # OBL-PKG-13 (v0.7.0): the escrow PARSES the registry instead of substring-
    # matching its raw text — a CV id mentioned in another row's prose used to
    # satisfy the escrow with no row existing, and an id the row regex could
    # not read satisfied nothing visibly. Discovery is an INVENTORY scan, so
    # backticked ids in reports ARE found here (mention-vs-claim governs
    # satisfying gates, not discovering debt — fail-safe is seeing more).
    gap_rows, gap_probs = _gap_rows()
    # prodsim/F-87a (v0.7.4): four of five callers discarded the problems the
    # parser computes, and the docstring calls a malformed row LOAD-BEARING —
    # the escrow reading a registry it cannot fully parse must say so.
    # absence stays gate-12's question (an empty tree with no registry is not
    # an escrow failure); a registry that EXISTS and cannot be fully parsed is.
    if gap_rows is not None:
        for gp in gap_probs or []:
            msgs.append("registry problem (escrow reads a registry it cannot fully parse): %s "
                        "(prodsim/F-87)" % gp)
    gap_ids = {r["id_plain"] for r in (gap_rows or [])}
    _row_text = lambda r: " ".join(v for v in r.values() if isinstance(v, str))
    open_row_texts = [_row_text(r) for r in (gap_rows or []) if r["open"]]
    # advisor/F-209 (v0.7.7): the escrow demanded an OPEN row for a DEFERRED
    # cell FOREVER — a deferral discharged after verification (row struck, the
    # discharge ev: joined to its ev cell: the registry's own closing form)
    # could only pass `sweep --p5` by rewriting the verifier's report. The CV
    # arm of this same walk already accepts a struck row (gap_ids holds every
    # row), so one registry row satisfied the escrow for the CV id and failed
    # it for the DEFERRED cell carrying that id. A struck row satisfies when it
    # is EVIDENCED (escrow.discharged_min_citations unmasked ev: citations in
    # its ev cell — creation + discharge — or a PO ruling in Q/A form anywhere
    # in the row: prodsim/F-137's overrule); a struck row with neither is an
    # unevidenced closure, named as such.
    es = F["escrow"]
    def _closed_evidenced(r):
        # ADV-R15a-04 (R15b): counted `ev:` OPENERS — the creation citation
        # pasted twice, or a second `ev:nonsense{}`, read as creation +
        # discharge. Counted now: DISTINCT well-formed citations (evidence.any).
        # ADV-R16-09 (R16b): compared NORMALISED — `ev:commit{ abc1234 }` is
        # the citation `ev:commit{abc1234}` re-spaced, not a second one.
        n_ev = len(set(re.sub(F["evidence"]["citation_edge_space"], "", re.sub(r"\s+", " ", m_.group(0)))
                       for m_ in re.finditer(F["evidence"]["any"], _mask_inline_code(r.get("ev", "")))))
        return (n_ev >= es["discharged_min_citations"]
                or re.search(F["evidence"]["attest_ruling"], _mask_inline_code(_row_text(r))) is not None)
    closed_row_texts = [_row_text(r) for r in (gap_rows or [])
                        if not r["open"] and _closed_evidenced(r)]
    bare_closed_row_texts = [_row_text(r) for r in (gap_rows or [])
                             if not r["open"] and not _closed_evidenced(r)]
    live_row_texts = open_row_texts + closed_row_texts
    # ADV-R15a-04 (R15b): the CV arm took ANY row with the id — a struck row
    # with no discharge evidence satisfied the escrow for the commonest record.
    live_ids = {r["id_plain"] for r in (gap_rows or []) if r["open"] or _closed_evidenced(r)}
    bare_ids = gap_ids - live_ids
    cv_pat = re.compile(F["ids"]["cannot_validate"].strip("^$"))
    cv_tail = _cv_tail()
    cv_short = re.compile(F["ids"]["cannot_validate_short"].strip("^$"))
    at_row = re.compile(F["audit_triggers"]["report_row"], re.M)
    # ADV-R9-07 (v0.7.3 R9): was the ##-only handoff template while status.mjs
    # read #+ — '### audit triggers' derived a hit with no escrow row demanded.
    at_sec = re.compile(fill(F["audit_triggers"]["section_heading"],
                             name=F["audit_triggers"]["report_section"]), re.M | re.I)
    # F-36 (v0.6.4): the old exemption compared a relpath against the TEMPLATE
    # 'runs/archive/{run_id}/' — never true, so every archived run was
    # re-scanned at every future P5 despite P5 step 3 saying nothing in
    # archive is load-bearing. And the walk ignored --run, failing a publish
    # on cannot-validate ids belonging to a DIFFERENT run still mid-flight,
    # whose own G4 had not judged them.
    archive_prefix = os.path.relpath(rp(rl["archive_dir"]), rp(P["runs_dir"]))
    escrow_root = rp(P["runs_dir"], run_id) if run_id else rp(P["runs_dir"])
    runs_walked = 0
    verify_only_dirs = []
    # ADV-R9-06 (v0.7.3 R9): an explicit --run naming a directory that does not
    # exist walked zero runs and EXITED ZERO — the gate's own rule ("a gate
    # invoked with no scope is not a pass", gate-13/14) applied everywhere but
    # here, and the vacuity marker was advisory precisely at publish.
    if run_id is not None and not os.path.isdir(escrow_root):
        if os.path.isdir(os.path.join(rp(rl["archive_dir"]), run_id)):
            if p5:
                # platform/F-77 + prodsim/F-88 (v0.7.4, two pilots
                # independently): P5 step 3 archives the run and step 6 then
                # runs `sweep --p5 --run <id>` — the v0.7.3 refusal made the
                # phase's own documented command fail AFTER every irreversible
                # step, and the workaround pilots invented was un-archive/
                # re-archive around a destructive-adjacent point. At --p5 the
                # named run being archived is the SUCCESS condition of the
                # phase, not an operator error: the escrow GRADES it from the
                # archive (its state changed between the pre-archive sweep and
                # now — a GAPS row struck through at step 3 is exactly what
                # the escrow exists to catch). F-36 stays intact for every
                # run this one does not name, and the non-p5 refusal stays:
                # re-grading old archives outside a publish is unsupported.
                escrow_root = os.path.join(rp(rl["archive_dir"]), run_id)
            else:
                # ADV-R10-09: the run exists — one level down, exactly where
                # P5 filed it. Say so instead of sending the operator hunting.
                msgs.append("--run %s is ARCHIVED (%s/%s) — outside --p5, archived runs are "
                            "exempt from escrow (F-36) and are graded under the vocabulary of "
                            "their time (platform/F-65); at --p5 the named run IS graded from "
                            "the archive (platform/F-77, prodsim/F-88)"
                            % (run_id, rl["archive_dir"], run_id))
        else:
            msgs.append("--run %s names no directory under %s/ — an escrow over a missing "
                        "run judges nothing, and that is not a pass (ADV-R9-06)"
                        % (run_id, P["runs_dir"]))
    # F-37 (v0.6.4): the finding log keeps pace and the write-up document does
    # not — twice, with the first occurrence predicting the second. At publish,
    # every logged F-nn owes a write-up under the upstream dir. Runs ONLY when
    # the log exists: repos without a feedback log carry no burden.
    if p5:
        fbk = F.get("feedback", {})
        log_path = rp(fbk.get("log", ""))
        if fbk and os.path.isfile(log_path):
            wd = rp(fbk["writeups_dir"])
            corpus = ""
            if os.path.isdir(wd):
                for b2, _d2, f2 in os.walk(wd):
                    corpus += " ".join(f2) + " "
                    for fn in f2:
                        if fn.endswith(".md"):
                            corpus += read(os.path.join(b2, fn))
            for lm in re.finditer(fbk["log_row"], read(log_path), re.M):
                fid = lm.group(1)
                if fid not in corpus:
                    msgs.append("%s logs %s but %s/ holds no write-up for it — a log row a "
                                "maintainer cannot act on is drift the process predicted (F-37)"
                                % (fbk["log"], fid, fbk["writeups_dir"]))
        # platform/F-80 (v0.7.4): P5 step 4's GC deleted seven files that
        # registry rows cited as their PROOF, and the loss was invisible for
        # twelve days — a deleted proof looks exactly like a proof that never
        # existed. At publish, every ev:file target cited by a durable
        # registry must exist — at its cited path, or at the archive rewrite
        # of it (a run's files legitimately move to runs/archive/<id>/ at
        # step 3; that move is not a loss).
        reg_moved = []
        for reg in (F["gap_row"]["file"], F["paths"]["requirements"]):
            reg_p = rp(reg)
            if not os.path.isfile(reg_p):
                continue
            for i, ln in enumerate(lines_of(reg_p), 1):
                for fm in re.finditer(r"ev:file\{([^}]+)\}", _mask_inline_code(ln)):
                    target = re.split(r"[#:]", fm.group(1), 1)[0].strip()
                    resolved = _resolve_target(target) if target else None
                    if target and resolved is not None and resolved != target:
                        reg_moved.append((reg, i, target, resolved))   # prodsim/F-120
                    if not target or resolved is not None:
                        continue
                    msgs.append("%s:%d cites ev:file{%s} and the target exists at neither its "
                                "cited path nor the archive rewrite — a registry row's proof "
                                "has been deleted; a deleted proof looks exactly like a proof "
                                "that never existed, so publish is refused until the citation "
                                "is repaired or the row re-evidenced (platform/F-80; the "
                                "archive rewrite = runs/<id>/x resolved at runs/archive/<id>/x, "
                                "and runs/debug/x at runs/debug/resolved/x; the repair rule "
                                "distinguishes moved from deleted: FORMATS §3)"
                                % (reg, i, fm.group(1)))
        notes_extra += _moved_advisories(reg_moved)
    rr_name = os.path.basename(F["report_row_schema"]["file"])
    named_archived = run_id is not None and \
        os.path.abspath(escrow_root).startswith(os.path.abspath(rp(rl["archive_dir"])) + os.sep)
    for base, _dirs, files in os.walk(escrow_root):
        rel_base = os.path.relpath(base, rp(P["runs_dir"]))
        if not named_archived and (rel_base == archive_prefix
                                   or rel_base.startswith(archive_prefix + os.sep)):
            continue
        has_rr = rr_name in files
        vf_dir = os.path.join(base, "reports")
        has_vf = os.path.isdir(vf_dir) and any(_is_verify_report(v)   # prodsim/F-115
                                               for v in os.listdir(vf_dir))
        # ADV-R9-06: a run that died between verify and report assembly holds
        # CVs in reports/*-verify.md and no RUN-REPORT — under the old walk it
        # escaped escrow entirely. An EXPLICITLY named run is under judgment,
        # so its verify reports are walked even without a RUN-REPORT; the
        # unnamed walk keeps F-36's shield (a mid-flight sibling without a
        # RUN-REPORT stays invisible to a publish) but now SAYS what it is
        # skipping, as an advisory note.
        named = run_id is not None and os.path.abspath(base) == os.path.abspath(escrow_root)
        if not has_rr:
            if has_vf and not named and re.match(F["ids"]["run"], os.path.basename(base) or ""):
                verify_only_dirs.append(os.path.relpath(base, ROOT))
            if not (named and has_vf):
                continue
        rr = os.path.join(base, rr_name)
        rr_rel = os.path.relpath(rr, ROOT)
        this_run = os.path.basename(os.path.dirname(rr))
        runs_walked += 1
        text = read(rr) if has_rr else ""
        # prodsim/F-69 (v0.7.3, ADV-3): FORMATS §5 tells the VERIFIER to
        # allocate the CV record — in reports/U<n>-verify.md — while the
        # escrow read only RUN-REPORT.md. The two halves of the mechanism
        # never met: three genuine coverage limits reached no durable home
        # and the escrow reported clean, because it was never looking at the
        # file the record is born in. The run's verify reports join the SAME
        # per-run aggregation (this_run stays the run directory; discharge
        # resolves against the whole set, since allocation and discharge
        # legitimately live in different files — F-51). The walk still enters
        # only run dirs that HAVE a RUN-REPORT, which keeps F-36's shield:
        # a mid-flight sibling without one stays invisible to a publish.
        # prodsim/F-87d (v0.7.4): the aggregation kept content and lost
        # PROVENANCE — every escrow finding was attributed to RUN-REPORT.md
        # whichever file it was read from, and a consumer sent to the named
        # file found nothing there. Each text keeps its name.
        named_texts = [(rr_rel, text)] if has_rr else []
        reports_dir = os.path.join(base, "reports")
        if os.path.isdir(reports_dir):
            for vf in sorted(os.listdir(reports_dir)):
                # prodsim/F-115 (v0.7.7): `-verify-<n>.md` / `-reverify.md` were
                # read by nothing — a record born in a re-verify retired silently.
                if _is_verify_report(vf):
                    vfp = os.path.join(reports_dir, vf)
                    named_texts.append((os.path.relpath(vfp, ROOT), read(vfp)))
        texts = [t for _n, t in named_texts]
        text = "\n".join(texts)
        # ADV-R15a-02 (R15b): the long-form CV walk reads every agent report
        # GATE-15 grades for the run, not the verify-named ones only. The
        # shorthand, DEFERRED, VF and audit-trigger walks keep `named_texts`.
        have = set(n for n, _t in named_texts)
        cv_texts = named_texts + [(rel_, read(rp(rel_))) for rel_ in _escrow_report_files(base)
                                  if rel_ not in have]
        # F-51 (v0.7.2): a CV is obligation-shaped only WHILE its discharge is
        # in the future. A record closed inside its own run (a later wave, a
        # G4 successor decision, the artifact P4 itself produces) carries a
        # `discharged:` field WITH evidence in its own block — and is then a
        # closed question the registry of open obligations need not carry.
        # Eight of eighteen records in one pilot run were closed this way and
        # the escrow demanded rows for all eighteen. A discharged: line
        # WITHOUT evidence stays demanded: an unevidenced closure is an
        # assertion, and the escrow says which it saw.
        # ADV-R9-01 (v0.7.3 R9, hardened R9b/ADV-R10-01/-04): SATISFYING the
        # escrow must not read fenced (``` or ~~~), indented-code or
        # backticked text — a fenced "example of the record format" carrying
        # a fabricated ev: discharged a real CV, and the forgery re-ran
        # through the two adjacent mention channels the day the ``` one
        # closed. Discovery stays on the RAW text (fail-safe there is seeing
        # more); discharge matching reads only claim text. Per FILE, so one
        # unclosed fence in RUN-REPORT cannot mark every verify report as
        # fenced (ADV-R10-04). Per-line span masking leaves a cross-line
        # span's interior readable; accepted residual.
        claim_text = "\n".join(_claim_text(t) for _n, t in cv_texts)
        # ADV-R10-03: sections and rows are located on fence-STRIPPED text —
        # a fenced '# comment' pasted above the audit-trigger table used to
        # terminate the section at both consumers and hide a recorded hit.
        sec_text = "\n".join(_strip_fenced_blocks(t) for t in texts)

        def _cv_discharged_in_run(cv):
            # ADV-R9-04: allocation and discharge legitimately live in
            # DIFFERENT files (F-51) and the aggregate keeps file order — so
            # every block for the id is consulted, not the first one found.
            closed, evidenced = False, False
            for block in re.finditer(re.escape(cv) + r":[^\n]*\n((?:[ \t]+\S[^\n]*\n?)*)",
                                     claim_text):
                dis = re.search(r"^[ \t]+discharged:\s*(.+)$", block.group(1), re.M)
                if not dis:
                    continue
                closed = True
                if re.search(F["evidence"]["opener"], dis.group(1)):
                    evidenced = True
            return closed, evidenced
        # prodsim/F-118 (v0.7.7): two scopes the walk never had. RUN — an id
        # of ANOTHER run quoted here (an audit reading an archived run's
        # records is what an audit does) is a mention, judged at its own run's
        # P5; only `CV-<this run>-<tail>` is this run's debt. RECORD vs
        # MENTION — an own-run id is demanded when some occurrence RECORDS it
        # (escrow.cv_record: heads a heading / opens its block / stands alone;
        # any table row; a hand-back `ids:` line); an id that only ever occurs
        # mid-sentence ("No CV-… is allocated.", a grep census line) is listed
        # in ONE advisory note. Discovery stays on RAW text. The verdict names
        # the file of the first RECORDING occurrence (F-87d).
        own_cv = re.compile("CV-%s-(?:%s)" % (re.escape(this_run), cv_tail))
        cv_order, cv_record_home, foreign_cvs = [], {}, set()
        foreign_refused = set()
        for src_rel, src_text in cv_texts:
            src_lines = None
            # ADV-R15a-01 (R15b): a foreign-run id that RECORDS here is refused.
            for cv, how in _foreign_cv_records(src_text, this_run):
                if cv not in foreign_refused:
                    foreign_refused.add(cv)
                    msgs.append(_foreign_cv_message(src_rel, cv, how, this_run))
            for m in re.finditer(cv_pat.pattern, src_text):
                cv = m.group(0)
                if not own_cv.fullmatch(cv):
                    foreign_cvs.add(cv)
                    continue
                if cv not in cv_record_home:
                    cv_order.append(cv)
                    cv_record_home[cv] = None
                if cv_record_home[cv] is not None:
                    continue
                if src_lines is None:
                    src_lines = src_text.split("\n")
                esc = re.escape(cv)
                rec = re.compile(fill(es["cv_record"], id=esc), re.M)
                fld = re.compile(fill(es["cv_record_field"], id=esc), re.M)
                tok = re.compile(r"(?<![\w-])" + esc + r"(?![\w-])")
                if rec.search(src_text) or fld.search(src_text) or any(
                        ln.count("|") >= 2 and tok.search(ln) for ln in src_lines):
                    cv_record_home[cv] = src_rel
        mentioned_only = [cv for cv in cv_order if cv_record_home[cv] is None]
        if mentioned_only:
            notes_extra.append("%s: %d own-run CV id(s) mentioned, never recorded — no `<id>:` block, "
                               "heading, table row or hand-back `ids:` line names them, so no "
                               "registry row is owed: %s%s (a real carry-forward gets its FORMATS §5 "
                               "block; prodsim/F-118)"
                               % (os.path.relpath(base, ROOT), len(mentioned_only),
                                  ", ".join(mentioned_only[:4]),
                                  " …" if len(mentioned_only) > 4 else ""))
        foreign_cvs -= foreign_refused
        if foreign_cvs:
            notes_extra.append("%s: %d CV id(s) of OTHER runs quoted — mentions here, judged at their "
                               "own run's P5 (prodsim/F-118): %s%s"
                               % (os.path.relpath(base, ROOT), len(foreign_cvs),
                                  ", ".join(sorted(foreign_cvs)[:3]),
                                  " …" if len(foreign_cvs) > 3 else ""))
        seen_cvs = set()
        for cv in cv_order:
            src_rel = cv_record_home[cv]
            if src_rel is None:
                continue
            if cv in seen_cvs:  # ADV-R9-04: one verdict per id, not per mention
                continue
            seen_cvs.add(cv)
            if cv in live_ids:
                continue
            closed, evidenced = _cv_discharged_in_run(cv)
            if closed and evidenced:
                continue
            if cv in bare_ids:
                msgs.append("%s records %s and its only row in %s is STRUCK without evidence of "
                            "its discharge — a discharged record's row carries its creation ev: "
                            "AND its discharge ev: in the ev cell (%d distinct citations), or a "
                            "PO ruling ev:attest{PO: Q \"…\" A \"…\" @date}; add the discharge "
                            "citation to the row (escrow, FORMATS §12; advisor/F-209, ADV-R15a-04)"
                            % (src_rel, cv, F["gap_row"]["file"], es["discharged_min_citations"]))
                continue
            if closed and not evidenced:
                msgs.append("%s marks %s discharged WITHOUT an ev: citation — an unevidenced "
                            "closure is an assertion, and the record stays escrow-demanded "
                            "until it cites the event that closed it (F-51; note a backticked "
                            "or fenced ev: is a MENTION and does not satisfy this, PF-a)"
                            % (src_rel, cv))
                continue
            msgs.append("%s records %s but %s has no ROW with that id — an obligation "
                        "living only in an archivable run (escrow, FORMATS §12; a mention "
                        "in another row's prose is not a row; a record discharged in-run "
                        "carries 'discharged: <date> ev:…' in its block, F-51)"
                        % (src_rel, cv, F["gap_row"]["file"]))
        # CV id policy (OBL-PKG-13): inside its own run's report the shorthand
        # CV-<nn> is legal and resolves to the run's full id — the durable
        # registry requires the FULL form. Real reports use the short form
        # (frisbii's CV-01..05 were invisible to the long regex, so the escrow
        # was vacuous for exactly the records it exists to catch).
        # prodsim/F-89 (v0.7.5; five recurrences across four runs): the
        # shorthand pattern ran with its anchors stripped and NO boundary, so
        # the first two digits of any `CV-<date…>` token — a truncated full id,
        # an ellipsis, a placeholder-suffixed id, a 150-char subject cut — read
        # as `CV-26`, the gate demanded a registry row for an id that cannot
        # exist, and the only consumer-side exit was rewording an independent
        # verifier's record. A shorthand is a WHOLE token: nothing id-shaped on
        # either side. The bounded form lives in formats.json
        # (ids.cannot_validate_short_token) so status.mjs can read the same
        # rule. Each verdict names the FILE it was read from (F-87d), not the
        # concatenated RUN-REPORT path, and is given once per shorthand per run.
        # prodsim/F-102 (v0.7.5): the shorthand walk never consulted
        # _cv_discharged_in_run, so one record was closed under its long
        # spelling and demanded under its short one. A shorthand resolves to
        # every full id in the run whose number is <nn>; it is satisfied when
        # any of them has a registry row OR an evidenced in-run discharge; an
        # unevidenced discharge stays demanded, as in the long walk (F-51).
        cv_short_tok = re.compile(F["ids"].get("cannot_validate_short_token")
                                  or r"(?<![\w-])CV-[0-9]{2}(?![\w-]|…|\.\.\.)")
        full_in_run = set(m.group(0) for m in re.finditer(cv_pat.pattern, text))
        seen_short = set()
        for src_rel, src_text in named_texts:
            long_spans = [m.span() for m in re.finditer(cv_pat.pattern, src_text)]
            for m in re.finditer(cv_short_tok, src_text):
                if any(s <= m.start() < e for s, e in long_spans):
                    continue
                nn = m.group(0).split("-")[-1]
                if nn in seen_short:   # ADV-R9-04 applied here (F-102): one verdict per id
                    continue
                seen_short.add(nn)
                # engine/F-120 (v0.7.7): the segment alternation was restated
                # here as a literal; it is derived from ids.cannot_validate now
                # (own_cv), so the ORCH segment and the widened tail arrive here
                # by construction.
                def _want(g, _nn=nn):
                    return own_cv.fullmatch(g) is not None and g.split("-")[-1] == _nn
                if any(_want(g) for g in live_ids):   # ADV-R15a-04: open, or struck AND evidenced
                    continue
                stands_for = sorted(f for f in full_in_run if _want(f))
                verdicts = [_cv_discharged_in_run(f) for f in stands_for]
                if any(c and e for c, e in verdicts):
                    continue
                if any(c and not e for c, e in verdicts):
                    msgs.append("%s uses shorthand %s for %s, which is marked discharged "
                                "WITHOUT an ev: citation — an unevidenced closure is an "
                                "assertion, and the record stays escrow-demanded (F-51, "
                                "prodsim/F-102)" % (src_rel, m.group(0), ", ".join(stands_for)))
                    continue
                msgs.append("%s uses shorthand %s but %s has no full-form row "
                            "CV-%s-[U<n>-]%s — the short form is run-local; the registry "
                            "keeps the id that outlives the run (OBL-PKG-13; a record "
                            "discharged in-run carries 'discharged: <date> ev:…' in its "
                            "block, F-51/prodsim/F-102)%s"
                            % (src_rel, m.group(0), F["gap_row"]["file"], this_run, nn,
                               " — a row for it exists but is STRUCK without evidence of its "
                               "discharge (advisor/F-209, ADV-R15a-04)"
                               if any(_want(g) for g in bare_ids) else ""))
        # prodsim/F-105 (v0.7.5): two verifiers of one unit (a fix-wave delta
        # verifier and an amendment delta verifier) each took "the next free
        # number" in the same segment and minted one VF id for two findings;
        # the signed plan cited one meaning, so neither could be renumbered.
        # A VF id DEFINED (heading, list-item head, or table-row first cell)
        # in two report files of one run is refused at the escrow.
        # ADV-R12-01 / DEV-R12-03 (R12b): the first cut read every named text
        # and every table row — the RUN-REPORT's own `## defects` row (the
        # shape P3 mandates) read as a second definition and every run with a
        # FAIL grade was refused at P5. A definition is the id heading a
        # heading or list item in a VERIFY report (the files that allocate);
        # a table row anywhere is a reference.
        vf_pat = F["ids"]["verifier_finding"].strip("^$")
        defn = re.compile(r"^\s*(?:#{1,6}\s+|[-*]\s+)\**(%s)\b" % vf_pat, re.M)
        vf_homes = {}
        # engine/F-130 (v0.7.7): "definition by position" refused the publish
        # when a second verifier CITED a finding at a bullet head (`- VF-U1-01
        # (U1's finding, cited here) …` in U2-verify.md). The rule GATE-15
        # uses (handback.allocator_scope): a line-head VF id is a definition
        # only in a report whose own segment is the id's — plus the collision
        # prodsim/F-105 was written for, an amendment verifier's report
        # heading a UNIT-segment id (`double_definition_also`). A verify
        # report whose name gives no segment keeps the old reading.
        also = F["handback"]["allocator_scope"]["double_definition_also"]
        for src_rel, src_text in named_texts:
            if not src_rel.endswith("-verify.md"):
                continue
            scope = _allocator_scope(src_rel)
            for dm in defn.finditer(_strip_fenced_blocks(src_text)):
                seg = _id_segment(dm.group(1))
                if (scope["segment"] is not None and seg != scope["segment"]
                        and not (scope["role"] in also and seg and re.match(also[scope["role"]], seg))):
                    continue
                vf_homes.setdefault(dm.group(1), set()).add(src_rel)
        # ADV-R16-06 (R16b): the arm read verify reports only, so ONE
        # `VF-ORCH-<nn>` allocated by two delegate reports (`orch/classify-1.md`
        # and `orch/classify-2.md` both listing it) passed every gate. In an
        # `orch/` file a VF id of the delegate segment is DEFINED when it heads
        # a heading or list item, or is named on the file's `ids:` line (what
        # the report says it allocates — GATE-15 keeps the two in step); a
        # table row there is a reference.
        dsc = F["handback"]["allocator_scope"]
        orch_dir = os.path.join(base, os.path.basename(os.path.dirname(F["handback"]["delegate_file"])))
        if os.path.isdir(orch_dir):
            vf_tok = re.compile(r"(?<![\w-])(%s)(?![\w-])" % vf_pat)
            for of in sorted(os.listdir(orch_dir)):
                if not of.endswith(".md"):
                    continue
                o_rel = os.path.relpath(os.path.join(orch_dir, of), ROOT)
                o_scope = _allocator_scope(o_rel)
                if o_scope["role"] not in dsc["row_head_is_reference"]:
                    continue
                o_text = _strip_fenced_blocks(read(os.path.join(orch_dir, of)))
                cands = set(dm.group(1) for dm in defn.finditer(o_text))
                for tm in vf_tok.finditer(o_text):
                    if re.search(fill(F["escrow"]["cv_record_field"], id=re.escape(tm.group(1))), o_text, re.M):
                        cands.add(tm.group(1))
                for c_ in cands:
                    if _id_segment(c_) == o_scope["segment"]:
                        vf_homes.setdefault(c_, set()).add(o_rel)
        for vf_id, homes in sorted(vf_homes.items()):
            if len(homes) > 1:
                msgs.append("%s is DEFINED in %d report files (%s) — one id, two findings; a "
                            "verifier allocates in its own segment (VF-U<n>-<nn> for a unit's "
                            "verifier, VF-AM<nn>-<nn> for an amendment's delta verifier) so "
                            "parallel verifiers cannot collide (prodsim/F-105, platform/F-93)%s"
                            % (vf_id, len(homes), ", ".join(sorted(homes)),
                               " — delegates share the ORCH segment: the next `orch/` report "
                               "continues from the highest VF-ORCH id already allocated, lists "
                               "only its own in `ids:` and carries an earlier one in a table "
                               "row or a sentence (ADV-R16-06)"
                               if _id_segment(vf_id) == dsc["reports"][-1]["segment"] else ""))
        sv = F["status_vocab"]
        # prodsim/F-87b (v0.7.4): DEFERRED discovery over RAW text parsed a
        # fenced block of pasted `grep -n` output as table rows — the
        # line-number prefix displaced every cell and a REAL deferral was
        # reported under the phantom id `32:`, which the registry cannot hold
        # and the reader dismissed as noise. A false id on a true finding is
        # worse than a false finding. Discovery STAYS on raw text (ADV-R11-03:
        # a status table inside a fence is still an obligation — reading
        # fence-stripped text opened an escape v0.7.3 did not have); what
        # changes is that a row whose first cell is not ID-SHAPED is garbage,
        # not a deferral, and is skipped by shape. Each finding names the
        # file it was read from (F-87d).
        id_shapes = [re.compile(F["ids"][k].strip("^$")) for k in F["ids"] if not k.startswith("$")]
        id_shapes.append(re.compile(_req_id_pattern().strip("^$")))
        id_shapes.append(re.compile(r"[A-Z][A-Z0-9]*-[A-Za-z0-9._-]+"))
        def _id_shaped(rid):
            return any(p.fullmatch(rid) for p in id_shapes)
        open_unescrowed = []
        for src_rel, src_text in named_texts:
          for kind, cells, colmap, _hdr in _table_scan(src_text.splitlines()):
            # OBL-PKG-20 (audit §5.2): the walk read status POSITIONALLY
            # (cells[1]) — the status-by-header rule OBL-PKG-13 was discharged
            # on reached gate-3 but not the escrow's own walk, so a DEFERRED
            # in any other column retired silently with the archived run.
            # Same convention as gate-3: a named Status column is the claim
            # position; a table without one is checked in full.
            status_cells = cells
            if colmap is not None:
                idx = next((colmap[c.lower()] for c in sv["status_columns"]
                            if c.lower() in colmap), None)
                if idx is not None:
                    status_cells = [cells[idx]] if idx < len(cells) else []
            if any(c.strip().upper().startswith("DEFERRED") for c in status_cells):
                # prodsim/F-116 (v0.7.7): a bulleted `- <task> | DEFERRED | …`
                # kept its list marker in cell 1, was not id-shaped, and the
                # deferral was dropped as garbage — a false accept.
                rid = _id_cell(cells[0]) if cells else ""
                if rid and not _id_shaped(rid):
                    continue   # F-87b: a grep prefix, a heading cell — not an item
                # A deferral's durable home is a registry row REFERENCING the
                # task (a task id cannot itself be a row id) — parsed rows, not
                # raw text, so a mention outside any row satisfies nothing. The
                # row is OPEN, or struck AND evidenced (advisor/F-209).
                # ADV-R15a-05 (R15b): whole-token match, not a substring.
                if rid and not any(_names_id(rid, t) for t in live_row_texts):
                    if any(_names_id(rid, t) for t in bare_closed_row_texts):
                        msgs.append("%s defers %s and the only row in %s that references it is "
                                    "STRUCK without evidence of its discharge — a discharged "
                                    "deferral's row carries its creation ev: AND its discharge "
                                    "ev: in the ev cell (%d citations), or a PO ruling "
                                    "ev:attest{PO: Q \"…\" A \"…\" @date}; add the discharge "
                                    "citation to the row — do not edit the report (escrow, "
                                    "FORMATS §12; advisor/F-209)"
                                    % (src_rel, rid, F["gap_row"]["file"],
                                       es["discharged_min_citations"]))
                    else:
                        msgs.append("%s defers %s and no OPEN row in %s references it "
                                    "(escrow, FORMATS §12; a row struck WITH its discharge "
                                    "evidence also satisfies this — advisor/F-209)"
                                    % (src_rel, rid, F["gap_row"]["file"]))
            elif p5 and src_rel == rr_rel and kind == "row" \
                    and any(c.strip().upper() == "OPEN" for c in status_cells):
                # advisor/F-208 (v0.7.7, DESIGN — advisory form): DEFERRED is the
                # only status the escrow carries past archival, which is the
                # mechanical reason a planner files an OPEN, owned, current
                # manual task as "postponed". An OPEN task row with no registry
                # row retires with the archive; at publish that is REPORTED.
                rid = _id_cell(cells[0]) if cells else ""
                if rid and re.fullmatch(F["ids"]["task"].strip("^$"), rid) \
                        and not any(_names_id(rid, t) for t in live_row_texts):
                    open_unescrowed.append(rid)
        if open_unescrowed:
            notes_extra.append("%s leaves %d task row(s) OPEN with no registry row referencing them: "
                               "%s%s — an OPEN item is not carried past archival (only DEFERRED and "
                               "CV records are escrowed); if the work is still owed, give it a %s "
                               "row before the run is archived (advisory; advisor/F-208)"
                               % (rr_rel, len(open_unescrowed), ", ".join(open_unescrowed[:4]),
                                  " …" if len(open_unescrowed) > 4 else "", F["gap_row"]["file"]))
        # prodsim/F-123 (v0.7.7, DESIGN — advisory form): a tracker op queued as
        # an open checkbox in HANDOFF/orch prose is in no queue file; nothing
        # applies it and nothing counted it. Named run at --p5 only.
        if p5 and named:
            pk = (cfg().get("jira") or {}).get("project_key") or ""
            if re.fullmatch(r"[A-Z][A-Z0-9]+", pk):
                key_re, skip = re.compile(r"(?<![\w-])%s-[0-9]+(?![\w-])" % pk), set()
            else:
                key_re, skip = re.compile(es["tracker_key"]), set(es["tracker_key_not"])
            prose_ops = []
            for pat in es["prose_queue_files"]:
                d_, _, name_pat = pat.rpartition("/")
                dd = os.path.join(base, d_) if d_ else base
                for fn in (sorted(os.listdir(dd)) if os.path.isdir(dd) else []):
                    if not re.fullmatch(name_pat.replace(".", r"\.").replace("*", ".*"), fn):
                        continue
                    fp = os.path.join(dd, fn)
                    for i, ln in enumerate(_strip_fenced_blocks(read(fp)).split("\n"), 1):
                        if re.match(rl["open_checkbox"], ln) and any(
                                k.group(0).split("-")[0] not in skip
                                for k in key_re.finditer(_mask_inline_code(ln))):
                            prose_ops.append("%s:%d" % (os.path.relpath(fp, ROOT), i))
            if prose_ops:
                notes_extra.append("%d open checkbox item(s) name a tracker key outside %s: %s%s — an "
                                   "op queued in prose is applied by nothing; move it to "
                                   "runs/%s/%s (where the escrow counts it) or tick it "
                                   "(advisory; prodsim/F-123)"
                                   % (len(prose_ops), rl["jira_queue"], ", ".join(prose_ops[:4]),
                                      " …" if len(prose_ops) > 4 else "", this_run, rl["jira_queue"]))
        # Escrow third class (verifier F8): an audit-trigger HIT recorded in a
        # RUN-REPORT is an obligation — the audit it schedules must have a
        # durable row, or the hit retires with the archived run.
        sec = at_sec.search(sec_text)   # ADV-R10-03: fenced '#' is not a heading
        # ADV-R13-06 (R13b): an UNRECORDED trigger was the green direction at
        # publish — a RUN-REPORT with no AT-6 row, or no table at all, blocked
        # nothing. Every trigger the registry declares needs a row at P5
        # (P4 step 5 records them all; the deriver prints each one).
        wanted = [k for k, v in F["audit_triggers"].items()
                  if isinstance(v, dict) and "threshold" in v] if p5 else []
        recorded = set(am.group(1) for am in at_row.finditer(sec.group(1))) if sec else set()
        for at_id in wanted:
            if at_id not in recorded:
                msgs.append("%s records no %s row in its `## %s` table%s — every registered trigger "
                            "is recorded at P4 step 5 (an unrecorded trigger is not a miss; it is "
                            "unrecorded, ADV-R13-06)"
                            % (rr_rel, at_id, F["audit_triggers"]["report_section"],
                               "" if sec else " (no such section)"))
        if sec:
            for am in at_row.finditer(sec.group(1)):
                at_id, val = am.group(1), int(am.group(2))
                spec = F["audit_triggers"].get(at_id)
                if not isinstance(spec, dict) or "threshold" not in spec:
                    continue
                hit = val > spec["threshold"] if spec["comparator"] == ">"                     else val >= spec["threshold"]
                # prodsim/F-91 fix 2 (R12b, ADV-R12-18): the AT-2 row's citation
                # is a RUNNABLE command over a stated range — two archived
                # figures could not be reproduced from prose or a list of names.
                sec_txt = sec.group(1)
                ls_ = sec_txt.rfind("\n", 0, am.start()) + 1
                le_ = sec_txt.find("\n", am.end())
                row_line = sec_txt[ls_:le_ if le_ >= 0 else None]
                if at_id in F["audit_triggers"].get("runnable_citation_required", []) \
                        and not re.search(F["evidence"]["types"]["cmd"], _mask_inline_code(row_line)):
                    msgs.append("%s records %s = %d without an ev:cmd{…} citation on the row — the "
                                "figure is reproducible only from a runnable command over a stated "
                                "range (prodsim/F-91, platform/F-101; a list of names or a prose "
                                "filter is not re-derivable)" % (rr_rel, at_id, val))
                # prodsim/F-98 (v0.7.5): the escrow asked only whether ANY open
                # row mentioned the trigger id — a row about the counting rule
                # satisfied every later hit unrecorded. A hit's record names
                # the trigger AND the run it fired on, in one row.
                # prodsim/F-137 (v0.7.7, DESIGN — decided by recommendation, same
                # model as advisor/F-209): the hit's row is OPEN, or struck AND
                # evidenced — the audit was performed and its discharge cited,
                # or the PO overruled the hit and the row cites the ruling in
                # Q/A form. A struck row with neither still fails.
                names_hit = lambda t: re.search(r"\b%s\b" % at_id, t) and _names_id(this_run, t)
                bound = any(names_hit(t) for t in live_row_texts)
                if hit and not bound:
                    msgs.append("%s records %s = %d (%s %s threshold %s) — a trigger hit is an "
                                "owed audit; it needs an OPEN %s row naming BOTH %s and the run "
                                "%s (a row that mentions the trigger about another run or about "
                                "its counting rule is not this hit's record, prodsim/F-98), or "
                                "the obligation retires with the archived run (F8, escrow third "
                                "class)%s" % (rr_rel, at_id, val, spec["comparator"],
                                            "over" if hit else "under", spec["threshold"],
                                            F["gap_row"]["file"], at_id, this_run,
                                            " — a row naming both exists but is STRUCK without "
                                            "evidence: a discharged or PO-overruled hit's row "
                                            "carries the discharge ev: beside its creation ev:, or "
                                            "ev:attest{PO: Q \"…\" A \"…\" @date} (prodsim/F-137)"
                                            if any(names_hit(t) for t in bare_closed_row_texts)
                                            else " (a struck row satisfies this only WITH its "
                                                 "discharge evidence or a PO ruling in Q/A form, "
                                                 "prodsim/F-137)"))
    if run_id is not None and runs_walked == 0 and os.path.isdir(escrow_root):
        msgs.append("--run %s walked 0 runs — no %s and no reports/*-verify.md under it; "
                    "an escrow that judged nothing is not a pass (ADV-R9-06)"
                    % (run_id, rr_name))
    notes = _subject_note("GATE-7", runs_walked) + notes_extra
    for d in verify_only_dirs:
        notes.append("%s has verify reports but no %s — the escrow cannot judge it "
                     "(mid-flight, or a run that died after verify?); name it with "
                     "--run to force judgment (ADV-R9-06)" % (d, rr_name))
    return (len(msgs) == 0), msgs + notes


# --------------------------------------------------------------------------
# GATE-8 — plan structural lint
# --------------------------------------------------------------------------
def _table_scan(lines, with_line=False):
    """OBL-PKG-20 (engine round 6, audit A4): ONE table-walking discipline.
    Yields (kind, cells, colmap) per pipe-line: kind is 'header' before a
    separator, 'row' after one; colmap maps lowercase header text -> index
    once a header+separator was seen, else None (a headerless table). Table
    state resets at every non-pipe line. Consumers that hand-rolled this walk
    re-imported the F-13/F-18/F-32/F-41/F-44 defect family one instance at a
    time — the escrow walk and the plan task-table walk read through this now;
    migrating the remaining consumers is the row's open half. With
    `with_line` the line itself is yielded as a fifth item."""
    header, colmap = None, None
    for ln in lines:
        if ln.count("|") < 2:
            header, colmap = None, None
            continue
        cells = _cells(ln)
        if _is_separator(ln):
            if header is not None:
                colmap = {h.strip().lower(): i for i, h in enumerate(header)}
            continue
        if colmap is not None:
            yield ("row", cells, colmap, header, ln) if with_line else ("row", cells, colmap, header)
        else:
            header = cells
            yield ("header", cells, None, None, ln) if with_line else ("header", cells, None, None)


def _table_column(header_cells, name):
    for i, h in enumerate(header_cells):
        if h.strip().lower() == name.lower():
            return i
    return None


def _parse_plan(path):
    txt = read(path)
    ps = F["plan_schema"]
    plan = {"spec": None, "units": [], "coverage": {}, "sections": [], "raw": txt}
    m = re.search(ps["spec_header"], txt, re.M)
    if m:
        plan["spec"] = m.group(1)
    for sec in ps["required_sections"]:
        if re.search(fill(ps["section_heading"], name=re.escape(sec)), txt, re.M):
            plan["sections"].append(sec)

    blocks = re.split(ps["unit_heading"], txt, flags=re.M)
    if len(blocks) > 1:
        it = iter(blocks[1:])
        for uid, _title, body in zip(it, it, it):
            body = re.split(ps["unit_body_end"], body, maxsplit=1, flags=re.M)[0]
            u = {"id": uid, "owns": [], "tasks": [], "fields": {}}
            om = re.search(fill(ps["list_field"], name="owns"), body, re.M)
            # advisor/F-201 (v0.7.7): a trailing '/' on an entry is spelling,
            # not meaning — kept, it made every prefix test compare against
            # '<dir>//' (never true), so a path under a trailing-slash owns:
            # was unowned AND the nested-prefix overlap went unreported. One
            # normalisation here serves every consumer of owns:/inputs:.
            if om:
                u["owns"] = [_plan_path(l) for l in om.group(1).split("\n") if l.strip()]
            u["fields"]["owns"] = u["owns"] or None
            im = re.search(fill(ps["list_field"], name="inputs"), body, re.M)
            u["inputs"], u["input_state"] = [], {}
            for l in (im.group(1).split("\n") if im else []):
                if not l.strip():
                    continue
                # advisor/F-203 (v0.7.7): `<path> @wave-<n>` names the STATE read
                raw = l.strip().lstrip("-").strip().strip("`").strip()
                qm = re.match(ps["input_state_qualifier"], raw) if ps.get("input_state_qualifier") else None
                pth = _plan_path(qm.group(1) if qm else raw)
                u["inputs"].append(pth)
                if qm:
                    u["input_state"][pth] = int(qm.group(2))
            for f, spec in ps["unit_fields"].items():
                if f == "owns":
                    continue
                fm2 = re.search(fill(ps["scalar_field"], name=re.escape(f)), body, re.M)
                if fm2:
                    u["fields"][f] = fm2.group(1).strip()
                elif re.search(fill(ps["list_field"], name=re.escape(f)), body, re.M):
                    u["fields"][f] = "(list)"
                else:
                    u["fields"][f] = None

            u["missing_columns"] = []
            u["nv_header_seen"] = False
            seen_headers = []
            for kind, cells, colmap, header in _table_scan(body.split("\n")):
                # OBL-PKG-20 / audit §5.4: a row is a task row because it sits
                # in a table whose header names a Task column — NOT because a
                # well-formed task id happens to appear on the line. Admission
                # by grammar meant a row whose id the grammar cannot read was
                # not "an invalid task", it was invisible: a bare or mangled
                # id in a unit with valid siblings escaped every task rule.
                if kind == "row":
                    task_col = _table_column(header, ps["task_column"])
                    if task_col is None:
                        # not a task table (coverage matrix etc.): a full task
                        # id on the line keeps the legacy grammar admission
                        if not re.search(F["ids"]["task"].strip("^$"), "|".join(cells)):
                            continue
                        u["tasks"].append({"id": cells[0] if cells else "",
                                           "verify": cells[2] if len(cells) > 2 else "",
                                           "nonvac": "", "cells_n": len(cells),
                                           "header_n": len(header), "header_seen": False})
                        continue
                    verify_col = _table_column(header, ps["verify_column"])
                    nv_col = _table_column(header, ps.get("non_vacuity_column") or "")
                    if header not in seen_headers:
                        seen_headers.append(header)
                        u["nv_header_seen"] = u["nv_header_seen"] or nv_col is not None
                        u["missing_columns"] = [c for c in ps["task_table_columns"]
                                                if _table_column(header, c) is None]
                    tid = cells[task_col] if task_col < len(cells) \
                        else (cells[0] if cells else "")
                    ver = cells[verify_col] if verify_col is not None and verify_col < len(cells) \
                        else (cells[2] if len(cells) > 2 else "")
                    nv = cells[nv_col] if nv_col is not None and nv_col < len(cells) else ""
                    act_col = _table_column(header, "Action")
                    act = cells[act_col] if act_col is not None and act_col < len(cells) else ""
                    u["tasks"].append({"id": tid, "verify": ver, "nonvac": nv, "action": act,
                                       "cells_n": len(cells),
                                       "header_n": len(header),
                                       "header_seen": verify_col is not None})
                elif re.search(F["ids"]["task"].strip("^$"), "|".join(cells)):
                    # separator-less table: legacy grammar admission unchanged
                    u["tasks"].append({"id": cells[0] if cells else "",
                                       "verify": cells[2] if len(cells) > 2 else "",
                                       "nonvac": "", "cells_n": len(cells),
                                       "header_n": None, "header_seen": False})
            plan["units"].append(u)

    cm = re.search(fill(ps["section_heading"], name=re.escape(ps["required_sections"][-1]))
                   + r"([\s\S]*?)(?=^##\s|\Z)", txt, re.M)
    if cm:
        ac_col, task_col, header = None, None, None
        for line in cm.group(1).split("\n"):
            if line.count("|") < 2:
                continue
            cells = _cells(line)
            if _is_separator(line):
                if header:
                    ac_col = _table_column(header, ps["coverage_matrix_columns"][0])
                    task_col = _table_column(header, ps["coverage_matrix_columns"][1])
                continue
            a = cells[ac_col] if ac_col is not None and ac_col < len(cells) else (
                cells[0] if cells else "")
            t = cells[task_col] if task_col is not None and task_col < len(cells) else (
                cells[1] if len(cells) > 1 else "")
            if a and re.match(F["ids"]["acceptance_criterion"], a):
                plan["coverage"][a] = t
            header = cells
    return plan


def _plan_path(line):
    """One owns:/inputs: list entry → its path: list dash, backticks and a
    trailing '/' removed (advisor/F-201: `data/sets/` and `data/sets`
    are one directory)."""
    v = line.strip().lstrip("-").strip().strip("`").strip()
    return v.rstrip("/") if len(v) > 1 else v


def _static_prefix(glob):
    out = []
    for part in glob.split("/"):
        if any(ch in part for ch in "*?["):
            break
        out.append(part)
    return "/".join(out)


def _spec_acs(spec_txt):
    acs = set()
    for line in spec_txt.split("\n"):
        if line.count("|") >= 2 and not _is_separator(line):
            c = _cells(line)
            if c and re.match(F["ids"]["acceptance_criterion"], c[0]):
                acs.add(c[0])
    return acs


def gate_8(run_id, boundary=None):
    ps = F["plan_schema"]
    if not run_id:
        return False, ["gate-8 needs --run <run-id>"]
    rel = fill(ps["file"], run_id=run_id)
    path = rp(rel)
    if not os.path.isfile(path):
        return False, ["no PLAN.md at %s" % rel]
    plan = _parse_plan(path)
    msgs = []
    for sec in ps["required_sections"]:
        if sec not in plan["sections"]:
            msgs.append("PLAN.md has no '## %s' section (plan_schema.required_sections)" % sec)
    if not plan["units"]:
        msgs.append("PLAN.md declares no units, or unit headings do not match the schema "
                    "(### U<n> — <title>)")
    # F-13 (v0.6.3): bare task ids parsed to ZERO tasks and both task rules held
    # vacuously — 29 verify commands the gate never read, while ownership and
    # coverage kept grading and the gate looked healthy. The AC set already had
    # this guard; the task list now has the same one.
    if plan["units"] and sum(len(u["tasks"]) for u in plan["units"]) == 0:
        msgs.append("plan declares %d unit(s) and ZERO parseable task rows — task ids must be "
                    "fully qualified (%s); a task list the schema cannot read is not a task "
                    "list with nothing to check (F-13)"
                    % (len(plan["units"]), F["ids"]["task"]))
    # F-28 (v0.6.3): the unit section is the only channel to an executor, so
    # normative language outside every unit and outside the Contracts block
    # binds nobody — a credential-safety rule was gated, committed, and inert.
    npat = ps.get("normative_pattern")
    if npat:
        # platform/F-70 (v0.7.3): the walk started at line 1, so the plan's
        # own schema HEADER FIELDS were read as normative prose — a signed
        # plan whose header value contained a normative word failed its own
        # gate for the life of the plan, unsatisfiably (a header field cannot
        # move into a unit section without breaking the schema). ADV-R9-05
        # (R9): the first cut skipped the WHOLE preamble, which reintroduced
        # F-28 for normative prose paragraphs written above the first ## —
        # and ADV-R10-05 (R9b) showed shape alone is a costume: any 'word:'
        # prefix hid a rule. The exemption is by NAME — the schema's
        # preamble_fields list — plus the title line and blanks. A prose
        # sentence, or a rule wearing an unlisted key, is scanned.
        in_unit, in_contracts, in_body = False, False, False
        header_field = re.compile(r"^(?:%s):" % "|".join(
            re.escape(k) for k in ps.get("preamble_fields", ["spec"])))
        # platform/F-79 (v0.7.4): a named field's VALUE may wrap — the
        # exemption carries across continuation lines until a blank line,
        # another named key, a title or a heading. A rule wearing an unlisted
        # key still never opens an exempt region (ADV-R10-05's guarantee),
        # and a bare prose paragraph is not a continuation of anything.
        in_field = False
        for ln_no, ln in enumerate(read(path).split("\n"), 1):
            if not in_body:
                if re.match(r"^##", ln):
                    in_body = True
                elif not ln.strip() or ln.startswith("# "):
                    in_field = False
                    continue
                elif header_field.match(ln):
                    in_field = True
                    continue
                elif re.match(r"^[a-z][a-z0-9_-]*:", ln):
                    in_field = False   # an UNLISTED key ends any exemption
                elif in_field and re.match(r"^\s+\S", ln):
                    continue           # INDENTED continuation of a named field's value
                else:
                    in_field = False   # an unindented line ends the field (ADV-R11-06)
                # a non-header preamble line falls through and is scanned
            if re.match(ps["unit_heading"], ln):
                in_unit, in_contracts = True, False
                continue
            if re.match(r"^##\s", ln):
                in_unit = False
                in_contracts = bool(re.match(
                    fill(ps["section_heading"], name=re.escape(ps["contracts_section"])), ln))
                continue
            if in_unit or in_contracts or ln.lstrip().startswith("#"):
                continue
            if re.search(npat, ln):
                extra = ""
                if not in_body and re.match(r"^[a-z][a-z0-9_-]*:", ln):
                    extra = ("; if this is a descriptive schema header field, not a rule, its "
                             "key belongs in plan_schema.preamble_fields — a PACKAGE change: "
                             "file it upstream rather than editing formats.json, which the "
                             "next upgrade overwrites (ADV-R10-05, DEV-R11-14)")
                msgs.append("%s:%d normative language outside a unit section or the "
                            "'## %s' block reaches NO executor manifest (F-28): '%s' — move "
                            "the rule where its audience will be handed it%s"
                            % (os.path.relpath(path, ROOT), ln_no, ps["contracts_section"],
                               ln.strip()[:70], extra))
    files = tracked_files()
    notes = []       # advisory lines printed with the verdict, never blocking
    own_notes = []

    # (a) ownership: no overlap, no ORCH-owned file claimed
    expanded = {}
    # ADV-R15a-06 (R15b): the confinement compared PATTERN against PATTERN, so
    # the entry that claims the most — the run directory itself, or a glob in
    # the tail (`runs/<run>/*`, `…/H*`, `…/re*/U2.md`) — met neither the refusal
    # nor the note. Each protected path is instantiated for THIS run and the
    # entry is graded against the concrete path it would reach.
    def _inst(pat):
        return pat.replace("*", run_id or "x", 1).replace("*", "01")
    def _reaches(entry, concrete):
        e = entry.rstrip("/")
        return fnmatch.fnmatch(concrete, e) or concrete.startswith(e + "/")
    runs_root = P["runs_dir"].rstrip("/")
    def _unit_paths(uid):
        return ["%s/%s/reports/%s.md" % (runs_root, run_id, uid),
                "%s/%s/reports/%s-verify.md" % (runs_root, run_id, uid),
                "%s/%s/evidence/%s/x" % (runs_root, run_id, uid)]
    for u in plan["units"]:
        if not u["owns"]:
            msgs.append("%s declares no owns: path list" % u["id"])
        s = set()
        for g in u["owns"]:
            gsegs = g.rstrip("/").split("/")
            if g.startswith("/") or "." in gsegs or ".." in gsegs:
                msgs.append("%s: %s owns '%s', which is not a plain repo-relative path — a leading "
                            "`/` or `./` or a `..` segment is read by no ownership check as the "
                            "path it reaches; write the path as git lists it (ADV-R15a-06)"
                            % (rel, u["id"], g))
                continue
            for f in files:
                if fnmatch.fnmatch(f, g) or f.startswith(g.rstrip("*").rstrip("/") + "/"):
                    s.add(f)
            for orch in ps["orch_owned_paths"]:
                # advisor/F-201: the entry is graded as a file AND as a
                # directory — `runs/<id>/orch` (no slash) used to pass where
                # `runs/<id>/orch/` was refused.
                if fnmatch.fnmatch(g, orch) or fnmatch.fnmatch(g + "/", orch) or \
                        fnmatch.fnmatch(orch, g) or \
                        _static_prefix(g) and fnmatch.fnmatch(orch, g + "*"):
                    msgs.append("%s claims ORCH-owned path '%s' (matches %s)"
                                % (u["id"], g, orch))
                elif run_id and _reaches(g, _inst(orch)):
                    msgs.append("%s claims ORCH-owned path '%s' (it reaches %s, %s) — a unit "
                                "writes only its own reports/%s.md and evidence/%s/ under the run "
                                "(FORMATS §9; ADV-R15a-06)"
                                % (u["id"], g, _inst(orch), orch, u["id"], u["id"]))
                    break
            # prodsim/F-131 (v0.7.7): a delta verifier's report and captures are
            # nobody's unit output — declarable as an input, never claimable.
            for dv in ps.get("delta_verifier_paths") or []:
                if fnmatch.fnmatch(g, dv) or fnmatch.fnmatch(g + "/", dv) or \
                        (run_id and _reaches(g, _inst(dv))):   # ADV-R15a-06
                    msgs.append("%s: %s owns '%s', which is a plan amendment's delta-verifier "
                                "path (%s) — nobody's unit output: drop it from owns:, and "
                                "declare it under inputs: if the unit reads it (prodsim/F-131)"
                                % (rel, u["id"], g, dv))
                    break
            # engine/F-127 (v0.7.7): FORMATS §9 — under runs/ a unit writes its
            # OWN run's reports/<unit>*.md and evidence/<unit>/, nothing else.
            # Refused: another literal run's tree, the archive, a reserved
            # lane directory, another unit's report or evidence. A same-run
            # path outside reports/evidence is reported, not refused: signed
            # plans carry them (findings/ files, shared evidence directories)
            # and --boundary re-grades ownership on signed plans.
            segs = g.split("/")
            if segs[0] == P["runs_dir"].rstrip("/") and len(segs) > 1:
                run_seg, tail = segs[1], "/".join(segs[2:])
                reserved = set(F["runs_layout"].get("reserved_dirs") or [])
                if any(ch in run_seg for ch in "*?["):
                    own_notes.append("%s '%s' (a glob in the run segment)" % (u["id"], g))
                elif run_seg != run_id:
                    msgs.append("%s: %s owns '%s', which is under %s — %s, not this run (%s). A "
                                "unit writes only runs/%s/reports/%s.md and runs/%s/evidence/%s/ "
                                "(FORMATS §9): drop the entry, or declare the path under inputs: "
                                "if the unit only reads it (engine/F-127)"
                                % (rel, u["id"], g, "/".join(segs[:2]),
                                   "a reserved directory" if run_seg in reserved
                                   else "another run's tree",
                                   run_id, run_id, u["id"], run_id, u["id"]))
                else:
                    um = re.match(ps["unit_run_segment"], tail) if ps.get("unit_run_segment") else None
                    if um and um.group(1) != u["id"]:
                        msgs.append("%s: %s owns '%s', which is %s's report or evidence — a unit "
                                    "writes only its own reports/%s.md and evidence/%s/ (FORMATS "
                                    "§9): give the path to %s, or declare it under inputs: "
                                    "(engine/F-127)"
                                    % (rel, u["id"], g, um.group(1), u["id"], u["id"], um.group(1)))
                    elif next((o for o in plan["units"] if o["id"] != u["id"] and any(
                            _reaches(g, c) for c in _unit_paths(o["id"]))), None) is not None:
                        other = next(o["id"] for o in plan["units"] if o["id"] != u["id"] and any(
                            _reaches(g, c) for c in _unit_paths(o["id"])))
                        msgs.append("%s: %s owns '%s', which reaches %s's report or evidence — a "
                                    "unit writes only its own reports/%s.md and evidence/%s/ "
                                    "(FORMATS §9): narrow the entry to this unit's own paths "
                                    "(engine/F-127, ADV-R15a-06)"
                                    % (rel, u["id"], g, other, u["id"], u["id"]))
                    elif not um and tail and not any(
                            fnmatch.fnmatch(g, o) or fnmatch.fnmatch(g + "/", o)
                            for o in ps["orch_owned_paths"]):
                        own_notes.append("%s '%s'" % (u["id"], g))
        expanded[u["id"]] = (s, u["owns"])
    if own_notes:
        notes.append("note: %d owns: entr%s under %s/ outside the owning unit's own "
                     "reports/<unit>*.md and evidence/<unit>/ (FORMATS §9) — not refused in this "
                     "release, reported so the next plan homes them: %s%s (engine/F-127)"
                     % (len(own_notes), "y is" if len(own_notes) == 1 else "ies are",
                        P["runs_dir"].rstrip("/"), "; ".join(own_notes[:3]),
                        " …" if len(own_notes) > 3 else ""))
    ids = [u["id"] for u in plan["units"]]
    for i in range(len(ids)):
        for j in range(i + 1, len(ids)):
            a, ga = expanded[ids[i]]
            b, gb = expanded[ids[j]]
            inter = a & b
            if inter:
                msgs.append("%s and %s both own %d existing file(s): %s"
                            % (ids[i], ids[j], len(inter), ", ".join(sorted(inter)[:3])))
            for x in ga:
                for y in gb:
                    if x == y:
                        msgs.append("%s and %s declare the identical path '%s'"
                                    % (ids[i], ids[j], x))
                    else:
                        px, py = _static_prefix(x), _static_prefix(y)
                        if px and py and (px == py or px.startswith(py + "/")
                                          or py.startswith(px + "/")):
                            msgs.append("%s '%s' and %s '%s' have nested path prefixes "
                                        "— ownership may overlap" % (ids[i], x, ids[j], y))

    # F-58 (v0.7.2): declared cross-unit inputs must be DELIVERABLE. Under the
    # branch model a wave-N unit's tree carries only waves <N, so an input is
    # reachable iff some OTHER unit at a STRICTLY LOWER wave owns it. A plan
    # that consolidates work into one unit and consumes it from a same-wave
    # peer passed eight revisions and seven adversarial reviews before an
    # executor would have met a path that does not exist — the check is a
    # plan-time lint precisely so the cost lands at G2, not mid-wave.
    def _wave(u):
        try:
            return int(u["fields"].get("wave") or 0)
        except (TypeError, ValueError):
            return 0

    def _consumes_at(u):
        # prodsim/F-104 (v0.7.5): a unit re-dispatched at a later boundary
        # consumes from the tree cut at THAT boundary, which carries every
        # lower wave; `wave:` stays what GATE-8 reads for the unit's outputs.
        try:
            d = int(u["fields"].get("dispatched_at_wave") or 0)
        except (TypeError, ValueError):
            d = 0
        return d if d > _wave(u) else _wave(u)
    # advisor/F-202 + prodsim/F-126 + engine/F-139 (v0.7.7): ONE model for a
    # re-dispatched producer. It has two passes, and they are told apart per
    # PATH, not per unit: a path that already EXISTS — tracked at HEAD or
    # present on wow/<run>/int — is an output of the first pass and is
    # available from `wave:`; a path of that unit that exists nowhere yet can
    # only be written by the re-dispatch and is available from
    # `dispatched_at_wave:` (ADV-R12-07's fail-safe reading, confined to the
    # new output it was written for). The old rule moved EVERY output of the
    # unit to the re-dispatch wave, so each consumer that had already run on
    # the first pass was refused and no value of the field passed — the
    # re-dispatch P3 prescribes was unexpressible in three repos.
    int_ref = fill(F["branch_patterns"]["int_ref"], run_id=run_id)
    file_set = set(files)
    _int = {}

    def _int_exists():
        if "exists" not in _int:
            _int["exists"] = bool(git("rev-parse", "--verify", "--quiet", int_ref).strip())
        return _int["exists"]

    def _int_files():
        if "files" not in _int:
            _int["files"] = [f for f in git("ls-tree", "-r", "--name-only", int_ref).split("\n")
                             if f.strip()] if _int_exists() else []
        return _int["files"]

    def _on_int(pth):
        if not _int_exists():
            return False
        if any(ch in pth for ch in "*?["):
            return any(fnmatch.fnmatch(f, pth) for f in _int_files())
        return bool(git("cat-file", "-e", "%s:%s" % (int_ref, pth), rc=True))

    def _exists_now(pth):
        """Tracked at HEAD or on the run's int branch — as a file, a directory
        with a tracked file under it, or a glob that matches one."""
        if any(ch in pth for ch in "*?["):
            return any(fnmatch.fnmatch(f, pth) for f in files) or _on_int(pth)
        return pth in file_set or any(f.startswith(pth + "/") for f in files) or _on_int(pth)

    def _redispatched(v):
        return _consumes_at(v) != _wave(v)

    def _avail(v, pth):
        """The wave from which producer v's `pth` is on a consumer's tree."""
        if not _redispatched(v) or _exists_now(pth):
            return _wave(v)
        return _consumes_at(v)

    def _wave_txt(v):
        return "wave %d%s" % (_wave(v), ", re-dispatched at wave %d" % _consumes_at(v)
                              if _redispatched(v) else "")
    # prodsim/F-131 (v0.7.7): producers that are no unit — ORCH records
    # (prodsim/F-108) and a plan amendment's delta verifier (report+captures).
    producerless = [(og, "ORCH-owned") for og in ps["orch_owned_paths"]] + \
                   [(dg, "delta-verifier") for dg in ps.get("delta_verifier_paths") or []]
    orch_inputs = []   # (unit, path, kind): checked for existence on int at --boundary
    for u in plan["units"]:
        d = u["fields"].get("dispatched_at_wave")
        if d and _consumes_at(u) == _wave(u):
            msgs.append("%s declares dispatched_at_wave: %s, which is not LATER than its wave: %d "
                        "— a re-dispatch runs at a later boundary or it is not a re-dispatch "
                        "(prodsim/F-104)" % (u["id"], d, _wave(u)))
        for inp in u.get("inputs") or []:
            # prodsim/F-108 (v0.7.5): an input under an ORCH-owned glob has no
            # producer UNIT by design — it is accepted here and its existence
            # on int is the wave boundary's question (--boundary).
            kind = next((k for g_, k in producerless
                         if fnmatch.fnmatch(inp, g_) or fnmatch.fnmatch(inp + "/", g_)), None)
            if kind:
                orch_inputs.append((u, inp, kind))
                continue
            # advisor/F-203 (v0.7.7): `<path> @wave-<n>` declares the STATE the
            # unit reads — the file as it stands on the tree cut at wave n,
            # whoever owns the path now. The owner's wave is not consulted.
            qn = (u.get("input_state") or {}).get(inp)
            if qn is not None:
                if qn >= _consumes_at(u):
                    msgs.append("%s: %s (cut at wave %d) declares input '%s @wave-%d' — the state "
                                "named is not from a STRICTLY LOWER wave than the unit's own cut, "
                                "so it cannot be on the unit's branch: name a lower wave, or move "
                                "the unit (advisor/F-203)"
                                % (rel, u["id"], _consumes_at(u), inp, qn))
                elif not _exists_now(inp):
                    msgs.append("%s: %s declares input '%s @wave-%d' — declared as of wave %d but "
                                "the path is not tracked at HEAD and not on %s: a state qualifier "
                                "names a file that already exists; an input still to be written "
                                "is declared bare and needs a lower-wave producer (advisor/F-203)"
                                % (rel, u["id"], inp, qn, qn, int_ref))
                continue
            producers = [v for v in plan["units"] if v["id"] != u["id"]
                         and any(fnmatch.fnmatch(inp, o) or inp == o
                                 or (_static_prefix(o) and
                                     inp.startswith(_static_prefix(o) + "/"))
                                 for o in v["owns"])]
            if not producers:
                msgs.append("%s declares input '%s' that NO other unit owns — the input has "
                            "no producer, so the executor meets a missing path and the good "
                            "outcome is only a park (F-58; an ORCH-written record is declarable "
                            "when it sits under an ORCH-owned path, prodsim/F-108; a delta "
                            "verifier's report or evidence/AM-<nn>/ capture likewise, "
                            "prodsim/F-131)" % (u["id"], inp))
                continue
            deliver = [v for v in producers if _avail(v, inp) < _consumes_at(u)]
            if not deliver:
                v0 = producers[0]
                if _redispatched(v0) and not _exists_now(inp):
                    why = (" — '%s' exists neither at HEAD nor on %s, so only %s's re-dispatch can "
                           "write it and it counts from wave %d: move the consumer to a later "
                           "wave; an output of %s's first pass is one that already exists "
                           "(advisor/F-202, prodsim/F-126, engine/F-139)"
                           % (inp, int_ref, v0["id"], _consumes_at(v0), v0["id"]))
                elif _exists_now(inp):
                    why = (" — the path exists now: if the unit reads the state it has at a lower "
                           "wave, declare `%s @wave-<n>` (advisor/F-203)" % inp)
                else:
                    why = ""
                msgs.append("%s (wave %d%s) declares input '%s' produced by %s (%s) — not "
                            "a STRICTLY LOWER wave, so the input cannot be on the consumer's "
                            "branch under the wave-cut model (F-58: the same-wave-producer "
                            "case adversarial review missed twice)%s"
                            % (u["id"], _wave(u),
                               ", consuming at wave %d" % _consumes_at(u)
                               if _consumes_at(u) != _wave(u) else "",
                               inp, v0["id"], _wave_txt(v0), why))
            else:
                for v in deliver:
                    # cut at the SAME boundary as the producer's re-dispatch:
                    # the consumer gets the first pass, never the re-dispatch.
                    if _redispatched(v) and _consumes_at(v) == _consumes_at(u):
                        notes.append("note: %s is cut at wave %d, the boundary %s is re-dispatched "
                                     "at — it reads '%s' as %s's wave-%d pass left it; a consumer "
                                     "of what the re-dispatch writes belongs at a later wave "
                                     "(advisor/F-202, prodsim/F-126, engine/F-139)"
                                     % (u["id"], _consumes_at(u), v["id"], inp, v["id"], _wave(v)))
    if boundary is not None:
        try:
            bwave = int(boundary)
        except ValueError:
            return False, ["--boundary takes a wave number"]
        checked = 0
        int_exists = _int_exists()
        for u, inp, kind in orch_inputs:
            if _consumes_at(u) != bwave:
                continue
            checked += 1
            fid = "prodsim/F-108" if kind == "ORCH-owned" else "prodsim/F-131"
            if not int_exists:
                msgs.append("%s is cut at wave %d and declares %s input '%s', but the "
                            "integration branch %s does not exist yet — cut int from the run base "
                            "first (P3 branch model), then write the record there (%s)"
                            % (u["id"], bwave, kind, inp, int_ref, fid))
                continue
            if not _on_int(inp):
                msgs.append("%s is cut at wave %d and declares %s input '%s', which does "
                            "not exist on %s — the %s BEFORE the consuming "
                            "wave is cut, or the dispatch is held (%s)"
                            % (u["id"], bwave, kind, inp, int_ref,
                               "ORCH writes the record" if kind == "ORCH-owned"
                               else "delta verifier's output is merged to int", fid))
        boundary_note = ["boundary %d: %d ORCH-owned or delta-verifier input(s) checked on %s"
                         % (bwave, checked, int_ref)]
    else:
        boundary_note = []

    # platform/F-97 (v0.7.5): reads-vs-declarations — every repo path a task's
    # Action/Verify names must exist or be produced by someone the wave order
    # can deliver; every id a clause names must be allocated somewhere.
    reads_fmt = ps.get("reads_lint")
    if reads_fmt and plan["units"]:
        # DEV-R12-09 (R12b): like GATE-13 (F-107), a SIGNED plan's rows are
        # frozen — only rows added or changed since the signing commit are
        # linted; an uncommitted signature freezes nothing.
        frozen_rows = _signed_frozen_rows(rel)
        tracked = set(files)
        top_dirs = set(f.split("/", 1)[0] for f in files if "/" in f)
        # advisor/F-201 cause 3 (v0.7.7): a path is linted when its first
        # segment is a directory of the repo — and "of the repo" was read off
        # the WORKING TREE, so (i) a directory the run itself will create
        # (named by a unit's owns:/inputs:) was no directory at G2 and every
        # path under it was skipped — the lint was vacuous at the moment it
        # was written for — and (ii) an untracked, git-ignored build directory
        # (target/, after a build) flipped a green plan red. The plan's own
        # declarations now count as directories; ignored ones do not.
        for u_ in plan["units"]:
            for g_ in list(u_["owns"]) + list(u_.get("inputs") or []):
                if "/" in g_ and not any(ch in g_.split("/", 1)[0] for ch in "*?["):
                    top_dirs.add(g_.split("/", 1)[0])
        on_disk = set(d for d in os.listdir(ROOT) if os.path.isdir(rp(d)) and not d.startswith("."))
        on_disk -= top_dirs
        if on_disk:
            ignored = set(x.rstrip("/") for x in
                          git("check-ignore", *sorted(d + "/" for d in on_disk)).split("\n") if x.strip())
            top_dirs |= on_disk - ignored
        path_tok = re.compile(reads_fmt["path_token"])
        punct = reads_fmt.get("trailing_punct") or ""
        run_prefix = P["runs_dir"].rstrip("/") + "/" + run_id + "/"
        plan_txt = read(path)
        run_txt = ""
        for b, _d, fs in os.walk(rp(P["runs_dir"], run_id)):
            for fn in fs:
                if fn.endswith(".md") and os.path.join(b, fn) != path:
                    run_txt += read(os.path.join(b, fn)) + "\n"
        # ADV-R12-09a (R12b): a CV/PARK id from a PRIOR run (which P2 now loads)
        # is allocated in the archive; the archive's reports are searched too.
        arch_dir = rp(F["runs_layout"]["archive_dir"])
        if os.path.isdir(arch_dir):
            for b, _d, fs in os.walk(arch_dir):
                for fn in fs:
                    if fn.endswith(".md"):
                        run_txt += read(os.path.join(b, fn)) + "\n"
        accept = F["verify_lint"]["accept_marker"]
        reported = set()

        def _tok(m):
            return m.group(1).strip("`'\"").rstrip(punct)

        def _owned_by(u, pth):
            return any(fnmatch.fnmatch(pth, o) or pth == o
                       or (_static_prefix(o) and pth.startswith(_static_prefix(o) + "/"))
                       for o in u["owns"])

        def _declared_input(u, pth):
            # a path under a declared directory input is declared (class of
            # prodsim/F-131: `inputs: runs/<id>/evidence/AM-12` + a named file)
            return any(pth == i or pth.startswith(i + "/") or fnmatch.fnmatch(pth, i)
                       for i in (u.get("inputs") or []))
        for u in plan["units"]:
            for t in u["tasks"]:
                cells_txt = " ".join(x for x in (t.get("action") or "", t.get("verify") or ""))
                # advisor/F-204 (v0.7.7): the marker exempts the paths and ids
                # written AFTER it in the row — not the row. `if accept in
                # cells_txt: continue` let one marker for a build-output path
                # hide every other undeliverable path and unallocated id.
                marker_tail = _marker_tail(t)
                ex_paths = set(_tok(m) for m in path_tok.finditer(marker_tail))
                ex_dirs = tuple(x for x in ex_paths if x.endswith("/"))
                has_marker = accept in " ".join(
                    (t.get(k) or "") for k in ("action", "verify", "nonvac"))
                unnamed = (" — the row carries '%s' and does not name this after it: the marker "
                           "exempts only the paths and ids it names (advisor/F-204)" % accept
                           ) if has_marker else ""
                if frozen_rows is not None and frozen_rows.get(t["id"]) == (
                        (t.get("verify") or "").strip(), (t.get("nonvac") or "").strip(),
                        (t.get("action") or "").strip()):
                    continue   # DEV-R12-09: signed at G2 and unchanged since
                for pm in path_tok.finditer(cells_txt):
                    pth = _tok(pm)
                    if pth.split("/", 1)[0] not in top_dirs or "*" in pth or pth.endswith("/"):
                        continue
                    if pth in ex_paths or (ex_dirs and pth.startswith(ex_dirs)):
                        continue   # advisor/F-204: named after the marker
                    if (t["id"], pth) in reported:
                        continue   # ADV-R12-09c: once per (task, path)
                    if pth in tracked or os.path.exists(rp(pth)):
                        continue
                    if _owned_by(u, pth) or _declared_input(u, pth):
                        continue
                    # a unit's own reports/evidence, or a LOWER-wave unit's
                    # (ADV-R12-09b: delivered by the branch model like owns:)
                    rm_ = re.search(r"/(?:reports|evidence)/(U[1-9][0-9]*)(?:[-./]|$)", pth)
                    if pth.startswith(run_prefix) and rm_:
                        who = rm_.group(1)
                        # advisor/F-202 + prodsim/F-126 + engine/F-139: the same
                        # per-path availability the inputs rule reads (_avail)
                        if who == u["id"] or any(v["id"] == who and _avail(v, pth) < _consumes_at(u)
                                                 for v in plan["units"]):
                            continue
                    if any(_owned_by(v, pth) and _avail(v, pth) < _consumes_at(u)
                           for v in plan["units"] if v["id"] != u["id"]):
                        continue
                    reported.add((t["id"], pth))
                    msgs.append("%s task %s names path '%s' which exists nowhere the wave order can "
                                "deliver: not tracked at HEAD, not under this unit's owns:/inputs:, "
                                "not owned by a lower-wave unit — a clause pointing at nothing "
                                "survives review and fails at execution; declare it, or accept "
                                "THIS path deliberately with '%s %s — <reason>' (platform/F-97)%s"
                                % (u["id"], t["id"], pth, accept, pth, unnamed))
                for kind in reads_fmt["id_kinds"]:
                    pat = F["ids"][kind].strip("^$")
                    for im in re.finditer(pat, cells_txt):
                        rid = im.group(0)
                        # the id is allocated OUTSIDE the task's own row(s)
                        rest = "\n".join(ln for ln in (plan_txt + "\n" + run_txt).split("\n")
                                         if t["id"] not in ln)
                        if re.search(r"(?<![\w-])" + re.escape(rid) + r"(?![\w-])", rest):
                            continue
                        if re.search(r"(?<![\w-])" + re.escape(rid) + r"(?![\w-])", marker_tail):
                            continue   # advisor/F-204: named after the marker
                        msgs.append("%s task %s names %s and nothing in the plan or the run tree "
                                    "allocates it — an id a clause references is a row somewhere, "
                                    "or the clause points at nothing (platform/F-97)%s"
                                    % (u["id"], t["id"], rid, unnamed))

    # (c) every auto task has a verify command, in the column the header names
    empty = set(x.strip().lower() for x in ps["task_verify_empty"])
    for u in plan["units"]:
        for c in u.get("missing_columns", []):
            msgs.append("%s task table has no '%s' column (plan_schema.task_table_columns)"
                        % (u["id"], c))
        for g in u["owns"]:
            if (fnmatch.fnmatch(g, fill(F["runs_layout"]["reports"], run_id="*") + "*")
                    or fnmatch.fnmatch(g + "/", fill(F["runs_layout"]["reports"], run_id="*") + "*")) and \
                    not any(fnmatch.fnmatch(g, w) for w in ps["agent_writable_paths"]):
                msgs.append("%s owns '%s' under reports/ but it is not an AGENT-writable path "
                            "(%s) — FORMATS §9" % (u["id"], g, ", ".join(ps["agent_writable_paths"])))
        for t in u["tasks"]:
            # F-39 fix 3 (v0.7.1): a row admitted with an id the trailer
            # grammar cannot express is a task that can never be committed —
            # refused at G2 (an edit) instead of at the first commit (a wave).
            tid = (t.get("id") or "").strip().strip("`")
            if tid and t.get("header_seen") is not False and \
                    not re.match(F["ids"]["task"], tid):
                if re.search(r"\.T", tid):
                    msgs.append("%s task id %r cannot be expressed as a [T:] trailer — the "
                                "legal form is <run-id>.T<nn> with an optional letter suffix "
                                "(ids.task); signed against this id, the task is uncommittable "
                                "(F-39)" % (u["id"], tid))
                else:
                    # OBL-PKG-20 / audit §5.4: with admission by table
                    # membership, an unreadable id is an INVALID task, loudly
                    # — no longer an invisible row whose verify nothing reads.
                    msgs.append("%s task id %r is not a fully-qualified task id (ids.task: "
                                "<run-id>.T<nn> with an optional letter suffix) — the row is "
                                "real work no [T:] trailer can commit (F-13/F-39)"
                                % (u["id"], tid))
            # F-18 (v0.6.4): a row whose cell count disagrees with its header
            # parses into a DIFFERENT table than the one written, and every
            # later message then blames the wrong cell. Name the real cause.
            if t.get("header_n") and t["cells_n"] != t["header_n"]:
                msgs.append("%s task %s: %d columns expected, %d found — an unescaped '|' in a "
                            "cell (a shell pipe?). Escape it as \\| or route the command "
                            "through a file (F-18)"
                            % (u["id"], t["id"], t["header_n"], t["cells_n"]))
            if not ps.get("task_verify_required"):
                break
            if not t["header_seen"]:
                msgs.append("%s task %s sits in a table with no '%s' column header — GATE-8 "
                            "cannot tell which cell is the verify command"
                            % (u["id"], t["id"], ps["verify_column"]))
                continue
            v = (t["verify"] or "").strip()
            if v.lower() in empty:
                msgs.append("%s task %s has no verify command" % (u["id"], t["id"]))
            elif v.startswith(ps["task_verify_exempt_marker"]):
                if ps["manual_owner_marker"] not in v:
                    msgs.append("%s task %s is MANUAL but names no %s"
                                % (u["id"], t["id"], ps["manual_owner_marker"]))
        for f, spec in ps["unit_fields"].items():
            if spec["required"] and not u["fields"].get(f):
                msgs.append("%s is missing required field '%s:'" % (u["id"], f))
            if spec.get("kind") == "enum" and u["fields"].get(f) and \
                    u["fields"][f] not in spec["values"]:
                msgs.append("%s field '%s: %s' is not one of %s"
                            % (u["id"], f, u["fields"][f], spec["values"]))

    # (b) coverage matrix present and total
    if not plan["coverage"]:
        msgs.append("no Coverage matrix section, or no AC rows in it")
    spec_path = plan["spec"]
    if not spec_path:
        msgs.append("PLAN.md header has no 'spec:' line — cannot check coverage totality")
    else:
        spec_txt = read(rp(spec_path))
        if not spec_txt:
            msgs.append("PLAN.md spec: points at %s, which does not exist" % spec_path)
        else:
            acs = _spec_acs(spec_txt)
            if not acs and ps.get("spec_must_declare_acs"):
                msgs.append("%s declares no parseable AC rows — 'every AC mapped' would be "
                            "vacuously true. State the ACs as table rows (%s | ...)"
                            % (spec_path, F["ids"]["acceptance_criterion"]))
            unmapped = sorted(acs - set(plan["coverage"].keys())) \
                if ps.get("coverage_must_be_total") else []
            if unmapped:
                msgs.append("coverage matrix is not total: %d AC(s) unmapped: %s"
                            % (len(unmapped), ", ".join(unmapped)))
            for ac, tasks in plan["coverage"].items():
                if tasks.strip().lower() in empty:
                    msgs.append("coverage matrix maps %s to no task" % ac)
    return (len(msgs) == 0), msgs + notes + boundary_note + _subject_note("GATE-8", len(plan["units"]))


# --------------------------------------------------------------------------
# GATE-9 — gate-closure record
# --------------------------------------------------------------------------
def _spec_successor(spec_rel):
    """`<stem>-v<N>.md` → `<stem>-v<N+1>.md` (stem split at the RIGHTMOST
    -v<N>.md, numeric — prodsim/F-76), or None when the name carries no
    version. The one place the successor of a spec file is computed."""
    sm = re.match(r"^(.*)-v([0-9]+)\.md$", spec_rel or "")
    return "%s-v%d.md" % (sm.group(1), int(sm.group(2)) + 1) if sm else None


def _governing_artifact(gate, run_id, spec):
    jm = F["jira_mapping"]
    kind = jm["closing_gates"].get(gate)
    if kind == "plan" and run_id:
        return _resolve_target(fill(F["plan_schema"]["file"], run_id=run_id)) or \
            fill(F["plan_schema"]["file"], run_id=run_id)
    if kind == "spec":
        if spec:
            return spec
        if run_id:
            # F-15 (v0.6.3): with --run and no --spec this fell through to a
            # sorted glob and graded whichever spec sorts LAST — a different
            # run's spec, chosen alphabetically. Resolve through the named
            # run's plan the way GATE-2's _governing_sources does, and refuse
            # rather than guess when that fails (the G-11 principle).
            # DEV-R12-23c (R12b): an archived run's plan is still the governing record
            plan_rel = _resolve_target(fill(F["plan_schema"]["file"], run_id=run_id)) or \
                fill(F["plan_schema"]["file"], run_id=run_id)
            if os.path.isfile(rp(plan_rel)):
                m = re.search(F["plan_schema"]["spec_header"], read(rp(plan_rel)), re.M)
                if m:
                    if gate == "G4":
                        # prodsim/F-76 (v0.7.3): the plan's spec: header names
                        # v<N> — the spec the plan was planned AGAINST — while
                        # P4 produces v<N+1> and the [PO] close line puts the
                        # G4 signature THERE. The resolver and the playbook
                        # disagreed by exactly one version, for every run, by
                        # construction. Resolve EXACTLY v(N+1) when it exists
                        # and is not a blocked draft (ADV-5: never 'highest' —
                        # an abandoned v3, or a legacy tokenless record in the
                        # wrong file, must not close G4; that is F-15's own
                        # bug one door over). Stem split at the RIGHTMOST
                        # -v<N>.md, numeric compare.
                        nxt = _spec_successor(m.group(1))
                        if nxt:
                            if os.path.isfile(rp(nxt)):
                                head2 = "\n".join(read(rp(nxt)).split("\n")[:jm["header_lines"]])
                                if not re.search(r"^status:\s*blocked-draft", head2, re.M):
                                    return nxt
                    return m.group(1)
            return None
        specs = matching_docs([P["specs_glob"]])
        return specs[-1] if specs else None
    return None


def _signed_records(txt):
    """engine/F-123 + engine/F-162 + prodsim/F-119 (v0.7.7): EVERY `signed:`
    record in the header window, in file order. A spec reconciled in place
    carries its G1 record and its G4 record; every reader took 'the record' to
    be the first match, which made header order silently load-bearing (G4
    could not close below G1, and a record listed first reset the drift
    baseline). One reader, used by GATE-9 and GATE-13."""
    jm = F["jira_mapping"]
    # ADV-R15b-03 (R15b): read on MENTION-MASKED text — reading every record
    # (not only the first) turned a fenced EXAMPLE of a G4 line in the header
    # into the closing record. A fenced block and an HTML comment are mention
    # channels (line structure kept, so the window is the same 25 lines).
    head = "\n".join(_signed_view(txt).split("\n")[:jm["header_lines"]])
    return list(re.finditer(jm["signoff_record"], head, re.M))


def _signed_view(txt):
    """The text signature records are read on: fenced blocks and HTML comments
    blanked, line count preserved (ADV-R15b-03)."""
    return _blank_html_comments(_strip_fenced_blocks(txt or ""))


def _record_baseline(rel, recs):
    """The commit the signature baseline is anchored on: for each record line
    the commit that (most recently) introduced it, and of those the OLDEST —
    the first signature still standing in the header. Listing a newer record
    first no longer moves the baseline (engine/F-145: a `signed: G4` line
    placed above G1 hid an un-amended edit). '' when no record is committed."""
    intros = []
    for line in sorted(set(r.group(0) for r in recs)):
        # ADV-R15b-07 (R15b): the OLDEST commit that changed the number of
        # occurrences of the record text, not the newest — a later commit
        # QUOTING the signature (in a code span, an AM note) became the
        # "introducing" commit and every earlier silent edit fell out of
        # intro..HEAD.
        hits = [x for x in git("log", "--format=%H", "-S", line, "--", rel).split("\n") if x.strip()]
        if hits:
            intros.append(hits[-1])
    if len(intros) < 2:
        return intros[0] if intros else ""
    order = {h: n for n, h in enumerate(
        x for x in git("log", "--format=%H", "--", rel).split("\n") if x.strip())}
    return max(intros, key=lambda c: order.get(c, -1))


def _signed_norm(txt):
    """engine/F-124 + engine/F-123 + engine/F-145 (v0.7.7): a signed artifact
    with everything that is NOT content removed — the signature lines
    themselves (jira_mapping.non_content_lines) and P5 step 3's archive
    re-point of run citations (runs_layout.archive_repoint). Two versions
    equal under this are the same contract."""
    jm, rl = F["jira_mapping"], F["runs_layout"]
    # ADV-R15b-02 (R15b): the first cut dropped every LINE, anywhere in the
    # file, on which a signature pattern matched — so text appended to a
    # `signed:` line, or a body line `status: … SIGNED …`, was "not content"
    # and a signed spec could be widened with no AM record. Read on the
    # mention-masked view; only the MATCHED record text is removed and the
    # line goes only when nothing else is on it; a status line goes only when
    # the WHOLE line is the signature status (jira_mapping.signed_status_line).
    # No header-window test: a signature line added above shifts every line
    # below it, and a pure record line carries no contract wherever it sits.
    drop = [re.compile(jm[k]) for k in jm.get("non_content_lines", [])]
    lines = (txt or "").split("\n")
    view = _signed_view(txt).split("\n")
    kept = []
    for n, ln in enumerate(lines):
        if n < len(view) and view[n] == ln:
            rest = ln
            for d in drop:
                rest = d.sub("", rest)
            if rest != ln:
                if not rest.strip():
                    continue
                ln = rest
        kept.append(ln)
    repoint = re.compile(fill(rl["archive_repoint"], archive_dir=re.escape(rl["archive_dir"])))
    runs = P["runs_dir"].rstrip("/")
    return repoint.sub(lambda m: "%s%s/%s/" % (m.group(1), runs, m.group(2)), "\n".join(kept))


def _tokenless_g4(gate, run_id, a, recs, plan_rel):
    """ADV-R16-02 (R16b): `--gate G4 --run <id>` on a header in which NO record
    names G4. DOC-R15-02 counted `signed:` records of any kind then and now;
    the count closed G4 on the G1 line whenever the G1 line and the PLAN
    signature shared a commit, whenever a `signed: G1` / `signed: G2` /
    duplicate line was added later, and whenever the PLAN carried no
    signature — and printed "the G4 record" for a record that was not one.
    A count cannot say WHICH gate a tokenless line signs, so the rule is now
    read off the artifact: G4 closes a run on a `signed: G4` record. ONE
    legacy shape stays green, and it must be established positively — the
    file is the v<N+1> this run's reconciliation minted, carrying its one
    close line:
      (1) the header has exactly ONE `signed:` record;
      (2) the file is the successor (v<N+1>) of the spec the run's PLAN names;
      (3) that one record does not also stand in the predecessor's header (a
          copy of v<N> that carried the G1 line over is not a close);
      (4) the file did not exist before the run's PLAN was signed (git: absent
          from the parent of _run_window_anchor — "added, not modified, since").
    Anything else is refused with the one remedy: the token.
    Returns (refusal or None, note or None)."""
    rec = recs[0].group(0) if recs else ""
    planned, nxt = None, None
    if plan_rel:
        pm = re.search(F["plan_schema"]["spec_header"], read(rp(plan_rel)), re.M)
        planned = os.path.normpath(pm.group(1)) if pm else None
        nxt = _spec_successor(planned)
    here = os.path.normpath(a)
    why = None
    if len(recs) != 1:
        why = ("its header carries %d `signed:` records (%s) and which of them — if any — is this "
               "run's close cannot be read from the file"
               % (len(recs), ", ".join(r.group(1) or "tokenless" for r in recs)))
    elif planned is None:
        why = ("run %s's PLAN is missing or names no `spec:` — whether %s is the version this run "
               "minted cannot be read" % (run_id, a))
    elif here == planned:
        why = ("%s is the spec run %s's PLAN was signed against, not a version this run minted — "
               "its one tokenless record may be the sign-off the plan was made under (G1) or an "
               "earlier iteration's close" % (a, run_id))
    elif here != nxt:
        why = ("%s is not %s, the version this run's reconciliation mints from the PLAN's "
               "`spec: %s`" % (a, nxt or "a v<N+1>", planned))
    anchor = _run_window_anchor(run_id) if why is None else ""
    if why is None:
        prev = read(rp(planned)) or (git("show", "%s:%s" % (anchor, planned)) if anchor else "")
        if " ".join(rec.split()) in [" ".join(r.group(0).split()) for r in _signed_records(prev)]:
            why = ("its one record `%s` also stands in %s's header — the predecessor's sign-off "
                   "carried over by the copy, not this run's close" % (rec, planned))
    if why is None and anchor and git("ls-tree", "--name-only", "%s~1" % anchor, "--", a).strip():
        why = ("%s already existed before run %s's PLAN was signed (commit %s) — it is not a "
               "version this run produced" % (a, run_id, anchor[:7]))
    if why is not None:
        return ("%s cannot close run %s against %s: no record in its header names %s, and %s. "
                "Add the gate token: `signed: %s <date> ev:jira{KEY-nn}` — a further header line, "
                "in any order; when this run's close line is already there WITHOUT the token (the "
                "pre-0.7.7 P4 Close wording), put the token on that line (`signed: <date> …` → "
                "`signed: %s <date> …`): a signature line is not content, no AM record is owed "
                "(ADV-R16-02, DOC-R15-02, prodsim/F-119)"
                % (gate, run_id, a, gate, why, gate, gate)), None
    return None, ("%s closes on a legacy TOKENLESS record: %s is the v<N+1> run %s added%s, its "
                  "header carries exactly one `signed:` record and that record is not in %s's "
                  "header. NOT PROVED: that the one line signs %s — only the token says so; new "
                  "sign-offs carry it (ADV-R16-02)"
                  % (gate, a, run_id,
                     " (absent before %s)" % anchor[:7] if anchor else
                     " (its PLAN is not committed, so 'added by this run' was not checked)",
                     planned, gate))


def _iteration_binding(gate, run_id, a, recs):
    """prodsim/F-119 face 2 (v0.7.7): on a spec reconciled in place, the
    PREVIOUS iteration's `signed: G4` line satisfied the next iteration's G4
    close. Count-and-compare, no format change: the header must carry more
    <gate>-token records now than at the commit where the run's PLAN was
    first signed. Returns (refusal or None, note or None); for a header that
    names the gate, every case the comparison cannot be made is a note, never
    a refusal. A header with NO record naming the gate is _tokenless_g4's
    (ADV-R16-02): refused unless it is the one legacy shape."""
    jm = F["jira_mapping"]
    n_now = sum(1 for r in recs if r.group(1) == gate)
    plan_tpl = fill(F["plan_schema"]["file"], run_id=run_id)
    plan_rel = _resolve_target(plan_tpl)
    skip = "%s iteration binding not checked: %%s (prodsim/F-119)" % gate
    if plan_rel is not None and _walk_archived(plan_rel):
        return None, skip % ("run %s is archived — a closed run is not re-graded" % run_id)
    if not n_now:
        return _tokenless_g4(gate, run_id, a, recs, plan_rel)
    if plan_rel is None or not _signed_records(read(rp(plan_rel))):
        return None, skip % ("run %s's PLAN carries no signed: record" % run_id)
    shas = [x for x in git("log", "--format=%H", "--no-renames", "-G", jm["signoff_line_grep"],
                           "--", *_archive_rewrites(plan_tpl)).split("\n") if x.strip()]
    if not shas:
        return None, skip % ("the PLAN's signed: record is not committed yet")
    g2 = shas[-1]

    def _count(ref):
        return sum(1 for r in _signed_records(git("show", "%s:%s" % (ref, a)))
                   if r.group(1) == gate)
    n_then = _count(g2)
    if n_now > n_then:
        return None, ("%s record is this iteration's: %d %s record(s) in %s when run %s's PLAN "
                      "was signed (%s), %d now (prodsim/F-119)"
                      % (gate, n_then, gate, a, run_id, g2[:7], n_now))
    if n_then > _count("%s~1" % g2):
        return None, skip % ("the %s record and the PLAN signature landed in ONE commit (%s, a "
                             "squash) — the order of the two signatures cannot be read" % (gate, g2[:7]))
    # ADV-R15b-06 (R15b): "all predate this run" was false for an operator who
    # REPLACED the previous iteration's line with this run's — the count is
    # what is compared, and the message says so.
    return ("%s cannot close run %s against %s: no %s record added since the run's PLAN was "
            "signed (commit %s) — the header carried %d %s record(s) then and carries %d now: "
            "a previous iteration's sign-off does not close this one, and this run's line is "
            "ADDED, never written over the previous one (replacing a line leaves the count "
            "where it was); add THIS run's own `signed: %s <date> ev:jira{KEY-nn}` line to "
            "the header (a further line, in any order) (prodsim/F-119)"
            % (gate, run_id, a, gate, g2[:7], n_then, gate, n_now, gate)), None


def gate_9(artifacts=None, gate=None, run_id=None, spec=None):
    jm = F["jira_mapping"]
    msgs = []

    if gate:
        if gate not in jm["closing_gates"]:
            return False, ["%s is not a closing gate (%s)"
                           % (gate, ", ".join(sorted(jm["closing_gates"])))]
        a = _governing_artifact(gate, run_id, spec)
        if not a:
            if run_id:
                return False, ["%s cannot resolve its governing %s from run %s (no plan, or no "
                               "spec: header) — refusing to guess from a glob; pass --spec "
                               "(F-15)" % (gate, jm["closing_gates"][gate], run_id)]
            return False, ["%s closes against a %s artifact, and none was found — pass --spec or "
                           "--run" % (gate, jm["closing_gates"][gate])]
        atxt = read(rp(a))
        recs = _signed_records(atxt)
        if not recs:
            hint = ""
            if gate == "G4":
                # ADV-R9-10 (v0.7.3 R9): the F-76 --spec hint fired only on the
                # token-mismatch branch — the pre-0.7.3 layout (signed record
                # living in v<N>, v<N+1> a draft) routes HERE, and the refusal
                # left the operator with a true statement and no route.
                hint = ("; note G4 resolved the highest successor spec — if the signed "
                        "record lives in an earlier version, pass --spec with the file "
                        "that carries it (prodsim/F-76, ADV-R9-10)")
            return False, ["%s cannot close: %s has no 'signed: [G<n>] <date> ev:jira{KEY-nn}' "
                           "record in its header%s" % (gate, a, hint)]
        # F-15 (v0.6.3): the record used to carry no gate token, so any gate's
        # sign-off satisfied any gate — a superseded spec's G1 record closed
        # G4. A token, when present, must match; legacy tokenless records
        # remain valid.
        # engine/F-123 + engine/F-162 + prodsim/F-119 (v0.7.7): the token is
        # looked for among ALL the header's records, in any order — a spec
        # reconciled in place carries G1 and G4, and reading only the first
        # one refused the shape P4 step 3 prescribes.
        m = next((r for r in recs if r.group(1) == gate), None) or \
            next((r for r in recs if not r.group(1)), None)
        if m is None:
            tokens = []
            for r in recs:
                if r.group(1) not in tokens:
                    tokens.append(r.group(1))
            hint = ""
            if gate == "G4":
                km = re.search(jm["kind_header"], "\n".join(atxt.split("\n")[:jm["header_lines"]]), re.M)
                if km and km.group(1) in jm.get("reconcile_in_place_kinds", []):
                    hint = ("; this spec is `kind: %s`, which reconciles IN PLACE (P4 step 3) — "
                            "there is no v<N+1>: the G4 sign-off is a further `signed: G4 <date> "
                            "ev:jira{KEY-nn}` line in THIS header, beside the %s record, in any "
                            "order (engine/F-162)" % (km.group(1), "/".join(tokens)))
                else:
                    # prodsim/F-76 fix 4: the refusal names the likely cause — the
                    # reader was debugging a true statement about the wrong file.
                    hint = ("; note G4 closes against the RECONCILED spec v<N+1>, which the plan "
                            "does not name — if this resolved to v<N>, pass --spec with the "
                            "reconciled spec (prodsim/F-76)")
            said = ("its record signs %s, not %s" % (tokens[0], gate) if len(tokens) == 1 else
                    "its records sign %s — none signs %s" % (", ".join(tokens), gate))
            return False, ["%s cannot close against %s: %s — a sign-off attests the gate it "
                           "names (F-15)%s" % (gate, a, said, hint)]
        if run_id and gate in jm.get("iteration_bound_gates", []):
            refusal, note = _iteration_binding(gate, run_id, a, recs)
            if refusal:
                return False, [refusal]
            if note:
                msgs.append(note)
        msgs.append("%s closure record present in %s%s"
                    % (gate, a, " (gate token %s)" % m.group(1) if m.group(1) else
                       " (legacy tokenless record — new sign-offs carry the gate: "
                       "'signed: %s <date> ev:jira{...}')" % gate))
        artifacts = artifacts or [a]

    unscoped = artifacts is None
    if artifacts is not None and not gate:
        # prodsim/F-142 (v0.7.7): a NAMED artifact that does not exist was
        # skipped by the empty-read test below and the gate passed without it.
        artifacts, _nn, refusals = _named_paths("gate-9", artifacts)
        if refusals:
            return False, refusals
    if artifacts is None:
        artifacts = matching_docs([P["specs_glob"]])
        artifacts += _untracked_matching((fill(F["plan_schema"]["file"], run_id="*"),))
        artifacts = sorted(set(artifacts))
    for a in artifacts:
        txt = read(rp(a))
        if not txt:
            continue
        head = "\n".join(txt.split("\n")[:jm["header_lines"]])
        claims_signed = re.search(jm["signed_status_token"], head, re.M)
        recs = _signed_records(txt)
        if claims_signed and not recs:
            msgs.append("%s claims SIGNED but has no 'signed: <date> ev:jira{KEY-nn}' record" % a)
        if recs and not claims_signed:
            msgs.append("%s carries a signed: record but its status is not SIGNED" % a)
        # F-29 (v0.6.3): real runs amend signed artifacts — legitimately, by PO
        # decision — and nothing recorded that the text changed after the
        # signature. A signed artifact modified after the commit that
        # introduced its record must carry an AM-<nn> amendment record, so a
        # PO signing at the next gate sees how much postdates the signature.
        if recs:
            intro = _record_baseline(a, recs)
            after = [x for x in git("log", "--format=%H", "%s..HEAD" % intro, "--", a).split("\n")
                     if x.strip()] if intro else []
            dirty = intro and bool(git("diff", "--name-only", "HEAD", "--", a).strip())
            if after or dirty:
                # platform/F-71 (v0.7.4): the old test — ANY AM-<nn> anywhere
                # in the document — was a one-time toll: the first amendment a
                # document ever received satisfied it permanently, and a spec
                # with un-propagated PO rulings was absent from the failure
                # list while nine others were named. The amendment record is
                # tied to the MODIFICATION: the AM count must have GROWN since
                # the commit that introduced the signature (count-and-compare,
                # F-71's fix 1 — no format change, mechanically checkable).
                # platform/F-103 + prodsim/F-106 (v0.7.5): tokens → RECORD
                # lines; a citation of another document's AM-05 (or the
                # substring inside `PAM-05`) is not this document's record.
                am_re = re.compile(F["ids"]["amendment_record"], re.M)
                # the comparison base is the state BEFORE the latest
                # modification — comparing against the signature commit would
                # itself be a one-time toll one step later (one amendment
                # licensing every subsequent silent change; F-71's own
                # non-vacuity case: signed + one amendment + modified again
                # with no new amendment must FAIL).
                # engine/F-124 + engine/F-123 + engine/F-145 (v0.7.7): "the
                # latest modification" is the latest CONTENT modification — a
                # commit (or working-tree change) that only adds a signature
                # line, or only re-points run citations into the archive
                # (P5 step 3), changes no contract and is skipped; the walk
                # goes newest → oldest to the first commit that is neither, so
                # a silent edit followed by a signature or a re-point is
                # still refused.
                prev_txt, where = None, None
                if dirty:
                    head_txt = git("show", "HEAD:%s" % a)
                    if _signed_norm(head_txt) != _signed_norm(txt):
                        prev_txt, where = head_txt, "the uncommitted change"
                if prev_txt is None:
                    for c in after:
                        before = git("show", "%s~1:%s" % (c, a))
                        if not before.strip() and intro:
                            before = git("show", "%s:%s" % (intro, a))
                        if _signed_norm(before) != _signed_norm(git("show", "%s:%s" % (c, a))):
                            prev_txt, where = before, "commit %s" % c[:7]
                            break
                if prev_txt is not None:
                    # prodsim/F-132 (v0.7.7, DESIGN — decided by recommendation):
                    # a fix-forward fold of a signed amendment is recorded as a
                    # FURTHER dated line under the same id; the count is of
                    # record lines OR of distinct ids, whichever grew.
                    prev_ids, now_ids = am_re.findall(prev_txt), am_re.findall(txt)
                    grew = len(now_ids) > len(prev_ids) or len(set(now_ids)) > len(set(prev_ids))
                    if not grew:
                        # advisor/F-205 (v0.7.7): the suggested id was count+1,
                        # an id that already exists whenever the document's
                        # ids are not dense (AM-01, AM-03 → "add AM-03",
                        # forever). The next id is this document's highest + 1
                        # (FORMATS §1: each document numbers its own).
                        nxt = max([int(x.rsplit("-", 1)[1]) for x in now_ids] or [0]) + 1
                        msgs.append("%s was modified after the commit that introduced its signed: "
                                    "record and its AM-<nn> count did not grow across the latest "
                                    "content modification — %s (%d record line(s) before this "
                                    "change, %d after) — an amendment "
                                    "records THIS modification, not the document's history: add a "
                                    "record LINE `AM-%02d — <YYYY-MM-DD> — <who> — <what changed; widens "
                                    "scope: yes/no>` (only this shape counts, FORMATS §1; a citation of "
                                    "another document's AM-nn does not; a repair of an existing "
                                    "amendment may instead add a further dated line under ITS id, "
                                    "prodsim/F-132; a signature-only commit and a pure archive "
                                    "re-point are not modifications, engine/F-124); the "
                                    "signature line and the text it signs are otherwise drifting "
                                    "apart with no trace (F-29, platform/F-71, advisor/F-205)"
                                    % (a, where, len(prev_ids), len(now_ids), nxt))
    bad = [m for m in msgs if "claims SIGNED" in m or "not SIGNED" in m or "F-29" in m]
    # platform/F-85 (v0.7.5): the registry called GATE-9 always-one-subject
    # "by design" — true of the --gate form, false of the form every sweep
    # runs, which iterates a glob-derived list and said nothing about its
    # size. The unscoped form states its subject; --gate stays unlabelled.
    if unscoped:
        msgs = msgs + _subject_note("GATE-9", len(artifacts))
    return (len(bad) == 0), msgs


# --------------------------------------------------------------------------
# GATE-10 — divergence diff produced, evidenced and fully classified
# --------------------------------------------------------------------------
def _expected_pairs():
    """platform/F-73 (v0.7.4): FORMATS §10 assumed every tracker workflow has
    a Deferred/Backlog status; a workflow without one made DEFERRED
    permanently unrepresentable and charged a classification round at every
    gate that deferred scope — and the only green path was relabeling the
    work, the exact anti-pattern the divergence diff exists to catch. The
    repo names its local equivalents in wow.config.json
    jira.status_conventions — either `<status>_equivalent: "<Jira status>"`
    (the shape one pilot adopted) or `equivalents: {"DEFERRED": ["Intake"]}`
    — and the engine merges them into the §10 table."""
    jm = F["jira_mapping"]
    expected = {k: list(v) for k, v in jm["expected"].items()}
    conv = (cfg().get("jira") or {}).get("status_conventions") or {}
    for k, v in conv.items():
        if k.endswith("_equivalent") and isinstance(v, str):
            expected.setdefault(k[:-len("_equivalent")].upper(), []).append(v)
    for k, v in (conv.get("equivalents") or {}).items():
        vals = [v] if isinstance(v, str) else list(v)
        expected.setdefault(k.upper(), []).extend(vals)
    return expected


def _walk_items(run_id):
    """prodsim/F-86: every RUN-REPORT item P4 step 2 must classify — rows whose
    status is FAILED/BLOCKED/PARKED (by header-resolved status column, whole
    row otherwise) plus every plan-defect id — read on fence-stripped text."""
    rr_rel = _resolve_target(fill(F["report_row_schema"]["file"], run_id=run_id))
    if rr_rel is None:
        return None
    rr = rp(rr_rel)
    txt = _strip_fenced_blocks(read(rr))
    sv = F["status_vocab"]
    items = []
    # prodsim/F-127 + prodsim/F-145 (v0.7.7): P4 step 2 makes an OPEN
    # `## defects` row a walk item; the engine enrolled it only when its first
    # cell was a DEF-plan id, so a run whose only open items were `VF-…`
    # defect rows owed "no walk artifact". Section-aware: inside the defects
    # section an OPEN row enrols by its WHOLE first cell, any id family.
    # ACTIVE runs only — an archived run keeps the population it closed with.
    archived = _walk_archived(rr_rel)
    defects_re = re.compile(F["report_row_schema"]["defects_section"], re.I)
    section = {"defects": False}

    def _lines():
        for ln in txt.splitlines():
            if ln.lstrip().startswith("#"):     # a heading (fences are stripped above)
                section["defects"] = bool(defects_re.match(ln.strip()))
            yield ln
    # platform/F-98 (v0.7.5): plan-defect ids were enrolled by a bare token
    # scan over the whole RUN-REPORT — a DEF-plan in a COMPLETED row's
    # evidence cell, or the two endpoints of a range "found and repaired at
    # G2a", became walk items with no class that fits (P4 had no "resolved,
    # nothing owed"), so closed records were routed into the registry F-51
    # keeps for open obligations. Rows govern: a DEF-plan id is enrolled from
    # a row's FIRST cell when that row's status is walkable, with ranges
    # expanded by the rule GATE-2 applies to requirement ranges; an id that
    # has a row anywhere is never enrolled from prose; an id with NO row at
    # all is still enrolled from prose (fail-safe: seeing more).
    dp = F["ids"]["plan_defect"].strip("^$")
    walkable = tuple(sv.get("walkable_statuses", ["FAILED", "BLOCKED", "PARKED"]))
    rowed_ids = set()

    def _expand_first_cell(cell):
        ids = [m.group(0) for m in re.finditer(dp, cell)]
        if len(ids) == 2 and re.search(re.escape(ids[0]) + r"\s*(?:…|\.\.\.|-|–|to)\s*" + re.escape(ids[1]), cell):
            a, b = int(ids[0].rsplit("-", 1)[1]), int(ids[1].rsplit("-", 1)[1])
            if a <= b:
                stem = ids[0].rsplit("-", 1)[0]
                return ["%s-%02d" % (stem, n) for n in range(a, b + 1)]
        return ids
    for kind, cells, colmap, _hdr in _table_scan(_lines()):
        if kind != "row" or not cells:
            continue
        status_cells = cells
        if colmap is not None:
            idx = next((colmap[c.lower()] for c in sv["status_columns"] if c.lower() in colmap), None)
            if idx is not None:
                status_cells = [cells[idx]] if idx < len(cells) else []
        first = cells[0].strip().strip("`")
        first_ids = _expand_first_cell(first)
        rowed_ids.update(first_ids)
        # DEV-R12-18 (R12b): a `## defects` row with status OPEN is an open
        # defect — walkable for a DEF-plan-keyed row anywhere, and (v0.7.7,
        # prodsim/F-127) for ANY first cell inside the defects section.
        # ADV-R15b-05 (R15b): with NO status column resolved, status_cells is
        # the whole row and "starts with the letters OPEN" enrolled a FIXED
        # defect described as "Open redirect on /login" — a false refusal.
        # In a resolved status column the cell IS a status (prefix test, as
        # before); in an unresolved row a cell is a status only when it reads
        # as one (_status_cell_is).
        resolved = status_cells is not cells
        is_open = any(
            _status_cell_is(c, tuple(sv.get("walkable_defect_statuses", ["OPEN"])), resolved)
            for c in status_cells)
        defect_open = is_open and (bool(first_ids) or
                                   (section["defects"] and not archived and bool(first)))
        if defect_open or any(_status_cell_is(c, walkable, resolved) for c in status_cells):
            if first_ids:
                for rid in first_ids:
                    if rid not in items:
                        items.append(rid)
            elif first and first not in items:
                items.append(first)
    for m in re.finditer(dp, txt):
        if m.group(0) not in items and m.group(0) not in rowed_ids:
            items.append(m.group(0))
    return items


def _status_cell_is(cell, statuses, resolved):
    """ADV-R15b-05 (R15b): does this cell state one of `statuses`? In a
    header-resolved status column: the cell starts with the status (any
    case), as it always has. In a row with no resolved status column every
    cell is a candidate, and prose that merely BEGINS with the word ("Open
    redirect on /login", "Failed logins are rate-limited") is not a status:
    the cell must start with the status in UPPER CASE as a whole word
    (`FAILED ev:cmd{…}`), or — in any case — consist of the status alone or
    the status followed by punctuation (`Open`, `open — awaiting fix`)
    (status_vocab.unresolved_status_tail)."""
    c = (cell or "").strip()
    if resolved:
        return c.upper().startswith(tuple(statuses))
    tail = F["status_vocab"]["unresolved_status_tail"]
    for s in statuses:
        if re.match(re.escape(s) + r"\b", c) or \
                re.match(re.escape(s) + tail, c, re.I):
            return True
    return False


def _walk_po_rows(wtxt):
    """DEV-R15-02 (R15b): every walk row whose `tier` cell says PO, with its
    decision cell — [(item id, class cell, decision cell or None when the
    table has no decision column, raw line)]. Tier and decision columns are
    NAMED BY THE HEADER (P4 step 2: cells 1–2 keep their position, tier and
    overrule are named by the header) — runs_layout.walk_tier_column /
    walk_decision_columns; a table without a tier column has no PO-tier rows
    (the three-cell v0.7.6 row is untouched)."""
    rl = F["runs_layout"]
    out = []
    for kind, cells, colmap, _hdr in _table_scan(wtxt.splitlines()):
        if kind != "row" or len(cells) < 2 or colmap is None:
            continue
        ti = colmap.get(rl["walk_tier_column"])
        if ti is None or ti >= len(cells):
            continue
        # ADV-R16-03: case-insensitive — `po`, `P.O.`, `product owner` are
        # the PO's rows too (a case-sensitive `^PO\b` let them stand undecided).
        tier = re.sub(rl["walk_class_strip"], "", cells[ti])
        if not re.match(rl["walk_po_tier"], tier, re.I):
            continue
        di = next((colmap[h] for h in sorted(colmap) if any(
            h.startswith(d) for d in rl["walk_decision_columns"])), None)
        dec = None if di is None else (cells[di] if di < len(cells) else "")
        out.append((cells[0].strip().strip("`"), cells[1], dec, "|".join(cells)))
    return out


def _walk_archived(rel):
    """True when a resolved run artifact lives under runs_layout.archive_dir —
    the run is archived, and v0.7.7's new walk rules report instead of
    re-grading it (a run closed under the old engine stays closed)."""
    return (rel or "").startswith(F["runs_layout"]["archive_dir"].rstrip("/") + "/")


def _walk_class(cell):
    """prodsim/F-127 / engine/F-132 / engine/F-150 (v0.7.7): the walk class a
    classification cell states, or None. Decoration stripped, lowercased,
    spaces/underscores joined with `-` (P4 writes `fix iteration`, formats
    `fix-iteration`); the cell must START with a member of walk_classes —
    `fix iteration → r2` is a class, `TBD`, `banana` and an empty cell are not."""
    rl = F["runs_layout"]
    c = re.sub(rl["walk_class_strip"], "", cell or "").lower()
    c = re.sub(rl["walk_class_join"], "-", c.strip())
    return next((k for k in sorted(rl["walk_classes"], key=len, reverse=True) if c.startswith(k)), None)


def _walk_po_decision(cell):
    """ADV-R16-03 (R16b): the decision a PO-tier row's decision cell STATES —
    a walk class, a confirm word, or None. The R15b rule was a prefix test:
    `confirmation pending`, `confirm with PO — pending`, `deferred to the PO —
    not yet decided` and `defer? TBD` all closed a PO row. Exactly two shapes
    now (runs_layout.$walk_po_cell_comment): a confirm word as a whole word
    whose tail is only walk_confirm_tail material, or a walk class as a whole
    token (walk_decision_token_end) whose remainder carries no
    walk_decision_placeholder marker."""
    rl = F["runs_layout"]
    c = re.sub(rl["walk_class_strip"], "", cell or "").strip()
    end = rl["walk_decision_token_end"]
    for w in rl["walk_confirm_words"]:
        m = re.match(re.escape(w) + end, c, re.I)
        if m:
            return w if re.match(rl["walk_confirm_tail"], c[m.end():], re.I) else None
    for k in sorted(rl["walk_classes"], key=len, reverse=True):
        pat = ("(?:-|%s)" % rl["walk_class_join"]).join(re.escape(part) for part in k.split("-"))
        m = re.match(pat + end, c, re.I)
        if m:
            return None if re.search(rl["walk_decision_placeholder"], c[m.end():], re.I) else k
    return None


def _walk_check(run_id):
    """prodsim/F-86 (v0.7.4): P4's walk had no artifact and no batching rule,
    so a mid-walk finding's only move was 'raise it now' — two items out of
    twenty consumed a context window before the walk was enumerated. The
    walk artifact is P4's park: one row per item with its classification;
    G4 close is refused while an item the RUN-REPORT carries is absent.
    Returns (refusals, stats): stats is None when there is no population,
    else {enrolled, classified, walk, archived}."""
    rl = F["runs_layout"]
    items = _walk_items(run_id)
    if items is None:
        # DEV-R12-06 (R12b): no RUN-REPORT at either path — nothing owed is
        # not the same as nothing FOUND; say which.
        return ["G4 close: no %s for run %s at its path or the archive rewrite — the walk "
                "has no population to check, and that is not a pass (DEV-R12-06)"
                % (os.path.basename(F["report_row_schema"]["file"]), run_id)], None
    if not items:
        return [], None
    wrel = _resolve_target(fill(rl["walk"], run_id=run_id)) or fill(rl["walk"], run_id=run_id)
    wp = rp(wrel)
    if not os.path.isfile(wp):
        return ["G4 close: %s carries %d failed/blocked/parked/defect item(s) (%s%s) and there "
                "is no walk artifact %s — P4 step 2's walk is enumerated there, one row per "
                "item with its classification, and findings surfaced mid-walk land there to be "
                "disposed of TOGETHER at the gate, not serially (prodsim/F-86)"
                % (fill(F["report_row_schema"]["file"], run_id=run_id), len(items),
                   ", ".join(items[:4]), " …" if len(items) > 4 else "", wrel)], None
    wtxt = _strip_fenced_blocks(read(wp))
    # a walk row's FIRST cell is the RUN-REPORT row's first cell (the item id,
    # DEF-plan-<nn> for defects); word-bounded, so U1 never satisfies U10.
    wrows = [_cells(ln) for ln in wtxt.splitlines()
             if ln.count("|") >= 2 and not _is_separator(ln)]
    wrows = [cs for cs in wrows if cs]
    firsts = [cs[0].strip().strip("`") for cs in wrows]
    missing = [i for i in items if not any(re.fullmatch(re.escape(i), c) for c in firsts)]
    if missing:
        return ["G4 close: %d of %d walk item(s) absent from %s: %s%s — every failed/blocked/"
                "parked/defect item in the RUN-REPORT (an OPEN `## defects` row included, "
                "whatever its id family — prodsim/F-127) is a walk row whose FIRST cell is that "
                "item's id (FORMATS §1 walk row: `| <item id> | <classification> | <disposition + "
                "basis> | <tier> | <overrule> |`) "
                "before the gate closes (prodsim/F-86)"
                % (len(missing), len(items), wrel, ", ".join(missing[:4]),
                   " …" if len(missing) > 4 else "")], None
    # prodsim/F-127 (+F-129, F-144) / engine/F-132 / engine/F-150 (v0.7.7):
    # the class cell is READ. An item is classified when one of its rows
    # states a walk class in cell 2; an empty cell and a word outside the
    # vocabulary are two different omissions and are named separately.
    archived = _walk_archived(wrel)
    empty, foreign, classified = [], [], 0
    for i in items:
        cells2 = [(cs[1] if len(cs) > 1 else "") for cs, f in zip(wrows, firsts)
                  if re.fullmatch(re.escape(i), f)]
        if any(_walk_class(c) for c in cells2):
            classified += 1
        elif any(re.sub(rl["walk_class_strip"], "", c).strip() for c in cells2):
            foreign.append("%s (`%s`)" % (i, next(c for c in cells2 if c.strip()).strip()[:30]))
        else:
            empty.append(i)
    po_rows = _walk_po_rows(wtxt)
    stats = {"enrolled": len(items), "classified": classified, "walk": wrel, "archived": archived,
             "po_rows": len(po_rows)}
    vocab = ", ".join(rl["walk_classes"])
    out = []
    if empty and not archived:
        out.append("G4 close: %d of %d walk item(s) carry no classification in %s: %s%s — cell 2 "
                   "of each item's row states its class (one of: %s; spaces for hyphens are "
                   "read) before the gate closes: the preparer proposes it, the ORCH or — for "
                   "PO-tier rows — the PO confirms or overrules it (P4 step 2); a walk whose "
                   "class cells are empty is a draft, not a walk "
                   "(prodsim/F-127, engine/F-132)"
                   % (len(empty), len(items), wrel, ", ".join(empty[:4]),
                      " …" if len(empty) > 4 else "", vocab))
    if foreign and not archived:
        out.append("G4 close: %d of %d walk item(s) in %s carry a classification that is not a "
                   "walk class: %s%s — cell 2 starts with one of: %s (a status word such as "
                   "`parked` or a placeholder such as `TBD` says what the item IS, not where it "
                   "goes) (engine/F-150, prodsim/F-127)"
                   % (len(foreign), len(items), wrel, ", ".join(foreign[:4]),
                      " …" if len(foreign) > 4 else "", vocab))
    # DEV-R15-02 (R15b, DESIGN — decided in the PO's absence, flagged for
    # veto): the walk row's tier says who decides, and the gate certified
    # `N/N classified` on the preparer's PROPOSAL alone — a `PO`-tier row
    # whose overrule cell read `TBD` closed G4. The smallest rule that cannot
    # pass on a proposal nobody confirmed: a PO-tier row's decision cell
    # states the DECIDED class (one of the five — the same class is a
    # confirmation, another is an overrule) or a confirm word
    # (runs_layout.walk_confirm_words). ACTIVE runs only.
    undecided = []
    for rid, _c2, dec, _ln in po_rows:
        if not _walk_po_decision(dec):
            undecided.append("%s (%s)" % (rid, "no `%s` column" % rl["walk_decision_columns"][0]
                                          if dec is None else "`%s`" % (dec.strip()[:30] or "empty")))
    if undecided and not archived:
        out.append("G4 close: %d of %d PO-tier walk row(s) in %s carry no PO decision: %s%s — a "
                   "row whose `%s` cell says PO is the PO's to decide (P4 step 2), and cell 2 "
                   "is only the preparer's proposal: the `%s` cell states the decided class "
                   "(one of: %s — the PO who agrees writes the same class, or `%s`), before "
                   "the gate closes; the class or `%s` is the cell's first word, whole — "
                   "`%s` may be followed only by a date, `by PO` or an ev: citation, and a "
                   "placeholder (`TBD`, `pending`, `?`, `not yet decided`) before or after "
                   "the word is not a decision (DEV-R15-02, ADV-R16-03)"
                   % (len(undecided), len(po_rows), wrel, ", ".join(undecided[:4]),
                      " …" if len(undecided) > 4 else "", rl["walk_tier_column"],
                      rl["walk_decision_columns"][0], vocab, rl["walk_confirm_words"][0],
                      rl["walk_confirm_words"][0], rl["walk_confirm_words"][0]))
    if out:
        return out, stats
    # platform/F-98 fix 3 (v0.7.5): the fifth class, `resolved-in-run`, routes
    # nowhere and therefore MUST cite the repairing commit/amendment (F-51's
    # `discharged: <date> ev:…` applied to the walk) — an uncited "resolved"
    # is the assertion the walk exists to refuse. v0.7.7: the class is read
    # through _walk_class, so `resolved in run` (spaces) owes the citation too.
    rclass = F["runs_layout"].get("walk_resolved_class", "resolved-in-run")
    bad = []
    for ln in wtxt.splitlines():
        cs = _cells(ln)
        if len(cs) < 2 or _is_separator(ln):
            continue
        if _walk_class(cs[1]) == rclass and \
                not re.search(F["evidence"]["opener"], _mask_inline_code(ln)):
            bad.append(cs[0].strip().strip("`"))
    # DEV-R15-02 (R15b): the citation rule follows the DECIDED class — a PO
    # overrule to `resolved-in-run` arrived in the decision cell and owed
    # nothing, because only cell 2 was read.
    for rid, _c2, dec, ln in po_rows:
        if not archived and _walk_po_decision(dec) == rclass and rid not in bad and \
                not re.search(F["evidence"]["opener"], _mask_inline_code(ln)):
            bad.append(rid)
    if bad:
        return ["G4 close: walk row(s) classified `%s` carry no ev: citation: %s — this class "
                "routes nowhere, so it cites the repairing commit or amendment (ev:commit{…} / "
                "ev:file{…}) or it is an assertion, not a resolution (platform/F-98; a "
                "backticked ev: is a mention)" % (rclass, ", ".join(bad[:4]))], stats
    return [], stats


def gate_10(run_id, gate):
    jm = F["jira_mapping"]
    if not run_id:
        return False, ["gate-10 needs --run <run-id>"]
    rel = fill(jm["divergence_record"], run_id=run_id, gate=gate)
    p = rp(rel)
    if not os.path.isfile(p):
        return False, ["no divergence record at %s. GATE-10 requires the git-Jira diff at gate "
                       "open; if MCP was unavailable, record the deferral there and in %s"
                       % (rel, fill(jm["offline_deferral"]["record"], run_id=run_id))]
    txt = read(p)
    msgs, unclassified, rows = [], [], 0
    class_col = git_col = jira_col = None
    header, saw_class_table = None, False
    for i, line in enumerate(txt.split("\n"), 1):
        if line.count("|") < 3:
            # F-56 (v0.7.2): a table ends at its first non-pipe line, and the
            # parse state resets WITH it — without the reset, every later
            # pipe-bearing line in the record read as a divergence row: a
            # second table's rows AND its header (reported as a divergence
            # named 'Item'), and an ev:cmd citation whose regex alternation
            # carries pipes. The author's workaround was to write worse
            # evidence, which is the direction a gate must never push.
            class_col = git_col = jira_col = None
            header = None
            continue
        cells = _cells(line)
        if _is_separator(line):
            if header:
                class_col = _table_column(header, jm["classification_column"])
                git_col = _table_column(header, jm["git_column"])
                jira_col = _table_column(header, jm["jira_column"])
                saw_class_table = saw_class_table or class_col is not None
            continue
        if class_col is None:
            header = cells
            continue
        if not cells or not cells[0]:
            continue
        # DEV-R11-07 (R11b): a row recording an expected-consistent pair is NOT
        # a divergence — it used to be noted as one and then counted as an
        # unclassified divergence in the same breath, so the only green path
        # was classifying a non-divergence (the relabeling F-73 set out to end).
        consistent = False
        if git_col is not None and jira_col is not None and \
                git_col < len(cells) and jira_col < len(cells):
            g, j = cells[git_col].strip().upper(), cells[jira_col].strip()
            exp = _expected_pairs()
            if g in exp and j in exp[g]:
                consistent = True
                msgs.append("note: %s:%d records %s/%s, which IS expected-consistent per "
                            "FORMATS §10 (incl. wow.config.json jira.status_conventions) — not "
                            "a divergence; the row needs no classification and may be dropped"
                            % (rel, i, g, j))
        rows += 1
        got = cells[class_col].strip().lower() if class_col < len(cells) else ""
        if got in ("—", "–", "-", "n/a"):
            got = ""   # DEV-R12-21 (R12b): the dash every table uses for "none" IS empty
        # an expected-consistent row with an EMPTY classification is not a
        # divergence; a non-vocabulary word in the column is a defect either way
        if got not in jm["classifications"] and not (consistent and got == ""):
            unclassified.append("%s:%d %s" % (rel, i, cells[0]))

    if rows == 0:
        if re.search(jm["no_divergence_statement"], txt, re.M | re.I):
            if jm.get("no_divergence_requires_evidence") and \
                    not re.search(F["evidence"]["any"], txt):
                return False, msgs + ["%s asserts 'no divergences' with no ev: citation of the "
                                      "query that produced it. An empty diff is a claim like any "
                                      "other." % rel]
            return True, msgs + ["%s records no divergences, with evidence" % rel] + _subject_note("GATE-10", 0)
        if not saw_class_table:
            return False, msgs + ["%s has no '%s' column — GATE-10 reads the classification from "
                                  "that column, not from anywhere in the row"
                                  % (rel, jm["classification_column"])]
        return False, msgs + ["%s has no divergence rows and no explicit 'no divergences' "
                              "statement" % rel]

    if re.search(jm["offline_deferral"]["claim_marker"], txt, re.I):
        q = rp(fill(jm["offline_deferral"]["record"], run_id=run_id))
        if not re.search(jm["offline_deferral"]["marker"], read(q), re.M | re.I):
            return False, msgs + ["%s reports MCP unavailable but %s carries no open gate-10 item "
                                  "— the deferral is recorded nowhere that will be chased"
                                  % (rel, os.path.relpath(q, ROOT))]
    if unclassified:
        return False, msgs + ["%d divergence(s) unclassified in the %s column (need one of %s): %s"
                              % (len(unclassified), jm["classification_column"],
                                 "/".join(jm["classifications"]), "; ".join(unclassified[:5]))]
    return True, msgs + ["%d divergence(s), all classified" % rows] + _subject_note("GATE-10", rows)


# --------------------------------------------------------------------------
# dispatch
# --------------------------------------------------------------------------
def _opt(args, flag):
    if flag in args:
        i = args.index(flag)
        if i + 1 < len(args) and not args[i + 1].startswith("--"):
            return args[i + 1]
    return None


def _list_opt(args, flag):
    if flag not in args:
        return []
    out, i = [], args.index(flag) + 1
    while i < len(args) and not args[i].startswith("--"):
        out.append(args[i])
        i += 1
    return out


# prodsim/F-94 amendment (v0.7.5): `--run` is read by nine gates and by the
# sweep, so a reader had every reason to expect `gate-3 --run` to mean
# something — and the dispatcher neither consumed nor rejected it. Every gate
# names the flags it READS; any other --flag is refused before the gate runs.
GATE_FLAGS = {
    "gate-1": set(), "gate-2": {"--run", "--spec", "--close"}, "gate-3": {"--paths", "--run"},
    "gate-4": {"--run"}, "gate-5": {"--staged", "--sweep", "--paths", "--run"},
    "gate-6": {"--area", "--run", "--deps", "--no-probe"}, "gate-7": {"--p5", "--run"},
    "gate-8": {"--run", "--boundary"}, "gate-9": {"--paths", "--gate", "--run", "--spec"},
    "gate-10": {"--run", "--gate"}, "gate-11": {"--staged", "--paths"},
    "gate-12": {"--kind", "--ref"}, "gate-13": {"--run"}, "gate-14": {"--paths", "--staged"},
    "gate-15": {"--paths", "--run", "--p5"},
    "parity": set(),
}


def run_gate(name, args):
    known = GATE_FLAGS.get(name)
    if known is not None:
        unread = [a for a in args if a.startswith("--") and a not in known]
        if unread:
            return False, ["%s does not read %s — a flag a gate ignores is a scope the caller "
                           "believes was graded and was not; this gate reads: %s (prodsim/F-94)"
                           % (name, ", ".join(unread), ", ".join(sorted(known)) or "no flags")]
    if name == "gate-1":
        positional = [a for a in args if not a.startswith("--")]
        if not positional:
            return False, ["gate-1 needs the commit message file (the commit-msg hook passes $1)"]
        return gate_1(positional[0])
    if name == "gate-2":
        return gate_2(run_id=_opt(args, "--run"), spec=_opt(args, "--spec"),
                      close=("--close" in args))
    if name == "gate-3":
        return gate_3(_list_opt(args, "--paths") or None, run_id=_opt(args, "--run"))
    if name == "gate-4":
        return gate_4(run_id=_opt(args, "--run"))
    if name == "gate-5":
        if "--staged" in args:
            return gate_5(staged=True)
        if "--sweep" in args:
            return gate_5(paths=_list_opt(args, "--paths") or None, sweep=True,
                          run_id=_opt(args, "--run"))
        return gate_5(paths=_list_opt(args, "--paths") or None)
    if name == "gate-6":
        return gate_6(area=_opt(args, "--area"), run_id=_opt(args, "--run"),
                      deps=(_list_opt(args, "--deps") or None),
                      probe=("--no-probe" not in args))
    if name == "gate-7":
        return gate_7(p5=("--p5" in args), run_id=_opt(args, "--run"))
    if name == "gate-13":
        return gate_13(run_id=_opt(args, "--run"))
    if name == "gate-14":
        return gate_14(paths=(_list_opt(args, "--paths") or None), staged=("--staged" in args))
    if name == "gate-15":
        return gate_15(paths=(_list_opt(args, "--paths") or None), run_id=_opt(args, "--run"),
                       p5="--p5" in args)
    if name == "gate-8":
        return gate_8(_opt(args, "--run"), boundary=_opt(args, "--boundary"))
    if name == "gate-9":
        return gate_9(_list_opt(args, "--paths") or None, gate=_opt(args, "--gate"),
                      run_id=_opt(args, "--run"), spec=_opt(args, "--spec"))
    if name == "gate-10":
        return gate_10(_opt(args, "--run"), _opt(args, "--gate") or "G2")
    if name == "parity":
        return check_parity()
    if name == "gate-12":
        return gate_12(kind=_opt(args, "--kind"), ref=_opt(args, "--ref"))
    if name == "gate-11":
        paths = staged_files(include_deleted=F["legacy_freeze"]["include_deletions"]) \
            if "--staged" in args else _list_opt(args, "--paths")
        return gate_11(paths)
    return False, ["unknown gate %s" % name]


def _hooks_dir():
    """The directory git ACTUALLY reads: core.hooksPath if set, else the common
    git dir (inherited by every worktree)."""
    hooks_dir = git("config", "--get", "core.hooksPath").strip()
    if hooks_dir:
        return hooks_dir if os.path.isabs(hooks_dir) else rp(hooks_dir)
    common = git("rev-parse", "--git-common-dir").strip() or ".git"
    common = common if os.path.isabs(common) else rp(common)
    return os.path.join(common, "hooks")


def _render_hook(name):
    """DEV-R11-02: the hook body's ONE home is formats.json install.hook_template;
    install.sh renders the same template, so --check's byte comparison holds."""
    I = F["install"]
    return (I["hook_template"].replace("{marker}", I["hook_marker"])
            .replace("{keep}", I["preserved_hook_suffix"])
            .replace("{gate_lines}", "\n".join(I["hook_gate_lines"][name])))


def hooks_install(check_only=False):
    """`gates.sh hooks --install` — the self-heal for a fresh clone (no hooks:
    .git/hooks is untracked) or a clobbered hook (a second installer, prodsim/
    F-77). Same write discipline as install.sh: a foreign hook is chained
    (moved to <name>.pre-wow), a second different foreign hook rotates the
    older chained copy to .pre-wow.<n> (kept, not run), nothing is destroyed."""
    I = F["install"]
    hooks_dir = _hooks_dir()
    keep = I["preserved_hook_suffix"]
    out, changed = [], 0
    for name in I["hooks"]:
        dst = os.path.join(hooks_dir, name)
        body = _render_hook(name)
        cur = read(dst) if os.path.isfile(dst) else None
        if cur is not None and cur.strip() == body.strip():
            out.append("ok       hook %s" % name)
            continue
        if check_only:
            out.append("%s hook %s" % ("MISSING " if cur is None else
                                       ("FOREIGN " if I["hook_marker"] not in cur else "DRIFTED "), name))
            changed += 1
            continue
        os.makedirs(hooks_dir, exist_ok=True)
        if cur is not None and I["hook_marker"] not in cur:
            kept = dst + keep
            if not os.path.exists(kept):
                os.replace(dst, kept); os.chmod(kept, 0o755)
                out.append("kept     hook %s -> %s%s (chained, runs first)" % (name, name, keep))
            elif read(kept) == cur:
                pass
            else:
                n = 1
                while os.path.exists("%s.%d" % (kept, n)):
                    n += 1
                os.replace(kept, "%s.%d" % (kept, n))
                os.replace(dst, kept); os.chmod(kept, 0o755)
                out.append("kept     hook %s -> %s%s (chained, runs first); previous chained hook "
                           "rotated to %s%s.%d (kept, NOT run — merge it into %s%s if it still "
                           "matters)" % (name, name, keep, name, keep, n, name, keep))
        with open(dst, "w") as fh:
            fh.write(body)
        os.chmod(dst, 0o755)
        out.append("wrote    hook %s (%s)" % (name, os.path.relpath(hooks_dir, ROOT)
                                              if hooks_dir.startswith(ROOT) else hooks_dir))
        changed += 1
    return (changed == 0) if check_only else True, out


def check_parity():
    """OBL-PKG-08 / layer-parity rule (GATES-SPEC v0.5.3): the GATES-SPEC table
    and the engine are two declarations of the same set, and this compares them.
    A spec-only row is legal ONLY with a DESIGNED-NOT-IMPLEMENTED marker naming
    an OPEN obligation. Also the version authority (v0.5.5/N2, v0.5.6/D2):
    formats.json's stamp equals the CHANGELOG top entry, and each versioned doc
    header equals the version of the commit that last modified it."""
    msgs = []
    layer_notes = []
    spec_path = None
    for cand_rel in F["parity"]["spec_locations"]:
        if os.path.isfile(rp(cand_rel)):
            spec_path = rp(cand_rel)
            break
    if spec_path is None:
        return False, ["no GATES-SPEC.md found — parity has no spec side to compare, "
                       "and that is not a pass"]
    text = read(spec_path)
    spec_rows = {}
    for m in re.finditer(r"^\|\s*GATE-(\d+)\s*\|(.*)$", text, re.M):
        spec_rows["GATE-" + m.group(1)] = m.group(2)
    marker_re = re.compile(r"DESIGNED-NOT-IMPLEMENTED\s*[—-]+\s*(OBL-[A-Z0-9]+-[0-9]{2})")
    rows, _problems = _gap_rows()
    open_ids = {r["id_plain"] for r in (rows or []) if r["open"]}
    engine = set(k for k in F["gates"] if not k.startswith("$"))
    for gid, body in sorted(spec_rows.items(), key=lambda kv: int(kv[0].split("-")[1])):
        n = gid.split("-")[1]
        implemented = gid in engine and ("gate_%s" % n) in globals()
        m = marker_re.search(body)
        if implemented:
            continue
        if not m:
            return_msg = ("%s is in GATES-SPEC with no engine counterpart and no "
                          "DESIGNED-NOT-IMPLEMENTED marker — a spec-first change without a "
                          "paired obligation (layer-parity rule)" % gid)
            msgs.append(return_msg)
        elif m.group(1) not in open_ids:
            msgs.append("%s is marked DESIGNED-NOT-IMPLEMENTED under %s, but that obligation "
                        "is not open in %s — a marker pointing at nothing is decoration"
                        % (gid, m.group(1), F["gap_row"]["file"]))
    # F4: the schema half — every schema GATES-SPEC names must exist in formats.json
    for tok in sorted(set(re.findall(F["parity"]["schema_token"], text))):
        if tok not in F:
            msgs.append("GATES-SPEC names schema `%s` but formats.json has no such key — the "
                        "named-schema half of layer parity (verifier F4)" % tok)
    for gid in sorted(engine - set(spec_rows.keys())):
        msgs.append("%s is in the engine registry but has no GATES-SPEC row — the two "
                    "declarations of the gate set disagree" % gid)
    # ---- v0.7.5: a gate whose registry row says "sweep" runs in one. The
    # sweep lists and the `where` cells are two declarations of the same fact;
    # GATE-15 landed in the registry with "sweep" in its cell, and dropping it
    # from sweep.always was invisible to every test (M203 survived).
    # ADV-R13-08 (R13b): the union was checked, so a gate moved from `always` to
    # `p5_only` passed while being vacuous on the run being published. "P5
    # sweep" ⇒ p5_only; any other "sweep" ⇒ always; the lists are disjoint.
    always, p5only = set(F["sweep"]["always"]), set(F["sweep"]["p5_only"])
    for key in sorted(always & p5only):
        msgs.append("%s is in BOTH sweep lists — it would run twice at P5 and the row's `where` can "
                    "name only one (ADV-R13-08)" % key)
    for gid in sorted(engine, key=lambda g: int(g.split("-")[1])):
        where = str(F["gates"][gid].get("where", "")).lower()
        key = gid.lower()
        wants_p5 = "p5" in where and "sweep" in where
        wants_always = "sweep" in where and not wants_p5
        if wants_p5 and key not in p5only:
            msgs.append("%s says `where: %s` in formats.json and is not in sweep.p5_only — a gate "
                        "nothing calls is inert (v0.7.5, ADV-R13-08)" % (gid, where))
        if wants_always and key not in always:
            msgs.append("%s says `where: %s` in formats.json and is not in sweep.always — a gate "
                        "nothing calls at the wave boundary is inert there (v0.7.5, ADV-R13-08)"
                        % (gid, where))
        if "sweep" not in where and key in (always | p5only):
            msgs.append("%s is in a sweep list but its registry row says `where: %s` — the two "
                        "declarations disagree (v0.7.5)" % (gid, where))
    for key in sorted(always | p5only):
        if key.upper() not in engine:
            msgs.append("sweep list names %s and the registry has no such gate (v0.7.5)" % key)
    # ---- platform/F-83 (v0.7.5): a subject label is a promise the engine keeps
    # Four gates declared a label and never emitted it, for two releases; the
    # registry and the call sites are two files the package owns, so their
    # pairing is mechanical. Labelled ⇔ a `_subject_note("<id>"` call site.
    engine_src = read(os.path.join(HERE, "gates.py"))
    called = set(re.findall(r'_subject_note\("(GATE-\d+)"', engine_src))
    labelled = set(g for g in engine if F["gates"][g].get("subject"))
    for gid in sorted(labelled - called):
        msgs.append("%s declares a subject label in formats.json (gates.%s.subject) and gates.py "
                    "never emits it — a PASS over an empty set would read like a PASS "
                    "(platform/F-83)" % (gid, gid))
    for gid in sorted(called - labelled):
        msgs.append("gates.py emits a subject note for %s and formats.json declares no label "
                    "for it — the note is silent (platform/F-83)" % gid)
    # ---- platform/F-92 fix 1 (v0.7.5): no ownership/exemption list may exempt
    # the file that holds it. A four-line insert made plan_schema.
    # agent_writable_paths cover scripts/wow/**, and the run-level ownership
    # check it fed went green on its own manufacture.
    ps = F["plan_schema"]
    for key in ("agent_writable_paths", "orch_owned_paths", "delta_verifier_paths"):
        for glob_ in ps.get(key) or []:
            for guarded in ("scripts/wow/formats.json", "scripts/wow/gates.py", "docs/process/P3-RUN.md"):
                if fnmatch.fnmatch(guarded, glob_):
                    msgs.append("plan_schema.%s contains %r, which matches the package-owned path %s "
                                "— an ownership list that covers its own home is self-licensing "
                                "(platform/F-92)" % (key, glob_, guarded))
                    break
    # ---- F-35 (v0.6.4): the machine home is shared by two regex dialects ----
    # \Z is Python end-of-string and a JavaScript literal 'Z' — one key, two
    # engines, opposite answers (16 healthy quick notes proposed for deletion).
    # A shared regex is only shared if every engine reads the same dialect.
    raw = read(os.path.join(HERE, "formats.json"))
    for badesc in ("\\\\Z", "\\\\A"):
        if badesc.replace("\\\\", "\\") in raw:
            msgs.append("formats.json contains %s — not portable between the Python and "
                        "JavaScript engines that share this file; use $(?![\\s\\S]) / ^ "
                        "(F-35)" % badesc.replace("\\\\", "\\"))
    # ---- reverse direction for lane refs (PF-b, pilot #2 on v0.6.0) ---------
    # check_parity asked only "does the engine have what the docs declare?" —
    # engine-ahead-of-docs was invisible. Every commit-trailer kind must be
    # documented in each lane surface (LANES.md and the resident router), or an
    # operator will not know a legal lane exists at exactly the moment it is
    # the only legal one ([WOW:migrate] was the first instance).
    lane_surfaces = []
    for rel in F["parity"]["lane_docs"]:
        if os.path.isfile(rp(rel)):
            lane_surfaces.append((rel, read(rp(rel))))
        else:
            msgs.append("lane doc %s (parity.lane_docs) does not exist — reverse trailer "
                        "parity has no doc side there" % rel)
    router = None
    for rel in F["parity"]["router_locations"]:
        if os.path.isfile(rp(rel)):
            router = (rel, read(rp(rel)))
            break
    if router:
        lane_surfaces.append(router)
    else:
        msgs.append("no router doc found (%s) — reverse trailer parity has no router side "
                    "to compare, and that is not a pass"
                    % ", ".join(F["parity"]["router_locations"]))
    for kind in sorted(F["commit_trailers"]["kinds"]):
        lit = F["commit_trailers"]["kinds"][kind].get("doc_literal")
        if not lit:
            msgs.append("commit_trailers.kinds.%s has no doc_literal — reverse parity cannot "
                        "check what it cannot name" % kind)
            continue
        for rel, txt in lane_surfaces:
            if lit not in txt:
                msgs.append("trailer %s (kind %s) is in formats.json but undocumented in %s "
                            "— engine-ahead-of-docs, the direction the parity sweep could "
                            "not see (PF-b)" % (lit, kind, rel))
    # ---- version authority --------------------------------------------------
    # platform/F-76 (v0.7.4): ids_expanded is the consumer-facing, matchable
    # form of ids.*; it is GENERATED, so drift between it and the load-time
    # expansion is a defect the sweep catches (a consumer matching a stale
    # expansion is the silent-PASS class the finding measured).
    exp = F.get("ids_expanded")
    if not isinstance(exp, dict):
        msgs.append("formats.json has no ids_expanded block — consumers have no matchable form "
                    "of the id grammar (platform/F-76); run `gates.sh formats-expand`")
    else:
        for k, v in F["ids"].items():
            if k.startswith("$"):
                continue
            if exp.get(k) != v:
                msgs.append("ids_expanded.%s is stale (does not equal the load-time expansion of "
                            "ids.%s) — regenerate with `gates.sh formats-expand` (platform/F-76)"
                            % (k, k))
    # prodsim/F-77 (v0.7.4): an installed repo's hooks are a LAYER, and layer
    # parity is exactly this check's job — a checkout of pre-install history
    # let an old lifecycle installer clobber the WoW pre-commit hook, and
    # nothing routine noticed: .git/hooks is untracked, so the loss is
    # invisible to every diff and review, and GATE-14 (commit-time-only) was
    # simply gone. The sweep runs at every phase boundary, so it asserts the
    # enforcement layer here. Binds only where an INSTALL exists: the config
    # file present AND carrying wow_version (the installer always stamps it;
    # the package repo and bare fixtures carry no such file/key by design).
    c = cfg()
    if os.path.isfile(rp(F["install"]["config_file"])) and c.get("wow_version"):
        # DEV-R11-02 (R11b): .git/hooks is untracked, so EVERY fresh clone and
        # CI checkout starts with no enforcement layer — the refusal names the
        # self-heal (`gates.sh hooks --install`, no package clone needed) and a
        # repo may set enforcement_layer_check: "advisory" for checkouts that
        # never commit (CI), keeping the sweep green there while still saying it.
        mode = str(c.get("enforcement_layer_check") or "block")
        sink = msgs if mode != "advisory" else layer_notes
        hooks_dir = _hooks_dir()
        for h in F["install"]["hooks"]:
            hp = os.path.join(hooks_dir, h)
            where = os.path.relpath(hooks_dir, ROOT) if hooks_dir.startswith(ROOT) else hooks_dir
            if not os.path.isfile(hp):
                sink.append("enforcement layer: hook %s is ABSENT from %s — the gates it carries "
                            "do not run at commit time (a fresh clone or CI checkout starts this "
                            "way: .git/hooks is untracked); run `scripts/wow/gates.sh hooks "
                            "--install` — no package clone needed (prodsim/F-77, DEV-R11-02)"
                            % (h, where))
            elif F["install"]["hook_marker"] not in read(hp):
                sink.append("enforcement layer: hook %s in %s exists and is FOREIGN (no WoW marker) "
                            "— a second installer clobbered ours, most likely a lifecycle script "
                            "from an older checkout (.git/hooks is untracked, so nothing else "
                            "notices); run `scripts/wow/gates.sh hooks --install` — it chains "
                            "the foreign hook and rotates an older chained copy aside, never "
                            "destroys (prodsim/F-77)" % (h, where))
    # platform/F-92 fix 2 (v0.7.5): package-owned files carry an install-time
    # digest; drift is "modified since install" — visible, not forbidden.
    dm = F["install"].get("digest_manifest")
    if dm and os.path.isfile(rp(dm)):
        try:
            recorded = json.load(open(rp(dm))).get("digests") or {}
        except (ValueError, OSError):
            recorded = None
        mode_i = str(cfg().get("package_integrity_check") or "advisory")
        sink_i = msgs if mode_i == "block" else layer_notes
        if recorded is None:
            sink_i.append("%s is unreadable — the package digest manifest cannot be compared "
                          "(platform/F-92)" % dm)
        else:
            drifted = []
            for rel, h in sorted(recorded.items()):
                fp = rp(rel)
                if not os.path.isfile(fp):
                    drifted.append(rel + " (missing)")
                elif hashlib.sha256(open(fp, "rb").read()).hexdigest() != h:
                    drifted.append(rel)
            if drifted:
                # engine/F-154 (v0.7.7): the line named files and no owner. The
                # difference is CONTENT (sha256 of the bytes; mtime and mode
                # are not read); the ORCH routes each file; and the installer
                # now refuses to overwrite one silently (engine/F-136).
                sink_i.append("package-owned file(s) modified since install (%d): %s%s — content "
                              "digest differs. A package file edited in a consumer is either an "
                              "upstream finding or a self-licensing edit: the ORCH routes each "
                              "named file — a %s row (file it upstream) or restore it; the next "
                              "install refuses to overwrite it without --force-package "
                              "(platform/F-92, engine/F-154; %s)"
                              % (len(drifted), ", ".join(drifted[:4]), " …" if len(drifted) > 4 else "",
                                 F["feedback"]["log"],
                                 "blocking: package_integrity_check" if mode_i == "block"
                                 else "advisory; set package_integrity_check: \"block\" to refuse"))
    ch = rp("CHANGELOG.md")
    if not os.path.isfile(ch):
        msgs_note = "version authority: package-repo check — skipped here (no CHANGELOG.md); " \
                    "consumer version truth is wow.config.json's installed stamp"
        if not msgs:
            return True, [msgs_note] + _advisories(layer_notes)
        msgs.append(msgs_note)
    if os.path.isfile(ch):
        m = re.search(r"^##\s*v?([0-9][^\s]*)", read(ch), re.M)
        if m:
            top = m.group(1).replace("-draft", "")
            fv = str(F.get("version", "")).replace("-draft", "").lstrip("v")
            if fv != top:
                msgs.append("formats.json version %r != CHANGELOG top entry v%s — the single "
                            "version authority (CHANGELOG preamble)" % (F.get("version"), top))
            # PO decision 2026-10-07 (v0.7.5 fold): the scheme is x.y.z[-draft]
            # and nothing checked it — a fourth component (`0.7.5.1`) rode in on a
            # widened title regex, and the successor arm truncated it to three,
            # reading two versions as one. Both authorities must match the shape.
            shape = re.compile(F["parity"]["version_shape"])
            for label, val in (("CHANGELOG top entry", m.group(1)), ("formats.json version", str(F.get("version", "")))):
                if not shape.match(val.lstrip("v")):
                    msgs.append("%s %r is not a supported version shape (%s — x.y.z, optionally "
                                "-draft; a fourth component is not a release, it is two versions "
                                "reading as one)" % (label, val, F["parity"]["version_shape"]))
            hdr_re = re.compile(r"DRAFT\s+v([0-9][^\s]*)")
            title_re = re.compile(r"\bv?(" + F["parity"]["version_shape"].strip("^$") + r")\b")
            globs = [d for d in F["parity"]["versioned_docs"] if "*" in d]
            names = [d for d in F["parity"]["versioned_docs"] if "*" not in d and os.path.isfile(rp(d))]
            for doc in sorted(set(matching_docs(globs) + names)):
                dm = hdr_re.search(read(rp(doc)) or "")
                if not dm:
                    continue
                title = git("log", "-1", "--format=%s", "--", doc)
                if not title:
                    continue
                tm = title_re.search(title)
                if not tm:
                    continue  # last commit not version-titled: nothing to compare against
                hv = dm.group(1).replace("-draft", "")
                tv = tm.group(1).replace("-draft", "")
                if hv != tv:
                    msgs.append("%s header says v%s but its last-modifying commit is %r — "
                                "header stamps are last-MODIFIED markers, checked against git "
                                "history (pilot D2)" % (doc, dm.group(1), title.strip()[:50]))
    # ---- audit cycle 3, C6 / C7 / C9 (v0.7.8): three package-repo ratchets ----
    # Patterns and numbers live in formats.json `parity` - this block adds no
    # literal of its own, or it would move the count it guards.
    if os.path.isfile(ch):
        pz = F["parity"]
        ctxt = read(ch)
        heads = [x.start() for x in re.finditer(pz["changelog_entry"], ctxt, re.M)]
        if heads:
            top_entry = ctxt[heads[0]:heads[1] if len(heads) > 1 else len(ctxt)]
            heading = top_entry.split("\n", 1)[0]
            if re.search(pz["released_mark"], heading) and any(
                    re.search(pz["proven_pending"], x) for x in re.findall(pz["proven_claim"], top_entry)):
                msgs.append("CHANGELOG top entry is marked RELEASED while its Proven-against line "
                            "still says pending - a release is stamped after the platform run it "
                            "names, not before (audit cycle 3, C6)")
        ratchet = pz["byte_ratchet"]
        for doc in sorted(set(matching_docs(pz["byte_ratchet_globs"]) + list(ratchet))):
            if not os.path.isfile(rp(doc)):
                continue
            size = os.path.getsize(rp(doc))
            if doc not in ratchet:
                msgs.append("%s (%d bytes) is text agents load and has no entry in "
                            "parity.byte_ratchet - a new loaded file enters with its byte count "
                            "named (audit cycle 3, C7)" % (doc, size))
            elif size > ratchet[doc]:
                msgs.append("%s is %d bytes, over its ratchet of %d (parity.byte_ratchet) - loaded "
                            "text does not grow unseen: cut elsewhere in the file, or raise the "
                            "number in the same commit and say why in the CHANGELOG (audit cycle "
                            "3, C7)" % (doc, size, ratchet[doc]))
        for eng, rule in sorted(pz["literal_ratchet"].items()):
            if not os.path.isfile(rp(eng)):
                continue
            lit = re.compile(rule["pattern"])
            count = sum(1 for ln in read(rp(eng)).split("\n") if lit.search(ln))
            if count > rule["max"]:
                msgs.append("%s holds %d lines with an inline pattern literal, over its ratchet of "
                            "%d (parity.literal_ratchet) - a new pattern goes to formats.json, the "
                            "single machine home (OBL-PKG-17; audit cycle 3, C9)"
                            % (eng, count, rule["max"]))
    # ---- registry successor staleness (OBL-PKG-21, audit A5) -----------------
    # An OPEN obligation whose successor names an ALREADY-SHIPPED version is a
    # version stamp pointing backward: the named event happened and did not
    # discharge the row, so the cell has quietly become fiction — the stale-
    # narrative-state class, in the registry itself (four rows aged this way
    # across four versions before the 2026-09-13 audit caught them). Round
    # labels ("engine round 7") are not machine-comparable and stay a review
    # concern (the monthly audit's checklist); version tokens are checked here.
    def _ver_tuple(v):
        return tuple(int(x) for x in re.findall(r"\d+", v)[:3])
    cur = _ver_tuple(str(F.get("version", "")))
    rows, _probs = _gap_rows()
    # DEV-R12-08 (R12b): this is a PACKAGE-registry rule (the package's own
    # rows name package versions as successors). In a consumer the version in
    # a successor cell is the consumer's upgrade plan, not a release claim —
    # and the arm ran there only when parity had already failed, so a clone
    # and its origin disagreed. Package repo only (CHANGELOG.md present).
    if rows and cur and os.path.isfile(rp("CHANGELOG.md")):
        for r in rows:
            if not r["open"]:
                continue
            # mention-vs-claim, uniformly: a backticked version in the cell is
            # history being cited, not the successor being claimed.
            succ = _mask_inline_code(r.get("successor") or "")
            for vm in re.finditer(r"\bv([0-9]+\.[0-9]+(?:\.[0-9]+)?)", succ):
                if _ver_tuple(vm.group(1)) <= cur:
                    msgs.append("open row %s: successor names v%s, at or before the current "
                                "v%s — that release shipped without discharging the row, so "
                                "the successor is fiction; refresh the cell to the real "
                                "successor (OBL-PKG-21)"
                                % (r["id_plain"], vm.group(1), F.get("version")))
                    break
    return (len(msgs) == 0), msgs + _advisories(layer_notes)


_ADVISORY_PREFIX = "advisory: "


def _advisories(notes):
    """engine/F-154 (v0.7.7): parity's non-blocking notes were printed only in
    the FULL sweep output — which the ORCH, the one actor with a routing duty,
    is told never to read (FORMATS §14). They are tagged here so `sweep
    --summary` can carry them under `PASS parity` as counted lines."""
    return [_ADVISORY_PREFIX + n for n in notes]


def sweep(args):
    """The sweep. `--summary` (v0.7.5 R13b, DEV-R13-02): the ORCH is a
    router, not a reader — a red sweep's failure list is exactly the text it
    must NOT load, and the sweep had no form that withheld it. With --summary
    only the PASS/FAIL line and the subject note of each gate are printed; the
    full output is written to `<git-common-dir>/wow/sweep-<run|all>-<stamp>.log`
    (`paths.sweep_log_dir`) and the path is printed for the triage delegate's
    manifest (FORMATS §14)."""
    run_id = _opt(args, "--run")
    summary = "--summary" in args
    gates = list(F["sweep"]["always"])
    if "--p5" in args:
        gates += F["sweep"]["p5_only"]
    failed, total, vacuous = [], 0, 0
    full = []

    def emit(line, keep):
        full.append(line)
        if not summary or keep:
            print(line)

    ok, msgs = check_parity()
    total += 1
    emit("%s %s" % ("PASS" if ok else "FAIL", "parity"), True)
    for m in msgs:
        # engine/F-154: an advisory is the ORCH's to route, so --summary keeps it.
        emit("     %s" % m, m.startswith(_ADVISORY_PREFIX))
    if not ok:
        failed.append("parity")
        log_rejection("PARITY", msgs)
    for g in gates:
        a = []
        if run_id and g in ("gate-2", "gate-3", "gate-4", "gate-5", "gate-7", "gate-15"):
            a = ["--run", run_id]
        if g == "gate-5":
            a = ["--sweep"] + a
        if g in ("gate-7", "gate-15") and "--p5" in args:
            a = ["--p5"] + a
        if g == "gate-2" and "--p5" in args:
            a = ["--close"] + a   # F-09: at publish the work has happened; the close form binds
        ok, msgs = run_gate(g, a)
        total += 1
        emit("%s %s" % ("PASS" if ok else "FAIL", g), True)
        for m in msgs:
            emit("     %s" % m, "subject:" in m)
        if ok and any("VACUOUS" in m or "nothing to check" in m for m in msgs):
            vacuous += 1
        if not ok:
            failed.append(g)
            log_rejection(g, msgs)
    # DEV-R9-10 (v0.7.3 R9): the summary line is the one a human reads, and it
    # said exactly the sentence F-70 mocks — '6/6 passed' over an empty set —
    # while the vacuity markers sat above it, per gate, unaggregated.
    emit("\nsweep%s: %d/%d passed%s" % (" (P5)" if "--p5" in args else "",
                                        total - len(failed), total,
                                        " (%d vacuous — green over an empty set)" % vacuous
                                        if vacuous else ""), True)
    if summary:
        lp = os.path.join(os.path.dirname(gate_log_path()),
                          fill(P.get("sweep_log_name", "sweep-{scope}-{stamp}.log"),
                               scope=run_id or "all", stamp=time.strftime("%Y%m%dT%H%M%S")))
        try:
            os.makedirs(os.path.dirname(lp), exist_ok=True)
            with open(lp, "w", encoding="utf-8") as fh:
                fh.write("\n".join(full) + "\n")
            print("full output: %s%s" % (lp, " — hand this PATH to a triage delegate; do not read "
                                              "it (FORMATS §14)" if failed else ""))
        except Exception as e:
            print("full output: could not write %s (%s)" % (lp, e))
    return 1 if failed else 0


def main(argv):
    quiet = "--quiet" in argv
    if quiet:
        argv = [a for a in argv if a != "--quiet"]
    if not argv or argv[0] in ("-h", "--help", "help"):
        print(__doc__)
        print("usage: gates.sh <gate-1..gate-15 [--run <id>] [--paths …] [--staged] [--close] "
              "[--gate G<n>] [--spec <file>] | sweep [--p5] [--run <id>] [--summary] | parity | list | "
              "check-id <run-id> [--base <ref>] | verify-cmd <task-id> [--run <id>] | "
              "history --run <id> | hooks --install|--check | formats-expand "
              "(package repo only — rewrites formats.json)>")
        return 0
    cmd, args = argv[0], argv[1:]
    if cmd == "list":
        for g, meta in sorted(((k, v) for k, v in F["gates"].items()
                                if not k.startswith("$")),
                               key=lambda kv: int(kv[0].split("-")[1])):
            inert = meta.get("inert_when")
            print("%-8s %-18s blocks %-14s %s"
                  % (g, meta["where"], meta["blocks"], ("inert when " + inert) if inert else ""))
        print("\nsweep       %s" % " ".join(F["sweep"]["always"]))
        print("sweep --p5  %s" % " ".join(F["sweep"]["always"] + F["sweep"]["p5_only"]))
        return 0
    if cmd == "sweep":
        return sweep(args)
    if cmd == "hooks":
        ok, out = hooks_install(check_only=("--check" in args))
        if "--install" not in args and "--check" not in args:
            print("usage: gates.sh hooks --install | --check", file=sys.stderr)
            return 1
        for ln in out:
            print("  " + ln)
        return 0 if ok else 1
    if cmd == "formats-expand":
        # platform/F-76: regenerate ids_expanded from ids.* in the RAW file.
        p = os.path.join(HERE, "formats.json")
        raw = json.load(open(p))
        ids = raw["ids"]
        parts = [("{run_date}", ids["run_date"]), ("{run_slug}", ids["run_slug"]),
                 ("{run_iter}", ids["run_iter"])]
        core = _expand_run_core(ids["run_core"], parts)
        subs = parts + [("{run_core}", core), ("{task_tail}", ids["task_tail"])]
        gen = {k: _expand_run_core(v, subs) for k, v in ids.items() if not k.startswith("$")}
        txt = open(p).read()
        new_block = json.dumps(gen, indent=4, ensure_ascii=False)
        new_block = "\n".join(("  " + ln) if ln else ln for ln in new_block.split("\n")).lstrip()
        m = re.search(r'"ids_expanded": \{.*?\n  \}', txt, re.S)
        if not m:
            print("no ids_expanded block to regenerate — add one after \"ids\"", file=sys.stderr)
            return 1
        txt = txt[:m.start()] + '"ids_expanded": ' + new_block + txt[m.end():]
        open(p, "w").write(txt)
        json.load(open(p))
        print("ids_expanded regenerated (%d keys)" % len(gen))
        return 0
    if cmd == "history":
        # prodsim/F-99 (v0.7.5): a verifier committed its report twice,
        # soft-reset the unit branch and committed once more; the discarded
        # commits survive only in the local reflog, which P5 never archives.
        # Before a wave boundary merges wow/<run>/U<n>, this reads each unit
        # branch's reflog and refuses any reset / rebase / amend entry since
        # the branch was cut. Local by construction: run it in the checkout
        # that holds the branches, before P5 removes them.
        run_id = _opt(args, "--run")
        if not run_id:
            print("usage: gates.sh history --run <run-id>", file=sys.stderr)
            return 1
        refs = [r for r in git("for-each-ref", "--format=%(refname:short)",
                               "refs/heads/wow/%s/" % run_id).split("\n") if r.strip()]
        units = [r for r in refs if re.match(r"^wow/%s/U[1-9][0-9]*$" % re.escape(run_id), r)]
        bad, checked = [], 0
        rewrite = re.compile(F["branch_patterns"].get(
            "history_rewrite_entry", r"^(reset:|rebase|commit \(amend\)|reset )"))
        for b in units:
            checked += 1
            entries = [e for e in git("reflog", "show", "--format=%gs", b).split("\n") if e.strip()]
            hits = [e for e in entries if rewrite.search(e)]
            if hits:
                bad.append("%s: %d history-rewrite entr%s since the branch was cut — %s — a "
                           "correction is a NEW commit; a rewritten unit branch replaces what "
                           "was first written with no trace outside this local reflog "
                           "(prodsim/F-99). Recovery: `git reflog show %s` names the discarded "
                           "tip(s); re-commit each as a NEW commit on top (`git cherry-pick -n "
                           "<sha>` then commit), record a DEV-ORCH-<nn> naming the rewrite, and "
                           "merge only after this check passes on the restored branch (P3 step 5)"
                           % (b, len(hits), "y" if len(hits) == 1 else "ies",
                              "; ".join(h[:60] for h in hits[:3]), b))
        for m in bad:
            print("HISTORY: %s" % m, file=sys.stderr)
        note = ("subject: %d unit branch(es) of %s" % (checked, run_id) if checked else
                "subject: 0 unit branch(es) of %s — VACUOUS for this checkout (no wow/%s/U* "
                "branches here; the check is local to the checkout that holds them, prodsim/F-99)"
                % (run_id, run_id))
        print("     %s" % note)
        if bad:
            log_rejection("HISTORY", bad)
            return 1
        print("HISTORY PASS")
        return 0
    if cmd == "verify-cmd":
        # prodsim/F-111 (v0.7.5): a Verify cell escapes `|` as `\|` (F-18) and
        # nothing said how the RUNNABLE command is recovered — an executor ran
        # the cell with the escapes in place and did not get the signed
        # result. This prints the task's Verify as GATE-13's parser reads it:
        # escapes removed, one wrapping code span stripped. Paste its output.
        tid = args[0] if args else ""
        if not tid:
            print("usage: gates.sh verify-cmd <task-id> [--run <run-id>]", file=sys.stderr)
            return 1
        run_id = _opt(args, "--run") or (tid.split(".T")[0] if ".T" in tid else None)
        if not run_id:
            print("verify-cmd: cannot derive the run from %r — pass --run" % tid, file=sys.stderr)
            return 1
        plan_rel = fill(F["plan_schema"]["file"], run_id=run_id)
        if not os.path.isfile(rp(plan_rel)):
            arch = os.path.join(F["runs_layout"]["archive_dir"], run_id, os.path.basename(plan_rel))
            plan_rel = arch if os.path.isfile(rp(arch)) else plan_rel
        if not os.path.isfile(rp(plan_rel)):
            print("verify-cmd: no %s" % plan_rel, file=sys.stderr)
            return 1
        for u in _parse_plan(rp(plan_rel))["units"]:
            for t in u["tasks"]:
                if (t.get("id") or "").strip().strip("`") == tid:
                    v = (t.get("verify") or "").strip()   # _cells already turned \| into |
                    marker = F["verify_lint"]["accept_marker"]
                    if marker in v:                          # ADV-R12-17: the escape is not part of the command
                        v = v[:v.index(marker)].strip()
                    if len(v) > 1 and v.startswith("`") and v.endswith("`"):
                        v = v[1:-1]
                    print(v)
                    return 0
        print("verify-cmd: task %s not found in %s" % (tid, plan_rel), file=sys.stderr)
        return 1
    if cmd == "check-id":
        # F-46 (v0.7.1): validate the run id WHERE THE RUN IS CREATED (P1),
        # not where it is first referenced — a 27-char slug passed P0→G2 and
        # then no executor commit could carry a legal lane ref, days later.
        rid = args[0] if args else ""
        if not rid:
            print("usage: gates.sh check-id <run-id>", file=sys.stderr)
            return 1
        base = _opt(args, "--base")
        if re.match(F["ids"]["run"], rid):
            if base:
                # prodsim/F-65 (v0.7.3): "from main" produced a run base on
                # which the run did not exist — no PLAN for executors, gates
                # absent, and a 258-commit-stale copy of one source file that
                # two mutation proofs would have "restored". A base without
                # the plan is never correct, whatever the branch is called.
                plan_rel = fill(F["plan_schema"]["file"], run_id=rid)
                if not git("rev-parse", "--verify", "--quiet", base).strip():
                    print("REFUSED: --base %r is not a ref this repo can resolve — if this "
                          "repo's default branch is not 'main', set \"main_branch\" (and "
                          "optionally \"run_base\") in wow.config.json (prodsim/F-65, "
                          "DEV-R9-11)" % base, file=sys.stderr)
                    return 1
                if not git("ls-tree", "--name-only", base, "--", plan_rel).strip():
                    print("REFUSED: %s does not exist on --base %r — a run base that does not "
                          "carry the run's plan gives executors nothing to execute and gates "
                          "nothing to grade; cut the base from the branch the run lives on "
                          "(wow.config.json run_base, prodsim/F-65)" % (plan_rel, base),
                          file=sys.stderr)
                    return 1
                print("ok: %r matches ids.run and --base %r carries %s" % (rid, base, plan_rel))
                return 0
            print("ok: %r matches ids.run" % rid)
            return 0
        slug = _run_anatomy(rid)
        if slug is not None and len(slug) > _slug_cap():
            print("REFUSED: slug %r is %d chars; ids.run caps it at %d — rename before any "
                  "artifact is signed against this id (F-46)"
                  % (slug, len(slug), _slug_cap()), file=sys.stderr)
        else:
            print("REFUSED: %r does not match ids.run (%s) — YYMMDD-<kebab-slug>-r<N>"
                  % (rid, F["ids"]["run"]), file=sys.stderr)
        return 1
    ok, msgs = run_gate(cmd, args)
    if not ok:
        for m in msgs:
            print("%s: %s" % (cmd.upper(), m), file=sys.stderr)
        log_rejection(cmd.upper(), msgs)
        return 1
    if not quiet:
        for m in msgs:
            print("     %s" % m)
        print("%s PASS" % cmd.upper())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
