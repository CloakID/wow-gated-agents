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
finish
