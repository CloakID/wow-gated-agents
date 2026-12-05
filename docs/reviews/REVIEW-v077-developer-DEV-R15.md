# DEV-R15 — Developer-persona review of WoW v2 v0.7.7-draft (fresh context)

> **Disposition (R15b, 2026-12-04):** 01 (fixed, both causes — the preview runs, for each active run, `gate-2 --close`, `gate-8`, `gate-13` and `gate-9 --gate G4`, plus `gate-12 --kind feature`, under both engines and compares refusal LINES: a form red under both that gains a refusal is shown as `STAYS RED, NEW REFUSAL`, the block ends with `previewed:` / `NOT previewed:` lines, and "no change" says what it does not mean; `gate-2 --close` reports every close refusal together, so the walk's no longer sits behind "never updated"; the INSTALL and CHANGELOG sentences follow), 02 (decided — PO veto open, row D7 of `DECISIONS-v077-for-veto.md`: a `PO`-tier walk row closes G4 only when its overrule cell starts with a walk class or `confirmed`; a decided `resolved-in-run` owes its citation; the PASS line says whose classes these are; active runs only, and a walk with no `tier` column is not graded; stated limits: `orch_classification: "po"` is not wired into the check and the tier is self-declared), 03 (not dispositioned in R15b — no remediation hand-back owns the CHANGELOG's last line; the four tokens are filled at the release stamp), 04 (fixed-doc — INSTALL quotes the printed prefixes `GATE-2: G4 close:` and `GATE-2:`), 05 (fixed-doc — FORMATS §7: the one key governs both surfaces and there is no setting for one without the other; the status.mjs gloss is print text no remediation hand-back changed), 06 (fixed-doc — the walk-row format says cells 3–5 are prose and none opens with a status word; no INSTALL row, v0.7.6 refuses the cell identically), 07 (fixed — the walk-absent refusal quotes the five-cell row; message text only, with no test or mutation of its own), 08 (not dispositioned in R15b — installer print text, in no fixer's slate), 09 (not dispositioned in R15b — installer print text, in no fixer's slate), 10 (not dispositioned in R15b — status.mjs print text, in no fixer's slate), 11 (fixed-doc for the `## new-gaps` half — P4 step 2: such rows are proposed, not enrolled, and a CV keeps its home in GATE-7's escrow; the preview-advice half is installer print text, not dispositioned in R15b), 12 (fixed-doc for the four things the reviewer had to invent — where an `AM-<nn>` line sits, the re-verify report's name, the lane for the `merge_to_main` change, what P5 step 6 commits on a clean tree; the paragraph length is deferred to the reduction round, OBL-PKG-25, already open). The votes in the table below are answered row by row in `DECISIONS-v077-for-veto.md` (C5 with D7, C10). **Integrator's dispositions for the four the hand-backs left open:** 03 (the four CHANGELOG tokens are filled from the final run), 08 (the `--check` epilogue names the refusal and `--force-package` when a LOCAL line was printed), 09 (DEFERRED, NIT: the truncated section diff and the upgrade epilogue's install-time hints — folded into OBL-PKG-39), 10 (the HANDOFF advisory says "missing" and offers both causes instead of asserting a lost rewrite).

**Role.** An engineer whose product repo runs v0.7.6-draft with a run in flight, handed v0.7.7-draft (`/home/claude/engine` HEAD `60f3117`, base `80276e6`). Experience audit: I built the consumer, upgraded it, and continued the run from the shipped playbooks.

**Method.** Empirical. CONFIRMED = an exact command and its actual output below; PLAUSIBLE = read, not run. Everything ran on Linux (container, Python 3.13, node). The engine repo was not modified (`gates.sh formats-expand` was run there once; `git status` stayed clean).

**Fixtures (all under `<scratch>/r15/rev/dev/`).**
- `product/` — the consumer. `git init`, `src/price.js` + a test, v0.7.6 installed from `pkg-076/` (clone at `80276e6`), every commit through the real hooks. One ARCHIVED run `261101-rounding-r1` (spec signed G1+G4, plan, report with hand-back, RUN-REPORT with the six-row `## audit triggers` table). One ACTIVE run `261120-tiered-price-r1`, at P4 with both waves merged: `kind: fix` spec signed G1 with three ACs, `docs/REQUIREMENTS.md`, `docs/GAPS.md` with an OPEN row for a DEFERRED task, `docs/codebase/pricing.md`, a signed PLAN (3 units, 2 waves, `owns:`/`inputs:`/`areas:`/`governs:`, Verify + Non-vacuity columns, one bare `lint-ok:` cell), executor and verify reports with `## hand-back`, a delegate report `orch/walk-1.md` whose `ids:` lists the ids its table heads (the v0.7.6 green shape), HANDOFF with `## resume` + `clears: 0`, a `capture:` paste, `divergence-G2.md`, `walk-G4.md` with empty class cells (the v0.7.6 preparer shape), branches `base`/`int`/`U1..U3`. Green on v0.7.6: `sweep --run` 7/7 (tag `v076-green`); installed suite passed.
- `rows/`, `prev/` — scratch clones of `v076-green`, upgraded, used to trigger INSTALL rows the run did not meet naturally. These are CONTRIVED single edits to realistic artifacts; each is labelled below.
- Shortcuts I took, stated: the HANDOFF carries only `## state` and `## resume` (no `position`/`active-constraints`/`parked`/`pointers`); AT rows cite `ev:cmd{true => 0 …}`; Jira is cited, never called. Logs: `dev/logs/{pre-076,check,post-077,status-077,suite-077}.txt`.

## Verdict

**Sound to ship as a draft — with three things fixed before tagging.** The upgrade itself was clean: `install.sh` replaced the engine and the router section, nothing in my green v0.7.6 run turned red at `sweep --run`, `parity` passed, and the installed suite passed (816 `ok`, 1 SKIP, 0 FAIL). Every red I then met while continuing the run had an INSTALL row whose remedy worked when applied literally, or was a rule v0.7.6 already had. The four model fixes I exercised (re-dispatch per path, GATE-15 allocator scope, GATE-9 multi-record, the P5 re-point) all held from the consumer's seat. No BLOCKING finding.

Must fix before tagging:
- **DEV-R15-01** — the upgrade-impact preview told me "no gate changes verdict" three steps before my run went red on a new rule.
- **DEV-R15-03** — CHANGELOG top entry still carries four unfilled placeholders.
- **DEV-R15-04** — three INSTALL rows quote a message prefix the gate does not print.

Should be decided by the PO before tagging (it is one of the veto items): **DEV-R15-02**.

Counts: BLOCKING 0 · MAJOR 2 · MINOR 5 · NIT 5.

### "Decided in the PO's absence" — the items I actually met, and my vote

| Item | Where I met it | Vote |
|---|---|---|
| Walk preparer PROPOSES the class; only `PO`-tier rows are asked (prodsim/F-130, engine/F-153) | P4 step 2, `gate-2 --close` | **Veto as built** — see DEV-R15-02. The gate now prints `N/N classified` over the ORCH's own proposals with no PO mark on a `PO`-tier row. Keep the proposal model; either make the PASS line say "proposed" and require a filled decision on `PO`-tier rows, or default `orch_classification` to `po` until that exists. |
| `install.sh --check` previews which gates go red, no legacy cut-off (prodsim/F-117) | upgrade | Keep, but not with today's wording — DEV-R15-01. |
| An in-place reconciliation section IS a modification and owes an `AM-<nn>` line (engine/F-145) | P4 step 3 | Keep. One line, the refusal names the exact shape. Cost: the spec's `AM-01` sat two lines under a sentence citing the PLAN's `AM-01` — ids are per document, and it reads badly; I would not veto over it. |
| `int`, not `base`, is the ORCH's branch after run open (engine/F-140) | first step after upgrade | Keep. One `base`→`int` merge under the bare trailer, as INSTALL's "process changes" paragraph says. |
| Re-dispatch availability per path; a lower-wave consumer of an existing path is accepted (advisor/F-202 et al.) | AM-01, U1 re-dispatched at wave 3 | Keep. It was the only way to express what P3 told me to do. |
| `inputs: <path> @wave-<n>` (advisor/F-203) | AM-01 | Keep. Four nearest-invalid forms were refused with usable messages. |
| Empty walk class AND out-of-vocabulary word both refused (engine/F-150) | `gate-2 --close` | Keep. |
| A delegate allocates no `DEV-` id; a table-row head in a delegate file is a reference | `orch/walk-1.md` | Keep. Both the old misstated `ids:` and the truthful `ids: none` pass. |
| GATE-3/5 keep the archive exclusion for a named path and refuse a call that graded nothing (engine/F-125) | `--paths` probes | Keep. The refusal points at the P5 sweep. |
| Effect release needs a witness in the row (prodsim/F-143) | contrived | Keep. |
| `merge_to_main` literals `pr`/`ff`/`merge` (advisor/F-216) | P5 step 0 | Keep. Text only — no engine reads the key. |
| Damaged HANDOFF is REPORTED, not refused (advisor/F-207) | status.mjs | Keep as advisory; fix the wording (DEV-R15-10). |

Not met, so no vote: AT-2 trigger counting, `VF-ORCH`/`CV-…-ORCH` ids, the legacy tokenless `signed:` record, the run-commit union in GATE-5, GATE-13's idiom-key `lint-ok:`, the every-agent tool-refusal contract, parked-unit tagging.

## Findings

**DEV-R15-01 — MAJOR — CONFIRMED — the upgrade-impact preview said "no gate changes verdict" for a repo whose in-flight run goes red on a new rule at its next step**

`install.sh:704-765`. The preview runs `sweep` and `sweep --p5` under both engines and compares the PASS/FAIL verdict per gate.

```
$ bash /home/claude/engine/install.sh --check product      # at tag v076-green
  upgrade impact (prodsim/F-117) — sweep and sweep --p5 on a scratch clone of the target's HEAD, installed engine vs package engine (uncommitted work and parity are not previewed):
    no gate changes verdict
```
After the upgrade, P4 step 4 on the same walk file that was in the repo at preview time:
```
$ scripts/wow/gates.sh gate-2 --close --run 261120-tiered-price-r1
GATE-2: G4 close: 1 of 1 walk item(s) carry no classification in runs/261120-tiered-price-r1/walk-G4.md: VF-U1-01 — cell 2 of each item's row states its class …
```
Two causes, both in the comparison:
- **FAIL→FAIL hides new reasons.** `sweep --p5` runs GATE-2 in its close form, which was already red under v0.7.6 for the ordinary mid-run reason (`REQ row(s) never updated`). The walk refusal sits behind it. A run at P3 or early P4 is always in this state.
- **Most of the table's gates are not in either sweep.** GATE-8, GATE-13, GATE-12, GATE-10, `gate-9 --gate` and every `--paths` form are never run by the preview, so 13 of INSTALL's 28 rows (1–6, 9–11, 19, 20, 25, 27) cannot appear in it. My second red (bare `lint-ok:` on an amended plan row, GATE-8) is one of them.

The preview does work when a verdict flips (control, `prev/`: double-backticked evidence committed under v0.7.6 → `WILL GO RED gate-3 under sweep: PASS now, FAIL under the package engine`).

Why it matters: INSTALL's table opens with "`install.sh --check` previews the gate verdicts that change", and the CHANGELOG says it "previews the verdict changes before the upgrade". "No gate changes verdict" reads as "nothing goes red"; I committed the upgrade on that basis.

Smallest fix: compare failure LINES per gate (print lines present under the package engine and absent under the installed one), and end the block with one line naming what is not previewed — `gate-8`, `gate-13`, `gate-12`, the `--close`/`--gate` forms. Or, cheaper, change the "no gate changes verdict" line to say exactly that and point at the table.

**DEV-R15-02 — MAJOR — CONFIRMED — `gate-2 --close` certifies `N/N classified` on the preparer's proposal alone; a `PO`-tier row with no PO decision closes, and a PO overrule to `resolved-in-run` owes no citation**

`docs/process/P4-REPORT.md:7` ("the gate reads cell 2 only; a PO overrule goes in the `overrule` cell"). Contrived walk rows on the realistic run (`rows/`):

```
| VF-U1-01 | accept-as-gap | proposed | PO | TBD |
$ scripts/wow/gates.sh gate-2 --close --run 261120-tiered-price-r1
     walk: 1/1 RUN-REPORT item(s) classified in runs/261120-tiered-price-r1/walk-G4.md
GATE-2 PASS

| VF-U1-01 | defer | proposed: leave for the next run | PO | resolved-in-run — PO: it was fixed, no citation given |
     walk: 1/1 RUN-REPORT item(s) classified …
GATE-2 PASS
```
Nearest invalid that IS refused (held): `resolved in run` in cell 2 with no citation; `COMPLETED` in cell 2; an empty cell 2.

Why it matters: the finding this answers (prodsim/F-130) was that classes were attributed to the PO when the PO had only bulk-approved. The gate's PASS line still says "classified", and it is now satisfied by the party being checked — the row above is `PO`-tier, undecided, and green. The citation rule for `resolved-in-run` is skipped whenever the class arrives by overrule. The docs do say "no gate counts these rows yet"; the PASS line does not.

Smallest fix: the PASS line says `walk: N/N item(s) carry a proposed class; K PO-tier row(s), K decided` and the close refuses a `PO`-tier row whose `overrule` cell is empty or a placeholder (a PO who agrees writes the same class); apply the citation rule to the class in the `overrule` cell when one is there.

**DEV-R15-03 — MINOR — CONFIRMED — the CHANGELOG top entry ships four unfilled placeholders**

`CHANGELOG.md:19`:
```
$ grep -n "SUITE_TOTAL\|MUTATION_COUNT\|MUTATION_RANGE\|REVIEW_LINE" CHANGELOG.md
19:- Suite 641→SUITE_TOTAL assertions; MUTATION_COUNT mutations (MUTATION_RANGE), each killed by its own tests. … Reviewed before publish: REVIEW_LINE.
```
The installed suite in my consumer printed 816 `ok` lines, 1 SKIP, `ALL GATE TESTS PASSED`. Fix: fill the four tokens at the release-stamp commit. The other stamps are consistent: `formats.json` `"version": "0.7.7-draft"` = the CHANGELOG heading; every doc modified since `80276e6` carries `DRAFT v0.7.7` and a `v0.7.7-draft:` last commit; P0-GROUND is unmodified and keeps v0.7.5; README says v0.7.6 is current and v0.7.7 is under review; `formats-expand` regenerates with no diff.

**DEV-R15-04 — MINOR — CONFIRMED — three INSTALL rows quote `GATE-2 --close:` where the gate prints `GATE-2: G4 close:` (or `GATE-2:`)**

`INSTALL.md` "what goes red" table, rows 14–16.

| INSTALL says | The gate printed |
|---|---|
| `GATE-2 --close: … walk item(s) absent from …` | `GATE-2: G4 close: 1 of 1 walk item(s) absent from runs/…/walk-G4.md: VF-U1-01 — …` |
| `GATE-2 --close: walk row(s) classified resolved-in-run carry no ev: citation` | ``GATE-2: G4 close: walk row(s) classified `resolved-in-run` carry no ev: citation: VF-U1-01 — …`` |
| `GATE-2 --close: REQ row(s) never updated in run <id>` | `GATE-2: REQ row(s) never updated in run 261120-tiered-price-r1 — …` |

Rows 12 and 13 of the same table already use the printed `G4 close:` prefix. Someone searching the table for the text on their screen misses these three. Fix: the printed prefix.

**DEV-R15-05 — MINOR — CONFIRMED — `orch_classification` now has two meanings, and status.mjs explains only the old one**

- `docs/process/FORMATS.md:83` (§7, since v0.7.5): `"po"` = the PO, not a verifier, classifies ORCH bookkeeping.
- `docs/process/P4-REPORT.md:7` (v0.7.7): "`orch_classification: "po"` (wow.config.json) keeps every row the PO's" — every WALK row.
- `scripts/wow/status.mjs:846` prints, for `po`: "the PO classifies ORCH amendments' findings and DEV-ORCH per item".

`grep -c orch_classification scripts/wow/gates.py` → 0: no gate reads it, so both meanings are conventions on one key. A repo that wants the old walk behaviour back also gets per-item bookkeeping questions the PO declined on 2026-09-25. Fix: a second key for the walk, or one sentence in FORMATS §7 saying the key governs both.

**DEV-R15-06 — MINOR — CONFIRMED (the rule is v0.6.3's; v0.7.7's row format walks you into it) — a walk `disposition + basis` cell that opens with a status word turns GATE-3 red after `gate-2 --close` has passed**

```
| 261120-tiered-price-r1.T03 | defer | DEFERRED row stands; successor OBL-BILL-01 (docs/GAPS.md) — leaves signed work undone | PO | |
$ scripts/wow/gates.sh gate-2 --close --run 261120-tiered-price-r1   → GATE-2 PASS
$ scripts/wow/gates.sh sweep --run 261120-tiered-price-r1
FAIL gate-3
     runs/261120-tiered-price-r1/walk-G4.md:6 cell 'DEFERRED row stands; successor OBL-BILL-01 (docs/GAPS.md) — ' begins with status token 'DEFERRED' but is not a bare status …
```
The v0.7.6 engine refuses the same cell (checked in a worktree at `v076-green`), so this is not an upgrade red and has no INSTALL row. It matters now because v0.7.7 makes every row carry a basis, and P4 step 2's own gloss for the class is "**defer** (DEFERRED row, successor + discharge)". Fix: one sentence in the walk-row format ("cells 3–5 are prose: do not open one with a status word"), or exempt walk cells after the second from the status-row test.

**DEV-R15-07 — MINOR — CONFIRMED — the walk-absent refusal still quotes the three-cell row**

`gate-2 --close` with the VF row removed prints "…(FORMATS §4 walk row: `| <item id> | <classification> | <disposition> |`)". FORMATS §1 (line 10) and P4 step 2 define five cells (`… | <disposition + basis> | <tier> | <overrule> |`). The integration commit's title says "walk refusal text follows the proposed-class model"; this message was missed. Fix: the five-cell shape in the message.

**DEV-R15-08 — NIT — CONFIRMED — `--check` ends with "re-run install.sh to upgrade" directly under a `LOCAL modified since install` line that makes the re-run exit 6**

`rows/`, after appending one line to `docs/process/P3-RUN.md`: `--check` lists `LOCAL    modified since install: docs/process/P3-RUN.md` and closes with `DRIFT FOUND — re-run install.sh to upgrade (a CLAUDE.md section carrying local edits is refused …)`. The re-run prints `REFUSED before writing anything` and exits 6. The refusal itself is good and `--force-package` works. Fix: when a LOCAL line was printed, the epilogue names the refusal and `--force-package`.

**DEV-R15-09 — NIT — CONFIRMED — two smaller installer prints**

- The CLAUDE.md section diff in `--check` stops mid-hunk: the last lines are `| 11c10` and the `<` side, with no `>` side and no "… N more". (`dev/logs/check.txt`.)
- An upgrade ends with "Next … 1. set the Jira project key" and "commit … 'chore: install WoW v2 0.7.7-draft'" when the key is set and this is an upgrade.

**DEV-R15-10 — NIT — CONFIRMED — the HANDOFF structure advisory states a cause it cannot know**

status.mjs: "HANDOFF structure: no '## position' section; … — a rewrite lost it; restore it from git before the next delegation". My HANDOFF never had those sections (my shortcut). "Missing" is the fact; "a rewrite lost it" is an inference, and "restore it from git" sent me looking for a version that does not exist.

**DEV-R15-11 — NIT — CONFIRMED — the preview's advice and P5 pull opposite ways, and so do P4 and the CHANGELOG on `## new-gaps`**

- `install.sh:761`: for a gate that will go red, "archive the closed run (runs/archive/** is not re-graded), or record the gap in docs/GAPS.md". `P5-PUBLISH.md` step 3: "Archival is a P5 step, not an escape hatch". Recording a gap turns no gate green.
- `P4-REPORT.md:7`: "`## new-gaps` rows routed from executor observations … are read by the preparer and proposed as walk rows". CHANGELOG: "declined: … enrolling `## new-gaps` CV rows as walk items (their home is GATE-7's escrow)". Both can be true (proposed, not gate-enrolled), but I had to read both twice to decide whether my CV belonged in the walk. I wrote the row; the gate ignored it.

**DEV-R15-12 — NIT — CONFIRMED — the new text is longer than it needs to be to be followed; things I had to invent**

- `P4-REPORT.md` step 2 is one paragraph of 4,864 characters. The three facts I needed to write a walk the gate accepts (five cells; cell 2 starts with a class; `resolved-in-run` cites) start around character 3,300. Step 5's AT-2 bullet is about 1,900 characters. The router is within budget (39 lines of 60); its longest line is 754 characters (line 30, non-negotiable #8).
- Invented, because no doc said: where an `AM-<nn>` record line sits in a spec or plan (the gate accepts it anywhere); the name of a re-verify report — `*-verify-<n>.md` appears only in INSTALL and GATES-SPEC, while FORMATS §9 still lists `U<n>-verify.md` as the only verifier file; the lane for changing `merge_to_main` at P5 step 0 ("set the key, do not deviate" — I used `[WOW:publish]`); what P5 step 6's "commit `[WOW:publish]`" commits when steps 0 and 3 have committed everything (nothing — the tree was clean).

## Upgrade walk log

1. **v0.7.6 state.** `sweep --run 261120-tiered-price-r1` 7/7; `gate-7` PASS; suite passed. To get there I had to list `VF-U1-01, DEV-U2-01` in the walk preparer's `ids:` although it only cites them — the v0.7.6 "definition by position" defect, reproduced.
2. **`install.sh --check`.** File-level drift list accurate; router diff shown (cut mid-hunk); `upgrade impact … no gate changes verdict` — accurate for the two sweeps, incomplete for the run (DEV-R15-01).
3. **`install.sh`, commit `[WOW:publish]`.** Clean; the router section was replaced as INSTALL's last row says.
4. **After upgrade.** `sweep --run`: 7/7. `sweep --p5 --run`: GATE-2 red for `REQ row(s) never updated` — red on v0.7.6 too, correct mid-run. `parity`: PASS. `status.mjs`: exit 0; new lines seen — AT-3 root-blocker gloss, the "distinct ids MENTIONED" qualifier, the HANDOFF structure advisory. Suite: 816 ok, 1 SKIP, passed.
5. **Reds against INSTALL's table (28 rows).**

| # | Row | How met | Message matches | Remedy applied literally |
|---|---|---|---|---|
| 1 | GATE-8 bare `lint-ok:` | natural — AM-01's new row | yes | `lint-ok: docs/pricing.md — <reason>` → green |
| 7 | GATE-15 on an unlisted `orch/` role | contrived `orch/notes-1.md` | yes ("any GATE-15 refusal") | completing the four fields → green |
| 8 | `classify-<n>.md` with no hand-back | contrived | yes | rename → green |
| 9 | `gate-3`/`gate-5 --paths` graded 0 | contrived, archived file | yes | n/a (use the P5 sweep) |
| 10 | `--paths` on a missing file | contrived, GATE-3/5/9/14/15 | yes, all five | n/a |
| 11 | `gate-15 --paths <archived report>` | contrived | yes; the valid report passes | n/a |
| 12 | walk with no classification | natural — my v0.7.6 walk | yes | class in cell 2 → green |
| 13 | not a walk class | contrived (`COMPLETED`) | yes | → green |
| 14 | OPEN `## defects` VF row absent from the walk | contrived | **prefix differs** (DEV-R15-04) | add the row → green |
| 15 | `resolved in run` uncited | contrived | **prefix differs** | cite the commit → green |
| 21 | three-digit CV, truncated registry row | contrived | yes | rename the row → green |
| 22 | CV in `*-verify-<n>.md` | natural — `U1-verify-2.md` | yes | registry row → green |
| 23 | decorated DEFERRED first cell | contrived | yes | n/a |
| 24 | double-backticked evidence | contrived | yes | n/a |
| 25 | unwitnessed effect release | contrived, two commits | yes, every `--kind` | `effect: …→… <date>` + `ev:attest{…}` in the row → green |
| 26 | install REFUSED, exit 6 | contrived | yes | `--force-package` → exit 0 |
| 27 | GATE-12 at a fix iteration | contrived | yes | `--ref OBL-BILL-01` → green |
| 28 | router section replaced | natural | — | nothing to do |

   **Rows not triggered: 10** — 2–6 (the five other GATE-8 `owns:` rows), 16 (REQ id named on another row), 17 (GATE-5 drift made blocking), 18 (the `signed:` reorder), 19 (second-iteration G4), 20 (GATE-13 after a reorder). Not attempted within the budget; none was tried and found untriggerable. Row 1's GATE-13 half was also not triggered.
   **Reds with no row:** one — GATE-3 on a walk disposition cell (DEV-R15-06), which v0.7.6 refuses identically. GATE-9's "AM count did not grow" on the reconciliation section also has no row; v0.7.6 refuses it too and P4 step 3 now states it.
6. **Continuing under v0.7.7.**
   - `base`→`int` merge, then **AM-01**: `dispatched_at_wave: 3` on U1, `inputs: tests/price.test.mjs @wave-2`, new task T05. `gate-8 --run` and `--boundary 3` green after the `lint-ok:` remedy; U3 (wave 2) reading U1's existing `src/tier.js` was accepted. `int`→U1 merge, T05, merge back, `AM-01-verify.md` and `U1-verify-2.md`.
   - **P4.** REQUIREMENTS rows; walk rewritten with five cells; `gate-2 --close` → `walk: 1/1 … classified`. Spec reconciled in place: section alone → GATE-9 refuses and names `AM-01 — <date> — <who> — …`; one record line → green. `signed: G4` as a further line under G1, own commit → `gate-9 --gate G4 --run` PASS ("0 G4 record(s) … when the PLAN was signed, 1 now"); `--gate G1` still passes.
   - **P5.** `merge_to_main: merge`; main→int, int→main; `git mv` to `runs/archive/`; P5 sweep before the re-point: GATE-5 and GATE-7 report "4 citation(s) in 2 document(s) resolve only at the archive rewrite" as advisory, GATE-7 red only for the surviving branches; re-point in its own commit, branches deleted → `sweep --summary --p5 --run`: **8/8**.

## Held

- **The upgrade did not turn a green v0.7.6 run red.** `sweep --run` 7/7 before and after; the archived run was not re-graded.
- **GATE-15 allocator scope.** A delegate file with `ids: none` over a table of cited ids passes; so does the old misstated form. A verifier citing `DEV-U1-01` and another unit's `VF-U2-07` at table-row heads, and an executor citing `VF-U1-01` and a sibling's `DEV-U2-01` at bullet heads, pass without listing them.
- **`@wave-<n>`.** `@wave-9` and `@wave-3` (not strictly lower than the unit's cut), a path that does not exist, and `@wave-x` are each refused with a message that names the fix; `@wave-1`, `@wave-2` and stray spacing pass.
- **GATE-9 on one header.** G1 above G4 passes both `--gate` forms; the refusal before the G4 line exists names the in-place route, not a v2.
- **P5 step 3 re-point of a signed spec** (probe branch `probe-repoint` in `product/`): a commit that only changes `runs/<id>/` to `runs/archive/<id>/` passes GATE-9; a one-word edit in the next commit is refused with "2 record line(s) before this change, 2 after".
- **`--paths` honesty.** Missing file refused by all five gates; archive-only call refused with the rule that dropped it.
- **Installer refusal.** Exit 6 before any write, file named, nothing lost; `--force-package` restores.
- **Walk class reading.** Bold, trailing words, `Resolved_In_Run`, and spaces for hyphens are all read as the class; the count in the PASS line is real.
