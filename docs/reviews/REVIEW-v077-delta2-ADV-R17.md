# REVIEW v0.7.7-draft — adversarial delta 2 (ADV-R17) — the seven R16b fixes

> **Disposition (R17b, 2026-12-04):** 01 (fixed, by a larger change than the reviewer's smallest fix — the walk no longer keeps one release per row: every step off a blocking value on the path the row took is a release, a return to a blocking value the row left cancels that release and every release after it, and each release still standing owes its own note; the reviewer's sequence is refused at every step until the row is back at `blocks-new-feature-work` — `_unwitnessed_effect_releases`, tests `OBL-T-86`; a first draft of this fix, origin-only with the notes read as a chain, was itself refused by a third delta review, ADV-R18, and replaced — see that file), 02 (fixed in text — INSTALL's row says what BEFORE means and that a re-tier on another branch is graded after the merge; the same cell's last sentence, cut off mid-clause, is completed), 03 (deferred — OBL-PKG-38: the deleted-and-re-added row was already there; the id rename and the untracked engine wording are added), 04 and 05 (deferred — OBL-PKG-34), 06 (deferred — OBL-PKG-34; wording), 07 (deferred — OBL-PKG-33; the reviewer asks for no fix), 08 (deferred — OBL-PKG-36), 09 (done — the nine empty directories are removed from the working tree; none was ever tracked). No decision of this review is the PO's alone except the rule in 01, listed as D22 of `DECISIONS-v077-for-veto.md`.

- **Candidate:** `/home/claude/engine` HEAD `4f6cbc8` (not modified; all work in copies under `<scratch>/r15/rev/adv-r17/`).
- **Input read in full:** `r16b-engine.patch` (978 lines); `INSTALL.md` what-goes-red rows for GATE-9 / GATE-12 / walk; P4-REPORT step 2 (walk tier / overrule text); GATES-SPEC GATE-2 PO-tier text; `formats.json` comments for the seven arms.
- **Method:** empirical. Fixture repos by `git init` + the candidate's `gates.py / gates.sh / formats.json` (the suite's own fixture shape), one product repo with v0.7.6-draft really installed from the `v0.7.6-draft` tag (origin remote, 208 commits, run branches `wow/<run>/{base,int,U1}`, lightweight + annotated tag). Every refusal was tried with the nearest valid input and every accept with the nearest invalid one. Scripts: `adv-r17/g12/t1..t4.sh`, `g9/t.sh`, `g2/t.sh`, `g15/t.sh`; PO-cell and citation readers also called directly (`gates._walk_po_decision`, the GATE-7 normalisation expression) on ~120 cells.
- **Ran:** `bash scripts/wow/tests/run-all.sh` in a copy → `ALL GATE TESTS PASSED`, rc 0, the `-> N passed` lines sum to **1114**, 3m01s. `scripts/wow/gates.sh parity` → `PARITY PASS`.
- **Mutations (arm disabled → its own test):** GATE-12 restore arm (`if False and last is not None …`) → test-gate-12 rc 1, 5 FAIL · GATE-9 `_tokenless_g4` call replaced by `return None, None` → test-gate-9 rc 1, 14 FAIL · GATE-7 `citation_edge_space` neutralised → test-gate-7 rc 1, 1 FAIL (the ADV-R16-09 assertion) · walk tier `re.I` removed → test-gate-2 rc 1, 11 FAIL. All four red.
- **Not run:** a node-less environment (a second `node` sits in `/usr/local/bin`; not removed); "revert the upgrade commit, flip, re-apply" (my fixture broke, not re-run — by reading, `git log -S` keeps the FIRST arrival as the anchor, so the reverted window is graded); the 200-commit depth cap.

## Verdict

**The seven fixes hold for valid work — no false refusal of a prescribed artifact shape was found, and the ADV-R16-01 HIGH is repaired** (flip → refused; restore, committed or not → clean; every `--kind` passes on a clean upgraded repo). **No HIGH.**

One fix is **not as-is**: the GATE-12 restore arm opened a release path the previous cut did not have, and the gate's own printed remedy walks an operator into it (**ADV-R17-01, MEDIUM — recommended before the tag**; three-line change plus one test expectation). Everything else is LOW.

Must-fix: none at HIGH. Should-fix before tag: **ADV-R17-01**. Doc sentence the engine contradicts: **ADV-R17-02** (INSTALL.md:165).

## Findings

**ADV-R17-01 — MEDIUM — CONFIRMED — GATE-12: restoring the LATEST release forgets an EARLIER one; `blocks-new-feature-work → blocks-install → advisory → blocks-install` drops the feature freeze with no witness, and the middle refusal's printed remedy is the laundering step**

- `scripts/wow/gates.py` `_unwitnessed_effect_releases`, the loop at ~2338–2349: `last` holds one release; a second release overwrites it (`last = (base, old_eff, eff)`), and `eff == last[1]` then clears it. The first release (the one that left `blocks-new-feature-work`) is gone.
- Repro (`adv-r17/g12/t3.sh`): registry row `blocks-new-feature-work` committed, engine committed, then three registry commits.

```
after commit 2 (… → blocks-install → advisory):
  row OBL-A-01: effect changed blocks-install → advisory … restore the cell to blocks-install   [rc=1]
-- operator follows the printed remedy (commit 3: blocks-install):
     no open blocks-new-feature-work obligation (1 open row(s) total)
GATE-12 PASS   [rc=0]
```

  Same result for `bnfw → advisory → blocks-install → advisory → blocks-install` (`g12/t2.sh`, LAUNDER2). Before commit 1's follow-ups the gate is correct (`effect changed blocks-new-feature-work → blocks-install … [rc=1]`).
- Why it matters: this is the exact release OBL-PKG-16 / prodsim/F-143 exists to stop (feature work unblocked, no strike, no ruling), and it is new in R16b — the R15b cut never dropped a release, so this sequence stayed red. It does not need intent: an operator refused at step 1 who tries `advisory` next is told to "restore the cell to blocks-install", does so, and is green.
- Smallest fix: keep the ORIGIN of the earliest outstanding release instead of the latest pair — set it only when none is outstanding, clear it only when the row is back at that origin, and at the end ask for the witness `origin → current value`:
  `if origin is None: (set on a release from witnessed_from)` / `elif eff == origin[1]: origin = None`; refuse when `origin` stands. One existing expectation changes wording (test-gate-12 "moving to ANOTHER blocking value": the message becomes `… → blocks-install`). Add the three-commit sequence above as the non-vacuity test.

**ADV-R17-02 — LOW — CONFIRMED — INSTALL.md:165 "a row re-tiered BEFORE the upgrade is not graded … or after it" is false when the upgrade is made on a branch**

- The baseline is the parent of the upgrade COMMIT, not of the merge that brings it to the main line. A row re-tiered on main while the upgrade branch is open is ungraded on main, and graded the moment the branch is merged.
- Repro (`g12/t2.sh`, "upgrade on a branch"): registry on master; branch `up` commits the engine; master flips `blocks-install → advisory`; `git merge up`:
  `GATE-12: docs/GAPS.md row OBL-A-01: effect changed blocks-install → advisory since 36add50~1 without a witness … [rc=1]`
- Why: the installer itself now tells operators to install on a branch (`NOT previewed … Run the forms in the repo itself after installing on a branch`). Rare (needs a blocking row re-tiered in that window), remedy is one line (witness note or restore).
- Smallest fix: one clause in INSTALL.md:165 — "before the upgrade COMMIT's parent; a re-tier made on another branch while the upgrade branch is open is graded after the merge".

**ADV-R17-03 — LOW — CONFIRMED — GATE-12 witness blind spots R16b left as they were (pre-existing, listed because the task asked for them)**

- A flipped row DELETED, a row deleted in one commit and re-added `advisory` in the next, and an id rename are not releases (`if rid not in before or rid not in then: continue`): `g12/t1.sh` "delete then re-add as advisory in two commits" → premise `open blocks-new-feature-work obligation(s): OBL-A-01 [rc=1]`, then `GATE-12 PASS [rc=0]`.
- Engine directory untracked (`scripts/wow/` in `.gitignore`): the anchor is never found, committed flips are never graded, and every verdict says `this rule is installed but not committed yet` — permanently (`g12/t2.sh`, last case, PASS on a committed unwitnessed flip).
- Smallest fix: treat "row present-and-open-blocking in version N, absent or re-born non-blocking later" as a release; for the untracked engine, word the note "is not tracked — committed history is not graded".

**ADV-R17-04 — LOW — CONFIRMED — walk: a tier cell `[PO]`, `(PO)`, `human (PO)`, `developer / PO` is not PO-tier, and a tier header `tier (PO/dev/framework)` is not a tier column — the row closes on `TBD`**

- `formats.json` `walk_class_strip` strips only `` ` * _ ~ `` and whitespace; `walk_po_tier` is anchored at the cell start; the tier header is matched exactly while the decision header is matched by prefix.
- Repro (`g2/t.sh`): `| VF-U1-01 | defer | … | [PO] | TBD |` → `walk: 2/2 … no row is marked PO-tier … GATE-2 PASS [rc=0]`; header `| tier (PO/dev/framework) |` with tier `PO`, overrule `TBD` → same PASS.
- Why: `[PO]` is this framework's own audience-tag notation (CLAUDE-WOW-SECTION "Roles"). The PASS line does say no PO decision is recorded, so it is visible, not silent.
- Smallest fix: add `[(\[` to the tier strip; match the tier header by prefix like the decision header.

**ADV-R17-05 — LOW — CONFIRMED — walk PO cell: placeholders outside the closed list pass and the PASS line attributes them to the PO**

- `defer — PO to confirm`, `defer — PO has not decided`, `defer or fix-iteration`, `accept-as-gap if PO agrees`, `defer - awaiting PO` → `1 PO-tier row(s), each carrying the PO's decision … GATE-2 PASS` (`g2/t.sh`; unit list in the run log). The `formats.json` comment names this residual; `to confirm` / `not decided` / `awaiting` / ` or <class>` are the ones a preparer actually writes.
- Valid-looking cells refused, with a clear remedy and docs that agree: `confirmed by <name>`, `PO: confirmed`, `confirmed, see ev:jira{…}`, `confirmed 2026-12-04T10:00`. Accepted trivia: `confirmed 2026-13-45`, `confirmed ev:nonsense{}`.
- Smallest fix: extend `walk_decision_placeholder` with `to\s+(?:confirm|decide)|awaiting|not\s+decided|\bor\b|\bif\b|unless`.

**ADV-R17-06 — LOW — CONFIRMED — GATE-9: the "same day, same key" v2 refusal states a cause that is false for that operator; malformed token lines are not pointed at**

- v2 minted with its one tokenless close line equal to v1's G1 line (`signed: 2026-11-01 ev:jira{WOW-20}` in both): `… its one record … also stands in docs/spec/SPEC-f-v1.md's header — the predecessor's sign-off carried over by the copy, not this run's close. Add the gate token …`. Likelihood is higher than "new red, rare" suggests: the Jira mapping is spec→epic, so G1 and G4 normally cite the SAME key and only the date separates them — any feature run specified and closed on one day hits it. The remedy is one line and printed (`signed: G4 <date> …` passes: verified), and INSTALL lists the shape.
- `signed: g4 …`, `signed: G4: …`, `signed:G4 …`, `- signed: G4 …`, `signed: G4 — <date>` are silently not records; the refusal says `its record signs G1, not G4 … the G4 sign-off is a further signed: G4 … line` to an operator looking at a line that says G4 (pre-existing reader, unchanged by R16b).
- Smallest fix: wording — "also stands in v<N>'s header (a carried-over copy, or a G4 signed the same day on the same ticket — the token tells them apart)"; and when a header line matches `(?i)signed:\s*g4` but is not a record, name it.

**ADV-R17-07 — LOW — CONFIRMED — GATE-15 single-file self-check of a delegate table depends on a sibling file existing**

- `gate-15 --paths orch/review-1.md` (table row `VF-ORCH-01`, `ids: none`) with `classify-1.md` absent: `body defines VF-ORCH-01 and the hand-back ids: does not name it … [rc=1]`; with it present: `GATE-15 PASS`. The refusal's first remedy (list it) produces the double allocation GATE-7 then refuses at `--run` (`VF-ORCH-01 is DEFINED in 2 report files (…classify-1.md, …classify-2.md) … delegates share the ORCH segment …`), so the pair is coherent — the cost is one wrong turn when delegates run in separate checkouts.
- Double allocation is caught by GATE-7 only, never by GATE-15 (`gate-15 --run` PASS on two reports both listing `VF-ORCH-01`). Stated in the message; fine as a division of labour.
- Smallest fix: none required; optionally lead the GATE-15 message with the sibling clause for `orch/` files.

**ADV-R17-08 — LOW — CONFIRMED (reader called directly) — struck-row citations: the same citation still counts twice in four spellings**

- Counted as 2 distinct: `ev:commit{abc1234} ev:commit{abc1234567890}` (one commit, two abbreviation lengths), `ev:commit{abc1234} ev:commit{ABC1234}`, `ev:cmd{make test @2026-12-01} ev:cmd{make test  @ 2026-12-01}`, `ev:attest{PO: "ok" @…} ev:attest{PO:"ok" @…}`, `ev:file{docs/a.md:10} ev:file{./docs/a.md:10}`.
- Held: braces re-spaced, inner runs of spaces, `ev: commit{…}`, `EV:` → 1; same command with a different date → 2 (valid pair passes).
- Smallest fix: compare with ALL whitespace removed and lower-cased; for `commit`, treat one sha being a prefix of the other as equal.

**ADV-R17-09 — LOW — CONFIRMED — the candidate's working tree holds nine stray empty directories**

- `/home/claude/engine/{On,branch,master,nothing,to,commit\,,working,tree,clean}` (mtime 09:54) — the words of `git status`. Empty, so git does not track them and the tag is clean; a `cp -r` / tar of the directory ships them. Remove before packaging.

## Held

- **GATE-12 (1):** flip (worktree and committed) refused; restore uncommitted and committed → PASS; flip → restore → flip refused again; witness + citation passes (`→` and `->`), witness without citation refused; two rows / one flipped names only that row; struck row owes nothing; born blocking after the rule, never flipped → PASS; advisory at arrival, raised, lowered → refused (as documented); unrelated-column edit → PASS; fresh repo with no commits → PASS with `NOT RUN`; rule commit = root commit → born rows clean, later flip refused, restore clean; `--depth 1` and a boundary-hidden flip → PASS **with** `INCOMPLETE: this is a SHALLOW clone … git fetch --unshallow` (fail-open, stated); depth 3 → refused; a later re-install that edits `formats.json` does not move the anchor; all five `--kind` values pass on a clean upgraded repo.
- **GATE-9 (2):** G1-only in place → refused with the remedy; G1 + `signed: G4` (below or above) → PASS; r1/r2 each with its G4 line → r2 refused until its own line is added; v2 with one tokenless line → PASS with `NOT PROVED`; verbatim copy, two tokenless lines → refused with an actionable message; a committed tokenless close line tokenised by a later commit → `--gate G4 --run` PASS and the sweep form PASS (no AM owed — the suite's own test tokenises before committing; this is the real remedy path); `--gate G4` without `--run`, `--gate G1`, `--gate G2`, unsigned plan, archived run, `gate-9` with no flags: unchanged.
- **Walk PO cell (3):** `confirmed`, `Confirmed`, `confirmed 2026-12-04`, `confirmed by PO`, `confirmed ev:attest{…}`, `**confirmed**`, spaced classes, cited `resolved in run` → accepted; uncited `resolved-in-run` overrule, `TBD`, `pending`, `?`, `—`, empty, `confirm`, `to confirm`, **`confirmed?`, `not confirmed`, `unconfirmed`** → refused; non-PO tier with an empty cell, the three-cell legacy walk, mixed tiers (only the undecided row named), archived run → pass / not re-graded. P4, GATES-SPEC and INSTALL text agree with the engine.
- **Installer preview (4):** on the product repo (branch `int`, detached HEAD, uncommitted edits, linked worktree as target and as bystander, `origin` remote with `origin/HEAD`, annotated tag) the printed verdicts matched both engines run directly (`gate-2 --close`: installed rc 0 in the repo, package engine rc 1 in a full copy → `WILL GO RED … PASS now, FAIL under the package engine`); refs, status, worktree list, remotes and `.git/config` identical before/after, `.git` size unchanged (4184 kB), no temp dir left; 1.8 s on 208 commits. Uncommitted work is not previewed and the block says so.
- **Delegate tables (5):** tabulated id listed by a sibling → reference (PASS, also under `--run` and GATE-7); allocated nowhere → refused; two allocators → GATE-7 refusal naming both files and the rule; unit verifier's own tabulated `VF-U2-01` → still a definition; archived run at `--p5` → PASS.
- **Struck-row evidence (6):** two different citations pass; pasted twice / re-spaced fails; same command, different date passes.
- **Suite (7):** 1114 passed, parity PASS, four of four disabled arms turn their own tests red.
