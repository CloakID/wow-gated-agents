#!/usr/bin/env bash
# GATE-7 negative test: an unresolved jira-queue op and a stale quick stub must
# both block publish.
source "$(dirname "$0")/lib.sh"
FIX="$(setup_fixture_repo)"
echo "GATE-7"

mkdir -p "$FIX/runs/260813-x-r1"
printf -- '- [ ] transition ABC-1 to Done\n' > "$FIX/runs/260813-x-r1/jira-queue.md"
assert_rejects "unresolved queued Jira op" "$FIX" "unresolved queued op" gate-7

printf -- '- [x] transition ABC-1 to Done\n' > "$FIX/runs/260813-x-r1/jira-queue.md"
assert_accepts "all queued ops applied" "$FIX" gate-7

mkdir -p "$FIX/runs/quick/260701-old-thing"
printf '## what\nx\n## why\ny\n## verify\n`cmd`\n## result\n' \
  > "$FIX/runs/quick/260701-old-thing/NOTE.md"
touch -t 202601010000 "$FIX/runs/quick/260701-old-thing/NOTE.md"
assert_rejects "stale quick stub with an empty result" "$FIX" "stale stub" gate-7
rm -rf "$FIX/runs/quick"   # clear the stale-stub fixture; escrow cases need a clean base

# ---- obligation escrow (FORMATS §12, OBL-PKG-01) ----------------------------
# Nothing obligation-shaped may live only in the runs/ tree being archived.
mkdir -p "$FIX/runs/260816-x-r1" "$FIX/docs"
cat > "$FIX/runs/260816-x-r1/RUN-REPORT.md" << 'R'
## new-gaps
CV-260816-x-r1-01: cannot validate webhook ordering
  reason: sandbox lacks replay
  successor: prod validation phase
  discharge: replayed in prod
R
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n' > "$FIX/docs/GAPS.md"
assert_rejects "CV record only in an archivable run (escrow)" "$FIX" "escrow" gate-7

printf '| CV-260816-x-r1-01 | env_unverified | PO | advisory | prod phase | replayed | ev:file{runs/260816-x-r1/RUN-REPORT.md#new-gaps} |\n' >> "$FIX/docs/GAPS.md"
assert_accepts "CV record escrowed into GAPS.md" "$FIX" gate-7

cat >> "$FIX/runs/260816-x-r1/RUN-REPORT.md" << 'R'
| 260816-x-r1.T02 | DEFERRED | see successor |
R
assert_rejects "DEFERRED row with no registry counterpart (escrow)" "$FIX" "escrow" gate-7
# The durable home is a proper OBLIGATION row referencing the task — a task id
# cannot be a row id (v0.7.0, OBL-PKG-13: parsed rows, not raw-text substrings).
printf '| OBL-T-42 | impl_gap | run | advisory | r2 | 260816-x-r1.T02 done in r2 | ev:file{runs/260816-x-r1/RUN-REPORT.md} |\n' >> "$FIX/docs/GAPS.md"
assert_accepts "DEFERRED row escrowed" "$FIX" gate-7

# ---- engine round 6 (OBL-PKG-20, audit §5.2): the walk read status at
# cells[1] — a DEFERRED in a named Status column anywhere else retired
# silently with the archived run. Status-by-header is OBL-PKG-13's own rule,
# discharged onto gate-3 but never applied to the escrow's walk.
cat >> "$FIX/runs/260816-x-r1/RUN-REPORT.md" << 'R'

| Task | Notes | Status |
|---|---|---|
| 260816-x-r1.T03 | picked up next iteration | DEFERRED |
R
assert_rejects "DEFERRED in a third-position Status column is seen (OBL-PKG-20)" "$FIX" \
  "escrow" gate-7
printf '| OBL-T-43 | impl_gap | run | advisory | r2 | 260816-x-r1.T03 done in r2 | ev:file{runs/260816-x-r1/RUN-REPORT.md} |\n' >> "$FIX/docs/GAPS.md"
assert_accepts "third-position DEFERRED escrowed (control)" "$FIX" gate-7

# Claims by position: where a Status column is NAMED, prose in other cells is
# not a status claim — gate-3's own convention, applied uniformly.
cat >> "$FIX/runs/260816-x-r1/RUN-REPORT.md" << 'R'
| 260816-x-r1.T04 | DEFERRED talk happened in review | OPEN |
R
assert_accepts "'DEFERRED' as prose outside the named Status column (control)" "$FIX" gate-7

# ---- prodsim/F-69 (v0.7.3, ADV-3): the CV record is BORN in the verifier's
# report (FORMATS §5) and the escrow never opened that file — three genuine
# coverage limits reached no durable home while the escrow reported clean.
# The run's verify reports join the per-run aggregation.
mkdir -p "$FIX/runs/260816-x-r1/reports"
cat > "$FIX/runs/260816-x-r1/reports/U9-verify.md" << 'R'
Grade: PASS-with-carry-forwards

CV-260816-x-r1-U9-01: durable invariant blesses a destructive overwrite path
  reason: abort status is non-default in the harness
  successor: prod validation
  discharge: exercised in prod
R
assert_rejects "CV allocated ONLY in a verify report is escrow-demanded (F-69)" "$FIX" \
  "escrow" gate-7
printf '| CV-260816-x-r1-U9-01 | env_unverified | PO | advisory | prod | exercised | ev:file{runs/260816-x-r1/reports/U9-verify.md} |\n' >> "$FIX/docs/GAPS.md"
assert_accepts "verify-report CV escrowed into the registry (F-69 control)" "$FIX" gate-7

# Aggregation joins the run's WHOLE file set: allocated in the verify report,
# discharged in RUN-REPORT — a closed question (F-51 across files).
cat > "$FIX/runs/260816-x-r1/reports/U8-verify.md" << 'R'
CV-260816-x-r1-U8-02: contract wording pending
  reason: D-7 in flight
  successor: none
  discharge: G4 decision
R
cat >> "$FIX/runs/260816-x-r1/RUN-REPORT.md" << 'R'

CV-260816-x-r1-U8-02: contract wording pending
  discharged: 2026-09-19 ev:jira{WOW-77}
R
assert_accepts "CV allocated in a verify report, discharged in RUN-REPORT — closed (F-69/F-51)" \
  "$FIX" gate-7

# ---- F-51 (v0.7.2): a CV discharged IN-RUN is a closed question ------------
# Eight of eighteen records in one pilot run were closed before publish and
# the escrow demanded registry rows for all eighteen — the registry of open
# obligations accumulating records that owe nothing.
cat >> "$FIX/runs/260816-x-r1/RUN-REPORT.md" << 'R'

CV-260816-x-r1-07: harness absent during wave 1
  reason: built by U4
  successor: none
  discharge: U4 lands the harness
  discharged: 2026-09-17 ev:commit{abc1234}
R
assert_accepts "in-run discharged CV with evidence needs no registry row (F-51)" "$FIX" gate-7

cat >> "$FIX/runs/260816-x-r1/RUN-REPORT.md" << 'R'

CV-260816-x-r1-08: contract wording superseded
  reason: D-7 superseded it
  successor: none
  discharge: G4 decision
  discharged: it is fine now, trust us
R
assert_rejects "discharged WITHOUT an ev: citation stays demanded (F-51 control)" "$FIX" \
  "unevidenced closure is an assertion" gate-7
# make it evidenced so later cases stay isolated
python3 - "$FIX/runs/260816-x-r1/RUN-REPORT.md" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
open(p,'w').write(s.replace("discharged: it is fine now, trust us",
                            "discharged: 2026-09-17 ev:jira{WOW-99}"))
PY
assert_accepts "the same record with evidence is closed (F-51)" "$FIX" gate-7

# ---- F-63 (v0.7.2): archived runs must not leave wow/<run-id>/* refs -------
( cd "$FIX" && git checkout -qb wow/260816-y-r1/int && git checkout -q - )
mkdir -p "$FIX/runs/archive/260816-y-r1"
printf 'archived\n' > "$FIX/runs/archive/260816-y-r1/RUN-REPORT.md"
at_table_all >> "$FIX/runs/260816-x-r1/RUN-REPORT.md"   # ADV-R13-06: every trigger recorded at --p5
( cd "$FIX" && git add -A >/dev/null && git commit -qm "archive [WOW:publish]" )
assert_rejects "archived run with surviving branch refs blocks publish (F-63)" "$FIX" \
  "branch refs survive" gate-7 --p5
( cd "$FIX" && git branch -qD wow/260816-y-r1/int )
assert_accepts "refs deleted: the archive is the only home again (F-63 control)" "$FIX" \
  gate-7 --p5
# a LIVE run's branches are legal — the check reads the archive set only
( cd "$FIX" && git checkout -qb wow/260816-x-r1/int && git checkout -q - )
assert_accepts "a live run's branches are not leaks (F-63 control)" "$FIX" gate-7 --p5
( cd "$FIX" && git branch -qD wow/260816-x-r1/int )   # the F-11 fixture below recreates it


# ---- S-6 (v0.6.2): a phantom run — an empty dir archiving strands -----------
mkdir -p "$FIX/runs/260820-ghost-r1/reports"
assert_rejects "empty run-id dir is a phantom, not an active run (S-6)" "$FIX" "phantom run" gate-7
rmdir "$FIX/runs/260820-ghost-r1/reports" "$FIX/runs/260820-ghost-r1"
# Control is the fixture itself: runs/260816-x-r1 holds files and stays legal.
assert_accepts "runs holding files are not phantoms (control)" "$FIX" gate-7

# ---- F-11 (v0.6.2, --p5 only): the run branch may not be behind main --------
# (v0.7.5: this commit used to be carried by the untracked runs/.gate-log the
# gates wrote into the fixture — prodsim/F-97 moved the log into .git/, so the
# fixture writes its own file to commit.)
printf 'base\n' > "$FIX/base.txt"
( cd "$FIX" && git add -A >/dev/null && git commit -qm "base [WOW:publish]" \
  && git branch -M main && git checkout -qb wow/260816-x-r1/int \
  && git checkout -q main && printf 'grant\n' > grant.txt && git add grant.txt \
  && git commit -qm "grant lands on main [WOW:publish]" \
  && git checkout -q wow/260816-x-r1/int )
assert_rejects "run branch behind main at --p5 (F-11)" "$FIX" "BEHIND" gate-7 --p5
assert_accepts "same branch, no --p5: mid-run being behind is legal" "$FIX" gate-7
( cd "$FIX" && git merge -q --no-edit main >/dev/null 2>&1 )
assert_accepts "main merged in: publish may proceed (control)" "$FIX" gate-7 --p5

# ---- F-36 (v0.6.4): escrow scoped to --run; archive exemption really fires --
FIX7="$(setup_fixture_repo)"
mkdir -p "$FIX7/runs/260903-pub-r1" "$FIX7/runs/260903-other-r1" "$FIX7/docs"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n' > "$FIX7/docs/GAPS.md"
printf '## new-gaps\nCV-260903-other-r1-01: cannot validate X\n' > "$FIX7/runs/260903-other-r1/RUN-REPORT.md"
{ printf '## completed\nall done ev:commit{abc1234}\n'; at_table_all; } > "$FIX7/runs/260903-pub-r1/RUN-REPORT.md"
assert_accepts "escrow scoped to the published run — another run's CV is not this publish's debt (F-36)" \
  "$FIX7" gate-7 --run 260903-pub-r1
assert_rejects "the other run still owes its escrow when IT publishes (control)" "$FIX7" "escrow" \
  gate-7 --run 260903-other-r1
# Archived runs are exempt — the old exemption compared against a TEMPLATE and never fired.
mkdir -p "$FIX7/runs/archive/260801-done-r1"
printf '## new-gaps\nCV-260801-done-r1-01: was judged at its own G4\n' > "$FIX7/runs/archive/260801-done-r1/RUN-REPORT.md"
assert_accepts "archived run reports are not re-scanned at every future P5 (F-36)" "$FIX7" \
  gate-7 --run 260903-pub-r1

# ---- S-6 addendum (v0.6.4): only-ignored files are a leftover, not a run ----
mkdir -p "$FIX7/runs/260902-left-r1"
printf '.DS_Store\n' > "$FIX7/.gitignore"
printf 'junk\n' > "$FIX7/runs/260902-left-r1/.DS_Store"
assert_rejects "dir holding only ignored files is a leftover (S-6 addendum)" "$FIX7" \
  "only git-IGNORED" gate-7 --run 260903-pub-r1
rm -rf "$FIX7/runs/260902-left-r1"
# ...but an untracked-unignored file is a run mid-creation and must stay legal.
mkdir -p "$FIX7/runs/260903-new-r1"
printf 'drafting\n' > "$FIX7/runs/260903-new-r1/HANDOFF.md"
assert_accepts "untracked real file = run mid-creation, not a phantom (control)" "$FIX7" \
  gate-7 --run 260903-pub-r1

# ---- F-37 (v0.6.4): feedback log owes write-ups at publish ------------------
printf '| id | source | state | upstream-ref |\n|---|---|---|---|\n| F-01 | run | open | - |\n' \
  > "$FIX7/docs/pilot-feedback.md"
assert_rejects "logged finding with no write-up blocks publish (F-37)" "$FIX7" "no write-up" \
  gate-7 --p5 --run 260903-pub-r1
mkdir -p "$FIX7/docs/upstream"
printf '# Findings\n## F-01 — the finding, written up\ndetail\n' > "$FIX7/docs/upstream/ISSUE-x.md"
( cd "$FIX7" && git add -A >/dev/null && git commit -qm "wire [WOW:publish]" && git branch -M main ) >/dev/null 2>&1
assert_accepts "write-up present: publish proceeds (F-37 control)" "$FIX7" gate-7 --p5 --run 260903-pub-r1

# ---- OBL-PKG-13 (v0.7.0): the escrow parses rows, resolves shorthands, and
# ---- treats an audit-trigger hit as an owed row --------------------------
FIX13="$(setup_fixture_repo)"
mkdir -p "$FIX13/runs/260903-cv-r1" "$FIX13/docs"
HDR13='| id | tag | owner | effect | successor | discharge | ev |
|---|---|---|---|---|---|---|'
# (1) a CV id mentioned in another row's PROSE is not a row — substring
#     matching called this escrowed; parsing does not.
printf '%s\n| OBL-T-50 | impl_gap | m | advisory | r2 | relates to CV-260903-cv-r1-01 somehow | ev:commit{abc1234} |\n' "$HDR13" > "$FIX13/docs/GAPS.md"
printf '## new-gaps\nCV-260903-cv-r1-01: cannot validate X\n' > "$FIX13/runs/260903-cv-r1/RUN-REPORT.md"
assert_rejects "CV mentioned in another row's prose is NOT a row (OBL-PKG-13)" "$FIX13" \
  "no ROW with that id" gate-7 --run 260903-cv-r1
printf '%s\n| CV-260903-cv-r1-01 | env_unverified | PO | advisory | later | replayed | ev:commit{abc1234} |\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_accepts "a real row with the id escrows it (control)" "$FIX13" gate-7 --run 260903-cv-r1

# (2) shorthand CV-<nn> in the run's own report resolves to the full id —
#     frisbii's real CV-01..05 were invisible to the long regex.
printf '## carry-forwards\n`CV-03` the control is real but invisible to the checker.\n' \
  > "$FIX13/runs/260903-cv-r1/RUN-REPORT.md"
assert_rejects "shorthand CV-03 demands its full-form registry row (OBL-PKG-13)" "$FIX13" \
  "shorthand" gate-7 --run 260903-cv-r1
printf '%s\n| CV-260903-cv-r1-03 | env_unverified | PO | advisory | later | replayed | ev:commit{abc1234} |\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_accepts "full-form row satisfies the shorthand (control)" "$FIX13" gate-7 --run 260903-cv-r1
# ...and the unit-scoped full form satisfies it too.
printf '%s\n| CV-260903-cv-r1-U2-03 | env_unverified | PO | advisory | later | replayed | ev:commit{abc1234} |\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_accepts "unit-scoped full form also satisfies (control)" "$FIX13" gate-7 --run 260903-cv-r1

# (3) F8 third class: an audit-trigger HIT in a RUN-REPORT is an owed audit.
printf '## audit triggers\n| AT-2 | 6 | ev:cmd{git log --oneline base..int --grep=repairs => 6 @2026-10-06T10:00:00Z} |\n' > "$FIX13/runs/260903-cv-r1/RUN-REPORT.md"
printf '%s\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_rejects "AT-2 over threshold with no open row naming it (F8)" "$FIX13" \
  "owed audit" gate-7 --run 260903-cv-r1
# prodsim/F-98 (v0.7.5): a row that merely MENTIONS the trigger — about its
# counting rule, or about another run's hit — is not this hit's record.
printf '%s\n| OBL-T-51 | audit_owed | PO | advisory | audit run | AT-2 counting rule is undefined (F-91) | ev:commit{abc1234} |\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_rejects "an open row that mentions AT-2 without naming THIS run does not escrow the hit (prodsim/F-98)" "$FIX13" \
  "naming BOTH AT-2 and the run 260903-cv-r1" gate-7 --run 260903-cv-r1
printf '%s\n| OBL-T-51 | audit_owed | PO | advisory | audit run | AT-2 hit on 260900-other-r1, audit owed | ev:commit{abc1234} |\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_rejects "an open row recording ANOTHER run's AT-2 hit does not escrow this one (prodsim/F-98)" "$FIX13" \
  "naming BOTH AT-2" gate-7 --run 260903-cv-r1
printf '%s\n| OBL-T-51 | audit_owed | PO | advisory | audit run | AT-2 remediation audit owed for 260903-cv-r1 | ev:commit{abc1234} |\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_accepts "open row naming AT-2 AND the run escrows the hit (control)" "$FIX13" gate-7 --run 260903-cv-r1
printf '## audit triggers\n| AT-2 | 3 | ev:cmd{git log --oneline base..int --grep=repairs => 3 @2026-10-06T10:00:00Z} |\n' > "$FIX13/runs/260903-cv-r1/RUN-REPORT.md"
printf '%s\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_accepts "under-threshold trigger owes nothing (control)" "$FIX13" gate-7 --run 260903-cv-r1
# ---- ADV-R9-04 (v0.7.3 R9): discharge resolution is order-INDEPENDENT ------
# Allocation in RUN-REPORT (first block, open), discharge in a verify report
# (later in the aggregate) — the old first-block-only search demanded a
# registry row for a record the run itself closed.
cat >> "$FIX/runs/260816-x-r1/RUN-REPORT.md" << 'R'

CV-260816-x-r1-09: probe env pending at wave 2
  reason: env came up in wave 3
  successor: none
  discharge: wave-3 re-probe
R
cat > "$FIX/runs/260816-x-r1/reports/U7-verify.md" << 'R'
CV-260816-x-r1-09: probe env pending at wave 2
  discharged: 2026-09-19 ev:cmd{wave-3 re-probe, output pasted in U7 report}
R
assert_accepts "allocated in RUN-REPORT, discharged in a verify report (ADV-R9-04)" "$FIX" gate-7

# ---- ADV-R9-01 (v0.7.3 R9): a FENCED "example" discharge is a mention ------
# The forgery: record a real open CV, then "quote the record format" in a
# fence carrying a fabricated ev: — the old matcher read the fence as a claim.
cat >> "$FIX/runs/260816-x-r1/RUN-REPORT.md" << 'R'

CV-260816-x-r1-10: rollback path unexercised
  reason: destructive against shared env
  successor: prod validation
  discharge: game-day exercise

The record format, for reference:

```
CV-260816-x-r1-10: rollback path unexercised
  discharged: 2026-09-19 ev:jira{WOW-1}
```
R
assert_rejects "fenced example discharge does NOT close the CV (ADV-R9-01)" "$FIX" \
  "no ROW with that id" gate-7
python3 - "$FIX/runs/260816-x-r1/RUN-REPORT.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
# the SAME text outside the fence is a claim and closes it (control)
s = s.replace("""The record format, for reference:

```
CV-260816-x-r1-10: rollback path unexercised
  discharged: 2026-09-19 ev:jira{WOW-1}
```""", """CV-260816-x-r1-10: rollback path unexercised
  discharged: 2026-09-19 ev:jira{WOW-1}""")
open(p, 'w').write(s)
PY
assert_accepts "the same discharge outside the fence closes it (ADV-R9-01 control)" "$FIX" gate-7

# ---- ADV-R9-06 (v0.7.3 R9): the escrow never passes over nothing -----------
FIX6="$(setup_fixture_repo)"
assert_rejects "--run naming a missing directory is not a pass (ADV-R9-06)" "$FIX6" \
  "names no directory" gate-7 --run 260919-ghost-r1
# a run that died after verify: CVs in reports/*-verify.md, no RUN-REPORT.
# Explicitly named, it is under judgment — the CV is escrow-demanded.
mkdir -p "$FIX6/runs/260919-dead-r1/reports"
cat > "$FIX6/runs/260919-dead-r1/reports/U1-verify.md" << 'R'
Grade: PASS-with-carry-forwards

CV-260919-dead-r1-U1-01: integration env never came back
  reason: run died between verify and report assembly
  successor: none
  discharge: rerun
R
assert_rejects "verify-only run named with --run: CV is escrow-demanded (ADV-R9-06)" "$FIX6" \
  "no ROW with that id" gate-7 --run 260919-dead-r1
# unnamed, the F-36 shield holds (mid-flight siblings stay invisible) but the
# walk now SAYS what it skipped.
assert_output "unnamed walk names the verify-only dir it skipped (ADV-R9-06)" "$FIX6" \
  "verify reports but no RUN-REPORT" gate-7
# an existing dir with NEITHER a RUN-REPORT nor verify reports walks nothing —
# and an escrow that judged nothing over an explicit --run is not a pass.
mkdir -p "$FIX6/runs/260919-mid-r1"
printf 'position\n' > "$FIX6/runs/260919-mid-r1/HANDOFF.md"
assert_rejects "--run over a dir with nothing judgeable walks 0 and fails (ADV-R9-06)" "$FIX6" \
  "walked 0 runs" gate-7 --run 260919-mid-r1

# ---- ADV-R9-07 (v0.7.3 R9): one section regex, any heading level -----------
# '### audit triggers' used to derive a hit in status.mjs while the escrow
# (##-anchored) stayed silent — same value, two consumers, opposite answers.
mkdir -p "$FIX6/runs/260919-at3-r1"
printf '### audit triggers\n| AT-2 | 6 | ev:jira{WOW-3} |\n' > "$FIX6/runs/260919-at3-r1/RUN-REPORT.md"
assert_rejects "AT hit under a ### heading is seen by the escrow (ADV-R9-07)" "$FIX6" \
  "owed audit" gate-7 --run 260919-at3-r1
# ---- ADV-R10-01 (R9b): the forgery re-ran through the ADJACENT mention
# channels the day the ``` one closed — tilde fences and indented code.
FIXA="$(setup_fixture_repo)"
mkdir -p "$FIXA/runs/260920-tld-r1"
cat > "$FIXA/runs/260920-tld-r1/RUN-REPORT.md" << 'R'
CV-260920-tld-r1-01: rollback path unexercised
  reason: destructive against shared env
  successor: prod validation
  discharge: game-day exercise

The record format, for reference:

~~~
CV-260920-tld-r1-01: rollback path unexercised
  discharged: 2026-09-20 ev:jira{WOW-1}
~~~
R
assert_rejects "a ~~~-fenced example discharge does NOT close the CV (ADV-R10-01)" "$FIXA" \
  "no ROW with that id" gate-7 --run 260920-tld-r1
cat > "$FIXA/runs/260920-tld-r1/RUN-REPORT.md" << 'R'
CV-260920-tld-r1-01: rollback path unexercised
  reason: destructive against shared env
  successor: prod validation
  discharge: game-day exercise

The record format, for reference:

    CV-260920-tld-r1-01: rollback path unexercised
      discharged: 2026-09-20 ev:jira{WOW-1}
R
assert_rejects "an INDENTED-code example discharge does NOT close the CV (ADV-R10-01)" "$FIXA" \
  "no ROW with that id" gate-7 --run 260920-tld-r1

# ---- ADV-R10-04 (R9b): fence state resets per FILE — one unclosed fence in
# RUN-REPORT must not mark every verify report as fenced and hide a real
# cross-file discharge (the exact case ADV-R9-04 exists for).
mkdir -p "$FIXA/runs/260920-tld-r1/reports"
cat > "$FIXA/runs/260920-tld-r1/RUN-REPORT.md" << 'R'
CV-260920-tld-r1-02: probe env pending at wave 2
  reason: env came up in wave 3
  successor: none
  discharge: wave-3 re-probe

A truncated paste left this fence unclosed:
```
some quoted output
R
cat > "$FIXA/runs/260920-tld-r1/reports/U1-verify.md" << 'R'
CV-260920-tld-r1-02: probe env pending at wave 2
  discharged: 2026-09-20 ev:cmd{wave-3 re-probe, output pasted in U1 report}
R
assert_accepts "unclosed fence in RUN-REPORT does not hide the verify-file discharge (ADV-R10-04)" \
  "$FIXA" gate-7 --run 260920-tld-r1

# ---- ADV-R10-03 (R9b): a fenced '# comment' inside the audit-triggers
# section must not terminate it — the recorded hit stays escrowed.
mkdir -p "$FIXA/runs/260920-cmt-r1"
cat > "$FIXA/runs/260920-cmt-r1/RUN-REPORT.md" << 'R'
## audit triggers

```sh
# count BLOCKED rows in the report
grep -c BLOCKED reports/*.md
```

| AT-2 | 6 | ev:jira{WOW-3} |
R
assert_rejects "AT hit below a fenced # comment is still seen by the escrow (ADV-R10-03)" "$FIXA" \
  "owed audit" gate-7 --run 260920-cmt-r1

# ---- ADV-R10-09 (R9b): naming an archived run says ARCHIVED, not 'missing'.
mkdir -p "$FIXA/runs/archive/260101-done-r1"
printf 'archived\n' > "$FIXA/runs/archive/260101-done-r1/RUN-REPORT.md"
assert_rejects "--run on an archived run names the archive and F-36 (ADV-R10-09)" "$FIXA" \
  "ARCHIVED" gate-7 --run 260101-done-r1
# ---- platform/F-77 + prodsim/F-88 (v0.7.4): at --p5 the named run is graded
# FROM THE ARCHIVE — P5 step 3 archives, step 6 names the run, and the phase's
# own documented command must pass on a clean publish and still bite on debt.
FIXP="$(setup_fixture_repo)"
( cd "$FIXP" && git branch -M main ) >/dev/null 2>&1
mkdir -p "$FIXP/runs/archive/260921-pub-r1"
printf '# RUN-REPORT\n\n## completed\n| id | status | ev |\n|---|---|---|\n| T01 | COMPLETED | ev:jira{WOW-1} |\n' \
  > "$FIXP/runs/archive/260921-pub-r1/RUN-REPORT.md"
assert_rejects "a RUN-REPORT recording no trigger rows is refused at --p5 — unrecorded is not the green direction (ADV-R13-06)" "$FIXP" \
  "records no AT-1 row in its \`## audit triggers\` table (no such section)" gate-7 --p5 --run 260921-pub-r1
{ printf '# RUN-REPORT\n\n## completed\n| id | status | ev |\n|---|---|---|\n| T01 | COMPLETED | ev:jira{WOW-1} |\n'; at_table_all | grep -v 'AT-6 '; } \
  > "$FIXP/runs/archive/260921-pub-r1/RUN-REPORT.md"
assert_rejects "one trigger missing from an otherwise complete table is named (ADV-R13-06)" "$FIXP" \
  "records no AT-6 row in its \`## audit triggers\` table —" gate-7 --p5 --run 260921-pub-r1
{ printf '# RUN-REPORT\n\n## completed\n| id | status | ev |\n|---|---|---|\n| T01 | COMPLETED | ev:jira{WOW-1} |\n'; at_table_all; } \
  > "$FIXP/runs/archive/260921-pub-r1/RUN-REPORT.md"
assert_accepts "P5 sweep grades the just-archived named run and passes clean (F-77/F-88)" "$FIXP" \
  gate-7 --p5 --run 260921-pub-r1
# grading is REAL: an open CV in the archived run's report is still demanded
cat >> "$FIXP/runs/archive/260921-pub-r1/RUN-REPORT.md" << 'R'

## new-gaps
CV-260921-pub-r1-01: rollback unexercised
  reason: destructive
  successor: none
  discharge: game-day
R
assert_rejects "archived named run's open CV is still escrow-demanded at --p5 (F-88)" "$FIXP" \
  "no ROW with that id" gate-7 --p5 --run 260921-pub-r1
printf '| CV-260921-pub-r1-01 | env_unverified | PO | advisory | later | game-day | ev:jira{WOW-2} |\n' >> "$FIXP/docs/GAPS.md"
assert_accepts "registry row escrows it; publish proceeds (F-88 control)" "$FIXP" \
  gate-7 --p5 --run 260921-pub-r1
# ...and surviving branch refs still fail the same invocation (F-77 non-vacuity)
( cd "$FIXP" && git branch wow/260921-pub-r1/int ) >/dev/null 2>&1
assert_rejects "archived named run with surviving refs still fails at --p5 (F-63/F-77)" "$FIXP" \
  "branch refs survive" gate-7 --p5 --run 260921-pub-r1
assert_output "the leak message states its count before its sample (prodsim/F-79)" "$FIXP" \
  "refs survive (1):" gate-7 --p5 --run 260921-pub-r1
( cd "$FIXP" && git branch -D wow/260921-pub-r1/int ) >/dev/null 2>&1
# outside --p5 the archived refusal holds (F-36/F-65 unchanged)
assert_rejects "outside --p5 an archived --run is still refused (F-36 control)" "$FIXP" \
  "ARCHIVED" gate-7 --run 260921-pub-r1

# ---- platform/F-80 (v0.7.4): a registry row's deleted proof refuses publish.
printf '| OBL-T-90 | impl_gap | PO | advisory | later | fixed | ev:file{runs/quick/260910-note/NOTE.md:3} |\n' >> "$FIXP/docs/GAPS.md"
assert_rejects "registry citation to a GC-deleted file refuses publish (platform/F-80)" "$FIXP" \
  "proof has been deleted" gate-7 --p5 --run 260921-pub-r1
# the archive rewrite of a moved run file is not a loss
python3 - "$FIXP/docs/GAPS.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
open(p, 'w').write(s.replace("ev:file{runs/quick/260910-note/NOTE.md:3}",
                             "ev:file{runs/260921-pub-r1/RUN-REPORT.md:2}"))
PY
assert_accepts "citation into the archived run resolves via the archive rewrite (F-80 control)" \
  "$FIXP" gate-7 --p5 --run 260921-pub-r1
# ---- prodsim/F-87b/d (v0.7.4): a fenced grep paste is not a table, and a
# finding names the file it was read from.
FIX87="$(setup_fixture_repo)"
mkdir -p "$FIX87/runs/260922-esc-r1/reports"
printf '# RUN-REPORT\n\n| id | status | ev |\n|---|---|---|\n| T01 | COMPLETED | ev:jira{WOW-1} |\n' \
  > "$FIX87/runs/260922-esc-r1/RUN-REPORT.md"
cat > "$FIX87/runs/260922-esc-r1/reports/U1-verify.md" << 'R'
Probing the registry, pasted verbatim:

```
32:| REQ-PROBE-SIGNAL | DEFERRED | later |
33:| REQ-OTHER | OPEN | now |
```

| id | Status | note |
|---|---|---|
| REQ-REAL-THING | DEFERRED | genuinely deferred |
R
OUT87="$( cd "$FIX87" && ./scripts/wow/gates.sh gate-7 --run 260922-esc-r1 2>&1 )"; RC87=$?
if [ "$RC87" -ne 0 ] && printf '%s' "$OUT87" | grep -q "defers REQ-REAL-THING" \
   && ! printf '%s' "$OUT87" | grep -q "defers 32:"; then
  echo "  ok   real deferral demanded under its REAL id; fenced grep rows ignored (F-87b)"; PASS=$((PASS+1))
else
  echo "  FAIL phantom grep-prefix id or missed real deferral (F-87b)"; printf '%s\n' "$OUT87" | head -4; FAIL=$((FAIL+1))
fi
if printf '%s' "$OUT87" | grep -q "U1-verify.md defers"; then
  echo "  ok   the finding names the verify report it was read from (F-87d)"; PASS=$((PASS+1))
else
  echo "  FAIL finding attributed to the wrong file (F-87d)"; printf '%s\n' "$OUT87" | head -3; FAIL=$((FAIL+1))
fi
# ---- prodsim/F-87a: a malformed registry row is loud at the escrow too -----
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| OBL-T-99 | x | PO | not-a-real-effect | s | d | ev:jira{W-1} |\n' \
  > "$FIX87/docs/GAPS.md"
assert_rejects "malformed registry row is loud at the escrow, not silently non-blocking (F-87a)" \
  "$FIX87" "cannot fully parse" gate-7 --run 260922-esc-r1
# ---- ADV-R11-03 (R11b): a status table INSIDE a fence is still an obligation
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n' > "$FIX87/docs/GAPS.md"
cat > "$FIX87/runs/260922-esc-r1/reports/U1-verify.md" << 'R'
Quoted from the plan:

```markdown
| id | Status | note |
|---|---|---|
| REQ-HIDDEN-THING | DEFERRED | tucked into a fence |
```
R
assert_rejects "a DEFERRED row inside a fence is still escrow-demanded (ADV-R11-03)" "$FIX87" \
  "defers REQ-HIDDEN-THING" gate-7 --run 260922-esc-r1
# ---- DEV-R11-09 (R11b): a CITED stale stub is retained, an uncited one listed
FIXQ="$(setup_fixture_repo)"
mkdir -p "$FIXQ/runs/quick/260701-cited" "$FIXQ/runs/quick/260701-orphan" "$FIXQ/runs/260922-q-r1"
printf '## what\nx\n## result\n\n' > "$FIXQ/runs/quick/260701-cited/NOTE.md"
printf '## what\nx\n## result\n\n' > "$FIXQ/runs/quick/260701-orphan/NOTE.md"
backdate_file "$FIXQ/runs/quick/260701-cited/NOTE.md" 60; backdate_file "$FIXQ/runs/quick/260701-orphan/NOTE.md" 60
printf '# RUN-REPORT\n' > "$FIXQ/runs/260922-q-r1/RUN-REPORT.md"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| OBL-T-80 | x | PO | advisory | s | d | ev:file{runs/quick/260701-cited/NOTE.md} |\n' > "$FIXQ/docs/GAPS.md"
assert_rejects "an UNCITED stale stub is still listed for deletion (DEV-R11-09 control)" "$FIXQ" \
  "260701-orphan" gate-7 --run 260922-q-r1
assert_output "a CITED stale stub is retained and says who cites it (DEV-R11-09)" "$FIXQ" \
  "260701-cited/NOTE.md is empty and" gate-7 --run 260922-q-r1
# ---- prodsim/F-89 (v0.7.5, five recurrences): a shorthand is a WHOLE token ----
FIX89="$(setup_fixture_repo)"
mkdir -p "$FIX89/runs/260903-sh-r1/reports"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n' > "$FIX89/docs/GAPS.md"
printf '# RUN-REPORT\nno records\n' > "$FIX89/runs/260903-sh-r1/RUN-REPORT.md"
cat > "$FIX89/runs/260903-sh-r1/reports/U2-verify.md" << 'R'
No `CV-260903-sh-r1-U2-` records were allocated. A grep for CV-260903-sh… found nothing,
and the placeholder CV-260903-sh-r1-U<n>-01 matched no row. Subject cut: "carried as CV-2609".
R
assert_accepts "a truncated / placeholder / cut full id is NOT a CV-26 shorthand (prodsim/F-89)" "$FIX89" \
  gate-7 --run 260903-sh-r1
printf 'Carried: CV-07 stays open. Again: CV-07 is carried.\n' >> "$FIX89/runs/260903-sh-r1/reports/U2-verify.md"
assert_rejects "a real whole-token shorthand with no row is still demanded (F-89 control)" "$FIX89" \
  "reports/U2-verify.md uses shorthand CV-07" gate-7 --run 260903-sh-r1
OUT89="$(cd "$FIX89" && bash scripts/wow/gates.sh gate-7 --run 260903-sh-r1 2>&1)" || true
if [ "$(printf '%s\n' "$OUT89" | grep -c 'uses shorthand CV-07')" = "1" ]; then
  echo "  ok   shorthand verdict given once and attributed to the file it was read from (F-87d/F-102)"; PASS=$((PASS+1))
else
  echo "  FAIL shorthand verdict duplicated or misattributed"; printf '%s\n' "$OUT89" | head -4; FAIL=$((FAIL+1))
fi
# ---- prodsim/F-102 (v0.7.5): a shorthand honours an evidenced in-run discharge
cat > "$FIX89/runs/260903-sh-r1/reports/U3-verify.md" << 'R'
CV-260903-sh-r1-U3-13: the probe could not be run against the live gateway
  reason: gateway down during wave 2
  discharged: 2026-10-03 ev:cmd{node probe.mjs => 200 @2026-10-03T10:00:00Z}
Later ruling: CV-13 is closed as above; CV-13 needs no registry row.
R
printf 'Carried: CV-260903-sh-r1-07 stays open.\n' > "$FIX89/runs/260903-sh-r1/reports/U2-verify.md"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| CV-260903-sh-r1-07 | env_unverified | PO | advisory | later | replayed | ev:commit{abc1234} |\n' > "$FIX89/docs/GAPS.md"
assert_accepts "shorthand of a record discharged in-run WITH evidence passes (prodsim/F-102)" "$FIX89" \
  gate-7 --run 260903-sh-r1
replace_in_file "$FIX89/runs/260903-sh-r1/reports/U3-verify.md" '  discharged: 2026-10-03 ev:cmd{node probe.mjs => 200 @2026-10-03T10:00:00Z}' '  discharged: 2026-10-03'
assert_rejects "shorthand of an UNEVIDENCED in-run discharge stays demanded (F-102/F-51)" "$FIX89" \
  "uses shorthand CV-13 for CV-260903-sh-r1-U3-13, which is marked discharged WITHOUT" gate-7 --run 260903-sh-r1
# ---- prodsim/F-105 + platform/F-93 (v0.7.5): one VF id defined in two reports
FIX105="$(setup_fixture_repo)"
mkdir -p "$FIX105/runs/260930-vf-r1/reports"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n' > "$FIX105/docs/GAPS.md"
printf '# RUN-REPORT\n' > "$FIX105/runs/260930-vf-r1/RUN-REPORT.md"
printf '## Findings\n- **VF-U3-07** (note): wiring test not run by npm test\n' > "$FIX105/runs/260930-vf-r1/reports/U3-verify.md"
printf '## Findings\n- **VF-U3-07** (should): PAM-03 discharge of T63 (i)\nCites VF-U3-07 above.\n' > "$FIX105/runs/260930-vf-r1/reports/AM-03-verify.md"
assert_rejects "VF-U3-07 defined in two report files of one run is refused (prodsim/F-105)" "$FIX105" \
  "VF-U3-07 is DEFINED in 2 report files" gate-7 --run 260930-vf-r1
printf '## Findings\n- **VF-AM03-01** (should): PAM-03 discharge of T63 (i)\nCites VF-U3-07 (U3 verify) for context.\n' > "$FIX105/runs/260930-vf-r1/reports/AM-03-verify.md"
assert_accepts "the amendment verifier allocating in its own segment passes; a CITATION is not a definition (F-105 control)" "$FIX105" \
  gate-7 --run 260930-vf-r1
# ---- ADV-R16-06 (R16b): one VF-ORCH id allocated by two delegate reports
FIXD="$(setup_fixture_repo)"
mkdir -p "$FIXD/runs/260930-vf-r1/orch"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n' > "$FIXD/docs/GAPS.md"
printf '# RUN-REPORT\n' > "$FIXD/runs/260930-vf-r1/RUN-REPORT.md"
printf '# classify 1\n\n## hand-back\n- verdict: PASS\n- ids: VF-ORCH-01\n- pointers: body\n- parked: none\n\n## findings\n\n- VF-ORCH-01 — a contract deviation, not bookkeeping\n' > "$FIXD/runs/260930-vf-r1/orch/classify-1.md"
printf '# classify 2\n\n## hand-back\n- verdict: PASS\n- ids: VF-ORCH-01, VF-ORCH-02\n- pointers: body\n- parked: none\n\n| id | state |\n|---|---|\n| VF-ORCH-01 | carried |\n\n## findings\n\n- VF-ORCH-02 — a new finding\n' > "$FIXD/runs/260930-vf-r1/orch/classify-2.md"
assert_rejects "VF-ORCH-01 allocated by two delegate reports (both list it in ids:) is refused at the escrow (ADV-R16-06)" "$FIXD" \
  "VF-ORCH-01 is DEFINED in 2 report files (runs/260930-vf-r1/orch/classify-1.md, runs/260930-vf-r1/orch/classify-2.md)" gate-7 --run 260930-vf-r1
replace_in_file "$FIXD/runs/260930-vf-r1/orch/classify-2.md" "- ids: VF-ORCH-01, VF-ORCH-02" "- ids: VF-ORCH-02"
assert_accepts "control: the later classifier lists only its own id and carries the earlier one in a table row — one allocator each (ADV-R16-06)" "$FIXD" \
  gate-7 --run 260930-vf-r1
printf '# walk 1\n\n## hand-back\n- verdict: PASS\n- ids: none\n- pointers: body\n- parked: none\n\n| id | class |\n|---|---|\n| VF-ORCH-01 | defer |\n| VF-ORCH-02 | defer |\n\nVF-ORCH-01 and VF-ORCH-02 are walked above.\n' > "$FIXD/runs/260930-vf-r1/orch/walk-1.md"
assert_accepts "control: a walk table and a sentence carrying both ids define nothing (ADV-R16-06)" "$FIXD" \
  gate-7 --run 260930-vf-r1
rm -rf "$FIXD"
# ---- prodsim/F-114 (v0.7.5): stub age is the directory date, not the mtime
FIX114="$(setup_fixture_repo)"
mkdir -p "$FIX114/runs/quick/250101-old-stub" "$FIX114/runs/260922-q2-r1"
printf '## what\nx\n## result\n\n' > "$FIX114/runs/quick/250101-old-stub/NOTE.md"   # fresh mtime (a new clone)
printf '# RUN-REPORT\n' > "$FIX114/runs/260922-q2-r1/RUN-REPORT.md"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n' > "$FIX114/docs/GAPS.md"
assert_rejects "an empty stub dated 250101 with a FRESH mtime is still stale (prodsim/F-114)" "$FIX114" \
  "250101-old-stub/NOTE.md has an empty result" gate-7 --run 260922-q2-r1
cp "$WOW_DIR/status.mjs" "$FIX114/scripts/wow/"
S_OUT="$( cd "$FIX114" && node scripts/wow/status.mjs --json | python3 -c "import json,sys; q=json.load(sys.stdin)['lanes']['quick']; print([x['stale'] for x in q if x['slug']=='250101-old-stub'][0])" )"
[ "$S_OUT" = "True" ] && { echo "  ok   status.mjs reads the same age (F-114)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL status.mjs stub age still mtime-based: $S_OUT (F-114)"; FAIL=$((FAIL+1)); }
# ---- R12b: ADV-R12-01 / DEV-R12-03 — a RUN-REPORT defects row is a REFERENCE, not a definition
printf '# RUN-REPORT\n\n## defects\n| id | what | status |\n|---|---|---|\n| VF-U3-07 | wiring test not run | COMPLETED ev:commit{abc1234} |\n\n## findings carried\n- VF-U3-07 — carried to G4\n' > "$FIX105/runs/260930-vf-r1/RUN-REPORT.md"
printf '## Findings\n- **VF-U3-07** (note): wiring test not run by npm test\n' > "$FIX105/runs/260930-vf-r1/reports/U3-verify.md"
printf '## Findings\n| finding | Closure |\n|---|---|\n| VF-U3-07 | CLOSED |\n' > "$FIX105/runs/260930-vf-r1/reports/AM-03-verify.md"
assert_accepts "a RUN-REPORT defects row and a closure table row naming a VF are references, not definitions (ADV-R12-01, DEV-R12-03)" "$FIX105" \
  gate-7 --run 260930-vf-r1
# ---- R12b: ADV-R12-18 — the AT-2 row cites a runnable command
printf '## audit triggers\n| AT-2 | 6 | ev:commit{abc1234} |\n' > "$FIX13/runs/260903-cv-r1/RUN-REPORT.md"
printf '%s\n| OBL-T-51 | audit_owed | PO | advisory | audit run | AT-2 remediation audit owed for 260903-cv-r1 | ev:commit{abc1234} |\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_rejects "an AT-2 row whose citation is not a runnable command is refused (prodsim/F-91 fix 2, ADV-R12-18)" "$FIX13" \
  "records AT-2 = 6 without an ev:cmd" gate-7 --run 260903-cv-r1
printf '## audit triggers\n| AT-2 | 6 | ev:cmd{git log --oneline base..int --grep=repairs => 6 @2026-10-06T10:00:00Z} |\n' > "$FIX13/runs/260903-cv-r1/RUN-REPORT.md"
assert_accepts "an AT-2 row citing a runnable command passes (ADV-R12-18 control)" "$FIX13" gate-7 --run 260903-cv-r1
# ---- R12b: ADV-R12-06 — a backticked AT row is a mention, never a recorded value
printf '## audit triggers\n| trigger | threshold |\n|---|---|\n| `AT-5` | `1` fires the audit |\n\n| AT-5 | 0 | ev:commit{abc1234} |\n' > "$FIX13/runs/260903-cv-r1/RUN-REPORT.md"
printf '%s\n' "$HDR13" > "$FIX13/docs/GAPS.md"
assert_accepts "a backticked threshold-documentation row does not parse as a recorded hit (ADV-R12-06)" "$FIX13" gate-7 --run 260903-cv-r1
# ---- R12b: ADV-R12-12 — an invalid directory date falls back to mtime, never a negative age
mkdir -p "$FIX114/runs/quick/261399-bad-date"
printf '## what\nx\n## result\n\n' > "$FIX114/runs/quick/261399-bad-date/NOTE.md"
backdate_file "$FIX114/runs/quick/261399-bad-date/NOTE.md" 60
assert_rejects "an unparseable directory date falls back to the mtime (ADV-R12-12)" "$FIX114" \
  "261399-bad-date/NOTE.md has an empty result and is 60 days old" gate-7 --run 260922-q2-r1

# ---- v0.7.7 (engine/F-130): the VF double-definition arm reads a line-head id
# in ANOTHER segment's verify report as a citation (the rule GATE-15 uses)
FIX130="$(setup_fixture_repo)"
mkdir -p "$FIX130/runs/261014-p-r1/reports"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n' > "$FIX130/docs/GAPS.md"
printf '# RUN-REPORT\n' > "$FIX130/runs/261014-p-r1/RUN-REPORT.md"
printf '## Findings\n- VF-U1-01 — the check passes on an empty input\n' > "$FIX130/runs/261014-p-r1/reports/U1-verify.md"
printf '## Context\n- VF-U1-01 (U1 verifier finding, cited here) bounds what this unit could re-run\n- VF-AM03-01 (the amendment verifier found the same)\n' > "$FIX130/runs/261014-p-r1/reports/U2-verify.md"
printf '## Findings\n- VF-AM03-01 — the amended check is vacuous\n' > "$FIX130/runs/261014-p-r1/reports/AM-03-verify.md"
F130_OUT="$( cd "$FIX130" && scripts/wow/gates.sh gate-7 --run 261014-p-r1 2>&1 )"
case "$F130_OUT" in
  *"DEFINED in"*) echo "  FAIL a second verifier CITING a finding at a bullet head is read as a second definition (engine/F-130)"; printf '%s\n' "$F130_OUT" | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
  *) echo "  ok   a VF id cited at a bullet head in ANOTHER unit's verify report is not a second definition (engine/F-130)"; PASS=$((PASS+1)) ;;
esac
printf '## Findings\n- VF-U1-01 — a different finding minted by a second verifier of U1\n' > "$FIX130/runs/261014-p-r1/reports/U1-delta-verify.md"
assert_rejects "two verify reports of ONE segment defining one VF id are still refused (control, prodsim/F-105 kept under engine/F-130)" "$FIX130" \
  "VF-U1-01 is DEFINED in 2 report files" gate-7 --run 261014-p-r1
rm -rf "$FIX130"
# ---- v0.7.7 (engine/F-142): a run-local CV shorthand resolves to a registry row in the ORCH segment
FIXO="$(setup_fixture_repo)"
mkdir -p "$FIXO/runs/261014-o-r1/reports"
printf '# RUN-REPORT\nno records\n' > "$FIXO/runs/261014-o-r1/RUN-REPORT.md"
printf 'Carried: CV-07 stays open.\n' > "$FIXO/runs/261014-o-r1/reports/U2-verify.md"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| CV-261014-o-r1-ORCH-07 | env_unverified | PO | advisory | later | replayed | ev:commit{abc1234} |\n' > "$FIXO/docs/GAPS.md"
assert_accepts "a CV shorthand resolves to its full row in the ORCH segment (engine/F-142)" "$FIXO" gate-7 --run 261014-o-r1
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| CV-261014-o-r1-ORCH-08 | env_unverified | PO | advisory | later | replayed | ev:commit{abc1234} |\n' > "$FIXO/docs/GAPS.md"
assert_rejects "… and another number's ORCH row does not satisfy it (control, engine/F-142)" "$FIXO" \
  "uses shorthand CV-07" gate-7 --run 261014-o-r1
rm -rf "$FIXO"
# =============================================================================
# v0.7.7 (R15, package B4): the escrow's discharge model, the id tails, the
# long-CV walk's scope, list-marker cells, and the advisory arms.
# =============================================================================
# b4_silent <label> <dir> <substring> <args…> — the gate ACCEPTS and does NOT
# print the substring (the control side of every "is now reported" assertion).
b4_silent() {
  local label="$1"; shift; local dir="$1"; shift; local nope="$1"; shift
  local out rc
  out="$( cd "$dir" && "$dir/scripts/wow/gates.sh" "$@" 2>&1 )"; rc=$?
  if [ "$rc" -eq 0 ] && ! grep -qF -- "$nope" <<<"$out"; then
    echo "  ok   silent:    $label"; PASS=$((PASS+1))
  else
    echo "  FAIL not silent / not accepted: $label"; echo "$out" | sed 's/^/       /'; FAIL=$((FAIL+1))
  fi
}
HDRB='| id | tag | owner | effect | successor | discharge | ev |
|---|---|---|---|---|---|---|'

# ---- advisor/F-209: a DISCHARGED deferral (row struck, discharge evidence in
# the ev cell) was refused forever — the only green route was editing the
# verifier's report.
FB="$(setup_fixture_repo)"
mkdir -p "$FB/runs/260816-x-r1/reports" "$FB/docs"
cat > "$FB/runs/260816-x-r1/reports/U10-verify.md" << 'R'
Grade: PASS-with-carry-forwards

| task | status | note |
|---|---|---|
| 260816-x-r1.T40 | DEFERRED CV-260816-x-r1-U10-10 | manual step owned by the PO |

CV-260816-x-r1-U10-10: the manual step cannot be validated in-run
  reason: needs the PO
  successor: PO performs it
  discharge: PO attests
R
printf '%s\n| CV-260816-x-r1-U10-10 | env_unverified | PO | advisory | PO | 260816-x-r1.T40 performed | ev:commit{abc1234} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_accepts "an OPEN row referencing the deferred task escrows it (control, advisor/F-209)" "$FB" gate-7 --run 260816-x-r1
printf '%s\n| ~~CV-260816-x-r1-U10-10~~ | env_unverified | PO | advisory | PO | 260816-x-r1.T40 performed | ev:commit{abc1234} ev:commit{def5678} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_accepts "a STRUCK row carrying creation + discharge evidence satisfies the DEFERRED cell — report untouched (advisor/F-209)" "$FB" gate-7 --run 260816-x-r1
printf '%s\n| ~~CV-260816-x-r1-U10-10~~ | env_unverified | PO | advisory | PO | 260816-x-r1.T40 performed | ev:commit{abc1234} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_rejects "a row struck WITHOUT discharge evidence is an unevidenced closure and satisfies nothing (advisor/F-209)" "$FB" \
  "defers 260816-x-r1.T40 and the only row in docs/GAPS.md that references it is STRUCK without evidence" gate-7 --run 260816-x-r1
printf '%s\n| ~~CV-260816-x-r1-U10-10~~ | env_unverified | PO | advisory | PO | 260816-x-r1.T40 performed | ev:commit{abc1234} `ev:commit{def5678}` |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_rejects "a backticked second citation is a mention, not discharge evidence (advisor/F-209)" "$FB" \
  "STRUCK without evidence" gate-7 --run 260816-x-r1
printf '%s\n| ~~CV-260816-x-r1-U10-10~~ | env_unverified | PO | advisory | PO | 260816-x-r1.T40 waived | ev:attest{PO: Q "is T40 still owed?" A "no, retired" @2026-11-20} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_accepts "a struck row carrying a PO ruling in Q/A form satisfies the DEFERRED cell (advisor/F-209, prodsim/F-137)" "$FB" gate-7 --run 260816-x-r1
printf '%s\n| ~~CV-260816-x-r1-U10-10~~ | env_unverified | PO | advisory | PO | another task performed | ev:commit{abc1234} ev:commit{def5678} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_rejects "an evidenced struck row that does not REFERENCE the task still leaves it demanded (advisor/F-209 control)" "$FB" \
  "defers 260816-x-r1.T40 and no OPEN row in docs/GAPS.md references it" gate-7 --run 260816-x-r1

# ---- prodsim/F-137 (DESIGN, same discharge model): an audit-trigger hit whose
# row was struck on a PO overrule (or on the performed audit) was refused.
mkdir -p "$FB/runs/260904-at-r1"
printf '## audit triggers\n| AT-2 | 8 | ev:cmd{git log --oneline base..int --grep=repairs => 8 @2026-11-30T10:00:00Z} |\n' > "$FB/runs/260904-at-r1/RUN-REPORT.md"
printf '%s\n| OBL-T-83 | audit_owed | PO | advisory | audit run | AT-2 hit on 260904-at-r1, audit owed | ev:commit{abc1234} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_accepts "a trigger hit with its OPEN row passes (control, prodsim/F-137)" "$FB" gate-7 --run 260904-at-r1
printf '%s\n| ~~OBL-T-83~~ | audit_owed | PO | advisory | audit run | AT-2 hit on 260904-at-r1, overruled | ev:attest{PO: Q "audit the AT-2 hit of 260904-at-r1?" A "201 b - no" @2026-11-30} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_accepts "a hit's row struck on a PO overrule cited in Q/A form passes (prodsim/F-137)" "$FB" gate-7 --run 260904-at-r1
printf '%s\n| ~~OBL-T-83~~ | audit_owed | PO | advisory | audit run | AT-2 hit on 260904-at-r1, audit done | ev:commit{abc1234} ev:file{docs/GAPS.md} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_accepts "a hit's row struck with the audit's discharge evidence passes (prodsim/F-137)" "$FB" gate-7 --run 260904-at-r1
printf '%s\n| ~~OBL-T-83~~ | audit_owed | PO | advisory | audit run | AT-2 hit on 260904-at-r1, dropped | ev:commit{abc1234} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_rejects "a hit's row struck with NO ruling and no discharge evidence still fails (prodsim/F-137)" "$FB" \
  "a row naming both exists but is STRUCK without evidence" gate-7 --run 260904-at-r1
printf '%s\n| ~~OBL-T-83~~ | audit_owed | PO | advisory | audit run | AT-2 hit on 260900-other-r1, overruled | ev:attest{PO: Q "audit it?" A "no" @2026-11-30} |\n' "$HDRB" > "$FB/docs/GAPS.md"
assert_rejects "a PO overrule about ANOTHER run's hit does not retire this one (prodsim/F-137 control, F-98)" "$FB" \
  "naming BOTH AT-2 and the run 260904-at-r1" gate-7 --run 260904-at-r1

# ---- prodsim/F-115: two-digit tails truncated three-digit ids; re-verify
# reports were read by nothing.
FC="$(setup_fixture_repo)"
mkdir -p "$FC/runs/260817-id-r1/reports" "$FC/docs"
printf 'Grade: PASS-with-carry-forwards\n\nCV-260817-id-r1-U4-100: the hundredth limit\n  reason: x\n  successor: y\n  discharge: z\n' > "$FC/runs/260817-id-r1/reports/U4-verify.md"
printf '%s\n| CV-260817-id-r1-U4-10 | env_unverified | PO | advisory | later | replayed | ev:commit{abc1234} |\n' "$HDRB" > "$FC/docs/GAPS.md"
assert_rejects "a three-digit CV is demanded under ITS id; the two-digit prefix's row does not satisfy it (prodsim/F-115)" "$FC" \
  "U4-verify.md records CV-260817-id-r1-U4-100 but" gate-7 --run 260817-id-r1
printf '%s\n| CV-260817-id-r1-U4-100 | env_unverified | PO | advisory | later | replayed | ev:commit{abc1234} |\n' "$HDRB" > "$FC/docs/GAPS.md"
assert_accepts "the registered three-digit CV is accepted (prodsim/F-115)" "$FC" gate-7 --run 260817-id-r1
printf 'Grade: PASS\n\nNo open limits.\n' > "$FC/runs/260817-id-r1/reports/U4-verify.md"
printf 'Re-verify.\n\nCV-260817-id-r1-U4-07: found on the second pass\n  reason: x\n' > "$FC/runs/260817-id-r1/reports/U4-verify-2.md"
assert_rejects "a record born in reports/U4-verify-2.md is read (prodsim/F-115)" "$FC" \
  "U4-verify-2.md records CV-260817-id-r1-U4-07 but" gate-7 --run 260817-id-r1
mv "$FC/runs/260817-id-r1/reports/U4-verify-2.md" "$FC/runs/260817-id-r1/reports/PAM-01-reverify.md"
assert_rejects "a record born in reports/PAM-01-reverify.md is read (prodsim/F-115)" "$FC" \
  "PAM-01-reverify.md records CV-260817-id-r1-U4-07 but" gate-7 --run 260817-id-r1
mv "$FC/runs/260817-id-r1/reports/PAM-01-reverify.md" "$FC/runs/260817-id-r1/reports/U4.md"
# R15b: this line asserted ACCEPT ("an executor report is still not an escrow source") —
# the expectation ADV-R15a-02 finds wrong: handback.allocator_scope lets an executor
# allocate a CV, so its report is an escrow source like every report GATE-15 grades.
assert_rejects "an executor report (reports/U4.md) IS an escrow source — expectation reversed (ADV-R15a-02; was a prodsim/F-115 control)" "$FC" \
  "reports/U4.md records CV-260817-id-r1-U4-07 but" gate-7 --run 260817-id-r1
printf 'The verifier may allocate CV-260817-id-r1-U4-07 later.\n' > "$FC/runs/260817-id-r1/reports/U4.md"
assert_accepts "…and the same id only mentioned there owes nothing (ADV-R15a-02 control)" "$FC" gate-7 --run 260817-id-r1
# the same boundary class at GATE-15 (hand-back id families) and GATE-9
# (amendment records) — fixed in formats.json ids.*, asserted here.
mkdir -p "$FC/runs/260818-hb-r1/reports"
printf '# RUN-REPORT\n' > "$FC/runs/260818-hb-r1/RUN-REPORT.md"
cat > "$FC/runs/260818-hb-r1/reports/AM-100-verify.md" << 'R'
# AM-100 delta verify

## hand-back
- verdict: PASS-with-carry-forwards
- ids: VF-AM100-01, CV-260818-hb-r1-U4-100
- pointers: reports/AM-100-verify.md#findings
- parked: none

## findings
- VF-AM100-01 — the amended row lost its proof
- CV-260818-hb-r1-U4-100 — cannot validate the hundredth limit
R
assert_accepts "GATE-15 admits three-digit ids on a hand-back ids: line (prodsim/F-115)" "$FC" \
  gate-15 --paths runs/260818-hb-r1/reports/AM-100-verify.md
replace_in_file "$FC/runs/260818-hb-r1/reports/AM-100-verify.md" "- ids: VF-AM100-01, CV-260818-hb-r1-U4-100" "- ids: VF-AM100-1, CV-260818-hb-r1-U4-100"
assert_rejects "GATE-15 still refuses a ONE-digit tail — two digits stay the minimum (prodsim/F-115 control)" "$FC" \
  "match no id family: VF-AM100-1" gate-15 --paths runs/260818-hb-r1/reports/AM-100-verify.md
mkdir -p "$FC/docs/spec"
printf '# SPEC am\nstatus: SIGNED\nsigned: G1 2026-09-20 ev:jira{WOW-5}\n\nbody v1\n\nAM-99 — 2026-09-21 — PO — the ninety-ninth\n' > "$FC/docs/spec/SPEC-am-v1.md"
( cd "$FC" && git add -A && git commit -qm "sign am spec [WOW:publish]" --no-verify )
printf '\nmore silent words\n' >> "$FC/docs/spec/SPEC-am-v1.md"
( cd "$FC" && git add -A && git commit -qm "drift [WOW:publish]" --no-verify )
assert_rejects "GATE-9: a post-signature change with no new amendment is refused (prodsim/F-115 control)" "$FC" \
  "did not grow" gate-9 --paths docs/spec/SPEC-am-v1.md
printf '\nAM-100 — 2026-11-29 — PO — the hundredth amendment\n' >> "$FC/docs/spec/SPEC-am-v1.md"
assert_accepts "GATE-9 counts the record line AM-100 (prodsim/F-115)" "$FC" gate-9 --paths docs/spec/SPEC-am-v1.md

# ---- prodsim/F-118: other runs' ids and own-run ids named only in a sentence
# were demanded of this run.
FD="$(setup_fixture_repo)"
mkdir -p "$FD/runs/261123-audit-r1/reports" "$FD/docs"
printf '%s\n' "$HDRB" > "$FD/docs/GAPS.md"
cat > "$FD/runs/261123-audit-r1/reports/U3-verify.md" << 'R'
Grade: PASS

Checked the archived record CV-261006-demo-r3-U4-50 against its discharge line.
None. No VF-AM05-07 or CV-261123-audit-r1-AM05-02 is allocated (also `CV-261123-audit-r1-AM05-02`).
CV-261123-audit-r1-U9-07 total 0
R
assert_accepts "a foreign run's id, a 'not allocated' sentence and a census line owe no registry row (prodsim/F-118)" "$FD" gate-7 --run 261123-audit-r1
assert_output "own-run ids that are only mentioned are listed once (prodsim/F-118)" "$FD" \
  "2 own-run CV id(s) mentioned, never recorded" gate-7 --run 261123-audit-r1
assert_output "foreign ids are counted as mentions (prodsim/F-118)" "$FD" \
  "1 CV id(s) of OTHER runs quoted" gate-7 --run 261123-audit-r1
printf '\nCV-261123-audit-r1-AM05-02: a real limit after all\n  reason: x\n' >> "$FD/runs/261123-audit-r1/reports/U3-verify.md"
assert_rejects "the same id RECORDED as a block is demanded (prodsim/F-118 control)" "$FD" \
  "U3-verify.md records CV-261123-audit-r1-AM05-02 but" gate-7 --run 261123-audit-r1
printf '| CV-261123-audit-r1-AM05-02 | env_unverified | PO | advisory | later | replayed | ev:commit{abc1234} |\n' >> "$FD/docs/GAPS.md"
assert_accepts "…and its row escrows it (prodsim/F-118 control)" "$FD" gate-7 --run 261123-audit-r1
printf '\n## hand-back\n- ids: CV-261123-audit-r1-U9-07\n' >> "$FD/runs/261123-audit-r1/reports/U3-verify.md"
assert_rejects "an id on a hand-back ids: line is a record, not a mention (prodsim/F-118 control)" "$FD" \
  "records CV-261123-audit-r1-U9-07 but" gate-7 --run 261123-audit-r1
replace_in_file "$FD/runs/261123-audit-r1/reports/U3-verify.md" "- ids: CV-261123-audit-r1-U9-07" "| carried | CV-261123-audit-r1-U9-07 | next run |"
assert_rejects "an id in a table row is a record, not a mention (prodsim/F-118 control)" "$FD" \
  "records CV-261123-audit-r1-U9-07 but" gate-7 --run 261123-audit-r1
replace_in_file "$FD/runs/261123-audit-r1/reports/U3-verify.md" "| carried | CV-261123-audit-r1-U9-07 | next run |" "| carried | CV-261006-demo-r3-U9-07 | another run |"
assert_accepts "a FOREIGN id in a table row is still not this run's debt (prodsim/F-118)" "$FD" gate-7 --run 261123-audit-r1

# ---- prodsim/F-116: a bulleted / decorated first cell hid the deferral.
FE="$(setup_fixture_repo)"
mkdir -p "$FE/runs/260816-x-r1" "$FE/docs"
printf '%s\n' "$HDRB" > "$FE/docs/GAPS.md"
printf '# RUN-REPORT\n\n- 260816-x-r1.T18 | DEFERRED | see successor\n' > "$FE/runs/260816-x-r1/RUN-REPORT.md"
assert_rejects "a bulleted '- <task> | DEFERRED | …' line is demanded under the task id (prodsim/F-116)" "$FE" \
  "defers 260816-x-r1.T18 and no OPEN row" gate-7 --run 260816-x-r1
printf '# RUN-REPORT\n\n| **260816-x-r1.T19** | DEFERRED | x |\n| 1. 260816-x-r1.T20 | DEFERRED | x |\n' > "$FE/runs/260816-x-r1/RUN-REPORT.md"
assert_rejects "a bold first cell is read as its id (prodsim/F-116)" "$FE" "defers 260816-x-r1.T19 and" gate-7 --run 260816-x-r1
assert_rejects "a numbered first cell is read as its id (prodsim/F-116)" "$FE" "defers 260816-x-r1.T20 and" gate-7 --run 260816-x-r1
printf '| OBL-T-60 | impl_gap | run | advisory | r2 | 260816-x-r1.T19 and 260816-x-r1.T20 done in r2 | ev:commit{abc1234} |\n' >> "$FE/docs/GAPS.md"
assert_accepts "an OPEN row referencing the decorated tasks escrows them (prodsim/F-116 control)" "$FE" gate-7 --run 260816-x-r1
printf '# RUN-REPORT\n\n32:| REQ-PROBE | DEFERRED | later |\n' > "$FE/runs/260816-x-r1/RUN-REPORT.md"
assert_accepts "a grep-prefixed row is still skipped by shape (F-87b control, prodsim/F-116)" "$FE" gate-7 --run 260816-x-r1

# ---- engine/F-120 (DESIGN): CV-<run>-ORCH-<nn>, the ORCH's allocator segment.
printf '# RUN-REPORT\n\n## new-gaps\nCV-260816-x-r1-ORCH-01: U3 was cascade-blocked; its replay validation was given up\n  reason: cascade\n' > "$FE/runs/260816-x-r1/RUN-REPORT.md"
assert_rejects "an ORCH-segment CV is an id the escrow sees (engine/F-120)" "$FE" \
  "records CV-260816-x-r1-ORCH-01 but" gate-7 --run 260816-x-r1
printf 'Carried: CV-01 stays open.\n' >> "$FE/runs/260816-x-r1/RUN-REPORT.md"
printf '| CV-260816-x-r1-ORCH-01 | env_unverified | ORCH | advisory | r2 | replay | ev:commit{abc1234} |\n' >> "$FE/docs/GAPS.md"
assert_accepts "its row escrows it, and the shorthand CV-01 resolves to the ORCH-segment row (engine/F-120)" "$FE" gate-7 --run 260816-x-r1
printf '# RUN-REPORT\n\nCarried: CV-01 stays open.\n' > "$FE/runs/260816-x-r1/RUN-REPORT.md"
printf '%s\n| CV-260816-x-r1-BOGUS-01 | env_unverified | ORCH | advisory | r2 | replay | ev:commit{abc1234} |\n' "$HDRB" > "$FE/docs/GAPS.md"
assert_rejects "a row in an unknown segment does not satisfy the shorthand (engine/F-120 control)" "$FE" \
  "uses shorthand CV-01 but" gate-7 --run 260816-x-r1

# ---- prodsim/F-120 (gate-7 arm), advisor/F-208, prodsim/F-123: advisory
# lines at --p5 — reported, never blocking. $FIXP holds an archived named run
# whose registry cites runs/260921-pub-r1/RUN-REPORT.md:2 (un-repointed).
assert_output "a registry citation resolving only through the archive rewrite is reported at --p5 (prodsim/F-120)" "$FIXP" \
  "docs/GAPS.md holds 1 citation(s) that resolve only at their archive/resolved rewrite" gate-7 --p5 --run 260921-pub-r1
replace_in_file "$FIXP/docs/GAPS.md" "ev:file{runs/260921-pub-r1/RUN-REPORT.md:2}" "ev:file{runs/archive/260921-pub-r1/RUN-REPORT.md:2}"
b4_silent "after the re-point the advisory is gone (prodsim/F-120 control)" "$FIXP" \
  "resolve only at their archive" gate-7 --p5 --run 260921-pub-r1
printf '\n| task | status | note |\n|---|---|---|\n| 260921-pub-r1.T40 | OPEN | MANUAL owner=PO: rotate the key |\n' >> "$FIXP/runs/archive/260921-pub-r1/RUN-REPORT.md"
assert_output "an OPEN task row with no registry row is reported at --p5 (advisor/F-208)" "$FIXP" \
  "leaves 1 task row(s) OPEN with no registry row referencing them: 260921-pub-r1.T40" gate-7 --p5 --run 260921-pub-r1
assert_accepts "…and it does not block the publish — advisory form (advisor/F-208)" "$FIXP" gate-7 --p5 --run 260921-pub-r1
printf '| OBL-T-91 | manual_owed | PO | advisory | PO | 260921-pub-r1.T40 key rotation owed | ev:jira{WOW-9} |\n' >> "$FIXP/docs/GAPS.md"
b4_silent "an OPEN row referencing the task silences it (advisor/F-208 control)" "$FIXP" \
  "task row(s) OPEN with no registry row" gate-7 --p5 --run 260921-pub-r1
printf '# HANDOFF\n\n## active-constraints\n- [ ] keep the flag off until G4\n' > "$FIXP/runs/archive/260921-pub-r1/HANDOFF.md"
b4_silent "an open checkbox naming no tracker key is not a prose-queued op (prodsim/F-123 control)" "$FIXP" \
  "name a tracker key outside jira-queue.md" gate-7 --p5 --run 260921-pub-r1
printf -- '- [ ] transition ABC-1 to Done (queued, MCP down)\n- [ ] re-check AT-2 after the merge\n' >> "$FIXP/runs/archive/260921-pub-r1/HANDOFF.md"
assert_output "a tracker op queued as a HANDOFF checkbox is reported at --p5 (prodsim/F-123)" "$FIXP" \
  "1 open checkbox item(s) name a tracker key outside jira-queue.md" gate-7 --p5 --run 260921-pub-r1
assert_accepts "…and it does not block the publish — advisory form (prodsim/F-123)" "$FIXP" gate-7 --p5 --run 260921-pub-r1
replace_in_file "$FIXP/runs/archive/260921-pub-r1/HANDOFF.md" "- [ ] transition ABC-1" "- [x] transition ABC-1"
b4_silent "ticked, it is silent (prodsim/F-123 control)" "$FIXP" \
  "name a tracker key outside jira-queue.md" gate-7 --p5 --run 260921-pub-r1

# ==== R15b remediation (REVIEW-v077-adversarial-ADV-R15a) ====================
FR="$(setup_fixture_repo)"
RR=261120-pay-r1
mkdir -p "$FR/runs/$RR/reports" "$FR/runs/$RR/orch" "$FR/docs"
CVROW='| CV-261120-pay-r1-U1-01 | env_unverified | PO | advisory | r2 | replay | ev:commit{abc1234} |'
printf '%s\n%s\n' "$HDRB" "$CVROW" > "$FR/docs/GAPS.md"
printf '# RUN-REPORT\n' > "$FR/runs/$RR/RUN-REPORT.md"
r15_verify() {
  printf 'Grade: PASS-with-carry-forwards\n\nCV-261120-pay-r1-U1-01: prod not reachable\n  successor: r2\n  discharge: replay\n' > "$FR/runs/$RR/reports/U1-verify.md"
}
r15_verify
assert_accepts "the realistic run is green: one CV record, one OPEN row (R15b baseline control)" "$FR" gate-7 --run $RR

# ---- ADV-R15a-01: a record written as a BLOCK under another run's id was a 'mention'
printf '\nCV-261120-pay-r2-U1-02: a real limit, run id mistyped\n  successor: r2\n  discharge: replay\n' >> "$FR/runs/$RR/reports/U1-verify.md"
assert_rejects "a FORMATS §5 block under ANOTHER run's id in this run's report is refused, not exempted (ADV-R15a-01)" "$FR" \
  "U1-verify.md records CV-261120-pay-r2-U1-02 as a FORMATS §5 block under another run's id" gate-7 --run $RR
r15_verify
printf '\nChecked the archived record CV-261120-pay-r2-U1-02 against its discharge line.\n- CV-261120-pay-r2-U1-03: quoted on one line, no fields\n\n```\nCV-261120-pay-r2-U1-04: the archived block, quoted in a fence\n  successor: r3\n```\n' >> "$FR/runs/$RR/reports/U1-verify.md"
assert_accepts "a foreign id in a sentence, on a one-line bullet, or as a FENCED block stays a mention (ADV-R15a-01 control, prodsim/F-118)" "$FR" gate-7 --run $RR
assert_output "…and the mentions are still counted (ADV-R15a-01 control)" "$FR" \
  "3 CV id(s) of OTHER runs quoted" gate-7 --run $RR
r15_verify
printf '\n## hand-back\n- ids: CV-261120-pay-r1-U1-01, CV-261120-pay-r10-U1-05\n' >> "$FR/runs/$RR/reports/U1-verify.md"
assert_rejects "a hand-back ids: line naming another run's id claims an allocation here and is refused — r1 is not r10 (ADV-R15a-01)" "$FR" \
  "U1-verify.md records CV-261120-pay-r10-U1-05 on its hand-back \`ids:\` line under another run's id" gate-7 --run $RR
r15_verify

# ---- ADV-R15a-02: a CV born outside RUN-REPORT / *verify*.md reached no escrow
printf '# review\n\n## hand-back\n- verdict: PASS-with-carry-forwards (CV-261120-pay-r1-ORCH-01)\n- ids: none\n- pointers: orch/review-1.md\n- parked: none\n\n## carry-forwards\nCV-261120-pay-r1-ORCH-01: the reconciliation could not be validated against Jira (MCP down)\n  successor: next gate\n  discharge: re-run the diff\n' > "$FR/runs/$RR/orch/review-1.md"
assert_rejects "a CV recorded in an orch/ delegate report is read by the escrow (ADV-R15a-02)" "$FR" \
  "orch/review-1.md records CV-261120-pay-r1-ORCH-01 but" gate-7 --run $RR
printf '| CV-261120-pay-r1-ORCH-01 | env_unverified | ORCH | advisory | next gate | re-run the diff | ev:commit{abc1234} |\n' >> "$FR/docs/GAPS.md"
assert_accepts "…and its registry row escrows it (ADV-R15a-02 control)" "$FR" gate-7 --run $RR
rm -f "$FR/runs/$RR/orch/review-1.md"
printf '# delta check\n\nCV-261120-pay-r1-U1-02: the delta could not be replayed\n  successor: r2\n' > "$FR/runs/$RR/reports/U1-delta-check.md"
assert_rejects "a CV recorded in reports/U<n>-<word>.md (GATE-15's 'other' role) is read by the escrow (ADV-R15a-02)" "$FR" \
  "reports/U1-delta-check.md records CV-261120-pay-r1-U1-02 but" gate-7 --run $RR
rm -f "$FR/runs/$RR/reports/U1-delta-check.md"
printf '# U1\n\nCV-261120-pay-r1-U1-03: the executor could not reach staging\n  successor: r2\n' > "$FR/runs/$RR/reports/U1.md"
assert_rejects "a CV recorded in the executor's own report is read by the escrow (ADV-R15a-02 class)" "$FR" \
  "reports/U1.md records CV-261120-pay-r1-U1-03 but" gate-7 --run $RR
printf '# U1\n\nNo CV-261120-pay-r1-U1-03 was allocated; the verifier owns CV-261120-pay-r1-U1-01.\n' > "$FR/runs/$RR/reports/U1.md"
assert_accepts "ids only MENTIONED in the newly read files still owe nothing (ADV-R15a-02 control)" "$FR" gate-7 --run $RR
printf '# ORCH notes\n\nCV-261120-pay-r1-ORCH-09: a draft the ORCH never allocated\n  successor: none\n' > "$FR/runs/$RR/orch/notes.md"
assert_accepts "an ORCH record without a hand-back is not a report GATE-15 grades and is not read (ADV-R15a-02 scope control)" "$FR" gate-7 --run $RR
rm -f "$FR/runs/$RR/orch/notes.md" "$FR/runs/$RR/reports/U1.md"

# ---- ADV-R15a-04: 'struck AND evidenced' — the CV arm took any struck row; one
# citation pasted twice counted as creation + discharge
printf '%s\n| ~~CV-261120-pay-r1-U1-01~~ | env_unverified | PO | advisory | r2 | replay | ev:commit{abc1234} |\n' "$HDRB" > "$FR/docs/GAPS.md"
assert_rejects "a CV whose only registry row is STRUCK with no discharge evidence is demanded (ADV-R15a-04)" "$FR" \
  "records CV-261120-pay-r1-U1-01 and its only row in docs/GAPS.md is STRUCK without evidence" gate-7 --run $RR
printf '%s\n| ~~CV-261120-pay-r1-U1-01~~ | env_unverified | PO | advisory | r2 | replay | ev:commit{abc1234} ev:commit{abc1234} |\n' "$HDRB" > "$FR/docs/GAPS.md"
assert_rejects "one citation pasted twice is ONE citation, not creation + discharge (ADV-R15a-04)" "$FR" \
  "STRUCK without evidence" gate-7 --run $RR
printf '%s\n| ~~CV-261120-pay-r1-U1-01~~ | env_unverified | PO | advisory | r2 | replay | ev:commit{abc1234} ev:commit{ abc1234 } |\n' "$HDRB" > "$FR/docs/GAPS.md"
assert_rejects "one citation re-spaced inside its braces is still ONE citation (ADV-R16-09)" "$FR" \
  "STRUCK without evidence" gate-7 --run $RR
printf '%s\n| ~~CV-261120-pay-r1-U1-01~~ | env_unverified | PO | advisory | r2 | replay | ev:commit{abc1234} ev:nonsense{} |\n' "$HDRB" > "$FR/docs/GAPS.md"
assert_rejects "a second 'citation' of no registered type is not discharge evidence (ADV-R15a-04)" "$FR" \
  "STRUCK without evidence" gate-7 --run $RR
printf '%s\n| ~~CV-261120-pay-r1-U1-01~~ | env_unverified | PO | advisory | r2 | replay | ev:commit{abc1234} ev:commit{def5678} |\n' "$HDRB" > "$FR/docs/GAPS.md"
assert_accepts "a struck CV row with two DISTINCT citations satisfies the escrow (ADV-R15a-04 control)" "$FR" gate-7 --run $RR
printf '\nCarried: CV-01 stays open.\n' >> "$FR/runs/$RR/RUN-REPORT.md"
printf '%s\n| ~~CV-261120-pay-r1-U1-01~~ | env_unverified | PO | advisory | r2 | replay | ev:commit{abc1234} |\n' "$HDRB" > "$FR/docs/GAPS.md"
assert_rejects "the shorthand arm does not take an unevidenced struck row either (ADV-R15a-04 class)" "$FR" \
  "uses shorthand CV-01 but" gate-7 --run $RR
printf '# RUN-REPORT\n' > "$FR/runs/$RR/RUN-REPORT.md"

# ---- ADV-R15a-05: registry rows were bound to their subject by raw substring
printf '%s\n%s\n| OBL-PAY-02 | audit_owed | PO | advisory | audit run | AT-2 hit on 261120-pay-r10 audit owed | ev:commit{abc1234} |\n' "$HDRB" "$CVROW" > "$FR/docs/GAPS.md"
printf '# RUN-REPORT\n\n## audit triggers\n| AT-2 | 6 | ev:cmd{git log --oneline base..int --grep=repairs => 6 @2026-11-30T10:00:00Z} |\n' > "$FR/runs/$RR/RUN-REPORT.md"
assert_rejects "an AT hit on -r1 is not recorded by a row about -r10 (ADV-R15a-05)" "$FR" \
  "naming BOTH AT-2 and the run 261120-pay-r1" gate-7 --run $RR
replace_in_file "$FR/docs/GAPS.md" "AT-2 hit on 261120-pay-r10 audit owed" "AT-2 hit on 261120-pay-r1, audit owed (runs/261120-pay-r1/RUN-REPORT.md)"
assert_accepts "the row naming this run whole — bare or inside a path — records the hit (ADV-R15a-05 control)" "$FR" gate-7 --run $RR
printf '# RUN-REPORT\n\n| task | status | note |\n|---|---|---|\n| 261120-pay-r1.T02 | DEFERRED | later |\n' > "$FR/runs/$RR/RUN-REPORT.md"
printf '%s\n%s\n| ~~OBL-PAY-03~~ | impl_gap | run | advisory | r2 | 261120-pay-r1.T02b done in r2 | ev:commit{abc1234} ev:commit{def5678} |\n' "$HDRB" "$CVROW" > "$FR/docs/GAPS.md"
assert_rejects "a deferral of .T02 is not discharged by a row about the sibling task .T02b (ADV-R15a-05)" "$FR" \
  "defers 261120-pay-r1.T02 and no OPEN row" gate-7 --run $RR
replace_in_file "$FR/docs/GAPS.md" "261120-pay-r1.T02b done" "261120-pay-r1.T02, done"
assert_accepts "the row naming the task id whole discharges it (ADV-R15a-05 control)" "$FR" gate-7 --run $RR
rm -rf "$FR"
finish
