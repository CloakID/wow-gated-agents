#!/usr/bin/env bash
# GATE-8 negative test: overlapping unit ownership, a unit claiming an ORCH-owned
# file, a task with no verify command, and a non-total coverage matrix must each
# block review.
source "$(dirname "$0")/lib.sh"
FIX="$(setup_fixture_repo)"
echo "GATE-8"

mkdir -p "$FIX/docs/spec" "$FIX/runs/260813-x-r1" "$FIX/src"
printf '# SPEC\n\n| AC | Criterion | Check |\n|---|---|---|\n| AC-1 | a | `c` |\n| AC-2 | b | `c` |\n' \
  > "$FIX/docs/spec/SPEC-x-v1.md"
printf 'a\n' > "$FIX/src/a.py"; printf 'b\n' > "$FIX/src/b.py"
( cd "$FIX" && git add -A >/dev/null && git commit -qm "src [WOW:publish]" )

plan() { cat > "$FIX/runs/260813-x-r1/PLAN.md"; }

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | a works |

### U2 — second
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T02 | do b | `pytest b` | b works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T02 |
P
assert_rejects "two units own the same file" "$FIX" "both own" gate-8 --run 260813-x-r1

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- runs/260813-x-r1/PLAN.md
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | a works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "unit claims an ORCH-owned file" "$FIX" "claims ORCH-owned path" gate-8 --run 260813-x-r1

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | - | a works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "task with no verify command" "$FIX" "has no verify command" gate-8 --run 260813-x-r1

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | a works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
P
assert_rejects "coverage matrix misses AC-2" "$FIX" "not total" gate-8 --run 260813-x-r1

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | a works |

### U2 — second
owns:
- src/b.py
tier: mid
wave: 2
autonomy: park on cross-unit

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T02 | do b | `pytest b` | b works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T02 |
P
assert_accepts "well-formed plan" "$FIX" gate-8 --run 260813-x-r1

# The premise check: totality was measured against ACs parsed from spec tables.
# A spec that states its ACs as bullets yielded an empty AC set, and "every AC
# mapped" was then vacuously true.
printf '# SPEC\n\n## Acceptance criteria\n- AC-1: the thing works\n- AC-2: the other thing\n' \
  > "$FIX/docs/spec/SPEC-y-v1.md"
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-y-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | a works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
P
assert_rejects "spec declares no parseable ACs" "$FIX" "declares no parseable AC rows" \
  gate-8 --run 260813-x-r1

# ...and the verify column was read by position, so a plan that ordered its
# columns differently shipped tasks with an empty Verify cell.
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Done-means | Verify |
|---|---|---|---|
| 260813-x-r1.T01 | do a | it works | |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "empty Verify column, columns not in schema order" "$FIX" "has no verify command" \
  gate-8 --run 260813-x-r1

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: enormous
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | a works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "tier outside the schema enum" "$FIX" "is not one of" gate-8 --run 260813-x-r1

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | a works |
P
assert_rejects "PLAN missing required sections" "$FIX" "required_sections" gate-8 --run 260813-x-r1

# ---- F-13 (v0.6.3): a plan with units and ZERO parsed tasks fails loudly ----
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py

| Task | Action | Verify | Done-means |
|---|---|---|---|
| T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | T01 |
| AC-2 | T01 |
P
# (engine round 6, OBL-PKG-20): admission is by TABLE MEMBERSHIP now, so the
# bare-id row is an INVALID TASK, loudly — strictly stronger than the old
# zero-guard: the row's verify is read instead of invisible.
assert_rejects "bare task id is an invalid task, not an invisible row (F-13/OBL-PKG-20)" "$FIX" \
  "is not a fully-qualified task id" gate-8 --run 260813-x-r1

# ...and the blind spot the audit named: a bare id NEXT TO valid siblings used
# to escape every task rule (admission-by-grammar admitted only the valid row).
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |
| T7 | stray half-id | `pytest b` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "malformed id beside valid siblings is caught (audit §5.4)" "$FIX" \
  "is not a fully-qualified task id" gate-8 --run 260813-x-r1

# The zero-guard still has a subject: a unit with NO task table at all.
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

prose instead of a task table

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | none |
| AC-2 | none |
P
assert_rejects "unit with no task table still hits the zero-guard (F-13)" "$FIX" \
  "ZERO parseable task" gate-8 --run 260813-x-r1

# ---- F-28 (v0.6.3): normative language outside units binds nobody ----------
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Amendments

AM-01: executors must never print the credential expansion.

## Units

### U1 — first
owns:
- src/a.py

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "normative rule in an amendment section reaches no manifest (F-28)" "$FIX" \
  "reaches NO executor manifest" gate-8 --run 260813-x-r1

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Contracts

C-1: executors must never print the credential expansion.

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_accepts "the same rule in the Contracts block is delivered to every manifest (F-28 control)" \
  "$FIX" gate-8 --run 260813-x-r1

# ---- F-18 (v0.6.4): unescaped pipe named as the cause; escaped pipe legal ---
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `cat x.txt | grep -c ok` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "unescaped pipe reported with the REAL cause, not the wrong cell (F-18)" "$FIX" \
  "unescaped '|' in a cell" gate-8 --run 260813-x-r1

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `cat x.txt \| grep -c ok` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_accepts "escaped pipe is cell content — a Verify may carry a pipeline (F-18)" "$FIX" \
  gate-8 --run 260813-x-r1

# ---- F-39 (v0.7.1): a task id the trailer grammar cannot express is refused
# at G2 — an edit — not at the first commit, a wave later. `T012` contains a
# legal task id as a substring (so the row IS parsed), but no [T:] trailer can
# ever carry it.
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T012 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T012 |
| AC-2 | 260813-x-r1.T012 |
P
assert_rejects "task id the trailer grammar cannot express (F-39)" "$FIX" \
  "cannot be expressed as a [T:] trailer" gate-8 --run 260813-x-r1

# Control: the letter-suffix form is exactly what a mid-run split needs, and it
# is now legal — refusing it would re-create the finding the fix answers.
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T07 | do a | `pytest a` | works |
| 260813-x-r1.T07a | split half | `pytest a2` | split works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T07 |
| AC-2 | 260813-x-r1.T07a |
P
assert_accepts "letter-suffix task id is committable and legal (F-39 control)" "$FIX" \
  gate-8 --run 260813-x-r1

# ---- F-58 (v0.7.2): declared cross-unit inputs must be deliverable ----------
# The branch model gives a wave-N unit only waves <N, so an input needs a
# producer at a strictly lower wave — the same-wave case passed seven
# adversarial review rounds before an executor would have hit a missing path.
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — harness
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | build harness | `pytest a` | works |

### U2 — consumer
owns:
- src/b.py
inputs:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T02 | use harness | `bash src/a.py` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T02 |
P
assert_rejects "same-wave producer: input unreachable by construction (F-58)" "$FIX" \
  "not a STRICTLY LOWER wave" gate-8 --run 260813-x-r1

plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

### U2 — consumer
owns:
- src/b.py
inputs:
- src/ghost.py
tier: mid
wave: 2
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T02 | use ghost | `pytest b` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T02 |
P
assert_rejects "input with NO producing unit (F-58)" "$FIX" \
  "NO other unit owns" gate-8 --run 260813-x-r1

# Control: producer a wave earlier — the shape the wave ordering exists for.
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — producer
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

### U2 — consumer
owns:
- src/b.py
inputs:
- src/a.py
tier: mid
wave: 2
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T02 | consume a | `pytest b` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T02 |
P
assert_accepts "input produced a strictly lower wave is deliverable (F-58 control)" "$FIX" \
  gate-8 --run 260813-x-r1

# ---- platform/F-70 (v0.7.3): the F-28 scan read the plan's own HEADER FIELDS
# as stranded normative prose — a signed plan failed its own gate,
# unsatisfiably, from the signing commit on. The scanned region begins at the
# first ## heading; the same sentence in the BODY must still fail.
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md
story-continuity: the framework never offered this choice, so it was never declined

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_accepts "normative word in a HEADER FIELD value is schema, not a rule (platform/F-70)" \
  "$FIX" gate-8 --run 260813-x-r1
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Notes

executors must never print the credential expansion.

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "the same normative sentence in the BODY still fails (platform/F-70 control)" \
  "$FIX" "reaches NO executor manifest" gate-8 --run 260813-x-r1
# ---- ADV-R9-05 (v0.7.3 R9): the F-70 exemption is header-SHAPED, not
# positional — a normative PROSE paragraph in the preamble (above the first
# ##) reaches no executor either, and skipping the whole preamble had
# reintroduced exactly the F-28 class there.
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

Executors must never write outside their owns list, whatever the brief says.

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "normative PROSE in the preamble still fails (ADV-R9-05)" \
  "$FIX" "reaches NO executor manifest" gate-8 --run 260813-x-r1
# ---- ADV-R10-05 (R9b): the preamble exemption is by NAME — a rule wearing an
# unlisted 'key: value' costume is still scanned, and the message names the
# preamble_fields remedy for a genuinely descriptive field.
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md
constraint: executors must never write outside their owns list

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "a rule wearing an unlisted 'key:' costume is scanned (ADV-R10-05)" \
  "$FIX" "preamble_fields" gate-8 --run 260813-x-r1
# ---- platform/F-79 (v0.7.4): a named field's wrapped VALUE stays exempt ----
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md
story-continuity: the framework never offered this choice, so it was
  never declined, only never raised; putting it to the PO is the repair
  and this run must never be read as having skipped it

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_accepts "wrapped named-field value with normative words passes (platform/F-79)" \
  "$FIX" gate-8 --run 260813-x-r1
# control: a prose paragraph AFTER a blank line is not a continuation
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md
story-continuity: a wrapped
  field value

Executors must never write outside their owns list, whatever the brief says.

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "prose after a blank line is not a continuation (F-79/ADV-R9-05 control)" \
  "$FIX" "reaches NO executor manifest" gate-8 --run 260813-x-r1
# ---- ADV-R11-06 (R11b): an UNINDENTED sentence right after a field is prose
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md
tier: mid
Executors must never write outside their owns list, whatever the brief says.

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | do a | `pytest a` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_rejects "unindented prose directly after a named field is scanned, not swallowed (ADV-R11-06)" \
  "$FIX" "reaches NO executor manifest" gate-8 --run 260813-x-r1

# ---- prodsim/F-104 (v0.7.5): a re-dispatched unit consumes at its later boundary
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — producer
owns:
- src/a.py
tier: mid
wave: 3
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | build | `pytest a` | works |

### U4 — re-dispatched
owns:
- src/d.py
inputs:
- src/a.py
tier: mid
wave: 1
dispatched_at_wave: 4
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T63 | use a | `pytest d` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T63 |
P
assert_accepts "a wave-1 unit re-dispatched at wave 4 may read a wave-3 output (prodsim/F-104)" "$FIX" \
  gate-8 --run 260813-x-r1
resub_in_file "$FIX/runs/260813-x-r1/PLAN.md" '^dispatched_at_wave: 4$' 'dispatched_at_wave: 3'
assert_rejects "re-dispatched at wave 3 it cannot read a wave-3 output (F-104 control)" "$FIX" \
  "consuming at wave 3) declares input 'src/a.py' produced by U1 (wave 3) — not a STRICTLY LOWER" gate-8 --run 260813-x-r1
resub_in_file "$FIX/runs/260813-x-r1/PLAN.md" '^dispatched_at_wave: 3$' 'dispatched_at_wave: 1'
assert_rejects "dispatched_at_wave not later than wave is refused (F-104)" "$FIX" \
  "not LATER than its wave" gate-8 --run 260813-x-r1
# ---- prodsim/F-108 (v0.7.5): ORCH-owned records are declarable inputs
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — reader
owns:
- src/a.py
inputs:
- runs/260813-x-r1/orch/B3-classification.md
tier: mid
wave: 2
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | read B3 | `cat runs/260813-x-r1/orch/B3-classification.md` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T01 |
P
assert_accepts "an input under runs/<id>/orch/ needs no producer unit (prodsim/F-108)" "$FIX" \
  gate-8 --run 260813-x-r1
assert_rejects "at the wave boundary with no int branch yet, the refusal says so (DEV-R12-23g)" "$FIX" \
  "integration branch wow/260813-x-r1/int does not exist yet" gate-8 --run 260813-x-r1 --boundary 2
( cd "$FIX" && git checkout -q -b wow/260813-x-r1/int && git checkout -q - )
assert_rejects "at the wave boundary the ORCH record must exist on int (F-108)" "$FIX" \
  "does not exist on wow/260813-x-r1/int" gate-8 --run 260813-x-r1 --boundary 2
( cd "$FIX" && git checkout -q wow/260813-x-r1/int && mkdir -p runs/260813-x-r1/orch \
  && printf 'B3: classified\n' > runs/260813-x-r1/orch/B3-classification.md \
  && git add runs/260813-x-r1/orch/B3-classification.md >/dev/null && git commit -qm "orch record [T:260813-x-r1]" --no-verify && git checkout -q - )
assert_accepts "ORCH record present on int: boundary check passes (F-108 control)" "$FIX" \
  gate-8 --run 260813-x-r1 --boundary 2
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — claimer
owns:
- runs/260813-x-r1/orch/notes.md
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | x | `true` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
P
assert_rejects "a unit cannot CLAIM an orch/ path (F-108)" "$FIX" "claims ORCH-owned path" gate-8 --run 260813-x-r1
# ---- platform/F-95 (v0.7.5): a delta verifier's report is nobody's unit output
resub_in_file "$FIX/runs/260813-x-r1/PLAN.md" '^- runs/260813-x-r1/orch/notes\.md' '- runs/260813-x-r1/reports/AM-01-verify.md'
assert_rejects "a unit cannot claim reports/AM-01-verify.md either (platform/F-95)" "$FIX" \
  "not an AGENT-writable path" gate-8 --run 260813-x-r1
# ---- platform/F-97 (v0.7.5): reads-vs-declarations — a clause pointing at nothing
mkdir -p "$FIX/src"
printf 'a\n' > "$FIX/src/a.py"
# src/a.py is tracked with this content since the top of the file: there is
# nothing to commit, and git said so on stdout in the middle of the run.
( cd "$FIX" && git add src/a.py >/dev/null && { git diff --cached --quiet || git commit -qm "src [WOW:publish]" --no-verify; } )
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md
reviews: 2

## Units

### U1 — reader
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T31 | compare | `diff runs/260813-x-r1/RUN-REPORT.md src/a.py` | same |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T31 |
| AC-2 | 260813-x-r1.T31 |
P
assert_rejects "a Verify naming an ORCH-owned file that does not exist during P3 is refused at G2 (platform/F-97, DEF-plan-02 replay)" "$FIX" \
  "names path 'runs/260813-x-r1/RUN-REPORT.md' which exists nowhere" gate-8 --run 260813-x-r1
replace_in_file "$FIX/runs/260813-x-r1/PLAN.md" '`diff runs/260813-x-r1/RUN-REPORT.md src/a.py`' '`diff runs/260813-x-r1/evidence/U1/out.txt src/a.py`'
assert_accepts "a path under the unit's own evidence dir is the unit's to write (F-97 control)" "$FIX" gate-8 --run 260813-x-r1
replace_in_file "$FIX/runs/260813-x-r1/PLAN.md" '`diff runs/260813-x-r1/evidence/U1/out.txt src/a.py`' '`test -f src/ghost.py && echo PARK-U1-01`'
assert_rejects "an untracked, unowned path is refused (F-97)" "$FIX" "names path 'src/ghost.py'" gate-8 --run 260813-x-r1
assert_rejects "an id no row allocates is refused (F-97 fix 2)" "$FIX" "names PARK-U1-01 and nothing" gate-8 --run 260813-x-r1
# advisor/F-204 (v0.7.7): this marker was BARE and the assertion expected an
# accept — the expectation the finding names as wrong (the marker skipped the
# whole row). It exempts the path it NAMES now; the bare form is the negative.
replace_in_file "$FIX/runs/260813-x-r1/PLAN.md" '`test -f src/ghost.py && echo PARK-U1-01`' '`test -f src/ghost.py` lint-ok: ghost is created by T31 itself'
assert_rejects "a bare lint-ok: <reason> names no path and exempts none (advisor/F-204)" "$FIX" \
  "does not name this after it" gate-8 --run 260813-x-r1
replace_in_file "$FIX/runs/260813-x-r1/PLAN.md" 'lint-ok: ghost is created' 'lint-ok: src/ghost.py is created'
assert_accepts "lint-ok naming the path accepts the clause deliberately and visibly (F-97 escape, advisor/F-204)" "$FIX" gate-8 --run 260813-x-r1
# ---- R12b: ADV-R12-07 — a re-dispatched producer's outputs are available at its dispatched wave
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U2 — producer re-dispatched
owns:
- src/b.py
- src/b_extra.py
tier: mid
wave: 1
dispatched_at_wave: 2
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T02 | write b, then b_extra at the wave-2 re-dispatch | `pytest b` | works |

### U3 — consumer
owns:
- src/c.py
inputs:
- src/b_extra.py
tier: mid
wave: 2
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T03 | use b | `pytest c` | works |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T02 |
| AC-2 | 260813-x-r1.T03 |
P
# engine/F-139 (v0.7.7): this fixture's input was src/b.py — TRACKED, i.e. an
# output of U2's first pass — and the assertion expected a refusal. That is the
# exact shape engine/F-139 filed as a blocker (P3's re-dispatch key refused a
# wave-2 consumer of what U2 wrote in wave 1), so the old expectation was the
# defect. ADV-R12-07's own case is the re-dispatch's NEW output: a path that
# exists nowhere yet. The message also printed the producer as "(wave 2)"
# while its wave: is 1 — it names both numbers now.
assert_rejects "a wave-2 consumer of the NEW output of a unit re-dispatched at wave 2 is the same-wave case (ADV-R12-07, engine/F-139)" "$FIX" \
  "produced by U2 (wave 1, re-dispatched at wave 2) — not a STRICTLY LOWER" gate-8 --run 260813-x-r1
assert_rejects "the refusal says why the path counts from the re-dispatch wave (engine/F-139)" "$FIX" \
  "only U2's re-dispatch can write it and it counts from wave 2" gate-8 --run 260813-x-r1
replace_in_file "$FIX/runs/260813-x-r1/PLAN.md" '- src/b_extra.py
tier: mid
wave: 2' '- src/b.py
tier: mid
wave: 2'
assert_accepts "a wave-2 consumer of a FIRST-PASS output of a unit re-dispatched at wave 2 is deliverable (engine/F-139 shape)" "$FIX" \
  gate-8 --run 260813-x-r1
assert_accepts "…and at the boundary P3 mandates before the cut (engine/F-139)" "$FIX" \
  gate-8 --run 260813-x-r1 --boundary 2
assert_output "the same-boundary consumer is told which pass it reads (engine/F-139)" "$FIX" \
  "note: U3 is cut at wave 2, the boundary U2 is re-dispatched at — it reads 'src/b.py' as U2's wave-1 pass left it" gate-8 --run 260813-x-r1
# ---- R12b: DEV-R12-09 — the reads lint is frozen with the signed rows
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md
signed: 2026-08-13 ev:jira{WOW-1}

## Units

### U1 — reader
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T31 | compare | `diff runs/260813-x-r1/RUN-REPORT.md src/a.py` | same |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T31 |
| AC-2 | 260813-x-r1.T31 |
P
( cd "$FIX" && git add -A >/dev/null && git commit -qm "sign [WOW:publish]" --no-verify )
assert_accepts "a SIGNED and committed plan's rows are frozen for the reads lint (DEV-R12-09)" "$FIX" gate-8 --run 260813-x-r1
resub_in_file "$FIX/runs/260813-x-r1/PLAN.md" '^\| 260813-x-r1\.T31 \| compare \| `diff runs/260813-x-r1/RUN-REPORT\.md src/a\.py` \| same \|$' '\g<0>\n| 260813-x-r1.T32 | added by AM-01 | `cat runs/260813-x-r1/RUN-REPORT.md` | read |'

assert_rejects "a row ADDED after signing is linted (DEV-R12-09 control)" "$FIX" \
  "task 260813-x-r1.T32 names path 'runs/260813-x-r1/RUN-REPORT.md'" gate-8 --run 260813-x-r1
# ---- R12b: ADV-R12-09 — prior-run ids resolve in the archive; lower-wave evidence is deliverable
mkdir -p "$FIX/runs/archive/260801-prior-r1/reports"
printf '%s\n' '- CV-260801-prior-r1-U2-03: the probe could not run' > "$FIX/runs/archive/260801-prior-r1/reports/U2-verify.md"
plan <<'P'
# PLAN — 260813-x-r1
spec: docs/spec/SPEC-x-v1.md

## Units

### U1 — first
owns:
- src/a.py
tier: mid
wave: 1
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T01 | discharge CV-260801-prior-r1-U2-03 | `test -f runs/260813-x-r1/evidence/U1/t01.log` | logged |

### U2 — second
owns:
- src/b.py
tier: mid
wave: 2
autonomy: decide-and-log

| Task | Action | Verify | Done-means |
|---|---|---|---|
| 260813-x-r1.T07 | read U1 log | `grep ok runs/260813-x-r1/evidence/U1/t01.log` | read |

## Coverage matrix
| AC | Tasks |
|---|---|
| AC-1 | 260813-x-r1.T01 |
| AC-2 | 260813-x-r1.T07 |
P
assert_accepts "a prior run's CV id resolves in the archive and a lower-wave unit's evidence is deliverable (ADV-R12-09)" "$FIX" gate-8 --run 260813-x-r1
# ============================================================================
# v0.7.7 — the ownership / inputs / re-dispatch model (one fresh fixture)
# ============================================================================
R="$(setup_fixture_repo)"
RUN=261124-fix-r1
INT="wow/$RUN/int"
mkdir -p "$R/docs/spec" "$R/runs/$RUN" "$R/src" "$R/conf" "$R/data/sets/cases-good" "$R/a/b-c"
printf '# SPEC\n\n| AC | Criterion | Check |\n|---|---|---|\n| AC-1 | a | `c` |\n| AC-2 | b | `c` |\n' \
  > "$R/docs/spec/SPEC-x-v1.md"
printf 'a\n' > "$R/src/a.py"; printf 'b\n' > "$R/src/b.py"; printf '{}\n' > "$R/conf/list.v1.json"
printf '{}\n' > "$R/data/sets/cases-good/t.json"; printf 'x\n' > "$R/a/b-c/x.txt"
printf 'target/\n' > "$R/.gitignore"
( cd "$R" && git add -A >/dev/null && git commit -qm "src [WOW:publish]" --no-verify )
# unit <id> <wave> <owns a|b> <inputs a|b> <extra field line> <task> <action> <verify>
unit() {
  printf '### %s — unit %s\nowns:\n' "$1" "$1"
  printf '%s\n' "$3" | tr '|' '\n' | while IFS= read -r o; do printf -- '- %s\n' "$o"; done
  if [ -n "$4" ]; then
    printf 'inputs:\n'
    printf '%s\n' "$4" | tr '|' '\n' | while IFS= read -r o; do printf -- '- %s\n' "$o"; done
  fi
  printf 'tier: mid\nwave: %s\n' "$2"
  [ -n "$5" ] && printf '%s\n' "$5"
  printf 'autonomy: decide-and-log\n\n| Task | Action | Verify | Done-means | Non-vacuity |\n|---|---|---|---|---|\n'
  printf '| %s.%s | %s | %s | done | %s |\n\n' "$RUN" "$6" "$7" "$8" "${9:-MANUAL}"
}
mkplan() {
  { printf '# PLAN — %s\nspec: docs/spec/SPEC-x-v1.md\n\n## Units\n\n' "$RUN"; cat
    printf '## Coverage matrix\n| AC | Tasks |\n|---|---|\n| AC-1 | %s.T01 |\n| AC-2 | %s.T01 |\n' "$RUN" "$RUN"
  } > "$R/runs/$RUN/PLAN.md"
}
g8() { echo gate-8 --run "$RUN"; }

# ---- advisor/F-202 + prodsim/F-126 + engine/F-139: ONE model, three shapes --
# A re-dispatched producer has two passes, told apart per PATH: a path that
# exists (HEAD or int) is first-pass → available from wave:; a path that exists
# nowhere yet is the re-dispatch's → available from dispatched_at_wave:.
#
# advisor shape: U1 wave 1 re-dispatched at 3; closed U4 (wave 2) and U6 (wave 4) read a U1 path
{ unit U1 1 'src/a.py|src/a_new.py' '' 'dispatched_at_wave: 3' T01 'write a' '`true`'
  unit U4 2 'src/d.py' 'src/a.py' '' T04 'use a' '`true`'
  unit U6 4 'src/f.py' 'src/a.py' '' T06 'use a' '`true`'; } | mkplan
assert_accepts "U1 wave 1 re-dispatched at 3: a closed wave-2 consumer and a wave-4 consumer of its first-pass output pass (advisor/F-202 shape)" "$R" $(g8)
resub_in_file "$R/runs/$RUN/PLAN.md" '^dispatched_at_wave: 3\n' ''
assert_accepts "the same plan with no re-dispatch passes (advisor/F-202 control)" "$R" $(g8)
# U6 moved to the re-dispatch wave, reading what only the re-dispatch writes: the same-wave producer
{ unit U1 1 'src/a.py|src/a_new.py' '' 'dispatched_at_wave: 3' T01 'write a' '`true`'
  unit U4 2 'src/d.py' 'src/a.py' '' T04 'use a' '`true`'
  unit U6 3 'src/f.py' 'src/a_new.py' '' T06 'use a_new' '`true`'; } | mkplan
assert_rejects "U6 at the re-dispatch wave reading the re-dispatch's output is the same-wave producer (advisor/F-202)" "$R" \
  "U6 (wave 3) declares input 'src/a_new.py' produced by U1 (wave 1, re-dispatched at wave 3) — not a STRICTLY LOWER" $(g8)
# …and a closed consumer BELOW the boundary cannot claim content that did not exist when it ran
{ unit U1 1 'src/a.py|src/a_new.py' '' 'dispatched_at_wave: 3' T01 'write a' '`true`'
  unit U4 2 'src/d.py' 'src/a_new.py' '' T04 'use a_new' '`true`'; } | mkplan
assert_rejects "a wave-2 consumer naming a path only the wave-3 re-dispatch adds is refused (advisor/F-202, prodsim/F-126 third case)" "$R" \
  "'src/a_new.py' exists neither at HEAD nor on $INT, so only U1's re-dispatch can write it" $(g8)
# control: above the boundary both passes are deliverable
{ unit U1 1 'src/a.py|src/a_new.py' '' 'dispatched_at_wave: 3' T01 'write a' '`true`'
  unit U6 4 'src/f.py' 'src/a_new.py|src/a.py' '' T06 'use both' '`true`'; } | mkplan
assert_accepts "a wave-4 consumer may read the wave-3 re-dispatch's new output (advisor/F-202 control)" "$R" $(g8)
# control: the wave: rule itself is untouched — a consumer AT the producer's own wave is still refused
{ unit U1 1 'src/a.py' '' 'dispatched_at_wave: 3' T01 'write a' '`true`'
  unit U4 1 'src/d.py' 'src/a.py' '' T04 'use a' '`true`'; } | mkplan
assert_rejects "a consumer at the producer's own wave: is still the same-wave case (advisor/F-202 control)" "$R" \
  "produced by U1 (wave 1, re-dispatched at wave 3) — not a STRICTLY LOWER" $(g8)

# prodsim shape: U2 wave 2 re-dispatched at 6; U7 (wave 4) ran on U2's evidence
# and a findings file. The first-pass outputs are on INT only — the plan is
# linted from the run base, which carries no unit output (the mid-run case).
( cd "$R" && git checkout -q -b "$INT" && mkdir -p "runs/$RUN/evidence/U2" "runs/$RUN/findings" \
  && printf 'ok\n' > "runs/$RUN/evidence/U2/out.txt" && printf 'R-09\n' > "runs/$RUN/findings/R-09.md" \
  && git add "runs/$RUN/evidence" "runs/$RUN/findings" >/dev/null \
  && git commit -qm "U2 wave-2 outputs [T:$RUN]" --no-verify && git checkout -q - )
PS_U2="runs/$RUN/evidence/U2|runs/$RUN/findings/R-09.md|runs/$RUN/findings/R-11.md"
{ unit U2 2 "$PS_U2" '' 'dispatched_at_wave: 6' T01 'review' '`true`'
  unit U7 4 'src/g.py' "runs/$RUN/evidence/U2|runs/$RUN/findings/R-09.md" '' T07 'read U2' "\`grep ok runs/$RUN/evidence/U2/out.txt\`"; } | mkplan
assert_accepts "a wave-4 consumer of a wave-2 producer re-dispatched at 6 passes — first-pass outputs found on int (prodsim/F-126 shape)" "$R" $(g8)
assert_accepts "…and at --boundary 6, the command P3 mandates before the cut (prodsim/F-126)" "$R" $(g8) --boundary 6
resub_in_file "$R/runs/$RUN/PLAN.md" "^- runs/$RUN/findings/R-09\\.md\ntier: mid\nwave: 4" "- runs/$RUN/findings/R-11.md\ntier: mid\nwave: 4"
assert_rejects "a wave-4 consumer naming a path only the wave-6 tasks add is refused (prodsim/F-126)" "$R" \
  "U7 (wave 4) declares input 'runs/$RUN/findings/R-11.md' produced by U2 (wave 2, re-dispatched at wave 6)" $(g8)
resub_in_file "$R/runs/$RUN/PLAN.md" '^wave: 4$' 'wave: 6'
assert_rejects "a wave-6 consumer of the wave-6 re-dispatch's output is refused: same wave (prodsim/F-126)" "$R" \
  "U7 (wave 6) declares input 'runs/$RUN/findings/R-11.md' produced by U2 (wave 2, re-dispatched at wave 6) — not a STRICTLY LOWER" $(g8)
resub_in_file "$R/runs/$RUN/PLAN.md" '^wave: 6$' 'wave: 7'
assert_accepts "a wave-7 consumer of the wave-6 re-dispatch's output passes (prodsim/F-126 control)" "$R" $(g8)
{ unit U2 2 "$PS_U2" '' 'dispatched_at_wave: 6' T01 'review' '`true`'
  unit U7 2 'src/g.py' "runs/$RUN/findings/R-09.md" '' T07 'read U2' '`true`'; } | mkplan
assert_rejects "a wave-2 consumer of the wave-2 producer stays refused, first-pass output or not (prodsim/F-126 control)" "$R" \
  "produced by U2 (wave 2, re-dispatched at wave 6) — not a STRICTLY LOWER" $(g8)
# the reads lint uses the same availability — an UNDECLARED read in a task cell
# of a first-pass evidence file (on int only) by a consumer below the boundary
{ unit U2 2 "$PS_U2" '' 'dispatched_at_wave: 6' T01 'review' '`true`'
  unit U7 4 'src/g.py' '' '' T07 'read U2' "\`grep ok runs/$RUN/evidence/U2/out.txt; cat runs/$RUN/findings/R-09.md\`"; } | mkplan
assert_accepts "a wave-4 task cell naming first-pass files of a producer re-dispatched at 6 is deliverable (prodsim/F-126, reads lint)" "$R" $(g8)
# the reads lint uses the same availability: a task cell naming the re-dispatch's future file
{ unit U2 2 "$PS_U2" '' 'dispatched_at_wave: 6' T01 'review' '`true`'
  unit U7 4 'src/g.py' '' '' T07 'read U2' "\`grep ok runs/$RUN/evidence/U2/later.txt\`"; } | mkplan
assert_rejects "a wave-4 task cell naming an evidence file only the wave-6 re-dispatch writes is refused (prodsim/F-126, reads lint)" "$R" \
  "task $RUN.T07 names path 'runs/$RUN/evidence/U2/later.txt'" $(g8)

# engine shape (U2 wave 1 re-dispatched at 2, U4 wave 2): asserted above, on
# the rewritten ADV-R12-07 fixture — accept, boundary accept, and the note.

# ---- advisor/F-201: the path token and the trailing slash ------------------
{ unit U1 1 'data/sets/|src/a.py' '' '' T01 "copy \`data/sets/cases-good/\` and \`a/b-c/\` into runs/$RUN/evidence/U1/, then edit src/a.py." '`true`'; } | mkplan
assert_accepts "trailing-slash directory tokens with a hyphenated segment, the unit's own evidence dir and a sentence-final path are read whole (advisor/F-201)" "$R" $(g8)
replace_in_file "$R/runs/$RUN/PLAN.md" 'then edit src/a.py.' 'then edit src/a.py and src/nowhere/missing.py.'
assert_rejects "the lint is still live on that row: an undeliverable path is refused, without the sentence's full stop (advisor/F-201 control)" "$R" \
  "names path 'src/nowhere/missing.py' which" $(g8)
# flaw 2: owns: with a trailing slash matches by prefix — for the owner, for a consumer, and for overlap
{ unit U1 1 'data/sets/' '' '' T01 'write data/sets/new.json' '`true`'
  unit U2 2 'src/b.py' 'data/sets/new.json' '' T02 'read data/sets/new.json' '`true`'; } | mkplan
assert_accepts "a path under a trailing-slash owns: entry is owned, and declarable by a later unit (advisor/F-201)" "$R" $(g8)
{ unit U1 1 'data/sets/' '' '' T01 'write' '`true`'
  unit U2 2 'data/sets/sub/x.json' '' '' T02 'write' '`true`'; } | mkplan
assert_rejects "a trailing slash no longer hides a nested-prefix overlap (advisor/F-201)" "$R" \
  "U1 'data/sets' and U2 'data/sets/sub/x.json' have nested path prefixes" $(g8)
{ unit U1 1 "runs/$RUN/orch" '' '' T01 'write' '`true`'; } | mkplan
assert_rejects "an ORCH-owned directory is refused with or without the trailing slash (advisor/F-201 class)" "$R" \
  "claims ORCH-owned path 'runs/$RUN/orch'" $(g8)
{ unit U1 1 "runs/$RUN/reports" '' '' T01 'write' '`true`'; } | mkplan
assert_rejects "the whole reports/ directory is not AGENT-writable, with or without the slash (advisor/F-201 class)" "$R" \
  "not an AGENT-writable path" $(g8)
# cause 3: the lint is no longer vacuous under a directory the run will create,
# and a git-ignored build directory on disk no longer flips a green plan red
{ unit U1 1 'newdir/a.json' '' '' T01 'write newdir/a.json' '`true`'
  unit U2 2 'src/b.py' '' '' T02 'read newdir/a.json and newdir/never/declared.json' '`true`'; } | mkplan
assert_rejects "a path under a directory the plan itself declares is linted before the directory exists (advisor/F-201 cause 3)" "$R" \
  "task $RUN.T02 names path 'newdir/never/declared.json'" $(g8)
mkdir -p "$R/target" "$R/scratch"
{ unit U1 1 'src/a.py' '' '' T01 'build' '`test -s target/x.xml`'; } | mkplan
assert_accepts "a path under a git-ignored build directory is not a repo path (advisor/F-201 cause 3)" "$R" $(g8)
replace_in_file "$R/runs/$RUN/PLAN.md" 'target/x.xml' 'scratch/x.xml'
assert_rejects "an untracked directory that is NOT ignored is still linted (advisor/F-201 control)" "$R" \
  "names path 'scratch/x.xml'" $(g8)

# ---- advisor/F-204: lint-ok: exempts what it names, not the row ------------
{ unit U1 1 'src/a.py' '' '' T01 'build' '`test -s scratch/x.xml; cat src/nowhere/missing.py` lint-ok: scratch/x.xml is build output'; } | mkplan
assert_rejects "a marker naming ONE path leaves the row's second undeliverable path live (advisor/F-204)" "$R" \
  "names path 'src/nowhere/missing.py'" $(g8)
replace_in_file "$R/runs/$RUN/PLAN.md" '; cat src/nowhere/missing.py`' '`'
assert_accepts "the named path alone is accepted (advisor/F-204 control)" "$R" $(g8)
replace_in_file "$R/runs/$RUN/PLAN.md" '`test -s scratch/x.xml`' '`test -s scratch/x.xml; echo PARK-U9-77`'
assert_rejects "a marker naming a path does not hide an unallocated id (advisor/F-204)" "$R" \
  "names PARK-U9-77 and nothing" $(g8)
replace_in_file "$R/runs/$RUN/PLAN.md" 'is build output' 'is build output, PARK-U9-77 is allocated by the task itself'
assert_accepts "an id named after the marker is accepted (advisor/F-204 control)" "$R" $(g8)
{ unit U1 1 'src/a.py' '' '' T01 'build' '`test -s scratch/x.xml; test -s scratch/y/z.xml`' 'MANUAL lint-ok: scratch/ is build output'; } | mkplan
assert_accepts "a marker in the Non-vacuity cell naming a directory exempts the paths under it — one marker home for GATE-8 and GATE-13 (advisor/F-204)" "$R" $(g8)

# ---- prodsim/F-131: a delta verifier's report and captures are declarable --
DV="runs/$RUN/evidence/AM-12/ii-commits.txt|runs/$RUN/reports/AM-12-verify.md"
{ unit U7 3 'src/g.py' "$DV" '' T01 "read runs/$RUN/evidence/AM-12/ii-commits.txt" '`true`'; } | mkplan
assert_accepts "a delta verifier's report and evidence/AM-<nn>/ capture are declarable inputs with no producer unit (prodsim/F-131)" "$R" $(g8)
assert_rejects "at the consuming boundary the delta verifier's output must exist on int (prodsim/F-131)" "$R" \
  "declares delta-verifier input 'runs/$RUN/evidence/AM-12/ii-commits.txt', which does not exist on $INT" $(g8) --boundary 3
( cd "$R" && git checkout -q "$INT" && mkdir -p "runs/$RUN/evidence/AM-12" "runs/$RUN/reports" \
  && printf 'c1\n' > "runs/$RUN/evidence/AM-12/ii-commits.txt" && printf '# AM-12\n' > "runs/$RUN/reports/AM-12-verify.md" \
  && git add "runs/$RUN/evidence/AM-12" "runs/$RUN/reports" >/dev/null \
  && git commit -qm "delta verifier AM-12 [T:$RUN]" --no-verify && git checkout -q - )
assert_accepts "present on int: the boundary check passes (prodsim/F-131 control)" "$R" $(g8) --boundary 3
{ unit U7 3 'src/g.py' "runs/$RUN/evidence/AM-13/" '' T01 "read runs/$RUN/evidence/AM-13/later.txt" '`true`'; } | mkplan
assert_accepts "the capture DIRECTORY is declarable and a file under a declared directory input is declared (prodsim/F-131)" "$R" $(g8)
{ unit U7 3 'src/g.py' "runs/$RUN/evidence/XX/y.txt" '' T01 'read' '`true`'; } | mkplan
assert_rejects "an input under no unit's owns: and no producer-less list is still refused (prodsim/F-131 control)" "$R" \
  "NO other unit owns" $(g8)
{ unit U7 3 "src/g.py|runs/$RUN/evidence/AM-12/" '' '' T01 'write' '`true`'; } | mkplan
assert_rejects "a unit cannot CLAIM a delta verifier's capture directory (prodsim/F-131)" "$R" \
  "delta-verifier path" $(g8)

# ---- engine/F-127: owns: under runs/ is confined to the unit's own run ------
mkdir -p "$R/runs/261014-x-r1" "$R/runs/archive/260901-old-r1/reports"
for o in "runs/261014-x-r1/evidence/U1/" "runs/261014-x-r1/reports/U1.md" "runs/261014-x-r1/notes.md"; do
  { unit U1 1 "src/a.py|$o" '' '' T01 'write' '`true`'; } | mkplan
  assert_rejects "owns: $o — another run's tree is refused (engine/F-127)" "$R" \
    "U1 owns '${o%/}', which is under runs/261014-x-r1 — another run's tree, not this run ($RUN)" $(g8)
done
{ unit U1 1 'src/a.py|runs/archive/260901-old-r1/reports/U1.md' '' '' T01 'write' '`true`'; } | mkplan
assert_rejects "owns: under runs/archive/ is refused (engine/F-127)" "$R" \
  "which is under runs/archive — a reserved directory, not this run" $(g8)
{ unit U1 1 "src/a.py|runs/$RUN/reports/U7.md" '' '' T01 'write' '`true`'; } | mkplan
assert_rejects "owns: another UNIT's report in the same run is refused (engine/F-127)" "$R" \
  "U1 owns 'runs/$RUN/reports/U7.md', which is U7's report or evidence" $(g8)
{ unit U1 1 "src/a.py|runs/$RUN/evidence/U9/" '' '' T01 'write' '`true`'; } | mkplan
assert_rejects "owns: another unit's evidence directory is refused (engine/F-127)" "$R" \
  "U1 owns 'runs/$RUN/evidence/U9', which is U9's report or evidence" $(g8)
{ unit U1 1 "src/a.py|runs/$RUN/evidence/U1/|runs/$RUN/reports/U1.md" '' '' T01 'write' '`true`'; } | mkplan
assert_accepts "the unit's own evidence directory and report stay claimable (engine/F-127 control)" "$R" $(g8)
{ unit U1 1 "src/a.py|runs/$RUN/evidence/U10/" '' '' T01 'write' '`true`'; } | mkplan
assert_rejects "U1 is not U10: the unit segment is compared whole (engine/F-127)" "$R" \
  "which is U10's report or evidence" $(g8)
{ unit U1 1 "src/a.py|runs/$RUN/scratch.md|runs/$RUN/evidence/shared/" '' '' T01 'write' '`true`'; } | mkplan
assert_accepts "a same-run path outside reports/evidence is NOT refused in this release — signed plans carry them (engine/F-127 scope)" "$R" $(g8)
assert_output "…it is reported, with a count (engine/F-127)" "$R" \
  "note: 2 owns: entries are under runs/ outside the owning unit's own" $(g8)

# ---- advisor/F-203 (DESIGN, decided by recommendation): `<path> @wave-<n>` ---
{ unit U3 3 'src/c.py' 'conf/list.v1.json' '' T01 'read conf/list.v1.json' '`true`'
  unit U7 4 'conf/list.v1.json' '' '' T02 'rewrite the list' '`true`'; } | mkplan
assert_rejects "a declared read of an existing file whose owner is a later-wave unit is refused bare, and the refusal names the qualifier (advisor/F-203)" "$R" \
  "declare \`conf/list.v1.json @wave-<n>\` (advisor/F-203)" $(g8)
replace_in_file "$R/runs/$RUN/PLAN.md" '- conf/list.v1.json
tier: mid
wave: 3' '- conf/list.v1.json @wave-2
tier: mid
wave: 3'
assert_accepts "declared as of wave 2, the read of the existing file passes whoever owns it now (advisor/F-203)" "$R" $(g8)
replace_in_file "$R/runs/$RUN/PLAN.md" '- conf/list.v1.json @wave-2' '- `conf/list.v1.json` @wave-2'
assert_accepts "the qualifier is read beside a backticked path too (advisor/F-203)" "$R" $(g8)
replace_in_file "$R/runs/$RUN/PLAN.md" '- `conf/list.v1.json` @wave-2' '- conf/list.v1.json @wave-2'
replace_in_file "$R/runs/$RUN/PLAN.md" '@wave-2' '@wave-3'
assert_rejects "a state at the unit's own wave is not on its branch (advisor/F-203)" "$R" \
  "declares input 'conf/list.v1.json @wave-3' — the state named is not from a STRICTLY LOWER wave" $(g8)
replace_in_file "$R/runs/$RUN/PLAN.md" 'conf/list.v1.json @wave-3' 'conf/ghost.json @wave-2'
assert_rejects "a state qualifier on a path that does not exist yet is refused (advisor/F-203)" "$R" \
  "declares input 'conf/ghost.json @wave-2' — declared as of wave 2 but the path is not tracked" $(g8)

# ==== R15b remediation: ADV-R15a-06 — owns: graded against the concrete paths it reaches
for o in "runs/$RUN" "runs/$RUN/*" "runs/$RUN/H*"; do
  { unit U1 1 "src/a.py|$o" '' '' T01 'write' '`true`'; } | mkplan
  assert_rejects "owns: $o reaches the run's ORCH-owned files and is refused (ADV-R15a-06)" "$R" \
    "U1 claims ORCH-owned path '$o' (it reaches runs/$RUN/" $(g8)
done
{ unit U1 1 "src/a.py|runs/$RUN/re*/U2.md" '' '' T01 'write' '`true`'
  unit U2 2 "src/b.py|runs/$RUN/reports/U2.md" '' '' T02 'write' '`true`'; } | mkplan
assert_rejects "a glob in the tail that reaches ANOTHER unit's report is refused (ADV-R15a-06)" "$R" \
  "U1 owns 'runs/$RUN/re*/U2.md', which reaches U2's report or evidence" $(g8)
{ unit U1 1 "src/a.py|runs/$RUN/reports/AM-*" '' '' T01 'write' '`true`'; } | mkplan
assert_rejects "a glob that reaches a delta verifier's report is refused (ADV-R15a-06)" "$R" \
  "delta-verifier path" $(g8)
for o in "./runs/$RUN/PLAN.md" "runs/$RUN/evidence/U1/../U2/x" "/src/a2.py"; do
  { unit U1 1 "src/a.py|$o" '' '' T01 'write' '`true`'; } | mkplan
  assert_rejects "owns: $o is not a plain repo-relative path and is refused (ADV-R15a-06)" "$R" \
    "U1 owns '$o', which is not a plain repo-relative path" $(g8)
done
{ unit U1 1 "src/a.py|runs/$RUN/evidence/U1/*.log|runs/$RUN/reports/U1.md" '' '' T01 'write' '`true`'
  unit U2 2 "src/b.py|runs/$RUN/reports/U2.md|runs/$RUN/evidence/U2/" '' '' T02 'write' '`true`'; } | mkplan
assert_accepts "each unit's own report, evidence directory and a glob inside its own evidence stay claimable (ADV-R15a-06 control)" "$R" $(g8)
{ unit U1 1 "src/a.py|runs/$RUN/scratch*.md" '' '' T01 'write' '`true`'; } | mkplan
assert_accepts "a same-run glob that reaches no protected path is still reported, not refused (ADV-R15a-06 control, engine/F-127 scope)" "$R" $(g8)
# ADV-R15a-08: the refusal no longer prescribes `reports/U1*.md`, a spelling GATE-8 itself refuses
{ unit U1 1 "src/a.py|runs/261014-x-r1/notes.md" '' '' T01 'write' '`true`'; } | mkplan
assert_output "the F-127 refusal names the report as reports/U1.md (ADV-R15a-08)" "$R" \
  "A unit writes only runs/$RUN/reports/U1.md and runs/$RUN/evidence/U1/" $(g8)
rm -rf "$R"
finish
