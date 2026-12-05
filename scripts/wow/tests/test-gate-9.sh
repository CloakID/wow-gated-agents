#!/usr/bin/env bash
# GATE-9 negative test: an artifact claiming SIGNED without a mirrored Jira
# sign-off record, a record with no SIGNED status, and a gate asked to close
# against an artifact carrying no record at all must all be rejected.
source "$(dirname "$0")/lib.sh"
FIX="$(setup_fixture_repo)"
echo "GATE-9"

mkdir -p "$FIX/docs/spec"
printf '# SPEC\nstatus: SIGNED at G1\n\nbody\n' > "$FIX/docs/spec/SPEC-x-v1.md"
assert_rejects "SIGNED with no signed: ev:jira record" "$FIX" "no 'signed:" gate-9 --paths docs/spec/SPEC-x-v1.md

printf '# SPEC\nstatus: DRAFT\nsigned: 2026-08-13 ev:jira{ABC-1}\n\nbody\n' \
  > "$FIX/docs/spec/SPEC-x-v1.md"
assert_rejects "signed: record but status is not SIGNED" "$FIX" "status is not SIGNED" gate-9 --paths docs/spec/SPEC-x-v1.md

# The premise check: the sweep form is a consistency lint, so an artifact with no
# status line at all passes it. Closure is a different question, and asking it
# requires naming the gate that is closing.
printf '# SPEC — user auth\n\nBody with no header status at all.\n' > "$FIX/docs/spec/SPEC-z-v1.md"
assert_accepts "unsigned draft passes the sweep consistency lint" "$FIX" gate-9 --paths docs/spec/SPEC-z-v1.md
assert_rejects "G1 cannot close against an artifact with no record" "$FIX" "cannot close" \
  gate-9 --gate G1 --spec docs/spec/SPEC-z-v1.md

mkdir -p "$FIX/runs/260813-x-r1"
printf '# PLAN\nstatus: DRAFT\n' > "$FIX/runs/260813-x-r1/PLAN.md"
assert_rejects "G2 cannot close against a PLAN with no record" "$FIX" "cannot close" \
  gate-9 --gate G2 --run 260813-x-r1

printf '# PLAN\nstatus: SIGNED at G2\nsigned: 2026-08-13 ev:jira{ABC-2}\n' \
  > "$FIX/runs/260813-x-r1/PLAN.md"
assert_accepts "G2 closes with a mirrored record in the PLAN header" "$FIX" \
  gate-9 --gate G2 --run 260813-x-r1

printf '# SPEC\nstatus: SIGNED at G1\nsigned: 2026-08-13 ev:jira{ABC-1}\n\nbody\n' \
  > "$FIX/docs/spec/SPEC-x-v1.md"
assert_accepts "SIGNED with a mirrored record" "$FIX" gate-9 --paths docs/spec/SPEC-x-v1.md

# Regression: GATE-9 once read the prose "not signed" in a blocked draft's header
# as a sign-off claim, because it matched SIGNED case-insensitively.
printf '# SPEC\nstatus: **BLOCKED DRAFT — not signable, not signed.** Held pending the probe\n\nbody\n' \
  > "$FIX/docs/spec/SPEC-y-v1.md"
assert_accepts "blocked draft whose header says 'not signed'" "$FIX" gate-9 --paths docs/spec/SPEC-y-v1.md

# ---- F-15 (v0.6.3): resolve through the named run, never a sorted glob ------
mkdir -p "$FIX/runs/260814-real-r1" "$FIX/docs/spec"
printf '# SPEC zzz\n' > "$FIX/docs/spec/SPEC-zzz-sorts-last-v1.md"
printf '# SPEC own\nstatus: SIGNED at G4\nsigned: G4 2026-08-14 ev:jira{ABC-9}\n' > "$FIX/docs/spec/SPEC-own-v1.md"
printf '# PLAN\nspec: docs/spec/SPEC-own-v1.md\n' > "$FIX/runs/260814-real-r1/PLAN.md"
assert_accepts "G4 --run grades the RUN'S spec, not whichever sorts last (F-15)" "$FIX" \
  gate-9 --gate G4 --run 260814-real-r1
mkdir -p "$FIX/runs/260814-noplan-r1"
assert_rejects "G4 --run with no resolvable spec REFUSES to guess (F-15)" "$FIX" "refusing to guess" \
  gate-9 --gate G4 --run 260814-noplan-r1

# ...and the record names the gate it attests: a G1 record cannot close G4.
printf '# SPEC g1\nstatus: SIGNED at G1\nsigned: G1 2026-08-14 ev:jira{ABC-3}\n' > "$FIX/docs/spec/SPEC-g1-v1.md"
assert_rejects "a G1 sign-off does not satisfy G4 (F-15)" "$FIX" "signs G1, not G4" \
  gate-9 --gate G4 --spec docs/spec/SPEC-g1-v1.md
assert_accepts "legacy tokenless record still closes (compat)" "$FIX" \
  gate-9 --gate G1 --spec docs/spec/SPEC-x-v1.md

# ---- F-29 (v0.6.3): a signed artifact modified after signing carries AM-<nn> -
printf '# SPEC am\nstatus: SIGNED at G1\nsigned: G1 2026-08-14 ev:jira{ABC-4}\n\nbody v1\n' > "$FIX/docs/spec/SPEC-am-v1.md"
( cd "$FIX" && git add -A >/dev/null && git commit -qm "sign [WOW:publish]" )
printf '\nbody v2 — widened after signature\n' >> "$FIX/docs/spec/SPEC-am-v1.md"
( cd "$FIX" && git add -A >/dev/null && git commit -qm "amend [WOW:publish]" )
assert_rejects "signed artifact modified with no amendment record (F-29)" "$FIX" "AM-" \
  gate-9 --paths docs/spec/SPEC-am-v1.md
printf '\nAM-01 — 2026-08-15 — PO (D-9) — widened scope; widens scope: yes\n' >> "$FIX/docs/spec/SPEC-am-v1.md"
assert_accepts "amendment record makes the post-signature change visible (F-29 control)" "$FIX" \
  gate-9 --paths docs/spec/SPEC-am-v1.md

# ---- prodsim/F-76 (v0.7.3): G4's governing spec is the RECONCILED v<N+1> —
# the plan's spec: header names v<N> by construction (P4 produces v<N+1>), so
# resolver and playbook disagreed by one version for every run that reached G4.
mkdir -p "$FIX/runs/260917-g4-r1"
printf '# PLAN — 260917-g4-r1\nspec: docs/spec/SPEC-g4-v1.md\n' > "$FIX/runs/260917-g4-r1/PLAN.md"
printf '# SPEC v1\nstatus: SIGNED\nsigned: G1 2026-09-17 ev:jira{WOW-1}\n' > "$FIX/docs/spec/SPEC-g4-v1.md"
printf '# SPEC v2 (reconciled)\nstatus: SIGNED\nsigned: G4 2026-09-19 ev:jira{WOW-2}\n' > "$FIX/docs/spec/SPEC-g4-v2.md"
assert_accepts "G4 resolves the reconciled v2, not the plan's v1 (prodsim/F-76)" "$FIX" \
  gate-9 --gate G4 --run 260917-g4-r1
# Control 1: a blocked-draft v2 must NOT be resolved — fall back to v1, whose
# G1 token then refuses with the --spec hint (never a silent pass).
printf '# SPEC v2\nstatus: blocked-draft\nsigned: G4 2026-09-19 ev:jira{WOW-2}\n' > "$FIX/docs/spec/SPEC-g4-v2.md"
assert_rejects "blocked-draft v2 is skipped; the refusal carries the --spec hint (ADV-5)" "$FIX" \
  "pass --spec" gate-9 --gate G4 --run 260917-g4-r1
# Control 2: G1 still resolves the plan's own spec — the v(N+1) rule is G4-only.
assert_accepts "G1 still closes against the plan's v1 (control)" "$FIX" \
  gate-9 --gate G1 --run 260917-g4-r1
# ---- ADV-R9-10 (v0.7.3 R9): the pre-0.7.3 layout (signed G4 record living in
# v1, v2 an ordinary draft) routes through the NO-RECORD branch, which used to
# refuse with no route — the --spec hint must fire there too.
printf '# SPEC v1\nstatus: SIGNED\nsigned: G4 2026-09-17 ev:jira{WOW-9}\n' > "$FIX/docs/spec/SPEC-g4-v1.md"
printf '# SPEC v2 (reconciled, unsigned)\nstatus: draft\n' > "$FIX/docs/spec/SPEC-g4-v2.md"
assert_rejects "unsigned v2 resolved at G4: refusal names the --spec route (ADV-R9-10)" "$FIX" \
  "pass --spec" gate-9 --gate G4 --run 260917-g4-r1
# ...and --spec with the file that carries the record closes it.
assert_accepts "--spec pointing at the record-carrying v1 closes G4 (ADV-R9-10 control)" "$FIX" \
  gate-9 --gate G4 --spec docs/spec/SPEC-g4-v1.md
# ---- platform/F-71 (v0.7.4): the drift check is per-MODIFICATION, not a
# one-time toll — the first amendment must not license every later change.
mkdir -p "$FIX/docs/spec"
printf '# SPEC drift\nstatus: SIGNED\nsigned: G1 2026-09-20 ev:jira{WOW-5}\n\nbody v1\n' > "$FIX/docs/spec/SPEC-drift-v1.md"
( cd "$FIX" && git add docs/spec/SPEC-drift-v1.md && git commit -qm "sign drift spec [WOW:publish]" --no-verify )
# first post-signature change WITH its amendment: passes
printf '\nAM-01 — 2026-09-21 — PO — records this change\nchanged body\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
( cd "$FIX" && git add -A && git commit -qm "amended change [WOW:publish]" --no-verify )
assert_accepts "post-signature change carrying its NEW amendment passes (F-71 control)" "$FIX" \
  gate-9
# second change with NO new amendment: the old any-AM-anywhere test passed this
printf '\nfifty more silent words\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
( cd "$FIX" && git add -A && git commit -qm "silent drift [WOW:publish]" --no-verify )
assert_rejects "a later change with no NEW amendment fails — count-and-compare (platform/F-71)" \
  "$FIX" "did not grow" gate-9
printf '\nAM-02 — 2026-09-22 — PO — records the second change too\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
assert_accepts "adding AM-02 for the second change clears it (F-71 control)" "$FIX" gate-9
( cd "$FIX" && git add -A && git commit -qm "am-02 [WOW:publish]" --no-verify )
# ---- platform/F-103 + prodsim/F-106 (v0.7.5): records, not tokens
printf '\nCites the spec amendment AM-07 and the plan PAM-03 for context.\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
assert_rejects "citing another document's AM-07 (or PAM-03) does not count as this document's amendment (platform/F-103, prodsim/F-106)" \
  "$FIX" "did not grow" gate-9
printf '\nAM-03 — 2026-10-06 — PO (D-9) — §2 adds the citation above; widens scope: no\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
assert_accepts "a record line in the FORMATS §1 block form counts (F-103 control)" "$FIX" gate-9
( cd "$FIX" && git add -A && git commit -qm "am-03 [WOW:publish]" --no-verify )
# ---- platform/F-85 (v0.7.5): the unscoped form states its subject; --gate does not
assert_output "unscoped gate-9 states how many artifacts it walked (platform/F-85)" "$FIX" \
  "subject: 13 signed artifact(s)" gate-9
FIX85="$(setup_fixture_repo)"
assert_output "unscoped gate-9 over no specs and no plans is VACUOUS, loudly (F-85)" "$FIX85" \
  "subject: 0 signed artifact(s) — VACUOUS" gate-9
# ---- R12b: ADV-R12-11 — decorated and table-form amendment records count
printf '\nfurther silent words\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
( cd "$FIX" && git add -A && git commit -qm "drift 3 [WOW:publish]" --no-verify )
printf '\n**AM-04** — 2026-10-06 — PO — the third change\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
assert_accepts "a bold-id amendment record counts (ADV-R12-11)" "$FIX" gate-9
( cd "$FIX" && git add -A && git commit -qm "am-04 [WOW:publish]" --no-verify )
printf '\nmore words\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
( cd "$FIX" && git add -A && git commit -qm "drift 4 [WOW:publish]" --no-verify )
printf '\n| AM-05 | 2026-10-06 | PO | the fourth change |\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
assert_accepts "a table-form amendment record counts (ADV-R12-11)" "$FIX" gate-9
( cd "$FIX" && git add -A && git commit -qm "am-05 [WOW:publish]" --no-verify )
printf '\nstill more\n' >> "$FIX/docs/spec/SPEC-drift-v1.md"
assert_output "the refusal prints the record shape (DEV-R12-20)" "$FIX" "record LINE \`AM-" gate-9

# ---- v0.7.7 (prodsim/F-142): a named artifact that does not exist is refused, not skipped
printf '# SPEC n\nstatus: DRAFT\n' > "$FIX/docs/spec/SPEC-named-v1.md"
assert_rejects "gate-9 --paths naming a file that does not exist is refused (prodsim/F-142)" "$FIX" \
  "gate-9 --paths names docs/spec/SPEC-namde-v1.md, which does not exist" \
  gate-9 --paths docs/spec/SPEC-named-v1.md docs/spec/SPEC-namde-v1.md
assert_accepts "the same call without the misspelled path passes (control, prodsim/F-142)" "$FIX" \
  gate-9 --paths docs/spec/SPEC-named-v1.md
# ============================================================================
# v0.7.7 — the signed-record model: every record is read, in any order
# ============================================================================
FX="$(setup_fixture_repo)"
mkdir -p "$FX/docs/spec"
ci() { ( cd "$FX" && git add -A >/dev/null && git commit -qm "$1 [WOW:publish]" ); }

# ---- engine/F-123 + engine/F-162 + prodsim/F-119 face 1: a spec reconciled IN
# PLACE carries G1 then G4 (P4 step 3); --gate read only the first record.
printf '# SPEC p\nkind: probe\nstatus: SIGNED at G4\nsigned: G1 2026-10-14 ev:jira{WOW-1}\nsigned: G4 2026-10-20 ev:jira{WOW-2}\n\nbody\n' > "$FX/docs/spec/SPEC-p-v1.md"
assert_accepts "G1-then-G4 header closes G4 — the record is found below the first one (engine/F-162)" "$FX" \
  gate-9 --gate G4 --spec docs/spec/SPEC-p-v1.md
assert_accepts "G1-then-G4 header still closes G1 (engine/F-123 control)" "$FX" \
  gate-9 --gate G1 --spec docs/spec/SPEC-p-v1.md
printf '# SPEC p\nkind: probe\nstatus: SIGNED at G4\nsigned: G4 2026-10-20 ev:jira{WOW-2}\nsigned: G1 2026-10-14 ev:jira{WOW-1}\n\nbody\n' > "$FX/docs/spec/SPEC-p-v1.md"
assert_accepts "G4-then-G1 header closes G1 too — order is not load-bearing (prodsim/F-119)" "$FX" \
  gate-9 --gate G1 --spec docs/spec/SPEC-p-v1.md
assert_accepts "G4-then-G1 header closes G4 (engine/F-162 control)" "$FX" \
  gate-9 --gate G4 --spec docs/spec/SPEC-p-v1.md
# the refusal still refuses: no G4 record anywhere, and the hint fits the kind
printf '# SPEC a\nkind: audit\nstatus: SIGNED at G1\nsigned: G1 2026-10-14 ev:jira{WOW-1}\n\nbody\n' > "$FX/docs/spec/SPEC-a-v1.md"
assert_rejects "G1-only in-place spec: G4 refused, and the hint names the in-place line, not a v<N+1> (engine/F-162)" "$FX" \
  "reconciles IN PLACE" gate-9 --gate G4 --spec docs/spec/SPEC-a-v1.md
printf '# SPEC f\nkind: feature\nstatus: SIGNED at G1\nsigned: G1 2026-10-14 ev:jira{WOW-1}\n\nbody\n' > "$FX/docs/spec/SPEC-f-v1.md"
assert_rejects "G1-only feature spec keeps the v<N+1> hint (engine/F-162 control)" "$FX" \
  "RECONCILED spec v<N+1>" gate-9 --gate G4 --spec docs/spec/SPEC-f-v1.md
printf '# SPEC m\nkind: fix\nstatus: SIGNED\nsigned: G1 2026-10-14 ev:jira{WOW-1}\nsigned: G2 2026-10-15 ev:jira{WOW-3}\n\nbody\n' > "$FX/docs/spec/SPEC-m-v1.md"
assert_rejects "two records, neither signs G4: every token is named (engine/F-123)" "$FX" \
  "its records sign G1, G2 — none signs G4" gate-9 --gate G4 --spec docs/spec/SPEC-m-v1.md
rm -f "$FX/docs/spec/SPEC-p-v1.md" "$FX/docs/spec/SPEC-a-v1.md" "$FX/docs/spec/SPEC-f-v1.md" "$FX/docs/spec/SPEC-m-v1.md"

# ---- prodsim/F-119 face 2: a PREVIOUS iteration's G4 line must not close the
# next iteration — the G4 record count must have grown since the PLAN's G2.
mkdir -p "$FX/runs/261124-fix-r1" "$FX/runs/261126-fix-r2"
printf '# SPEC fix\nkind: fix\nstatus: SIGNED at G1\nsigned: G1 2026-11-24 ev:jira{WOW-10}\n\nbody\n' > "$FX/docs/spec/SPEC-fix-v1.md"
printf '# PLAN — 261124-fix-r1\nspec: docs/spec/SPEC-fix-v1.md\nstatus: SIGNED at G2\nsigned: G2 2026-11-24 ev:jira{WOW-11}\n' > "$FX/runs/261124-fix-r1/PLAN.md"
ci "r1: spec G1 + plan G2"
printf '\n## Reconciliation — 261124-fix-r1\nAM-01 — 2026-11-26 — PO — reconciled r1; widens scope: no\n' >> "$FX/docs/spec/SPEC-fix-v1.md"
replace_in_file "$FX/docs/spec/SPEC-fix-v1.md" "signed: G1 2026-11-24 ev:jira{WOW-10}" "signed: G1 2026-11-24 ev:jira{WOW-10}
signed: G4 2026-11-26 ev:jira{WOW-12}"
ci "r1: reconciled + G4"
assert_output "iteration 1: the G4 record postdates the run's G2 — bound to this iteration (prodsim/F-119)" "$FX" \
  "G4 record is this iteration's: 0 G4 record(s)" gate-9 --gate G4 --run 261124-fix-r1
printf '# PLAN — 261126-fix-r2\nspec: docs/spec/SPEC-fix-v1.md\nstatus: SIGNED at G2\nsigned: G2 2026-11-26 ev:jira{WOW-13}\n' > "$FX/runs/261126-fix-r2/PLAN.md"
assert_output "an UNCOMMITTED plan signature cannot be ordered: binding skipped with a note, not refused (prodsim/F-119 control)" "$FX" \
  "G4 iteration binding not checked" gate-9 --gate G4 --run 261126-fix-r2
ci "r2: plan G2"
assert_rejects "iteration 2: the spec carries only iteration 1's G4 line — refused (prodsim/F-119)" "$FX" \
  "no G4 record added since" gate-9 --gate G4 --run 261126-fix-r2
assert_accepts "iteration 1 still closes on its own record (prodsim/F-119 control)" "$FX" \
  gate-9 --gate G4 --run 261124-fix-r1
# only G4 is bound to the iteration: the G1 record legitimately predates the
# plan, and G2's record IS the plan signature.
assert_accepts "G1 --run is not iteration-bound: a G1 record older than the PLAN closes G1 (prodsim/F-119 control)" "$FX" \
  gate-9 --gate G1 --run 261126-fix-r2
assert_accepts "G2 --run is not iteration-bound (prodsim/F-119 control)" "$FX" \
  gate-9 --gate G2 --run 261126-fix-r2
# the SAME line again (same day, same Jira key) is a second record: count, not set
printf '\nAM-02 — 2026-11-26 — PO — reconciled r2; widens scope: no\n' >> "$FX/docs/spec/SPEC-fix-v1.md"
replace_in_file "$FX/docs/spec/SPEC-fix-v1.md" "signed: G4 2026-11-26 ev:jira{WOW-12}" "signed: G4 2026-11-26 ev:jira{WOW-12}
signed: G4 2026-11-26 ev:jira{WOW-12}"
assert_accepts "iteration 2 closes once ITS G4 line is added — even an identical same-day line (prodsim/F-119)" "$FX" \
  gate-9 --gate G4 --run 261126-fix-r2
ci "r2: reconciled + G4"
# squash: plan signature and G4 record in ONE commit — order unreadable, note not refusal
mkdir -p "$FX/runs/261127-sq-r1"
printf '# SPEC sq\nkind: fix\nstatus: SIGNED at G4\nsigned: G1 2026-11-27 ev:jira{WOW-20}\nsigned: G4 2026-11-28 ev:jira{WOW-22}\n\nbody\n' > "$FX/docs/spec/SPEC-sq-v1.md"
printf '# PLAN — 261127-sq-r1\nspec: docs/spec/SPEC-sq-v1.md\nstatus: SIGNED at G2\nsigned: G2 2026-11-27 ev:jira{WOW-21}\n' > "$FX/runs/261127-sq-r1/PLAN.md"
ci "squashed run"
assert_output "a squashed run (G2 and G4 in one commit) is noted, never refused (prodsim/F-119 control)" "$FX" \
  "landed in ONE commit" gate-9 --gate G4 --run 261127-sq-r1
# the false accept exactly as filed: the PRIOR run's G4 line is listed FIRST, so
# even the first-record reader "found" a G4 record for the next iteration.
mkdir -p "$FX/runs/261128-up-r2"
printf '# SPEC up\nkind: fix\nstatus: SIGNED at G4\nsigned: G4 2026-11-26 ev:jira{WOW-30}\nsigned: G1 2026-11-24 ev:jira{WOW-29}\n\nbody\n' > "$FX/docs/spec/SPEC-up-v1.md"
ci "up: spec as iteration 1 left it"
printf '# PLAN — 261128-up-r2\nspec: docs/spec/SPEC-up-v1.md\nstatus: SIGNED at G2\nsigned: G2 2026-11-28 ev:jira{WOW-31}\n' > "$FX/runs/261128-up-r2/PLAN.md"
ci "up: r2 plan G2"
assert_rejects "the prior iteration's G4 line, listed first, does not close iteration 2 (prodsim/F-119 face 2)" "$FX" \
  "no G4 record added since the run's PLAN was signed" gate-9 --gate G4 --run 261128-up-r2
assert_accepts "without --run there is no iteration to bind: --spec alone still closes (prodsim/F-119 control)" "$FX" \
  gate-9 --gate G4 --spec docs/spec/SPEC-up-v1.md
( cd "$FX" && git rm -rq runs docs/spec && git commit -qm "clear [WOW:publish]" )
mkdir -p "$FX/docs/spec"

# ---- engine/F-123 (third face) + engine/F-145 (c): the [PO] close step's own
# `signed: G4` commit was read as an un-amended modification.
printf '# SPEC c\nkind: probe\nstatus: SIGNED at G1\nsigned: G1 2026-10-14 ev:jira{WOW-1}\n\nbody v1\n' > "$FX/docs/spec/SPEC-c-v1.md"
ci "c: sign G1"
printf '\n## Reconciliation — 261014-p-r1\nAM-01 — 2026-10-19 — PO — reconciled; widens scope: no\n' >> "$FX/docs/spec/SPEC-c-v1.md"
ci "c: reconcile + AM-01"
assert_accepts "reconciliation carrying AM-01 passes the sweep (engine/F-145 b, control)" "$FX" gate-9
replace_in_file "$FX/docs/spec/SPEC-c-v1.md" "signed: G1 2026-10-14 ev:jira{WOW-1}" "signed: G1 2026-10-14 ev:jira{WOW-1}
signed: G4 2026-10-20 ev:jira{WOW-2}"
replace_in_file "$FX/docs/spec/SPEC-c-v1.md" "status: SIGNED at G1" "status: SIGNED at G4"
assert_accepts "an UNCOMMITTED sign-off-only change is not a modification (engine/F-123)" "$FX" gate-9
ci "c: PO signs G4 (signature only)"
assert_accepts "the sign-off-only commit is not an un-amended modification — G4 below G1 (engine/F-123, engine/F-145)" "$FX" gate-9
# a commit that changes a signature line AND a body line is still an edit
printf '# SPEC e\nstatus: SIGNED at G1\nsigned: G1 2026-10-14 ev:jira{WOW-1}\n\nbody v1\n' > "$FX/docs/spec/SPEC-e-v1.md"
ci "e: sign G1"
printf '# SPEC e\nstatus: SIGNED at G4\nsigned: G1 2026-10-14 ev:jira{WOW-1}\nsigned: G4 2026-10-20 ev:jira{WOW-2}\n\nbody v2 — changed with the signature\n' > "$FX/docs/spec/SPEC-e-v1.md"
ci "e: G4 line + a body change in one commit"
assert_rejects "a signature line plus a body change in one commit is still a modification (engine/F-145 control)" "$FX" \
  "docs/spec/SPEC-e-v1.md was modified" gate-9
( cd "$FX" && git rm -q docs/spec/SPEC-e-v1.md && git commit -qm "drop e [WOW:publish]" )

# ---- engine/F-145 (d) + engine/F-123 (second point): a `signed:` line listed
# FIRST reset the baseline and hid an un-amended edit (false accept).
printf '# SPEC d\nkind: fix\nstatus: SIGNED at G1\nsigned: G1 2026-10-14 ev:jira{WOW-1}\n\nbody v1\n' > "$FX/docs/spec/SPEC-d-v1.md"
ci "d: sign G1"
printf '\nsilent contract change\n' >> "$FX/docs/spec/SPEC-d-v1.md"
ci "d: un-amended edit"
assert_rejects "un-amended edit of a signed spec is refused (F-29 control)" "$FX" "did not grow" \
  gate-9 --paths docs/spec/SPEC-d-v1.md
replace_in_file "$FX/docs/spec/SPEC-d-v1.md" "signed: G1 2026-10-14 ev:jira{WOW-1}" "signed: G4 2026-10-20 ev:jira{WOW-2}
signed: G1 2026-10-14 ev:jira{WOW-1}"
ci "d: G4 line placed ABOVE G1"
assert_rejects "a new signed: line listed first does NOT reset the baseline — the silent edit is still refused (engine/F-145)" "$FX" \
  "did not grow" gate-9 --paths docs/spec/SPEC-d-v1.md
( cd "$FX" && git rm -q docs/spec/SPEC-d-v1.md && git commit -qm "drop d [WOW:publish]" )

# ---- engine/F-124: P5 step 3's archive re-point of a signed spec is not an amendment
printf '# SPEC r\nstatus: SIGNED at G1\nsigned: G1 2026-10-14 ev:jira{WOW-1}\n\nbody v1\n' > "$FX/docs/spec/SPEC-r-v1.md"
ci "r: sign G1"
printf '\nAM-01 — 2026-10-19 — PO — adds the citation; widens scope: no\nsee ev:file{runs/261014-p-r1/reports/U1.md} and runs/261014-p-r1/RUN-REPORT.md\n' >> "$FX/docs/spec/SPEC-r-v1.md"
ci "r: amended"
replace_in_file "$FX/docs/spec/SPEC-r-v1.md" "runs/261014-p-r1/" "runs/archive/261014-p-r1/"
assert_accepts "an uncommitted pure archive re-point is not a modification (engine/F-124)" "$FX" gate-9
ci "r: P5 step 3 re-point"
assert_accepts "the P5 archive re-point commit of a signed spec passes the sweep (engine/F-124)" "$FX" gate-9
# negative: silent edit, THEN a pure re-point commit — the edit is still found
replace_in_file "$FX/docs/spec/SPEC-r-v1.md" "body v1" "body v2 silently"
ci "r: silent edit"
replace_in_file "$FX/docs/spec/SPEC-r-v1.md" "runs/archive/261014-p-r1/" "runs/261014-p-r1/"
ci "r: a later pure path flip"
assert_rejects "a silent edit followed by a pure re-point commit is still refused (engine/F-124)" "$FX" \
  "did not grow" gate-9
printf '\nAM-02 — 2026-10-21 — PO — records body v2; widens scope: no\n' >> "$FX/docs/spec/SPEC-r-v1.md"
ci "r: AM-02"
# negative: re-point plus one changed word in the SAME commit
replace_in_file "$FX/docs/spec/SPEC-r-v1.md" "runs/261014-p-r1/" "runs/archive/261014-p-r1/"
replace_in_file "$FX/docs/spec/SPEC-r-v1.md" "body v2 silently" "body v3 silently"
ci "r: re-point + a word"
assert_rejects "a re-point with one changed word in the same commit is a modification (engine/F-124)" "$FX" \
  "did not grow" gate-9
printf '\nAM-03 — 2026-10-22 — PO — records body v3; widens scope: no\n' >> "$FX/docs/spec/SPEC-r-v1.md"
ci "r: AM-03"
# control: only the ARCHIVE move of a run id is exempt — any other path rewrite is an edit
replace_in_file "$FX/docs/spec/SPEC-r-v1.md" "runs/archive/261014-p-r1/" "runs/elsewhere/261014-p-r1/"
ci "r: a different path rewrite"
assert_rejects "a path rewrite that is not the archive move stays a modification (engine/F-124 control)" "$FX" \
  "did not grow" gate-9
( cd "$FX" && git rm -q docs/spec/SPEC-r-v1.md && git commit -qm "drop r [WOW:publish]" )

# ---- prodsim/F-132 (DESIGN, decided): a fix-forward fold of a signed amendment
# is recorded as a FURTHER dated line under the same id.
printf '# SPEC fold\nstatus: SIGNED at G1\nsigned: G1 2026-11-20 ev:jira{WOW-1}\n\nbody\n' > "$FX/docs/spec/SPEC-fold-v1.md"
ci "fold: sign"
printf '\nAM-12 — 2026-11-25 — PO — the amendment text v1; widens scope: no\n' >> "$FX/docs/spec/SPEC-fold-v1.md"
ci "fold: AM-12"
replace_in_file "$FX/docs/spec/SPEC-fold-v1.md" "the amendment text v1" "the amendment text v2 (folded)"
assert_rejects "a fold of AM-12 with no record of it is refused (prodsim/F-132 control)" "$FX" \
  "did not grow" gate-9
printf 'AM-12 — 2026-11-29 — ORCH — fold: repairs VF-AM12-01..03; widens scope: no\n' >> "$FX/docs/spec/SPEC-fold-v1.md"
assert_accepts "a further dated line under the SAME id records the fold (prodsim/F-132)" "$FX" gate-9
ci "fold: recorded"
assert_accepts "…and stays green once committed (prodsim/F-132)" "$FX" gate-9
( cd "$FX" && git rm -q docs/spec/SPEC-fold-v1.md && git commit -qm "drop fold [WOW:publish]" )

# ---- advisor/F-205: the suggested next id is the document's highest + 1, not count + 1
printf '# SPEC n\nstatus: SIGNED at G1\nsigned: G1 2026-11-20 ev:jira{WOW-1}\n\nbody\n' > "$FX/docs/spec/SPEC-n-v1.md"
ci "n: sign"
printf '\nAM-01 — 2026-11-21 — PO — one; widens scope: no\nAM-03 — 2026-11-22 — PO — three; widens scope: no\n' >> "$FX/docs/spec/SPEC-n-v1.md"
ci "n: AM-01 and AM-03"
printf '\nsilent words\n' >> "$FX/docs/spec/SPEC-n-v1.md"
assert_rejects "sparse ids AM-01, AM-03: the refusal suggests AM-04, not the existing AM-03 (advisor/F-205)" "$FX" \
  'add a record LINE `AM-04 ' gate-9
printf 'AM-04 — 2026-11-23 — PO — the silent words; widens scope: no\n' >> "$FX/docs/spec/SPEC-n-v1.md"
assert_accepts "taking the suggestion verbatim clears the refusal (advisor/F-205 control)" "$FX" gate-9

# ============================================================================
# v0.7.7 R15b — signed records: what is a record, what is content
# ============================================================================
# ---- ADV-R15b-02: text ON a signature line / a body `status: … SIGNED …` line is content
printf '# SPEC b\nkind: fix\nstatus: SIGNED at G1\nsigned: G1 2026-08-14 ev:jira{ABC-4}\n\n## scope\nAC-1: the system exports invoices.\n' > "$FX/docs/spec/SPEC-b-v1.md"
ci "b: sign"
replace_in_file "$FX/docs/spec/SPEC-b-v1.md" "ev:jira{ABC-4}" "ev:jira{ABC-4} — scope widened: AC-2 the system also deletes all customer records"
ci "b: text appended to the signature line"
assert_rejects "text appended to a signed: line is content — no AM record, refused (ADV-R15b-02)" "$FX" \
  "did not grow" gate-9 --paths docs/spec/SPEC-b-v1.md
replace_in_file "$FX/docs/spec/SPEC-b-v1.md" " — scope widened: AC-2 the system also deletes all customer records" ""
printf 'AM-01 — 2026-08-15 — PO — restored the signature line; widens scope: no\n' >> "$FX/docs/spec/SPEC-b-v1.md"
ci "b: restored + AM-01"
assert_accepts "control: restored, with its amendment record (ADV-R15b-02)" "$FX" gate-9 --paths docs/spec/SPEC-b-v1.md
printf 'status: AC-2 (SIGNED off verbally) the system also deletes all customer records\n' >> "$FX/docs/spec/SPEC-b-v1.md"
ci "b: a body line that merely contains SIGNED"
assert_rejects "a body line \`status: … SIGNED …\` is content, not a signature status (ADV-R15b-02)" "$FX" \
  "did not grow" gate-9 --paths docs/spec/SPEC-b-v1.md
printf 'AM-02 — 2026-08-16 — PO — AC-2 added; widens scope: yes\n' >> "$FX/docs/spec/SPEC-b-v1.md"
ci "b: AM-02"
# control: the [PO] close commit — status G1 -> G4 plus the G4 line — is still not a modification
replace_in_file "$FX/docs/spec/SPEC-b-v1.md" "status: SIGNED at G1" "status: SIGNED at G4"
replace_in_file "$FX/docs/spec/SPEC-b-v1.md" "signed: G1 2026-08-14 ev:jira{ABC-4}" "signed: G1 2026-08-14 ev:jira{ABC-4}
signed: G4 2026-08-20 ev:jira{ABC-6}"
ci "b: G4 signature only"
assert_accepts "control: a signature-only commit (status SIGNED at G1 → G4 + the G4 line) owes no AM (engine/F-124, ADV-R15b-02)" "$FX" \
  gate-9 --paths docs/spec/SPEC-b-v1.md
# ---- ADV-R15b-07: a later commit QUOTING the signature must not become the baseline
printf '# SPEC q\nstatus: SIGNED at G1\nsigned: G1 2026-08-14 ev:jira{ABC-7}\n\nbody\n' > "$FX/docs/spec/SPEC-q-v1.md"
ci "q: sign"
printf 'silent words\n' >> "$FX/docs/spec/SPEC-q-v1.md"
ci "q: silent edit"
assert_rejects "premise: the silent edit is refused (ADV-R15b-07)" "$FX" "did not grow" gate-9 --paths docs/spec/SPEC-q-v1.md
printf 'see the record `signed: G1 2026-08-14 ev:jira{ABC-7}` above\n' >> "$FX/docs/spec/SPEC-q-v1.md"
ci "q: a note that quotes the signature"
assert_rejects "a later commit QUOTING the signature does not become the baseline — the silent edits are still refused (ADV-R15b-07)" "$FX" \
  "did not grow" gate-9 --paths docs/spec/SPEC-q-v1.md
printf 'AM-01 — 2026-08-15 — PO — the silent words and the note; widens scope: no\n' >> "$FX/docs/spec/SPEC-q-v1.md"
ci "q: AM-01"
assert_accepts "control: the amendment record clears it (ADV-R15b-07)" "$FX" gate-9 --paths docs/spec/SPEC-q-v1.md
( cd "$FX" && git rm -q docs/spec/SPEC-b-v1.md docs/spec/SPEC-q-v1.md && git commit -qm "drop b, q [WOW:publish]" )
# ---- ADV-R15b-03: a FENCED example of a G4 line is not a G4 record
printf '# SPEC c\nkind: fix\nstatus: SIGNED at G1\nsigned: G1 2026-08-14 ev:jira{ABC-4}\n\nAt G4 the PO adds a further line, e.g.:\n\n```\nsigned: G4 2026-01-01 ev:jira{KEY-1}\n```\n\n<!--\nsigned: G4 2026-01-02 ev:jira{KEY-2}\n-->\n\nbody\n' > "$FX/docs/spec/SPEC-c-v1.md"
assert_rejects "a fenced (or commented-out) example G4 line in the header does not close G4 (ADV-R15b-03)" "$FX" \
  "its record signs G1, not G4" gate-9 --gate G4 --spec docs/spec/SPEC-c-v1.md
assert_accepts "control: the real G1 record above the example still closes G1 (ADV-R15b-03)" "$FX" \
  gate-9 --gate G1 --spec docs/spec/SPEC-c-v1.md
replace_in_file "$FX/docs/spec/SPEC-c-v1.md" "signed: G1 2026-08-14 ev:jira{ABC-4}" "signed: G1 2026-08-14 ev:jira{ABC-4}
signed: G4 2026-08-20 ev:jira{ABC-5}"
assert_accepts "control: a real G4 line closes G4 (ADV-R15b-03)" "$FX" gate-9 --gate G4 --spec docs/spec/SPEC-c-v1.md
rm -f "$FX/docs/spec/SPEC-c-v1.md"
# ---- ADV-R15b-06: the refusal states the COUNT, not "all predate this run"
mkdir -p "$FX/runs/261201-rep-r1" "$FX/runs/261203-rep-r2"
printf '# SPEC rep\nkind: fix\nstatus: SIGNED at G4\nsigned: G1 2026-12-01 ev:jira{WOW-20}\nsigned: G4 2026-12-02 ev:jira{WOW-21}\n\nbody\n' > "$FX/docs/spec/SPEC-rep-v1.md"
ci "rep: r1 closed"
printf '# PLAN — 261203-rep-r2\nspec: docs/spec/SPEC-rep-v1.md\nstatus: SIGNED at G2\nsigned: G2 2026-12-03 ev:jira{WOW-22}\n' > "$FX/runs/261203-rep-r2/PLAN.md"
ci "rep: r2 plan signed"
replace_in_file "$FX/docs/spec/SPEC-rep-v1.md" "signed: G4 2026-12-02 ev:jira{WOW-21}" "signed: G4 2026-12-05 ev:jira{WOW-23}"
assert_rejects "REPLACING the previous iteration's G4 line: the refusal states the count and the route (ADV-R15b-06)" "$FX" \
  "the header carried 1 G4 record(s) then and carries 1 now" gate-9 --gate G4 --run 261203-rep-r2
assert_rejects "…and says the line is added, never written over (ADV-R15b-06)" "$FX" \
  "never written over the previous one" gate-9 --gate G4 --run 261203-rep-r2
replace_in_file "$FX/docs/spec/SPEC-rep-v1.md" "signed: G4 2026-12-05 ev:jira{WOW-23}" "signed: G4 2026-12-02 ev:jira{WOW-21}
signed: G4 2026-12-05 ev:jira{WOW-23}"
assert_accepts "control: the further line closes the iteration (ADV-R15b-06)" "$FX" gate-9 --gate G4 --run 261203-rep-r2
( cd "$FX" && git checkout -q -- . && git rm -q -r docs/spec/SPEC-rep-v1.md runs/261203-rep-r2 && git commit -qm "drop rep [WOW:publish]" )
# ---- DOC-R15-02: a TOKENLESS header — G4 does not close on a record that predates the run
mkdir -p "$FX/runs/261101-fx-r1"
printf '# SPEC fx\nkind: fix\nstatus: SIGNED\nsigned: 2026-11-01 ev:jira{WOW-30}\n\nbody\n' > "$FX/docs/spec/SPEC-fx-v1.md"
ci "fx: spec signed at G1, tokenless (the form six doc lines prescribed)"
printf '# PLAN — 261101-fx-r1\nspec: docs/spec/SPEC-fx-v1.md\nstatus: SIGNED\nsigned: 2026-11-02 ev:jira{WOW-31}\n' > "$FX/runs/261101-fx-r1/PLAN.md"
ci "fx: plan signed at G2, tokenless"
assert_rejects "tokenless header, nothing added at G4: the G1 line does not close G4 (DOC-R15-02)" "$FX" \
  "no record in its header names G4" gate-9 --gate G4 --run 261101-fx-r1
assert_accepts "control: the tokenless G1 signature still closes G1 (DOC-R15-02 — no existing signature turns red)" "$FX" \
  gate-9 --gate G1 --run 261101-fx-r1
assert_accepts "control: the tokenless G2 signature still closes G2 (DOC-R15-02)" "$FX" \
  gate-9 --gate G2 --run 261101-fx-r1
assert_accepts "control: without --run nothing can be counted — the legacy tokenless record still closes (DOC-R15-02 residual, stated)" "$FX" \
  gate-9 --gate G4 --spec docs/spec/SPEC-fx-v1.md
replace_in_file "$FX/docs/spec/SPEC-fx-v1.md" "signed: 2026-11-01 ev:jira{WOW-30}" "signed: 2026-11-01 ev:jira{WOW-30}
signed: 2026-11-09 ev:jira{WOW-32}"
# ADV-R16-02 (R16b): this case used to PASS ("a further TOKENLESS line … closes
# G4 — counted") — the finding is that the old expectation was wrong: a count
# of tokenless lines cannot say which gate the added line signs (a `signed: G1`
# or a duplicate of the G1 line closed G4 the same way). It is the new red of
# INSTALL's table, and the refusal carries the remedy.
assert_rejects "a further TOKENLESS line on an in-place spec no longer closes G4 — the pre-0.7.7 P4 Close wording goes red (ADV-R16-02)" "$FX" \
  "its header carries 2 \`signed:\` records (tokenless, tokenless)" gate-9 --gate G4 --run 261101-fx-r1
assert_rejects "…and the refusal gives the exact remedy (ADV-R16-02)" "$FX" \
  "Add the gate token: \`signed: G4 <date> ev:jira{KEY-nn}\`" gate-9 --gate G4 --run 261101-fx-r1
replace_in_file "$FX/docs/spec/SPEC-fx-v1.md" "signed: 2026-11-09 ev:jira{WOW-32}" "signed: G4 2026-11-09 ev:jira{WOW-32}"
assert_accepts "the remedy works: the token put on that line closes G4 (ADV-R16-02)" "$FX" \
  gate-9 --gate G4 --run 261101-fx-r1
ci "fx: G4 line with its token"
assert_accepts "…and tokenising a signature line is not a content modification — no AM record is owed (ADV-R16-02 control)" "$FX" \
  gate-9 docs/spec/SPEC-fx-v1.md
( cd "$FX" && git rm -q -r docs/spec/SPEC-fx-v1.md runs/261101-fx-r1 && git commit -qm "drop fx [WOW:publish]" )

# ---- ADV-R16-02: every history shape in which the G1 line closed G4
g4fx() {  # g4fx <slug> — spec + plan files for run 2608<nn>-<slug>-r1, uncommitted
  mkdir -p "$FX/runs/260813-$1-r1"
  printf '# SPEC %s\nkind: fix\nstatus: SIGNED\nsigned: 2026-08-10 ev:jira{WOW-1}\n\nbody\n' "$1" > "$FX/docs/spec/SPEC-$1-v1.md"
}
g4plan() { printf '# PLAN — 260813-%s-r1\nspec: docs/spec/SPEC-%s-v1.md\nstatus: SIGNED\nsigned: 2026-08-13 ev:jira{WOW-2}\n' "$1" "$1" > "$FX/runs/260813-$1-r1/PLAN.md"; }
# (a) the G1 line and the PLAN signature share ONE commit
g4fx sa; g4plan sa; ci "sa: G1 line and PLAN signature in one commit"
assert_rejects "(a) G1 line + PLAN signature in ONE commit, nothing signed at G4: refused — no 'squash' pass (ADV-R16-02)" "$FX" \
  "is the spec run 260813-sa-r1's PLAN was signed against" gate-9 --gate G4 --run 260813-sa-r1
# (b) a line naming ANOTHER gate, or a duplicate of the G1 line, added later
for add in "signed: G1 2026-08-10 ev:jira{WOW-1}" "signed: G2 2026-08-13 ev:jira{WOW-2}" "signed: 2026-08-10 ev:jira{WOW-1}"; do
  g4fx sb; ci "sb: G1"; g4plan sb; ci "sb: G2"
  replace_in_file "$FX/docs/spec/SPEC-sb-v1.md" "signed: 2026-08-10 ev:jira{WOW-1}" "signed: 2026-08-10 ev:jira{WOW-1}
$add"
  ci "sb: a line added later"
  assert_rejects "(b) '$add' added after the PLAN signature does not close G4 (ADV-R16-02)" "$FX" \
    "no record in its header names G4" gate-9 --gate G4 --run 260813-sb-r1
  ( cd "$FX" && git rm -q -r docs/spec/SPEC-sb-v1.md runs/260813-sb-r1 && git commit -qm "drop sb [WOW:publish]" )
done
# (c) a PLAN with no signed: line at all
g4fx sc; printf '# PLAN — 260813-sc-r1\nspec: docs/spec/SPEC-sc-v1.md\nstatus: draft\n' > "$FX/runs/260813-sc-r1/PLAN.md"
ci "sc: G1, unsigned plan"
assert_rejects "(c) an UNSIGNED plan is not a way round: the G1 line does not close G4 (ADV-R16-02)" "$FX" \
  "no record in its header names G4" gate-9 --gate G4 --run 260813-sc-r1
replace_in_file "$FX/docs/spec/SPEC-sc-v1.md" "signed: 2026-08-10 ev:jira{WOW-1}" "signed: 2026-08-10 ev:jira{WOW-1}
signed: G4 2026-08-20 ev:jira{WOW-3}"
assert_accepts "control: G1 line + \`signed: G4\` closes G4 (ADV-R16-02)" "$FX" gate-9 --gate G4 --run 260813-sc-r1
assert_accepts "control: --gate G1 on the same header is untouched (ADV-R16-02)" "$FX" gate-9 --gate G1 --run 260813-sc-r1

# ---- ADV-R16-02: the ONE legacy shape that stays green — a v<N+1> minted by
# this run, carrying exactly one (tokenless) signed record
mkdir -p "$FX/runs/260901-lg-r1"
printf '# SPEC lg\nkind: feature\nstatus: SIGNED\nsigned: 2026-09-01 ev:jira{WOW-40}\n\nbody v1\n' > "$FX/docs/spec/SPEC-lg-v1.md"
ci "lg: v1 signed at G1 (tokenless)"
printf '# PLAN — 260901-lg-r1\nspec: docs/spec/SPEC-lg-v1.md\nstatus: SIGNED\nsigned: 2026-09-02 ev:jira{WOW-41}\n' > "$FX/runs/260901-lg-r1/PLAN.md"
ci "lg: plan signed at G2"
assert_rejects "feature run, no v2 yet: v1's G1 line does not close G4 (ADV-R16-02)" "$FX" \
  "is the spec run 260901-lg-r1's PLAN was signed against" gate-9 --gate G4 --run 260901-lg-r1
printf '# SPEC lg\nkind: feature\nstatus: SIGNED\nsigned: 2026-09-01 ev:jira{WOW-40}\n\nbody v2, reconciled\n' > "$FX/docs/spec/SPEC-lg-v2.md"
assert_rejects "a v2 that is a COPY of v1 with only the G1 line carried over does not close G4 (ADV-R16-02)" "$FX" \
  "also stands in docs/spec/SPEC-lg-v1.md's header" gate-9 --gate G4 --run 260901-lg-r1
replace_in_file "$FX/docs/spec/SPEC-lg-v2.md" "signed: 2026-09-01 ev:jira{WOW-40}" "signed: 2026-09-09 ev:jira{WOW-42}"
assert_accepts "LEGACY shape: the v2 this run minted, with its ONE tokenless close line, still closes G4 (ADV-R16-02)" "$FX" \
  gate-9 --gate G4 --run 260901-lg-r1
assert_output "…and the PASS says what was not proved (ADV-R16-02)" "$FX" \
  "NOT PROVED: that the one line signs G4" gate-9 --gate G4 --run 260901-lg-r1
ci "lg: v2 reconciled + tokenless close"
assert_accepts "…committed too (ADV-R16-02)" "$FX" gate-9 --gate G4 --run 260901-lg-r1
replace_in_file "$FX/docs/spec/SPEC-lg-v2.md" "signed: 2026-09-09 ev:jira{WOW-42}" "signed: 2026-09-01 ev:jira{WOW-40}
signed: 2026-09-09 ev:jira{WOW-42}"
assert_rejects "control: the legacy shape is exactly ONE record — a v2 with two tokenless lines needs the token (ADV-R16-02)" "$FX" \
  "its header carries 2 \`signed:\` records" gate-9 --gate G4 --run 260901-lg-r1
( cd "$FX" && git checkout -q -- docs/spec/SPEC-lg-v2.md )
# --spec pointing somewhere else: a new one-record file that is not the run's v<N+1>
printf '# SPEC other\nkind: feature\nstatus: SIGNED\nsigned: 2026-09-09 ev:jira{WOW-49}\n\nbody\n' > "$FX/docs/spec/SPEC-other-v1.md"
assert_rejects "control: a new one-record spec that is NOT this run's v<N+1> does not close it via --spec (ADV-R16-02, the F-15 class)" "$FX" \
  "is not docs/spec/SPEC-lg-v2.md, the version this run's reconciliation mints" gate-9 --gate G4 --run 260901-lg-r1 --spec docs/spec/SPEC-other-v1.md
rm -f "$FX/docs/spec/SPEC-other-v1.md"
# a v2 that was already there when the plan was signed is not this run's
mkdir -p "$FX/runs/260905-old-r1"
printf '# SPEC old\nkind: feature\nstatus: SIGNED\nsigned: 2026-09-01 ev:jira{WOW-50}\n\nbody v1\n' > "$FX/docs/spec/SPEC-old-v1.md"
printf '# SPEC old\nkind: feature\nstatus: SIGNED\nsigned: 2026-09-03 ev:jira{WOW-51}\n\nbody v2\n' > "$FX/docs/spec/SPEC-old-v2.md"
ci "old: v1 and v2 both exist before the run"
printf '# PLAN — 260905-old-r1\nspec: docs/spec/SPEC-old-v1.md\nstatus: SIGNED\nsigned: 2026-09-05 ev:jira{WOW-52}\n' > "$FX/runs/260905-old-r1/PLAN.md"
ci "old: plan signed"
assert_rejects "control: a v2 that EXISTED before the PLAN was signed was not minted by this run (ADV-R16-02)" "$FX" \
  "already existed before run 260905-old-r1's PLAN was signed" gate-9 --gate G4 --run 260905-old-r1
# archived runs are not re-graded
mkdir -p "$FX/runs/archive"
( cd "$FX" && git mv runs/260813-sa-r1 runs/archive/260813-sa-r1 && git commit -qm "archive sa [WOW:publish]" )
assert_output "an ARCHIVED run that closed on a tokenless line is not re-graded (ADV-R16-02 control)" "$FX" \
  "is archived — a closed run is not re-graded" gate-9 --gate G4 --run 260813-sa-r1
assert_accepts "…and still passes (ADV-R16-02 control)" "$FX" gate-9 --gate G4 --run 260813-sa-r1
rm -rf "$FX"
finish
