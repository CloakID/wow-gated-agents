# REVIEW v0.7.8 part 2 — ADV-R24 (adversarial: the three fixes made after ADV-R23, and the fix built on this review)

> **Disposition (2026-12-06, same round):** verdict as delivered — "not fit as it stands". **02 fixed (PO ruling):** the walk runs whenever the registry path has any commit in history, not only when HEAD holds the file; a version in which the file is deleted is one in which every row is absent. Tests first, red on the unchanged engine; five real-repository assertions; M501. A second fresh-context review of the fix (ADV-R24b, below) tried ten shapes against it and found no counterexample. **01 NOT fixed — built, refused in review, taken out (PO ruling), registered:** two OPEN rows with one id. A rule that read the blocking one first was built on a PO ruling with a refusal of such a pair as it stands; ADV-R24b refused it — it turned a pair at the two blocking values in the first graded version, followed by one advisory row, from a refusal into a pass (a regression, reproduced by the builder), left a pair at one value with one row deleted green, printed a remedy that fails when the second row is the blocking one, hid a standing release behind the pair's refusal, and made the witness depend on row order. Two open rows with one id are not one row: any rule that reduces them to a single row state loses a value. The engine is back at its part-1 reading; both shapes are pinned in the model as limits and named in OBL-PKG-38; the rule that reads an id's open values as a set changes the walk and the model's alphabet and has its own round. This was the first attempt at 01; it was parked at one, not two (FORMATS §7 allows two), by the PO's decision. **03 left by PO ruling:** a strike is not graded, so an open blocking row deleted while a struck row with its id stays reads as that row struck — stated under Limits in the GATE-12 row and in OBL-PKG-38. **04 (the model's spec): no counterexample inside the model's alphabet;** the reviewer's argument stands and is stated here: the spec covers one row in an existing registry, so "pinned in the model" means "checked against the spec" only inside that alphabet — the twin and registry pins record the real function's verdict.

Reviewer: a fresh-context read-only agent (Opus); every claim reproduced in a throw-away repository built the way the suite builds its fixtures. Tree: the round's working tree on the last part-1 commit (the code under review unchanged since it but for message text). Notation: F = blocks-new-feature-work, I = blocks-install, A = advisory; `[F, A]` is a registry version holding those rows of one id, in that order.

## Findings

| # | sev | which fix | finding | reproduction |
|---|---|---|---|---|
| 01 | HIGH | the twin rule | with two OPEN rows of one id the walk reads the last one only; the gate's blocking list reads both. A release or a deletion on the other is not seen. The same reading refuses a pure reorder | `[F, A]` committed, then `[A, A]`: PASS. `[F, A]` → `[A]`: PASS. `[A, F]` → `[F, A]`: refused as F → A |
| 02 | HIGH | the tracked test | "tracked" asked only whether HEAD holds the file: a registry whose deletion is committed and which is written again skipped the whole walk | `[F]` committed; `git rm`; commit; the file written again with `[A]`: PASS, "NOT RUN: … has no committed version" |
| 03 | MEDIUM | the twin rule + the struck carry | an open blocking row deleted while a struck twin of its id stays is green; the text is the same as striking the row | `[F, ~~A~~]` → `[~~A~~]`: PASS |
| 04 | — | the model's spec | no counterexample; the spec's reach is one row in an existing registry | by reading `held`, the routes, the breach test and the enumeration |

No counterexample for the tracked test on: a zero-byte commit followed by a release; a whitespace-only commit; a header-only re-add committed after a deletion; a linked worktree. None for a struck twin before or after the open row, at the same or another value, nor with an unreadable twin between versions.

Not checked by the reviewer: the suite and the full model run; macOS; shallow clones; the depth cap combined with twins; whether another gate refuses duplicate ids; a repository with no commit.

## ADV-R24b — the fix built on 01 and 02 (a second fresh-context read-only agent, scoped to the fix)

Verdict: "not fit" for the twin half; nothing found against the registry-history half.

| # | sev | finding | disposition |
|---|---|---|---|
| b1 | HIGH | regression: `[F, I]` in the first graded version read as unreadable with nothing to carry, so `[F, I]` → `[A]` and `[F, I]` → no row ended green; the engine before the fix refused both | the twin half taken out |
| b2 | HIGH | `[F, F]` → `[F]`, and `[F, F]` → `[F]` plus the other row under a new id at A: green; three texts said the opposite | the twin half taken out; the texts with it |
| b3 | HIGH | the printed remedy "give the second obligation an id of its own" fails when the second row is the blocking one (the engine before the fix refuses the same sequence) | the refusal and its remedy taken out |
| b4 | MEDIUM | the pair's refusal hid a standing release, so its remedy did not end in one step | taken out |
| b5 | MEDIUM | among open non-blocking twins the witness was searched on the last line listed: the same release with the same note passed or failed by row order; the twin spec did not pin which line is returned | taken out |
| b6 | MEDIUM | texts overstated what the engine did | the texts follow the engine again |
| b7 | LOW | a registry deleted after the baseline and started afresh is asked for its old open blocking rows until the depth cap; the remedy (put the row back, strike it) works | consistent with the rule; left |

Registry-history half, no counterexample after: delete then re-create with a release (committed, and worktree only); delete then re-create identical; `git mv` away, edit, `git mv` back; the same on a branch, merged; a registry deleted before the baseline with a fresh start; a deletion inside the marker commit; the marker not committed while HEAD has the file deleted; a registry on another branch only; an empty file, deleted, then an empty table; a prose-only historical version. No crash on any of them.
