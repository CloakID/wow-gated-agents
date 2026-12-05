# REVIEW — v0.7.7-draft doc consistency — DOC-R15 (adversarial, fresh context)

> **Disposition (R15b, 2026-12-04):** 01 (fixed-doc — P2, the GATES-SPEC GATE-8 and GATE-13 leads, two INSTALL v0.7.5 rows and two README bullets name the form the engine reads: `lint-ok: <path | id>[, …] — <reason>` for GATE-8, `lint-ok: <idiom key> — <reason>` for GATE-13), 02 (fixed — engine half: with no record naming G4, `gate-9 --gate G4 --run <id>` counts every `signed:` record and refuses a header that gained none since the run's PLAN was signed, `_iteration_binding`; closing the hole by counting, not by demanding the token, is decided — veto open; residual stated: without `--run`, or where the two commits cannot be ordered, a tokenless record still closes; doc half: one form, `signed: G<n> <date> ev:jira{KEY-nn}`, home FORMATS §10, pointers in P1, P2, P4, the router and GATES-SPEC), 03 (decided — PO veto open: the ORCH alone allocates `CV-<run>-ORCH-<nn>`, in RUN-REPORT `## new-gaps`; a delegate allocates `VF-ORCH-<nn>` only, so a delegate that names the CV cites it and `ids: none` is truthful — `handback.allocator_scope.role_families.delegate` no longer carries `cannot_validate`; the rule paragraph is written once, for FORMATS §1, with pointers), 04 (fixed-doc — OBL-PKG-16 and OBL-PKG-04 struck, each with a discharge citation beside the creation one; striking OBL-PKG-16 with the witness limits left in OBL-PKG-38 is decided — veto open), 05 (fixed-doc — the pilot path in the formats comment and the GATE-8 test fixtures is replaced by neutral shapes, and the pilot repository name is out of the CHANGELOG — decided, veto open; one occurrence in an engine docstring was handed to the integrator), 06 (fixed-doc — P3's branch model names the three ORCH commits on a unit branch and the `int`→`main` merge kind), 07 (fixed-doc — P3 step 4 and FORMATS §1 / §7 name the classifier delegate and its file), 08 (fixed-doc — "41 design ROWS decided and built — 56 individual decisions", and the table ships as `docs/reviews/DECISIONS-v077-for-veto.md`, where the R15b decisions are added and the totals restated), 09 (fixed-doc — "a merge on a FAIL grade"), 10 (fixed-doc — the four INSTALL cells quote the printed text), 11 (fixed-doc — "an unevidenced struck row" dropped from the new-reds list), 12 (fixed-doc — "one per trigger," removed), 13 (fixed-doc — the walk-row pointer is FORMATS §1; the engine's own refusal text is DEV-R15-07), 14 (fixed-doc for three of the four nits — advisor/F-207 has a home in OBL-PKG-36 and the `ev` cells of OBL-PKG-31…42 no longer name builders; declined: P0-GROUND keeps `DRAFT v0.7.5`, because the file is unmodified since v0.7.5 and parity's rule is header stamp = the version of the last commit that touched the file; the status.mjs gloss is engine print text, handed to the integrator). No engine behaviour changed in the doc commit, so it carries no mutation; the suite and parity were re-run on it. The budget section stands: R15b added 1.0% to the doc set, and the reduction is the v0.7.8 round (OBL-PKG-25).

**Subject:** `/home/claude/engine` at HEAD `60f3117` against base `80276e6`; the shipped doc set (`docs/process/*`, `GATES-SPEC.md`, `INSTALL.md`, `CLAUDE-WOW-SECTION.md`, `README.md`, `CHANGELOG.md` top entry, `docs/GAPS.md`) against itself and against `scripts/wow/gates.py`, `formats.json`, `status.mjs`, `install.sh`.

**Method.** Read the whole doc diff; for each rule in the task list, grepped every statement of it across the set; resolved every dotted formats key the new text names against `formats.json` (all resolve except two that GAPS registers as owed); matched every INSTALL "You will see" string against the engine's format strings; ran fixtures in a copy (`<scratch>/r15/rev/doc/eng`, never the original). `/home/claude/engine` was not modified.

**Fixtures (all under `<scratch>/r15/rev/doc/`, each `bash <script> <dir>/eng`):**
- `t9.sh` — GATE-9 on an in-place (`kind: fix`) spec written the way the playbook Close lines say (realistic).
- `t2.sh` — `gate-2 --close` on a `walk-G4.md` in the documented 5-cell row shape plus the `## ORCH classification` table (realistic).
- `t15.sh` — GATE-15 on delegate/executor/re-verifier reports citing and allocating ids (realistic shapes from P3 steps 6/7 and FORMATS §7).
- Suite files `test-gate-{8,13,7,15,12}.sh` run in the copy: 100 / 39 / 133 / 66 / 39 passed, 0 failed (logs `tg*.log`). Used as the evidence for GATES-SPEC refusal/accept claims on `lint-ok:`, the escrow discharge model, `@wave-<n>`, and the effect witness.

## Verdict

**Not as-is.** No HIGH finding: nothing found in the docs blocks or corrupts valid consumer work, and the engine does what GATES-SPEC's `**v0.7.7:**` passages say wherever I ran it. But five MEDIUM findings should be fixed before tagging, because each is either a playbook sentence a pilot will follow into a red gate or a hole, a registry row the release made false, or text in a public repo that came from an undisclosed pilot:

- **DOC-R15-01** — playbook still prescribes bare `lint-ok: <reason>`, which the release refuses.
- **DOC-R15-02** — five Close lines prescribe the tokenless `signed:` form, under which G4 closes with no G4 sign-off and the new iteration binding never runs.
- **DOC-R15-03** — two statements of who allocates `CV-<run>-ORCH-<nn>`; the engine follows one and refuses the other's truthful report.
- **DOC-R15-04** — `OBL-PKG-16` (and `OBL-PKG-04`) left OPEN with text this release made false.
- **DOC-R15-05** — an advisor-pilot path and a pilot repo name in shipped public files.

The rest (06–14) are LOW/MEDIUM wording and count issues that can ride the same commit.

## Findings

**DOC-R15-01 — MEDIUM — CONFIRMED — the playbook and two older tables still tell the planner to write bare `lint-ok: <reason>`; v0.7.7 refuses it**

- Stale: `docs/process/P2-PLAN.md:35` (GATE-13 paragraph, a line this release edited): "lints Verify cells for idioms … (`lint-ok: <reason>` accepts one deliberately and visibly)". Also `GATES-SPEC.md:18` lead clause ("`lint-ok: <reason>` is the escape"), `GATES-SPEC.md:23` lead clause ("accepted only deliberately and visibly via `lint-ok: <reason>`"), `INSTALL.md:105` and `INSTALL.md:107` (remedy cells: "accept with `lint-ok: <reason>` in the cell").
- New rule: `docs/process/P2-PLAN.md:14` ("it exempts only what it names … GATE-13's form names the idiom key"), `GATES-SPEC.md:18` and `:23` `**v0.7.7:**` tails, `INSTALL.md:134`.
- Repro: `bash scripts/wow/tests/test-gate-13.sh | grep 'bare lint-ok'` →
  `ok   REJECTED: a bare lint-ok: <reason> names no idiom and accepts none (advisor/F-204)` and `ok   REJECTED: a bare lint-ok does not accept the credential expansion (advisor/F-204)`.
- Why it matters: P2 step text is what the planner and the preflighter delegate load; following line 35 produces exactly the red the release introduced. A repo upgrading from v0.7.4 reads INSTALL's v0.7.5 table remedy and gets a second red.
- Smallest fix: `P2-PLAN.md:35` → "`lint-ok: <idiom key> — <reason>`"; append "(v0.7.7: name what is exempted — row below)" to `INSTALL.md:105`/`:107`; in `GATES-SPEC.md:18`/`:23` change the lead clauses to the named form.

**DOC-R15-02 — MEDIUM — CONFIRMED — the signed-record rule is stated two ways; the form five Close lines prescribe closes G4 without a G4 sign-off and skips the iteration binding**

- Tokenless form prescribed: `docs/process/P1-SPEC.md:35`, `docs/process/P2-PLAN.md:41`, `docs/process/P4-REPORT.md:25` (the G4 Close line itself: "`signed: <date> ev:jira{…}` in the reconciled spec's header … the same file, as a further line"), `CLAUDE-WOW-SECTION.md:27` (non-negotiable 5), `docs/process/FORMATS.md:114`, `GATES-SPEC.md:19` lead.
- Token form prescribed: `docs/process/P4-REPORT.md:8` ("commit `signed: G4 …` … `gate-9 --gate G4 --run <id>` counts them"), `INSTALL.md:152`. `GATES-SPEC.md:19` calls the tokenless form "legacy".
- Engine: `scripts/wow/gates.py` `_iteration_binding` returns `None, None` when no record carries the gate token ("closing on a legacy tokenless record — nothing to count").
- Repro (`t9.sh`, case A — spec with only its G1 record written per P1:35, PLAN signed, nothing added at G4):
  `gates.sh gate-9 --gate G4 --run 261101-fx-r1` →
  `G4 closure record present in docs/spec/SPEC-fx-v1.md (legacy tokenless record — new sign-offs carry the gate: 'signed: G4 <date> ev:jira{...}')` / `GATE-9 PASS` / `rc=0`.
  Nearest valid (case B, a second tokenless line per P4:25): same PASS, same note — indistinguishable from A.
- Why it matters: README says "a G4 line must belong to the iteration it closes" and CHANGELOG lists the iteration binding as a closed false accept. For every spec written from the router and the Close lines that is not true: G4 passes before the PO signs, and a second iteration closes on the first one's record. The acceptance of tokenless records is a recorded decision (engine/F-162); the defect is that the docs still teach the legacy form as the form.
- Smallest fix: write the token in all six places (`signed: G1 …`, `signed: G2 …`, `signed: G4 …`), keep "tokenless = legacy, accepted" in GATES-SPEC only. The router line changes by three characters.

**DOC-R15-03 — MEDIUM — CONFIRMED — who allocates `CV-<run>-ORCH-<nn>` is stated two ways, and GATE-15 refuses the truthful report under one of them**

- "The ORCH itself": `docs/process/FORMATS.md:11` ("of the ORCH itself for a validation question a cascade-blocked unit leaves unanswered (P3 step 7, recorded in RUN-REPORT `## new-gaps`)"), `docs/process/P3-RUN.md:23` ("The ORCH allocates one `CV-<run-id>-ORCH-<nn>` …").
- "A delegate's": `docs/process/FORMATS.md:52` ("a delegate's `VF-ORCH`/`CV-<run>-ORCH`"), `GATES-SPEC.md:25` (segment `ORCH` for `orch/*.md`; delegate families VF/CV/DEF-plan), `scripts/wow/formats.json:21` ("allocated by the classifying delegate in `orch/classify-<n>.md` … `CV-<run>-ORCH-<nn>` likewise").
- Number space also differs: FORMATS:11 "each allocation continues from the highest `ORCH`-segment id the run already holds" vs formats.json:21 "continuing from the highest id in earlier classify files".
- Repro (`t15.sh`): an `orch/assemble-1.md` whose body lists `- CV-261101-fx-r1-ORCH-01: unanswered validation question of cascade-blocked U3 (allocated by the ORCH, P3 step 7)` with `ids: none` →
  `GATE-15: runs/261101-fx-r1/orch/assemble-1.md body defines CV-261101-fx-r1-ORCH-01 and the hand-back `ids:` does not name it …` `rc=1`.
  Controls that behave as documented: `classify-1.md` allocating `VF-ORCH-01` with it in `ids:` passes, with `ids: none` is refused; a reconciler citing `PARK-U1-01`/`VF-U2-01` at bullet heads with `ids: none` passes; an executor citing `VF-U1-01`/`DEV-U2-01` passes.
- Why it matters: this is engine/F-130's class ("a report that only cites cannot truthfully write `ids: none`") re-created in the segment this release added: the assembler, reconciler and walk preparer all handle the ORCH's CV ids and none of them allocates one. Workaround: put the id in a table row, or list it in `ids:` (a misstatement).
- Smallest fix: decide one allocator. If the ORCH allocates CV-ORCH (as P3 step 7 says), drop `cannot_validate` from the delegate role's allocable families for the `ORCH` segment, or state in FORMATS §4 that any delegate file naming it lists it. Align formats.json:21 with FORMATS:11.

**DOC-R15-04 — MEDIUM — CONFIRMED — two OPEN registry rows whose text this release made false**

- `docs/GAPS.md:22` `OBL-PKG-16` is OPEN and reads "an unwitnessed one-word edit currently unblocks feature work" and "REMAINING to discharge: the sweep's effect-transition check with its negative test". The release built exactly that: `CHANGELOG.md:13` ("OBL-PKG-16's remaining item"), `GATES-SPEC.md:22` ("the engine item OBL-PKG-16 names"), `docs/process/FORMATS.md:143` ("the check OBL-PKG-16 named"); negative tests green (`tg12.log` lines 35–39, e.g. `REJECTED: a COMMITTED flip with no witness does not release the block either (prodsim/F-143)`).
- `docs/GAPS.md:10` `OBL-PKG-04` discharge condition: "pilot F-4 finding … obtained in full, classified gate-vs-judgment, and either enforced or added to the not-gates list". The release back-filled frisbii/F-4 and added it to the not-gates list (`GATES-SPEC.md` "Explicitly not gates … the audience labels are a convention … v0.7.7, frisbii/F-4"); `docs/process/P3-RUN.md:17` cites `OBL-PKG-04` as the reason. The row is still OPEN, and `OBL-PKG-41` (`docs/GAPS.md:47`) registers the residual (manifest generator) separately.
- Repro: `grep -n '^| OBL-PKG-16 \|^| OBL-PKG-04 ' docs/GAPS.md` (both unstruck); `gates.sh gate-12 --kind feature` → `31 open row(s) total`.
- Why it matters: the package's own registry is the example consumers copy, and this release's new discharge rule (struck + two citations) is not applied to the two rows it discharged.
- Smallest fix: strike both, add the discharge citation beside the creation citation (e.g. `ev:file{scripts/wow/tests/test-gate-12.sh}` and `ev:file{GATES-SPEC.md}`), per FORMATS §12.

**DOC-R15-05 — MEDIUM — CONFIRMED — text from the undisclosed advisor pilot, and a pilot repo name, in shipped public files**

- `scripts/wow/formats.json:407` (`$path_token_comment`): "a directory token written with its trailing slash (`<pilot path redacted>`, …". `scripts/wow/tests/test-gate-8.sh:1133`, `:1137`, `:1232` build and name `<pilot path redacted>` (and a `rules/` directory). The string is the advisor pilot's own tree path: `grep -c tables-good <scratch>/r15/in/advisor.txt` → `1` ("The PLAN names only `<pilot path redacted>` and `<pilot path redacted>`"); 0 in every other pilot's intake; absent at `80276e6`. formats.json is installed into every consumer.
- `CHANGELOG.md:6`: "`engine/` is the <pilot repo name redacted> pilot's id space" — a pilot repository name that says what the product component is. Absent at `80276e6` (earlier entries name `cloakid-platform` and `cloakid-validation-prodsim` only).
- Checked and clean: no `WP-`, `CLOAKID-`, tracker keys or people in added lines; every run-id-shaped token added is a package fixture id (`260813-x-r1`, `261123-audit-r1`, …); no pilot run id from the five intake files appears in the diff. Pre-existing, not from this release: `260816-wow-gates-r1` (`docs/GAPS.md:19`, old CHANGELOG entry) and `260921-trigger-audit-r1` (old CHANGELOG entry).
- Smallest fix: replace the path with a neutral shape (`data/set-a/cases-good/`) in formats.json and the three test lines; in CHANGELOG:6 write "`engine/` is a pilot's id space, not this package's engine". Whether the repo name may be public is the product owner's call; until then it should not ship.

**DOC-R15-06 — MEDIUM — CONFIRMED (doc vs doc) — the branch model's two absolutes are each contradicted in the same release**

- `docs/process/P3-RUN.md:7`: "After run open EVERY ORCH commit … lands on `int`" and "The merge kinds are … unit→`int`, `int`→unit (amendment, re-dispatch), `main`→`int` at P5 step 0 — and no others." `docs/process/LANES.md:11` points at exactly that list ("the kinds P3's branch model names, and no others").
- Contradicted by: `docs/process/P3-RUN.md:30` (host-refused file: "the ORCH commits those bytes at that path (on the unit's branch for a unit's file …)"); `docs/process/P3-RUN.md:21` (history restore: the ORCH cherry-picks and commits on the unit branch); the `int`→unit merge itself is an ORCH commit on a unit branch (`P3-RUN.md:10`); `docs/process/P5-PUBLISH.md:7` adds `merge_to_main: merge` — a local `--no-ff` of `int` into `main`, a fourth merge kind, new in this release (advisor/F-216), for which LANES:11 therefore states no trailer rule; the same paragraph of P3:7 allows base→`int` once. `docs/process/FORMATS.md:177` already carries the exception ("every commit on `int` and `main` (and the commit of a host-refused contracted file …)").
- Why it matters: CHANGELOG says the branch model is "one rule in P3 that LANES and P5 point at"; an ORCH reading P3:7 literally either refuses P3:30's route or records a `DEV-ORCH` for the P5 local merge every run — the recurrence advisor/F-216 was filed about.
- Smallest fix: P3:7 → "every ORCH-authored commit lands on `int`, except the three this section names on a unit branch (the `int`→unit merge, a restored tip, a host-refused contracted file)"; add `int`→`main` (`merge_to_main: merge`, P5 step 0) to the merge kinds.

**DOC-R15-07 — LOW — CONFIRMED (doc vs doc) — who classifies `DEV-ORCH-<nn>`, and where it is written, has three statements**

- `docs/process/P3-RUN.md:20`: the amendment's delta verifier states the classes in its grade row; "the ORCH copies every such class, and every `DEV-ORCH-<nn>` with the verifier's in-contract verdict" — no delegate, no `classify` file.
- `docs/process/FORMATS.md:83`: "the same verifier classifies `DEV-ORCH-<nn>` at the next gate — a delegate report `runs/<id>/orch/classify-<n>.md`" (a delta verifier writes only `reports/AM-<nn>-verify.md`, FORMATS:93).
- `docs/process/P3-RUN.md:50` and `docs/process/FORMATS.md:174`: a separate "ORCH-bookkeeping classifier" delegate. `docs/process/FORMATS.md:10` still says "the PO classifies it at the NEXT gate".
- Fix: P3:20 names the classifier delegate and its file; FORMATS:83 drops "the same verifier"; FORMATS:10 says "classified at the next gate (§7)".

**DOC-R15-08 — LOW — CONFIRMED — the "41 decided" count and its pointer do not match the table they name, and the table is not in the repository**

- `CHANGELOG.md:6` "41 design rows decided and built"; `CHANGELOG.md:15` "each is one row of the round's `DECISIONS-FOR-VETO` table"; `README.md:28`, `README.md:40` "the round's decisions table".
- `grep -rn 'DECISIONS-FOR-VETO' /home/claude/engine --exclude-dir=.git` finds only that CHANGELOG mention: no such file ships. The round's own table (`<scratch>/r15/d2/DECISIONS-FOR-VETO.md`) opens "56 decisions: 17 … 20 … 19". The CHANGELOG bullet carries about 42 decision clauses citing 55 distinct finding ids.
- Arithmetic that does hold: 20+31+44+5 = 100; triage 20+24+16+46+16 = 122 = 100 + 22; outcome 53+7+41+5+16 = 122; eleven DOC ids in the "eleven DOC rows" bullet; all 100 intake ids are named somewhere in the entry; each of the five deferred items has a row (`OBL-PKG-33`, `-05`, `-37`, `-36`, `-31`).
- Fix: say "41 design findings, 56 decisions" (or whichever is right) and either ship the table under `docs/reviews/` or drop the pointer.

**DOC-R15-09 — LOW — CONFIRMED (doc vs doc) — "a merge on any other grade" makes every carry-forward unit a deviation**

- `docs/process/P3-RUN.md:8`: "After a unit's verifier PASS: merge … A merge on any other grade is a `DEV-ORCH-<nn>`". The grade vocabulary has three words (`P3-RUN.md:46`, `FORMATS.md:54`): `PASS-with-carry-forwards` is "any other grade". CHANGELOG:15 repeats "any grade but PASS".
- Fix: "on a FAIL grade".

**DOC-R15-10 — LOW — CONFIRMED — four INSTALL "You will see" cells quote text the engine does not print in that form**

- `INSTALL.md:147` `GATE-2 --close: … walk item(s) absent from …`, `INSTALL.md:148` `GATE-2 --close: walk row(s) classified resolved-in-run carry no ev: citation`, `INSTALL.md:149` `GATE-2 --close: REQ row(s) never updated in run <id>`: the engine prints `GATE-2: G4 close: N of M walk item(s) absent from …`, ``G4 close: walk row(s) classified `resolved-in-run` carry no ev: citation`` and `GATE-2: REQ row(s) never updated in run …` (`gates.py:4906`, `:4964`, `:1713`; observed prefix in `t2.sh` case 3: `GATE-2: G4 close: 1 of 5 walk item(s) carry no classification in …`).
- `INSTALL.md:141` `has no "## hand-back" section`: the engine prints ``has no `## hand-back` section`` (`gates.py:2784`).
- All other quoted cells resolve to a format string (checked one by one). Fix: quote the stable middle of each message.

**DOC-R15-11 — LOW — CONFIRMED — CHANGELOG's "New reds" names one that INSTALL's table does not carry and that was red before**

- `CHANGELOG.md:18` lists "an unevidenced struck row" among new reds "listed … in INSTALL's what-goes-red table". No INSTALL row quotes it (`grep -n -i 'struck' INSTALL.md` → only the remedy cell of line 156). The suite's own comment says a struck row was refused before v0.7.7 (`test-gate-7.sh:699-700`), so it is not new. Fix: drop it from the list.

**DOC-R15-12 — LOW — CONFIRMED (doc vs doc) — P3 still glosses AT-2 as "one per trigger"**

- `docs/process/P3-RUN.md:53` "AT-2 = remediation cycles as P4 step 5 defines them (one per trigger, …)" vs `docs/process/P4-REPORT.md:15` episode rule ("`N triggers → M cycles`"). Fix: delete the parenthetical's first clause. Everything else about AT-2 points at P4 step 5 and agrees (FORMATS:83, FORMATS:145, INSTALL:163, GATES-SPEC:17).

**DOC-R15-13 — LOW — CONFIRMED — wrong section pointer for the walk row, restated in a rewritten sentence**

- `docs/process/P4-REPORT.md:7` "**Walk row format** (FORMATS §4)", `docs/process/P3-RUN.md:20` and `docs/process/FORMATS.md:83` "(§4)": the walk row and the `## ORCH classification` row are defined at `docs/process/FORMATS.md:10`, which is §1; §4 starts at line 42. Pre-existing pointer, carried into the v0.7.7 sentence that now defines the 5-cell layout.

**DOC-R15-14 — LOW — CONFIRMED — registry and header nits**

- `CHANGELOG.md:16` lists "the blocking forms of advisor/F-207, advisor/F-208 and prodsim/F-123" as engine halves not built; `OBL-PKG-36` (`docs/GAPS.md:42`) carries F-208 and F-123, nothing carries advisor/F-207 (`grep -c F-207 docs/GAPS.md` → 0).
- `docs/GAPS.md:37-48`: the `ev` cells of OBL-PKG-31…42 cite "B1 hand-back 2026-12-04", "B3 and B6a hand-backs" — round-internal builder names with no resolvable target in the repository; the only citation the gate can resolve is a generic `ev:file{scripts/wow/gates.py}`.
- `docs/process/P0-GROUND.md:1` still reads "DRAFT v0.7.5"; every other playbook is stamped v0.7.7.
- `scripts/wow/status.mjs:846` describes `orch_classification: po` as ORCH-bookkeeping only; `GATES-SPEC.md:56` and `P4-REPORT.md:7` now make the same key govern walk rows.

## Budget (task item 6)

- Doc set (the 14 files in scope): 345,843 → 439,127 bytes, **+93,284 (+27.0%)**. Largest growth: CHANGELOG +23,083, GATES-SPEC +14,605, INSTALL +11,497, GAPS +9,452, P3 +8,849, FORMATS +7,576, P4 +6,345.
- Working set a consumer loads (`docs/process/*` + GATES-SPEC + router): 168,250 → 212,216 bytes, **+43,966 (+26.1%)**. `OBL-PKG-25`'s reduction target for the same set is −12 to −18 KB; it is now further away by more than twice that.
- Resident router `CLAUDE-WOW-SECTION.md`: 39 lines before and after; longest line 754 characters before and after (line 30); 5,508 → 5,564 bytes. The section proper is 33 lines, inside its ≤60-line target.
- Rules restated outside their home (both homes named):
  - integration unit on its own branch + `merge-base --is-ancestor`: home `P3-RUN.md:10`; restated `P2-PLAN.md:18`, `INSTALL.md:165`.
  - host tool refusal / refused contracted file: home `P3-RUN.md:26-31`; restated `INSTALL.md:16`, `FORMATS.md:93`, `FORMATS.md:177`, `P2-PLAN.md:15`.
  - walk row cell layout: `P4-REPORT.md:7` and `FORMATS.md:10` both give the full five cells.
  - registry discharge (struck + two citations or Q/A ruling): home `FORMATS.md:143`; restated `P4-REPORT.md:20`, `GATES-SPEC.md:17`.
  - audit run's own AT-2 hit is advisory: home `P4-REPORT.md:21`; restated `FORMATS.md:145`.
  - GATE-14 value exemptions and `pii-ok-line:`: home `GATES-SPEC.md:24`; restated `P3-RUN.md:39`.
  - who writes a dep map: home `FORMATS.md:137`; restated `P2-PLAN.md:12`.
  - RED-before-green / clean control: `P1-SPEC.md:15`, `P2-PLAN.md:21`, `P2-PLAN.md:35`, `P3-RUN.md:37`, `P3-RUN.md:46` — five statements, no single home.
  - `gate-15 --paths` grades an archived named report: `GATES-SPEC.md:25`, `FORMATS.md:52`, `P3-RUN.md:50`.
  - re-dispatch per-path availability: `GATES-SPEC.md:18`, `P2-PLAN.md:14`, `P3-RUN.md:10` — three full statements (they agree).

## Held

- **AT-2 definition:** one home (`P4-REPORT.md:15`); every other mention is a pointer and agrees, bar the P3 gloss (DOC-R15-12).
- **Walk row and class check:** the documented 5-cell row with classes written as P4 lists them ("fix iteration", "accept as gap", "spec wrong") passes `gate-2 --close` (`walk: 5/5`), with the `## ORCH classification` table before or after the walk rows and a `VF-AM01-01` id present in both tables; an empty cell and `TBD` are refused with the messages INSTALL quotes; `**defer** — …` and `Fix-Iteration` are read (`t2.sh`).
- **GATE-9:** a reconciliation section without an AM line is refused; the `AM-<nn>` line in P4's template form clears it; a signature-only commit and a pure archive re-point are not modifications (`t9.sh` cases B–E).
- **Re-dispatch, `dispatched_at_wave`, `@wave-<n>`:** P2, P3, GATES-SPEC and formats.json state one model; suite assertions for accept and refusal pass (`tg8.log` 104–108).
- **Escrow discharge:** FORMATS §12, P4 step 5 and GATES-SPEC agree; OPEN row, struck + two citations, struck + Q/A ruling accepted; struck with one citation, backticked second citation, another run's ruling refused (`tg7.log` 90–100).
- **Delegate roles and file names:** `handback.delegate_roles` (ten words) = FORMATS §9's list = P3's delegate list = FORMATS §14's file names (`review-<n>`, `classify-<n>`, `preflight-<n>`, `triage-<n>`, `reconcile-<n>`, `assemble-<n>`, `walk-<n>`).
- **MANUAL OPEN vs DEFERRED, tool-refusal rule, quick-lane criteria:** one statement each, no stale contrary text found.
- **Docs vs engine names:** every dotted formats key in the new text resolves (`runs_layout.debug_classification` and `handback.count_fields` are named only as owed, in GAPS); `--force-package`, exit 6, `--check`, `gate-12 --kind fix`, `orch_classification`, the twelve `$optional_keys` ("four fewer" before) and the `## Config keys` table all exist as described.
- **GAPS rows OBL-PKG-31…42:** seven cells each, read by `gate-12` (`subject: 42 registry row(s)`) and `parity` (`PARITY PASS`); successors sane (`v0.7.8 round`); OBL-PKG-25…29 re-pointed to v0.7.8 without tripping parity's shipped-version check.
- **CHANGELOG arithmetic** and the per-repo finding ranges (see DOC-R15-08).
