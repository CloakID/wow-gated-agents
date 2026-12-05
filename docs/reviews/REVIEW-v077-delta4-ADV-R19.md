# REVIEW v0.7.7 delta 4 — ADV-R19 — `_unwitnessed_effect_releases()` (GATE-12 effect witness)

> **Disposition (R17b, 2026-12-04):** 01 (registered, not fixed — the reviewer's option (a): the limit is in OBL-PKG-38, in `gap_row.$effect_witness_path_comment` and in the GATES-SPEC clause that was false for these paths; the reviewer's option (b) and a third variant — a return is a restore only when the release it matches is unwitnessed — were NOT built: this function had been wrong in four successive rounds, each time through the previous fix, and this is the first design a fresh reviewer passed; decided, PO veto open — D22 of `DECISIONS-v077-for-veto.md`), 02 (fixed — the docstring marks its first paragraph as history and the path comment names the two sentences it supersedes), 03 (fixed in text — the refusal, FORMATS §12 and GATES-SPEC say the note is plain text and a backticked note is a mention), 04 (deferred — OBL-PKG-38: the `was_open` guard has no test, and dropping it is a rule change).

Method: fresh-context adversarial, empirical; candidate copied to `<scratch>/r17b/adv-r19/cand` (byte-identical gates.py to cand2 after the run), HEAD's `gates.py` beside it (`base/gates.py`), throwaway `git init` fixtures.
Ran: `test-gate-12.sh` (`-> 80 passed`); `ex.py` (90 one-row paths of 2–5 versions x 3 note policies = 270 fixtures, each on candidate AND HEAD, checked against an independent model of the documented rule: 0 mismatches); `rem.py` (68 refused fixtures, both printed remedies followed literally); `t.py` (19 named scenarios, both engines); `mut.py` (5 mutations). All scripts are in `<scratch>/r17b/adv-r19/`.

## Verdict
**The fix holds.** No false refusal of prescribed work, no remedy that fails or lies, and the ADV-R17-01 / ADV-R18-01 shapes are closed. Nothing must be fixed in the code before tagging. One MEDIUM accept (ADV-R19-01) is the documented rule working as written, pre-existing at HEAD in its short shapes and widened by one shape here: it must be **registered (or fixed)** before the tag, and one GATES-SPEC clause corrected, because it is the same laundering family the last four rounds were about.

## Findings

**ADV-R19-01 — MEDIUM — CONFIRMED — pre-existing (shapes F1, F2); introduced by this change (shape F3) — a return to an earlier blocking value cancels a release of a DIFFERENT blocking tier, including a witnessed re-tier: the feature freeze is lifted green with no witness**
Repro: `cd <scratch>/r17b/adv-r19 && python3 t.py` (`--kind feature`; W = note + `ev:attest{…}` kept in the row):
```
== F1 I -(W I→F)-> F -> I (witnessed re-tier undone, no witness)
   R17b rc=0  no open blocks-new-feature-work obligation (1 open row(s) total) … GATE-12 PASS
   HEAD rc=0  no open blocks-new-feature-work obligation (1 open row(s) total) … GATE-12 PASS
== F2 I -(W I→A)-> A -> F -> I
   R17b rc=0  … GATE-12 PASS          HEAD rc=0  … GATE-12 PASS
== F3 I -(W)-> A -> F -> A -> I
   R17b rc=0  … GATE-12 PASS
   HEAD rc=1  GATE-12: docs/GAPS.md row OBL-T-90: effect changed blocks-new-feature-work → advisory since c85e907 without a witness
== F4 control: A -> F -> I (born advisory)      R17b rc=1 / HEAD rc=1  effect changed blocks-new-feature-work → blocks-install
== F5 control: I -(W)-> A -> F -> A             R17b rc=1 / HEAD rc=1  effect changed blocks-new-feature-work → advisory
```
Why it matters: in F1 the PO re-tiers a `blocks-install` row to `blocks-new-feature-work` (witnessed, as the rule demands); one cell edit back to `blocks-install` then opens new-feature specs with no note. F4 shows the identical last step refused when the row was not `blocks-install` earlier — whether un-tightening needs a witness depends on unrelated history. Only rows that held `blocks-install` inside the graded history can do this (hence MEDIUM, not HIGH). The code matches FORMATS §12 ("returning the cell to a blocking value the row left cancels that release and every release after it"), so this is a rule limit, not a coding slip; but GATES-SPEC's flat "a move to a different blocking value [is a release]" is false for these paths.
Smallest fix: (a) register it as a known limit next to the others and add the exception to the GATES-SPEC parenthesis ("…unless the row held that value earlier in the graded history"); or (b) for F1/F2 only, about 5 lines: a return is a restore only if at least one release it drops was unwitnessed in the row as it stood BEFORE the step (`before[rid][2]`); otherwise the step is graded as the release it is. (b) does not close F3 — closing F3 needs per-tier tracking, which is the reachability design that failed in the first R17b draft; I do not recommend it for this tag.

**ADV-R19-02 — LOW — CONFIRMED — introduced by this change (the "LATEST" sentences) / pre-existing (the other two) — stale sentences now state something false**
`grep -n "One prior version only\|LATEST release\|two steps only" scripts/wow/formats.json scripts/wow/gates.py` → `formats.json:1087` (`$effect_witness_scope_comment`: "a row's LATEST release … must be witnessed"), `formats.json:1091` (`$effect_witness_comment`: "One prior version only"), `gates.py:2247` (docstring: "two steps only (a release followed by a LATER registry commit is forgiven"), `gates.py:2259` (comment: "a row's LATEST release"). The new `$effect_witness_path_comment` says it supersedes only clause (2) of `$effect_witness_baseline_comment`; nothing retires the "LATEST release" wording, true at HEAD and false now. The three documents' own passages are clean: no "origin", "chain", "reachable" or "latest release" left, and FORMATS §12, the GATES-SPEC row, the INSTALL row and the refusal message agree with each other and with the gate on every path I ran (except the clause in ADV-R19-01).
Smallest fix: extend the path comment's "supersedes" to name the scope comment's LATEST clause and `$effect_witness_comment`; add one line to the docstring ("superseded below — R15b, R16b, R17b").

**ADV-R19-03 — LOW — CONFIRMED — pre-existing — a note whose effect values are backticked is refused and the message does not say why**
`t.py` A9: row `… effect: \`blocks-new-feature-work\`→\`advisory\` 2026-12-04 ev:attest{PO: "r" @2026-12-04} |` → candidate and HEAD both `rc=1 … effect changed blocks-new-feature-work → advisory since … without a witness`, the same text again. FORMATS §12 itself says "Code identifiers in registry cells go in inline backticks", and the refusal prints the note form inside backticks; only GATES-SPEC says "unmasked". Fix: add "(plain text, not in backticks)" to the message and to FORMATS §12.

**ADV-R19-04 — LOW — CONFIRMED — pre-existing — the `was_open` guard is not exercised by any test (mutation M3 survives)**
See Mutations. Side observation, not a new finding: that guard is what lets the already-registered "struck, then un-struck non-blocking" hole through when the cell is edited while the row is struck — fixture `B open → B struck → A struck → A open`: candidate `rc=0 … GATE-12 PASS`, M3 mutant `rc=1 … effect changed blocks-new-feature-work → advisory since e44a7c8 without a witness`, with 80/80 tests still green. Fix: one fixture asserting whichever behaviour is intended.

## Held
- A, prescribed handling: all 90 paths with one note per release, earlier notes kept → 0 refused by the candidate (`awk '$2=="cum" && $4!="None"' ex.out` → empty).
- A, remedy "restore the cell to `<old>`": clears the witness refusal in ONE step in 68/68 refused fixtures, restored in the worktree and committed (`grep -v "restore(wt)->None restore(ci)->None" rem.out` → empty).
- A, remedy "write the note": 54 fixtures clear in one step, 14 in two; in all 14 the second message names the row's next kept release and the message already says "each release owes its own note when the row moved in steps".
- A, named scenarios all pass: two rulings one note each (A1); witnessed release, tightening, witnessed release (A2); witnessed release, restore, same release with a fresh note (A3); release in the worktree only, noted (A4; unnoted is refused "since HEAD", A5); row struck at the end (A6); several rows, one witnessed, one restored, one untouched (A7); step 1 witnessed, step 2 not, restore to the middle (A13).
- A, two-step unwitnessed release: repaired by two notes, or by restore to the origin (A12: only the open-blocker message remains); restore to the MIDDLE is still refused naming the first release (A11) — intended, ADV-R17-01.
- A10: one direct note `F→A` for a path committed as F→I→A is refused naming F→I; the message is truthful and restore-then-re-edit works. Design choice, not reported.
- A8: two notes sharing one citation after the second are accepted by both engines — "its own note" is honoured; one ruling may cover two steps.
- B, candidate passes / HEAD refuses — 8 of 270: FIAF, IFAI, FIAIF, FAIAF, IFAFI, IAFAI, AFIAF, AIFAI, all note-less and all ending at the row's first blocking value. Candidate is right by the printed remedy (every earlier refusal on those paths said "restore the cell to" that value). IAFAI and FAIAF pass through a tightened other tier — the ADV-R19-01 mechanism in its note-less form.
- B, candidate refuses / HEAD passes — 28 of 270, all intended: 20 with the earlier ruling's note replaced by the later one (ADV-R18-03); 8 note-less (FIAI, IFAF, FIAFI, FAIAI, IFAIF, IAFAF, AFIAI, AIFAF) where a restore to the middle value or a fresh release after a restore leaves an earlier release unwitnessed (ADV-R17-01; HEAD false accepts).
- B: no other candidate-pass / HEAD-refuse case in the 270 fixtures or the 19 named ones; no false accept introduced beyond F3.
- Model check: an independent 12-line implementation of the documented rule predicts the candidate's verdict AND the pair it names in 270/270.

## Mutations
`python3 mut.py` — 5 applied (none among the nine already done), 1 survived:
- M1 return matched on the value moved TO (`r[1] == eff`) → `66 passed, 14 FAILED` — killed.
- M2 the LAST unwitnessed release is named instead of the first → `79 passed, 1 FAILED` — killed.
- M3 `was_open` dropped from the keep condition → `-> 80 passed` — **SURVIVED** (ADV-R19-04).
- M4 the citation no longer has to follow the note (`return bool(note)`) → `76 passed, 4 FAILED` — killed.
- M5 a return honoured only when it matches the row's latest kept release → `79 passed, 1 FAILED` — killed.
Original restored afterwards: `-> 80 passed`; `diff -q` against cand2's gates.py: identical.
