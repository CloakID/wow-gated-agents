#!/usr/bin/env bash
# GATE-15 negative test (v0.7.5, PO trait "the ORCH is a router, not a reader"):
# an agent report must open with a bounded `## hand-back` (verdict · ids ·
# pointers · parked, ≤ max_lines / max_chars, no paste) that the ORCH reads
# INSTEAD of the body, and the hand-back must be FAITHFUL to the rows beneath
# it (R13b: ADV-R13-01..04, DEV-R13-01/03/04/08). A report without one, over
# the bound, missing a field, carrying a paste, naming ids the body lacks,
# omitting ids the body defines, or saying PASS over a FAIL row is refused; a
# conforming one passes; an archived run adds nothing outside --p5 and is
# graded from the archive at --p5; a missing run is never a pass.
source "$(dirname "$0")/lib.sh"
FIX="$(setup_fixture_repo)"
echo "GATE-15"

RUN=261007-hb-r1
mkdir -p "$FIX/runs/$RUN/reports"
printf '# RUN-REPORT\n' > "$FIX/runs/$RUN/RUN-REPORT.md"
cat > "$FIX/runs/$RUN/reports/U1.md" <<'R'
# U1 — executor report

## hand-back
- verdict: all 3 tasks COMPLETED
- ids: DEV-U1-01, PARK-U1-01
- pointers: reports/U1.md#t01, evidence/U1/t01.log
- parked: PARK-U1-01 (cross-unit: U2's contract)

| id | Status | ev |
|---|---|---|
| 261007-hb-r1.T01 | COMPLETED | ev:cmd{pytest -q => 0 @2026-10-07T10:00:00Z} |

## deviations
- DEV-U1-01 — renamed the helper; no interface change
## parks
- PARK-U1-01 — U2's contract names a field the fixture lacks
R
assert_accepts "a report opening with a bounded hand-back passes; a table after a blank line is body (control, DEV-R13-01)" "$FIX" gate-15 --run $RUN
assert_output "the subject is stated" "$FIX" "subject: 1 agent report(s)" gate-15 --run $RUN

cat > "$FIX/runs/$RUN/reports/U2-verify.md" <<'R'
# U2 verify

## Findings
- VF-U2-01 — something
R
assert_rejects "a report with NO hand-back section is refused" "$FIX" \
  "U2-verify.md has no \`## hand-back\` section" gate-15 --run $RUN

printf '# U2 verify\n\n## Hand-Back (U2)\n- verdict: FAIL\n- ids: VF-U2-01\n- pointers: x\n- parked: none\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "a near-miss heading is named with its line (DEV-R13-08)" "$FIX" \
  "line 3 \`## Hand-Back (U2)\` resembles one" gate-15 --run $RUN
printf '# U2 verify\n\n## Hand-back\n- verdict: FAIL\n- ids: VF-U2-01\n- pointers: x\n- parked: none\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_accepts "the heading is case-insensitive (DEV-R13-08)" "$FIX" gate-15 --run $RUN

printf '# U2 verify\n\n## hand-back\n- verdict: FAIL (VF-U2-01)\n- ids: VF-U2-01\n- pointers: reports/U2-verify.md#findings\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "a hand-back missing a required field is refused, naming it" "$FIX" \
  "has no \`parked:\` line" gate-15 --run $RUN

{ printf '# U2 verify\n\n## hand-back\n- verdict: FAIL\n- ids: VF-U2-01\n- pointers: x\n- parked: none\n'; for i in $(seq 1 20); do printf -- '- detail line %s\n' "$i"; done; printf '\n## Findings\n- VF-U2-01 — x\n'; } > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "a hand-back over the line bound is refused" "$FIX" \
  "non-blank line(s), over the 20-line bound" gate-15 --run $RUN

python3 - "$FIX/runs/$RUN/reports/U2-verify.md" <<'PY'
import sys
p = sys.argv[1]
long = "x" * 600
open(p, "w").write("# U2 verify\n\n## hand-back\n- verdict: FAIL %s\n- ids: VF-U2-01 %s\n- pointers: %s\n- parked: none %s\n\n## Findings\n- VF-U2-01 — x\n" % (long, long, long, long))
PY
assert_rejects "a hand-back over the byte bound is refused — long lines are a body (ADV-R13-02)" "$FIX" \
  "bytes, over the 2000-byte bound" gate-15 --run $RUN

printf '# U2 verify\n\n## hand-back\n- verdict: FAIL\n- ids: VF-U2-01\n- pointers: x\n- parked: none\n```\n$ pytest\n1 failed\n```\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "a paste (fence) inside the hand-back is refused" "$FIX" \
  "hand-back carries a fenced block" gate-15 --run $RUN

printf '# U2 verify\n\n## hand-back\n- verdict: FAIL\n- ids: VF-U2-01\n- pointers: x\n- parked: none\n\n    $ pytest\n    1 failed\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_accepts "an indented paste after a blank line is BODY — the blank ends the section (ADV-R13-03 under the DEV-R13-01 end rule)" "$FIX" gate-15 --run $RUN

printf '# U2 verify\n\nSome preamble the ORCH would have to read.\nMore preamble.\n\n## hand-back\n- verdict: FAIL\n- ids: VF-U2-01\n- pointers: x\n- parked: none\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "a hand-back not at the top is refused" "$FIX" \
  "is not at the top" gate-15 --run $RUN
printf -- '---\nunit: U2\nmode: re-derive\n---\n# U2 verify\n\n\n## hand-back\n- verdict: FAIL\n- ids: VF-U2-01\n- pointers: x\n- parked: none\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_accepts "front matter and blank lines above the heading do not count (ADV-R13-12)" "$FIX" gate-15 --run $RUN

printf '# U2 verify\n\n<!--\n## hand-back\n- verdict: FAIL\n- ids: VF-U2-01\n- pointers: x\n- parked: none\n-->\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "a hand-back inside an HTML comment renders as nothing and is no hand-back (ADV-R13-13)" "$FIX" \
  "has no \`## hand-back\` section" gate-15 --run $RUN

cat > "$FIX/runs/$RUN/reports/U2-verify.md" <<'R'
# U2 verify

## hand-back
**verdict**: FAIL (VF-U2-01)
**ids**: VF-U2-01
**pointers**: reports/U2-verify.md#findings
**parked**: none

## Grades
| unit | Grade | ref |
|---|---|---|
| U2 | FAIL | VF-U2-01 |

## Findings
- VF-U2-01 — x
R
assert_accepts "bold field names and no list markers are fine (control)" "$FIX" gate-15 --run $RUN
assert_accepts "--paths names the files directly (the agent's self-check)" "$FIX" \
  gate-15 --paths runs/$RUN/reports/U2-verify.md

# ---- R13b: fields are read, not only present (ADV-R13-04)
printf '# U2 verify\n\n## hand-back\n- verdict:\n- ids: VF-U2-01\n- pointers: x\n- parked: none\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "an empty field value is refused — write none (ADV-R13-04)" "$FIX" \
  "\`verdict:\` is empty" gate-15 --run $RUN
printf '# U2 verify\n\n## hand-back\n- verdict: FAIL\n- ids: see below\n- pointers: x\n- parked: none\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "ids: with prose and no id is refused (ADV-R13-04)" "$FIX" \
  "\`ids:\` names no deviation/park/verifier_finding/cannot_validate/plan_defect id" gate-15 --run $RUN
printf '# U2 verify\n\n## hand-back\n- verdict: FAIL\n- ids: VF-U2-01, CV-26\n- pointers: x\n- parked: none\n\n## Findings\n- VF-U2-01 — x (CV-26)\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "an id-shaped token matching no family (a shorthand) is refused (ADV-R13-04)" "$FIX" \
  "id-shaped token(s) that match no id family: CV-26" gate-15 --run $RUN
printf '# U1\n\n## hand-back\n- verdict: all COMPLETED\n- ids: none\n- pointers: x\n- parked: blocked on the PO\n\n## T01\n| id | Status | ev |\n|---|---|---|\n| 261007-hb-r1.T01 | COMPLETED | ev:cmd{true => 0 @2026-10-07} |\n' > "$FIX/runs/$RUN/reports/U1.md"
assert_rejects "parked: with prose and no PARK id is refused (ADV-R13-04)" "$FIX" \
  "\`parked:\` names no park id" gate-15 --paths runs/$RUN/reports/U1.md

# ---- R13b: fidelity to the rows beneath (ADV-R13-01, DEV-R13-03)
cat > "$FIX/runs/$RUN/reports/U2-verify.md" <<'R'
# U2 verify

## hand-back
- verdict: PASS
- ids: none
- pointers: reports/U2-verify.md#grades
- parked: none

## Grades
| unit | Grade | ref |
|---|---|---|
| U2 | FAIL | VF-U2-01 |

## Findings
- VF-U2-01 — the check passes on an empty input
- VF-U2-02 — the capture is not byte-equal
R
assert_rejects "PASS over a FAIL grade row is refused (ADV-R13-01)" "$FIX" \
  "body carries a FAIL row and the hand-back \`verdict:\` (PASS) does not say FAIL" gate-15 --run $RUN
assert_rejects "ids the body defines and the hand-back omits are named (ADV-R13-01)" "$FIX" \
  "body defines VF-U2-02 and the hand-back \`ids:\` does not name it" gate-15 --run $RUN
printf '# U2 verify\n\n## hand-back\n- verdict: FAIL\n- ids: VF-U2-01, VF-U2-09\n- pointers: x\n- parked: none\n\n## Grades\n| unit | Grade | ref |\n|---|---|---|\n| U2 | FAIL | VF-U2-01 |\n\n## Findings\n- VF-U2-01 — x\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
assert_rejects "an id the hand-back names and the body never carries is refused (ADV-R13-01)" "$FIX" \
  "\`ids:\` names VF-U2-09 and the body never carries it" gate-15 --run $RUN
printf '# U1\n\n## hand-back\n- verdict: all COMPLETED\n- ids: none\n- pointers: x\n- parked: none\n\n## T01\n| id | Status | ev |\n|---|---|---|\n| 261007-hb-r1.T01 | COMPLETED | ev:cmd{true => 0 @2026-10-07} |\n| 261007-hb-r1.T02 | BLOCKED | PARK-U1-01 |\n' > "$FIX/runs/$RUN/reports/U1.md"
assert_rejects "all COMPLETED over a BLOCKED status row is refused (DEV-R13-03)" "$FIX" \
  "body carries a BLOCKED row and the hand-back \`verdict:\` (all COMPLETED) does not say BLOCKED" gate-15 --paths runs/$RUN/reports/U1.md
printf '# U1\n\n## hand-back\n- verdict: all COMPLETED\n- ids: none\n- pointers: x\n- parked: none\n| id | Status | ev |\n|---|---|---|\n| 261007-hb-r1.T02 | FAILED | ev:cmd{false => 1 @2026-10-07} |\n' > "$FIX/runs/$RUN/reports/U1.md"
assert_rejects "a status table left INSIDE the section (no blank line) is still rows: FAILED unnamed in verdict is refused" "$FIX" \
  "body carries a FAILED row and the hand-back \`verdict:\` (all COMPLETED) does not say FAILED" gate-15 --paths runs/$RUN/reports/U1.md
printf '# U2 verify\n\n## hand-back\n- verdict: PASS-with-carry-forwards\n- ids: CV-261007-hb-r1-U2-01\n- pointers: x\n- parked: none\n\n## Grades\n| unit | Grade | ref |\n|---|---|---|\n| U2 | PASS-with-carry-forwards | CV-261007-hb-r1-U2-01 |\n\n## cv\n- CV-261007-hb-r1-U2-01 — live leg unavailable\n' > "$FIX/runs/$RUN/reports/U2-verify.md"
printf '# U1\n\n## hand-back\n- verdict: all COMPLETED\n- ids: none\n- pointers: x\n- parked: none\n\n## T01\n| id | Status | ev |\n|---|---|---|\n| 261007-hb-r1.T01 | COMPLETED | ev:cmd{true => 0 @2026-10-07} |\n' > "$FIX/runs/$RUN/reports/U1.md"
assert_accepts "a faithful carry-forward hand-back passes (control)" "$FIX" gate-15 --run $RUN

# ---- delegate reports (FORMATS §14 home) are graded too (ADV-R13-07, DEV-R13-04)
mkdir -p "$FIX/runs/$RUN/orch"
printf '# triage 1\n\nfailures grouped by gate\n' > "$FIX/runs/$RUN/orch/triage-1.md"
assert_rejects "a delegate report under orch/<role>-<n>.md without a hand-back is refused" "$FIX" \
  "orch/triage-1.md has no \`## hand-back\`" gate-15 --run $RUN
printf '# cascade record\n\nU3 blocked on U1\n' > "$FIX/runs/$RUN/orch/cascade-2.md"
printf '# triage 1\n\n## hand-back\n- verdict: 3 failures, 2 gates\n- ids: none\n- pointers: orch/triage-1.md#by-gate\n- parked: none\n\n## by gate\n- gate-3: U1.md:12 — cite the capture\n' > "$FIX/runs/$RUN/orch/triage-1.md"
assert_accepts "an ORCH record under orch/ that is not a delegate role needs no hand-back (control)" "$FIX" gate-15 --run $RUN
assert_output "the subject counts delegate reports" "$FIX" "subject: 3 agent report(s)" gate-15 --run $RUN

# ---- DEV-R13-02 (R13b): `sweep --summary` withholds the failure list from the ORCH
printf '# other\nno hand-back here\n' > "$FIX/runs/$RUN/orch/triage-2.md"
SUM_OUT="$( cd "$FIX" && scripts/wow/gates.sh sweep --summary --run $RUN 2>&1 )"; SUM_RC=$?
LOGP="$( printf '%s\n' "$SUM_OUT" | sed -n 's/^full output: \([^ ]*\).*/\1/p' )"
if [ "$SUM_RC" -ne 0 ] && printf '%s' "$SUM_OUT" | grep -q "^FAIL gate-15" \
   && ! printf '%s' "$SUM_OUT" | grep -q "has no \`## hand-back\`" \
   && [ -n "$LOGP" ] && grep -q "has no \`## hand-back\`" "$LOGP"; then
  echo "  ok   sweep --summary prints PASS/FAIL + subject lines only; the failure list goes to the named log (DEV-R13-02)"; PASS=$((PASS+1))
else
  echo "  FAIL sweep --summary leaked or lost the failure list (DEV-R13-02)"; printf '%s\n' "$SUM_OUT" | sed 's/^/       /'; FAIL=$((FAIL+1))
fi
printf '%s' "$SUM_OUT" | grep -q "subject: 4 agent report(s)" \
  && { echo "  ok   --summary keeps the subject counts (vacuity stays visible)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL --summary dropped the subject line"; FAIL=$((FAIL+1)); }
rm -f "$FIX/runs/$RUN/orch/triage-2.md"

# ---- scope
mkdir -p "$FIX/runs/archive/260901-old-r1/reports"
printf '# old\nno hand-back here\n' > "$FIX/runs/archive/260901-old-r1/reports/U1.md"
assert_accepts "an archived run adds nothing outside --p5 and says so (platform/F-65)" "$FIX" gate-15 --run 260901-old-r1
assert_rejects "at --p5 the archived run IS graded from the archive (DEV-R13-13)" "$FIX" \
  "archive/260901-old-r1/reports/U1.md has no" gate-15 --p5 --run 260901-old-r1
assert_rejects "a missing run is never a pass (ADV-R9-06)" "$FIX" "names no directory" gate-15 --run 269999-ghost-r1
assert_accepts "unscoped: every active run's reports" "$FIX" gate-15
mkdir -p "$FIX/runs/261007-other-r1/reports"
printf '# other\nno hand-back here\n' > "$FIX/runs/261007-other-r1/reports/U1.md"
assert_accepts "--run scopes to the named run: another active run's bad report is not its business" "$FIX" \
  gate-15 --run $RUN
assert_rejects "unscoped, the other run's report is refused and NAMED" "$FIX" \
  "261007-other-r1/reports/U1.md has no" gate-15
printf '# other\n## hand-back\n\n## body\nstuff\n' > "$FIX/runs/261007-other-r1/reports/U1.md"
assert_rejects "a hand-back heading with nothing under it is refused — all four fields named" "$FIX" \
  "has no \`verdict:\` line" gate-15 --paths runs/261007-other-r1/reports/U1.md
assert_rejects "… and the last field too" "$FIX" \
  "has no \`parked:\` line" gate-15 --paths runs/261007-other-r1/reports/U1.md

# ==== v0.7.7 ================================================================
# ---- engine/F-130 + engine/F-138 + advisor/F-212: "allocates" is decidable from the file
FA="$(setup_fixture_repo)"
RA=261015-x-r2
mkdir -p "$FA/runs/$RA/reports" "$FA/runs/$RA/orch"
printf '# RUN-REPORT\n' > "$FA/runs/$RA/RUN-REPORT.md"
HB='## hand-back\n- verdict: plan feasible\n- ids: none\n- pointers: body\n- parked: none\n'
printf "# preflight 2\n\n$HB\n## notes\n- DEV-U1-03 recorded the key as documented, not measured.\n- PARK-U5-01 is still open.\n- DEV-ORCH-02 was the branch-model deviation.\n### VF-U2-05 — re-read\n1. CV-261014-x-r1-U1-01 is the prior run's record\n" > "$FA/runs/$RA/orch/preflight-2.md"
assert_accepts "a delegate citing other units' ids at bullet/heading/numbered heads writes ids: none (engine/F-130, engine/F-138)" "$FA" \
  gate-15 --paths runs/$RA/orch/preflight-2.md
printf "# reconcile 1\n\n$HB\n## walk\n\n| id | class | note |\n|---|---|---|\n| CV-$RA-U3-01 | | walked |\n| DEV-ORCH-01 | | walked |\n| PARK-U1-01 | | walked |\n| VF-U2-05 | | walked |\n| DEF-plan-01 | | walked |\n| VF-ORCH-03 | | walked |\n" > "$FA/runs/$RA/orch/reconcile-1.md"
assert_accepts "a delegate's walk table with the id whole in the first cell is a table of REFERENCES: ids: none passes (advisor/F-212)" "$FA" \
  gate-15 --paths runs/$RA/orch/reconcile-1.md
printf "# classify 1\n\n$HB\n## findings\n- VF-ORCH-01 — a merge outside the named model\n" > "$FA/runs/$RA/orch/classify-1.md"
assert_rejects "a delegate that DOES allocate (its own ORCH segment, at a list head) must still name the id (control, engine/F-130)" "$FA" \
  "body defines VF-ORCH-01 and the hand-back \`ids:\` does not name it" gate-15 --paths runs/$RA/orch/classify-1.md
printf "# preflight 3\n\n$HB\n## defects\n- DEF-plan-02 — T07's Verify cannot fail\n" > "$FA/runs/$RA/orch/preflight-3.md"
assert_rejects "an id with NO segment (DEF-plan) cannot be decided from the path and stays a definition (control, engine/F-130)" "$FA" \
  "body defines DEF-plan-02" gate-15 --paths runs/$RA/orch/preflight-3.md
# integration seam (R15, b2 x b4): prodsim/F-115 widened id tails to {2,}; the allocator
# scope still read exactly two digits, so a THREE-digit id of ANOTHER unit at a line head
# lost its segment and came back as this report's definition (engine/F-130 again).
UHB='## hand-back\n- verdict: all COMPLETED\n- ids: none\n- pointers: body\n- parked: none\n'
printf "# U1\n\n$UHB\n## fix wave\n- DEV-U2-101 is U2's rename, consumed here\n- PARK-U3-100 (U3's park) does not block this unit\n" > "$FA/runs/$RA/reports/U1.md"
assert_accepts "an executor citing THREE-digit ids of other units writes ids: none (engine/F-130 x prodsim/F-115)" "$FA" \
  gate-15 --paths runs/$RA/reports/U1.md
printf "# U1\n\n$UHB\n## notes\n- DEV-U1-103 — renamed the helper\n" > "$FA/runs/$RA/reports/U1.md"
assert_rejects "… and its OWN three-digit deviation is still a definition (control, engine/F-130 x prodsim/F-115)" "$FA" \
  "body defines DEV-U1-103 and the hand-back \`ids:\` does not name it" gate-15 --paths runs/$RA/reports/U1.md
# unit reports: own segment + own role = definition; anything else = citation
printf "# U1\n\n## hand-back\n- verdict: all COMPLETED\n- ids: none\n- pointers: body\n- parked: none\n\n## notes\n- DEV-U1-03 — renamed the helper\n" > "$FA/runs/$RA/reports/U1.md"
assert_rejects "an executor's OWN deviation at a list head is still a definition (control, engine/F-130)" "$FA" \
  "body defines DEV-U1-03 and the hand-back \`ids:\` does not name it" gate-15 --paths runs/$RA/reports/U1.md
printf "# U1\n\n## hand-back\n- verdict: all COMPLETED\n- ids: none\n- pointers: body\n- parked: none\n\n## fix wave\n- VF-U1-09 repaired: the capture is byte-equal now\n- DEV-U2-01 is U2's rename, consumed here\n- PARK-U3-02 (U3's park) does not block this unit\n- CV-261014-x-r1-U1-01 — the prior run's carry-forward, same unit number\n" > "$FA/runs/$RA/reports/U1.md"
assert_accepts "an executor citing its verifier's VF, another unit's DEV/PARK and a prior run's CV writes ids: none (engine/F-138)" "$FA" \
  gate-15 --paths runs/$RA/reports/U1.md
printf "# U2 verify\n\n## hand-back\n- verdict: PASS\n- ids: none\n- pointers: body\n- parked: none\n\n## deviations graded\n- DEV-U2-01 — in contract\n- PARK-U2-01 — correctly parked\n- VF-U1-04 — U1's finding, not re-opened here\n- DEV-ORCH-02 — the ORCH's, out of this report's scope\n\n| id | note |\n|---|---|\n| VF-U2-01 | the check is vacuous |\n" > "$FA/runs/$RA/reports/U2-verify.md"
assert_rejects "a verifier's OWN finding heading a table row is still a definition in reports/ (control, advisor/F-212)" "$FA" \
  "body defines VF-U2-01 and the hand-back \`ids:\` does not name it" gate-15 --paths runs/$RA/reports/U2-verify.md
F212_OUT="$( cd "$FA" && scripts/wow/gates.sh gate-15 --paths runs/$RA/reports/U2-verify.md 2>&1 )"
case "$F212_OUT" in
  *"body defines DEV-U2-01"*|*"body defines PARK-U2-01"*|*"body defines VF-U1-04"*|*"body defines DEV-ORCH-02"*)
    echo "  FAIL a verifier grading its unit's DEV/PARK or citing another segment's id is asked to list them (engine/F-130)"; printf '%s\n' "$F212_OUT" | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
  *) echo "  ok   a verifier allocates no DEV/PARK and no other segment's VF: those line heads are citations (engine/F-130)"; PASS=$((PASS+1)) ;;
esac
printf "# AM-02 verify\n\n## hand-back\n- verdict: PASS\n- ids: none\n- pointers: body\n- parked: none\n\n## context\n- VF-U3-07 — the finding AM-02 repairs\n" > "$FA/runs/$RA/reports/AM-02-verify.md"
assert_accepts "an amendment verifier citing the unit finding it repairs writes ids: none (engine/F-130)" "$FA" \
  gate-15 --paths runs/$RA/reports/AM-02-verify.md
printf "# AM-02 verify\n\n## hand-back\n- verdict: FAIL\n- ids: none\n- pointers: body\n- parked: none\n\n## findings\n- VF-AM02-01 — the amended check is vacuous\n" > "$FA/runs/$RA/reports/AM-02-verify.md"
assert_rejects "… and its own VF-AM<nn> finding is still a definition (control, engine/F-130)" "$FA" \
  "body defines VF-AM02-01" gate-15 --paths runs/$RA/reports/AM-02-verify.md

# ---- engine/F-142 (DESIGN, decided by recommendation): VF-ORCH-<nn> / CV-<run>-ORCH-<nn> are ids
printf "# classify 1\n\n## hand-back\n- verdict: 2 findings against ORCH bookkeeping\n- ids: VF-ORCH-01, CV-$RA-ORCH-01\n- pointers: body\n- parked: none\n\n## findings\n- VF-ORCH-01 — a merge outside the named model\n- CV-$RA-ORCH-01 — the reflog was not archived\n" > "$FA/runs/$RA/orch/classify-1.md"
assert_accepts "VF-ORCH-<nn> and CV-<run>-ORCH-<nn> are ids a classifier can list (engine/F-142)" "$FA" \
  gate-15 --paths runs/$RA/orch/classify-1.md
printf "# classify 1\n\n## hand-back\n- verdict: 1 finding\n- ids: VF-ORC-01\n- pointers: body\n- parked: none\n\n## findings\n- VF-ORC-01 — x\n" > "$FA/runs/$RA/orch/classify-1.md"
assert_rejects "a near-miss segment is still no id (control, engine/F-142)" "$FA" \
  "id-shaped token(s) that match no id family: VF-ORC-01" gate-15 --paths runs/$RA/orch/classify-1.md
rm -rf "$FA"

# ---- advisor/F-210 + advisor/F-213 + prodsim/F-135: the delegate set is open, and an ungraded file is visible
FD="$(setup_fixture_repo)"
RD=260813-x-r1
mkdir -p "$FD/runs/$RD/orch" "$FD/runs/$RD/reports"
printf '# RUN-REPORT\n' > "$FD/runs/$RD/RUN-REPORT.md"
OKHB='## hand-back\n- verdict: done\n- ids: none\n- pointers: body\n- parked: none\n\n## body\nx\n'
printf "# triage 1\n\n$OKHB" > "$FD/runs/$RD/orch/triage-1.md"
printf '# precedent 1\n\n## hand-back\n- verdict: 3 precedents\n- pointers: body\n\n## body\nx\n' > "$FD/runs/$RD/orch/precedent-1.md"
assert_rejects "a hand-backed delegate report under an UNLISTED role word is graded by the sweep form (advisor/F-210, prodsim/F-135)" "$FD" \
  "orch/precedent-1.md hand-back has no \`ids:\` line" gate-15 --run $RD
printf "# precedent 1\n\n$OKHB" > "$FD/runs/$RD/orch/precedent-1.md"
printf "# orchclass 2\n\n$OKHB" > "$FD/runs/$RD/orch/orchclass-2.md"
printf '# run shas\nabc1234 base\n' > "$FD/runs/$RD/orch/run-shas.md"
assert_accepts "well-formed unlisted-role reports pass; an ORCH record without a hand-back needs none (control, advisor/F-210)" "$FD" gate-15 --run $RD
assert_output "the subject counts the unlisted-role reports (advisor/F-213)" "$FD" "subject: 3 agent report(s)" gate-15 --run $RD
assert_output "an ungraded file under orch/ is NAMED on a subject line — never invisible (advisor/F-210, prodsim/F-135)" "$FD" \
  "subject: 1 file(s) under the delegate home carry no hand-back and were NOT graded: runs/$RD/orch/run-shas.md" gate-15 --run $RD
SUMD="$( cd "$FD" && scripts/wow/gates.sh sweep --summary --run $RD 2>&1 )"
printf '%s' "$SUMD" | grep -q "were NOT graded: runs/$RD/orch/run-shas.md" \
  && { echo "  ok   sweep --summary keeps the not-graded line (advisor/F-210)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL sweep --summary dropped the not-graded line (advisor/F-210)"; printf '%s\n' "$SUMD" | sed 's/^/       /'; FAIL=$((FAIL+1)); }
printf '# precedent 2\n\n## Hand-Back (precedent)\n- verdict: x\n' > "$FD/runs/$RD/orch/precedent-2.md"
assert_rejects "an unlisted-role file with a NEAR-MISS heading claims to be a report and is graded (prodsim/F-135)" "$FD" \
  "orch/precedent-2.md has no \`## hand-back\` section (line 3" gate-15 --run $RD
rm -f "$FD/runs/$RD/orch/precedent-2.md"
printf '# classify 1\nno hand-back at all\n' > "$FD/runs/$RD/orch/classify-1.md"
assert_rejects "the FORMATS §7 classifier's home is a listed role: orch/classify-<n>.md with no hand-back is refused (advisor/F-213, engine/F-142)" "$FD" \
  "orch/classify-1.md has no \`## hand-back\` section" gate-15 --run $RD
rm -f "$FD/runs/$RD/orch/classify-1.md"
printf '# review 1\nno hand-back at all\n' > "$FD/runs/$RD/orch/review-1.md"
assert_rejects "P2's reviewer is a listed role too (prodsim/F-135)" "$FD" \
  "orch/review-1.md has no \`## hand-back\` section" gate-15 --run $RD
rm -f "$FD/runs/$RD/orch/review-1.md"

# ---- engine/F-125 + prodsim/F-142: a NAMED path is graded wherever it lives, and must exist
mkdir -p "$FD/runs/archive/261014-p-r1/orch"
printf '# triage 3\nno hand-back\n' > "$FD/runs/archive/261014-p-r1/orch/triage-3.md"
assert_rejects "gate-15 --paths on an ARCHIVED report grades it — a P5 delegate's self-check is not vacuous (engine/F-125)" "$FD" \
  "runs/archive/261014-p-r1/orch/triage-3.md has no \`## hand-back\` section" \
  gate-15 --paths runs/archive/261014-p-r1/orch/triage-3.md
printf "# triage 3\n\n$OKHB" > "$FD/runs/archive/261014-p-r1/orch/triage-3.md"
assert_accepts "… and a well-formed archived report named with --paths passes (control, engine/F-125)" "$FD" \
  gate-15 --paths runs/archive/261014-p-r1/orch/triage-3.md
assert_output "… with a real subject, not VACUOUS (engine/F-125)" "$FD" "subject: 1 agent report(s)" \
  gate-15 --paths runs/archive/261014-p-r1/orch/triage-3.md
printf '# old unit report\nno hand-back\n' > "$FD/runs/archive/261014-p-r1/orch/walk-1.md"
assert_accepts "the unscoped sweep form still leaves the archive alone (control, platform/F-65)" "$FD" gate-15
assert_rejects "gate-15 --paths naming a file that does not exist is refused (prodsim/F-142)" "$FD" \
  "gate-15 --paths names runs/$RD/orch/triage-11.md, which does not exist" \
  gate-15 --paths runs/$RD/orch/triage-1.md runs/$RD/orch/triage-11.md
assert_accepts "the same call without the misspelled path passes (control, prodsim/F-142)" "$FD" \
  gate-15 --paths runs/$RD/orch/triage-1.md
rm -rf "$FD"

# ==== R15b remediation (REVIEW-v077-adversarial-ADV-R15a, DOC-R15-03) ========
FQ="$(setup_fixture_repo)"
RQ=261120-pay-r1
mkdir -p "$FQ/runs/$RQ/reports" "$FQ/runs/$RQ/orch"
printf '# RUN-REPORT\n' > "$FQ/runs/$RQ/RUN-REPORT.md"
QHB='## hand-back\n- verdict: PASS\n- ids: none\n- pointers: body\n- parked: none\n'
# ---- ADV-R15a-01: a block under another run's id is this report's claim
printf '# U1 verify\n\n## hand-back\n- verdict: PASS-with-carry-forwards (CV-261120-pay-r1-U1-01)\n- ids: CV-261120-pay-r1-U1-01\n- pointers: body\n- parked: none\n\n## carry-forwards\nCV-261120-pay-r1-U1-01: prod not reachable\n  successor: r2\n\nCV-261120-pay-r2-U1-02: a real limit, run id mistyped\n  successor: r2\n  discharge: replay\n' > "$FQ/runs/$RQ/reports/U1-verify.md"
assert_rejects "a FORMATS §5 block under another run's id is refused by the hand-back gate too (ADV-R15a-01)" "$FQ" \
  "records CV-261120-pay-r2-U1-02 as a FORMATS §5 block under another run's id" gate-15 --paths runs/$RQ/reports/U1-verify.md
replace_in_file "$FQ/runs/$RQ/reports/U1-verify.md" "CV-261120-pay-r2-U1-02: a real limit, run id mistyped" "- CV-261120-pay-r2-U1-02 — the prior iteration's record, quoted; see its archive"
resub_in_file "$FQ/runs/$RQ/reports/U1-verify.md" '\n  successor: r2\n  discharge: replay\n' '\n'
assert_accepts "another run's id quoted at a line head with no field block is still a citation (ADV-R15a-01 control, engine/F-138)" "$FQ" \
  gate-15 --paths runs/$RQ/reports/U1-verify.md
replace_in_file "$FQ/runs/$RQ/reports/U1-verify.md" "- ids: CV-261120-pay-r1-U1-01" "- ids: CV-261120-pay-r1-U1-01, CV-261120-pay-r2-U1-02"
assert_rejects "ids: naming another run's CV claims an allocation this report cannot make (ADV-R15a-01)" "$FQ" \
  "records CV-261120-pay-r2-U1-02 on its hand-back \`ids:\` line under another run's id" gate-15 --paths runs/$RQ/reports/U1-verify.md

# ---- ADV-R15a-03: a delegate's OWN finding in a table row passed with ids: none
printf "# review 1\n\n$QHB\n| id | finding | severity |\n|---|---|---|\n| VF-ORCH-01 | plan row T03 has no red run | high |\n" > "$FQ/runs/$RQ/orch/review-1.md"
assert_rejects "a reviewer's own VF-ORCH finding tabulated in its report is a definition: ids: none is refused (ADV-R15a-03)" "$FQ" \
  "orch/review-1.md body defines VF-ORCH-01 and the hand-back \`ids:\` does not name it" gate-15 --paths runs/$RQ/orch/review-1.md
printf "# precedent 1\n\n$QHB\n| id | finding |\n|---|---|\n| VF-ORCH-02 | a second finding |\n" > "$FQ/runs/$RQ/orch/precedent-1.md"
assert_rejects "…and under an unlisted role word too — only the listed citing roles tabulate references (ADV-R15a-03)" "$FQ" \
  "orch/precedent-1.md body defines VF-ORCH-02" gate-15 --paths runs/$RQ/orch/precedent-1.md
printf "# walk 1\n\n$QHB\n| id | class | note |\n|---|---|---|\n| VF-ORCH-01 | defer | the reviewer's finding, walked |\n| VF-U2-05 | defer | walked |\n" > "$FQ/runs/$RQ/orch/walk-1.md"
assert_accepts "a walk preparer tabulating the same id walks it: a reference, ids: none stands (ADV-R15a-03 control, advisor/F-212)" "$FQ" \
  gate-15 --paths runs/$RQ/orch/walk-1.md
printf "# review 2\n\n$QHB\n| id | note |\n|---|---|\n| VF-U2-05 | U2's finding, re-read |\n| DEV-ORCH-02 | the ORCH's deviation |\n" > "$FQ/runs/$RQ/orch/review-2.md"
assert_accepts "another segment's or family's id at a row head in a reviewer's report stays a reference (ADV-R15a-03 control)" "$FQ" \
  gate-15 --paths runs/$RQ/orch/review-2.md

# ---- ADV-R16-06 (R16b): delegates share the ORCH segment — a TABULATED id that
# another orch/ report allocates is a reference; the reviewer's own stays a definition
printf "# classify 1\n\n## hand-back\n- verdict: PASS\n- ids: VF-ORCH-01\n- pointers: body\n- parked: none\n\n## findings\n\n- VF-ORCH-01 — DEV-ORCH-02 is a contract deviation, not bookkeeping\n" > "$FQ/runs/$RQ/orch/classify-1.md"
assert_accepts "premise: classify-1 allocates VF-ORCH-01 at a list head and lists it (ADV-R16-06)" "$FQ" \
  gate-15 --paths runs/$RQ/orch/classify-1.md
printf "# review 3\n\n$QHB\n| id | home | reviewer |\n|---|---|---|\n| VF-ORCH-01 | orch/classify-1.md | agree |\n" > "$FQ/runs/$RQ/orch/review-3.md"
assert_accepts "a reviewer TABULATING the classifier's VF-ORCH-01 cites it: ids: none is truthful (ADV-R16-06 — was a false refusal)" "$FQ" \
  gate-15 --paths runs/$RQ/orch/review-3.md
printf "# classify 2\n\n## hand-back\n- verdict: PASS\n- ids: VF-ORCH-03\n- pointers: body\n- parked: none\n\n| id | state |\n|---|---|\n| VF-ORCH-01 | carried from classify-1 |\n\n## findings\n\n- VF-ORCH-03 — a new finding\n" > "$FQ/runs/$RQ/orch/classify-2.md"
assert_accepts "a later classifier carrying classify-1's id in its table and listing only its own passes (ADV-R16-06)" "$FQ" \
  gate-15 --paths runs/$RQ/orch/classify-2.md
printf "# review 4\n\n$QHB\n| id | finding |\n|---|---|\n| VF-ORCH-09 | a finding nobody else allocated |\n" > "$FQ/runs/$RQ/orch/review-4.md"
assert_rejects "control: a tabulated VF-ORCH id NO other report allocates is still this report's definition (ADV-R15a-03 kept under ADV-R16-06)" "$FQ" \
  "orch/review-4.md body defines VF-ORCH-09 and the hand-back \`ids:\` does not name it" gate-15 --paths runs/$RQ/orch/review-4.md
printf "# review 5\n\n$QHB\n## notes\n\n- VF-ORCH-01 — restated at a list head\n" > "$FQ/runs/$RQ/orch/review-5.md"
assert_rejects "control: a LIST-HEAD VF-ORCH id is the definition shape and is owed in ids: whoever else lists it (ADV-R16-06)" "$FQ" \
  "orch/review-5.md body defines VF-ORCH-01" gate-15 --paths runs/$RQ/orch/review-5.md
rm -f "$FQ/runs/$RQ/orch/review-3.md" "$FQ/runs/$RQ/orch/review-4.md" "$FQ/runs/$RQ/orch/review-5.md" "$FQ/runs/$RQ/orch/classify-1.md" "$FQ/runs/$RQ/orch/classify-2.md"

# ---- DOC-R15-03: ONE allocator — the ORCH allocates CV-<run>-ORCH-<nn> (in the
# RUN-REPORT); a delegate that CITES one writes ids: none truthfully
printf "# assemble 1\n\n$QHB\n## new-gaps carried\n- CV-261120-pay-r1-ORCH-01: unanswered validation question of cascade-blocked U3 (allocated by the ORCH, P3 step 7)\n" > "$FQ/runs/$RQ/orch/assemble-1.md"
assert_accepts "a delegate citing the ORCH's CV-<run>-ORCH-<nn> at a bullet head writes ids: none (DOC-R15-03)" "$FQ" \
  gate-15 --paths runs/$RQ/orch/assemble-1.md
printf "# classify 1\n\n$QHB\n## findings\n- VF-ORCH-03 — a merge outside the named model\n" > "$FQ/runs/$RQ/orch/classify-1.md"
assert_rejects "the delegate's own family is unchanged: a VF-ORCH at a bullet head is still its definition (DOC-R15-03 control)" "$FQ" \
  "body defines VF-ORCH-03" gate-15 --paths runs/$RQ/orch/classify-1.md

# ---- ADV-R15a-09: a heading that merely begins with the word, deep in an ORCH record
printf '# ORCH decisions\n\nfirst\n\nsecond\n\nthird\n\n### Hand-back review notes\n- U1 hand-back was fine\n' > "$FQ/runs/$RQ/orch/decisions.md"
rm -f "$FQ/runs/$RQ/orch/"{review-1,review-2,precedent-1,classify-1}.md "$FQ/runs/$RQ/reports/U1-verify.md"
assert_accepts "an ORCH record whose body has a heading beginning 'Hand-back …' below the position window is not a delegate report (ADV-R15a-09)" "$FQ" gate-15 --run $RQ
assert_output "…it is named as not graded (ADV-R15a-09)" "$FQ" "orch/decisions.md" gate-15 --run $RQ
printf '# precedent 4\n\n### Hand-back\n- verdict: x\n' > "$FQ/runs/$RQ/orch/precedent-4.md"
assert_rejects "a near-miss heading AT THE TOP still claims the file as a delegate report (ADV-R15a-09 control, advisor/F-210)" "$FQ" \
  "orch/precedent-4.md has no \`## hand-back\` section" gate-15 --run $RQ
rm -rf "$FQ"
finish
