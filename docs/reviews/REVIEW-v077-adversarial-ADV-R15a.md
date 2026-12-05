# REVIEW v0.7.7-draft — adversarial, ADV-R15a (GATE-8 / GATE-15 / GATE-7)

> **Disposition (R15b, 2026-12-04):** 01 (fixed, with a decision open for veto — a FORMATS §5 block or a hand-back `ids:` entry under another run's id is refused by GATE-7 and GATE-15 through one helper, `_foreign_cv_records` / `escrow.cv_foreign_record`; a foreign id in a sentence, a table row, a one-line bullet or a fence stays a mention, which keeps the shipped prodsim/F-118 table-row case — the table-row and one-line residual is deferred, OBL-PKG-36), 02 (fixed — the long-form CV walk reads every report GATE-15 grades for the run, `_escrow_report_files`: `reports/*.md` and the graded delegate reports under `orch/`; executor reports become escrow sources and one existing control is reversed on purpose — decided, veto open; the shorthand, DEFERRED-cell and audit-trigger walks still read RUN-REPORT and verify-named reports only — deferred, OBL-PKG-36), 03 (fixed, veto open on the role list — the report's own-segment `VF-ORCH-<nn>` at a table-row head is a definition outside a closed list of citing roles, `handback.allocator_scope.row_head_is_reference_own_segment`; an unlisted role word defines), 04 (fixed — a struck row satisfies only with two DISTINCT well-formed citations or a PO ruling, the CV arm and the shorthand arm included: `_closed_evidenced` on `evidence.any`, `live_ids`), 05 (fixed — a registry row names its run or task as a whole token, `_names_id` / `escrow.id_token`, in the DEFERRED, OPEN-advisory and audit-trigger arms; the boundary excludes `-` on both sides — decided, veto open), 06 (fixed — `owns:` is graded against the concrete paths it reaches for the run: the run directory, or a glob that reaches an ORCH-owned file, another unit's report or evidence or a delta-verifier path, is refused, as is an entry with a leading `/`, `./` or a `..` segment; refusing where there was a note, signed plans at `--boundary` included, is decided, veto open), 07 (deferred — OBL-PKG-42, v0.7.8 round: `_marker_tail` is shared with GATE-13 and was not a safe one-liner inside two parallel patches), 08 (fixed — the two F-127 refusals name `reports/<unit>.md`), 09 (fixed — a near-miss heading makes an `orch/` file a delegate report only within the position window, `must_start_within_lines`; one rule in `_delegate_partition` and status.mjs `handbacksOf`), 10 (fixed-doc — the position rule is kept as built; the sentence written for FORMATS §5 states both sides; no engine change), 11 (deferred — OBL-PKG-31, v0.7.8 round; PLAUSIBLE by reading in the review and not reproduced in R15b), 12 (deferred — OBL-PKG-31, v0.7.8 round; both forms already refuse, the message wording and the shared `scalar_field` capture are what is owed). Eleven repros were red on `60f3117` before their fixes; each fix has its negative test and its control; mutations M395–M413, no survivor. The reviewer's own fixtures were not re-run — each repro was rebuilt in the suite's fixture repo. OBL-PKG-42, -31 and -36 (numbered 43…45 by the remediation before integration) are the remediation's row texts and numbers, registered at integration. The placeholders seen in passing are DEV-R15-03.

**Method.** Empirical, against HEAD `60f3117` of `/home/claude/engine` (never modified; `git status` clean after the review). v0.7.6 comparisons use `git show 80276e6:scripts/wow/{gates.py,formats.json}` copied into a fixture.
**Fixtures** (all under `<scratch>/r15/rev/adv-a/`):
- `g8a/` — minimal repo (`git init` + engine files + a 2-AC spec + `src/a.py`, `src/b.py`); two-unit PLAN regenerated per probe by `own.sh "<U1 owns entry>" ["<U2 owns entry>"]` and `inp.sh "<U2 inputs entry>" [U2 wave] [U1 extra field] [U2 Action cell]`. Contrived on purpose (one variable per probe).
- `full/` — `bash install.sh <target>` into a fresh repo, then one REALISTIC run `261120-pay-r1` in the shapes P2/P3/P4 prescribe: signed PLAN (two units, two waves, `inputs:`, a MANUAL task, Non-vacuity column), `reports/U1.md`, `U1-verify.md` (PASS-with-carry-forwards + a FORMATS §5 CV block), `U2.md`, `U2-verify.md` — all with hand-backs —, `orch/triage-1.md`, RUN-REPORT with a complete `## audit triggers` table (AT-1…AT-6), HANDOFF with `## resume` / `clears: 1`, `docs/GAPS.md` rows for the CV and the DEFERRED task. Baseline: `sweep --run` 7/7 and `sweep --p5 --run` 8/8 green. Each attack is one mutation applied by `mut.sh "<label>" "<mutation>" <gates args>` and reverted (`git checkout -- . && git clean`). The run was then archived (`git mv` to `runs/archive/`, GAPS re-pointed, branch deleted) and both sweeps re-run.
**Not done (budget):** the package's own suite was not run; no "test passes with its fix disabled" mutation was attempted; `status.mjs` was only compared on the hand-back count.

## Verdict

**Not as-is — two small must-fixes, both NEW false accepts at publish introduced by this release in the escrow; nothing found that blocks valid consumer work.** No HIGH. The re-dispatch model, the id-tail widening, the allocator scope for units, the delegate file set, and the archive path all held under attack (see Held).

Must fix before tagging:
- **ADV-R15a-01** — a CV record written with another run's id is now a "mention": it escapes GATE-7 and GATE-15 (v0.7.6 refused it).
- **ADV-R15a-02** — the new `CV-<run>-ORCH-<nn>` id space (and any CV born in a `reports/U<n>-<word>.md` that GATE-15 treats as an allocator) is read by no escrow: `sweep --p5` is green with no registry row.

Should fix or carry as stated obligations: 03, 04, 05, 06. The rest are LOW.

## Findings

**ADV-R15a-01 — MEDIUM — CONFIRMED — a foreign-run CV *recorded* (full §5 block) in this run's verify report owes nothing; regression against v0.7.6**
`scripts/wow/gates.py` ~3305–3317 (`own_cv` / `foreign_cvs`), `_allocated_here` 2613–2616.
```
cd adv-a/full   # run active, before archive
printf '\nCV-261120-pay-r2-U1-02: a real limit, run id mistyped\n  successor: r2\n  discharge: replay\n' >> runs/261120-pay-r1/reports/U1-verify.md
bash scripts/wow/gates.sh gate-7 --p5 --run 261120-pay-r1
     subject: 1 run(s)
     runs/261120-pay-r1: 1 CV id(s) of OTHER runs quoted — mentions here, judged at their own run's P5 (prodsim/F-118): CV-261120-pay-r2-U1-02
GATE-7 PASS
bash scripts/wow/gates.sh gate-15 --run 261120-pay-r1   → GATE-15 PASS   (hand-back says ids: CV-261120-pay-r1-U1-01 only)
# same mutation, v0.7.6 engine:
GATE-7: runs/261120-pay-r1/reports/U1-verify.md records CV-261120-pay-r2-U1-02 but docs/GAPS.md has no ROW with that id …
```
Why it matters: prodsim/F-118 asked that a QUOTED foreign id not be demanded. The fix exempts by run id alone, so a record that opens its own block here — an iteration run whose verifier copied `-r1`/`-r2` wrong, the likeliest typo in a 13-character run id — is "judged at its own run's P5", which never happens (that run is archived or does not exist). Both gates that could see it now agree it is not this report's; only an advisory note remains, and `sweep --summary` drops notes.
Smallest fix: apply the record-vs-mention test (`escrow.cv_record` / table row / `ids:` line) to foreign ids too — a foreign id that RECORDS here is refused ("this report records another run's id; a record is allocated in its own run"), a foreign id mid-sentence stays a mention.

**ADV-R15a-02 — MEDIUM — CONFIRMED — a CV born outside `RUN-REPORT.md` / `*verify*.md` reaches no escrow: the new ORCH segment, and GATE-15's "other" role**
`gates.py` 3229–3237 (`named_texts` = RUN-REPORT + `_is_verify_report` names only) vs `formats.json` `handback.allocator_scope.role_families` (`delegate` and `other` both allocate `cannot_validate`) and `ids.cannot_validate` (ORCH segment added this release; v0.7.6: `(?:U…|AM[0-9]{2})`).
```
# (a) delegate report, realistic shape
printf '# review\n\n## hand-back\n- verdict: PASS-with-carry-forwards (CV-261120-pay-r1-ORCH-01)\n- ids: CV-261120-pay-r1-ORCH-01\n- pointers: orch/review-1.md\n- parked: none\n\n## carry-forwards\nCV-261120-pay-r1-ORCH-01: the reconciliation could not be validated against Jira (MCP down)\n  successor: next gate\n  discharge: re-run the diff\n' > runs/261120-pay-r1/orch/review-1.md
bash scripts/wow/gates.sh sweep --p5 --run 261120-pay-r1 --summary
PASS gate-15
     subject: 6 agent report(s)
PASS gate-7
     subject: 1 run(s)
sweep (P5): 8/8 passed
# (b) same block in reports/U1-delta-check.md (CV-…-U1-02): sweep (P5): 8/8 passed
# control: the same block in reports/U1-verify-2.md →
GATE-7: runs/261120-pay-r1/reports/U1-verify-2.md records CV-261120-pay-r1-U1-02 but docs/GAPS.md has no ROW with that id
```
Why it matters: this is prodsim/F-69 again ("the escrow was never looking at the file the record is born in"), re-opened by two builders' models that each pass alone: GATE-15 now says an `orch/*.md` delegate and a `reports/U<n>-<word>.md` file ALLOCATE CV ids and grades their `ids:` line; GATE-7 never reads those files. The record retires with the archive.
Smallest fix: build `named_texts` from the set GATE-15 grades for the run (`handback.files` + graded `delegate_files`) instead of the verify-name predicate; keep the VF double-definition arm on verify reports.

**ADV-R15a-03 — MEDIUM — CONFIRMED — GATE-15: in a delegate file a real allocation written as a table row is a "reference"; `ids: none` over it passes**
`gates.py:2619` (`if is_row and scope["row_ref"]: return False` — runs before the segment test).
```
printf '# review\n\n## hand-back\n- verdict: PASS\n- ids: none\n- pointers: x\n- parked: none\n\n| id | finding | severity |\n|---|---|---|\n| VF-ORCH-01 | plan row T03 has no red run | high |\n' > runs/261120-pay-r1/orch/review-1.md
bash scripts/wow/gates.sh gate-15 --run 261120-pay-r1
     subject: 6 agent report(s)
GATE-15 PASS
# nearest refused form — the same finding as a bullet:
GATE-15: runs/261120-pay-r1/orch/review-1.md body defines VF-ORCH-01 and the hand-back `ids:` does not name it …
# control — a verifier tabulating its own VF-U2-01 with ids: none IS refused.
```
Why it matters: a findings table is the natural shape of a `review-<n>.md`; the ORCH routes on `ids:` and is told there is nothing. The rule was written for a walk table that carries OTHER segments' ids.
Smallest fix: in a `row_head_is_reference` role, a row head is a reference only when its segment is not the file's own (`ORCH`); an own-segment id at a row head is a definition, as for every other role.

**ADV-R15a-04 — MEDIUM — CONFIRMED — "struck AND evidenced" is weaker than stated: the CV arm takes any struck row, and "two citations" counts `ev:` openers**
`gates.py:3349` (`if cv in gap_ids: continue` — every row, struck or not), 3089–3093 (`_closed_evidenced`: `len(re.findall(evidence.opener, ev_cell)) >= 2`).
```
# (a) only the CV row struck, no discharge evidence
sed -i 's/^| CV-261120-pay-r1-U1-01 /| ~~CV-261120-pay-r1-U1-01~~ /' docs/GAPS.md
bash scripts/wow/gates.sh gate-7 --p5 --run 261120-pay-r1      → GATE-7 PASS
# (b) DEFERRED row struck, the creation citation pasted twice
#     | ~~OBL-PAY-01~~ | … | ev:file{runs/261120-pay-r1/RUN-REPORT.md} ev:file{runs/261120-pay-r1/RUN-REPORT.md} |
bash scripts/wow/gates.sh sweep --p5 --run 261120-pay-r1 --summary   → sweep (P5): 8/8 passed
# (c) second "citation" ev:nonsense{} → GATE-7 PASS (GATE-3 does fail the sweep on the malformed citation)
# control: struck with ONE citation → refused, "STRUCK without evidence of its discharge"; struck with file + commit → PASS
```
Why it matters: CHANGELOG and INSTALL list "an unevidenced struck row" as a new red and say "a struck row with neither satisfies nothing"; for the CV id — the commonest escrow record — it still satisfies, and for the other two arms the same citation twice is "creation + discharge".
Smallest fix: count DISTINCT citation strings; run the CV arm through `_closed_evidenced` for struck rows (or say in INSTALL/GATES-SPEC that the CV arm is exempt and why).

**ADV-R15a-05 — MEDIUM — CONFIRMED — pre-existing, widened — GATE-7 binds a registry row to its subject by raw substring: `-r1` is satisfied by `-r10`, `.T02` by `.T02b`**
`gates.py:3619` (`this_run in t`), 3508/3509 (`rid in t`).
```
# AT-2 = 6 in the RUN-REPORT; the only row: | OBL-PAY-02 | … | AT-2 hit on 261120-pay-r10 audit owed | … |
bash scripts/wow/gates.sh gate-7 --p5 --run 261120-pay-r1      → GATE-7 PASS      (control, no row: refused)
# T02 deferred; the only row is struck+evidenced and names 261120-pay-r1.T02b → GATE-7 PASS
# control: a row naming 261120-pay-r10.T02 → refused
```
Why it matters: the release closed exactly this (`…-r1` is not `…-r10`) in the GATE-2/GATE-5 helper and says so in the CHANGELOG; the escrow kept the substring, and advisor/F-209 now lets a STRUCK row for a sibling task discharge the deferral.
Smallest fix: `re.search(r"(?<![\w.-])%s(?![\w-])" % re.escape(x), t)` for both (or reuse `branch_patterns.run_commit_grep`).

**ADV-R15a-06 — MEDIUM — CONFIRMED — GATE-8 `owns:` confinement (engine/F-127, advisor/F-201) fails inside its own class: the whole run directory, and globs in the tail**
`gates.py` 3937–3990. Pre-existing accepts (v0.7.6 also passes them); the release claims the class.
```
bash ../own.sh "runs/260813-x-r1"            → rc=0 GATE-8 PASS            (no refusal, no note; PLAN.md, HANDOFF.md, orch/, U2's report tracked under it)
bash ../own.sh "runs/260813-x-r1/"           → rc=0 GATE-8 PASS
bash ../own.sh "runs/260813-x-r1/*"          → rc=0 note only
bash ../own.sh "runs/260813-x-r1/H*"         → rc=0 note only             (matches HANDOFF.md)
bash ../own.sh "runs/260813-x-r1/re*/U2.md"  → rc=0 note only             (another unit's report)
bash ../own.sh "./runs/260813-x-r1/PLAN.md"  → rc=0 GATE-8 PASS
bash ../own.sh "runs/260813-x-r1/evidence/U1/../U2/x" → rc=0 GATE-8 PASS
# held: runs/<run>/PLAN.md, …/orch, …/orch/, runs, runs/, runs/*, …/reports/U2.md, …/reports/U10.md (for U1), …/evidence/U2[/], runs/260813-x-r10/…, runs/archive/…, runs/quick/…, AM-*-verify.md, evidence/AM-01[/…] — all refused
```
Why it matters: the entry that claims the MOST (the run tree itself) is the one entry under `runs/` that gets neither the refusal nor the "not refused in this release" note (`tail` is empty, so both arms are skipped).
Smallest fix: grade the entry against concrete paths, not pattern-vs-pattern — instantiate each `orch_owned_paths` / `delta_verifier_paths` / other-unit `reports|evidence/U<m>` path for this run and refuse when `fnmatch(inst, g)` or `inst.startswith(g + "/")`; `posixpath.normpath` the entry first and refuse `..`, a leading `./` and absolute paths.

**ADV-R15a-07 — LOW — CONFIRMED — `lint-ok:` exempts everything from the marker to the end of its cell, so a marker at the head of the cell is the row-wide escape again**
`gates.py:2265–2277` (`_marker_tail`), used at 4276.
```
bash ../inp.sh 'src/a.py' 2 '' 'lint-ok: generated at build. run `test -f ghost/x.txt && cat ghost/y.txt`'   → rc=0 GATE-8 PASS
# controls (held): bare `lint-ok:` / `lint-ok: build output` / `lint-ok: ghost/y.txt` for a row naming ghost/x.txt → refused, with the "does not name this after it" hint;
#                  `… lint-ok: ghost/x.txt — build output` → PASS; a second unnamed path in the same row → refused
```
Smallest fix: the named tokens end at the reason separator — read the tail up to the first ` — ` / ` - ` (the documented form is `lint-ok: <path|id|idiom> — <reason>`).

**ADV-R15a-08 — LOW — CONFIRMED — the new F-127 refusal prescribes a spelling GATE-8 refuses**
`gates.py:3970` ("A unit writes only runs/<run>/reports/U1*.md and …").
```
bash ../own.sh "runs/260813-x-r1/reports/U1*.md" "runs/260813-x-r1/reports/U2*.md"
GATE-8: U1 'runs/260813-x-r1/reports/U1*.md' and U2 'runs/260813-x-r1/reports/U2*.md' have nested path prefixes — ownership may overlap
```
(`reports/U1.md` + `reports/U2.md` pass; `U1*.md` would also match `U10.md`.) Fix: say `reports/U1.md` in the two messages.

**ADV-R15a-09 — LOW — CONFIRMED — an ORCH record is forced to carry a hand-back by a heading that merely begins with the word**
`gates.py:2678–2684` (`_delegate_partition`: any near-miss line anywhere makes the file a delegate report). New in v0.7.7 (unlisted-role files were not graded before); not in INSTALL's what-goes-red table (the `review-<n>` / `classify-<n>` name rule is, and `orch/review-log.md` is refused as documented).
```
printf '# ORCH decisions\n\n### Hand-back review notes\n- U1 hand-back was fine\n' > runs/261120-pay-r1/orch/decisions.md
bash scripts/wow/gates.sh gate-15 --run 261120-pay-r1
GATE-15: runs/261120-pay-r1/orch/decisions.md has no `## hand-back` section (line 3 `### Hand-back review notes` resembles one …)
```
Fix: a near-miss classifies the file only within the position window (`must_start_within_lines`); elsewhere the file is named on the ungraded `subject:` line.

**ADV-R15a-10 — LOW — CONFIRMED — prodsim/F-118's line is drawn by position only, on both sides**
```
printf '\nCarry-forward CV-261120-pay-r1-U2-01: prod not reachable; successor r2.\n' >> …/reports/U2-verify.md      → GATE-7 PASS (note: "mentioned, never recorded")
printf '\n| check | note |\n|---|---|\n| carry-forwards | none — CV-261120-pay-r1-U2-01 was not allocated |\n' >> …/reports/U2-verify.md
GATE-7: …/U2-verify.md records CV-261120-pay-r1-U2-01 but docs/GAPS.md has no ROW with that id
```
A labelled record line is a mention (a verifier who also lists it in `ids:` is caught — that arm held); the "not allocated" sentence inside a table cell is still demanded. Document both in FORMATS §5, or accept a label word before the id in `escrow.cv_record`.

**ADV-R15a-11 — LOW — PLAUSIBLE (by reading, not run) — `@wave-<n>` never consults an owner between n and the unit's cut**
`gates.py:4116–4131`. The refusal for n ≥ cut says the state "cannot be on the unit's branch", implying n < cut is; with a unit at wave m (n ≤ m < cut) that owns and rewrites the path, the branch carries m's rewrite, not the wave-n state. `@wave-0` and `@wave-00` are accepted (confirmed). Fix: a note when another unit with `n <= wave < cut` owns the path.

**ADV-R15a-12 — LOW — CONFIRMED — two misleading GATE-8 messages on `dispatched_at_wave:`**
`dispatched_at_wave: 3 (AM-02)` → "which is not LATER than its wave: 1" (the value did not parse); an empty value captures the next line: "declares dispatched_at_wave: autonomy: decide-and-log, which is not LATER …" (`scalar_field`'s `\s*` crosses the newline; pre-existing). Both refuse, safely; the text should say "is not an integer".

## Held

- **No re-dispatch:** the two-wave plan passes identically on HEAD and has no new notes; the realistic run is green on `sweep --run` and `sweep --p5 --run`.
- **Re-dispatch model:** a path that exists nowhere is refused for a consumer at or below the re-dispatch boundary and accepted above it (file, directory, trailing-slash and file-under-directory spellings); the same-boundary consumer gets the note; `dispatched_at_wave:` of 0, equal to `wave:`, negative, non-numeric, decimal are refused; `03` reads as 3. The stale read (consumer's input exists on HEAD/int and the re-dispatch rewrites it) IS accepted — at wave 2 silently, at the boundary wave with the note — exactly the residual the CHANGELOG states.
- **`@wave-<n>` nonsense:** n ≥ cut, a 20-digit n, `--1`, `x`, empty, `1.5`, `@Wave-`, no space, trailing prose, doubled qualifier, bare `@wave-1`, a ghost path — all refused; backticked forms and trailing space accepted.
- **`owns:` / path tokens:** `-r1` vs `-r10`, `U1` vs `U10`, archive/quick/debug, delta-verifier report and captures, `orch` with and without slash; `fixtures/sub-dir/` and `a.b-c/` directory tokens are matched whole; sentence-final `.` and parentheses stripped; a hyphenated file under a tracked directory is graded as written.
- **`lint-ok:` naming nothing / naming another token / naming a three-digit sibling id** (`…-U4-10` for `…-U4-100` and the reverse): refused with the F-204 hint.
- **GATE-15 allocator scope for units:** own-segment ids at a bullet or table row are demanded (executor and verifier), three-digit ids included (`DEV-U2-100` is not satisfied by `DEV-U2-10`); another unit's or role's ids at a line head are citations; `U10.md` reads `DEV-U1-01` as foreign.
- **Delegate set:** an `orch/` file with an unlisted role and no hand-back heading is not graded and IS visible — on a `subject:` line that `sweep --summary` keeps, and in status.mjs; with a hand-back it is graded whatever its role word; `classify-1.md` without one is refused. gates.py (7 graded + 1 named) and status.mjs (5/7 + 1 named) count the same set on one fixture.
- **`--paths`:** a missing file and a directory are refused; an archived report is graded.
- **GATE-7:** DEFERRED cell with no row, with a row struck on one citation, with a row for another run's task — refused; struck with two distinct citations — accepted; `…-U1-10` vs `…-U1-100` are matched exactly in both directions and coexist; `U1-verify-2.md` is read; "CV-… was not allocated" as a sentence owes nothing and is named in a note; a missing AT row at `--p5`, an AT hit with no row, with a struck unevidenced row, and with a PO ruling quoted in backticks — refused.
- **Archive:** after `git mv` to `runs/archive/`, `sweep --run` exempts the run with the stated notes, `sweep --p5 --run` grades it from the archive (8/8), an unevidenced struck DEFERRED row is still refused there, and the unscoped `gate-7` does not re-grade it.

Out of scope, seen in passing: the CHANGELOG top entry still carries the placeholders `SUITE_TOTAL`, `MUTATION_COUNT`, `MUTATION_RANGE`, `REVIEW_LINE`.
