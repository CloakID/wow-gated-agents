# REVIEW v0.7.7 delta 3 — ADV-R18 (adversarial, fresh context) — `_unwitnessed_effect_releases()` after R17b

> **Disposition (R17b, 2026-12-04):** this review attacked a DRAFT of the ADV-R17-01 fix (keep the origin of the earliest outstanding release; read the witness notes as a chain with free edges off `advisory`) before it was committed, and refused it. The draft is not what ships. 01 (fixed — the design is replaced by the per-change rule: every step off a blocking value on the path the row took is a release, a return to a blocking value the row left cancels that release and every release after it, each release still standing owes its own note; the repro's step 4 and shapes B1 and B2 are refused and are tests `OBL-T-95`, `OBL-T-98`, `OBL-T-97`), 02 (fixed — controls for a chain whose LATER note is missing and for the note's direction, `OBL-T-91` and `OBL-T-96`; the two mutations that survived here, M4 and M5, are M460 and M461 of the round's log and are killed), 03 (kept and stated — an earlier ruling's note stays in the row beside the next one: FORMATS §12, GATES-SPEC, INSTALL and the refusal say so; test `OBL-T-87`), 04 and 05 (deferred, both pre-existing — OBL-PKG-38). One line of **Held** no longer holds under the rule that ships: a chain through a value the row never held (B3) is refused. The replacement went under a fourth delta review, ADV-R19.

Method: read the diff of the candidate worktree (gates.py, test-gate-12.sh, formats.json, FORMATS §12, GATES-SPEC GATE-12, INSTALL row); built throwaway `git init` fixtures and ran `gates.sh gate-12` on each with the candidate's gates.py AND with `git show HEAD:scripts/wow/gates.py` (= before R17b) side by side.
Ran: `test-gate-12.sh` (75 passed); 9 laundering + 21 false-refusal scenarios (`adv-r18/t1.py`, `t2.py`, `t4.py`, driver `drv.py`); 6 mutations (`mut.py`); one prototype fix (`mkfix.py` → `fix/`). All under `<scratch>/r17b/adv-r18/`. Candidate dir not modified. brute.py not repeated.

## Verdict

**not as-is.** Must be fixed before tagging: **ADV-R18-01** (a regression against HEAD in the gate's core claim, made by the two new rules together), with the test control of **ADV-R18-02** added in the same change. ADV-R18-03 is a one-sentence doc change. ADV-R18-04/-05 are pre-existing and can be registered instead.

## Findings

**ADV-R18-01 — MEDIUM — CONFIRMED — introduced by R17b — after ONE witnessed release the origin is never re-anchored: the row can be tightened to the other blocking value and released again with no witness, green**

Mechanism: the origin is cleared only at the origin value, and a move off `advisory` is a free edge over ALL enum values, whether or not the row took it. So once a row carries `X→advisory … ev:`, every value is "reachable from X" for as long as the row does not return to X. A later tightening to the OTHER blocking value does not start a new episode (the `elif` is not evaluated while an origin is outstanding), and its release is covered by the old note.

Repro (`adv-r18/repro01.sh <gates.py>`; one row, four commits, `gate-12 --kind feature` after each; first output line):
```
--- candidate (R17b)
1 born blocks-install                       -> no open blocks-new-feature-work obligation (1 open row(s) total)
2 PO ruling: advisory (witnessed)           -> no open blocks-new-feature-work obligation (1 open row(s) total)
3 tightened: feature freeze ON              -> GATE-12: open blocks-new-feature-work obligation(s): OBL-T-90 — new feature work is refused …
4 cell edited to advisory, NO new witness   -> no open blocks-new-feature-work obligation (1 open row(s) total)
--- HEAD of candidate (before R17b)
4 cell edited to advisory, NO new witness   -> GATE-12: docs/GAPS.md row OBL-T-90: effect changed blocks-new-feature-work → advisory since 08d3cac without a witness …
```
The row in step 4 carries only `effect: blocks-install→advisory 2026-12-01 ev:attest{PO: "advisory" @2026-12-01}` — the ruling of step 2. Same result with step 4 left in the worktree. Two more shapes, same cause (`python3 adv-r18/t1.py`, R17b rc=0 / HEAD rc=1 in each):
- B1 `bnfw →(witnessed) advisory → blocks-install → advisory`: HEAD refuses `blocks-install → advisory … without a witness`; R17b PASS.
- B2 `bnfw →(witnessed) advisory → bnfw (restored) → blocks-install`, stale `bnfw→advisory` note still in the row: HEAD refuses `blocks-new-feature-work → blocks-install`; R17b PASS (stale note + free edge `advisory → blocks-install` witnesses a release the row never had ruled).

Why it matters: step 4 is the exact event F-143 exists for (the effect cell of an open blocking row edited to `advisory`), and it ends green with the freeze gone. It contradicts FORMATS §12 ("refuses … an unwitnessed RELEASE of an open row from `blocks-new-feature-work`/`blocks-install` that still stands"), GATES-SPEC ("a move to a different blocking value [is a release]") and `$effect_witness_baseline_comment` ("Still a release: … a row born advisory, tightened, then released") — the same tighten-then-release is graded when the row has no earlier episode and not graded when it has a witnessed one. MEDIUM, not HIGH: it needs a row that was re-tiered three times and whose earlier witnessed release was from the other blocking value. (The sibling with the SAME value — `bnfw →(witnessed) advisory → bnfw → advisory`, stale note kept — is green at HEAD too; that one is pre-existing, notes carry no episode.)

Smallest fix: evaluate the witness along the path the row ACTUALLY took since the origin, not over the whole enum. Close the origin over notes only; a free edge counts only where the row made that move from a value already witnessed, and that move re-anchors (new origin = the value it tightened to; the note closure restarts there). Prototype, ~20 lines: `adv-r18/mkfix.py` → `adv-r18/fix/scripts/wow/gates.py`. With it: `test-gate-12.sh` → 75 passed; B1, B2 and the repro's step 4 refused (`blocks-install → advisory`, `bnfw → blocks-install`, `bnfw → advisory`); the valid shapes stay green (witnessed release later tightened; tighten then a second witnessed release with both notes; one direct note over two steps then tightened); restoring to the re-anchored value clears. INFERENCE, not run: note-less sequences are unchanged (a re-anchor needs a note), so the brute-force closed form should still hold — re-run brute.py on the real fix.

**ADV-R18-02 — LOW — CONFIRMED — introduced by R17b — the new tests have no control for a chain whose LATER note is missing, nor for edge direction**

Mutation M4 (`a != old_eff or _noted(a, b)` — only the first hop needs a witness, every later hop free) → `75 passed`. Mutation M5 (`… or _noted(b, a)` — a note witnesses its edge in both directions) → `75 passed`. The only chain control drops the FIRST note. The engine itself is right on that shape today (`t4.py`: `bnfw →(W1) blocks-install → advisory`, no second note → refused `blocks-new-feature-work → advisory`); nothing pins it. Smallest fix: two `assert_rejects` in the R17b block — `rows3 advisory "$W1" …` (last note missing) and a row at `blocks-install → advisory` carrying only `effect: advisory→blocks-install … ev:` (reversed note).

**ADV-R18-03 — LOW — CONFIRMED — introduced by R17b — a row whose every release was witnessed when it was committed is refused once an older note was replaced by the newer one; the docs do not say the notes must stay**

`python3 adv-r18/t2.py`, A4 and A5:
```
== A4 bi->(W)adv -> bnfw -> adv, old note REPLACED by `bnfw→adv`
   R17b rc=1  row OBL-T-90: effect changed blocks-install → advisory since 255eed6 without a witness
   HEAD rc=0  no open blocks-new-feature-work obligation (1 open row(s) total)
== A5 bnfw->(W)adv -> bi -> adv, only LATEST note kept (bi→adv)
   R17b rc=1  … effect changed blocks-new-feature-work → advisory since 20ad61b without a witness
   HEAD rc=0  …
```
FORMATS §12 asks for "an in-row note … plus fresh `ev:`" per change; an operator who writes the note for THIS change over the superseded one did what it says, passed at HEAD, and is now refused for an edge that was witnessed two commits ago. The printed remedy works (A5-remedy: re-adding the named note → rc=0), hence LOW. Smallest fix: one clause in FORMATS §12 and the INSTALL remedy cell — "earlier notes stay in the row; the chain is read from the row as it stands". Same passage, wording: INSTALL's "restoring only the last step clears nothing" is true only when the earlier steps are unwitnessed — A8b (`bnfw →(W1) bi →(W2) advisory`, restored to `blocks-install`, W2 dropped) is rc=0, correctly.

**ADV-R18-04 — MEDIUM — CONFIRMED — pre-existing — strike the row (cell kept), un-strike it as `advisory` in a later commit: green, no witness**

`t1.py` B7: `OBL-T-90 bnfw` → `~~OBL-T-90~~ bnfw` → `OBL-T-90 advisory`: R17b rc=0, HEAD rc=0 (`no open blocks-new-feature-work obligation (1 open row(s) total)`). `was_open` is false on the step that changes the cell, so no origin is set. Adjacent to the registered "deleted then re-added" class but the row never leaves the registry. Smallest fix: set the origin on `old_eff in witnessed_from and old_eff != eff` regardless of `was_open` (the final `is_open` test already exempts a row that stays struck) — suggestion, NOT tested here; or register it.

**ADV-R18-05 — LOW — CONFIRMED — pre-existing — a witness citation containing an escaped pipe is cut at the pipe and refused**

`t2.py` A15 / `t4.py` A15': note followed by `ev:cmd{git log \| grep ruling => 1 @2026-12-04}` → rc=1 `without a witness` (R17b and HEAD); the same note with `ev:cmd{git log --oneline => 1 @2026-12-04}` → rc=0. `_noted` uses `claim[note.end():].split("|")[0]`; FORMATS §12 tells authors to escape `|` as `\|` in any cell and `_cells` honours it. Smallest fix: `re.split(r"(?<!\\)\|", …)[0]`. Rare for a ruling citation (the hint names `ev:attest`).

## Held

- `->` and `→`, spaces around the arrow, mixed arrows, two notes in one cell (A1, A2): accepted.
- Witnessed release → restore → release again with its own new note (A3): accepted.
- Chain with the first step unwitnessed: both printed remedies clear, in the worktree — the direct `origin→current` note (A6) and the missing per-step note (A6b).
- Unwitnessed release restored in the worktree (A7): witness no longer owed; refused only for the open blocker.
- Chain witnessed, restored to the MIDDLE value, notes kept or the second dropped (A8, A8b): accepted.
- Witnessed release, struck, un-struck (A9); several rows, reordered, another row's cells edited (A10): no false refusal (A10's refusal is the `--ref` one, as it should be).
- Note inside the effect cell (A11): accepted. Note in a different cell than its citation (A12): refused, as all three documents say.
- Witnessed release → tightened to the other value → witnessed release, all notes kept (A13): accepted.
- Tightening carrying its own `advisory→bnfw` note, then a witnessed release (A16): accepted.
- Bold id cell (A17): the row becomes unreadable and GATE-12 refuses loudly (F9) — same at HEAD, not this function.
- Backticked note copied from the refusal (A14): refused, same at HEAD — the existing tested control; GATES-SPEC says "unmasked".
- A chain through a value the row never held (`bnfw → advisory` with notes `bnfw→bi` + `bi→advisory`, B3): accepted, new in R17b, not reported as a hole — it costs two citations where one direct note would do, and the documents say notes are read as a chain.
- Documents vs gate (witness passages only): the three texts agree with each other and with the refusal message on origin, chain, free edge and remedy; the only disagreements found are the ones in ADV-R18-01 and -03.
- Not attacked (time box): merge/branch interleavings of `git log -- docs/GAPS.md`; duplicate ids; rows unreadable in a middle version.

## Mutations

Six applied to the new code in a copy (`adv-r18/mut.py`), `test-gate-12.sh` run on each:
- M1 drop the free edge (`_noted(a, b)` only) — KILLED by "two rulings, one note each … later TIGHTENED owes nothing more".
- M2 clear the origin at ANY blocking value — KILLED (5 fail), first: "moving to ANOTHER blocking value is not a restore either", "restoring the middle value does not launder".
- M3 no chain (`values = [eff]`) — KILLED by "two rulings, one note each".
- M4 only the first hop needs a witness — **SURVIVED** (75 passed).
- M5 undirected edges — **SURVIVED** (75 passed).
- M6 a later release overwrites the origin (the R17 behaviour) — KILLED (5 fail), first: "a second release keeps the FIRST origin".
A seventh (seed `reached` with `advisory` when the direct note exists) is an equivalent mutant and is not counted.
