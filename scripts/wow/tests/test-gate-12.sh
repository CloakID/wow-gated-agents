#!/usr/bin/env bash
# GATE-12 negative test — the obligation block at /wow-spec (FORMATS §12).
#
# The gate's job: a new-feature spec is refused while a blocks-new-feature-work
# obligation is open. The controls rule out the two ways it could cheat:
# an advisory row must NOT refuse (or the gate is just an off switch), and a
# discharged row must NOT refuse (or nothing can ever be worked off).
source "$(dirname "$0")/lib.sh"
FIX="$(setup_fixture_repo)"
echo "GATE-12"

gaps() { mkdir -p "$FIX/docs"; cat > "$FIX/docs/GAPS.md"; }
HDR='| id | tag | owner | effect | successor | discharge | ev |
|---|---|---|---|---|---|---|'

# Subject-absent: no registry is not "no obligations".
assert_rejects "no docs/GAPS.md at all (subject-absent)" "$FIX" "not a pass" gate-12 --kind feature

# Positive control 1: an empty registry is a valid registry.
gaps <<< "$HDR"
assert_accepts "empty registry, feature spec" "$FIX" gate-12 --kind feature

# The core refusal.
gaps << G
$HDR
| OBL-T-01 | impl_gap | maintainer | blocks-new-feature-work | fix run | engine lands | ev:commit{abc1234} |
G
assert_rejects "open blocking row refuses a feature spec" "$FIX" "OBL-T-01" gate-12 --kind feature
assert_rejects "default kind is feature (safe default)" "$FIX" "OBL-T-01" gate-12

# Exemption path: discharge specs must name what they discharge.
assert_rejects "fix spec without --ref" "$FIX" "exempt only when it references" gate-12 --kind fix
assert_rejects "fix spec referencing a non-open id" "$FIX" "exempt only when it references" gate-12 --kind fix --ref OBL-T-99
assert_accepts "fix spec referencing the open obligation" "$FIX" gate-12 --kind fix --ref OBL-T-01
assert_accepts "audit spec referencing the open obligation" "$FIX" gate-12 --kind audit --ref OBL-T-01
# engine/F-129 + advisor/F-214 (v0.7.7): a reference is not a discharge.
assert_output "the exempt line says the obligation STAYS OPEN (engine/F-129)" "$FIX" \
  "the obligation stays open" gate-12 --kind probe --ref OBL-T-01
F129_OUT="$( cd "$FIX" && scripts/wow/gates.sh gate-12 --kind fix --ref OBL-T-01 2>&1; scripts/wow/gates.sh gate-12 --kind fix 2>&1 )"
case "$F129_OUT" in
  *discharging*|*"exemption applies"*) echo "  FAIL GATE-12 still calls an exempt spec 'discharging' (engine/F-129)"; FAIL=$((FAIL+1)) ;;
  *"exempt from the block"*) echo "  ok   neither the exempt line nor the refusal says 'discharging' (engine/F-129)"; PASS=$((PASS+1)) ;;
  *) echo "  FAIL exempt line not found (engine/F-129)"; echo "$F129_OUT" | sed 's/^/       /'; FAIL=$((FAIL+1)) ;;
esac

# Control 2: advisory does not block — or the gate is an off switch.
gaps << G
$HDR
| OBL-T-02 | test_gap | maintainer | advisory | later | tests exist | ev:commit{abc1234} |
G
assert_accepts "advisory-only registry, feature spec" "$FIX" gate-12 --kind feature

# Control 3: a discharged row (struck id) does not block.
gaps << G
$HDR
| ~~OBL-T-01~~ | impl_gap | maintainer | blocks-new-feature-work | fix run | engine lands | ev:commit{abc1234} discharged ev:commit{def5678} |
G
assert_accepts "discharged blocking row, feature spec" "$FIX" gate-12 --kind feature

# Closed enum: an unrecognized effect fails LOUDLY, never as non-blocking
# (v0.5.6, pilot N3 — the silent downgrade was the bad failure mode).
gaps << G
$HDR
| OBL-T-03 | impl_gap | maintainer | blocks-pilot-reinstall | later | later | ev:commit{abc1234} |
G
assert_rejects "effect outside the closed vocabulary fails loudly" "$FIX" "closed vocabulary" gate-12 --kind feature

# blocks-install is install.sh's consumer, not gate-12's: it must not refuse a spec.
gaps << G
$HDR
| OBL-T-04 | process_debt | PO | blocks-install (scope: *) | merge | merged | ev:commit{abc1234} |
G
assert_accepts "blocks-install row does not refuse a spec (wrong consumer)" "$FIX" gate-12 --kind feature

# review FR-1: a registry whose rows the schema cannot read must fail LOUDLY,
# never parse as an empty (= permissive) registry. This is frisbii's real
# legacy table shape: 5 columns, G-nn ids.
gaps << G
| # | Taxonomy | Gap | Owner | Discharge |
|---|---|---|---|---|
| G-17 | framework-defect | gate-6 vacuous without plan | upstream | fixed upstream |
| G-11 | framework-defect | gate-2 scope | upstream | merged |
G
assert_rejects "legacy 5-column G-nn registry fails loudly, not as empty" "$FIX" "cells" gate-12 --kind feature

# verifier F9: loudness must not depend on the id casing or existence of ids.
gaps << G
| # | Taxonomy | Gap | Owner | Discharge |
|---|---|---|---|---|
| g-17 | framework-defect | lowercase ids | upstream | later |
| 12 | numeric | numeric ids | upstream | later |
G
assert_rejects "lowercase/numeric-id table fails loudly, not as empty" "$FIX" "cannot read" gate-12 --kind feature

printf 'Known gaps:\n- the webhook ordering is unverified\n- backups do not cover engine DB\n' > "$FIX/docs/GAPS.md"
assert_rejects "prose registry (no table) fails loudly" "$FIX" "no table" gate-12 --kind feature

# The design stands: an EMPTY table (header + separator, zero rows) is a valid registry.
gaps <<< "$HDR"
assert_accepts "empty table remains a valid empty registry (control)" "$FIX" gate-12 --kind feature

# Unknown kind is an error, not a bypass.
assert_rejects "unknown --kind" "$FIX" "unknown --kind" gate-12 --kind yolo


# ---- PF-c (pilot #2, v0.6.1): GAPS.md is single-table by construction -------
# A second table whose first cells are id-shaped is read as (malformed) gap
# rows — deliberate per FR-1 — and the failure message must SAY so, because it
# surfaces late, from an edit that looks like formatting.
gaps << G
$HDR
| D-DEFERRED-03 | Postgres KB, PLAT-M3-10..13 |
G
assert_rejects "second id-shaped table: message states the single-table rule" "$FIX" \
  "exactly ONE table" gate-12 --kind feature

# Control: the same row with a backticked id is a mention and parses clean —
# alongside a real obligation row, as in any live registry (F9's zero-row
# detector is a different guard and keeps its own tests above).
gaps << G
$HDR
| OBL-T-42 | impl_gap | m | advisory | run | lands | ev:commit{abc1234} |
| \`D-DEFERRED-03\` | Postgres KB, PLAT-M3-10..13 |
G
assert_accepts "backticked ids in a second table are mentions (control)" "$FIX" gate-12 --kind feature

# ---- F-44 (v0.7.1): a row with MORE cells than the schema is refused --------
# zip() silently discarded every cell past the seventh: an unescaped pipe in a
# citation deleted the discharge column from the registry the gates read while
# the rendered file still showed it.
gaps << G
$HDR
| OBL-T-50 | impl_gap | m | blocks-new-feature-work | run | lands | ev:cmd{kubectl get pods | grep -c Running => 3 @2026-09-12} |
G
assert_rejects "unescaped pipe splits the row — refused naming the pipe (F-44)" "$FIX" \
  "unescaped" gate-12 --kind feature
# Control: the escaped form is the same citation, and the row (including its
# blocking effect) is read whole.
gaps << G
$HDR
| OBL-T-50 | impl_gap | m | blocks-new-feature-work | run | lands | ev:cmd{kubectl get pods \| grep -c Running => 3 @2026-09-12} |
G
assert_rejects "escaped pipe: the row parses WHOLE and still blocks (F-44 control)" "$FIX" \
  "open blocks-new-feature-work obligation(s): OBL-T-50" gate-12 --kind feature

# ---- F-53 (v0.7.2): the remediation kind — repairing a prior run's defect
# discharges no blocker, so its proof points at the DEFECT RECORD instead.
gaps << G
$HDR
| OBL-T-60 | impl_gap | m | blocks-new-feature-work | run | lands | ev:commit{abc1234} |
G
mkdir -p "$FIX/runs/260916-x-r1"
printf 'verifier raised PARK-U3-04: runner-scoped declaration\n' > "$FIX/runs/260916-x-r1/RUN-REPORT.md"
assert_accepts "remediation referencing a recorded defect passes the freeze (F-53)" "$FIX" \
  gate-12 --kind remediation --ref PARK-U3-04
assert_rejects "remediation ref that is on record NOWHERE" "$FIX" \
  "resolves to NO recorded defect" gate-12 --kind remediation --ref PARK-U9-99
assert_rejects "remediation ref outside every defect-record shape" "$FIX" \
  "matches no defect-record shape" gate-12 --kind remediation --ref sprint-cleanup
assert_rejects "remediation without --ref" "$FIX" \
  "requires --ref" gate-12 --kind remediation
printf 'prose discussing \x60PARK-U5-05\x60 only\n' >> "$FIX/runs/260916-x-r1/RUN-REPORT.md"
assert_rejects "a backticked defect id is a mention, not a record (F-53 control)" "$FIX" \
  "resolves to NO recorded defect" gate-12 --kind remediation --ref PARK-U5-05

# ---- F-55 (v0.7.2): ids.obligation gains a consumer — an OBL- row id the
# pattern cannot read is loud, so the declaration can never again be wrong
# and inert at once. OBL-PLAT-134 (three digits) is the live id that broke it.
gaps << G
$HDR
| OBL-PLAT-134 | impl_gap | m | advisory | run | lands | ev:commit{abc1234} |
G
assert_accepts "three-digit obligation id matches the widened pattern (F-55)" "$FIX" \
  gate-12 --kind feature
gaps << G
$HDR
| OBL-x-01 | impl_gap | m | blocks-new-feature-work | run | lands | ev:commit{abc1234} |
G
assert_rejects "OBL- id the pattern cannot read is loud, not silently non-blocking (F-55)" "$FIX" \
  "does not match ids.obligation" gate-12 --kind feature
# ---- platform/F-83 (v0.7.5): GATE-12 states its subject
gaps << G
$HDR
| OBL-T-01 | impl_gap | m | advisory | run | lands | ev:commit{abc1234} |
G
assert_output "a readable registry states its row count (platform/F-83)" "$FIX" \
  "subject: 1 registry row(s)" gate-12 --kind feature
# ---- prodsim/F-143 (v0.7.7, OBL-PKG-16): an effect cell is not a release valve
FIX143="$(setup_fixture_repo)"
gaps143() { mkdir -p "$FIX143/docs"; cat > "$FIX143/docs/GAPS.md"; }
commit143() { ( cd "$FIX143" && git add -A >/dev/null && git commit -qm "$1 [WOW:publish]" --no-verify ); }
gaps143 << G
$HDR
| OBL-T-83 | impl_gap | maintainer | blocks-new-feature-work | audit run | audit lands | ev:commit{abc1234} |
| OBL-T-84 | test_gap | maintainer | advisory | later | tests exist | ev:commit{abc1234} |
G
commit143 "registry"
assert_rejects "premise: the committed blocking row refuses a feature spec (prodsim/F-143)" "$FIX143" \
  "OBL-T-83" gate-12 --kind feature
replace_in_file "$FIX143/docs/GAPS.md" "| blocks-new-feature-work | audit run" "| advisory | audit run"
assert_rejects "an UNCOMMITTED flip of an open row's effect to advisory does not release the block (prodsim/F-143)" "$FIX143" \
  "effect changed blocks-new-feature-work → advisory since HEAD without a witness" gate-12 --kind feature
commit143 "flip"
assert_rejects "a COMMITTED flip with no witness does not release the block either (prodsim/F-143)" "$FIX143" \
  "OBL-T-83: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
assert_rejects "the unwitnessed release refuses every kind — the registry is not readable as truth (prodsim/F-143)" "$FIX143" \
  "without a witness" gate-12 --kind fix --ref OBL-T-83
# ADV-R15b-04 (R15b): this case used to PASS on the row's pre-existing
# evidence citation standing BEFORE the note — the finding is that the old
# expectation was wrong (the citation of the ruling was never demanded).
replace_in_file "$FIX143/docs/GAPS.md" "| ev:commit{abc1234} |
| OBL-T-84" "| ev:commit{abc1234} effect: blocks-new-feature-work→advisory 2026-12-01 |
| OBL-T-84"
assert_rejects "the effect note resting on the row's PRE-EXISTING citation is not a witness — the ruling's citation follows the note (ADV-R15b-04)" "$FIX143" \
  "followed, in the same cell, by the ev: citation of the ruling" gate-12 --kind feature
replace_in_file "$FIX143/docs/GAPS.md" "→advisory 2026-12-01 |" "→advisory 2026-12-01 ev:commit{def5678} |"
assert_accepts "the same flip WITH the effect note and an ev: citation in the row is a witnessed re-classification (prodsim/F-143)" "$FIX143" \
  gate-12 --kind feature
# ADV-R15b-04: a later, unrelated registry commit does not forgive the release
replace_in_file "$FIX143/docs/GAPS.md" " ev:commit{def5678} |" " |"
printf '\n' >> "$FIX143/docs/GAPS.md"
commit143 "trailing newline"
assert_rejects "an unwitnessed release is NOT forgiven by a later unrelated commit to the registry (ADV-R15b-04)" "$FIX143" \
  "OBL-T-83: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
printf '\n' >> "$FIX143/docs/GAPS.md"
commit143 "another unrelated commit"
assert_rejects "…nor by two of them (ADV-R15b-04)" "$FIX143" \
  "a later commit to the registry does not forgive the release" gate-12 --kind feature
replace_in_file "$FIX143/docs/GAPS.md" "→advisory 2026-12-01 |" "→advisory 2026-12-01 ev:commit{def5678} |"
assert_accepts "control: the witness, added later, clears it (ADV-R15b-04)" "$FIX143" gate-12 --kind feature
# ADV-R15b-04: a shallow clone says what it could not check
SH143="$(mktemp -d)"
( cd "$FIX143" && git add -A >/dev/null && git commit -qm "witnessed [WOW:publish]" --no-verify )
git clone -q --depth 1 "file://$FIX143" "$SH143/c" >/dev/null 2>&1
assert_output "a SHALLOW clone states that the witness check is incomplete (ADV-R15b-04)" "$SH143/c" \
  "INCOMPLETE: this is a SHALLOW clone" gate-12 --kind feature
case "$(cd "$FIX143" && bash scripts/wow/gates.sh gate-12 --kind feature 2>&1)" in
  *"effect-witness check"*) echo "  FAIL control: a full clone with a readable history printed an effect-witness limit note (ADV-R15b-04)"; FAIL=$((FAIL+1)) ;;
  *) echo "  ok   control: a full clone prints no effect-witness limit note (ADV-R15b-04)"; PASS=$((PASS+1)) ;;
esac
rm -rf "$SH143"
replace_in_file "$FIX143/docs/GAPS.md" " ev:commit{def5678} |" " |"
replace_in_file "$FIX143/docs/GAPS.md" "effect: blocks-new-feature-work→advisory 2026-12-01" "the note is \`effect: blocks-new-feature-work→advisory 2026-12-01\`"
assert_rejects "control: a backticked effect note is a mention, not a witness (prodsim/F-143)" "$FIX143" \
  "without a witness" gate-12 --kind feature
gaps143 << G
$HDR
| OBL-T-83 | impl_gap | maintainer | advisory | audit run | audit lands | effect: blocks-new-feature-work→advisory 2026-12-01, the PO said so |
| OBL-T-84 | test_gap | maintainer | advisory | later | tests exist | ev:commit{abc1234} |
G
assert_rejects "control: the effect note with NO ev: citation in the row is not a witness (prodsim/F-143)" "$FIX143" \
  "without a witness" gate-12 --kind feature
# controls: the ordinary ways a registry changes are untouched
gaps143 << G
$HDR
| ~~OBL-T-83~~ | impl_gap | maintainer | blocks-new-feature-work | audit run | audit lands | ev:commit{abc1234} discharged ev:commit{def5678} |
| OBL-T-84 | test_gap | maintainer | blocks-new-feature-work | later | tests exist | ev:commit{abc1234} |
G
assert_rejects "control: a strike is a discharge and a TIGHTENED row needs no witness — only the now-blocking row refuses (prodsim/F-143)" "$FIX143" \
  "open blocks-new-feature-work obligation(s): OBL-T-84" gate-12 --kind feature
rm -rf "$FIX143"

# ---- ADV-R16-01 (R16b): a RESTORED cell is clean again — the walk kept the
# release for ever, and "restore the cell" is the remedy the refusal prints.
FIXR="$(setup_fixture_repo)"
gapsR() { mkdir -p "$FIXR/docs"; cat > "$FIXR/docs/GAPS.md"; }
commitR() { ( cd "$FIXR" && git add -A >/dev/null && git commit -qm "$1 [WOW:publish]" --no-verify ); }
# v0.7.8: a scenario that replaces the registry wholesale starts from a fresh
# repository - dropping the last scenario's open rows is itself refused now.
freshR() { rm -rf "$FIXR"; FIXR="$(setup_fixture_repo)"; }
rowR() { printf '%s\n| OBL-T-83 | impl_gap | maintainer | %s | audit run | audit lands | ev:commit{abc1234} |\n' "$HDR" "$1"; }
rowR blocks-new-feature-work | gapsR; commitR "registry"
rowR advisory | gapsR; commitR "flip, no witness"
assert_rejects "premise: the committed unwitnessed flip is refused (ADV-R16-01)" "$FIXR" \
  "OBL-T-83: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
assert_rejects "the refusal names the value to restore (ADV-R16-01)" "$FIXR" \
  "restore the cell to blocks-new-feature-work" gate-12 --kind fix --ref OBL-T-83
rowR blocks-new-feature-work | gapsR
assert_accepts "the cell RESTORED in the worktree: the fix run under the blocker is let through again (ADV-R16-01)" "$FIXR" \
  gate-12 --kind fix --ref OBL-T-83
commitR "restore"
assert_accepts "flip committed, restore committed: the registry is readable again — fix --ref passes (ADV-R16-01)" "$FIXR" \
  gate-12 --kind fix --ref OBL-T-83
assert_rejects "…and a feature spec is refused for the OPEN BLOCKER, not for a witness (ADV-R16-01)" "$FIXR" \
  "open blocks-new-feature-work obligation(s): OBL-T-83" gate-12 --kind feature
printf '\n' >> "$FIXR/docs/GAPS.md"; commitR "unrelated commit after the restore"
assert_accepts "the restore stays clean across a later unrelated registry commit (ADV-R16-01)" "$FIXR" \
  gate-12 --kind fix --ref OBL-T-83
# controls: a restore does not buy the NEXT release, and the rule is not
# "compare with the row's first value only"
rowR advisory | gapsR; commitR "second flip, no witness"
assert_rejects "control: a second unwitnessed flip after the restore is refused again (ADV-R16-01)" "$FIXR" \
  "OBL-T-83: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
printf '\n' >> "$FIXR/docs/GAPS.md"; commitR "unrelated commit, still flipped"
assert_rejects "control: flip, unrelated commit, still flipped — refused (ADV-R16-01, ADV-R15b-04)" "$FIXR" \
  "without a witness" gate-12 --kind feature
replace_in_file "$FIXR/docs/GAPS.md" "| ev:commit{abc1234} |" "| ev:commit{abc1234} effect: blocks-new-feature-work→advisory 2026-12-04 ev:attest{PO: \"advisory\" @2026-12-04} |"
assert_accepts "control: the same flip WITH its witness passes (ADV-R16-01)" "$FIXR" gate-12 --kind feature
{ printf '%s\n' "$HDR"
  printf '| ~~OBL-T-83~~ | impl_gap | maintainer | advisory | audit run | audit lands | ev:commit{abc1234} discharged ev:commit{def5678} |\n'
  printf '| OBL-T-85 | test_gap | maintainer | advisory | later | tests exist | ev:commit{abc1234} |\n'; } | gapsR
commitR "strike 83, 85 born advisory"
assert_accepts "control: a STRUCK row owes no witness and a row BORN advisory is not a release (ADV-R16-01)" "$FIXR" \
  gate-12 --kind feature
replace_in_file "$FIXR/docs/GAPS.md" "| OBL-T-85 | test_gap | maintainer | advisory |" "| OBL-T-85 | test_gap | maintainer | blocks-new-feature-work |"
commitR "85 tightened"
replace_in_file "$FIXR/docs/GAPS.md" "| OBL-T-85 | test_gap | maintainer | blocks-new-feature-work |" "| OBL-T-85 | test_gap | maintainer | advisory |"
commitR "85 released again, no witness"
assert_rejects "control: born advisory, TIGHTENED, then released — back at its first value is not 'restored': the block it left is what counts (ADV-R16-01)" "$FIXR" \
  "OBL-T-85: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
replace_in_file "$FIXR/docs/GAPS.md" "| OBL-T-85 | test_gap | maintainer | advisory |" "| OBL-T-85 | test_gap | maintainer | blocks-install |"
assert_rejects "control: moving to ANOTHER blocking value is not a restore either (ADV-R16-01)" "$FIXR" \
  "OBL-T-85: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
# ---- ADV-R17-01 (R17b): restoring the LATEST release must not forget an EARLIER one.
# blocks-new-feature-work → blocks-install → advisory → blocks-install laundered the
# feature freeze: the middle refusal said "restore the cell to blocks-install" and
# following it ended GREEN with no witness.
freshR
{ printf '%s\n' "$HDR"
  printf '| OBL-T-86 | impl_gap | maintainer | blocks-new-feature-work | audit run | audit lands | ev:commit{abc1234} |\n'; } | gapsR
commitR "86 born blocking feature work"
replace_in_file "$FIXR/docs/GAPS.md" "| OBL-T-86 | impl_gap | maintainer | blocks-new-feature-work |" "| OBL-T-86 | impl_gap | maintainer | blocks-install |"
commitR "86 first release: to blocks-install, no witness"
assert_rejects "premise: the first release is refused, origin named (ADV-R17-01)" "$FIXR" \
  "OBL-T-86: effect changed blocks-new-feature-work → blocks-install" gate-12 --kind feature
replace_in_file "$FIXR/docs/GAPS.md" "| OBL-T-86 | impl_gap | maintainer | blocks-install |" "| OBL-T-86 | impl_gap | maintainer | advisory |"
commitR "86 second release: to advisory"
assert_rejects "a second release keeps the FIRST origin: the remedy names blocks-new-feature-work, not the middle value (ADV-R17-01)" "$FIXR" \
  "restore the cell to blocks-new-feature-work" gate-12 --kind feature
replace_in_file "$FIXR/docs/GAPS.md" "| OBL-T-86 | impl_gap | maintainer | advisory |" "| OBL-T-86 | impl_gap | maintainer | blocks-install |"
commitR "86 back to the MIDDLE value"
assert_rejects "restoring the middle value does not launder the first release (ADV-R17-01)" "$FIXR" \
  "OBL-T-86: effect changed blocks-new-feature-work → blocks-install" gate-12 --kind feature
replace_in_file "$FIXR/docs/GAPS.md" "| OBL-T-86 | impl_gap | maintainer | blocks-install |" "| OBL-T-86 | impl_gap | maintainer | blocks-new-feature-work |"
commitR "86 back at its origin"
assert_rejects "back at the ORIGIN the witness is no longer owed — the gate refuses for the open blocker instead (ADV-R17-01 control)" "$FIXR" \
  "open blocks-new-feature-work obligation(s): OBL-T-86" gate-12 --kind feature
assert_accepts "… and a fix run under the blocker is let through (ADV-R17-01 control)" "$FIXR" \
  gate-12 --kind fix --ref OBL-T-86
# ---- R17b (ADV-R17-01, ADV-R18-01, -02, -03): the rule is per change, on the path
# the row took — every release still standing owes its OWN note, a step off a
# non-blocking value is free, and only a return to a blocking value it left cancels.
Wfi='effect: blocks-new-feature-work→blocks-install 2026-12-01 ev:attest{PO: "install only" @2026-12-01}'
Wia='effect: blocks-install→advisory 2026-12-04 ev:attest{PO: "advisory" @2026-12-04}'
Wfa='effect: blocks-new-feature-work→advisory 2026-12-02 ev:attest{PO: "advisory" @2026-12-02}'
Wai='effect: advisory→blocks-install 2026-12-03 ev:attest{PO: "install" @2026-12-03}'
rowN() { printf '| OBL-T-%s | impl_gap | maintainer | %s | audit run | audit lands | ev:commit{abc1234} %s |\n' "$1" "$2" "$3"; }
F=blocks-new-feature-work; I=blocks-install; A=advisory
# valid work — four committed versions, every release witnessed or restored
freshR
{ printf '%s\n' "$HDR"; rowN 87 $F ""; rowN 88 $F ""; rowN 93 $I ""; } | gapsR; commitR "valid rows born"
{ printf '%s\n' "$HDR"; rowN 87 $I "$Wfi"; rowN 88 $A "$Wfa"; rowN 93 $F ""; } | gapsR; commitR "valid rows step 2"
{ printf '%s\n' "$HDR"; rowN 87 $A "$Wfi $Wia"; rowN 88 $I "$Wfa"; rowN 93 $A ""; } | gapsR; commitR "valid rows step 3"
{ printf '%s\n' "$HDR"; rowN 87 $A "$Wfi $Wia"; rowN 88 $A "$Wfa $Wia"; rowN 93 $I ""; } | gapsR; commitR "valid rows step 4"
assert_accepts "two rulings, one note each; a witnessed release, a tightening, a second witnessed release; two unwitnessed steps undone by a return to the origin — all pass (R17b)" "$FIXR" \
  gate-12 --kind feature
{ printf '%s\n' "$HDR"; rowN 87 $A "$Wia"; rowN 88 $A "$Wfa $Wia"; rowN 93 $I ""; } | gapsR
assert_rejects "the note of an EARLIER ruling stays in the row: replaced by the later note, that release is unwitnessed again (ADV-R18-03)" "$FIXR" \
  "OBL-T-87: effect changed blocks-new-feature-work → blocks-install" gate-12 --kind feature
# refused shapes — one row each, four committed versions
{ printf '%s\n' "$HDR"; rowN 90 $F ""; rowN 91 $F ""; rowN 89 $I ""; rowN 92 $F ""; rowN 95 $I ""; rowN 96 $I ""; rowN 97 $F ""; rowN 98 $F ""; } | gapsR; commitR "refused rows born"
{ printf '%s\n' "$HDR"; rowN 90 $I ""; rowN 91 $I "$Wfi"; rowN 89 $A "$Wfi"; rowN 92 $A ""; rowN 95 $A "$Wia"; rowN 96 $A "$Wai"; rowN 97 $A "$Wfa"; rowN 98 $A "$Wfa"; } | gapsR; commitR "refused rows step 2"
{ printf '%s\n' "$HDR"; rowN 90 $A "$Wia"; rowN 91 $A "$Wfi"; rowN 89 $A "$Wfi"; rowN 92 $I ""; rowN 95 $F "$Wia"; rowN 96 $A "$Wai"; rowN 97 $F "$Wfa"; rowN 98 $I "$Wfa"; } | gapsR; commitR "refused rows step 3"
{ printf '%s\n' "$HDR"; rowN 90 $A "$Wia"; rowN 91 $A "$Wfi"; rowN 89 $A "$Wfi"; rowN 92 $I ""; rowN 95 $A "$Wia"; rowN 96 $A "$Wai"; rowN 97 $I "$Wfa"; rowN 98 $A "$Wfa"; } | gapsR; commitR "refused rows step 4"
assert_rejects "a chain whose FIRST release has no note (R17b)" "$FIXR" \
  "OBL-T-90: effect changed blocks-new-feature-work → blocks-install" gate-12 --kind feature
assert_rejects "a chain whose LATER release has no note — the first note does not buy the next step (ADV-R18-02)" "$FIXR" \
  "OBL-T-91: effect changed blocks-install → advisory" gate-12 --kind feature
assert_rejects "a note for ANOTHER edge does not witness this release (R17b)" "$FIXR" \
  "OBL-T-89: effect changed blocks-install → advisory" gate-12 --kind feature
assert_rejects "an unwitnessed release, then a tightening to the OTHER blocking value: tightening does not launder (R17b)" "$FIXR" \
  "OBL-T-92: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
assert_rejects "one witnessed release does not cover a later tighten-and-release (ADV-R18-01)" "$FIXR" \
  "OBL-T-95: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
assert_rejects "a note is DIRECTED: advisory→blocks-install does not witness blocks-install→advisory (ADV-R18-02)" "$FIXR" \
  "OBL-T-96: effect changed blocks-install → advisory" gate-12 --kind feature
assert_rejects "witnessed release, restore, then a move to the other blocking value: the stale note is not its witness (ADV-R18-01, shape B2)" "$FIXR" \
  "OBL-T-97: effect changed blocks-new-feature-work → blocks-install" gate-12 --kind feature
assert_rejects "witnessed release, tightened to the other value, released again unwitnessed (ADV-R18-01, shape B1)" "$FIXR" \
  "OBL-T-98: effect changed blocks-install → advisory" gate-12 --kind feature
rm -rf "$FIXR"

# ---- ADV-R16-05 (R16b): the rule's start does not move with commit timing —
# the baseline is the registry as committed just before the rule arrived.
FIXU="$(mktemp -d)"
gU() { ( cd "$FIXU" && bash scripts/wow/gates.sh "$@" 2>&1 ); }
commitU() { ( cd "$FIXU" && git add -A >/dev/null && git commit -qm "$1 [WOW:publish]" --no-verify ); }
rowsU() { printf '%s\n| OBL-PAY-01 | impl_gap | maintainer | %s | audit run | audit lands | ev:commit{abc1234} |\n| OBL-PAY-02 | impl_gap | maintainer | %s | audit run | audit lands | ev:commit{abc1234} |\n' "$HDR" "$1" "$2" > "$FIXU/docs/GAPS.md"; }
( cd "$FIXU" && git init -q . && git config user.email t@t && git config user.name t && mkdir -p docs scripts/wow )
printf '{"migrated_from_gsd": false}\n' > "$FIXU/scripts/wow/wow.config.json"
rowsU blocks-new-feature-work blocks-install; commitU "registry, before the rule exists"
rowsU advisory blocks-install; commitU "PAY-01 re-tiered months ago — pre-rule practice"
cp "$WOW_DIR/gates.py" "$WOW_DIR/gates.sh" "$WOW_DIR/formats.json" "$FIXU/scripts/wow/"
assert_accepts "upgrade installed, NOT committed: a flip made before the rule is not graded (ADV-R16-05)" "$FIXU" \
  gate-12 --kind feature
assert_output "…and the verdict says what was compared (ADV-R16-05)" "$FIXU" \
  "compared the worktree with HEAD only: this rule is installed but not committed yet" gate-12 --kind feature
rowsU advisory advisory
assert_rejects "control: upgrade not committed, a flip made NOW (worktree) is graded (ADV-R16-05)" "$FIXU" \
  "OBL-PAY-02: effect changed blocks-install → advisory since HEAD" gate-12 --kind feature
commitU "chore: upgrade — and PAY-02 flipped in the same commit"
assert_rejects "the SAME flip, committed together with the upgrade, is still graded — same verdict on both sides of the commit (ADV-R16-05)" "$FIXU" \
  "OBL-PAY-02: effect changed blocks-install → advisory" gate-12 --kind feature
case "$(gU gate-12 --kind feature)" in
  *"OBL-PAY-01"*) echo "  FAIL the pre-rule flip of OBL-PAY-01 was graded after the upgrade commit (ADV-R16-05)"; FAIL=$((FAIL+1)) ;;
  *) echo "  ok   the pre-rule flip of OBL-PAY-01 is graded on neither side of the upgrade commit (ADV-R16-05)"; PASS=$((PASS+1)) ;;
esac
rowsU advisory blocks-install; commitU "PAY-02 restored"
assert_accepts "upgrade committed, PAY-02 restored: PASS — the pre-rule flip stays ungraded (ADV-R16-05)" "$FIXU" \
  gate-12 --kind feature
case "$(gU gate-12 --kind feature)" in
  *"effect-witness check"*) echo "  FAIL a committed rule still printed a witness-scope note (ADV-R16-05)"; FAIL=$((FAIL+1)) ;;
  *) echo "  ok   control: once the rule is committed no witness-scope note is printed (ADV-R16-05)"; PASS=$((PASS+1)) ;;
esac
rowsU advisory advisory; commitU "PAY-02 flipped after the rule"
assert_rejects "control: a flip committed AFTER the rule arrived is graded (ADV-R16-05)" "$FIXU" \
  "OBL-PAY-02: effect changed blocks-install → advisory" gate-12 --kind feature
rm -rf "$FIXU"
# ---- macOS run 2026-12-04: the witness walk located formats.json relative to
# the repo root with two spellings of one path — `git rev-parse --show-toplevel`
# resolves symlinks, the script path does not — so in a repo reached through a
# LINK (every macOS temp dir: /var → /private/var) the rule's commit was never
# found and committed releases were not graded (29 of this file's tests red on
# macOS, green on Linux). This fixture is reached through a link on any OS.
SYMB="$(mktemp -d)"; mkdir "$SYMB/real"; ln -s "$SYMB/real" "$SYMB/link"; FIXS="$SYMB/link/repo"; mkdir "$FIXS"
( cd "$FIXS" && git init -q . && git config user.email t@t && git config user.name t && mkdir -p docs scripts/wow \
  && cp "$WOW_DIR/gates.py" "$WOW_DIR/gates.sh" "$WOW_DIR/formats.json" scripts/wow/ \
  && printf '{"migrated_from_gsd": false}\n' > scripts/wow/wow.config.json \
  && git add -A >/dev/null && git commit -qm "fixture [WOW:publish]" --no-verify )
printf '%s\n| OBL-T-110 | impl_gap | maintainer | blocks-install | audit run | audit lands | ev:commit{abc1234} |\n' "$HDR" > "$FIXS/docs/GAPS.md"
( cd "$FIXS" && git add -A >/dev/null && git commit -qm "row born blocking [WOW:publish]" --no-verify )
printf '%s\n| OBL-T-110 | impl_gap | maintainer | advisory | audit run | audit lands | ev:commit{abc1234} |\n' "$HDR" > "$FIXS/docs/GAPS.md"
( cd "$FIXS" && git add -A >/dev/null && git commit -qm "released, no witness [WOW:publish]" --no-verify )
assert_rejects "a COMMITTED unwitnessed release is refused in a repo reached through a linked path (macOS run 2026-12-04)" "$FIXS" \
  "OBL-T-110: effect changed blocks-install → advisory" gate-12 --kind feature
case "$( cd "$FIXS" && bash scripts/wow/gates.sh gate-12 --kind feature 2>&1 )" in
  *"installed but not committed yet"*) echo "  FAIL through a linked path the committed rule is reported as not committed (macOS run 2026-12-04)"; FAIL=$((FAIL+1)) ;;
  *) echo "  ok   through a linked path the committed rule is found — no 'not committed yet' note (macOS run 2026-12-04)"; PASS=$((PASS+1)) ;;
esac
rm -rf "$SYMB"

# ---- OBL-PKG-38 (v0.7.8): the exhaustive MODEL of the effect-witness walk.
# model-gate-12.py compares a pure model with the real function on every path
# of one row over up to three registry versions (and a fixed sample of longer
# ones), enumerates the properties over every path of up to five versions,
# and compares what breaks them with a pinned table. The walk that ships has
# known limits; each is pinned here as an expected output, so a change to the
# walk must change the pin in the same commit. The two v0.7.8 rules (carry,
# deletion) are also proven against a real repository below.
MODEL_OUT="$(python3 -B "$WOW_DIR/tests/model-gate-12.py" "$WOW_DIR/gates.py" 2>&1)"
printf '%s\n' "$MODEL_OUT" | grep -E '^  (ok  |FAIL) '
PASS=$((PASS + $(printf '%s\n' "$MODEL_OUT" | grep -c '^  ok   ')))
FAIL=$((FAIL + $(printf '%s\n' "$MODEL_OUT" | grep -c '^  FAIL ')))
case "$MODEL_OUT" in
  *"model: done"*) ;;
  *) echo "  FAIL the GATE-12 model did not run to its end: $(printf '%s\n' "$MODEL_OUT" | tail -1)"; FAIL=$((FAIL+1)) ;;
esac
mrow() { printf '%s\n| OBL-T-120 | impl_gap | maintainer | %s | audit run | audit lands | ev:commit{abc1234} |%s\n' "$HDR" "$1" "$2" > "$3/docs/GAPS.md"; }
mcommit() { ( cd "$1" && git add -A >/dev/null && git commit -qm "$2 [WOW:publish]" --no-verify ); }
FIXM="$(setup_fixture_repo)"
mrow blocks-new-feature-work "" "$FIXM"; mcommit "$FIXM" "row born blocking"
mrow advisory " stray |" "$FIXM"; mcommit "$FIXM" "released, and a stray pipe"
assert_rejects "model, real repository: the mis-celled version itself is refused as unreadable" "$FIXM" \
  "schema needs exactly" gate-12 --kind feature
mrow advisory "" "$FIXM"; mcommit "$FIXM" "pipe removed, no witness"
assert_rejects "model, real repository: a release made through an unreadable version is refused (audit cycle 3, 6.1; OBL-PKG-38)" "$FIXM" \
  "OBL-T-120: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
rm -rf "$FIXM"
FIXM="$(setup_fixture_repo)"
mrow blocks-new-feature-work "" "$FIXM"; mcommit "$FIXM" "row born blocking"
mrow advisory "" "$FIXM"; mcommit "$FIXM" "released, no witness"
assert_rejects "model, real repository, control: the same release in one readable step is refused" "$FIXM" \
  "OBL-T-120: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
printf '%s\n' "$HDR" > "$FIXM/docs/GAPS.md"; mcommit "$FIXM" "row deleted"
assert_rejects "model, real repository: a row deleted after an unwitnessed release is refused for the release, and told to come back" "$FIXM" \
  "put it back first" gate-12 --kind feature
mrow blocks-new-feature-work "" "$FIXM"; mcommit "$FIXM" "row back, restored"
assert_accepts "model, real repository: the row put back at the value it left is clean" "$FIXM" gate-12 --kind fix --ref OBL-T-120
printf '%s\n' "$HDR" > "$FIXM/docs/GAPS.md"; mcommit "$FIXM" "open blocking row deleted"
assert_rejects "model, real repository: deleting an open blocking row is refused (OBL-PKG-38)" "$FIXM" \
  "OBL-T-120: the row is gone from the registry" gate-12 --kind feature
mrow blocks-new-feature-work "" "$FIXM"
assert_accepts "model, real repository: the printed remedy works - the row put back, uncommitted, is clean" "$FIXM" gate-12 --kind fix --ref OBL-T-120
rm -rf "$FIXM"
FIXM="$(setup_fixture_repo)"
mrow blocks-new-feature-work "" "$FIXM"; mcommit "$FIXM" "row born blocking"
mrow blocks-install "" "$FIXM"; mcommit "$FIXM" "first release, no witness"
mrow advisory "" "$FIXM"; mcommit "$FIXM" "second release, no witness"
assert_rejects "model, real repository: a row released in two steps is told BOTH notes at once (ADV-R23-04)" "$FIXM" \
  'ALSO OWED by this row, each with its own citation: `effect: blocks-install→advisory <YYYY-MM-DD>`' gate-12 --kind feature
mrow advisory "" "$FIXM"
replace_in_file "$FIXM/docs/GAPS.md" "ev:commit{abc1234} |" 'ev:commit{abc1234} effect: blocks-new-feature-work→blocks-install 2026-12-01 ev:attest{PO: "install only" @2026-12-01} effect: blocks-install→advisory 2026-12-02 ev:attest{PO: "advisory" @2026-12-02} |'
assert_accepts "model, real repository: every note the refusal printed, written, ends green in one step (ADV-R23-04)" "$FIXM" gate-12 --kind feature
rm -rf "$FIXM"
FIXM="$(setup_fixture_repo)"
mrow blocks-new-feature-work "" "$FIXM"; mcommit "$FIXM" "row born blocking"
mrow advisory "" "$FIXM"
printf '| ~~OBL-T-120~~ | impl_gap | maintainer | blocks-new-feature-work | audit run | audit lands | ev:commit{abc1234} |\n' >> "$FIXM/docs/GAPS.md"
mcommit "$FIXM" "released, and a struck twin at the old value listed after the row"
assert_rejects "model, real repository: a struck twin listed after the row does not hide the release (ADV-R23-02)" "$FIXM" \
  "OBL-T-120: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
rm -rf "$FIXM"
FIXM="$(setup_fixture_repo)"
mrow blocks-new-feature-work "" "$FIXM"; mcommit "$FIXM" "row born blocking"
: > "$FIXM/docs/GAPS.md"; mcommit "$FIXM" "registry emptied to zero bytes"
assert_rejects "model, real repository: a registry committed EMPTY deletes its open blocking rows and is refused (ADV-R23-01)" "$FIXM" \
  "OBL-T-120: the row is gone from the registry" gate-12 --kind feature
rm -rf "$FIXM"
FIXM="$(setup_fixture_repo)"
mrow blocks-new-feature-work "" "$FIXM"; mcommit "$FIXM" "row born blocking"
replace_in_file "$FIXM/docs/GAPS.md" "| OBL-T-120 |" "| ~~OBL-T-120~~ |"; mcommit "$FIXM" "row struck"
assert_accepts "model, real repository: a struck row is not graded" "$FIXM" gate-12 --kind feature
mrow advisory "" "$FIXM"; mcommit "$FIXM" "un-struck, advisory, no witness"
assert_rejects "model, real repository: a row struck and un-struck advisory is a release from the value it had when open (OBL-PKG-38)" "$FIXM" \
  "OBL-T-120: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
rm -rf "$FIXM"

# v0.7.8 part 2 - second fresh-context review of the walk (ADV-R24-02): a
# registry deleted in one commit and written again is walked, not skipped.
FIXM="$(setup_fixture_repo)"
mrow blocks-new-feature-work "" "$FIXM"; mcommit "$FIXM" "row born blocking"
( cd "$FIXM" && git rm -q docs/GAPS.md ) ; mcommit "$FIXM" "registry deleted"
mkdir -p "$FIXM/docs"; mrow advisory "" "$FIXM"
assert_rejects "a registry deleted in a commit and written again with the release is graded, not skipped (ADV-R24-02)" "$FIXM" \
  "OBL-T-120: effect changed blocks-new-feature-work → advisory" gate-12 --kind feature
printf '%s\n' "$HDR" > "$FIXM/docs/GAPS.md"
assert_rejects "the same registry written again without the row: the row is gone (ADV-R24-02)" "$FIXM" \
  "OBL-T-120: the row is gone from the registry" gate-12 --kind feature
mrow blocks-new-feature-work "" "$FIXM"
assert_accepts "the printed remedy works after a deleted registry: the row put back is clean (ADV-R24-02)" "$FIXM" gate-12 --kind fix --ref OBL-T-120
rm -rf "$FIXM"
FIXM="$(setup_fixture_repo)"
mrow blocks-new-feature-work "" "$FIXM"; mcommit "$FIXM" "row born blocking"
( cd "$FIXM" && git mv docs/GAPS.md docs/OLD-GAPS.md ); mcommit "$FIXM" "registry renamed away"
printf '%s\n' "$HDR" > "$FIXM/docs/GAPS.md"
assert_rejects "a registry renamed away and replaced by an empty one loses no open blocking row unseen (ADV-R24-02)" "$FIXM" \
  "OBL-T-120: the row is gone from the registry" gate-12 --kind feature
rm -rf "$FIXM"
FIXM="$(setup_fixture_repo)"
mrow advisory "" "$FIXM"
assert_output "control: a registry with no commit at all is still not walked, and the verdict says so" "$FIXM" \
  "has no committed version" gate-12 --kind feature
rm -rf "$FIXM"

finish
