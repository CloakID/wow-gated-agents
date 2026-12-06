# LANES — quick & debug playbooks + precedence — DRAFT v0.7.8

## Lane refs (GATE-1) **[ORCH]**

Every commit carries exactly one lane ref; GATE-1 (commit-msg hook) blocks the rest. Every gate rejection is logged to `<git-common-dir>/wow/gate-log` (one file for all worktrees; each line names its worktree and branch). Trailers in backticks or fenced/indented blocks are mentions and do not count. This list and `formats.json commit_trailers` are two declarations of the same set; the parity sweep compares them both ways:

- `[T:<run-id>.T<nn>]` — main lane; must resolve to a task **row** in that run's `PLAN.md`.
- `[T:<run-id>]` — bare form: a run's **phase-level artifacts and ORCH-owned run bookkeeping at ANY phase** (P1 spec + HANDOFF, mid-P3 HANDOFF updates and `runs/<id>/orch/*` records, P4 reconciled spec / divergence / RUN-REPORT); resolves to the run directory, which may exist before its plan. Task work uses the fully-qualified form; never borrow a task id or a publish trailer for phase work.
- `[Q:runs/quick/<dir>]` — quick lane; the dir must exist.
- `[D:<slug>]` — debug lane; `runs/debug/<slug>.md` must exist (investigation is read-only, so a `[D:]` commit carries the debug record itself, never a fix).
- **Merge commits** — the kinds P3's branch model names, and no others — commit under the bare `[T:<run-id>]`; a merge carries no authored diff, so GATE-1's phase-artifact scope rule does not apply to it (the gate detects `MERGE_HEAD`).
- `[WOW:publish]` — package/process publishing commits (P5 and framework maintenance); resolves to nothing by design.
- `[WOW:migrate]` — migration-window commits only (lifting durables out of `.planning/`): legal **only** while `.planning/` exists AND `migrated_from_gsd` is still false. Greenfield and post-freeze repos reject it.

## Precedence rules **[ORCH]**

1. Defect/anomaly discovered (any source) → **debug lane first**. Never straight to a fix, even a 1-line one.
2. Debug exits only through classification (INVESTIGATE-THEN-ASK): facts + impact captured → **PO classifies** → routine + all quick criteria hold → quick lane, NOTE.md references the debug file; otherwise → main lane (fix iteration `r<N+1>` on the affected spec, or `/wow-spec` if the spec itself is wrong).
3. Quick lane is only for changes whose **scope is known at start**. Scope grows past any quick criterion mid-work → stop, park the diff, reroute to main lane.
4. Read-only work needs no lane. Any change landing in git needs a lane (GATE-1 enforces).
5. **Recording a finding outside a run is quick-lane work**: a gap, obligation, or feedback item discovered between runs goes into its durable home (GAPS.md, REQUIREMENTS, dep map) via `/wow-quick`. **Look before filing**: search the durable home for a row that already covers the finding before creating one.

## Quick lane **[ORCH]**

Criteria (all) (their single home; the router points here): **≤2 files the change chooses, plus any co-edit an existing gate or check makes mandatory** (the test: make the change alone, run the gate set, and the files it turns red are the co-edits — anything else is scope and reroutes) · no interface/schema change · reversible · no new dependency · no prod config.
Steps: create `runs/quick/<YYMMDD>-<slug>/NOTE.md` → sections: `what` / `why` / `verify` (an `ev:cmd` you will run) / `result`. Implement. Run the verify command; record `ev:`. Commit with `[Q:…]`. Done — no other artifacts, no Jira item (unless the change touches a tracked story; then comment on it).
A NOTE.md with empty `result` older than 7 days is a stale stub — GC'd at next PUBLISH (listed, PO confirms deletion). **The age is the stub directory's `YYMMDD` date**, never the file's mtime; the machine home is `formats.json` `runs_layout.quick_stale_days`, and P5 step 4 points here.

## Debug lane **[ORCH]**

**1. The investigation** — `runs/debug/<slug>.md`, for whoever implements the disposition: symptom (with `ev:`) · environment facts · impact facts · reproduction (or why not) · hypotheses (labeled INFERENCE). Investigation is **read-only** — no fixes from this lane. **Measure the exposure before asking**: where severity turns on *has this already caused harm?*, answer it in the record (run the absent gate over the committed evidence, count the affected rows).

**2. The decision surface** (the PO decides from it alone) — `runs/debug/classification-request.md` (`runs_layout.debug_decision`; commits under `[D:classification-request]`; `status.mjs` never counts it as an open record), for the PO: **one page, one table, one row per open record** — what is true · severity · act now? · **the ORCH's PROPOSED disposition** (the PO accepts or rejects risk and priority) · what happens if deferred — followed by what the ORCH will do on blanket approval, an explicit list of what approval does NOT cover, and a decision line. It states in its own header that deciding from it requires reading no record and no repo state. Rewritten, not appended, whenever the set of open records changes; `status.mjs` names it while open records exist and reports its absence.

On PO classification: record it in the investigation under `## PO classification`, in the PO's words — the ruling form `ev:attest{PO: Q "…" A "…" @<date>}` (FORMATS §3), never an ORCH paraphrase — route per precedence rule 2, and move the record to `runs/debug/resolved/` when the routed work closes — **move, never copy** (a record present at both paths is a phantom the derived view names); a live report's citation of the record stays as written — every gate resolves it at the rewrite. Findings that change requirements → REQ update in its single home, cited.

## Audience note **[AGENT]**

Executor/verifier agents never open lanes. If an agent hits an anomaly mid-task: park it (blocker note in its report section) and continue per the autonomy contract. The ORCH routes parked anomalies through the debug lane after the run.
