# REVIEW v0.7.7 delta 6 — ADV-R21 (adversarial, `_unwitnessed_effect_releases()` rule (b) + first-install refusal of git-ignored files)

> **Disposition (R18b, 2026-12-04):** this review attacked the SECOND attempt at D22 (a ruling the row went back on is dropped from the check). 01 (HIGH, confirmed — not fixed: **the attempt is withdrawn**; the walk that ships is the one ADV-R19 passed, byte-identical to the last reviewed commit apart from the path fix; D22 is PARKED by PO ruling 2026-12-04 under FORMATS §7 — two fix-forward attempts, both refused — with the limit registered in OBL-PKG-38; the reviewer's four-line fix and the exhaustive model it was checked against are kept in `docs/reviews/v078-gate12-model/` as the starting point and the acceptance test of the v0.7.8 attempt, neither verified by the maintainer), 02 (moot with the attempt; the looping-remedy property is one the v0.7.8 model must state), 03 ((a) fixed — INSTALL says tracked, untracked or git-ignored; (b), (c) moot — those sentences are back at the reviewed text). The `install.sh` change this review passed ships.

Method: empirical. A port of the loop (`adv-r21/m.py`) was checked against the REAL loop (candidate and HEAD `gates.py`, `git`/`read` stubbed in process) on 173,632 paths, 0 mismatches; the port was then enumerated exhaustively; every finding was re-run through `bash scripts/wow/gates.sh gate-12` in real `git init` fixture repos (`adv-r21/g.py`).
Ran: `test-gate-12.sh` in my copy → `-> 88 passed`; `fid.py`, `en.py 5`, `en.py 5 fix`, `g.py` (candidate / HEAD / the R20 candidate), `inst.sh` (9 installer scenarios), 3 mutants + 1 fix variant through the suite. All under `<scratch>/r17b/adv-r21/`.
States for A: one row, every path of 1..5 versions × 3 values × 16 note sets per version (note added/kept/removed freely) = 260,225,328 paths, 108,270,080 refusing, collapsing to 96 distinct refusing states (value, notes, releases kept); the same 96 at ≤6 versions (12,490,815,792 paths). Each refusing state checked with the remedy as one more commit AND as an edit of an uncommitted last version.

Notation: `F{} > I{FI} > F{}` = one registry commit per version, row OBL-T-90; F = blocks-new-feature-work, I = blocks-install, A = advisory; `FI` = the row carries `effect: blocks-new-feature-work→blocks-install 2026-12-01 ev:attest{PO: "ruling" @2026-12-01}`.

## Verdict
- **`_unwitnessed_effect_releases()` — not as-is.** The R20 defect is closed (no no-op remedy anywhere), but rule (b) opened a false accept that the gate's own printed remedy produces: ADV-R21-01. **Must fix before tagging: ADV-R21-01.** ADV-R21-02 (worktree ping-pong) and ADV-R21-03 (stale sentences) are worth taking in the same pass; neither blocks.
- **`install.sh` first-install change — the fix holds.** One stale INSTALL.md sentence (in ADV-R21-03).

## Findings

**ADV-R21-01 — HIGH — CONFIRMED — introduced by this change — following "restore the cell to <old>" after a withdrawn ruling releases the row green with no witness in it**
Repro (`cd adv-r21 && python3 g.py <label> "<path>" "" feature "CAND,HEAD,R20(D22 only)"`), actual output:
```
== R1a  committed: F{} > I{FI} > F{}          (PO ruling F→I witnessed; PO goes back, cell back at F, old note tidied — the case rule (b) was written for)
   CAND  rc=1 effect changed blocks-install → blocks-new-feature-work since d45406a without a witness … otherwise restore the cell to blocks-install — a restored row is clean again
== R1b  committed: F{} > I{FI} > F{} > I{}    (that remedy, followed literally, as one more commit)
   CAND           rc=0 no open blocks-new-feature-work obligation (1 open row(s) total)   subject: 1 registry row(s) GATE-12 PASS
   HEAD           rc=1 effect changed blocks-new-feature-work → blocks-install since 49e3aa1 without a witness …
   R20(D22 only)  rc=1 effect changed blocks-new-feature-work → blocks-install since 313b3fa without a witness …
== R1d  committed: F{} > I{FI} > A{FI} > F{} > I{}   CAND rc=0 … GATE-12 PASS   (HEAD rc=1, R20 rc=1)
== R1c  committed: I{} > F{IF} > I{} > F{}    CAND: no witness refusal (only the blocker's own --ref message); HEAD rc=1 blocks-install → blocks-new-feature-work without a witness
```
End state of R1b: a row born `blocks-new-feature-work` stands at `blocks-install`, no note in the row, `--kind feature` passes — the feature freeze is lifted. Deleting the note alone (`F{} > I{FI} > I{}`) IS refused, so two commits do what one may not. Cause: the step back (I→F) withdraws the ruling (dropped, rule b) and is itself kept as release I→F; the printed remedy for THAT refusal is a return to I, which the undo branch treats as "that release … dropped, the step itself is not a release" — the list is now empty, although the row is away from its baseline and the ruling that put it there was withdrawn one step earlier. The undo restores the cell but not what was owed while the row last stood at that value. Model: 3,424,768 of the refusing paths (≤5 versions) reach such a green state by the printed remedy alone, shortest 3 versions + the remedy; 991,232 paths of ≤5 versions are already green that way (all cand-accepts/HEAD-refuses); the unexplained hop is always F↔I — a move to `advisory` still needs the note of the step that enters it (e.g. `F{} > I{FI} > F{} > I{} > A{IA}` is green with only the I→A note). Mitigating, stated: a well-formed note for the same pair existed in an earlier commit; no path is green without one having been committed once.
Smallest fix (tried in `adv-r21/mut/FIX`, 4 lines): record with each kept release the list as it stood when the release was made, and on an undo restore that list instead of `del kept[undo:]`:
```python
            if undo is not None:
                kept[:] = kept[undo][3]              # back to what was owed when that release was made
                continue
            snap = list(kept)
            for i in reversed(same):
                del kept[i]
            if was_open and old_eff in gr["witnessed_from"]:
                kept.append((old_eff, eff, base, snap))
        ...
        old_eff, eff, base = owed[:3]
```
With it: suite still `-> 88 passed` (so no test pins this today — add R1b as a must-refuse case); R1b and R1d refuse naming F→I with "restore the cell to blocks-new-feature-work", and that restore is green at the baseline; the ADV-R20-01 shape `F{} > A{FA} > F{}` stays green; `en.py 5 fix`: 0 paths green without a note chain from the baseline value, 0 no-op remedies, 0 restores that leave the named refusal standing, every restore chain ends green within 4 hops; patched real loop vs the port on 30,000 random paths, 0 mismatches.

**ADV-R21-02 — MEDIUM — CONFIRMED — introduced by this change (HEAD does not loop; the R20 candidate printed the no-op instead) — uncommitted, "restore the cell" trades one refusal for the other for ever; "a restored row is clean again" is false there**
`python3 g.py R2 "F{} > I{FI}" "F{} > I{} > F{} > I{} > I{FI}" feature CAND` (HEAD = witnessed ruling F→I; then successive worktree edits):
```
   committed: F{} > I{FI}  -> rc=0 … GATE-12 PASS
   worktree := F{}  -> rc=1 effect changed blocks-install → blocks-new-feature-work since HEAD without a witness … otherwise restore the cell to blocks-install — a restored row is clean again
   worktree := I{}  -> rc=1 effect changed blocks-new-feature-work → blocks-install since 3f27800 without a witness … otherwise restore the cell to blocks-new-feature-work — a restored row is clean again
   worktree := F{}  -> rc=1 effect changed blocks-install → blocks-new-feature-work since HEAD without a witness … (same as two lines up)
   worktree := I{}  -> rc=1 … blocks-new-feature-work → blocks-install … (same)
   worktree := I{FI} -> rc=0 … GATE-12 PASS
```
Each restore does remove the refusal it answers and each pair is a real step, but the two remedies point at each other: the undo test reads HEAD's row, where the note still is, so the return is always a withdrawal. The only exits are a note (I→F at F, or putting the deleted F→I note back at I) — and the second refusal never says the note was there one version ago. 16,985,088 enumerated paths (shortest: 2 commits + the worktree) reach this pair. Smallest fix: when the release named carried its note in the previous version and the row as it stands does not, print "its note was in the row at <prev> — put it back" in place of the restore clause.

**ADV-R21-03 — LOW — CONFIRMED — introduced by this change — sentences that now state something false**
(a) INSTALL.md, "The same refusal guards a FIRST install": "a project that already keeps its own files there — tracked, or untracked and not git-ignored — is refused" — ignored files are refused too now (I1 below). (b) `gates.py:2356-2359` and `$effect_witness_path_comment`: a return to a value left by an unwitnessed release is "the only thing that cancels a release/one" — rule (b) drops a witnessed one as well (the same comment says so three sentences later); GATES-SPEC GATE-12 row has the same shape ("kept until the row is back at a blocking value it left by an UNWITNESSED release"). (c) INSTALL.md upgrade-table row `GATE-12: … without a witness`: carries D22 ("itself a change, not an undo") but not rule (b) (the ruling gone back on is dropped, its note may be removed, later releases stand), and its remedy cell says unconditionally "a restored row is clean again" (false per 01/02). FORMATS §12 matches the behaviour.

## Held
- A, remedy as one more commit: 0 states where the cell already holds `<old>` (the R20 no-op), 0 where the restore leaves the named refusal standing, 0 where writing the named note (and then each next one named) fails to end green — over all 108,270,080 refusing paths / 96 states. A restore always ends green in one hop (the defect is that 3.4M of those greens are 01).
- A(3): the `<old> → <new>` pair named is a step the row took — 0 of 20,000 random refusing paths on the real loop; a release is only ever recorded inside the step that makes it.
- ADV-R20-01 shape (`F{} > A{FA} > F{}`, note removed in the same commit): green; with the note kept: green.
- B: 15,288,320 paths candidate-refuses / HEAD-accepts (≤5 versions); every one contains a return to a value left with a note. All are what the documented rule says: the step back is "a change like any other" (`F{} > I{FI} > F{}` owes I→F, 7.6M paths at the baseline value) or "later releases stand" (`F{} > I{FI} > A{FI} > F{FI}` owes I→A, 2.65M paths at the baseline value — documented, though the row is told to "restore" to a value other than its baseline; with 01 fixed that chain ends green at the baseline). No refusal found outside those two clauses.
- C: 2,244,608 paths candidate-accepts / HEAD-refuses, all containing a witnessed return: 991,232 are 01; the remaining 1,253,376 carry, in the row as it stands, a chain of notes from the baseline value to the current one. Laundering to `advisory` with no note at all: none (no undo can target `advisory`).
- Pre-existing and already registered (seen, not reported): green at the baseline value after a note was deleted in an earlier commit (2,048,000 paths).
- Installer I1: ignored `docs/process/notes.local.md` + `scripts/wow/tests/mine.local.md` (`*.local.md` in a tracked `.gitignore`) → rc=6, both named ("local file in a package directory … the install would DELETE it"), both intact, `git status` clean, no `gates.py` written; `--check` lists them as LOCAL and ends `NOT INSTALLED`; `--force-package` rc=0 and deletes them.
- Installer I2 empty repo → rc=0. I3 `.gitignore` + `node_modules/`, `.DS_Store` at the root, in `docs/` and in `scripts/`, `.env` → rc=0, all four files intact. (I3b, by design: an ignored `.DS_Store` INSIDE an otherwise empty `docs/process/` is named and refuses — rc=6.)
- Installer upgrade path: same package with HEAD's `install.sh` vs the candidate's on identical installed targets — output diff 0 lines, tree diff 0 (U1, with ignored files in the package directories: both prune them unlisted, as before); with a local edit to `docs/process/FORMATS.md` both rc=6, output diff 0 lines (U2).

## Mutations (3 applied to the new lines, 0 survived)
- MA — an undo drops only the undone release, later ones stand (`del kept[undo]`): `-> 87 passed, 1 FAILED`.
- MB — the undo test accepts only a note written in the reverse direction (`_noted(kept[i][1], kept[i][0], was_line)`): `-> 83 passed, 5 FAILED`.
- MC — an undo step that leaves a blocking value is itself recorded as a release: `-> 85 passed, 3 FAILED`.
- Not a mutant but the same instrument: the ADV-R21-01 fix variant changes the verdict of R1b/R1d and passes 88/88 — the suite has no case for a restore that undoes the step which withdrew a ruling.
