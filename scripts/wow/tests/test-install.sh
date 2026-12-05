#!/usr/bin/env bash
# WIRING test — the one the gate tests cannot be.
#
# Every gate had a passing negative test while GATE-7 was in no sweep list,
# GATE-6's area half had no caller, GATE-11 ignored deletions, and hooks were
# written where core.hooksPath meant git would never read them. All of those
# tests called gates.sh directly. This one installs the package into a throwaway
# repo and drives real `git commit`s through the real hooks: it proves the gates
# are CONNECTED, not merely correct.
#
# Skipped when the package root has no install.sh — an installed target repo
# carries the engine and the tests, not the installer.
source "$(dirname "$0")/lib.sh"
echo "INSTALL (wiring)"

# prodsim/F-81 (v0.7.4): if the running bash is older than what install.sh
# needs, say that ONCE instead of reporting 32 unrelated failures.
if [ "${BASH_VERSINFO[0]:-0}" -lt 3 ] || { [ "${BASH_VERSINFO[0]:-0}" -eq 3 ] && [ "${BASH_VERSINFO[1]:-0}" -lt 2 ]; }; then
  echo "  SKIP bash ${BASH_VERSION:-?} is below install.sh's requirement — upgrade bash to run the wiring suite (F-81)"
  finish
fi
INSTALL="$PKG_DIR/install.sh"
# platform/F-82 (v0.7.5): ONE sweep-membership probe, called from both
# branches. F-78's capture-then-match fix landed on the package self-test
# branch only; the installed-target branch — the one every consumer runs —
# kept the pipeline form, and every consumer with a standing red gate was told
# all six sweep gates were "in no sweep". The sweep's exit status is the
# gates' verdict; wiring is read from the captured OUTPUT.
# sweep_membership <repo-dir> <gates.sh path> <formats.json path>
sweep_membership() {
  local repo="$1" gs="$2" fj="$3" cap g
  cap="$( cd "$repo" && "$gs" sweep --p5 2>&1 )" || true
  for g in $(python3 -c "import json;F=json.load(open('$fj'));print(' '.join(F['sweep']['always']+F['sweep']['p5_only']))"); do
    case "$cap" in
      *"$g"*) ok_ "sweep --p5 runs $g" ;;
      *) bad_ "$g is in no sweep — a gate nothing calls is inert" ;;
    esac
  done
}
if [ ! -f "$INSTALL" ]; then
  # Installed target: no installer here, but the question "are this repo's gates
  # actually connected?" is exactly as worth answering. Run the installed hooks
  # directly against fixtures — no commits, no history touched.
  echo "  (installed target: no install.sh — verifying THIS repo's wiring instead)"
  HOOKS="$(git -C "$PKG_DIR" rev-parse --git-path hooks 2>/dev/null)"
  CFG="$(git -C "$PKG_DIR" config --get core.hooksPath 2>/dev/null)"
  [ -n "$CFG" ] && case "$CFG" in /*) HOOKS="$CFG" ;; *) HOOKS="$PKG_DIR/$CFG" ;; esac
  case "$HOOKS" in /*) ;; *) HOOKS="$PKG_DIR/$HOOKS" ;; esac
  ok_()  { echo "  ok   $1"; PASS=$((PASS+1)); }
  bad_() { echo "  FAIL $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/       /'; FAIL=$((FAIL+1)); }
  MSG="$(mktemp)"; trap 'rm -f "$MSG"' EXIT
  for h in commit-msg pre-commit; do
    [ -x "$HOOKS/$h" ] && ok_ "$h hook is installed and executable in $HOOKS" \
      || bad_ "$h hook missing from $HOOKS — git reads that directory, so nothing is enforced"
  done
  printf 'no lane reference here\n' > "$MSG"
  if ( cd "$PKG_DIR" && "$HOOKS/commit-msg" "$MSG" ) >/dev/null 2>&1; then
    bad_ "the installed commit-msg hook accepted a laneless message — GATE-1 is not wired"
  else ok_ "the installed commit-msg hook rejects a laneless message (GATE-1 live)"; fi
  sweep_membership "$PKG_DIR" "$WOW_DIR/gates.sh" "$WOW_DIR/formats.json"
  finish
fi

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
new_target() { # new_target <name> [git-config...]
  local t="$WORK/$1"; mkdir -p "$t"
  ( cd "$t" && git init -q . && git config user.email t@t && git config user.name t \
    && printf '# %s\n\nhouse rules\n' "$1" > CLAUDE.md && printf 'x\n' > app.txt \
    && git add -A && git commit -qm "init" ) >/dev/null 2>&1
  echo "$t"
}
ok_()   { echo "  ok   $1"; PASS=$((PASS+1)); }
bad_()  { echo "  FAIL $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/       /'; FAIL=$((FAIL+1)); }
must_block() { # must_block <label> <dir> <commit-message>
  local out; out="$( cd "$2" && git commit -qm "$3" 2>&1 )"
  if [ $? -eq 0 ]; then bad_ "commit that must be blocked landed: $1" "$out"
  else ok_ "blocked: $1"; fi
}
must_land() {
  local out; out="$( cd "$2" && git commit -qm "$3" 2>&1 )"
  if [ $? -eq 0 ]; then ok_ "landed: $1"; else bad_ "valid commit was blocked: $1" "$out"; fi
}

# ---- 1. the ordinary repo -------------------------------------------------
T="$(new_target plain)"
bash "$INSTALL" "$T" >/dev/null 2>&1 || bad_ "install.sh failed"
printf 'y\n' >> "$T/app.txt"; ( cd "$T" && git add -A )
must_block "laneless commit (GATE-1 via commit-msg hook)" "$T" "no lane reference here"
mkdir -p "$T/runs/quick/260814-real"
# prodsim/F-68 (v0.7.3): the pre-commit hook now RESOLVES ev:commit shas in
# staged runs/ files, so the fixture must cite a sha that exists — which is
# exactly the discipline the arm enforces.
TSHA="$( cd "$T" && git rev-parse --short=7 HEAD )"
printf '## what\nx\n## result\ndone ev:commit{%s}\n' "$TSHA" > "$T/runs/quick/260814-real/NOTE.md"
( cd "$T" && git add -A )
must_land "quick-lane commit with a resolvable ref" "$T" "do a thing [Q:runs/quick/260814-real]"
printf '## what\nx\n## result\ndone ev:commit{beef042}\n' > "$T/runs/quick/260814-real/NOTE.md"
( cd "$T" && git add -A )
must_block "staged run file citing a nonexistent sha (F-68 via pre-commit)" "$T" \
  "cite before commit [Q:runs/quick/260814-real]"
( cd "$T" && git checkout -q -- runs/quick/260814-real/NOTE.md 2>/dev/null || git reset -q )
printf '## what\nx\n## result\ndone ev:commit{%s}\n' "$TSHA" > "$T/runs/quick/260814-real/NOTE.md"
( cd "$T" && git add -A && git commit -qm "restore [Q:runs/quick/260814-real]" >/dev/null 2>&1 )

printf 'See ev:file{docs/gone.md:5}\n' > "$T/docs/note.md"; ( cd "$T" && git add -A )
must_block "staged stale citation (GATE-5 via pre-commit hook)" "$T" "cite [WOW:publish]"
( cd "$T" && git reset -q && rm -f docs/note.md )

# ---- 2. worktrees inherit the hooks (INSTALL.md's claim) ------------------
( cd "$T" && git worktree add -q "$WORK/wt" -b wow/260814-x-r1/U1 ) >/dev/null 2>&1
printf 'z\n' >> "$WORK/wt/app.txt"; ( cd "$WORK/wt" && git add -A )
must_block "laneless commit in a linked worktree" "$WORK/wt" "laneless in a worktree"

# ---- 3. GATE-11 is wired into pre-commit ---------------------------------
python3 - "$T/scripts/wow/wow.config.json" <<'PY'
import json,sys,io
p=sys.argv[1]; c=json.load(open(p)); c["migrated_from_gsd"]=True
io.open(p,"w",encoding="utf-8").write(json.dumps(c,indent=2)+"\n")
PY
mkdir -p "$T/.planning"; printf 'history\n' > "$T/.planning/STATE.md"
( cd "$T" && git add -A )
must_block "commit touching frozen .planning/ (GATE-11 via pre-commit)" "$T" "freeze [WOW:publish]"
( cd "$T" && git reset -q && rm -rf .planning )

# ---- 4. core.hooksPath: the configuration that silently disabled everything
T2="$(new_target hookspath)"
( cd "$T2" && git config core.hooksPath .githooks && mkdir -p .githooks )
bash "$INSTALL" "$T2" >/dev/null 2>&1
printf 'y\n' >> "$T2/app.txt"; ( cd "$T2" && git add -A )
must_block "laneless commit in a core.hooksPath repo" "$T2" "no lane reference here"
if bash "$INSTALL" --check "$T2" >/dev/null 2>&1; then ok_ "--check reports no drift for it"
else bad_ "--check reports drift on a clean core.hooksPath install"; fi

# ---- 5. an existing project hook is preserved, not clobbered --------------
T3="$(new_target existinghook)"
HOOKS3="$( cd "$T3" && git rev-parse --git-path hooks )"
mkdir -p "$T3/$HOOKS3"
printf '#!/bin/sh\necho "project lint ran"\nexit 0\n' > "$T3/$HOOKS3/pre-commit"
chmod +x "$T3/$HOOKS3/pre-commit"
bash "$INSTALL" "$T3" >/dev/null 2>&1
if [ -f "$T3/$HOOKS3/pre-commit.pre-wow" ]; then ok_ "existing pre-commit hook preserved"
else bad_ "existing pre-commit hook was destroyed"; fi
printf 'y\n' >> "$T3/app.txt"; ( cd "$T3" && git add -A )
out3="$( cd "$T3" && git commit -m "chain [WOW:publish]" 2>&1 )"
grep -q "project lint ran" <<<"$out3" \
  && ok_ "the preserved hook still runs" || bad_ "the preserved hook is no longer called" "$out3"

# ---- 6. --check detects drift, including a neutered hook -----------------
printf '\n# tampered\n' >> "$T/scripts/wow/gates.py"
bash "$INSTALL" --check "$T" >/dev/null 2>&1 && bad_ "--check missed an edited engine file" \
  || ok_ "--check detects an edited engine file"
# engine/F-136 (v0.7.7): this fixture step was a PLAIN re-install repairing the
# tampered file — the silent overwrite the finding is about. A plain install
# now refuses a package file modified since install (asserted further down);
# the repair is explicit.
bash "$INSTALL" --force-package "$T" >/dev/null 2>&1
HOOKS="$( cd "$T" && git rev-parse --git-path hooks )"
printf '#!/usr/bin/env bash\n# wow-v2-hook gates.sh\nexit 0\n' > "$T/$HOOKS/commit-msg"
bash "$INSTALL" --check "$T" >/dev/null 2>&1 && bad_ "--check missed a neutered hook" \
  || ok_ "--check detects a hook rewritten to exit 0"
bash "$INSTALL" "$T" >/dev/null 2>&1

# ---- 7. idempotency ------------------------------------------------------
cp -R "$T" "$WORK/snap1"; bash "$INSTALL" "$T" >/dev/null 2>&1
if diff -r -x '.git' "$WORK/snap1" "$T" >/dev/null 2>&1; then ok_ "re-running install.sh changes nothing"
else bad_ "install.sh is not idempotent" "$(diff -r -x '.git' "$WORK/snap1" "$T" | head -5)"; fi

# ---- 7b. blocks-install: the package refuses its own distribution ----------
# (OBL-PKG-11) An open scope-matched blocks-install row in the SOURCE registry
# refuses install with exit 4. Control: a discharged row does not refuse.
PKG2="$WORK/pkg2"; mkdir -p "$PKG2"
( cd "$PKG_DIR" && git ls-files -z 2>/dev/null | tar --null -T - -cf - 2>/dev/null | ( cd "$PKG2" && tar -xf - ) ) \
  || cp -R "$PKG_DIR/." "$PKG2/"
rm -rf "$PKG2/.git"
mkdir -p "$PKG2/docs"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| OBL-T-11 | process_debt | PO | blocks-install (scope: *) | merge | merged | ev:commit{abc1234} |\n' > "$PKG2/docs/GAPS.md"
TB="$(new_target blocked)"
if bash "$PKG2/install.sh" "$TB" >/dev/null 2>&1; then
  bad_ "install proceeded past an open blocks-install row"
else
  rc=$?
  [ "$rc" -eq 4 ] && ok_ "install refused on open blocks-install (exit 4)" \
    || bad_ "install refused but with exit $rc, not the documented 4"
fi
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| ~~OBL-T-11~~ | process_debt | PO | blocks-install (scope: *) | merge | merged | ev:commit{abc1234} discharged ev:commit{def5678} |\n' > "$PKG2/docs/GAPS.md"
bash "$PKG2/install.sh" "$TB" >/dev/null 2>&1 \
  && ok_ "discharged blocks-install row does not refuse (control)" \
  || bad_ "install refused on a DISCHARGED row — nothing could ever ship"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| OBL-T-12 | process_debt | PO | blocks-install (scope: some-other-repo) | merge | merged | ev:commit{abc1234} |\n' > "$PKG2/docs/GAPS.md"
bash "$PKG2/install.sh" "$TB" >/dev/null 2>&1 \
  && ok_ "scope-mismatched blocks-install row does not refuse (control)" \
  || bad_ "install refused on a row scoped to a different repo"

# ---- 7c. an incomplete package refuses to install (review PR-1) -------------
PKG3="$WORK/pkg3"; mkdir -p "$PKG3"
cp -R "$PKG2/." "$PKG3/"
rm -f "$PKG3/docs/process/P2-PLAN.md"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n' > "$PKG3/docs/GAPS.md"
TI="$(new_target incomplete)"
if bash "$PKG3/install.sh" "$TI" >/dev/null 2>&1; then
  bad_ "an incomplete package installed silently (dangling stubs, no playbook)"
else
  rc=$?
  [ "$rc" -eq 5 ] && ok_ "incomplete package refused (exit 5)" \
    || bad_ "incomplete package refused with exit $rc, not the documented 5"
fi
# verifier F1: the refusal must precede ALL writes — a refusal that fires after
# the copy loop leaves dangling stubs and LIVE hooks behind.
if [ -e "$TI/CLAUDE.md.wow" ] || [ -d "$TI/.claude" ] || [ -d "$TI/docs/process" ] \
   || [ -d "$TI/scripts/wow" ] || grep -q wow-v2 "$TI/CLAUDE.md" 2>/dev/null \
   || ls "$(cd "$TI" && git rev-parse --git-path hooks)"/commit-msg >/dev/null 2>&1; then
  bad_ "refusal fired but the target was written anyway (F1: dangling stubs / live hooks)"
else
  ok_ "refused target left untouched (F1: nothing written before the check)"
fi

# verifier F3: the consult mirrors _gap_rows strictness — fail CLOSED, never open.
PKG4="$WORK/pkg4"; mkdir -p "$PKG4"; cp -R "$PKG2/." "$PKG4/"
TC="$(new_target consult)"
printf '| # | Taxonomy | Gap | Owner | Discharge |\n|---|---|---|---|---|\n| G-01 | x | blocks-install (scope: *) | PO | later |\n' > "$PKG4/docs/GAPS.md"
bash "$PKG4/install.sh" "$TC" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 4 ] && ok_ "legacy-shaped registry refuses install (F3 fail-closed, exit $rc)" \
  || bad_ "legacy-shaped registry did not refuse (exit $rc) — fail-open"
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| OBL-T-13 | x | PO | blocks-everything | s | d | ev:commit{abc1234} |\n' > "$PKG4/docs/GAPS.md"
bash "$PKG4/install.sh" "$TC" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 4 ] && ok_ "unknown effect refuses install (F3 closed enum)" \
  || bad_ "unknown effect did not refuse (exit $rc) — the silent downgrade returns"
rm -f "$PKG4/docs/GAPS.md"
bash "$PKG4/install.sh" "$TC" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 4 ] && ok_ "absent package registry refuses install (F3 subject-absent)" \
  || bad_ "absent registry did not refuse (exit $rc)"
# OBL-PKG-11 stated control: an advisory row must NOT refuse.
printf '| id | tag | owner | effect | successor | discharge | ev |\n|---|---|---|---|---|---|---|\n| OBL-T-14 | x | PO | advisory | s | d | ev:commit{abc1234} |\n' > "$PKG4/docs/GAPS.md"
bash "$PKG4/install.sh" "$TC" >/dev/null 2>&1 \
  && ok_ "advisory row does not refuse (OBL-PKG-11 control)" \
  || bad_ "advisory row refused the install — the consult is an off switch"

# ---- 8. every gate is reachable from a documented command ----------------
# grep must read to EOF (no -q on a live pipeline): under lib.sh's pipefail,
# `| grep -q` closes the pipe at first match, gates.sh dies of SIGPIPE, and the
# pipeline FAILS despite the match — a buffering race that passes on one
# machine and fails on another (TF-01, found in the engine-v0.5.x session).
# platform/F-78 (v0.7.4): under pipefail the sweep's own exit status failed
# this pipeline whatever grep found — in any repo carrying a red gate, all six
# sweep gates were reported unwired, and the operator learns the wiring test
# is noise. Capture first, then match: the gates' verdicts cannot masquerade
# as their wiring.
sweep_membership "$T" "./scripts/wow/gates.sh" "$T/scripts/wow/formats.json"
# platform/F-82 guard: the construct is greppable, so its recurrence is cheap
# to prevent — no `gates.sh sweep` may sit on the left of a pipe anywhere in
# the test suite (the sweep's exit status would fail the pipeline under
# pipefail whatever the right side found).
if grep -rnE 'gates\.sh" sweep[^|]*\|[^|]|gates\.sh sweep[^|]*\|[^|]' "$WOW_DIR/tests/"*.sh | grep -v 'sweep_membership\|^.*#' >/dev/null; then
  bad_ "a test pipes 'gates.sh sweep' into another command — under pipefail the sweep's verdict masquerades as its wiring (platform/F-82)" \
       "$(grep -rnE 'gates\.sh" sweep[^|]*\|[^|]|gates\.sh sweep[^|]*\|[^|]' "$WOW_DIR/tests/"*.sh | grep -v 'sweep_membership\|^.*#')"
else
  ok_ "no test pipes 'gates.sh sweep' into grep — wiring is read from captured output (platform/F-82)"
fi
# F-78 non-vacuity: with a RED gate in the repo, wiring must still read wired.
mkdir -p "$T/runs/quick"
printf -- '- [ ] transition ABC-9 to Done\n' > "$T/runs/quick/jira-queue.md"
RED_CAP="$( cd "$T" && ./scripts/wow/gates.sh sweep --p5 2>&1 )" && \
  bad_ "planted violation did not turn the sweep red (F-78 fixture inert)" || true
case "$RED_CAP" in
  *gate-3*) ok_ "a red sweep still reports every member as wired (platform/F-78)" ;;
  *) bad_ "red sweep hid gate wiring again (platform/F-78)" ;;
esac
rm -f "$T/runs/quick/jira-queue.md"
printf -- '- [ ] transition ABC-1 to Done\n' > "$T/runs/quick/jira-queue.md"
( cd "$T" && ./scripts/wow/gates.sh sweep --p5 >/dev/null 2>&1 ) \
  && bad_ "GATE-7 did not block the P5 sweep on an unresolved jira-queue" \
  || ok_ "GATE-7 blocks the P5 sweep (the check P5 actually runs)"
rm -f "$T/runs/quick/jira-queue.md"

# ---- GATE-14 wiring (v0.6.4): the pre-commit hook refuses staged PII --------
mkdir -p "$T/runs/260903-w-r1/evidence"
printf '{"email": "jane@example.net"}\n' > "$T/runs/260903-w-r1/evidence/cap.json"
( cd "$T" && git add -A )
must_block "staged evidence with populated email (GATE-14 via pre-commit hook)" "$T" \
  "capture [T:260903-w-r1]"
printf 'pii-ok: PO D-9, synthetic tenant\n{"email": "jane@example.net"}\n' \
  > "$T/runs/260903-w-r1/evidence/cap.json"
( cd "$T" && git add -A )
must_land "pii-ok capture lands through the same hook (control)" "$T" \
  "capture [T:260903-w-r1]"

# ---- F-33/F-34 (v0.6.4): audit triggers derive from the durable home --------
mkdir -p "$T/runs/260903-a-r1"
ATSHA="$( cd "$T" && git rev-parse --short=7 HEAD 2>/dev/null || echo 0000000 )"
# prodsim/F-74 (v0.7.3): the rows use the NATURAL authoring form — metric
# name beside the id, verdict beside the number — which the old pattern
# refused while the deriver said 'not recorded' about a recorded table.
# prodsim/F-75: the prose sentence explaining what AT-3 counts must NOT
# count as a blocked task; only the two table rows do.
printf '# RUN-REPORT\n\nAT-3 sums rows whose status cell is the blocked one; writing the word BLOCKED in prose must not move it.\n\n## audit triggers\n\n```sh\n# how these were counted (ADV-R10-03: a fenced comment must not end the section)\ngrep -c BLOCKED reports/*.md\n```\n\n| AT-1 mocks/fixtures committed, excluding controls | 4 — threshold >3, HIT | ev:commit{%s} |\n| AT-2 remediation cycles | 2 | ev:commit{%s} |\n| AT-5 ac_passed_for_wrong_reason (PO ruling at G4) | 1 | ev:commit{%s} |\n\n## completed\n| id | status | ref |\n|---|---|---|\n| T01 | BLOCKED | PARK-U1-01 |\n| T02 | BLOCKED | PARK-U1-02 |\n' "$ATSHA" "$ATSHA" "$ATSHA" \
  > "$T/runs/260903-a-r1/RUN-REPORT.md"
AT_OUT="$(cd "$T" && node scripts/wow/status.mjs --json --run 260903-a-r1 | python3 -c "import json,sys; a=json.load(sys.stdin)['auditTriggers']; print(a['AT-1']['value'], a['AT-2']['value'], a['AT-3']['value'], a['AT-5']['value'])")"
if [ "$AT_OUT" = "4 2 2 1" ]; then
  echo "  ok   AT-1/AT-2 read from RUN-REPORT; AT-3 scoped; AT-5 PO ruling read back (F-33/F-34/F-87e)"; PASS=$((PASS+1))
else
  echo "  FAIL audit triggers misderived (got '$AT_OUT', want '4 2 2 1')"; FAIL=$((FAIL+1))
fi
rm -rf "$T/runs/260903-a-r1"

# ---- prodsim/F-115 + F-118 (v0.7.7): status.mjs read the id families with a
# two-digit tail and no boundary — three three-digit ids sharing a prefix
# counted as ONE — and counted another run's CV ids as this run's.
mkdir -p "$T/runs/260816-ids-r1"
printf '# RUN-REPORT\n\nCV-260816-ids-r1-U4-100: a\nCV-260816-ids-r1-U4-101: b\nCV-260816-ids-r1-U4-109: c\nquoted: CV-260701-other-r2-U1-01\nPARK-U4-100 PARK-U4-101 VF-U4-100 VF-U4-105 VF-AM100-01 DEV-U4-100 DEV-U4-109 DEV-U4-10\n' \
  > "$T/runs/260816-ids-r1/RUN-REPORT.md"
IDS_OUT="$(cd "$T" && node scripts/wow/status.mjs --json | python3 -c "import json,sys; r=[x for x in json.load(sys.stdin)['runs'] if x['id']=='260816-ids-r1'][0]['ids']; print(r['cannot_validate'], r['park'], r['verifier_finding'], r['deviation'])")"
if [ "$IDS_OUT" = "3 2 3 3" ]; then
  echo "  ok   status.mjs counts three-digit ids whole and only this run's CVs (prodsim/F-115, prodsim/F-118)"; PASS=$((PASS+1))
else
  echo "  FAIL status.mjs id counts: got '$IDS_OUT', want '3 2 3 3' (prodsim/F-115, prodsim/F-118)"; FAIL=$((FAIL+1))
fi
IDS_TXT="$(cd "$T" && node scripts/wow/status.mjs 2>&1)"
case "$IDS_TXT" in
  *"distinct ids MENTIONED in RUN-REPORT + HANDOFF"*) echo "  ok   status.mjs says its id figures are mentions, not records (prodsim/F-115)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL status.mjs id line carries no mentions-not-records label (prodsim/F-115)"; FAIL=$((FAIL+1)) ;;
esac
rm -rf "$T/runs/260816-ids-r1"
# ---- HANDOFF count (v0.6.2, frisbii off-by-one) -----------------------------
# split('\n') counted the trailing newline: 80 meant 79, and five commits in
# pilot #1 trimmed a file that was already right. Count as wc -l does.
# ($T is the installed fixture repo from the cases above.)
mkdir -p "$T/runs/260824-h-r1"
{ printf '## position\nhere\n'; for i in $(seq 3 80); do printf 'line %s\n' "$i"; done; } \
  > "$T/runs/260824-h-r1/HANDOFF.md"
LINES="$(wc -l < "$T/runs/260824-h-r1/HANDOFF.md" | tr -d ' ')"
OVER="$(cd "$T" && node scripts/wow/status.mjs --json | python3 -c "import json,sys; r=[x for x in json.load(sys.stdin)['runs'] if x['id']=='260824-h-r1'][0]; print(r['handoffOverLimit'], r['handoffLines'])")"
if [ "$LINES" = "80" ] && [ "$OVER" = "False 80" ]; then
  echo "  ok   handoff at exactly 80 lines is AT the limit, not over"; PASS=$((PASS+1))
else
  echo "  FAIL 80-line handoff misreported (wc=$LINES, status='$OVER')"; FAIL=$((FAIL+1))
fi
printf 'line 81\n' >> "$T/runs/260824-h-r1/HANDOFF.md"
OVER="$(cd "$T" && node scripts/wow/status.mjs --json | python3 -c "import json,sys; r=[x for x in json.load(sys.stdin)['runs'] if x['id']=='260824-h-r1'][0]; print(r['handoffOverLimit'], r['handoffLines'])")"
if [ "$OVER" = "True 81" ]; then
  echo "  ok   81 lines is over the limit (a counter that rejects everything is ruled out)"; PASS=$((PASS+1))
else
  echo "  FAIL 81-line handoff misreported (status='$OVER')"; FAIL=$((FAIL+1))
fi
rm -rf "$T/runs/260824-h-r1"

# ---- F-06 (v0.6.3): permissions policy is seeded once, then repo-owned ------
POL="scripts/wow/permissions-policy.json"
if [ -f "$T/$POL" ]; then
  printf '{"permissions":{"allow":["Bash(kubectl get:*)"],"deny":[]}}\n' > "$T/$POL"
  # capture first, grep second: --check exits 1 on ANY drift, and under
  # pipefail that fails the pipeline exactly when grep matches (TF-01's cousin
  # — this assertion was inverted-vacuous until a mutation run caught it).
  CHK_OUT="$( cd "$PKG_DIR" && bash install.sh --check "$T" 2>&1 )" || true
  if printf '%s' "$CHK_OUT" | grep "DRIFTED.*permissions-policy" >/dev/null; then
    echo "  FAIL the repo's own policy reported as DRIFTED (F-06: next upgrade would wipe it)"; FAIL=$((FAIL+1))
  else
    echo "  ok   repo-edited policy is not drift (F-06)"; PASS=$((PASS+1))
  fi
  ( cd "$PKG_DIR" && bash install.sh "$T" >/dev/null 2>&1 )
  if grep -q kubectl "$T/$POL"; then
    echo "  ok   re-install does not overwrite the repo's policy (F-06)"; PASS=$((PASS+1))
  else
    echo "  FAIL re-install overwrote the repo-owned policy (F-06)"; FAIL=$((FAIL+1))
  fi
else
  echo "  FAIL $POL was never seeded into the target"; FAIL=$((FAIL+1))
fi
# ---- ADV-R9-02/12 + DEV-R9-09 (v0.7.3 R9): the deriver's own parsing --------
# (a) a status row WITHOUT a trailing pipe (legal GFM) keeps its last cell;
# (b) an AT table indented up to 3 spaces (CommonMark-legal) still parses;
# (c) on a repo with NO runs, the AT diagnostic says so instead of implying a
#     parse failure the operator should fix.
mkdir -p "$T/runs/260920-r9-r1"
printf '## audit triggers\n   | AT-2 remediation cycles | 2 | ev:commit{%s} |\n\n## completed\n| id | status | ref |\n|---|---|---|\n| T01 | BLOCKED | PARK-U1-01 |\n| T02 | BLOCKED\n' "$ATSHA" \
  > "$T/runs/260920-r9-r1/RUN-REPORT.md"
R9_OUT="$(cd "$T" && node scripts/wow/status.mjs --json --run 260920-r9-r1 | python3 -c "import json,sys; d=json.load(sys.stdin); a=d['auditTriggers']; r=[x for x in d['runs'] if x['id']=='260920-r9-r1'][0]; print(a['AT-2']['value'], r['statuses']['BLOCKED'])")"
if [ "$R9_OUT" = "2 2" ]; then
  echo "  ok   no-trailing-pipe row counted; indented AT table parsed (ADV-R9-02/12)"; PASS=$((PASS+1))
else
  echo "  FAIL R9 deriver fixes regressed (got '$R9_OUT', want '2 2')"; FAIL=$((FAIL+1))
fi
rm -rf "$T/runs/260920-r9-r1"
TN="$(new_target norunsyet)"
bash "$INSTALL" "$TN" >/dev/null 2>&1
NOTE_OUT="$(cd "$TN" && node scripts/wow/status.mjs --json | python3 -c "import json,sys; print(json.load(sys.stdin)['auditTriggers']['AT-1']['note'])")"
case "$NOTE_OUT" in
  *"no ACTIVE run"*) echo "  ok   zero-run repo: AT note says no active run, not rows-seen/parsed (DEV-R9-09)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL zero-run AT note still implies a parse failure: $NOTE_OUT"; FAIL=$((FAIL+1)) ;;
esac
# DEV-R9-10: the sweep SUMMARY carries the vacuous count on an empty repo.
SWEEP_OUT="$(cd "$TN" && ./scripts/wow/gates.sh sweep 2>&1)" || true   # F-82: capture, then read
SWEEP_OUT="$(printf '%s\n' "$SWEEP_OUT" | tail -1)"
case "$SWEEP_OUT" in
  *vacuous*) echo "  ok   empty-repo sweep summary says vacuous, not bare N/N passed (DEV-R9-10)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL sweep summary is still a bare pass count: $SWEEP_OUT"; FAIL=$((FAIL+1)) ;;
esac

# ---- DEV-R9-02/04 (v0.7.3 R9): install seeds the registry; upgrades re-stamp
# the one config key the installer owns.
if [ -f "$TN/docs/GAPS.md" ] && grep -q '| id | tag | owner |' "$TN/docs/GAPS.md"; then
  echo "  ok   docs/GAPS.md seeded empty-but-valid (DEV-R9-02)"; PASS=$((PASS+1))
else
  echo "  FAIL docs/GAPS.md not seeded — first /wow-spec dead-ends on GATE-12"; FAIL=$((FAIL+1))
fi
python3 - "$TN/scripts/wow/wow.config.json" <<'PY'
import json, re, sys
p = sys.argv[1]; s = open(p).read()
open(p, "w").write(re.sub(r'"wow_version"\s*:\s*"[^"]*"', '"wow_version": "0.0.1-old"', s, count=1))
PY
# capture first, grep second: --check exits 1 on drift, and under pipefail
# `| grep -q` fails the pipeline exactly when it matches (TF-01's cousin).
VCHK_OUT="$(bash "$INSTALL" --check "$TN" 2>&1)" || true
printf '%s' "$VCHK_OUT" | grep -q "STALE.*wow_version" \
  && { echo "  ok   --check reports a stale wow_version (DEV-R9-04)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL --check silent on a stale wow_version"; FAIL=$((FAIL+1)); }
bash "$INSTALL" "$TN" >/dev/null 2>&1
grep -q '"wow_version": "0.0.1-old"' "$TN/scripts/wow/wow.config.json" \
  && { echo "  FAIL upgrade left the stale wow_version stamp (DEV-R9-04)"; FAIL=$((FAIL+1)); } \
  || { echo "  ok   upgrade re-stamps wow_version; the rest of the config is untouched (DEV-R9-04)"; PASS=$((PASS+1)); }

# ---- DEV-R9-01 (v0.7.3 R9): a repo-local edit INSIDE the markers refuses a
# plain install (would-be-lost lines shown); --force-section overrides; a
# stamped, unedited section upgrades freely.
TS="$(new_target sectionguard)"
bash "$INSTALL" "$TS" >/dev/null 2>&1
grep -q 'wow-v2-section-hash' "$TS/CLAUDE.md" \
  && { echo "  ok   written section carries its content stamp (DEV-R9-01)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL section written without a stamp"; FAIL=$((FAIL+1)); }
bash "$INSTALL" "$TS" >/dev/null 2>&1 \
  && { echo "  ok   stamped unedited section reinstalls freely (DEV-R9-01 control)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL clean reinstall refused"; FAIL=$((FAIL+1)); }
python3 - "$TS/CLAUDE.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
marker = "<!-- wow-v2-section-hash:"
i = s.index(marker)
open(p, "w").write(s[:i] + "PO decision D-42: quick lane widened for hotfixes.\n" + s[i:])
PY
SG_OUT="$(bash "$INSTALL" "$TS" 2>&1)"; SG_RC=$?
if [ "$SG_RC" -ne 0 ] && printf '%s' "$SG_OUT" | grep -q "REFUSED.*CLAUDE.md" \
   && grep -q "D-42" "$TS/CLAUDE.md"; then
  echo "  ok   locally-edited section refused; the decision survives (DEV-R9-01)"; PASS=$((PASS+1))
else
  echo "  FAIL locally-edited section was replaced or refusal malformed (rc=$SG_RC)"; FAIL=$((FAIL+1))
fi
SCHK_OUT="$(bash "$INSTALL" --check "$TS" 2>&1)" || true
printf '%s' "$SCHK_OUT" | grep -q "LOCAL EDITS" \
  && { echo "  ok   --check names the local edits and the refusal (DEV-R9-01)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL --check does not name local edits"; FAIL=$((FAIL+1)); }
bash "$INSTALL" --force-section "$TS" >/dev/null 2>&1
if ! grep -q "D-42" "$TS/CLAUDE.md" && grep -q 'wow-v2-section-hash' "$TS/CLAUDE.md"; then
  echo "  ok   --force-section replaces deliberately and re-stamps (DEV-R9-01 escape)"; PASS=$((PASS+1))
else
  echo "  FAIL --force-section did not replace cleanly"; FAIL=$((FAIL+1))
fi
# ---- ADV-R10-10 (R9b): CRLF conversion is zero semantic change, not local edits.
TCRLF="$(new_target crlf)"
bash "$INSTALL" "$TCRLF" >/dev/null 2>&1
python3 - "$TCRLF/CLAUDE.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p, 'rb').read()
open(p, 'wb').write(s.replace(b'\n', b'\r\n'))
PY
bash "$INSTALL" "$TCRLF" >/dev/null 2>&1 \
  && { echo "  ok   CRLF-converted section is not 'local edits' (ADV-R10-10)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL CRLF conversion refused as local edits"; FAIL=$((FAIL+1)); }
# ---- prodsim/F-78 + F-81 (v0.7.4): bash 3.2 parseability is structural ------
# macOS's stock bash cannot parse a heredoc opened inside $( ) — the class
# tripwire is that no line of install.sh opens one. (The suite itself runs
# under whatever bash is present; this guard is what keeps the 3.2 promise
# testable from a newer shell.)
if grep -nE '\$\([^)]*<<' "$PKG_DIR/install.sh" >/dev/null 2>&1; then
  echo "  FAIL install.sh opens a heredoc inside command substitution — bash 3.2 cannot parse it (F-78/F-81)"; FAIL=$((FAIL+1))
else
  echo "  ok   no heredoc inside command substitution in install.sh (bash 3.2, F-78/F-81)"; PASS=$((PASS+1))
fi
# ---- advisor/F-200 (v0.7.6): GNU-only command forms are structural, too ------
# BSD sed reads `sed -i '…'` as a backup suffix plus a script named by the
# file; BSD touch has no -d. Twelve fixture scenarios were never built on
# macOS and the assertions after them checked the wrong thing. The class
# tripwire: no non-comment line of the suite, install.sh or gates.sh uses a
# GNU-only form from the list below (a blocklist of the forms F-200 found and
# their common neighbours — not a grammar; ADV-R14-02); fixture edits go
# through lib.sh's replace_in_file / resub_in_file / backdate_file (python3, a
# prerequisite already). The only line exempt is the one defining the list.
GNU_ONLY='(^|[^A-Za-z_.-])(sed([[:space:]]+-[A-Za-z]+)*[[:space:]]+-[A-Za-z]*i([^.A-Za-z]|$)|sed[[:space:]]+--in-place|sed -r|touch -d|touch --date|date -d|date --|date [^|;]*-d |stat -c|stat --format|readlink -[ef]|grep -[A-Za-z]*P([^A-Za-z]|$)|xargs[^|;]* -r([^A-Za-z]|$)|find [^|;]*-printf|mktemp (-p|--)|sort (-V|--version-sort)|head -n -)'
GNU_HITS="$( grep -nE "$GNU_ONLY" "$PKG_DIR"/scripts/wow/tests/*.sh "$PKG_DIR/install.sh" "$PKG_DIR/scripts/wow/gates.sh" 2>/dev/null | grep -vE '^[^:]*:[0-9]+:[[:space:]]*#' | grep -v "^$PKG_DIR/scripts/wow/tests/test-install.sh:[0-9]*:GNU_ONLY='" )"
if [ -n "$GNU_HITS" ]; then
  echo "  FAIL GNU-only command form(s) in the suite or the shell entry points — BSD/macOS builds a different scenario or none (advisor/F-200):"; printf '%s\n' "$GNU_HITS" | sed 's/^/       /'; FAIL=$((FAIL+1))
else
  echo "  ok   no GNU-only command form in scripts/wow/tests/*.sh, install.sh, gates.sh (advisor/F-200)"; PASS=$((PASS+1))
fi
# ---- prodsim/F-77 (v0.7.4): the sweep asserts the enforcement layer --------
# A second installer (an old checkout's lifecycle script) clobbers the WoW
# pre-commit hook; .git/hooks is untracked so nothing else notices. Parity —
# first member of every sweep — now refuses in an installed repo.
TH="$(new_target hookint)"
bash "$INSTALL" "$TH" >/dev/null 2>&1
( cd "$TH" && ./scripts/wow/gates.sh parity >/dev/null 2>&1 ) \
  && { echo "  ok   installed repo with intact hooks passes parity (F-77 control)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL intact install fails the enforcement-layer check"; FAIL=$((FAIL+1)); }
THHOOKS="$( cd "$TH" && git rev-parse --git-path hooks )"
printf '#!/bin/sh\nexit 0\n' > "$TH/$THHOOKS/pre-commit"   # the clobber, byte-for-byte foreign
PAR_OUT="$( cd "$TH" && ./scripts/wow/gates.sh parity 2>&1 )"; PAR_RC=$?
ST_OUT="$( cd "$TH" && node scripts/wow/status.mjs 2>&1 )"
case "$ST_OUT" in
  *"pre-commit=FOREIGN"*) echo "  ok   status.mjs states the subject: FOREIGN, not MISSING (F-77)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL status.mjs still conflates a foreign hook with a missing one (F-77)"; FAIL=$((FAIL+1)) ;;
esac
if [ "$PAR_RC" -ne 0 ] && printf '%s' "$PAR_OUT" | grep -q "FOREIGN"; then
  echo "  ok   clobbered hook fails parity naming FOREIGN, not MISSING (F-77)"; PASS=$((PASS+1))
else
  echo "  FAIL clobbered hook not caught by the sweep's parity member (rc=$PAR_RC)"; FAIL=$((FAIL+1)); printf '%s\n' "$PAR_OUT" | head -4
fi
rm -f "$TH/$THHOOKS/pre-commit"
PAR_OUT="$( cd "$TH" && ./scripts/wow/gates.sh parity 2>&1 )"; PAR_RC=$?
if [ "$PAR_RC" -ne 0 ] && printf '%s' "$PAR_OUT" | grep -q "ABSENT"; then
  echo "  ok   deleted hook fails parity naming ABSENT (F-77)"; PASS=$((PASS+1))
else
  echo "  FAIL deleted hook not caught (rc=$PAR_RC)"; FAIL=$((FAIL+1))
fi
# ---- prodsim/F-83 (v0.7.4): a consumer formatter's output is not local edits.
TPF="$(new_target prettierlike)"
bash "$INSTALL" "$TPF" >/dev/null 2>&1
python3 - "$TPF/CLAUDE.md" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
# a formatter's output: emphasis SPELLING flipped (the shipped section is
# underscore-normalized; a formatter preferring asterisks rewrites it) and
# trailing whitespace added — zero semantic change, must not read as edits
s = re.sub(r'(?<![A-Za-z0-9_])_([^_\n`]+)_(?![A-Za-z0-9_])', r'*\1*', s)
s = "\n".join(ln + "  " if ln.strip() and not ln.startswith("<!--") else ln for ln in s.split("\n"))
open(p, 'w').write(s)
PY
grep -q '\*[^*]*\*' "$TPF/CLAUDE.md" || { echo "  FAIL F-83 fixture inert — no emphasis flipped"; FAIL=$((FAIL+1)); }
# DEV-R11-01: what prettier ACTUALLY does to the section — a blank line after
# the opening marker and before the stamp comment (measured with prettier
# 3.8.1 by the R11 reviewer). Prettier itself when present, else the same edit.
if command -v npx >/dev/null 2>&1 && npx --no-install prettier --version >/dev/null 2>&1; then
  ( cd "$TPF" && npx --no-install prettier --write CLAUDE.md >/dev/null 2>&1 )
else
  python3 - "$TPF/CLAUDE.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace("<!-- wow-v2:start -->\n", "<!-- wow-v2:start -->\n\n", 1)
i = s.index("<!-- wow-v2-section-hash:")
s = s[:i].rstrip("\n") + "\n\n" + s[i:]
open(p, "w").write(s)
PY
fi
bash "$INSTALL" "$TPF" >/dev/null 2>&1 \
  && { echo "  ok   prettier's blank lines around the markers are not 'local edits' (DEV-R11-01)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL prettier-formatted section refused (DEV-R11-01)"; FAIL=$((FAIL+1)); }
bash "$INSTALL" --check "$TPF" 2>&1 | grep -q "DRIFTED  CLAUDE.md" \
  && { echo "  FAIL --check reports formatting as drift (DEV-R11-01)"; FAIL=$((FAIL+1)); } \
  || { echo "  ok   --check does not report formatting as drift (DEV-R11-01)"; PASS=$((PASS+1)); }
bash "$INSTALL" "$TPF" >/dev/null 2>&1 \
  && { echo "  ok   formatter-normalized section is not 'local edits' (F-83)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL formatter output refused as local edits (F-83)"; FAIL=$((FAIL+1)); }
# substance still refuses (control)
python3 - "$TPF/CLAUDE.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
m = "<!-- wow-v2-section-hash:"
i = s.index(m)
open(p, 'w').write(s[:i] + "PO decision D-77: real content.\n" + s[i:])
PY
bash "$INSTALL" "$TPF" >/dev/null 2>&1 \
  && { echo "  FAIL a real local edit slipped through the normalized comparison"; FAIL=$((FAIL+1)); } \
  || { echo "  ok   a real local edit still refuses (F-83 control)"; PASS=$((PASS+1)); }
# and the section source itself ships prettier-clean: no single-asterisk emphasis
if grep -nE '(^|[^*`])\*[^*`\n]+\*([^*`]|$)' "$PKG_DIR/CLAUDE-WOW-SECTION.md" | grep -v '\`' >/dev/null 2>&1; then
  echo "  FAIL CLAUDE-WOW-SECTION.md carries *emphasis* prettier will rewrite (F-83)"; FAIL=$((FAIL+1))
else
  echo "  ok   shipped section source is emphasis-normalized (F-83)"; PASS=$((PASS+1))
fi
# ---- prodsim/F-84 (v0.7.4): a repo-owned status extension survives upgrade --
TX="$(new_target extras)"
bash "$INSTALL" "$TX" >/dev/null 2>&1
mkdir -p "$TX/scripts"
printf 'export default { section: "Migration", lines: ["migration steps: 6/7"] };\n' > "$TX/scripts/status-extras.mjs"
EXT_OUT="$( cd "$TX" && node scripts/wow/status.mjs 2>&1 )"
case "$EXT_OUT" in
  *"migration steps: 6/7"*) echo "  ok   repo-owned status extension is rendered (F-84)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL status extension not rendered (F-84)"; FAIL=$((FAIL+1)) ;;
esac
bash "$INSTALL" "$TX" >/dev/null 2>&1   # the upgrade that used to eat the line
EXT_OUT="$( cd "$TX" && node scripts/wow/status.mjs 2>&1 )"
case "$EXT_OUT" in
  *"migration steps: 6/7"*) echo "  ok   the extension survives a re-install (F-84 — the whole point)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL extension lost on re-install (F-84)"; FAIL=$((FAIL+1)) ;;
esac
printf 'throw new Error("boom");\n' > "$TX/scripts/status-extras.mjs"
EXT_OUT="$( cd "$TX" && node scripts/wow/status.mjs 2>&1 )"
case "$EXT_OUT" in
  *"FAILED: boom"*) echo "  ok   a failing extension is reported, not swallowed (F-84)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL failing extension swallowed (F-84)"; FAIL=$((FAIL+1)) ;;
esac

# ---- platform/F-81 (v0.7.4): a debug record at BOTH open and resolved paths
mkdir -p "$TX/runs/debug/resolved"
printf '# rec\n' > "$TX/runs/debug/260921-twin.md"
printf '# rec\n' > "$TX/runs/debug/resolved/260921-twin.md"
EXT_OUT="$( cd "$TX" && node scripts/wow/status.mjs 2>&1 )"
case "$EXT_OUT" in
  *"PHANTOM: 260921-twin.md"*) echo "  ok   open ∩ resolved intersection names the phantom (platform/F-81)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL phantom debug record counted twice silently (F-81)"; FAIL=$((FAIL+1)) ;;
esac
# ---- DEV-R11-02/03 (R11b): the self-heal, and the second clobber -------------
TC2="$(new_target clone-heal)"
bash "$INSTALL" "$TC2" >/dev/null 2>&1
( cd "$TC2" && git add -A && git commit -qm "install [WOW:publish]" ) >/dev/null 2>&1
git clone -q "$TC2" "$WORK/fresh-clone" 2>/dev/null
FC_OUT="$( cd "$WORK/fresh-clone" && ./scripts/wow/gates.sh parity 2>&1 )"; FC_RC=$?
if [ "$FC_RC" -ne 0 ] && printf '%s' "$FC_OUT" | grep -q "hooks --install"; then
  echo "  ok   fresh clone: parity refuses ABSENT hooks and names the self-heal (DEV-R11-02)"; PASS=$((PASS+1))
else
  echo "  FAIL fresh clone parity (rc=$FC_RC) did not name the self-heal"; FAIL=$((FAIL+1))
fi
( cd "$WORK/fresh-clone" && ./scripts/wow/gates.sh hooks --install >/dev/null 2>&1 )
( cd "$WORK/fresh-clone" && ./scripts/wow/gates.sh parity >/dev/null 2>&1 ) \
  && { echo "  ok   gates.sh hooks --install heals the clone; parity green (DEV-R11-02)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL self-heal left parity red"; FAIL=$((FAIL+1)); }
# byte-identity with install.sh's rendering: --check must see no drift
bash "$INSTALL" --check "$WORK/fresh-clone" 2>&1 | grep -q "DRIFTED  hook" \
  && { echo "  FAIL self-healed hook drifts from install.sh's rendering (one home violated)"; FAIL=$((FAIL+1)); } \
  || { echo "  ok   self-healed hook is byte-identical to install.sh's (single-home template)"; PASS=$((PASS+1)); }
# advisory mode keeps CI checkouts green while still saying it
git clone -q "$TC2" "$WORK/ci-clone" 2>/dev/null
python3 - "$WORK/ci-clone/scripts/wow/wow.config.json" <<'PY'
import json, sys
p = sys.argv[1]; c = json.load(open(p)); c["enforcement_layer_check"] = "advisory"
open(p, "w").write(json.dumps(c) + "\n")
PY
CI_OUT="$( cd "$WORK/ci-clone" && ./scripts/wow/gates.sh parity 2>&1 )"; CI_RC=$?
if [ "$CI_RC" -eq 0 ] && printf '%s' "$CI_OUT" | grep -q "ABSENT"; then
  echo "  ok   enforcement_layer_check: advisory — green and still named (DEV-R11-02)"; PASS=$((PASS+1))
else
  echo "  FAIL advisory mode (rc=$CI_RC) wrong"; FAIL=$((FAIL+1))
fi
# second clobber: a DIFFERENT foreign hook must not destroy the first chained one
HOOKS2="$( cd "$TC2" && git rev-parse --git-path hooks )"
printf '#!/bin/sh\necho husky-one\n' > "$TC2/$HOOKS2/pre-commit"
( cd "$TC2" && ./scripts/wow/gates.sh hooks --install >/dev/null 2>&1 )
printf '#!/bin/sh\necho husky-two\n' > "$TC2/$HOOKS2/pre-commit"
( cd "$TC2" && ./scripts/wow/gates.sh hooks --install >/dev/null 2>&1 )
if grep -q husky-two "$TC2/$HOOKS2/pre-commit.pre-wow" && grep -q husky-one "$TC2/$HOOKS2/pre-commit.pre-wow.1"; then
  echo "  ok   second clobber rotates the chained copy; nothing destroyed (DEV-R11-03)"; PASS=$((PASS+1))
else
  echo "  FAIL second clobber destroyed a hook (DEV-R11-03)"; ls "$TC2/$HOOKS2" | sed 's/^/       /'; FAIL=$((FAIL+1))
fi
# ---- ADV-R11-10/-11, DEV-R11-10, DEV-R11-03 (R11b) --------------------------
TJ="$(new_target jsonapi)"
bash "$INSTALL" "$TJ" >/dev/null 2>&1
TJHOOKS="$( cd "$TJ" && git rev-parse --git-path hooks )"
printf '#!/bin/sh\nexit 0\n' > "$TJ/$TJHOOKS/pre-commit"
J_OUT="$( cd "$TJ" && node scripts/wow/status.mjs --json | python3 -c "import json,sys; d=json.load(sys.stdin)['install']; print(d['hooks']['pre-commit'], d['hookState']['pre-commit'])" )"
[ "$J_OUT" = "False FOREIGN" ] \
  && { echo "  ok   status --json keeps hooks boolean and adds hookState (ADV-R11-10)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL status --json hook API changed shape: '$J_OUT' (ADV-R11-10)"; FAIL=$((FAIL+1)); }
mkdir -p "$TJ/runs/debug"
printf '# rec\n' > "$TJ/runs/debug/one-thing.md"
printf '# decision page\n' > "$TJ/runs/debug/classification-request.md"
D_OUT="$( cd "$TJ" && node scripts/wow/status.mjs --json | python3 -c "import json,sys; print(len(json.load(sys.stdin)['lanes']['debugOpen']))" )"
[ "$D_OUT" = "1" ] \
  && { echo "  ok   the decision surface is not an open debug record (ADV-R11-11)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL decision surface counted as open ($D_OUT) (ADV-R11-11)"; FAIL=$((FAIL+1)); }
mkdir -p "$TJ/scripts"
printf 'export const section = "Named"; export const lines = ["named export line"];\n' > "$TJ/scripts/status-extras.mjs"
N_OUT="$( cd "$TJ" && node scripts/wow/status.mjs 2>&1 )"
case "$N_OUT" in *"named export line"*) echo "  ok   named exports render (DEV-R11-10)"; PASS=$((PASS+1)) ;; *) echo "  FAIL named exports not rendered (DEV-R11-10)"; FAIL=$((FAIL+1)) ;; esac
printf 'export const unrelated = 1;\n' > "$TJ/scripts/status-extras.mjs"
N_OUT="$( cd "$TJ" && node scripts/wow/status.mjs 2>&1 )"
case "$N_OUT" in *"no usable export"*) echo "  ok   a module with no usable export is an ERROR, not an empty section (DEV-R11-10)"; PASS=$((PASS+1)) ;; *) echo "  FAIL unusable extension rendered silently (DEV-R11-10)"; FAIL=$((FAIL+1)) ;; esac
rm -f "$TJ/scripts/status-extras.mjs"
# install.sh's own second-clobber path rotates too
printf '#!/bin/sh\necho husky-A\n' > "$TJ/$TJHOOKS/pre-commit"
bash "$INSTALL" "$TJ" >/dev/null 2>&1
printf '#!/bin/sh\necho husky-B\n' > "$TJ/$TJHOOKS/pre-commit"
bash "$INSTALL" "$TJ" >/dev/null 2>&1
if grep -q husky-B "$TJ/$TJHOOKS/pre-commit.pre-wow" && grep -q husky-A "$TJ/$TJHOOKS/pre-commit.pre-wow.1"; then
  echo "  ok   install.sh rotates the chained copy on a second clobber (DEV-R11-03)"; PASS=$((PASS+1))
else
  echo "  FAIL install.sh destroyed a hook on the second clobber (DEV-R11-03)"; FAIL=$((FAIL+1))
fi
# ---- platform/F-92 fix 2 (v0.7.5): install writes digests; parity reports drift
TD="$(new_target digests)"
( cd "$PKG_DIR" && bash install.sh "$TD" >/dev/null 2>&1 )
[ -f "$TD/scripts/wow/package-digests.json" ] \
  && { echo "  ok   install writes the package digest manifest (platform/F-92)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL no package-digests.json after install (platform/F-92)"; FAIL=$((FAIL+1)); }
printf '\n# consumer edit\n' >> "$TD/scripts/wow/gates.py"
P_OUT="$( cd "$TD" && bash scripts/wow/gates.sh parity 2>&1 )"
case "$P_OUT" in
  *"modified since install (1): scripts/wow/gates.py"*) echo "  ok   parity names the package-owned file modified since install, advisory (F-92)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL parity silent on a modified package file (F-92)"; echo "$P_OUT" | head -5; FAIL=$((FAIL+1)) ;;
esac
( cd "$TD" && bash scripts/wow/gates.sh parity >/dev/null 2>&1 ) \
  && { echo "  ok   drift is advisory by default (F-92)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL advisory drift turned parity red (F-92)"; FAIL=$((FAIL+1)); }
python3 - "$TD/scripts/wow/wow.config.json" <<'PY'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["package_integrity_check"] = "block"; json.dump(d, open(p, "w"), indent=2)
PY
( cd "$TD" && bash scripts/wow/gates.sh parity >/dev/null 2>&1 ) \
  && { echo "  FAIL package_integrity_check: block did not refuse (F-92)"; FAIL=$((FAIL+1)); } \
  || { echo "  ok   package_integrity_check: block refuses the drift (F-92)"; PASS=$((PASS+1)); }
# ---- platform/F-87 / F-88 / F-99 (v0.7.5): audit-trigger read-back
TA="$(new_target at87)"
( cd "$PKG_DIR" && bash install.sh "$TA" >/dev/null 2>&1 )
mkdir -p "$TA/runs/260921-at-r1" "$TA/runs/archive/260920-old-r1"
printf 'x\n' > "$TA/x.txt"; ( cd "$TA" && git add -A >/dev/null && git commit -qm "x [WOW:publish]" --no-verify )
ASHA="$( cd "$TA" && git rev-parse --short=7 HEAD )"
printf '# RUN-REPORT\n\n## audit triggers — recorded at P4, 2026-09-30\n\n| **AT-1** mocks | **4 — HIT** | ev:commit{%s} |\n| AT-3 blockers this run | 0 — no BLOCKED rows this run | ev:commit{%s} |\n| **AT-5** wrong-reason | **0 — NOT HIT.** Answered by the PO | ev:commit{%s} |\n\n## completed\n| id | status | ref |\n|---|---|---|\n| T01 | COMPLETED | ev:commit{%s} |\n' "$ASHA" "$ASHA" "$ASHA" "$ASHA" > "$TA/runs/260921-at-r1/RUN-REPORT.md"
A_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; a=json.load(sys.stdin)['auditTriggers']; print(a['AT-1']['value'], a['AT-3']['value'], a['AT-5']['value'])")"
[ "$A_OUT" = "4 0 0" ] \
  && { echo "  ok   heading suffix + bold cells parse; the AT-3 row's own text is not a BLOCKED (platform/F-87, F-99)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL audit read-back: got '$A_OUT', want '4 0 0' (F-87/F-99)"; FAIL=$((FAIL+1)); }
printf '# RUN-REPORT\n\n## audit triggers\n\n- AT-1 = 48\n- AT-2 = 11\n' > "$TA/runs/260921-at-r1/RUN-REPORT.md"
B_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; a=json.load(sys.stdin)['auditTriggers']; print(a['AT-1']['note'])")"
case "$B_OUT" in *"section present, 0 table rows"*) echo "  ok   bullets in the section read as 'present, 0 table rows', not 'no section' (F-87 fix 3)"; PASS=$((PASS+1)) ;; *) echo "  FAIL bullet section note: $B_OUT (F-87)"; FAIL=$((FAIL+1)) ;; esac
printf '# RUN-REPORT\n\n## audit triggers\n\n| AT-3 blockers this run | 2 — threshold >1, **HIT** | ev:commit{%s} |\n| AT-5 | 1 | ev:commit{%s} |\n' "$ASHA" "$ASHA" > "$TA/runs/archive/260920-old-r1/RUN-REPORT.md"
C_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260920-old-r1 | python3 -c "import json,sys; a=json.load(sys.stdin)['auditTriggers']; print(a['AT-3']['value'], a['AT-5']['value'], a['AT-1']['value'])")"
[ "$C_OUT" = "2 1 None" ] \
  && { echo "  ok   an archived run's AT-3 and AT-5 are read back; an unrecorded trigger is null, never 0 (platform/F-88)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL archived read-back: got '$C_OUT', want '2 1 None' (F-88)"; FAIL=$((FAIL+1)); }
printf '# PLAN\nspec: x\nreviews: 3\n' > "$TA/runs/260921-at-r1/PLAN.md"
R_OUT="$(cd "$TA" && node scripts/wow/status.mjs 2>&1)"
case "$R_OUT" in *"reviews: 3 G2a round(s)"*) echo "  ok   review rounds are read from the plan's reviews: field (platform/F-97)"; PASS=$((PASS+1)) ;; *) echo "  FAIL reviews: not rendered (F-97)"; FAIL=$((FAIL+1)) ;; esac
# ---- v0.7.5 (router-not-reader): AT-6 from HANDOFF `## resume` `clears:`; resume + hand-back rendering
printf '# HANDOFF\n\n## position\nwave 2 open\n\n## resume\nwave 2: U3 verifier in flight (manifest: reports/U3.md) — expected hand-back: grade\nclears: 3\n' > "$TA/runs/260921-at-r1/HANDOFF.md"
mkdir -p "$TA/runs/260921-at-r1/reports"
printf '# U1\n## hand-back\nverdict: all COMPLETED\nids: none\npointers: body\nparked: none\n\n## body\n' > "$TA/runs/260921-at-r1/reports/U1.md"
printf '# U2\n\n## tasks\n| T2 | COMPLETED | ev:commit{%s} |\n' "$ASHA" > "$TA/runs/260921-at-r1/reports/U2.md"
H_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; d=json.load(sys.stdin); a=d['auditTriggers']['AT-6']; r=[x for x in d['runs'] if x['id']=='260921-at-r1'][0]; print(a['value'], a['hit'], r['clears'], r['handbacks']['withHandback'], r['handbacks']['reports'])")"
[ "$H_OUT" = "3 True 3 1 2" ] \
  && { echo "  ok   AT-6 reads clears: from HANDOFF ## resume (3 > 2 is a HIT); hand-backs counted 1/2 (v0.7.5)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL AT-6/hand-back derivation: got '$H_OUT', want '3 True 3 1 2' (v0.7.5)"; FAIL=$((FAIL+1)); }
H_TXT="$(cd "$TA" && node scripts/wow/status.mjs 2>&1)"
case "$H_TXT" in *"resume: wave 2: U3 verifier in flight"*"(clears: 3)"*) echo "  ok   status renders the resume line with its clears count"; PASS=$((PASS+1)) ;; *) echo "  FAIL resume line not rendered (v0.7.5)"; FAIL=$((FAIL+1)) ;; esac
case "$H_TXT" in *"hand-backs: 1/2 agent report(s) open with a ## hand-back carrying all four fields (GATE-15 grades the rest)"*) echo "  ok   status renders the hand-back count per run"; PASS=$((PASS+1)) ;; *) echo "  FAIL hand-back count not rendered (v0.7.5)"; FAIL=$((FAIL+1)) ;; esac
printf '# HANDOFF\n\n## position\nwave 2 open\n' > "$TA/runs/260921-at-r1/HANDOFF.md"
U_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; d=json.load(sys.stdin); a=d['auditTriggers']['AT-6']; print(a['value'], a['hit'], 'unrecorded is not zero' in a['note'])")"
[ "$U_OUT" = "None None True" ] \
  && { echo "  ok   a HANDOFF without clears: reads UNRECORDED (null, hit null), never 0"; PASS=$((PASS+1)); } \
  || { echo "  FAIL unrecorded AT-6: got '$U_OUT', want 'None None True' (v0.7.5)"; FAIL=$((FAIL+1)); }
U_TXT="$(cd "$TA" && node scripts/wow/status.mjs 2>&1)"
case "$U_TXT" in *"resume: NO ## resume section in HANDOFF"*) echo "  ok   a HANDOFF without ## resume is named as such"; PASS=$((PASS+1)) ;; *) echo "  FAIL missing resume section not named (v0.7.5)"; FAIL=$((FAIL+1)) ;; esac
printf '# RUN-REPORT\n\n## audit triggers\n\n| AT-6 orch context clears | 4 — threshold >2, HIT | ev:commit{%s} |\n' "$ASHA" > "$TA/runs/archive/260920-old-r1/RUN-REPORT.md"
V_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260920-old-r1 | python3 -c "import json,sys; a=json.load(sys.stdin)['auditTriggers']['AT-6']; print(a['value'], a['hit'])")"
[ "$V_OUT" = "4 True" ] \
  && { echo "  ok   an archived run's AT-6 is read back from its RUN-REPORT"; PASS=$((PASS+1)); } \
  || { echo "  FAIL archived AT-6 read-back: got '$V_OUT', want '4 True' (v0.7.5)"; FAIL=$((FAIL+1)); }
# ---- R13b (ADV-R13-05/06/11, DEV-R13-09): clears INSIDE ## resume, last wins, tolerant spelling; hand-backs by predicate
printf '# HANDOFF\n\n## position\nwave 1\nclears: 9\n\n```\n## resume\nclears: 7\n```\n\n## resume\n- **clears:** 1\nwave 2: next = dispatch U3\n- Clears: 2\n' > "$TA/runs/260921-at-r1/HANDOFF.md"
W_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; d=json.load(sys.stdin); r=[x for x in d['runs'] if x['id']=='260921-at-r1'][0]; print(d['auditTriggers']['AT-6']['value'], r['clears'], r['resume'])")"
[ "$W_OUT" = "2 2 wave 2: next = dispatch U3" ] \
  && { echo "  ok   clears: is read inside ## resume only (not under position, not in a fence), last wins, bullet/bold/case tolerated; resume text skips the clears line (R13b)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL R13b clears scoping: got '$W_OUT', want '2 2 wave 2: next = dispatch U3'"; FAIL=$((FAIL+1)); }
printf '# U1\n\n```\n## hand-back\n```\nverdict: x\nids: none\npointers: x\nparked: none\n' > "$TA/runs/260921-at-r1/reports/U1.md"
mkdir -p "$TA/runs/260921-at-r1/orch"
printf '# triage\n## hand-back\nverdict: 2 failures\nids: none\npointers: x\nparked: none\n' > "$TA/runs/260921-at-r1/orch/triage-1.md"
printf '# cascade\nU3 waits\n' > "$TA/runs/260921-at-r1/orch/cascade-1.md"
X_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; d=json.load(sys.stdin); r=[x for x in d['runs'] if x['id']=='260921-at-r1'][0]; print(r['handbacks']['withHandback'], r['handbacks']['reports'])")"
[ "$X_OUT" = "1 3" ] \
  && { echo "  ok   a fenced heading is no hand-back; a delegate report under orch/<role>-n.md counts, an ORCH record does not (ADV-R13-11)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL R13b hand-back predicate: got '$X_OUT', want '1 3'"; FAIL=$((FAIL+1)); }
# ---- v0.7.7 (advisor/F-210, advisor/F-213, prodsim/F-135): status.mjs counts the delegate set GATE-15 grades —
# a hand-backed file under an UNLISTED role word is a report; an ORCH record is named as not graded
printf '# precedent\n## hand-back\nverdict: 3 precedents\nids: none\npointers: x\nparked: none\n' > "$TA/runs/260921-at-r1/orch/precedent-1.md"
X2_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; d=json.load(sys.stdin); r=[x for x in d['runs'] if x['id']=='260921-at-r1'][0]; print(r['handbacks']['withHandback'], r['handbacks']['reports'], ','.join(r['handbacks']['ungraded']))")"
[ "$X2_OUT" = "2 4 cascade-1.md" ] \
  && { echo "  ok   status counts a hand-backed report under an unlisted role word and names the ungraded ORCH record (advisor/F-210, prodsim/F-135)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL status.mjs delegate set: got '$X2_OUT', want '2 4 cascade-1.md' (advisor/F-210)"; FAIL=$((FAIL+1)); }
X2_TXT="$(cd "$TA" && node scripts/wow/status.mjs --run 260921-at-r1 2>&1)"
case "$X2_TXT" in *"1 file(s) under orch/ carry no hand-back and are NOT graded as delegate reports: cascade-1.md"*) echo "  ok   status renders the not-graded orch files (advisor/F-210)"; PASS=$((PASS+1)) ;; *) echo "  FAIL status does not render the not-graded orch files (advisor/F-210)"; FAIL=$((FAIL+1)) ;; esac
G15_N="$(cd "$TA" && scripts/wow/gates.sh gate-15 --run 260921-at-r1 2>&1 | sed -n 's/.*subject: \([0-9][0-9]*\) agent report(s).*/\1/p')"
[ "$G15_N" = "4" ] \
  && { echo "  ok   gates.py and status.mjs agree on the report count over the same run: 4 (advisor/F-210 layer parity)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL gate-15 subject '$G15_N' and status.mjs count 4 disagree (advisor/F-210 layer parity)"; FAIL=$((FAIL+1)); }
# R15b (ADV-R15a-09): a near-miss heading DEEP in an ORCH record does not make it a delegate report —
# status.mjs and gates.py apply one rule (the count stays 4, the record is named as not graded)
printf '# ORCH decisions\n\nfirst\n\nsecond\n\nthird\n\n### Hand-back review notes\n- fine\n' > "$TA/runs/260921-at-r1/orch/decisions.md"
X3_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; d=json.load(sys.stdin); r=[x for x in d['runs'] if x['id']=='260921-at-r1'][0]; print(r['handbacks']['reports'], ','.join(sorted(r['handbacks']['ungraded'])))")"
G15_N3="$(cd "$TA" && scripts/wow/gates.sh gate-15 --run 260921-at-r1 2>&1 | sed -n 's/.*subject: \([0-9][0-9]*\) agent report(s).*/\1/p')"
[ "$X3_OUT" = "4 cascade-1.md,decisions.md" ] && [ "$G15_N3" = "4" ] \
  && { echo "  ok   a near-miss heading below the position window leaves an ORCH record ungraded in status.mjs and gates.py alike (ADV-R15a-09)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL near-miss window: status '$X3_OUT' (want '4 cascade-1.md,decisions.md'), gate-15 subject '$G15_N3' (want 4) (ADV-R15a-09)"; FAIL=$((FAIL+1)); }
printf '# precedent 9\n\n### Hand-back\nverdict: x\n' > "$TA/runs/260921-at-r1/orch/decisions.md"
X4_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; d=json.load(sys.stdin); r=[x for x in d['runs'] if x['id']=='260921-at-r1'][0]; print(r['handbacks']['reports'])")"
[ "$X4_OUT" = "5" ] \
  && { echo "  ok   a near-miss heading at the top still counts the file as a report (ADV-R15a-09 control)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL near-miss at the top: status counts '$X4_OUT' reports, want 5 (ADV-R15a-09 control)"; FAIL=$((FAIL+1)); }
rm -f "$TA/runs/260921-at-r1/orch/decisions.md"
rm -f "$TA/runs/260921-at-r1/orch/precedent-1.md"
printf '# RUN-REPORT\n\n## audit triggers\n\n| AT-6 orch context clears | 5 — HIT | ev:commit{%s} |\n' "$ASHA" > "$TA/runs/260921-at-r1/RUN-REPORT.md"
Y_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; print(json.load(sys.stdin)['auditTriggers']['AT-6']['value'])")"
[ "$Y_OUT" = "5" ] \
  && { echo "  ok   once the ORCH records the AT-6 row at P4, the RUN-REPORT row wins over HANDOFF (derived_by: orch, DEV-R13-11)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL R13b AT-6 row precedence: got '$Y_OUT', want '5'"; FAIL=$((FAIL+1)); }
# ---- R12b: DEV-R12-07 / DEV-R12-14 / DEV-R12-23d — installer messages a consumer can act on
TS="$(new_target seeds)"
( cd "$PKG_DIR" && bash install.sh "$TS" >/dev/null 2>&1 )
S2="$( cd "$PKG_DIR" && bash install.sh "$TS" 2>&1 )"
case "$S2" in *"wow-v2 section (unchanged)"*) echo "  ok   an identical section is reported unchanged, not replaced (DEV-R12-23d)"; PASS=$((PASS+1)) ;; *) echo "  FAIL identical section not reported unchanged (DEV-R12-23d)"; FAIL=$((FAIL+1)) ;; esac
printf '{"permissions": {"allow": [], "deny": [], "ask": []}}\n' > "$TS/scripts/wow/permissions-policy.json"
mkdir -p "$TS/runs"; printf 'old\n' > "$TS/runs/.gate-log"
S3="$( cd "$PKG_DIR" && bash install.sh "$TS" 2>&1 )"
case "$S3" in *"package TEMPLATE differs from your copy"*) echo "  ok   a seed file that differs from the package template is named, not overwritten (DEV-R12-07)"; PASS=$((PASS+1)) ;; *) echo "  FAIL seed drift silent (DEV-R12-07)"; FAIL=$((FAIL+1)) ;; esac
case "$S3" in *"runs/.gate-log is the RETIRED"*) echo "  ok   a stale per-worktree gate log is named for deletion (DEV-R12-14)"; PASS=$((PASS+1)) ;; *) echo "  FAIL stale runs/.gate-log not named (DEV-R12-14)"; FAIL=$((FAIL+1)) ;; esac
grep -q '"ask": \[\]' "$TS/scripts/wow/permissions-policy.json" \
  && { echo "  ok   the seed file was not overwritten (F-06 holds)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL seed file overwritten (F-06)"; FAIL=$((FAIL+1)); }
# ---- audit 2026-10-06 §6.1 / B1 (v0.7.5): the status counter blanks ~~~ fences and indented code
printf '# RUN-REPORT\n\n## completed\n| id | status | ref |\n|---|---|---|\n| T01 | COMPLETED | ev:commit{%s} |\n\nExample of a bad table:\n\n~~~md\n| T9 | BLOCKED | PARK-U1-09 |\n| T8 | BLOCKED | PARK-U1-08 |\n~~~\n\n    | T7 | BLOCKED | PARK-U1-07 |\n' "$ASHA" > "$TA/runs/260921-at-r1/RUN-REPORT.md"
B1_OUT="$(cd "$TA" && node scripts/wow/status.mjs --json --run 260921-at-r1 | python3 -c "import json,sys; d=json.load(sys.stdin); r=[x for x in d['runs'] if x['id']=='260921-at-r1'][0]; print(r['statuses']['BLOCKED'], d['auditTriggers']['AT-3']['value'])")"
[ "$B1_OUT" = "0 0" ] \
  && { echo "  ok   a ~~~-fenced or indented example table does not count as BLOCKED rows / AT-3 (audit B1)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL AT-3 inflated by a fenced/indented example: got '$B1_OUT', want '0 0' (audit B1)"; FAIL=$((FAIL+1)); }
# ======================= v0.7.7 (R15, builder B5) ============================
stj() { ( cd "$1" && node scripts/wow/status.mjs --json ${3:+--run "$3"} | python3 -c "$2" ); }
# ---- prodsim/F-122: the HANDOFF advisory bounds bytes as well as lines -------
mkdir -p "$TA/runs/260922-hb-r1"
python3 - "$TA/runs/260922-hb-r1/HANDOFF.md" <<'PY'
import sys
secs = "## position\nhere\n\n## active-constraints\nnone\n\n## parked\nnone\n\n## pointers\nnone\n\n## resume\nnext\nclears: 0\n"
open(sys.argv[1], "w").write(secs + "x" * 9000 + "\n")
PY
HB_OUT="$(stj "$TA" "import json,sys; r=[x for x in json.load(sys.stdin)['runs'] if x['id']=='260922-hb-r1'][0]; print(r['handoffOverLimit'], r['handoffLines'] <= 80, r['handoffBytes'] > 8000)")"
[ "$HB_OUT" = "True True True" ] \
  && { echo "  ok   a HANDOFF under 80 lines and over the byte bound is over the limit (prodsim/F-122)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL long-line HANDOFF not reported: got '$HB_OUT' (prodsim/F-122)"; FAIL=$((FAIL+1)); }
HB_TXT="$(cd "$TA" && node scripts/wow/status.mjs 2>&1)"
case "$HB_TXT" in *"bytes, over the 80-line / 8000-byte limit"*) echo "  ok   the advisory line names both bounds (prodsim/F-122)"; PASS=$((PASS+1)) ;; *) echo "  FAIL byte advisory not rendered (prodsim/F-122)"; FAIL=$((FAIL+1)) ;; esac
python3 - "$TA/runs/260922-hb-r1/HANDOFF.md" <<'PY'
import sys
secs = "## position\nhere\n\n## active-constraints\nnone\n\n## parked\nnone\n\n## pointers\nnone\n\n## resume\nnext\nclears: 0\n"
open(sys.argv[1], "w").write(secs + ("x" * 90 + "\n") * 40)
PY
HB_OUT="$(stj "$TA" "import json,sys; r=[x for x in json.load(sys.stdin)['runs'] if x['id']=='260922-hb-r1'][0]; print(r['handoffOverLimit'], r['handoffProblems'])")"
[ "$HB_OUT" = "False []" ] \
  && { echo "  ok   control: the same weight wrapped under both bounds is not over the limit, and a complete HANDOFF has no structure advisory (prodsim/F-122, advisor/F-207)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL wrapped HANDOFF misreported: got '$HB_OUT' (prodsim/F-122)"; FAIL=$((FAIL+1)); }
# ---- advisor/F-207: a HANDOFF rewrite that loses structure is SAID ----------
printf '# HANDOFF\n\n## position\nwave 1\n\n## active-constraints\nnone\n\np0-record: billing = fresh\np0-record: auth = not-required\n\n## parked\nnone\n\n## pointers\nnone\n\n## decisions log\nD-1 kept\n\n## resume\nnext\nclears: 0\n' > "$TA/runs/260922-hb-r1/HANDOFF.md"
( cd "$TA" && git add -A >/dev/null && git commit -qm "handoff [WOW:publish]" --no-verify )
printf '# HANDOFF\n\n## position\nwave 2\n\n## active-const\nnone\n\np0-record: billing = fresh\n\n## resume\nnext\nclears: 0\n' > "$TA/runs/260922-hb-r1/HANDOFF.md"
HS_TXT="$(cd "$TA" && node scripts/wow/status.mjs 2>&1 | grep 'HANDOFF structure')"
hs_has() { case "$HS_TXT" in *"$1"*) echo "  ok   $2"; PASS=$((PASS+1)) ;; *) echo "  FAIL $2"; echo "       got: $HS_TXT"; FAIL=$((FAIL+1)) ;; esac; }
hs_has "no '## parked' section" "a dropped section is named (advisor/F-207)"
hs_has "no '## active-constraints' section" "a heading cut mid-word is a missing section (advisor/F-207)"
hs_has "1 p0-record line(s) present at HEAD are missing: p0-record: auth = not-required" "a p0-record line lost in the rewrite is named against HEAD (advisor/F-207)"
hs_has "heading(s) present at HEAD are gone: ## decisions log" "a consumer section lost in the rewrite is named (advisor/F-207)"
( cd "$TA" && git add -A >/dev/null && git commit -qm "damaged handoff [WOW:publish]" --no-verify )
HS_TXT="$(cd "$TA" && node scripts/wow/status.mjs 2>&1 | grep 'HANDOFF structure')"
hs_has "p0-record line(s) present at " "after the damage is COMMITTED the loss is still named, against the previous version (advisor/F-207)"
( cd "$TA" && git commit -qm "damaged handoff landed — advisory, never a block [WOW:publish]" --allow-empty ) \
  && { echo "  ok   control: the structure report is advisory — the hooks let the commit land (advisor/F-207)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL the HANDOFF advisory blocked a commit (advisor/F-207)"; FAIL=$((FAIL+1)); }
rm -rf "$TA/runs/260922-hb-r1"; ( cd "$TA" && git add -A >/dev/null && git commit -qm "drop [WOW:publish]" --no-verify )
# ---- engine/F-152: AT-3 counts ROOT blockers, not cascade rows --------------
at3() { stj "$TA" "import json,sys; d=json.load(sys.stdin); r=[x for x in d['runs'] if x['id']=='260921-at-r1'][0]; a=d['auditTriggers']['AT-3']; print(a['value'], a['hit'], r['statuses']['BLOCKED'])" 260921-at-r1; }
{ printf '# RUN-REPORT\n\n## completed\n| id | status | ref |\n|---|---|---|\n| T01 | PARKED | PARK-U2-01 |\n'; for n in 2 3 4 5 6 7 8; do printf '| T0%s | BLOCKED(cascade:PARK-U2-01) | PARK-U2-01 |\n' "$n"; done; } > "$TA/runs/260921-at-r1/RUN-REPORT.md"
AT3="$(at3)"
[ "$AT3" = "1 False 7" ] \
  && { echo "  ok   seven rows cascading from ONE park are one blocker: AT-3 = 1, not hit; the row count stays 7 (engine/F-152)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL AT-3 cascade roots: got '$AT3', want '1 False 7' (engine/F-152)"; FAIL=$((FAIL+1)); }
AT3_TXT="$(cd "$TA" && node scripts/wow/status.mjs --run 260921-at-r1 2>&1)"
case "$AT3_TXT" in *"1 root blocker(s) across 7 BLOCKED row(s)"*) echo "  ok   the AT-3 line says both numbers (engine/F-152)"; PASS=$((PASS+1)) ;; *) echo "  FAIL AT-3 note does not name roots and rows (engine/F-152)"; FAIL=$((FAIL+1)) ;; esac
printf '# RUN-REPORT\n\n## completed\n| id | status | ref |\n|---|---|---|\n| T02 | BLOCKED(cascade:PARK-U2-01) | PARK-U2-01 |\n| T03 | BLOCKED(cascade:PARK-U2-01) | PARK-U2-01 |\n| T04 | BLOCKED(cascade:PARK-U3-01) | PARK-U3-01 |\n' > "$TA/runs/260921-at-r1/RUN-REPORT.md"
AT3="$(at3)"
[ "$AT3" = "2 True 3" ] \
  && { echo "  ok   control: two different cascade sources are two blockers — AT-3 hit (engine/F-152)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL two cascade sources: got '$AT3', want '2 True 3' (engine/F-152)"; FAIL=$((FAIL+1)); }
printf '# RUN-REPORT\n\n## completed\n| id | status | ref |\n|---|---|---|\n| T02 | BLOCKED | PARK-U2-01 |\n| T03 | BLOCKED | PARK-U2-02 |\n' > "$TA/runs/260921-at-r1/RUN-REPORT.md"
AT3="$(at3)"
[ "$AT3" = "2 True 2" ] \
  && { echo "  ok   control: plain BLOCKED rows each count themselves, as before (engine/F-152)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL plain BLOCKED rows: got '$AT3', want '2 True 2' (engine/F-152)"; FAIL=$((FAIL+1)); }
# ---- platform/F-109 in the deriver: double-backtick spans are mentions -------
printf '# RUN-REPORT\n\n## completed\n| id | status | ref |\n|---|---|---|\n| T02 | ``BLOCKED`` is what the cell would say | - |\n| T03 | `BLOCKED` single | - |\n' > "$TA/runs/260921-at-r1/RUN-REPORT.md"
AT3="$(at3)"
[ "$AT3" = "0 False 0" ] \
  && { echo "  ok   a double-backticked status word is a mention to the deriver too (platform/F-109)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL double-backticked BLOCKED counted: got '$AT3', want '0 False 0' (platform/F-109)"; FAIL=$((FAIL+1)); }
printf '# Requirements\n\n| id | what | status | ev |\n|---|---|---|---|\n| REQ-001 | a | COMPLETED | ``ev:commit{%s}`` |\n| REQ-002 | b | COMPLETED | ev:commit{%s} |\n' "$ASHA" "$ASHA" > "$TA/docs/REQUIREMENTS.md"
UNC="$(stj "$TA" "import json,sys; print(json.load(sys.stdin)['requirements']['uncited'])")"
[ "$UNC" = "1" ] \
  && { echo "  ok   a double-backticked citation is uncited to the deriver, as GATE-3 grades it; the bare one is cited (platform/F-109)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL requirements.uncited: got '$UNC', want '1' (platform/F-109)"; FAIL=$((FAIL+1)); }
rm -f "$TA/docs/REQUIREMENTS.md"
# ---- engine/F-154: "modified since install" reaches the reader with a routing duty
TM="$(new_target f154)"
( cd "$PKG_DIR" && bash install.sh "$TM" >/dev/null 2>&1 )
( cd "$TM" && git add -A >/dev/null && git commit -qm "install [WOW:publish]" --no-verify )
SW_CLEAN="$( cd "$TM" && bash scripts/wow/gates.sh sweep --summary 2>&1 )"
case "$SW_CLEAN" in *"modified since install"*) echo "  FAIL a clean install prints a modified-since-install advisory (engine/F-154 control)"; FAIL=$((FAIL+1)) ;; *) echo "  ok   control: a clean install's sweep --summary carries no advisory line (engine/F-154)"; PASS=$((PASS+1)) ;; esac
printf '\nA tool refusal is parked.\n' >> "$TM/docs/process/P3-RUN.md"
SW_OUT="$( cd "$TM" && bash scripts/wow/gates.sh sweep --summary 2>&1 )"
case "$SW_OUT" in
  *"advisory: package-owned file(s) modified since install (1): docs/process/P3-RUN.md"*) echo "  ok   sweep --summary carries the modified-since-install advisory under PASS parity (engine/F-154)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL sweep --summary dropped the advisory (engine/F-154)"; echo "$SW_OUT" | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
esac
case "$SW_OUT" in *"PASS parity"*"the ORCH routes each"*) echo "  ok   the advisory stays non-blocking and names who routes it (engine/F-154)"; PASS=$((PASS+1)) ;; *) echo "  FAIL advisory turned parity red or names no router (engine/F-154)"; FAIL=$((FAIL+1)) ;; esac
ST_OUT="$( cd "$TM" && node scripts/wow/status.mjs 2>&1 )"
case "$ST_OUT" in *"1 package-owned file(s) modified since install (content digest differs): docs/process/P3-RUN.md"*) echo "  ok   status.mjs Installation names the modified package file (engine/F-154)"; PASS=$((PASS+1)) ;; *) echo "  FAIL status.mjs silent on a modified package file (engine/F-154)"; FAIL=$((FAIL+1)) ;; esac
# ---- engine/F-136: a plain install refuses to overwrite it; nothing is written
R_OUT="$( cd "$PKG_DIR" && bash install.sh "$TM" 2>&1 )"; R_RC=$?
if [ "$R_RC" -ne 0 ] && case "$R_OUT" in *"modified since install: docs/process/P3-RUN.md"*) true ;; *) false ;; esac \
   && grep -q 'A tool refusal is parked' "$TM/docs/process/P3-RUN.md"; then
  echo "  ok   REFUSED: a plain re-install names the locally modified package file, exits non-zero and leaves it untouched (engine/F-136)"; PASS=$((PASS+1))
else echo "  FAIL a plain re-install overwrote (or did not name) a locally modified package file, rc=$R_RC (engine/F-136)"; echo "$R_OUT" | head -6 | sed 's/^/       /'; FAIL=$((FAIL+1)); fi
case "$R_OUT" in *"wrote "*) echo "  FAIL the refused install wrote something before refusing (engine/F-136)"; FAIL=$((FAIL+1)) ;; *) echo "  ok   the refusal happens before the first write (engine/F-136)"; PASS=$((PASS+1)) ;; esac
C_OUT="$( cd "$PKG_DIR" && bash install.sh --check "$TM" 2>&1 )" || true
case "$C_OUT" in *"LOCAL    modified since install: docs/process/P3-RUN.md"*) echo "  ok   --check lists the file at FILE granularity, as a local modification (engine/F-136)"; PASS=$((PASS+1)) ;; *) echo "  FAIL --check does not name the locally modified file (engine/F-136)"; FAIL=$((FAIL+1)) ;; esac
printf 'our own notes\n' > "$TM/docs/process/OUR-NOTES.md"; ( cd "$TM" && git add docs/process/OUR-NOTES.md )
R_OUT="$( cd "$PKG_DIR" && bash install.sh "$TM" 2>&1 )"
case "$R_OUT" in *"local file in a package directory: docs/process/OUR-NOTES.md"*) echo "  ok   REFUSED: a tracked consumer file the install would DELETE from a package directory is named too (engine/F-136 class)"; PASS=$((PASS+1)) ;; *) echo "  FAIL a consumer file in a package directory would be pruned unannounced (engine/F-136)"; FAIL=$((FAIL+1)) ;; esac
F_OUT="$( cd "$PKG_DIR" && bash install.sh --force-package "$TM" 2>&1 )"; F_RC=$?
if [ "$F_RC" -eq 0 ] && ! grep -q 'A tool refusal is parked' "$TM/docs/process/P3-RUN.md" \
   && case "$F_OUT" in *"forced   modified since install: docs/process/P3-RUN.md"*) true ;; *) false ;; esac; then
  echo "  ok   --force-package overwrites it and says which file it overwrote (engine/F-136)"; PASS=$((PASS+1))
else echo "  FAIL --force-package did not overwrite-and-name, rc=$F_RC (engine/F-136)"; FAIL=$((FAIL+1)); fi
R_OUT="$( cd "$PKG_DIR" && bash install.sh "$TM" 2>&1 )" \
  && { echo "  ok   control: an untouched re-install is still a plain, successful upgrade (engine/F-136)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL an untouched re-install was refused (engine/F-136)"; echo "$R_OUT" | head -5 | sed 's/^/       /'; FAIL=$((FAIL+1)); }
# ---- prodsim/F-117: --check previews what the new engine will turn red ------
mkdir -p "$TM/runs/260923-up-r1/reports"
printf '# U1\n## hand-back\nverdict: all COMPLETED\nids: none\npointers: body\nparked: none\n\n## body\nnothing\n' > "$TM/runs/260923-up-r1/reports/U1.md"
( cd "$TM" && git add -A >/dev/null && git commit -qm "a report written under the installed rules [WOW:publish]" --no-verify )
NEWPKG="$WORK/newpkg"; mkdir -p "$NEWPKG"
( cd "$PKG_DIR" && tar cf - --exclude .git . ) | ( cd "$NEWPKG" && tar xf - )
python3 - "$NEWPKG/scripts/wow/formats.json" <<'PY'
import json, re, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s2, n = re.subn(r'("handback"\s*:\s*\{[\s\S]*?"max_lines"\s*:\s*)[0-9]+', r'\g<1>1', s, count=1)
assert n == 1
open(p, "w", encoding="utf-8").write(s2); json.load(open(p))
PY
UP_OUT="$( bash "$NEWPKG/install.sh" --check "$TM" 2>&1 )" || true
case "$UP_OUT" in
  *"upgrade impact (prodsim/F-117)"*"WILL GO RED  gate-15"*) echo "  ok   --check names the gate a stricter package engine will turn red, before anything is installed (prodsim/F-117)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL --check gives no upgrade-impact preview of a gate going red (prodsim/F-117)"; echo "$UP_OUT" | tail -8 | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
esac
case "$UP_OUT" in *"runs/260923-up-r1/reports/U1.md"*) echo "  ok   the preview quotes the failing line, naming the artifact (prodsim/F-117)"; PASS=$((PASS+1)) ;; *) echo "  FAIL the preview does not name the artifact (prodsim/F-117)"; FAIL=$((FAIL+1)) ;; esac
[ -z "$( cd "$TM" && git status --porcelain )" ] \
  && { echo "  ok   the preview changed nothing in the target (prodsim/F-117)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL --check left changes in the target (prodsim/F-117)"; FAIL=$((FAIL+1)); }
NEWPKG2="$WORK/newpkg2"; mkdir -p "$NEWPKG2"
( cd "$PKG_DIR" && tar cf - --exclude .git . ) | ( cd "$NEWPKG2" && tar xf - )
printf '\n# a release that changes no verdict\n' >> "$NEWPKG2/scripts/wow/gates.py"
UP_OUT="$( bash "$NEWPKG2/install.sh" --check "$TM" 2>&1 )" || true
case "$UP_OUT" in *"WILL GO RED"*) echo "  FAIL a verdict-neutral engine change was previewed as a red (prodsim/F-117 control)"; FAIL=$((FAIL+1)) ;; *"no gate changes verdict"*) echo "  ok   control: an engine change that moves no verdict previews as 'no gate changes verdict' (prodsim/F-117)"; PASS=$((PASS+1)) ;; *) echo "  FAIL no preview block for a drifted engine (prodsim/F-117 control)"; FAIL=$((FAIL+1)) ;; esac
UP_OUT="$( cd "$PKG_DIR" && bash install.sh --check "$TM" 2>&1 )" || true
case "$UP_OUT" in *"upgrade impact"*) echo "  FAIL an identical engine was previewed (prodsim/F-117 control)"; FAIL=$((FAIL+1)) ;; *) echo "  ok   control: no engine drift, no preview (prodsim/F-117)"; PASS=$((PASS+1)) ;; esac
# ---- DEV-R15-01 (R15b): a close form that is red under BOTH engines must still
# show the refusal the package engine ADDS, and the block must say what it ran.
# Fixture: an active run mid-P4 — its requirement row not yet updated (red under
# any engine), a walk whose class the stricter package no longer reads.
TM3="$WORK/tm3"; cp -R "$TM" "$TM3"
mkdir -p "$TM3/runs/260924-dev-r1" "$TM3/docs/spec"
printf '# SPEC dev\nrequirements: REQ-901\n' > "$TM3/docs/spec/SPEC-dev-v1.md"
[ -f "$TM3/docs/REQUIREMENTS.md" ] || printf '| REQ | R | S |\n|---|---|---|\n' > "$TM3/docs/REQUIREMENTS.md"
printf '| REQ-901 | preview fixture | OPEN |\n' >> "$TM3/docs/REQUIREMENTS.md"
printf '# PLAN\nspec: docs/spec/SPEC-dev-v1.md\n' > "$TM3/runs/260924-dev-r1/PLAN.md"
printf '# RUN-REPORT\n\n| id | status | ref |\n|---|---|---|\n| 260924-dev-r1.T01 | PARKED | PARK-U1-01 |\n' > "$TM3/runs/260924-dev-r1/RUN-REPORT.md"
printf '| item | class | disposition |\n|---|---|---|\n| 260924-dev-r1.T01 | defer | next run |\n' > "$TM3/runs/260924-dev-r1/walk-G4.md"
( cd "$TM3" && git add -A >/dev/null && git commit -qm "an in-flight run, mid-P4 [WOW:publish]" --no-verify )
NEWPKG3="$WORK/newpkg3"; mkdir -p "$NEWPKG3"
( cd "$PKG_DIR" && tar cf - --exclude .git . ) | ( cd "$NEWPKG3" && tar xf - )
python3 - "$NEWPKG3/scripts/wow/formats.json" <<'PY'
import json, re, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s2, n = re.subn(r'("walk_classes"\s*:\s*\[[^\]]*?)"defer",\s*', r'\g<1>', s, count=1)
assert n == 1
open(p, "w", encoding="utf-8").write(s2); json.load(open(p))
PY
UP_OUT="$( bash "$NEWPKG3/install.sh" --check "$TM3" 2>&1 )" || true
case "$UP_OUT" in
  *"STAYS RED, NEW REFUSAL  gate-2 --close --run 260924-dev-r1"*"not a walk class"*) echo "  ok   a close form red under BOTH engines still shows the refusal the package engine adds (DEV-R15-01)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL the preview hid a new refusal behind an already-red close form (DEV-R15-01)"; echo "$UP_OUT" | tail -12 | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
esac
case "$UP_OUT" in *"no gate changes verdict"*) echo "  FAIL the preview said 'no gate changes verdict' over a new refusal (DEV-R15-01)"; FAIL=$((FAIL+1)) ;; *) echo "  ok   …and does not say 'no gate changes verdict' over it (DEV-R15-01)"; PASS=$((PASS+1)) ;; esac
case "$UP_OUT" in
  *"previewed: sweep"*"for each active run (260924-dev-r1): gate-2 --close, gate-8, gate-13, gate-9 --gate G4"*"NOT previewed: uncommitted work"*) echo "  ok   the block names the forms it ran and the ones it did not (DEV-R15-01)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL the preview does not state its coverage (DEV-R15-01)"; echo "$UP_OUT" | tail -6 | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
esac
[ -z "$( cd "$TM3" && git status --porcelain )" ] \
  && { echo "  ok   the wider preview still changes nothing in the target (DEV-R15-01)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL --check left changes in the target (DEV-R15-01)"; FAIL=$((FAIL+1)); }
# control: the SAME in-flight run under a verdict-neutral package — red under both, same lines, nothing reported
UP_OUT="$( bash "$NEWPKG2/install.sh" --check "$TM3" 2>&1 )" || true
case "$UP_OUT" in
  *"STAYS RED"*|*"WILL GO RED"*) echo "  FAIL a close form that is red for the SAME reason under both engines was reported as a change (DEV-R15-01 control)"; echo "$UP_OUT" | grep -A3 "RED" | head -8 | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
  *"no gate changes verdict and no previewed form gains a refusal line"*"that is NOT 'nothing will go red'"*) echo "  ok   control: red under both engines for the same reason is not a change — and 'no change' says what it does not mean (DEV-R15-01)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL no preview verdict line (DEV-R15-01 control)"; echo "$UP_OUT" | tail -6 | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
esac
# ---- ADV-R16-04 (R16b): the scratch copy carries the target's refs. Fixture: a
# run whose requirement row was updated between wow/<run>/base and HEAD by a
# commit WITHOUT the run trailer — `gate-2 --close` is PASS in the repo only
# because the base branch exists. A plain clone has no such branch (only the
# checked-out one), graded the row "never updated", and the preview's "now"
# verdict was that of a ref environment the repo does not have.
TM4="$WORK/tm 4"; cp -R "$TM" "$TM4"
( cd "$TM4" && mkdir -p runs/260925-ref-r1 docs/spec \
  && printf '# SPEC ref\nrequirements: REQ-902\n' > docs/spec/SPEC-ref-v1.md \
  && { [ -f docs/REQUIREMENTS.md ] || printf '| REQ | R | S |\n|---|---|---|\n' > docs/REQUIREMENTS.md; } \
  && printf '| REQ-902 | ref fixture | OPEN |\n' >> docs/REQUIREMENTS.md \
  && git add -A >/dev/null && git commit -qm "P1: spec and row [WOW:publish]" --no-verify \
  && git branch wow/260925-ref-r1/base && git checkout -q -b wow/260925-ref-r1/int \
  && printf '# PLAN\nspec: docs/spec/SPEC-ref-v1.md\n' > runs/260925-ref-r1/PLAN.md \
  && git add -A >/dev/null && git commit -qm "plan [T:260925-ref-r1]" --no-verify )
replace_in_file "$TM4/docs/REQUIREMENTS.md" "| REQ-902 | ref fixture | OPEN |" "| REQ-902 | ref fixture | COMPLETED ev:commit{abc1234} |"
( cd "$TM4" \
  && printf '# RUN-REPORT\n\n| id | status | ref |\n|---|---|---|\n| 260925-ref-r1.T01 | PARKED | PARK-U1-01 |\n' > runs/260925-ref-r1/RUN-REPORT.md \
  && printf '| item | class | disposition |\n|---|---|---|\n| 260925-ref-r1.T01 | defer | next run |\n' > runs/260925-ref-r1/walk-G4.md \
  && git add -A >/dev/null && git commit -qm "P4 bookkeeping, no run trailer [WOW:publish]" --no-verify && git tag ref-fixture-tag )
REFS_BEFORE="$( cd "$TM4" && git for-each-ref | cksum )"
if ( cd "$TM4" && bash scripts/wow/gates.sh gate-2 --close --run 260925-ref-r1 >/dev/null 2>&1 ); then
  echo "  ok   premise: gate-2 --close is PASS in the repo itself, through wow/<run>/base...HEAD (ADV-R16-04)"; PASS=$((PASS+1))
else echo "  FAIL premise: the fixture's gate-2 --close is not PASS in the repo (ADV-R16-04)"; FAIL=$((FAIL+1)); fi
UP_OUT="$( bash "$NEWPKG3/install.sh" --check "$TM4" 2>&1 )" || true
case "$UP_OUT" in
  *"WILL GO RED  gate-2 --close --run 260925-ref-r1: PASS now, FAIL under the package engine"*) echo "  ok   the preview's 'now' is the repo's own verdict: the scratch copy has the run's base branch (ADV-R16-04)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL the preview graded gate-2 --close in a copy without wow/<run>/base — its 'now' verdict is not the repo's (ADV-R16-04)"; echo "$UP_OUT" | grep -A14 "upgrade impact" | cut -c1-220 | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
esac
case "$UP_OUT" in
  *"STAYS RED, NEW REFUSAL  gate-2 --close --run 260925-ref-r1"*|*"never updated in run 260925-ref-r1"*) echo "  FAIL the preview reports the row 'never updated' — true only of a clone with no base branch (ADV-R16-04)"; FAIL=$((FAIL+1)) ;;
  *) echo "  ok   …and no refusal that exists only in a branch-less clone is printed (ADV-R16-04)"; PASS=$((PASS+1)) ;;
esac
[ -z "$( cd "$TM4" && git status --porcelain )" ] && [ "$( cd "$TM4" && git for-each-ref | cksum )" = "$REFS_BEFORE" ] \
  && [ -z "$( cd "$TM4" && git remote )" ] && [ "$( cd "$TM4" && git worktree list | wc -l | tr -d ' ' )" = "1" ] \
  && { echo "  ok   the target (a path with a space) is untouched: no change, no ref, no remote, no worktree added (ADV-R16-04)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL --check changed the target's tree, refs, remotes or worktrees (ADV-R16-04)"; FAIL=$((FAIL+1)); }
# a ref the copy cannot reproduce (the target hides it from fetch): the block says so and prints no verdict
( cd "$TM4" && git config uploadpack.hideRefs refs/heads/wow/260925-ref-r1/base )
UP_OUT="$( bash "$NEWPKG3/install.sh" --check "$TM4" 2>&1 )" || true
case "$UP_OUT" in
  *"WILL GO RED"*|*"STAYS RED"*|*"no gate changes verdict"*) echo "  FAIL a verdict was printed from a copy that lacks one of the target's refs (ADV-R16-04)"; FAIL=$((FAIL+1)) ;;
  *"NOT previewed — the scratch copy could not reproduce the target's refs"*"refs/heads/wow/260925-ref-r1/base"*) echo "  ok   a ref that cannot be reproduced: the preview names it and prints no verdict (ADV-R16-04)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL the preview does not say which ref it could not reproduce (ADV-R16-04)"; echo "$UP_OUT" | tail -5 | cut -c1-220 | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
esac
rm -rf "$TM4"
rm -rf "$TM3" "$NEWPKG3"
# ---- engine/F-126: the seeded permission policy carries no rule the host never matches
# (python written to a file first: bash 3.2 cannot parse a heredoc inside $( ))
PY126="$WORK/f126.py"
cat > "$PY126" <<'PY'
import json, re, sys
perm = json.load(open(sys.argv[1]))["permissions"]
inert = [r for k in ("allow", "deny", "ask") for r in perm.get(k, [])
         if re.match(r"^(Write|NotebookEdit|MultiEdit|Glob|Grep)\((?!\*\))", r)]
twins = [t for t in ("Edit(./secrets/**)", "Edit(./.env)", "Edit(./.env.*)") if t not in perm["deny"]]
print("inert=%s missing-edit=%s" % (",".join(inert) or "none", ",".join(twins) or "none"))
PY
POL126="$( python3 "$PY126" "$PKG_DIR/scripts/wow/permissions-policy.json" 2>&1 )"
if [ -f "$PKG_DIR/scripts/wow/permissions-policy.json" ]; then
  case "$POL126" in "inert=none "*) echo "  ok   the policy template seeds no Write/NotebookEdit/MultiEdit/Glob/Grep path rule — the host never matches one (engine/F-126)"; PASS=$((PASS+1)) ;; *) echo "  FAIL inert path rule(s) in the seeded policy: $POL126 (engine/F-126)"; FAIL=$((FAIL+1)) ;; esac
  case "$POL126" in *"missing-edit=none") echo "  ok   control: the Edit(path) denies that do the work are all still seeded (engine/F-126)"; PASS=$((PASS+1)) ;; *) echo "  FAIL an Edit(path) deny went missing with its Write twin: $POL126 (engine/F-126)"; FAIL=$((FAIL+1)) ;; esac
fi
# ---- PO ruling 2026-12-04 (A17 walked): the engine/F-136 refusal on a FIRST
# install. A brownfield project with its own files under docs/process/ lost
# them to the prune — an untracked one for good — with one "removed" line.
B1="$(mktemp -d)"
( cd "$B1" && git init -q . && git config user.email t@t && git config user.name t \
  && mkdir -p docs/process && printf '# our release process\n' > docs/process/RELEASE.md \
  && printf '# our own formats\n' > docs/process/FORMATS.md && printf 'r\n' > README.md \
  && printf 'docs/process/scratch.tmp\n' > .gitignore \
  && git add -A >/dev/null && git commit -qm "init" \
  && printf 'not committed\n' > docs/process/NOTES.md && printf 'x\n' > docs/process/scratch.tmp )
B_OUT="$( bash "$INSTALL" "$B1" 2>&1 )"; B_RC=$?
if [ "$B_RC" -eq 6 ] && [ -f "$B1/docs/process/RELEASE.md" ] && [ -f "$B1/docs/process/NOTES.md" ] \
   && [ "$(cat "$B1/docs/process/FORMATS.md")" = "# our own formats" ]; then
  echo "  ok   REFUSED: a FIRST install into a project with its own files in a package directory exits 6 and leaves them untouched (A17, engine/F-136 class)"; PASS=$((PASS+1))
else echo "  FAIL a first install deleted or overwrote the project's own files, or did not refuse, rc=$B_RC (A17)"; echo "$B_OUT" | tail -5 | sed 's/^/       /'; FAIL=$((FAIL+1)); fi
case "$B_OUT" in
  *"docs/process/RELEASE.md (not in the package"*"docs/process/FORMATS.md (the install would OVERWRITE it)"*"docs/process/NOTES.md (not in the package"*"FIRST install"*)
    echo "  ok   the refusal names the tracked file, the UNTRACKED file and the same-named file, and says it is a first install (A17)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL the first-install refusal does not name all three files (A17)"; echo "$B_OUT" | tail -6 | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
esac
if [ ! -e "$B1/scripts/wow/gates.py" ] && [ ! -e "$B1/CLAUDE.md" ] && [ ! -d "$B1/.claude" ]; then
  echo "  ok   the first-install refusal happens before the first write (A17)"; PASS=$((PASS+1))
else echo "  FAIL the refused first install wrote something (A17)"; FAIL=$((FAIL+1)); fi
case "$B_OUT" in *"local file in a package directory: docs/process/scratch.tmp"*) echo "  ok   a GIT-IGNORED file in a package directory is named too — it is as unrecoverable as an untracked one (ADV-R20-02)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL a git-ignored project file would be deleted by the first install without being named (ADV-R20-02)"; FAIL=$((FAIL+1)) ;; esac
BC_OUT="$( bash "$INSTALL" --check "$B1" 2>&1 )"
case "$BC_OUT" in *"LOCAL    local file in a package directory: docs/process/NOTES.md"*"would be a FIRST install"*)
    echo "  ok   --check lists the same files before a first install (A17)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL --check does not list the project's own files before a first install (A17)"; FAIL=$((FAIL+1)) ;; esac
BF_OUT="$( bash "$INSTALL" --force-package "$B1" 2>&1 )"; BF_RC=$?
if [ "$BF_RC" -eq 0 ] && [ -f "$B1/scripts/wow/gates.py" ] && [ ! -e "$B1/docs/process/NOTES.md" ]; then
  case "$BF_OUT" in *"forced   local file in a package directory: docs/process/NOTES.md"*)
      echo "  ok   --force-package installs and names every file it overwrote or deleted (A17)"; PASS=$((PASS+1)) ;;
    *) echo "  FAIL --force-package did not name what it destroyed (A17)"; FAIL=$((FAIL+1)) ;; esac
else echo "  FAIL --force-package did not complete a first install, rc=$BF_RC (A17)"; FAIL=$((FAIL+1)); fi
B2="$(mktemp -d)"
( cd "$B2" && git init -q . && git config user.email t@t && git config user.name t \
  && mkdir -p docs/process docs/guides && cp "$PKG_DIR/docs/process/LANES.md" docs/process/LANES.md \
  && printf '# guide\n' > docs/guides/HOWTO.md && git add -A >/dev/null && git commit -qm "init" )
B2_OUT="$( bash "$INSTALL" "$B2" 2>&1 )"; B2_RC=$?
if [ "$B2_RC" -eq 0 ] && [ -f "$B2/docs/guides/HOWTO.md" ] && [ -f "$B2/scripts/wow/gates.py" ]; then
  echo "  ok   control: a first install beside the project's OTHER documentation, and over a byte-identical package file, is not refused (A17)"; PASS=$((PASS+1))
else echo "  FAIL a clean first install was refused, rc=$B2_RC (A17)"; echo "$B2_OUT" | tail -5 | sed 's/^/       /'; FAIL=$((FAIL+1)); fi
rm -rf "$B1" "$B2"

# ---- advisor/F-211: a shipped machine file names no run id ------------------
PY211="$WORK/f211.py"
cat > "$PY211" <<'PY'
import json, os, re, sys
root = sys.argv[1]
F = json.load(open(os.path.join(root, "scripts", "wow", "formats.json"), encoding="utf-8"))
pat = re.compile(r"(?<![0-9A-Za-z-])" + F["ids_expanded"]["run_core"] + r"(?![0-9A-Za-z])")
for rel in ("scripts/wow/formats.json", "scripts/wow/gates.py", "scripts/wow/gates.sh", "scripts/wow/status.mjs",
            "scripts/wow/permissions-policy.json", "install.sh"):
    p = os.path.join(root, rel)
    if not os.path.isfile(p):
        continue
    for i, ln in enumerate(open(p, encoding="utf-8", errors="replace"), 1):
        for m in pat.finditer(ln):
            print("%s:%d %s" % (rel, i, m.group(0)))
PY
RID_HITS="$( python3 "$PY211" "$PKG_DIR" 2>&1 )"
[ -z "$RID_HITS" ] \
  && { echo "  ok   no shipped machine file (engine, formats, policy, installer) carries a run-id-shaped token (advisor/F-211)"; PASS=$((PASS+1)); } \
  || { echo "  FAIL a shipped file names a run id — it resolves to nothing in a consumer (advisor/F-211):"; echo "$RID_HITS" | sed 's/^/       /'; FAIL=$((FAIL+1)); }
finish
