# REVIEW v0.7.7-draft — adversarial DELTA review of the R15b remediation (ADV-R16)

> **Disposition (R16b, 2026-12-04):** 01 (fixed — reproduced with the reviewer's sequence, rc=1 on the base and rc=0 after; a release is outstanding only while the row is away from the value it left, any later version carrying that value again cancels it, and the refusal names the value to restore — `_unwitnessed_effect_releases`; still releases: a second flip after a restore, a row born advisory then tightened then released, a move to another blocking value), 02 (fixed, by a larger change than the reviewer's smallest fix — shapes (a), (b)×3 and (c) each reproduced as PASS on the base and refused after; the tokenless count is gone: `gate-9 --gate G4 --run` on a header with no G4 token is refused with the remedy `signed: G4 …`, except one legacy shape — the v<N+1> the run added, exactly one `signed:` record, not also in v<N>'s header, absent before the PLAN was signed — whose PASS prints NOT PROVED, `_tokenless_g4`; NEW RED: a tokenless close line on a spec reconciled in place; decided, PO veto open — DECISIONS D17, D18), 03 (fixed — the decision cell is read in two exact shapes, a whole-word class with no placeholder after it or `confirmed` with only a date / `by PO` / `ev:` tail, and the tier cell case-insensitively with `P.O.` and `product owner`, `_walk_po_decision` / `runs_layout.walk_*`; left and stated: the placeholder list is a closed vocabulary; decided, PO veto open — D20, D21), 04 (fixed — the scratch copy carries the target's local branches, tags and remote-tracking refs under their own names, and when it cannot reproduce them the preview names the first that differ and prints no verdict, `install.sh`), 05 (fixed — the walk's baseline is the registry as committed just before the rule arrived, the parent of the rule's commit, HEAD while it is uncommitted, so the same edits are graded on both sides of the upgrade commit; the preview no longer prints `WILL GO RED gate-12` for a pre-rule flip; one narrow new red, a flip in the upgrade commit itself; decided, PO veto open — D15), 06 (fixed, with a decided point — a tabulated own-segment id is a reference when another report beside it names it on its `ids:` line, `_sibling_allocates`, and GATE-7 refuses one `VF-ORCH-<nn>` allocated by two delegate reports; a tabulated id nobody else lists is still a definition, and an id restated at a list head is still asked for; PO veto open — D19), 07 (deferred, LOW — not one line: needs a FORMATS §5 field vocabulary key and the heading opener; folded into OBL-PKG-36), 08 (deferred, LOW — three unrelated edges, (b) unreachable through GATE-1, (c) pre-existing; folded into OBL-PKG-34), 09 (fixed — citations are compared with whitespace normalised, `_closed_evidenced` / `evidence.citation_edge_space`). Seven fixed, two deferred. Proof: each fix has its own tests (suite 1041→1114) and mutations (M437–M455), and the repro commands of this report were re-run against the fixes; the R16b fixes were not put under a further fresh-context review. The file:line references below are to the engine at `1a8ad86`, before R16b.

- **Subject:** `/home/claude/engine` @ `1a8ad86` (remediation round `60f3117..HEAD`; engine/tests/installer diff `r15b-engine.patch`, 1,903 lines — engine + installer hunks read in full, test hunks sampled through the assertions they add).
- **Method:** empirical. Every claim below was reproduced with `gates.sh` / `install.sh` on throw-away fixture repos; the engine repo was never modified. For each refusal the nearest valid input was tried, for each accept the nearest invalid one. Artifact shapes were taken from `docs/process/*.md` (P4 step 2 walk row, FORMATS §5 CV block, §10 signed line, §12 registry row).
- **Fixtures** (all under `<scratch>/r15/rev/adv-r16/`): minimal gate fixtures (`a`…`k`, `w`, `wa`, `g1`…`g7c`, `it`, `fv`, `dr*`, `w1`…`w7`, `g7`, `g8`, `g15`), built by `lib.sh` (`git init` + the three engine files, identity `-c user.name=t -c user.email=t@t`); a consumer repo `prod repo/` (space in the path) installed from a v0.7.6 clone (`pkg/` @ `80276e6`), run `261120-pay-r1` in flight, then previewed and upgraded for real; `suite/` (full copy for the package suite); `m1`…`m4` (mutation copies).
- **Ran:** package suite in a copy — `ALL GATE TESTS PASSED`, sum of `-> N passed` = **1041**, `gates.sh parity` = `PARITY PASS` (2m26s). Mutation checks: four fix arms disabled, each turned its own test red (table in *Held*). ~150 gate invocations across items 1–8.
- **Not done:** macOS; remote/PR merge paths; `gate-10`/`gate-6`; the 200-commit depth cap of the witness walk; test hunks of the patch were not read line by line.

## Verdict

**Not as-is.** One must-fix: **ADV-R16-01** (HIGH — a regression introduced by the ADV-R15b-04 fix: GATE-12 stays red forever after a committed flip is restored, and the restore is the remedy its own refusal prints). Two more are fail-opens inside the defect class of the fix that carries them and are each a few lines — fix before tagging: **ADV-R16-02** (GATE-9 closes G4 on the G1 line in two shapes) and **ADV-R16-03** (walk PO decision passes on `confirmation pending` / `deferred to the PO — not yet decided`). ADV-R16-04/-05 make two statements of the installer preview false on the developer-persona scenario; they over-warn rather than under-warn and can ship documented, but -05 compounds -01. With -01/-02/-03 fixed and re-tested, sound to tag after the PO's macOS run.

Counts: 9 findings — 1 HIGH, 5 MEDIUM, 3 LOW; all CONFIRMED. History's "one fix in five fails inside its own class" held: of the ~14 R15b fix arms attacked, three (GATE-12 witness walk, GATE-9 tokenless binding, walk PO-tier) fail inside their own class.

## Findings

**ADV-R16-01 — HIGH — CONFIRMED — GATE-12: once an unwitnessed effect flip is committed, restoring the cell is refused forever (every kind), and "restore the cell" is the remedy the refusal prints; the pre-R15b engine passed**

`scripts/wow/gates.py:2319` (`_unwitnessed_effect_releases`: `last = (base, old_eff, eff)` is set on a release and never cleared when a later version tightens the row back).

```
gp $d "$B"            # | OBL-T-83 | … | blocks-new-feature-work | …   commit "reg"
gp $d "$A" flip       # effect → advisory, no witness                 commit "flip"
gp $d "$B" restore    # effect → blocks-new-feature-work again        commit "restore"
$ gates.sh gate-12 --kind fix --ref OBL-T-83
GATE-12: docs/GAPS.md row OBL-T-83: effect changed blocks-new-feature-work → advisory since 96af7f3 without a witness — … otherwise restore the cell (prodsim/F-143, OBL-PKG-16, ADV-R15b-04)
rc=1
# same tree, engine @60f3117 (before R15b):
     subject: 1 registry row(s)
GATE-12 PASS
rc=0
```
Same result with the restore uncommitted (fixture `w3b`) and for `--kind feature`. The row is blocking again, as the registry says it should be, and the gate refuses every kind — including the `fix --ref` run that would discharge the blocker. The only green paths are a false witness note (`effect: blocks-new-feature-work→advisory <date> ev:…` on a row that is blocking), striking the row, or rewriting history. Blocks valid consumer work with the gate's own remedy.
Smallest fix: in the version walk, clear `last` when a later step moves the row INTO a `witnessed_from` value from outside it (a tightening cancels the earlier release); equivalently skip the refusal when the row's current effect equals `last`'s `old_eff`. Add the case to `test-gate-12.sh` (flip committed → restore committed → accept).

**ADV-R16-02 — MEDIUM — CONFIRMED — GATE-9 `--gate G4 --run` (DOC-R15-02 fix) still closes G4 on a tokenless G1 line in two shapes, and prints a false note**

`scripts/wow/gates.py:4860-4861` (`n_now = len(recs)` counts records naming OTHER gates) and `:4886` (the "landed in ONE commit" skip arm runs before the tokenless refusal at `:4889`).

(a) spec's G1 line and the PLAN's G2 line committed together (one PO session mirrored in one commit), nothing signed at G4 — fixture `g4`:
```
$ gates.sh gate-9 --gate G4 --run 260813-x-r1
     G4 iteration binding not checked: the G4 record and the PLAN signature landed in ONE commit (778a5f9, a squash) — the order of the two signatures cannot be read (prodsim/F-119)
     G4 closure record present in docs/spec/SPEC-x-v1.md (legacy tokenless record — …)
GATE-9 PASS
```
There is no G4 record; 1 record then, 1 now is decidable and is exactly the refused case of INSTALL.md:157.
(b) header `signed: 2026-08-10 ev:jira{WOW-1}`; after the plan is signed a line `signed: G1 2026-08-10 ev:jira{WOW-1}` (or `signed: G2 …`, or a duplicate of the G1 line) is added — fixtures `g7`, `g7b`, `g7c`:
```
     G4 record is this iteration's: 1 signed: record(s) … when run 260813-x-r1's PLAN was signed (387fc6d), 2 now (prodsim/F-119; no record names G4, so every signed: record was counted — DOC-R15-02)
GATE-9 PASS
```
A record that names G1 or G2 "attests the gate it names" (F-15) and cannot be this run's G4 close.
(c) minor, same arm: a PLAN with no `signed:` line → "binding not checked" → PASS on the G1 line (fixture `g5`).
Why it matters: the fix's stated defect ("G4 close before the PO signed — the spec's G1 line was the closing record") is reproduced; CHANGELOG/INSTALL say it is closed.
Smallest fix: in tokenless mode count only records with no token (`r.group(1) is None`) on both sides, and take the `n_then > _count(g2~1)` skip arm only when not tokenless (equal counts → refuse).

**ADV-R16-03 — MEDIUM — CONFIRMED — the walk's PO-tier rule (DEV-R15-02 fix) is a prefix test on both cells: a placeholder closes a PO row, and a tier cell not spelled exactly `PO` is not PO-tier**

`scripts/wow/gates.py:5364` (`_walk_class(dec) or d.startswith(confirm)`), `:5244` + `scripts/wow/formats.json:673` (`"walk_po_tier": "^PO\\b"`, case-sensitive), `formats.json:675`.

Header `| item | classification | disposition + basis | tier | overrule |`, one FAILED item, `gate-2 --close`:
```
| …T02 | defer | x | PO | confirmation pending |                    → GATE-2 PASS  "1 PO-tier row(s), each carrying the PO's decision"
| …T02 | defer | x | PO | confirm with PO — pending |               → GATE-2 PASS
| …T02 | fix iteration | x | PO | deferred to the PO — not yet decided | → GATE-2 PASS
| …T02 | fix iteration | x | PO | defer? TBD |                       → GATE-2 PASS
| …T02 | defer | x | po | TBD |                                      → GATE-2 PASS  "no row is marked PO-tier"
| …T02 | defer | x | P.O. | TBD |  /  | product owner | TBD |        → GATE-2 PASS  "no row is marked PO-tier"
```
Controls that hold: `TBD`, empty, `—`, `ok`, `unconfirmed` refused; `confirmed`, `Confirmed`, `**confirmed**`, `confirmed by PO 2026-12-04`, an overruling class accepted; overrule to `resolved-in-run` refused uncited, accepted cited; `**PO**` and `PO (reason)` read as PO; header `Tier` / `Overrule / confirm` / `PO decision` resolved; tier column with no decision column refused; legacy three-cell walk and archived walk not re-graded (INSTALL.md:150 says so, truthfully).
Why it matters: "a placeholder such as `TBD` is not a decision" is the rule; the commonest placeholders that are not literally `TBD` pass, and the PASS line then attributes a decision to the PO.
Smallest fix: require the confirm word / class to be a whole token followed by end-of-cell or punctuation other than `?` (the `status_vocab.unresolved_status_tail` shape already in formats.json), and make `walk_po_tier` case-insensitive (`(?i)^P\.?O\.?\b|^product owner`).

**ADV-R16-04 — MEDIUM — CONFIRMED — `install.sh --check`: "PASS now" is false for `gate-2 --close` (and `gate-2 under sweep --p5`) — the scratch clone has no `wow/<run>/base` branch, so both engines are run in a ref environment the product repo does not have**

`install.sh:714` (`git clone -q --shared "$TARGET"` — only the checked-out branch becomes a local branch).

Consumer repo on v0.7.6, run in flight, requirement row registered at P1 and not yet updated:
```
REAL repo, installed v0.7.6:   gate-2 --close rc=1      sweep --p5 → FAIL gate-2
SCRATCH clone (as install.sh builds it), v0.7.6:  * wow/261120-pay-r1/int   gate-2 --close rc=0
$ bash /home/claude/engine/install.sh --check "<prod repo>"
    WILL GO RED  gate-2 under `sweep --p5`: PASS now, FAIL under the package engine — 3 line(s): …
    WILL GO RED  gate-2 --close --run 261120-pay-r1: PASS now, FAIL under the package engine — 3 line(s): …
```
The gate is red now for the same reason it is red afterwards; the preview reports a verdict change that does not exist, and "PASS now" is untrue of the repo the operator is standing in. The same missing ref silently changes what the new engine counts (`base...HEAD` contributes nothing in the clone), so the reverse error is possible for a row updated by a commit without the run trailer.
Smallest fix: after the clone, `git -C "$PREVIEW/t" fetch -q origin '+refs/heads/wow/*:refs/heads/wow/*'` (skipping the checked-out branch), or state "run branches other than HEAD are not in the clone" under NOT previewed.

**ADV-R16-05 — MEDIUM — CONFIRMED — GATE-12 witness walk re-grades PRE-RULE registry history while the upgrade is uncommitted; the preview's "WILL GO RED gate-12" is false once the upgrade is committed**

`scripts/wow/gates.py:2276` (the rule's anchor is the oldest COMMIT in which formats.json gained the marker; in the preview clone and between `install.sh` and the upgrade commit there is none, so `rng = []`).

Consumer registry with a blocking row re-tiered to `advisory` months ago (the practice prodsim/F-143 found):
```
$ install.sh --check …
    WILL GO RED  gate-12 --kind feature: PASS now, FAIL under the package engine — 2 line(s):
       docs/GAPS.md row OBL-PAY-01: effect changed blocks-new-feature-work → advisory since 902ea11 without a witness …
       effect-witness check read the registry's whole visible history: the commit that installed this rule was not found …
    … decide BEFORE installing: fix forward, …
$ install.sh <repo>;  gates.sh gate-12 --kind feature          # upgrade not yet committed
GATE-12: docs/GAPS.md row OBL-PAY-01: effect changed … without a witness …           (red)
$ git commit -m "chore: upgrade WoW v2 to 0.7.7-draft [WOW:publish]";  gates.sh gate-12 --kind feature
     no open blocks-new-feature-work obligation (1 open row(s) total)
GATE-12 PASS
```
`formats.json` says "history older than the rule is not re-graded by an upgrade"; it is, until the commit. An operator who obeys the preview edits a row the installed engine will never grade — and if the edit is "restore the cell", ADV-R16-01 then holds the registry red after the commit too.
Smallest fix: when the marker is in the working-tree formats.json but in no commit, anchor at HEAD (compare worktree vs HEAD only); in the preview, commit the copied engine inside the scratch clone before running the new-engine forms.

**ADV-R16-06 — MEDIUM — CONFIRMED — GATE-15 (ADV-R15a-03 fix): a `classify-<n>` / `review-<n>` report that TABULATES another delegate's `VF-ORCH-<nn>` is refused with `ids: none`; the route the refusal leaves open is a double allocation, which passes**

`scripts/wow/gates.py:2825` (own-segment row head = definition unless the role is in `row_head_is_reference_own_segment`; `classify` and `review` are not, and every delegate shares the one `ORCH` segment).

`orch/classify-1.md` allocates `VF-ORCH-01` (`ids: VF-ORCH-01`) — PASS. Then:
```
orch/review-1.md, ids: none, body table  | VF-ORCH-01 | orch/classify-1.md | agree |
GATE-15: runs/…/orch/review-1.md body defines VF-ORCH-01 and the hand-back `ids:` does not name it — … an id of another unit, run or role at a line head is read as a citation and is not asked for (engine/F-130)      rc=1
orch/classify-2.md, ids: VF-ORCH-02, table carries classify-1's VF-ORCH-01 as "carried"   → same refusal
orch/classify-2.md, ids: VF-ORCH-01, VF-ORCH-02                                           → GATE-15 PASS
```
The sentence form passes (`…: VF-ORCH-01 (orch/classify-1.md) — agree.`). FORMATS §7 has later classify files "continuing from the highest id in earlier classify files", so re-tabulating earlier rounds is the expected shape; the refusal text says another role's id is not asked for, which is false here, and the passing variant records two allocators for one id with no gate objecting.
Smallest fix: treat an own-segment row-head id as a reference when another graded report of the run already lists it in `ids:`; and refuse one `VF-ORCH-<nn>` listed in two reports' `ids:`.

**ADV-R16-07 — LOW — CONFIRMED — GATE-7 foreign-record rule (ADV-R15a-01 fix): a bulleted quotation with an indented `word:` line is refused as a record, and a mistyped-run record under a heading escapes**

`scripts/wow/formats.json:1042` (`cv_foreign_record`), `gates.py:1109`. Run `261120-pay-r10`, verifier report quoting the previous iteration:
```
- CV-261120-pay-r1-U1-01 — prod not reachable (r1 record, row open in docs/GAPS.md)
  - status: unchanged, re-checked here
GATE-7: …/U1-verify.md records CV-261120-pay-r1-U1-01 as a FORMATS §5 block under another run's id …   rc=1
### CV-261120-pay-r1-U1-01
  successor: r2                                   → GATE-7 PASS   (the mistyped-id record the fix targets, heading form)
```
Pass as intended: table row, sentence, fenced paste, blockquote, indented code; `-r1` is not read inside `-r10`. The false refusal names its remedy, but the report is the verifier's, not the ORCH's to edit. Smallest fix: require the field word of the second line to be a FORMATS §5 field name (`successor|discharge|limit|…`) and accept the heading opener.

**ADV-R16-08 — LOW — CONFIRMED — GATE-2 `--close` attribution edges**

`gates.py:1643`, `formats.json:150`. (a) A row updated only in a merge commit's conflict resolution, HEAD on base, merge message `[T:<run>]`: `git show` prints combined-diff `++| REQ-001 …`, the row regex does not match, "never updated" (fixture `j`). (b) `[T:<run>.junk]` counts as the run's trailer (`(\]|\.)` — fixture `c4`). (c) A whitespace-only re-alignment of the row counts as an update (fixture `h`; pre-existing under `base...HEAD`). All three have obvious workarounds or are unreachable through GATE-1.

**ADV-R16-09 — LOW — CONFIRMED — GATE-7 struck-row evidence (ADV-R15a-04 fix): one citation counts twice when re-spaced**

`gates.py:3309`. `| ~~CV-…-U1-01~~ | … | ev:commit{abc1234} ev:commit{ abc1234 } |` → `GATE-7 PASS` (rc=0); the pasted-twice case the fix refuses, with two spaces added. Smallest fix: normalise whitespace inside the braces before the `set`.

## Held

- **Item 1, GATE-2 `--close` attribution (ADV-R15b-01 fix).** Added at P1 / never updated → refused with the "what counts" text; added at P1 and updated at P4 → pass on `int`, on `main` after `--no-ff` merge with the base ref deleted, after ff + archive (with and without the run refs), after a squash merge whose message carries the trailer (title or body), after a rebase onto a moved `main`, after `--amend`. HEAD on base with an unmerged `int` → refused (correct). Other run's commit (`-r10`, `[T:260901-y-r1]` with the run id in prose), backticked trailer, fenced trailer, `[T:<run>-foo]`, bare `T:<run>.` → not attributed. `[T:<run>.T03]` → attributed. A row mentioning a second REQ id does not discharge that id. Unsigned plan → anchor is the plan's creation commit. Both close refusals print together and neither alone produces a pass.
- **Item 3, GATE-9.** Only-G1 header refused; G1 + `signed: G4` accepted; G1 + further tokenless line accepted with the "every signed: record was counted" note; r1/r2 iterations bind correctly (r2 refused until its own line, r1 unaffected); archived run not re-graded and says so; feature v2 with a single tokenless line still passes; `--gate G1` / `--gate G2` unchanged. Fenced (backtick and tilde) and HTML-comment examples of a G4 line are not records. Text appended on a `signed:` line, `status: SIGNED and AC-9 …`, and a body line `signed: … ev:jira{…}AC-2 is now optional` are content and owe an AM line; `status: SIGNED at G1 and G4 (2026-09-05)` plus a G4 line is non-content.
- **Item 4, GATE-12.** Flip + witness in one commit, witness added later across an unrelated registry commit, new row born `advisory`, struck row: all pass; unwitnessed flip followed by unrelated commits stays refused. Shallow clone (`--depth 1`, `--depth 2`): PASS with `effect-witness check INCOMPLETE: this is a SHALLOW clone — N registry commit(s) visible …` — fails open, stated, as designed. Deleting the row and re-adding it `advisory` passes (out of the rule's scope before and after R15b).
- **Item 5, GATE-7.** Escrow coverage of executor / `orch/` / `U<n>-<word>.md` reports and whole-token `.T02` vs `.T02b`, `-r1` vs `-r10`: covered by the suite, spot-checked. Struck row with `discharged: <date> ev:…` in the ev cell passes; discharge citation in the discharge cell or backticked is refused, and INSTALL.md:161 lists that row.
- **Item 6, GATE-8.** No false refusal found: `src/reports/U2.md`, `src/reports/`, `src/runs/<run>/reports/U2.md`, `docs/deps/libfoo.md`, own evidence dir with and without `/`, `…/evidence/U1/**`, `a..b.py`, `src/.hidden/x.py`, `.github/…`, `docs/**` pass. `./src/a.py` is refused with a working remedy and INSTALL.md:139 lists it. `*.md` / `**/*.md` are refused by the pre-existing ORCH-path arm.
- **Item 7, installer preview.** Product repo byte-identical after `--check` (`git status --porcelain` empty, file hashes, hook hashes and refs identical, no worktree added, no temp dir left); works with a space in the repo path, under `bash --posix`, and with no `node` on PATH (same five lines); no `declare -A`, `mapfile`, `${var,,}` or heredoc inside `$( )` in the added code; 2.1 s wall. It states what it did not preview. The `gate-9 --gate G4` line was true. The two untrue statements are ADV-R16-04/-05.
- **Item 8, the whole thing.** Real upgrade, commits through the hooks, P4 row update, legacy three-cell walk, G4 line, merge, archive: `sweep --run` 7/7, `gate-2 --close` PASS (with the "no PO decision is recorded" note), `gate-9 --gate G4 --run` refused before and PASS after the G4 line, both PASS on the archived run, `sweep` 7/7. `sweep --p5 --run` was 7/8 with GATE-7 red only on what my fixture omitted (`## audit triggers` rows, surviving `wow/<run>/*` refs — pre-existing rules ADV-R13-06, platform/F-63), not on an R15b arm.
- **Item 9, mutation checks** (fix arm disabled → its test):

| arm disabled (gates.py) | test | result |
|---|---|---|
| `_run_commits`: the `anchor..HEAD` window (ADV-R15b-01) | `test-gate-2.sh` | 5 FAILED — "shape 1: the row was only ADDED at P1 …" not rejected |
| witness citation must FOLLOW the note (`claim[note.end():]` → `claim`, ADV-R15b-04) | `test-gate-12.sh` | 3 FAILED — "PRE-EXISTING citation is not a witness" not rejected |
| GATE-9 binding for tokenless closes (`m.group(1) and` restored, DOC-R15-02) | `test-gate-9.sh` | 2 FAILED — "the G1 line does not close G4" not rejected |
| walk PO-tier refusal (`if False and undecided`, DEV-R15-02) | `test-gate-2.sh` | 3 FAILED — "overrule cell reads TBD" not rejected |
