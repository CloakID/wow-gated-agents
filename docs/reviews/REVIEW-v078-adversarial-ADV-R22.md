# REVIEW v0.7.8 — ADV-R22 (adversarial, the first cut of the GATE-12 model) — SUMMARY, not the verbatim report

> **Disposition (2026-12-05, same round):** verdict as delivered — "not yet fit to decide the rule". 01 fixed (depth five; the P3 statement). 02 fixed as explicit pins against the real function. 03 fixed in two steps: the spec was rebuilt on the path alone, and — after the PO's ruling that the witness is the note of the exact step — restated so that a chain of notes is no witness. 04 fixed (baseline mode, depth-cap pin, argument checks in the git stand-in); left: shallow clones (covered in `test-gate-12.sh`). 05 fixed. 06 fixed (M473–M476). 07 fixed (`python3 -B`); Python 3.6 and the C locale are not tested. The verbatim report was not kept; this file is the builder session's summary of it.

Reviewer: a fresh-context read-only agent. Subject: `scripts/wow/tests/model-gate-12.py` as first built, against the walk that shipped in v0.7.7.

| # | severity | finding |
|---|---|---|
| ADV-R22-01 | HIGH | the model ran to four versions where OBL-PKG-38 names five; P3 (every named step is real) was not enumerated |
| ADV-R22-02 | HIGH | shapes outside the model's alphabet passed unseen: a struck twin, an id rename, a stale identical note, a scope change |
| ADV-R22-03 | HIGH | P1 depended on the walk's own verdict and mixed legitimate restores with laundering; the spec let a chain of notes through another value witness a step |
| ADV-R22-04 | MEDIUM | blind spots of the driver: the baseline mode, the depth cap, the arguments the walk hands git, both worktree modes |
| ADV-R22-05 | MEDIUM | the note remedy was not checked for "refused again, for another release"; other citation kinds are not executed |
| ADV-R22-06 | MEDIUM | changes to the walk that stayed green: duplicate order, an optional date, the baseline choice, the depth cap |
| ADV-R22-07 | LOW | the wiring ran python without `-B` |
