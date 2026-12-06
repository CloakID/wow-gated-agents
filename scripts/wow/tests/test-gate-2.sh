#!/usr/bin/env bash
# GATE-2 negative test: a spec naming a REQ id that has no row in REQUIREMENTS.md
# must be rejected, and so must a REQ whose row exists but was never updated in
# the run — "an updated technical-status row" is the check, not "a row exists".
source "$(dirname "$0")/lib.sh"
FIX="$(setup_fixture_repo)"
echo "GATE-2"

mkdir -p "$FIX/docs/spec"
printf '# SPEC\nCovers REQ-001 and REQ-999.\n' > "$FIX/docs/spec/SPEC-x-v1.md"
printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | OPEN |\n' > "$FIX/docs/REQUIREMENTS.md"
assert_rejects "REQ named by spec with no row" "$FIX" "has no row in" gate-2 --spec docs/spec/SPEC-x-v1.md

printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | OPEN |\n| REQ-999 | b | OPEN |\n' \
  > "$FIX/docs/REQUIREMENTS.md"
assert_accepts "all REQs have rows" "$FIX" gate-2 --spec docs/spec/SPEC-x-v1.md

# Phase close, scoped to a run: the rows are committed and untouched since.
mkdir -p "$FIX/runs/260813-x-r1"
printf '# PLAN\nspec: docs/spec/SPEC-x-v1.md\nCovers REQ-001 and REQ-999.\n' \
  > "$FIX/runs/260813-x-r1/PLAN.md"
( cd "$FIX" && git add -A >/dev/null && git commit -qm "reqs [WOW:publish]" )
# F-09 (v0.6.3): the sweep form is a consistency lint — at G2 no work has run
# and an un-updated row is the HONEST state, not a failure.
assert_accepts "sweep form: rows exist, none updated — legal before phase close (F-09)" "$FIX" \
  gate-2 --run 260813-x-r1
assert_rejects "close form: rows exist but none updated in the run" "$FIX" "never updated in run" \
  gate-2 --close --run 260813-x-r1

printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | COMPLETED ev:commit{abc1234} |\n| REQ-999 | b | COMPLETED ev:commit{abc1234} |\n' \
  > "$FIX/docs/REQUIREMENTS.md"
# DEV-R12-06 (R12b): the close form needs the RUN-REPORT it walks — a missing
# one at both paths is refused, never "nothing owed".
assert_rejects "close form with NO RUN-REPORT at either path is refused, not vacuously passed (DEV-R12-06)" "$FIX" \
  "no RUN-REPORT.md for run 260813-x-r1 at its path or the archive rewrite" gate-2 --close --run 260813-x-r1
printf '# RUN-REPORT\nall green\n' > "$FIX/runs/260813-x-r1/RUN-REPORT.md"
assert_accepts "close form: rows updated in the run" "$FIX" gate-2 --close --run 260813-x-r1

# ---- prodsim/F-86 (v0.7.4, R11b: the CLOSE form owns it — ADV-R11-04): G4
# close requires the walk artifact, one row per RUN-REPORT item, first cell = id.
printf '# RUN-REPORT\n\n| id | status | ref |\n|---|---|---|\n| 260813-x-r1.T02 | BLOCKED | PARK-U1-01 |\n| 260813-x-r1.T03 | FAILED | VF-U1-02 |\n| 260813-x-r1.T030 | FAILED | VF-U1-03 |\n\nDEF-plan-01 overlap found.\n' \
  > "$FIX/runs/260813-x-r1/RUN-REPORT.md"
assert_rejects "close with items and NO walk artifact is refused (prodsim/F-86)" "$FIX" \
  "no walk artifact" gate-2 --close --run 260813-x-r1
# v0.7.7 (prodsim/F-127, engine/F-132, engine/F-150): this fixture classified
# its rows `parked` / `defect` / `failed` — status words, not walk classes —
# and so pinned the defect (the class cell was never read). The FIXTURE now
# uses the P4 vocabulary; every expected outcome below is unchanged.
printf '| item | class | disposition |\n|---|---|---|\n| 260813-x-r1.T02 | fix iteration | fold into r2 |\n| DEF-plan-01 | spec-wrong | amend AM-02 |\n| 260813-x-r1.T030 | accept as gap | reconciled |\n' \
  > "$FIX/runs/260813-x-r1/walk-G4.md"
assert_rejects "walk missing T03 is refused — T030 does not satisfy T03 (F-86, ADV-R11-09)" "$FIX" \
  "absent from" gate-2 --close --run 260813-x-r1
printf '| 260813-x-r1.T03 | defer | VF-U1-02 reconciled into v2 |\n' >> "$FIX/runs/260813-x-r1/walk-G4.md"
assert_accepts "every item classified in the walk: close proceeds (F-86 control)" "$FIX" \
  gate-2 --close --run 260813-x-r1
assert_output "the PASS states the walk subject (DEV-R11-12)" "$FIX" "walk: 4/4" \
  gate-2 --close --run 260813-x-r1
# the sweep form does not demand a walk (P4 step 1 runs before step 2 writes it)
rm -f "$FIX/runs/260813-x-r1/walk-G4.md"
assert_accepts "sweep form never demands a walk artifact (ADV-R11-04 ordering)" "$FIX" \
  gate-2 --run 260813-x-r1
rm -f "$FIX/runs/260813-x-r1/RUN-REPORT.md"
# ---- G-11 (OBL-PKG-07): scope is the GOVERNING spec/plan, never widened -----
# Pre-fix, gate_2 walked every .md under runs/<id>/ and followed spec references
# out to other specs — a HANDOFF pointer to an unsigned draft pulled that
# draft's REQ ids into this run's mandatory set. These cases turn red if the
# old walk comes back (verifier F2: the merged fix was inert-by-test).
printf '# DRAFT SPEC (unsigned)\nCovers REQ-777.\n' > "$FIX/docs/spec/SPEC-foreign-v1.md"
printf 'position: mid-run\npointers: see docs/spec/SPEC-foreign-v1.md for the blocked draft\n' \
  > "$FIX/runs/260813-x-r1/HANDOFF.md"
( cd "$FIX" && git add -A >/dev/null && git commit -qm "handoff [WOW:publish]" ) >/dev/null 2>&1
# fresh working-tree update so "updated in run" holds (different sha than committed)
printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | COMPLETED ev:commit{def5678} |\n| REQ-999 | b | COMPLETED ev:commit{def5678} |\n' \
  > "$FIX/docs/REQUIREMENTS.md"
assert_accepts "HANDOFF pointer to a foreign spec does NOT widen the REQ scope (G-11)" "$FIX" \
  gate-2 --run 260813-x-r1

# Violation control on the same fixture: the GOVERNING spec's own REQ still binds.
printf '# SPEC\nCovers REQ-001, REQ-999 and REQ-555.\n' > "$FIX/docs/spec/SPEC-x-v1.md"
assert_rejects "governing spec's own new REQ still binds (positive control)" "$FIX" "no row in" \
  gate-2 --run 260813-x-r1


# ---- PF-d (pilot #2, v0.6.1): non-REQ requirement id schemes ----------------
# Pre-fix, a repo whose ids are not REQ-nnn produced an empty named-set and the
# empty set was permissive — GATE-2 green, permanently, for the wrong reason.
FIX2="$(setup_fixture_repo)"
mkdir -p "$FIX2/docs" "$FIX2/runs/260101-t-r1"
printf '| id | R | S |\n|---|---|---|\n| PLAT-M3-14 | a | COMPLETED ev:commit{abc1234} |\n' \
  > "$FIX2/docs/REQUIREMENTS.md"
printf '# PLAN\nWork on PLAT-M3-14 only.\n' > "$FIX2/runs/260101-t-r1/PLAN.md"
assert_rejects "unconfigured: id-shaped rows the pattern cannot read fail LOUDLY (PF-d/FR-1)" \
  "$FIX2" "requirement_id" gate-2 --run 260101-t-r1

# Configured via wow.config.json (repo-local truth): the real scheme binds.
printf '{"migrated_from_gsd": false, "requirement_id": "^PLAT-M3-[0-9]{2}$"}\n' \
  > "$FIX2/scripts/wow/wow.config.json"
printf '# PLAN\nWork on PLAT-M3-14 and PLAT-M3-99.\n' > "$FIX2/runs/260101-t-r1/PLAN.md"
assert_rejects "configured scheme: a named id with no row binds" "$FIX2" "has no row in" \
  gate-2 --run 260101-t-r1

# Positive control: named row exists, updated in the run; a backticked id in a
# notes row is a mention, not an unreadable row.
printf '# PLAN\nWork on PLAT-M3-14 only.\n' > "$FIX2/runs/260101-t-r1/PLAN.md"
( cd "$FIX2" && git add -A >/dev/null && git commit -qm "cfg [WOW:publish]" )
printf '| id | R | S |\n|---|---|---|\n| PLAT-M3-14 | a | COMPLETED ev:commit{def5678} |\n| `PLAT-M2-01` | historical, untracked mention | - |\n' \
  > "$FIX2/docs/REQUIREMENTS.md"
assert_accepts "configured scheme: updated row passes; backticked id is a mention (control)" \
  "$FIX2" gate-2 --run 260101-t-r1

# ---- F-17 (v0.6.4): declarations over scan ----------------------------------
FIX3="$(setup_fixture_repo)"
mkdir -p "$FIX3/docs/spec" "$FIX3/runs/260903-d-r1"
# Spec names its rows as a RANGE (the natural form); only the declaration
# enrolls all five.
printf '# SPEC\nrequirements: REQ-101, REQ-102, REQ-103, REQ-104, REQ-105\n\nSection 8 covers REQ-101 ... REQ-105 as a contiguous block.\n' \
  > "$FIX3/docs/spec/SPEC-d-v1.md"
printf '# PLAN\nspec: docs/spec/SPEC-d-v1.md\n' > "$FIX3/runs/260903-d-r1/PLAN.md"
printf '| id | R | S |\n|---|---|---|\n| REQ-101 | a | OPEN |\n| REQ-102 | a | OPEN |\n' \
  > "$FIX3/docs/REQUIREMENTS.md"
assert_rejects "a range enrolls every row it covers, via the declaration (F-17)" "$FIX3" \
  "has no row in" gate-2 --run 260903-d-r1
# ...and prose DISCUSSING an id does not adopt it: REQ-999 below is a mention.
printf '| id | R | S |\n|---|---|---|\n| REQ-101 | a | OPEN |\n| REQ-102 | a | OPEN |\n| REQ-103 | a | OPEN |\n| REQ-104 | a | OPEN |\n| REQ-105 | a | OPEN |\n' \
  > "$FIX3/docs/REQUIREMENTS.md"
printf '# PLAN\nspec: docs/spec/SPEC-d-v1.md\n\nNote: an earlier defect involved REQ-999, discussed here for the record.\n' \
  > "$FIX3/runs/260903-d-r1/PLAN.md"
assert_accepts "prose mention does not adopt an id when declarations exist (F-17)" "$FIX3" \
  gate-2 --run 260903-d-r1

# ---- F-36 (v0.6.4): a named run resolving to nothing is UNGRADED, red -------
assert_rejects "ghost run id reports ungraded, never passed (F-36)" "$FIX3" "UNGRADED" \
  gate-2 --run 260999-ghost-r9
# ...and an ARCHIVED run resolves its plan from the archive.
mkdir -p "$FIX3/runs/archive/260901-old-r1"
printf '# PLAN\nspec: docs/spec/SPEC-d-v1.md\n' > "$FIX3/runs/archive/260901-old-r1/PLAN.md"
assert_accepts "archived run resolves its governing plan from the archive (F-36)" "$FIX3" \
  gate-2 --run 260901-old-r1
# ---- platform/F-100 + prodsim/F-90 (v0.7.5): `requirements: none` is the EMPTY set
FIX5="$(setup_fixture_repo)"
mkdir -p "$FIX5/docs/spec" "$FIX5/runs/260929-aud-r1"
printf '# SPEC\nrequirements: none — an audit delivers findings, not product capability\n\nBackground: the migration row REQ-101 no longer stands in the way.\n' \
  > "$FIX5/docs/spec/SPEC-aud-v1.md"
printf '# PLAN\nspec: docs/spec/SPEC-aud-v1.md\n' > "$FIX5/runs/260929-aud-r1/PLAN.md"
printf '| id | R | S |\n|---|---|---|\n| REQ-101 | a | OPEN |\n' > "$FIX5/docs/REQUIREMENTS.md"
printf '# RUN-REPORT\nnothing failed\n' > "$FIX5/runs/260929-aud-r1/RUN-REPORT.md"
( cd "$FIX5" && git add -A >/dev/null && git commit -qm "aud [WOW:publish]" )
assert_accepts "requirements: none declares the EMPTY set — a background mention enrolls nothing, even at --close (platform/F-100, prodsim/F-90)" \
  "$FIX5" gate-2 --close --run 260929-aud-r1
assert_output "the empty declaration is reported as DECLARED and graded, not vacuous (F-100/F-83, ADV-R12-16)" "$FIX5" \
  "subject: 0 requirement row(s) — a declared empty set, graded as such" gate-2 --run 260929-aud-r1
printf '# SPEC\nrequirements: none — an audit; REQ-101 is background only\n' > "$FIX5/docs/spec/SPEC-aud-v1.md"
assert_output "an id mentioned in the sentinel's <why> is NOT declared (DEV-R12-05)" "$FIX5" \
  "— 0 id(s)" gate-2 --run 260929-aud-r1
printf '# SPEC\nrequirements: [] — an audit\n' > "$FIX5/docs/spec/SPEC-aud-v1.md"
assert_accepts "the [] sentinel matches (ADV-R12-04)" "$FIX5" gate-2 --run 260929-aud-r1
printf '# SPEC\nrequirements: none — an audit delivers findings, not product capability\n\nBackground: the migration row REQ-101 no longer stands in the way.\n' \
  > "$FIX5/docs/spec/SPEC-aud-v1.md"
printf '# SPEC\nrequirements: nonne — typo\n\nBackground: REQ-101.\n' > "$FIX5/docs/spec/SPEC-aud-v1.md"
assert_rejects "an id-less declaration that is not the sentinel is refused loudly (F-90: a typo is never read as none)" \
  "$FIX5" "not the empty-set sentinel" gate-2 --run 260929-aud-r1
printf '# SPEC\nBackground: REQ-101.\n' > "$FIX5/docs/spec/SPEC-aud-v1.md"
assert_output "with NO declaration line the text scan still applies (F-90 control)" "$FIX5" \
  "TEXT SCAN" gate-2 --run 260929-aud-r1
assert_output "a PASS over named rows states its subject count (platform/F-83)" "$FIX5" \
  "subject: 1 requirement row(s)" gate-2 --run 260929-aud-r1
# ---- platform/F-98 (v0.7.5): the walk enrols DEF-plan ids from ROWS, not tokens
FIX6="$(setup_fixture_repo)"
mkdir -p "$FIX6/docs/spec" "$FIX6/runs/260920-walk-r1"
printf '# SPEC\nrequirements: none — audit\n' > "$FIX6/docs/spec/SPEC-w-v1.md"
printf '# PLAN\nspec: docs/spec/SPEC-w-v1.md\n' > "$FIX6/runs/260920-walk-r1/PLAN.md"
printf '| id | R | S |\n|---|---|---|\n' > "$FIX6/docs/REQUIREMENTS.md"
printf '# RUN-REPORT\n\n| id | status | ev |\n|---|---|---|\n| 260920-walk-r1.T09 | COMPLETED | amended below (DEF-plan-01) ev:commit{abc1234} |\n| DEF-plan-01 … DEF-plan-05 | COMPLETED | repaired at G2a ev:commit{abc1234} |\n' \
  > "$FIX6/runs/260920-walk-r1/RUN-REPORT.md"
( cd "$FIX6" && git add -A >/dev/null && git commit -qm "w [WOW:publish]" )
assert_output "DEF-plan ids in COMPLETED rows are not walk items (platform/F-98)" "$FIX6" \
  "walk: 0 failed/blocked/parked/defect items" gate-2 --close --run 260920-walk-r1
printf '# RUN-REPORT\n\n| id | status | ev |\n|---|---|---|\n| DEF-plan-01 … DEF-plan-03 | FAILED | still open |\n' \
  > "$FIX6/runs/260920-walk-r1/RUN-REPORT.md"
assert_rejects "a FAILED range enrols every id it covers (F-98 fix 2)" "$FIX6" \
  "3 failed/blocked/parked/defect item(s) (DEF-plan-01, DEF-plan-02, DEF-plan-03)" gate-2 --close --run 260920-walk-r1
printf '# RUN-REPORT\n\nProse: DEF-plan-07 was noticed and has no row yet.\n' > "$FIX6/runs/260920-walk-r1/RUN-REPORT.md"
assert_rejects "a DEF-plan id with NO row anywhere is still enrolled from prose (F-98 fail-safe)" "$FIX6" \
  "DEF-plan-07" gate-2 --close --run 260920-walk-r1
printf '| item | class | disposition |\n|---|---|---|\n| DEF-plan-07 | resolved-in-run | fixed before wave 1 |\n' > "$FIX6/runs/260920-walk-r1/walk-G4.md"
assert_rejects "a resolved-in-run walk row WITHOUT an ev: citation is refused (F-98 fix 3)" "$FIX6" \
  "resolved-in-run\` carry no ev: citation: DEF-plan-07" gate-2 --close --run 260920-walk-r1
printf '| item | class | disposition |\n|---|---|---|\n| DEF-plan-07 | resolved-in-run | fixed before wave 1 ev:commit{abc1234} |\n' > "$FIX6/runs/260920-walk-r1/walk-G4.md"
assert_accepts "a resolved-in-run walk row WITH a citation closes (F-98 control)" "$FIX6" \
  gate-2 --close --run 260920-walk-r1
# ---- R12b: DEV-R12-06 — the close form reads an ARCHIVED run's RUN-REPORT and walk
mkdir -p "$FIX6/runs/archive"
( cd "$FIX6" && mv runs/260920-walk-r1 runs/archive/260920-walk-r1 && rm -f runs/archive/260920-walk-r1/walk-G4.md )
assert_rejects "an archived run with walk items and no walk is still refused at --close (DEV-R12-06)" "$FIX6" \
  "no walk artifact" gate-2 --close --run 260920-walk-r1
printf '| item | class | disposition |\n|---|---|---|\n| DEF-plan-07 | resolved-in-run | fixed ev:commit{abc1234} |\n' > "$FIX6/runs/archive/260920-walk-r1/walk-G4.md"
assert_accepts "the archived walk satisfies the archived RUN-REPORT (DEV-R12-06 control)" "$FIX6" gate-2 --close --run 260920-walk-r1
# ---- R12b: DEV-R12-18 — a `## defects` row with status OPEN is a walk item
( cd "$FIX6" && mv runs/archive/260920-walk-r1 runs/260920-walk-r1 && rm -f runs/260920-walk-r1/walk-G4.md )
printf '# RUN-REPORT\n\n## defects\n| id | what | status |\n|---|---|---|\n| DEF-plan-01 | overlap | OPEN |\n' > "$FIX6/runs/260920-walk-r1/RUN-REPORT.md"
assert_rejects "an OPEN defect row is a walk item (DEV-R12-18)" "$FIX6" "DEF-plan-01" gate-2 --close --run 260920-walk-r1
# ============================================================================
# v0.7.7 — the close form: what the run touched, and the walk's class cells
# ============================================================================
# ---- engine/F-144: a COMMITTED REQUIREMENTS update with HEAD on the run base
FIX7="$(setup_fixture_repo)"
mkdir -p "$FIX7/docs/spec" "$FIX7/runs/260813-x-r1"
printf '# SPEC\nrequirements: REQ-001\n' > "$FIX7/docs/spec/SPEC-x-v1.md"
printf '# PLAN\nspec: docs/spec/SPEC-x-v1.md\n' > "$FIX7/runs/260813-x-r1/PLAN.md"
printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | OPEN |\n' > "$FIX7/docs/REQUIREMENTS.md"
printf '# RUN-REPORT\nall green\n' > "$FIX7/runs/260813-x-r1/RUN-REPORT.md"
( cd "$FIX7" && git add -A >/dev/null && git commit -qm "registry before the run [WOW:publish]" \
  && git checkout -q -b wow/260813-x-r1/base )
# another run's commit touches the row first, on the base branch
printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | OPEN — noted by another run |\n' > "$FIX7/docs/REQUIREMENTS.md"
( cd "$FIX7" && git add -A >/dev/null && git commit -qm "other run [T:260813-y-r1]" )
assert_rejects "HEAD = base, the row last touched by ANOTHER run's commit: still never updated (engine/F-144 non-vacuity)" "$FIX7" \
  "never updated in run 260813-x-r1" gate-2 --close --run 260813-x-r1
# r1 vs r10: a commit of run …-r10 is not a commit of run …-r1
printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | OPEN — noted by r10 |\n' > "$FIX7/docs/REQUIREMENTS.md"
( cd "$FIX7" && git add -A >/dev/null && git commit -qm "tenth iteration [T:260813-x-r10]" )
assert_rejects "a …-r10 commit does not discharge run …-r1 — the run id is matched bounded (engine/F-144)" "$FIX7" \
  "never updated in run 260813-x-r1" gate-2 --close --run 260813-x-r1
( cd "$FIX7" && git checkout -q --detach && git branch -q -D wow/260813-x-r1/base )
assert_rejects "…nor through the no-base-ref fallback, which used a bare substring (engine/F-144)" "$FIX7" \
  "never updated in run 260813-x-r1" gate-2 --close --run 260813-x-r1
( cd "$FIX7" && git checkout -q -b wow/260813-x-r1/base )
# the run's own commit, made ON the base branch (P3: the ORCH commits there)
printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | COMPLETED ev:commit{abc1234} |\n' > "$FIX7/docs/REQUIREMENTS.md"
( cd "$FIX7" && git add -A >/dev/null && git commit -qm "P4: requirements [T:260813-x-r1]" )
assert_output "HEAD = wow/<run>/base: the committed row update is seen (engine/F-144)" "$FIX7" \
  "1 row(s) updated in this run" gate-2 --close --run 260813-x-r1
assert_accepts "…and P4 step 4's documented command closes (engine/F-144)" "$FIX7" \
  gate-2 --close --run 260813-x-r1
# control: the ordinary shape — HEAD ahead of a frozen base — still reads the diff
FIX7b="$(setup_fixture_repo)"
mkdir -p "$FIX7b/docs/spec" "$FIX7b/runs/260813-x-r1"
printf '# SPEC\nrequirements: REQ-001\n' > "$FIX7b/docs/spec/SPEC-x-v1.md"
printf '# PLAN\nspec: docs/spec/SPEC-x-v1.md\n' > "$FIX7b/runs/260813-x-r1/PLAN.md"
printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | OPEN |\n' > "$FIX7b/docs/REQUIREMENTS.md"
printf '# RUN-REPORT\nall green\n' > "$FIX7b/runs/260813-x-r1/RUN-REPORT.md"
( cd "$FIX7b" && git add -A >/dev/null && git commit -qm "plan [WOW:publish]" \
  && git branch -q wow/260813-x-r1/base && git checkout -q -b wow/260813-x-r1/int )
printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | a | COMPLETED ev:commit{abc1234} |\n' > "$FIX7b/docs/REQUIREMENTS.md"
( cd "$FIX7b" && git add -A >/dev/null && git commit -qm "untagged work on int [WOW:publish]" )
assert_output "HEAD = int ahead of a frozen base: base...HEAD still counts (engine/F-144 control)" "$FIX7b" \
  "1 row(s) updated in this run" gate-2 --close --run 260813-x-r1
rm -rf "$FIX7" "$FIX7b"

# ---- frisbii/F-15: mentioning an id on an added line does not discharge its row
FIX8="$(setup_fixture_repo)"
mkdir -p "$FIX8/docs/spec" "$FIX8/runs/260813-x-r1"
printf '# SPEC\nrequirements: REQ-043, REQ-044, REQ-058\n' > "$FIX8/docs/spec/SPEC-x-v1.md"
printf '# PLAN\nspec: docs/spec/SPEC-x-v1.md\n' > "$FIX8/runs/260813-x-r1/PLAN.md"
printf '| REQ | R | S |\n|---|---|---|\n| REQ-043 | a | OPEN |\n| REQ-044 | b | OPEN |\n| REQ-058 | c | OPEN |\n' > "$FIX8/docs/REQUIREMENTS.md"
printf '# RUN-REPORT\nall green\n' > "$FIX8/runs/260813-x-r1/RUN-REPORT.md"
( cd "$FIX8" && git add -A >/dev/null && git commit -qm "reqs [WOW:publish]" )
printf '| REQ | R | S |\n|---|---|---|\n| REQ-043 | a | OPEN |\n| REQ-044 | b | OPEN |\n| REQ-058 | c — does not cover `REQ-043` (owned elsewhere) <!-- nor REQ-0441 --> | COMPLETED ev:commit{abc1234} |\n' > "$FIX8/docs/REQUIREMENTS.md"
assert_rejects "only REQ-058's row was edited: a backticked REQ-043 and the substring in REQ-0441 discharge nothing (frisbii/F-15)" "$FIX8" \
  "never updated in run 260813-x-r1 — GATE-2 requires an updated technical-status row at phase close, not merely a row that exists: REQ-043, REQ-044" \
  gate-2 --close --run 260813-x-r1
printf '| REQ | R | S |\n|---|---|---|\n| REQ-043 | a | COMPLETED ev:commit{abc1234} |\n| REQ-044 | b | COMPLETED ev:commit{abc1234} |\n| REQ-058 | c | COMPLETED ev:commit{abc1234} |\n' > "$FIX8/docs/REQUIREMENTS.md"
assert_output "all three rows edited: three rows discharged (frisbii/F-15 control)" "$FIX8" \
  "3 row(s) updated in this run" gate-2 --close --run 260813-x-r1

# ---- prodsim/F-127 (+F-129/F-144/F-145), engine/F-132, engine/F-150: the walk's
# class cell is READ, the count is computed, OPEN defect rows of any id enrol.
W="$FIX8/runs/260813-x-r1"
printf '# RUN-REPORT\n\n| id | status | ref |\n|---|---|---|\n| 260813-x-r1.T49 | PARKED | PARK-U4-01 |\n| 260813-x-r1.T50 | OPEN | not a defect row: outside the defects section |\n\n## defects\n\n| id | status | what |\n|---|---|---|\n| VF-U4-04 | OPEN | overlap |\n| VF-U4-05 | COMPLETED | repaired ev:commit{abc1234} |\n' > "$W/RUN-REPORT.md"
printf '| item | class | disposition |\n|---|---|---|\n| 260813-x-r1.T49 |  |  |\n| VF-U4-04 |  |  |\n' > "$W/walk-G4.md"
assert_rejects "a walk whose class cells are EMPTY is refused — it printed N/N classified (prodsim/F-127, engine/F-132)" "$FIX8" \
  "2 of 2 walk item(s) carry no classification" gate-2 --close --run 260813-x-r1
printf '| item | class | disposition |\n|---|---|---|\n| 260813-x-r1.T49 | TBD |  |\n| VF-U4-04 | banana | x |\n' > "$W/walk-G4.md"
assert_rejects "a placeholder or a word outside the vocabulary is not a class (engine/F-150, prodsim/F-127)" "$FIX8" \
  "not a walk class: 260813-x-r1.T49 (\`TBD\`), VF-U4-04 (\`banana\`)" gate-2 --close --run 260813-x-r1
printf '| item | class | disposition |\n|---|---|---|\n| 260813-x-r1.T49 | **Fix iteration** → r2 | fold |\n| VF-U4-04 |  |  |\n' > "$W/walk-G4.md"
assert_rejects "one classified, one empty: the empty one is named and counted (prodsim/F-129)" "$FIX8" \
  "1 of 2 walk item(s) carry no classification in runs/260813-x-r1/walk-G4.md: VF-U4-04" gate-2 --close --run 260813-x-r1
printf '| item | class | disposition |\n|---|---|---|\n| 260813-x-r1.T49 | **Fix iteration** → r2 | fold |\n| VF-U4-04 | accept as gap | GAPS row |\n' > "$W/walk-G4.md"
assert_accepts "every cell a walk class — spaces for hyphens and decoration are read (prodsim/F-127 control)" "$FIX8" \
  gate-2 --close --run 260813-x-r1
assert_output "the PASS numerator is counted: 2/2, and the non-defect OPEN row and the COMPLETED defect are not items (prodsim/F-144)" "$FIX8" \
  "walk: 2/2 RUN-REPORT item(s) classified" gate-2 --close --run 260813-x-r1
printf '| item | class | disposition |\n|---|---|---|\n| 260813-x-r1.T49 | fix-iteration | fold |\n' > "$W/walk-G4.md"
assert_rejects "an OPEN \`## defects\` row keyed VF-… is a walk item: absent from the walk is refused (prodsim/F-127, prodsim/F-145)" "$FIX8" \
  "1 of 2 walk item(s) absent from runs/260813-x-r1/walk-G4.md: VF-U4-04" gate-2 --close --run 260813-x-r1
rm -f "$W/walk-G4.md"
printf '# RUN-REPORT\n\n## defects\n\n| id | status | what |\n|---|---|---|\n| VF-U4-04 | OPEN | overlap |\n' > "$W/RUN-REPORT.md"
assert_rejects "a run whose ONLY items are OPEN VF defect rows owes a walk (prodsim/F-145)" "$FIX8" \
  "1 failed/blocked/parked/defect item(s) (VF-U4-04) and there is no walk artifact" gate-2 --close --run 260813-x-r1
printf '# RUN-REPORT\n\n## completed\n\n| id | status | what |\n|---|---|---|\n| 260813-x-r1.T50 | OPEN | outside the defects section |\n' > "$W/RUN-REPORT.md"
assert_output "an OPEN row OUTSIDE the defects section is still not a walk item (prodsim/F-145 control)" "$FIX8" \
  "walk: 0 failed/blocked/parked/defect items" gate-2 --close --run 260813-x-r1
# the resolved class is read through the same normaliser: spaces do not dodge the citation
printf '# RUN-REPORT\n\n| id | status | ref |\n|---|---|---|\n| 260813-x-r1.T49 | PARKED | PARK-U4-01 |\n' > "$W/RUN-REPORT.md"
printf '| item | class | disposition |\n|---|---|---|\n| 260813-x-r1.T49 | resolved in run | fixed, trust me |\n' > "$W/walk-G4.md"
assert_rejects "\`resolved in run\` written with spaces still owes its citation (engine/F-150 class)" "$FIX8" \
  "carry no ev: citation: 260813-x-r1.T49" gate-2 --close --run 260813-x-r1
# ARCHIVED run: reported, not re-graded — neither the class cells nor the new enrolment
printf '# RUN-REPORT\n\n| id | status | ref |\n|---|---|---|\n| 260813-x-r1.T49 | PARKED | PARK-U4-01 |\n\n## defects\n\n| id | status | what |\n|---|---|---|\n| VF-U4-04 | OPEN | overlap |\n' > "$W/RUN-REPORT.md"
printf '| item | class | disposition |\n|---|---|---|\n| 260813-x-r1.T49 | parked |  |\n' > "$W/walk-G4.md"
assert_rejects "ACTIVE run with an old-style walk: refused (the archived control's counterpart)" "$FIX8" \
  "absent from" gate-2 --close --run 260813-x-r1
mkdir -p "$FIX8/runs/archive" && mv "$W" "$FIX8/runs/archive/260813-x-r1"
assert_accepts "the SAME walk in an ARCHIVED run is not re-graded (prodsim/F-127 scope)" "$FIX8" \
  gate-2 --close --run 260813-x-r1
assert_output "…and the count is honest about it: 0/1, reported (prodsim/F-127 scope)" "$FIX8" \
  "walk: 0/1 RUN-REPORT item(s) classified in runs/archive/260813-x-r1/walk-G4.md — ARCHIVED run" gate-2 --close --run 260813-x-r1
rm -rf "$FIX8"
# ============================================================================
# v0.7.7 R15b — the close form: whose commit, made when; the walk's readers
# ============================================================================
# ---- ADV-R15b-01: a row the run only REGISTERED at P1 is not an updated row
mk_r15() {  # the P1 → P2 → P3 → P4 shape P1 step 5 / F-10 prescribe; echoes the fixture dir
  local d; d="$(setup_fixture_repo)"
  ( cd "$d" && mkdir -p runs/260813-x-r1 docs/spec \
    && printf '# SPEC\nrequirements: REQ-001\n' > docs/spec/SPEC-x-v1.md \
    && printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | new capability | OPEN |\n' > docs/REQUIREMENTS.md \
    && git add -A >/dev/null && git commit -qm "P1: spec + requirement row [T:260813-x-r1]" \
    && printf '# PLAN\nspec: docs/spec/SPEC-x-v1.md\n' > runs/260813-x-r1/PLAN.md \
    && git add -A >/dev/null && git commit -qm "P2: plan [T:260813-x-r1]" \
    && git branch -q wow/260813-x-r1/base )
  echo "$d"
}
FIX9="$(mk_r15)"
( cd "$FIX9" && git checkout -q -b wow/260813-x-r1/int && echo work > src.txt && git add -A >/dev/null \
  && git commit -qm "work [WOW:publish]" && printf '# RUN-REPORT\nall green\n' > runs/260813-x-r1/RUN-REPORT.md \
  && git add -A >/dev/null && git commit -qm "P4: report [T:260813-x-r1]" )
assert_rejects "shape 1: the row was only ADDED at P1 under the run's own trailer — never updated (ADV-R15b-01; red on v0.7.6, green on the first v0.7.7 build)" "$FIX9" \
  "never updated in run 260813-x-r1" gate-2 --close --run 260813-x-r1
assert_rejects "…and the refusal says what counts (ADV-R15b-01)" "$FIX9" \
  "a row the run REGISTERED at P1, before the plan, is a row that exists" gate-2 --close --run 260813-x-r1
# shape 2: ANOTHER run's commit that mentions this run id edits the row, HEAD on base
( cd "$FIX9" && git checkout -q wow/260813-x-r1/base \
  && printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | new capability | OPEN — seen by y |\n' > docs/REQUIREMENTS.md \
  && git add -A >/dev/null && git commit -q -m "y-run bookkeeping [T:260901-y-r1]" -m "follows up on 260813-x-r1's open row" )
assert_rejects "shape 2: another run's commit that merely MENTIONS this run id is not this run's update (ADV-R15b-01)" "$FIX9" \
  "never updated in run 260813-x-r1" gate-2 --close --run 260813-x-r1
( cd "$FIX9" && printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | new capability | OPEN — a quoted trailer |\n' > docs/REQUIREMENTS.md \
  && git add -A >/dev/null && git commit -q -m "note [WOW:publish]" -m 'the trailer `[T:260813-x-r1]` is quoted here, not carried' )
assert_rejects "…nor is a commit that only QUOTES the run's trailer in backticks (ADV-R15b-01; GATE-1 reads it as a mention)" "$FIX9" \
  "never updated in run 260813-x-r1" gate-2 --close --run 260813-x-r1
# shape 3 (engine/F-144's case, must stay green): the run's own P4 commit, HEAD on base
( cd "$FIX9" && printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | new capability | COMPLETED ev:commit{abc1234} |\n' > docs/REQUIREMENTS.md \
  && git add -A >/dev/null && git commit -qm "P4: requirements [T:260813-x-r1]" \
  && printf '# RUN-REPORT\nall green\n' > runs/260813-x-r1/RUN-REPORT.md && git add -A >/dev/null && git commit -qm "P4: report [T:260813-x-r1]" )
assert_output "shape 3: the run's own commit AFTER its plan, HEAD = wow/<run>/base, discharges the row (engine/F-144 stays green)" "$FIX9" \
  "1 row(s) updated in this run" gate-2 --close --run 260813-x-r1
rm -rf "$FIX9"
# a task-trailer commit ([T:<run>.T01]) is the run's too; a signed PLAN moves the anchor to its G2 commit
FIX9="$(mk_r15)"
( cd "$FIX9" && git checkout -q wow/260813-x-r1/base \
  && printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | new capability | OPEN — plan review note |\n' > docs/REQUIREMENTS.md \
  && git add -A >/dev/null && git commit -qm "plan review [T:260813-x-r1]" \
  && printf '# PLAN\nspec: docs/spec/SPEC-x-v1.md\nstatus: SIGNED at G2\nsigned: G2 2026-08-14 ev:jira{WOW-1}\n' > runs/260813-x-r1/PLAN.md \
  && printf '# RUN-REPORT\nall green\n' > runs/260813-x-r1/RUN-REPORT.md \
  && git add -A >/dev/null && git commit -qm "G2: plan signed [T:260813-x-r1]" )
assert_rejects "a row edit between the plan's creation and its G2 signature is still before execution (ADV-R15b-01)" "$FIX9" \
  "never updated in run 260813-x-r1" gate-2 --close --run 260813-x-r1
( cd "$FIX9" && printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | new capability | COMPLETED ev:commit{abc1234} |\n' > docs/REQUIREMENTS.md \
  && git add -A >/dev/null && git commit -qm "T01 lands the capability [T:260813-x-r1.T01]" )
assert_output "control: a TASK-trailer commit of the run after G2 counts (ADV-R15b-01)" "$FIX9" \
  "1 row(s) updated in this run" gate-2 --close --run 260813-x-r1
rm -rf "$FIX9"

# ---- ADV-R15b-05: prose that BEGINS with a status word is not a status
FIXW="$(setup_fixture_repo)"
W="$FIXW/runs/260813-x-r1"; mkdir -p "$FIXW/docs/spec" "$W"
printf '# SPEC\nrequirements: none — audit\n' > "$FIXW/docs/spec/SPEC-x-v1.md"
printf '# PLAN\nspec: docs/spec/SPEC-x-v1.md\n' > "$W/PLAN.md"
printf '| id | R | S |\n|---|---|---|\n' > "$FIXW/docs/REQUIREMENTS.md"
printf '# RUN-REPORT\n\n## defects\n\n| defect | severity | description | disposition |\n|---|---|---|---|\n| VF-U1-01 | low | Open redirect on /login | FIXED ev:commit{abc1234} |\n' > "$W/RUN-REPORT.md"
assert_output "no status column: a FIXED defect described as 'Open redirect …' is not a walk item (ADV-R15b-05 — a false refusal)" "$FIXW" \
  "walk: 0 failed/blocked/parked/defect items" gate-2 --close --run 260813-x-r1
printf '# RUN-REPORT\n\n## completed\n\n| task | what | outcome |\n|---|---|---|\n| 260813-x-r1.T01 | Failed logins are rate-limited | COMPLETED ev:commit{abc1234} |\n| 260813-x-r1.T02 | Blocked ports list is configurable | COMPLETED ev:commit{abc1234} |\n\n## defects\n\n| id | what | severity |\n|---|---|---|\n| VF-U1-02 | Open-ended retry loop | fixed in T02 |\n' > "$W/RUN-REPORT.md"
assert_output "no status column: 'Failed logins …' / 'Blocked ports …' / 'Open-ended …' descriptions enrol nothing (ADV-R15b-05 class)" "$FIXW" \
  "walk: 0 failed/blocked/parked/defect items" gate-2 --close --run 260813-x-r1
printf '# RUN-REPORT\n\n## defects\n\n| defect | severity | description | disposition |\n|---|---|---|---|\n| VF-U1-01 | low | Open redirect on /login | OPEN |\n| VF-U1-02 | low | retry loop | open — awaiting fix |\n| VF-U1-03 | low | Open redirect on /logout | FIXED ev:commit{abc1234} |\n' > "$W/RUN-REPORT.md"
assert_rejects "control, no status column: a cell that IS the status (OPEN / 'open — awaiting fix') still enrols its row, and only those (ADV-R15b-05)" "$FIXW" \
  "2 failed/blocked/parked/defect item(s) (VF-U1-01, VF-U1-02) and there is no walk artifact" gate-2 --close --run 260813-x-r1
printf '# RUN-REPORT\n\n| task | outcome |\n|---|---|\n| 260813-x-r1.T03 | FAILED ev:cmd{make test} |\n' > "$W/RUN-REPORT.md"
assert_rejects "control, no status column: 'FAILED ev:cmd{…}' (the status in upper case, then its evidence) still enrols (ADV-R15b-05)" "$FIXW" \
  "(260813-x-r1.T03) and there is no walk artifact" gate-2 --close --run 260813-x-r1
printf '# RUN-REPORT\n\n## defects\n\n| id | status | what |\n|---|---|---|\n| VF-U1-04 | FIXED ev:commit{abc1234} | Open redirect on /login |\n| VF-U1-05 | Open (awaiting PO) | overlap |\n' > "$W/RUN-REPORT.md"
assert_rejects "control, FORMATS' table (a status column): the description is never read; a status cell 'Open (awaiting PO)' enrols by prefix as before (ADV-R15b-05)" "$FIXW" \
  "1 failed/blocked/parked/defect item(s) (VF-U1-05) and there is no walk artifact" gate-2 --close --run 260813-x-r1

# ---- DEV-R15-02 (DESIGN, decided — PO veto open): a PO-tier row owes the PO's decision
printf '# RUN-REPORT\n\n## defects\n\n| id | status | what |\n|---|---|---|\n| VF-U1-01 | OPEN | overlap |\n| VF-U1-02 | OPEN | drift |\n' > "$W/RUN-REPORT.md"
walk5() { { printf '| item | class | disposition + basis | tier | overrule |\n|---|---|---|---|---|\n'; cat; } > "$W/walk-G4.md"; }
walk5 <<'WK'
| VF-U1-01 | accept-as-gap | proposed: rule 4 | PO | TBD |
| VF-U1-02 | fix-iteration | proposed: repair in r2 | developer |  |
WK
assert_rejects "a PO-tier row whose overrule cell reads TBD carries no PO decision — the proposal alone does not close (DEV-R15-02)" "$FIXW" \
  "1 of 1 PO-tier walk row(s) in runs/260813-x-r1/walk-G4.md carry no PO decision: VF-U1-01 (\`TBD\`)" gate-2 --close --run 260813-x-r1
walk5 <<'WK'
| VF-U1-01 | accept-as-gap | proposed: rule 4 | **PO** |  |
| VF-U1-02 | fix-iteration | proposed: repair in r2 | developer |  |
WK
assert_rejects "…nor an EMPTY overrule cell on a PO-tier row (DEV-R15-02)" "$FIXW" \
  "VF-U1-01 (\`empty\`)" gate-2 --close --run 260813-x-r1
walk5 <<'WK'
| VF-U1-01 | accept-as-gap | proposed: rule 4 | PO | accept as gap — PO 2026-12-04 |
| VF-U1-02 | fix-iteration | proposed: repair in r2 | developer |  |
WK
assert_output "the PO who agrees writes the same class: closes, and the PASS line says whose classes these are (DEV-R15-02)" "$FIXW" \
  "walk: 2/2 RUN-REPORT item(s) classified in runs/260813-x-r1/walk-G4.md — 1 PO-tier row(s), each carrying the PO's decision" gate-2 --close --run 260813-x-r1
walk5 <<'WK'
| VF-U1-01 | accept-as-gap | proposed: rule 4 | PO | confirmed — PO 2026-12-04 |
| VF-U1-02 | fix-iteration | proposed: repair in r2 | developer |  |
WK
assert_accepts "\`confirmed\` is a decision too (DEV-R15-02)" "$FIXW" gate-2 --close --run 260813-x-r1
walk5 <<'WK'
| VF-U1-01 | defer | proposed: leave for the next run | PO | resolved-in-run — PO: it was fixed, no citation given |
| VF-U1-02 | fix-iteration | proposed: repair in r2 | developer |  |
WK
assert_rejects "a PO overrule TO resolved-in-run owes that class's citation (DEV-R15-02)" "$FIXW" \
  "carry no ev: citation: VF-U1-01" gate-2 --close --run 260813-x-r1
walk5 <<'WK'
| VF-U1-01 | defer | proposed: leave for the next run | PO | resolved-in-run — PO: fixed in ev:commit{abc1234} |
| VF-U1-02 | fix-iteration | proposed: repair in r2 | developer |  |
WK
assert_accepts "control: the cited overrule closes (DEV-R15-02)" "$FIXW" gate-2 --close --run 260813-x-r1
walk5 <<'WK'
| VF-U1-01 | accept-as-gap | proposed: rule 4 | developer | TBD |
| VF-U1-02 | fix-iteration | proposed: repair in r2 | framework |  |
WK
assert_output "control: developer/framework rows stand on the proposal, and the PASS line says no PO decision is recorded (DEV-R15-02)" "$FIXW" \
  "no row is marked PO-tier: the classes are the preparer's/ORCH's proposals" gate-2 --close --run 260813-x-r1
printf '| item | class | disposition |\n|---|---|---|\n| VF-U1-01 | accept-as-gap | gap row filed |\n| VF-U1-02 | fix-iteration | r2 |\n' > "$W/walk-G4.md"
assert_accepts "control: the three-cell walk row of v0.7.6 has no tier column and is not re-graded (DEV-R15-02)" "$FIXW" \
  gate-2 --close --run 260813-x-r1
# ---- ADV-R16-03 (R16b): the PO cell is not a prefix test, and the tier cell is read case-insensitively
po_row() {  # po_row <class> <tier> <decision>
  walk5 <<WK
| VF-U1-01 | $1 | proposed: rule 4 | $2 | $3 |
| VF-U1-02 | fix-iteration | proposed: repair in r2 | developer |  |
WK
}
po_row defer PO 'confirmation pending'
assert_rejects "\`confirmation pending\` is not \`confirmed\`: the confirm word is a whole word (ADV-R16-03)" "$FIXW" \
  "carry no PO decision: VF-U1-01 (\`confirmation pending\`)" gate-2 --close --run 260813-x-r1
po_row defer PO 'confirm with PO — pending'
assert_rejects "\`confirm with PO — pending\` is a to-do, not a decision (ADV-R16-03)" "$FIXW" \
  "carry no PO decision: VF-U1-01" gate-2 --close --run 260813-x-r1
po_row defer PO 'confirmed pending legal review'
assert_rejects "\`confirmed\` followed by anything but a date / by PO / an ev: citation is refused (ADV-R16-03)" "$FIXW" \
  "carry no PO decision: VF-U1-01" gate-2 --close --run 260813-x-r1
po_row fix-iteration PO 'deferred to the PO — not yet decided'
assert_rejects "\`deferred to the PO — not yet decided\` does not state the class \`defer\`: a class is a whole token (ADV-R16-03)" "$FIXW" \
  "carry no PO decision: VF-U1-01 (\`deferred to the PO — not yet d\`)" gate-2 --close --run 260813-x-r1
po_row fix-iteration PO 'deferral is for the next planning round'
assert_rejects "a word that merely BEGINS with a class (\`deferral …\`) states no class (ADV-R16-03)" "$FIXW" \
  "carry no PO decision: VF-U1-01 (\`deferral is for the next plann\`)" gate-2 --close --run 260813-x-r1
po_row fix-iteration PO 'defer? TBD'
assert_rejects "\`defer? TBD\` — a class with a placeholder behind it is a question (ADV-R16-03)" "$FIXW" \
  "carry no PO decision: VF-U1-01" gate-2 --close --run 260813-x-r1
po_row fix-iteration PO 'defer — pending PO'
assert_rejects "…and so is \`defer — pending PO\` (ADV-R16-03)" "$FIXW" \
  "before or after the word is not a decision" gate-2 --close --run 260813-x-r1
for tier in po 'P.O.' 'Product Owner' '**po**'; do
  po_row defer "$tier" 'TBD'
  assert_rejects "a tier cell spelled \`$tier\` is PO-tier: its undecided row is refused (ADV-R16-03)" "$FIXW" \
    "1 of 1 PO-tier walk row(s) in runs/260813-x-r1/walk-G4.md carry no PO decision: VF-U1-01 (\`TBD\`)" gate-2 --close --run 260813-x-r1
done
po_row defer postponed 'TBD'
assert_output "control: a tier word that merely begins with po (\`postponed\`) is not PO-tier (ADV-R16-03)" "$FIXW" \
  "no row is marked PO-tier" gate-2 --close --run 260813-x-r1
for dec in 'confirmed' 'Confirmed 2026-12-04' '**confirmed**' 'confirmed by PO 2026-12-04' 'confirmed — PO, ev:jira{WOW-7}' \
           'fix iteration → r2' 'spec-wrong' 'Accept as gap (OBL-T-12)'; do
  po_row defer po "$dec"
  assert_output "control: \`$dec\` is a decision — a confirmation or an overrule to another class (ADV-R16-03)" "$FIXW" \
    "1 PO-tier row(s), each carrying the PO's decision" gate-2 --close --run 260813-x-r1
done
# (a PARKED task row: an archived run keeps its pre-v0.7.7 population, so the item must be one it always enrolled)
printf '# RUN-REPORT\n\n| id | status | ref |\n|---|---|---|\n| 260813-x-r1.T49 | PARKED | PARK-U4-01 |\n' > "$W/RUN-REPORT.md"
walk5 <<'WK'
| 260813-x-r1.T49 | accept-as-gap | proposed: rule 4 | PO | TBD |
WK
assert_rejects "premise: this walk is refused while the run is ACTIVE (DEV-R15-02)" "$FIXW" \
  "carry no PO decision: 260813-x-r1.T49" gate-2 --close --run 260813-x-r1
mkdir -p "$FIXW/runs/archive" && mv "$W" "$FIXW/runs/archive/260813-x-r1"
assert_accepts "control: an ARCHIVED run's undecided PO row is reported, not re-graded (DEV-R15-02)" "$FIXW" \
  gate-2 --close --run 260813-x-r1
rm -rf "$FIXW"
finish
