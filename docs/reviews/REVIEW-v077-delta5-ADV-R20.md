# REVIEW v0.7.7 delta 5 — ADV-R20 (adversarial, fresh context)

> **Disposition (R18b, 2026-12-04):** this review covered three changes made after the PO's veto walk. CHANGE 2 (the macOS path fix) and CHANGE 3 (the first-install refusal) hold and ship. CHANGE 1 (D22 — going back on a witnessed ruling is a change, not an undo) was refused here and, after one more attempt, refused again by ADV-R21; **it does not ship** — PO ruling 2026-12-04, parked under FORMATS §7, OBL-PKG-38. 01 (the attempt it refused is withdrawn with D22), 02 (fixed — PO ruling: git-ignored files are listed by the first-install refusal too; test `scratch.tmp`), 03 (moot — the three passages again state the rule that ships, with its limit), 04 (moot with D22; the case is in the parked attempt's tests), 05 (the `--check` epilogue on a first-install target is fixed; the other three shapes are registered — OBL-PKG-39).

Method: empirical. Candidate copied to `<scratch>/r17b/adv-r20/cand`; HEAD's `gates.py`/`install.sh` extracted beside it (`base/gates.py`, `basepkg/`); every scenario run against both through throwaway `git init` fixtures.
Ran: `test-gate-12.sh` → `88 passed`; `test-install.sh` → `155 passed`; a pure model of both walks (`model.py`: all paths of 2–5 versions x every subset of notes per version, 1 412 HEAD/candidate verdict differences classified, both remedies applied to every refusing state); 12 first-install shapes; 8 upgrade outputs diffed candidate vs HEAD; 4 mutations.
Scripts (all under `<scratch>/r17b/adv-r20/`): `model.py`, `t1.py`, `repro01.sh`, `symfix.sh`, `inst.sh`, `upg.sh`.

## Verdict
- **CHANGE 1 (D22 walk): not as-is** — the rule itself holds (no false accept found, ADV-R19-01 closed), but it makes a new state refusable in which the printed remedy "restore the cell to <old>" is a no-op and "a restored row is clean again" is false: **ADV-R20-01 must be fixed** (message-level fix suffices). ADV-R20-03/-04 are cheap and belong in the same commit.
- **CHANGE 2 (realpath): holds.** No other misbehaving path comparison found; the fix also repairs two symlink layouts HEAD got wrong.
- **CHANGE 3 (first-install refusal): holds as ruled.** Upgrade path byte-identical to HEAD. ADV-R20-02 (ignored file still deleted for good) is a PO decision, not a tag blocker.

## Findings

**ADV-R20-01 — MEDIUM — CONFIRMED — introduced by this change — a withdrawn witnessed ruling (cell back, note removed) is refused for every kind, and the refusal tells the operator to restore a cell that is already restored**
Repro: `bash repro01.sh <gates.py>` — row born `blocks-new-feature-work`; commit 2 `advisory` + `effect: blocks-new-feature-work→advisory 2026-12-01 ev:attest{PO: "advisory" @2026-12-01}`; commit 3 cell back to `blocks-new-feature-work`, superseded note removed; then `bash scripts/wow/gates.sh gate-12 --kind fix --ref OBL-T-90`.
```
--- CAND  rc=1
GATE-12: docs/GAPS.md row OBL-T-90: effect changed blocks-new-feature-work → advisory since ea8e60b without a witness … otherwise restore the cell to blocks-new-feature-work — a restored row is clean again …
--- HEAD  rc=0
     fix spec references open obligation OBL-T-90 — exempt from the block; …
GATE-12 PASS
```
Same with the return made in the worktree, and with the note removed in a later commit (`t1.py` N1c, N1d). Mirror shape `I -(W)→ F → I`, note removed (this is the suite's own OBL-T-103, asserted only as `"OBL-T-103: effect changed"`): candidate prints `effect changed blocks-install → blocks-new-feature-work … restore the cell to blocks-install` while the cell IS `blocks-install`. Model: 6 such states at 3 versions, 42 at 4, 724 at 5 (`python3 model.py remedy 5`, key `NOOP-RESTORE`); in every OTHER refusing state the restore remedy clears in one step and the note remedy always makes progress.
Why it matters: the row is fully blocking again, nothing is released, yet the fix/audit run that would discharge it is refused; one of the two printed remedies cannot be followed and the sentence "a restored row is clean again" is untrue. The working way out (re-add the note of the ruling the PO withdrew) is not what the text says ("If the PO did re-classify it…"). Does the rule intend the refusal? By its letter yes ("each kept release owes its own note in the row as it stands"), by its purpose no — no release stands. Removing a note that now contradicts the cell is what a tidy operator does.
Smallest fix: in the message, when the row's current effect equals the owed release's `old`, replace the restore clause with the truth — "the cell is back at `<old>`, but the note of the witnessed ruling that released it was removed: a ruling stays on the record — put `effect: <old>→<new> <date>` + its ev: back" — and assert that text on OBL-T-103. (Alternative, a PO ruling and its own review: a witnessed release the row has returned from no longer owes its note. Not verified by me — do not slip it in.)

**ADV-R20-02 — MEDIUM — CONFIRMED — pre-existing, left open by this change's `ignored()` exception — a git-ignored project file in a package directory is still deleted for good on a first install, after the operator did exactly what the refusal said**
Repro: repo with `.gitignore` = `*.local.md`, tracked `docs/process/flow.md`, untracked `docs/process/notes.local.md`.
```
--- cand, step 1: bash install.sh <target>            rc=6
  REFUSED before writing anything: …
           local file in a package directory: docs/process/flow.md (not in the package — the install would DELETE it)
--- step 2: git mv docs/process/flow.md docs/project-process/ ; commit ; bash install.sh <target>     rc=0
  removed  docs/process/notes.local.md (no longer in the package)
ls: cannot access 'w/ig2/docs/process/notes.local.md': No such file or directory
```
Why it matters: the ruling's stated harm is "an untracked one [lost] for good"; an ignored file is exactly as unrecoverable, and the refusal's list ("these files are the project's own … move them") reads as complete. Needs a gitignore pattern matching inside `docs/process/` or `scripts/wow/tests/` — unusual, hence MEDIUM.
Smallest fix: drop the `not ignored(rel)` condition for the `X` line on a first install (there is no package-generated ignored file in those directories before a first install), or have `prune` skip git-ignored files.

**ADV-R20-03 — LOW — CONFIRMED — introduced by this change — the rule's single home still states the HEAD rule and the limit D22 closed**
`grep -c D22`: `scripts/wow/formats.json`=0, `docs/process/FORMATS.md`=0, `GATES-SPEC.md`=0. `formats.json` `$effect_witness_path_comment` still says "a step that brings the row back to a blocking value it left drops that release…" and "KNOWN LIMIT (ADV-R19-01, OBL-PKG-38): a return … is read as a restore even when the release it cancels was witnessed"; FORMATS §12 still says "returning the cell to a blocking value the row left cancels that release and every release after it" — no "unwitnessed". An operator reading §12 will expect `F -(W)→ I → F` to be a free restore; the candidate refuses it (owes `I→F`; intended by D22). Fix: one clause in each of the three places; narrow OBL-PKG-38's row.

**ADV-R20-04 — LOW — CONFIRMED — introduced by this change (test gap) — no test pins that the undo test needs the CITATION, not just the note**
Mutant d (below) survives 88/88. Behaviour it breaks: `F → A` with a bare note `effect: …→advisory 2026-12-01` (no ev:) is refused; the operator restores the cell. Candidate: `open blocks-new-feature-work obligation(s): OBL-T-90` (clean, correct). Mutant: `row OBL-T-90: effect changed blocks-new-feature-work → advisory since 4e354ed without a witness` — the restore remedy dead again (the ADV-R16-01 class). Fix: one row in the "refused rows" block: bare note at step 2, restored at step 3, asserted clean.

**ADV-R20-05 — LOW — CONFIRMED — pre-existing (wording part introduced) — shapes the first-install check reads wrongly or not at all** (`inst.sh`)
- `docs/process` a tracked symlink to `handbook/`: refused with "docs/process/ours.md … the install would DELETE it" — untrue: with `--force-package` `ours.md` survives (`prune`'s `find "$td" -type f` does not follow the link) and eight package files are written INTO `handbook/`. Refusing is right; the reason printed is not.
- `.claude/commands/wow-spec.md` of the project's own (tracked): rc=0, overwritten, no line names it (commands dir is outside `engine_files`/`engine_dirs`).
- `scripts/wow/gates.py/` a directory: rc=0, engine lands at `scripts/wow/gates.py/gates.py`. `docs/process` an untracked FILE: `mkdir: cannot create directory …: File exists`, `cp: … Not a directory`, rc=0. Project files intact in both; the install is broken and says success.
- `--check` on a first-install target ends `DRIFT FOUND — a package file was modified locally since install` — there was no install.
All contrived; listed so they are registered, not fixed blind.

## Held
- C1/B: every candidate-ACCEPTS/HEAD-refuses case (80 at 5 versions, none shorter) ends with the row in a state whose releases are all witnessed or undone (e.g. `F -(W)→ I → F → A → I`, final `I` + `F→I` note) — HEAD's refusals there were artefacts of the cancelled witnessed release. No false accept introduced.
- C1/B: candidate-REFUSES/HEAD-accepts (8/84/1 240): all are (i) the D22-intended "going back on a ruling is a change" (`F -(W)→ I → F` owes `I→F`), or (ii) ADV-R20-01.
- C1/A: restore remedy clears in one step in every refusing state where the cell differs from `<old>` (worktree or committed; stale notes present; two releases from one value — `F -(W)→ A → F → I`, restore to `F` passes); note remedy converges (D22 shape: `I→F` note, then `F→I` note, then PASS — real engine, `t1.py` N2).
- C1: real engine agrees with the model on all 9 spot shapes run through fixtures.
- C2(a): only `fmt_rel` mixes a `__file__`-derived path with the git toplevel (`_cfg_at` already literal since F-82; `status.mjs` uses `HERE` only to read files and as git cwd). Installed repo reached through `link/repo`: `gate-12`, `sweep --summary`, `hooks --check`, `self-check`, `status.mjs` output identical to the real path.
- C2(b): `scripts/wow` → `vendor/wow` symlink, and `formats.json` → `vendor/formats.json` symlink (both inside the repo): candidate finds the rule commit and refuses a committed unwitnessed release; HEAD printed "installed but not committed yet" and PASSED. Root reached through a symlink: candidate refuses, HEAD passes (`symfix.sh`).
- C3: empty repo, repo with unrelated `docs/` + `scripts/`, path with spaces: rc=0, project files intact; own untracked `docs/process/my flow.md` (spaces): refused, named. Own `status.mjs`/`GATES-SPEC.md`: refused as OVERWRITE; `scripts/wow/notes.txt` untouched. Nested dir `docs/process/P1-SPEC.md/y.txt`: refused. Non-git target: `exit 2` as before.
- C3 upgrade: first install, re-run, `--check`, local mod + tracked extra (rc 6 / `--check` rc 1 / `--force-package`), manifest-less pre-0.7.5 target, manifest-without-`gates.py`: all 8 outputs identical candidate vs HEAD.
- C3 bash 3.2: no `declare -A`/`mapfile`/`readarray`; the heredoc stays outside `$( )`.

## Mutations (candidate `gates.py`, `test-gate-12.sh`; different from the three already killed)
| # | mutation | result |
|---|---|---|
| a | the undo test drops `r[0] == eff` (a return to ANY value undoes the first unwitnessed release) | killed — 8 FAILED |
| b | `del kept[back:]` → `del kept[back]` (later releases survive the undo) | killed — 1 FAILED |
| c | a return to a value left by a WITNESSED release is neither undo nor release (step not appended) | killed — 3 FAILED |
| d | for the undo test a bare note without citation already counts as witnessed | **SURVIVED** — 88 passed (ADV-R20-04) |
4 applied, 1 survived.
