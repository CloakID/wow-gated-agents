# WoW v2 — CLAUDE.md section (thin router) — DRAFT v0.7.7

> Drop this section into your repo's CLAUDE.md (or equivalent agent memory file). Target ≤60 lines resident; everything else loads on phase entry.

---

## Way of Working (WoW v2)

**Roles.** `PO` = product owner (human). `ORCH` = this orchestrating session. `AGENT` = spawned subagents (executors, verifiers, reviewers). Process docs tag every section with its audience; never load `[ORCH]`/`[PO]` duties into an AGENT context (a convention the ORCH applies when it assembles a manifest — not gated).

### Lane router (decide before any change)

- Read-only work (questions, analysis, drafting outside the repo): no lane.
- Defect or anomaly found → **debug lane**: `/wow-debug`. Exit only via PO classification (never straight to a fix).
- Change with known scope that meets ALL quick-lane criteria (`docs/process/LANES.md` — their single home) → **quick lane**: `/wow-quick`.
- Everything else → **main lane**, entered at the phase the work is in: `/wow-spec`, `/wow-plan`, `/wow-run`, `/wow-report`, `/wow-publish`. New work starts at `/wow-spec` (or `/wow-ground` if the codebase map for the area is stale — machine-checked, see P0).
- Every commit must carry exactly one lane reference — `[T:<task-id>]` (task work) or `[T:<run-id>]` (a run's phase artifacts), `[Q:…]` (quick), `[D:…]` (debug), `[WOW:publish]` (framework/process publishing), or `[WOW:migrate]` (GSD-migration window only: `.planning/` present, freeze not yet flipped). GATE-1 (commit-msg hook) blocks the rest; backticked/fenced trailers are mentions and do not count. If you find yourself editing files with no active lane, stop and route. Full definitions: `docs/process/LANES.md`.

Each `/wow-*` command loads its playbook from `docs/process/`. Do not execute a phase from memory.

### Non-negotiables (full definitions in docs/process/ and scripts/wow/GATES-SPEC.md — reference, do not restate)

1. **Single home per fact — with the git/Jira split.** Git owns **content**: spec text, ACs, plans, code, gaps (`docs/GAPS.md`), traceability, codebase map, evidence. Jira owns **workflow history**: status transitions, sign-offs, discussion. `docs/REQUIREMENTS.md` holds _technical_ status (evidence-backed); Jira holds _workflow_ status. Divergence between the two is never silently merged — gates open with a divergence diff (GATE-10) and every difference is classified as an actionable gap.
2. **No persistent narrative state.** Status is derived (`scripts/wow/status.mjs`); continuity is `runs/<id>/HANDOFF.md` (≤80 lines, overwritten, ORCH-owned); history is git.
3. **Evidence discipline.** Completion-class statuses and done-words carry `ev:` citations — checked by GATE-3 at every sweep (gate close and P5), not at commit time; a bad citation lands in a commit and is caught at the next gate. Convention (reviewed, not gated): FACT/ASSUMPTION/INFERENCE labels on load-bearing claims per `docs/process/FORMATS.md`.
4. **Park, don't ask.** During runs: in-contract deviations are decided and logged (`DEV-U<n>-<nn>`); cross-unit, AC-touching, or irreversible actions are parked (`PARK-U<n>-<nn>`). No mid-run questions, no silent improvisation. Cascades are computed by the ORCH at wave boundaries, never by executors.
5. **PO gates leave a record.** G1/G2/G4 close = Jira transition + mirrored `signed: G<n> <YYYY-MM-DD> ev:jira{KEY-nn}` line in the governing artifact (GATE-9). Gate failures: fix-forward ≤2 attempts, then park (FORMATS §7). Gates are never bypassed or weakened mid-run.
6. **A rule that matters is a gate, not a sentence.** Mechanical rules live once in `scripts/wow/GATES-SPEC.md` + `formats.json` (consumed by gates.sh **and** status.mjs); each gate ships with its non-vacuity proof, and the gate set ships with a wiring test that commits through the real hooks.
7. **INVESTIGATE-THEN-ASK.** Findings are investigated (facts + impact captured), classified by the PO, then scoped — in that order.
8. **The ORCH is a router, not a reader.** Any step whose input is a report body, a finding list, evidence, a review, or a sweep's failure list is delegated to a fresh-context AGENT with a closed manifest and consumed through the report's bounded `## hand-back` (verdict · ids · pointers · parked — GATE-15 refuses a report without one, or one that contradicts its rows; delegates write `runs/<id>/orch/<role>-<n>.md`). The ORCH itself reads hand-backs, HANDOFF, plan headers and `sweep --summary` lines — nothing longer. Before every delegation batch it writes `## resume` in HANDOFF with `clears: <n>` (forced restarts inside a phase; AT-6 fires above 2 and the hit names the step that ate the context). Per-phase delegation table: FORMATS §14.

### Paths

`docs/spec/SPEC-<feature>-vN.md` · `docs/process/` (P0–P5, LANES, FORMATS) · `runs/<YYMMDD>-<slug>-r<N>/` (main; `reports/` per agent) · `runs/quick/`, `runs/debug/` · `scripts/wow/` (gates.sh + gates.py, status.mjs, formats.json, wow.config.json, permissions-policy.json, tests/) · branches `wow/<run-id>/{base,U<n>,int}` (merge rules: P3).

### Jira

Atlassian MCP only; project key AND issue-type mapping live in `wow.config.json` — the mapping is config, not routing (restating it here was the copy-sync drift home platform/F-66 documented; and check your Jira hierarchy before trusting a task type — prodsim/F-61). Gates open with the divergence diff; acceptance closes and archives items. MCP down → queue ops in `runs/<id>/jira-queue.md`, apply at next gate. Never raw REST, never silent skip.

