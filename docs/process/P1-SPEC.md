# P1 — SPEC — DRAFT v0.7.8
Entry: `/wow-spec <feature>` · Output: `docs/spec/SPEC-<feature>-v1.md` (durable) · Gate: **G1 (PO sign-off)** → Jira epic.
Load: prior spec version (if any), `docs/REQUIREMENTS.md`, `docs/GAPS.md`, `docs/codebase/<area>.md`, open ADRs — **and, for `kind: fix` only, the debug records that routed this iteration and the prior run's `walk-G4.md`**. Nothing else. A fix iteration whose spec is unchanged goes straight to `/wow-plan` on `r<N+1>` (P4 step 2); it gets its own P1 only when the walk classified an item **spec wrong**, or the debug classification changed a contract — then the fix spec is `kind: fix` and reconciles in place.

**Declare the requirement set**: the spec header carries `requirements: <id, id, …>` — the declaration IS GATE-2's obligation set, so a range or prose reference elsewhere neither exempts nor adopts a row. A spec that governs no requirement declares the EMPTY set as `requirements: none — <why>`; any other id-less value is refused. **If this spec reads objects the run did not create**: ask at G1 — *whose data are they, and may the capture be committed?* Record the answer; GATE-14 enforces the default (no) at commit time.

**Committing P1 artifacts:** create `runs/<run-id>/` at P1 entry — **and validate the id first**: `scripts/wow/gates.sh check-id <run-id>`. Then commit the spec, HANDOFF and divergence record under the bare lane form `[T:<run-id>]` before G1: the PO signs a committed artifact. P1 and P2 artifacts are committed on the ref the run base will be cut from (`run_base`; P3 branch model) — never on another run's `wow/<id>/*` branch.

## [ORCH] — step 0: the obligation gate
Classify the spec's kind — `feature | audit | fix | probe | remediation` (`gap_row.spec_kinds`) — a judgment call (GATES-SPEC not-gates list), **record it as the spec header field `kind: <kind>`** (P4 step 3 keys the reconciliation home on it — `feature` reconciles into a new version, the rest in place), then run `scripts/wow/gates.sh gate-12 --kind <kind> [--ref OBL-…]` before eliciting anything. A refusal ends the session here: the registry says what must happen first. Record the invocation and result as `ev:cmd` in the spec header.

## [ORCH] — run the discussion
1. Elicit and draft iteratively with the PO: objectives · scope boundaries (in/out) · architecture approach + alternatives considered · dependencies (internal, external, new) · tooling.
2. **Acceptance criteria table:** executable wherever possible — columns: `AC-<n>` · check (`ev:cmd` template, test suite, script, measurement) · **harness-touching?** (`yes` when the verify uses mocks/fixtures/harness/simulated deps, or the check is a script written for this spec; an existing test suite is not such a script) · premise answer. A prose AC must name a manual-check owner.
3. **Premise check (blocking for flagged ACs):** for every harness-touching AC, answer THREE questions in the table: *"can this AC pass for the wrong reason (mock, harness artifact, wrong component)?"*; *"what is the WEAKEST implementation that would still pass this check?"* — the non-vacuity proof attacks THAT implementation, not only the vacuity mode the author had in mind; and *"does the check PASS on a correct subject?"* — name one clean control beside the plants and run it wherever the subject exists. A self-built checker gets one plant per form its subject can take — list item, table row, heading. Where a mutation for one AC can collide with a neighbouring AC's check, choose it so it isolates the AC under test. **"Flagged" means the harness-touching cell reads `yes`** — the one definition P1 and P3's verifier step share (an AC with `no` and a volunteered premise answer is not flagged). Non-flagged ACs: optional one-liner — do not ritualize. **The attack is delegated** (FORMATS §14): a premise-attacker AGENT gets the AC table (its harness-touching `yes` rows are the targets) and hands back, per flagged AC, the weakest passing implementation and the proof that attacks it; the ORCH writes the table from the hand-back.
4. Maintain inline: assumption table (`A-<nn>` rows per FORMATS §2) and open-questions list. The spec is not signable while a load-bearing assumption is unvalidated **and** unowned, or an open question blocks an AC.
5. Requirement changes land in `docs/REQUIREMENTS.md` (single home) as `REQ-<nnn>` rows; the spec references IDs.
6. **The repo's own binding reviews**: before G1, run every review the repo-local addendum of CLAUDE.md declares binding at this gate and record each in the spec header as `reviewed: <name> <date> ev:file{<the review>}`. The package ships no rule text.

## [ORCH] — when the spec cannot be written yet

If step 4 blocks signability, classify each blocking open question — this is **judgment, not a gate** (GATES-SPEC not-gates list): a **decision** (the PO can settle it in discussion) re-enters step 1; a **fact** (a property of a system outside this repo — a vendor API, an environment) takes the probe route:

1. Write `docs/spec/SPEC-<feature>-probe-v1.md`. Its deliverable is an **evidence-backed answer set, not product**. Its ACs govern answer quality: every question answered or explicitly recorded unanswered with its reason · every claim `ev:`-cited · the probed environment left in a known state. It is an ordinary spec — own G1, small plan (usually one unit), normal run.
2. Hold the original as a **blocked draft**: header carries `status: blocked-draft`, the blocking question IDs, and a note that its ACs are provisional and unsigned. GATE-9 prevents a blocked draft from being treated as signed.
3. **Durable facts land in their single home, not only in the answer set:** external-surface findings update `docs/deps/<name>.md` (FORMATS §11, refreshed probe hash included); environment facts update the codebase map. The answer set is a run artifact that *cites* those homes.
4. On probe close, rewrite the held draft against the findings and take it to its own G1. Facts contradicting the draft are **corrections, not deviations** — the draft was never signed, so no DEV record is owed.

**No mechanical check separates a thorough probe from an empty one**: report the **unanswered count to the PO at the probe's G4 as a number** — PO acceptance of that number is the real gate.

**Guardrail:** never open a probe for a question the PO can simply answer.

## [PO] — G1 sign-off checklist
Objectives match intent · scope boundaries right · every AC has a check (+ premise answer where flagged) · assumption owners acceptable · dependencies acceptable.
Close: Jira epic created + transitioned, mirrored as `signed: G1 <YYYY-MM-DD> ev:jira{KEY-nn}` in the spec header (the one form: FORMATS §10) — verified by `scripts/wow/gates.sh gate-9 --gate G1 --spec docs/spec/<SPEC>.md`.

## [ORCH] — on sign-off
Open the run dir `runs/<YYMMDD>-<slug>-r1/`. GATE-10 divergence diff if a prior epic exists (`runs/<run-id>/divergence-G1.md`, checked with `scripts/wow/gates.sh gate-10 --run <run-id> --gate G1`); create the epic (spec summary + link), record `ev:jira{…}` in the spec header and HANDOFF. Sweep at the gate: `scripts/wow/gates.sh sweep --run <run-id>`.
