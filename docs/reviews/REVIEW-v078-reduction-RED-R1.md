# REVIEW v0.7.8 part 2 — RED-R1 (four fresh-context reviews of the context reduction)

> **Disposition (2026-12-06, same round):** every review tried to break one claim — *no rule an agent or a gate relies on was lost, weakened or changed, and nothing new was added*. One HIGH and about twenty smaller findings; every finding that names a loss or a change of meaning is fixed in the round, the rest are stated below. **FORMATS (R1a): fit after three fixes — all three made** (the mapper's manifest and "probe runs" back in §14; "and every release after it, witnessed or not" back in §12). **P2 / P3 / P4 (R1b): no HIGH; P2 fit; P3 and P4 fit after the listed fixes — all made** (the AT-1 row is an example again, not a mandate; "committed … the package ships none" back on the AT-2 counter; the provenance clause's achievable bar restored; "in a fix wave", "at commit" and "Maintain HANDOFF.md" restored; two pointers corrected). **GATES-SPEC (R1c): fit after four fixes — all made** (01 HIGH: a `--p5`-only refusal had moved into the general list of GATE-7 — moved back; the walk-class normalisation back in GATE-2; the iteration binding listed under GATE-9's refusals; the GATE-5 limit reworded so it cannot be read as preflighting prose). Two findings of R1c were not losses but gaps the earlier text shared, put to the PO and ruled: the GATE-11 "repair commit" sentence did not describe the engine (reproduced: with the freeze armed and the committed config unreadable every commit is refused) — **corrected by PO ruling**; three part-1 rules of GATE-12 stood in no row — **added by PO ruling**. **Small files, messages, INSTALL (R1d): no HIGH or MEDIUM; fit after three LOW fixes — all made.** Not fixed, by judgement: three LOW wording items of R1a (a prohibition where the old text described; an imperative derived from a story; one capital letter), R1d-04…-06 (sentences that only restated what a neighbouring sentence still says) and R1d-07 (GATE-2 and GATE-9 print "nothing to check" where INSTALL says "subject line"; the sweep counts both). Measured sizes, not the estimates of the scoping proposal, are the budgets (PO ruling): the proposal said 137,800 bytes, the rewrite that keeps every rule clause is 172,784.

Reviewers: four fresh-context read-only agents (Opus), one per subject, none of which built the text it read. Old text: the last part-1 commit. New text: the round's working tree. What they were shown: both versions of the files and the engine. What they were asked: to break the claim above, sentence by sentence, and to open every pointer's target.

## R1a — `docs/process/FORMATS.md` (54,582 → 42,512 bytes)

| # | sev | finding | disposition |
|---|---|---|---|
| 01 | MEDIUM | the mapper's manifest (area paths, the §6 front-matter schema, the stale map) stood only in the deleted §14 table | fixed — back in §14 |
| 02 | MEDIUM | "probe runs" as a delegated P1 step stood only in the deleted table | fixed — back in §14, as the table had it |
| 03 | MEDIUM | §12: "cancels that release" had lost "and every release after it, witnessed or not" | fixed |
| 04 | LOW | §1: the bare-trailer scope now matches LANES.md, which was already wider | intended; LANES.md is the home |
| 05 | LOW | §14 names the walk preparer as the deriver of the AT values for the first time | kept; P4 step 5 now says the same |
| 06–08 | LOW | wording | not changed |
| 09 | LOW | an engine message sent the reader to §3 for the pipe escape; the rule is in §12 (older than this round) | fixed by PO ruling |

Checked and holding: every cell of the deleted §14 table for P2–P5 is stated in its phase doc or in §14; every `FORMATS §n` an engine message cites still holds the content; the text agrees with `formats.json` on the values compared.

## R1b — `docs/process/P2-PLAN.md`, `P3-RUN.md`, `P4-REPORT.md`

| # | sev | finding | disposition |
|---|---|---|---|
| 01 | MEDIUM | P4 step 5: "Derive AT-1 with that command" turned an example row into a mandate | fixed — "That row is an example" |
| 02 | MEDIUM | P4 step 5, AT-2: "committed" and "the package ships none" dropped from the counter | fixed |
| 03 | MEDIUM | P3 step 4: the achievable bar of the provenance clause read only as a disclaimer | fixed — the old sentence restored |
| 04 | LOW | P3 step 3: "in a fix wave" dropped | fixed |
| 05 | LOW | P3 executor: "at commit" dropped from the GATE-14 sentence | fixed |
| 06 | LOW | P3 step 8: "Maintain HANDOFF.md" dropped | fixed |
| 07 | LOW | P4 step 2 pointed to FORMATS §7 for a walk-row overrule; the cell is in §1 | fixed — "§1, §7" |
| 08 | LOW | a docstring in `gates.py` still cited P4 step 2 for the cell rule | fixed — FORMATS §1 |
| 09 | LOW | the AT derivation was named in step 2 only | fixed — step 5 names the walk preparer |

Checked and holding: every pointer from these files lands on text that states the rule; AT-1…AT-6 and the stand-in definition are complete; the AT-1 example row is byte-identical; the "a sentence, no gate reads it" markers stand on the same rules; every cited step number and heading lands on the right text.

## R1c — `GATES-SPEC.md` (74,652 → 57,461 bytes)

| # | sev | finding | disposition |
|---|---|---|---|
| 01 | HIGH | GATE-7: "fewer trigger rows than `audit_triggers` declares" is refused at `--p5` only; the rewrite listed it among the general refusals | fixed — moved into the `--p5` list |
| 02 | MEDIUM | GATE-2: "spaces and underscores read as hyphens, leading decoration ignored" gone | fixed |
| 03 | MEDIUM | GATE-11: the "repair commit" sentence (unchanged by the rewrite) is not what `gate_11` does | corrected by PO ruling, after a reproduction |
| 04 | MEDIUM | GATE-9: the iteration binding stood under Checks only | fixed — listed under Refuses |
| 05 | MEDIUM | GATE-12: three part-1 rules stood in no row, before or after | added by PO ruling |
| 06 | LOW | GATE-5: a limit could be read as preflighting bare prose | fixed |
| 07 | LOW | OBL-PKG-20's pointer dropped where its landed halves were cited | kept dropped; no stated limit was lost |
| 08–09 | LOW | pipe counts; one sentence made explicit | no change |

Also found while the builder worked and fixed before review: the PO-tier cell grammar of GATE-2 had been replaced by a pointer to FORMATS §1, which holds less of it — the gate's exact reading is back in the row. Parity's needs hold: one `| GATE-n |` line for each of 1–15, the six schema tokens, the Config keys table with every key.

## R1d — `P0-GROUND.md`, `P1-SPEC.md`, `P5-PUBLISH.md`, `LANES.md`, `CLAUDE-WOW-SECTION.md`; the messages; `INSTALL.md`, `formats.json`

| # | sev | finding | disposition |
|---|---|---|---|
| 01 | LOW | P5 step 1 pointed to P4 for "the traceability home"; P4 did not carry the words | fixed — the pointer removed (P4's Load line states it) |
| 02 | LOW | P1: "the PO signs a committed artifact" had become implicit | fixed |
| 03 | LOW | P1 step 0: "the registry says what must happen first" dropped | fixed |
| 04–06 | LOW | three sentences that restated a neighbour | not restored |
| 07 | LOW | INSTALL step 6: two gates say "nothing to check", not a subject line | not changed |

Messages: only message text changed in `gates.py` and `status.mjs`, plus `gate_9` (below) and one variable that fed two messages; no placeholder/argument mismatch in any changed format string (scanned over the syntax tree, old and new); no remedy, command or path lost; no test expects a removed id; the two updated expectations are not weaker. Ids left in printed strings: registry ids (`OBL-PKG-nn`) only. `gate_9`: the amendment refusal is collected in a list where it is built, in place of matching the string of a finding id in every message — the same messages are classified as before, except that a pass note whose path happened to contain that string no longer fails the gate (kept by PO ruling); mutation: 12 assertions red in `test-gate-9.sh` with the key removed.

## Not checked by any of the four

Engine behaviour beyond the spot checks named in each review (GATE-2 walk, 5, 7, 9, 11, 12 for R1c); the reduction of a file by a reviewer assigned another; `DESIGN-RATIONALE.md`'s appendix; behaviour on refusal paths the suite does not reach (static analysis only).
