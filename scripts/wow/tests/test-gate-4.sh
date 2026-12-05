#!/usr/bin/env bash
# GATE-4 negative test: a run report declaring more invariants than non-vacuity
# proofs must be rejected; so must a "proof" that cites nothing runnable; and a
# gate with no test file, or a missing wiring test, must be rejected.
source "$(dirname "$0")/lib.sh"
FIX="$(setup_fixture_repo)"
echo "GATE-4"

mkdir -p "$FIX/runs/260813-x-r1/reports"
proof() { cat > "$FIX/runs/260813-x-r1/reports/U1.md"; }

proof <<'R'
invariant: plans never overlap
invariant: tasks always verify
non-vacuity: ev:cmd{bash scripts/wow/tests/test-gate-8.sh => 1 @2026-08-13}
R
assert_rejects "2 invariants, 1 non-vacuity proof" "$FIX" "non-vacuity proof" gate-4 --run 260813-x-r1

# The premise check: "non-vacuity: yes" is not a proof, and neither is a proof
# that names a test file which does not exist.
proof <<'R'
invariant: plans never overlap
non-vacuity: proved by t.sh
R
assert_rejects "proof citing a file that does not exist" "$FIX" "cites nothing runnable" \
  gate-4 --run 260813-x-r1

proof <<'R'
invariant: plans never overlap
non-vacuity: ev:cmd{bash scripts/wow/tests/test-gate-8.sh => 1 @2026-08-13}
R
assert_accepts "1 invariant, 1 citing proof" "$FIX" gate-4 --run 260813-x-r1

proof <<'R'
invariant: plans never overlap
non-vacuity: disabling the check makes scripts/wow/tests/test-gate-8.sh fail
R
assert_accepts "proof naming an existing test file" "$FIX" gate-4 --run 260813-x-r1

rm "$FIX/scripts/wow/tests/test-gate-7.sh"
assert_rejects "a gate with no negative test" "$FIX" "has no negative test" gate-4

cp "$WOW_DIR/tests/test-gate-7.sh" "$FIX/scripts/wow/tests/test-gate-7.sh"
rm "$FIX/scripts/wow/tests/test-install.sh"
assert_rejects "no wiring test" "$FIX" "no wiring test" gate-4
# ---- platform/F-84 (v0.7.5): the per-run arm states its subject; the arms split
cp "$WOW_DIR/tests/test-install.sh" "$FIX/scripts/wow/tests/test-install.sh"
mkdir -p "$FIX/runs/260925-empty-r1"
printf '# RUN-REPORT\nno invariant declared here\n' > "$FIX/runs/260925-empty-r1/RUN-REPORT.md"
assert_output "a run with zero invariant: markers prints subject 0 — VACUOUS (platform/F-84)" "$FIX" \
  "subject: 0 run invariant(s) — VACUOUS" gate-4 --run 260925-empty-r1
assert_output "the inventory arm reports on its own line (F-84 fix 2)" "$FIX" \
  "inventory: 15/15 gate(s)" gate-4 --run 260925-empty-r1
assert_output "a run with one proven invariant prints subject 1 (F-84 control)" "$FIX" \
  "subject: 1 run invariant(s)" gate-4 --run 260813-x-r1
# ---- prodsim/F-128 (v0.7.7): a proof path is resolved through the shared
# resolver — archiving a cited run (P5 step 3) or moving a cited debug record
# to resolved/ (LANES) turned an unedited, green report red.
mkdir -p "$FIX/runs/261126-fix-r2/reports" "$FIX/runs/debug/resolved" "$FIX/runs/archive/261124-fix-r1/evidence/U4"
printf 'record\n' > "$FIX/runs/debug/resolved/261125-inert.md"
printf 'plants\n' > "$FIX/runs/archive/261124-fix-r1/evidence/U4/plants.txt"
proof2() { cat > "$FIX/runs/261126-fix-r2/reports/U4.md"; }
proof2 <<'R'
invariant: the checker is not inert
non-vacuity: Cites runs/debug/261125-inert.md for the planted failure
R
assert_accepts "a proof citing a debug record that moved to resolved/ still resolves (prodsim/F-128)" "$FIX" gate-4 --run 261126-fix-r2
proof2 <<'R'
invariant: the checker is not inert
non-vacuity: see runs/261124-fix-r1/evidence/U4/plants.txt
R
assert_accepts "a proof citing an ARCHIVED run's evidence still resolves (prodsim/F-128)" "$FIX" gate-4 --run 261126-fix-r2
rm "$FIX/runs/archive/261124-fix-r1/evidence/U4/plants.txt"
assert_rejects "a proof whose file exists at neither the cited path nor the rewrite is still refused (prodsim/F-128 control)" "$FIX" \
  "cites nothing runnable" gate-4 --run 261126-fix-r2
# ---- prodsim/F-134 (v0.7.7): the base is the repository root, and the
# refusal says so — and names the run-relative spelling when that is the slip.
mkdir -p "$FIX/runs/261126-fix-r2/evidence/U10"
printf 'plants\n' > "$FIX/runs/261126-fix-r2/evidence/U10/plants.txt"
proof2 <<'R'
invariant: the checker is not inert
non-vacuity: evidence/U10/plants.txt
R
assert_rejects "a RUN-relative proof path is refused with the base and the fix (prodsim/F-134)" "$FIX" \
  "REPOSITORY ROOT" gate-4 --run 261126-fix-r2
assert_output "…and the message names the repo-root spelling to write (prodsim/F-134)" "$FIX" \
  "(it exists at runs/261126-fix-r2/evidence/U10/plants.txt: write that)" gate-4 --run 261126-fix-r2
proof2 <<'R'
invariant: the checker is not inert
non-vacuity: runs/261126-fix-r2/evidence/U10/plants.txt
R
assert_accepts "the repo-root-relative spelling passes (prodsim/F-134 control)" "$FIX" gate-4 --run 261126-fix-r2
# audit cycle 3, C6 (v0.7.8): run-all.sh runs under a linked temp directory by default.
RA_OUT="$(WOW_TEST_TMPDIR_ONLY=1 bash "$WOW_DIR/tests/run-all.sh" 2>&1)"
case "$RA_OUT" in
  *"/t (a link)"*) echo "  ok   accepted:  run-all.sh sets TMPDIR to a link by default (C6)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL run-all.sh did not set TMPDIR to a link: $RA_OUT"; FAIL=$((FAIL+1)) ;;
esac
RA_OUT="$(WOW_TEST_TMPDIR=plain WOW_TEST_TMPDIR_ONLY=1 bash "$WOW_DIR/tests/run-all.sh" 2>&1 | head -1)"
case "$RA_OUT" in
  "temp directory for this run: ${TMPDIR:-unset}"|"temp directory for this run: ${TMPDIR:-unset} (a link)")
     echo "  ok   accepted:  WOW_TEST_TMPDIR=plain leaves TMPDIR as it is (C6 control)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL WOW_TEST_TMPDIR=plain changed the temp directory: $RA_OUT"; FAIL=$((FAIL+1)) ;;
esac
RA_OUT="$(WOW_TEST_TMPDIR_ONLY=1 bash "$WOW_DIR/tests/run-all.sh" 2>&1)"; RA_RC=$?
case "$RA_RC:$RA_OUT" in
  3:*"NOTHING WAS TESTED"*) echo "  ok   REJECTED: the probe switch left set does not read as a pass - it says so and exits non-zero (ADV-R23-05)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL run-all.sh with the probe switch set looked like a pass (rc=$RA_RC): $RA_OUT"; FAIL=$((FAIL+1)) ;;
esac
# macOS run 2026-12-05: a TMPDIR that does not exist is no way to make mktemp
# fail there - BSD mktemp falls back to the user's temp directory - so the
# first cut of this probe was red on macOS for a run-all.sh that was right.
# mktemp itself is made to fail: a stand-in first on PATH.
RA_FAKE="$(mktemp -d)"; printf '#!/bin/sh\nexit 1\n' > "$RA_FAKE/mktemp"; chmod 755 "$RA_FAKE/mktemp"
RA_OUT="$(PATH="$RA_FAKE:$PATH" WOW_TEST_TMPDIR_ONLY=1 bash "$WOW_DIR/tests/run-all.sh" 2>&1)"; RA_RC=$?
rm -rf "$RA_FAKE"
case "$RA_RC:$RA_OUT" in
  2:*"cannot create a temp directory"*) echo "  ok   REJECTED: run-all.sh stops when no temp directory can be made (C6)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL run-all.sh went on without a temp directory (rc=$RA_RC): $RA_OUT"; FAIL=$((FAIL+1)) ;;
esac
finish
