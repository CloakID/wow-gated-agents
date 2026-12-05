# REVIEW v0.7.7-draft — adversarial, ADV-R15b

> **Disposition (R15b, 2026-12-04):** 01 (fixed — re-run on the reviewer's fixture: green on the base engine, red after; GATE-2 `--close` and GATE-5's blocking half count only the run's OWN commits — those carrying its lane trailer `[T:<run-id>]` / `[T:<run-id>.T<nn>]`, read on mention-masked text, and newer than the plan anchor, `_run_window_anchor` / `_run_commits` / `branch_patterns.run_commit_grep`; a P1 registration and another run's mention are not updates; with no committed PLAN the two callers take opposite fail-safe sides — GATE-2 counts nothing from this source, GATE-5 keeps every trailer-attributed commit; left and stated: a base cut before the P1 commit, and a row first created inside the execution window, still count as updated), 02 (fixed — only the matched text of a `signed:` record and a WHOLE-line signature status are non-content, `_signed_norm` / `jira_mapping.signed_status_line`; anything else on those lines owes the AM record), 03 (fixed — records are read on a mention-masked view, `_signed_view`: a fenced or commented-out `signed:` line is an example, not a record; GATE-13's freeze anchor shares the reader), 04 (fixed — the witness check walks every registry version since the commit that installed the rule, takes the latest release per open row, requires the citation of the ruling AFTER the note in the same cell, and prints a shallow clone, a cap hit or an uncommitted registry on the verdict; scope decided, veto open: older history is not re-graded and the walk is capped at the newest 200 registry commits; one existing expectation reversed on purpose — the witnessed case no longer passes on the row's pre-existing citation), 05 (fixed — without a status column a cell states a walkable status only when it IS one, `_status_cell_is` / `status_vocab.unresolved_status_tail`; the same pre-existing false refusal on FAILED/BLOCKED/PARKED prose is closed with it), 06 (fixed — the refusal states the counts, N then and N now, and says the line is added, never written over), 07 (fixed — the baseline is the OLDEST commit that introduced a record's text, `_record_baseline`; a signed artifact whose signature a later commit quotes is re-graded, which is the finding), 08 (deferred — an OBL-PKG row for the v0.7.8 round, its number assigned at integration: three exemption anchors and the `pii-ok-line:` scope, all contrived accepts, and GATE-14 was in no fixer's slate). Mutations M414–M436 cover these with DEV-R15-01, DEV-R15-02 and DOC-R15-02's engine half; two survived their first test and had the test rebuilt. Only 01 was re-run on the reviewer's own commands; the others were reproduced through their negative tests under mutation.

**Method.** Empirical. `/home/claude/engine` was never touched: two clones under
`<scratch>/r15/rev/adv-b/` — `eng/` (HEAD `60f3117`, v0.7.7-draft) and
`old/` (`80276e6`, v0.7.6-draft). Every attack ran in a throwaway fixture repo (`git init` + the
engine's `gates.py`/`gates.sh`/`formats.json`/`status.mjs` + a one-key `wow.config.json`, the shape
`tests/lib.sh setup_fixture_repo` builds); attacks that open a hole or add a refusal were run on BOTH
engines so "new in v0.7.7" is a measured statement. Installer: `old/install.sh` into a fresh repo
(committed), then `eng/install.sh --check` and `eng/install.sh` against copies of it.
Python 3.13 / bash 5.2 / node 22 on Linux — bash 3.2, BSD userland and Python 3.6 were checked
statically only (AST walk + grep of the added lines), not executed.

**Fixture realism.** Marked per finding: REALISTIC = the shape a playbook step tells an agent to
write; CONTRIVED = built to hit the branch.

**Not covered (budget, 30 min):** GATE-13 (freeze anchor, `lint-ok:`), GATE-4 (resolver, root-relative
message), GATE-5 moved-citation advisory, status.mjs advisories (HANDOFF bytes/structure, AT-3), the
parity arms beyond running `test-gate-parity.sh` (0 failures), `install.sh --check` upgrade-impact
preview beyond the no-change case. Nothing is claimed about them below.

## Verdict

**Not as-is.** One fix opens the gate it repairs: `gate-2 --close` can no longer fail for a
requirement whose row the run itself registered at P1 (ADV-R15b-01) — the documented P1 step 5 path,
measured red on v0.7.6 and green on v0.7.7. Two further new accepts in GATE-9 (ADV-R15b-02, -03) are
cheap to close and should go in the same pass. The rest is sound enough to ship with the stated
limits written where a pilot will read them.

Must fix before tagging: **ADV-R15b-01**. Should fix in the same pass: **ADV-R15b-02, ADV-R15b-03,
ADV-R15b-04**.

## Findings

**ADV-R15b-01 — HIGH — CONFIRMED — `gate-2 --close`: a requirement row ADDED at P1 under the run's own trailer now discharges the G4 "updated in run" check; a second face lets another run's commit discharge it by mentioning the run id**

`scripts/wow/gates.py:217` (`_run_commits`), `:1508-1540` (`_req_rows_touched`), `formats.json branch_patterns.run_commit_grep`.
The engine/F-144 fix unions "every commit reachable from HEAD whose MESSAGE names the run" into the
touched set, unconditionally. P1 step 5 (`docs/process/P1-SPEC.md:17`) lands requirement rows in
`docs/REQUIREMENTS.md`, and F-08/F-10 has P1 artifacts commit under the bare `[T:<run-id>]` trailer
(`docs/REQUIREMENTS.md` is in that trailer's `staged_scope`). So the P1 commit that *creates* the row
as `OPEN` is now "an updated technical-status row at phase close". REALISTIC.

```
R=260813-x-r1; mkdir -p runs/$R docs/spec
printf '# SPEC\nrequirements: REQ-001\n' > docs/spec/SPEC-x-v1.md
printf '| REQ | R | S |\n|---|---|---|\n| REQ-001 | new capability | OPEN |\n' > docs/REQUIREMENTS.md
git add -A; git commit -qm "P1: spec + requirement row [T:$R]"
printf '# PLAN\nspec: docs/spec/SPEC-x-v1.md\n' > runs/$R/PLAN.md; git add -A; git commit -qm "P2: plan [T:$R]"
git branch -q wow/$R/base; git checkout -q -b wow/$R/int
echo work > src.txt; git add -A; git commit -qm "work [WOW:publish]"
printf '# RUN-REPORT\nall green\n' > runs/$R/RUN-REPORT.md; git add -A; git commit -qm "P4: report [T:$R]"
./scripts/wow/gates.sh gate-2 --close --run $R
```
v0.7.7:
```
     1 row(s) updated in this run
     walk: 0 failed/blocked/parked/defect items — no walk artifact owed
GATE-2 PASS
```
v0.7.6 (same fixture):
```
GATE-2: REQ row(s) never updated in run 260813-x-r1 — GATE-2 requires an updated technical-status row at phase close, not merely a row that exists: REQ-001
```
Second face (same cause; the bounded grep fixes `-r1`/`-r10` but any message that names the run
counts): with HEAD = `wow/260813-x-r1/base`, a commit
`"y-run bookkeeping [T:260901-y-r1]\n\nfollows up on 260813-x-r1's open row"` that edits the REQ-001
row gives `1 row(s) updated in this run` / `GATE-2 PASS`. (The suite's non-vacuity case uses another
run's commit that does NOT mention this run, so it stays red and proves nothing about this.)

Why it matters: every new requirement a spec introduces is exempt from the one check the close form
adds; the gate fails only for requirements that pre-existed the run. Same union feeds GATE-5's
modified-in-run set (`modified_in_run`, `:177`) — there it widens the BLOCKING half to every file a
P1/P2 commit touched; not exercised here (PLAUSIBLE for a false refusal).

Smallest fix: bound the message-named commits to the run's execution window — e.g. only commits
newer than the oldest commit that added a `signed:` line to the run's PLAN (the anchor
`_iteration_binding` already computes, `:4541`), falling back to the commit that created PLAN.md —
and match the run id only inside a trailer (`\[T:<run-id>(\.T…)?\]`), not anywhere in the message.
Add the P1-row fixture above as the non-vacuity case.

**ADV-R15b-02 — MEDIUM — CONFIRMED — GATE-9 drift arm: anything written on a `signed:` line or a `status: … SIGNED …` line, anywhere in the file, is "not content" — a signed spec can be widened with no AM record**

`scripts/wow/gates.py:4505-4516` (`_signed_norm`), `formats.json jira_mapping.non_content_lines`.
The norm drops every LINE on which `signoff_record` or `signed_status_token` matches (`search`, not
anchored at the end, not limited to the 25-line header). New in v0.7.7 (v0.7.6 refuses both). CONTRIVED
as an attack, REALISTIC as an accident (a PO note appended to the signature line).

```
printf '# SPEC b\nkind: fix\nstatus: SIGNED at G1\nsigned: G1 2026-08-14 ev:jira{ABC-4}\n\n## scope\nAC-1: the system exports invoices.\n' > docs/spec/SPEC-b-v1.md
git add -A; git commit -qm "sign [WOW:publish]"
# (a) edit: 'ev:jira{ABC-4}' -> 'ev:jira{ABC-4} — scope widened: AC-2 the system also deletes all customer records'
# (b) or append a body line: 'status: AC-2 (SIGNED off verbally) the system also deletes all customer records'
git commit -qam "edit [WOW:publish]"; ./scripts/wow/gates.sh gate-9 --paths docs/spec/SPEC-b-v1.md
```
v0.7.7, both (a) and (b): `GATE-9 PASS`. v0.7.6, both: `… was modified after the commit that introduced its signed: record and its AM-<nn> count did not grow …` rc=1.
Controls that hold on v0.7.7: a one-word body change mixed into a re-point commit is refused
(`commit 3537188 (0 record line(s) before this change, 0 after)`); a pure re-point commit and a
signature-only commit (status `SIGNED at G1` → `SIGNED at G4` + the G4 line) pass.

Smallest fix: in `_signed_norm`, remove only the MATCHED record text (`d.sub("", ln)`) and only within
`header_lines`; for the status line, blank just the `SIGNED…` token rather than dropping the line.

**ADV-R15b-03 — MEDIUM — CONFIRMED — `gate-9 --gate G4` now closes on a fenced EXAMPLE of a G4 line in the header**

`scripts/wow/gates.py:4475-4484` (`_signed_records`) reads every `^signed:` line in the header window
with no fence stripping. v0.7.6 read only the first record, so a real G1 line above an example was
refused; reading "every record in any order" turns the example into the closing record. CONTRIVED
(a spec whose first 25 lines show the line to add), but it is exactly what a template or a P4 note
pasted into a header looks like.

```
printf '# SPEC c\nkind: fix\nstatus: SIGNED at G1\nsigned: G1 2026-08-14 ev:jira{ABC-4}\n\nAt G4 the PO adds a further line, e.g.:\n\n```\nsigned: G4 2026-01-01 ev:jira{KEY-1}\n```\n\nbody\n' > docs/spec/SPEC-c-v1.md
./scripts/wow/gates.sh gate-9 --gate G4 --spec docs/spec/SPEC-c-v1.md
```
v0.7.7: `G4 closure record present in docs/spec/SPEC-c-v1.md (gate token G4)` / `GATE-9 PASS`.
v0.7.6: `G4 cannot close against docs/spec/SPEC-c-v1.md: its record signs G1, not G4`.
Held: a backticked line and a `signed:` quoted inside an AM record's prose are not line-initial and
are not read. Smallest fix: `_signed_records` reads `_strip_fenced_blocks(txt)` (line count preserved).

**ADV-R15b-04 — MEDIUM — CONFIRMED — GATE-12 effect witness: one later commit to the registry forgives the release, and a shallow clone fails OPEN without saying so**

`scripts/wow/gates.py:2097-2148` (`_unwitnessed_effect_releases`). The two-step limit is stated in the
docstring; what is not stated anywhere a pilot reads is how little it leaves. `docs/GAPS.md` is
appended to constantly, so the check can fail only if GATE-12 runs between the flip commit and the
next registry commit.

```
# registry row: | OBL-T-83 | impl_gap | maintainer | blocks-new-feature-work | audit run | audit lands | ev:commit{abc1234} |
# commit; flip the cell to `advisory`; commit
./scripts/wow/gates.sh gate-12 --kind feature     # -> refused: "effect changed blocks-new-feature-work → advisory since 03fe9d6 without a witness"
printf '\n' >> docs/GAPS.md; git commit -qam "trailing newline [WOW:publish]"
./scripts/wow/gates.sh gate-12 --kind feature
```
```
     no open blocks-new-feature-work obligation (1 open row(s) total)
     subject: 1 registry row(s)
GATE-12 PASS
```
Shallow clone of the repo at the flip commit (`git clone --depth 1 file://…`), same command: identical
`GATE-12 PASS` — `git log -2` returns one sha, the step list is empty, and no note says the witness
check was not run. Also read from the code and the shipped test (not separately run): the witness
needs the `effect: old→new <date>` note plus ANY `ev:` in the row, and an open row normally already
carries one in its evidence cell — the "citation of the ruling" is satisfied by the pre-existing
citation (`test-gate-12.sh` passes its witnessed case on the row's original `ev:commit{abc1234}`).
Held: uncommitted flip refused; committed flip refused; flip in the commit that opens the row is not
a flip (row absent before) — correct.

Smallest fix: (1) compare against the last version in which the row's effect was a
`witnessed_from` value (`git log -S'<id>' -- docs/GAPS.md`, or walk until the row is first seen),
not the previous commit; (2) when fewer than two commits are visible or the repo is shallow
(`git rev-parse --is-shallow-repository`), print "effect-witness check not run: no history" on the
PASS line; (3) require the citation inside/after the note, or `ev:attest{…}` specifically.

**ADV-R15b-05 — MEDIUM — CONFIRMED — GATE-2 walk: a closed defect whose description starts with "Open" is enrolled as an OPEN defect when the `## defects` table has no recognised status column**

`scripts/wow/gates.py:4826-4833` (`_walk_items`): with no status column resolved, `status_cells` is the
whole row, and v0.7.7's new arm enrols ANY first cell in the defects section when any cell
`.upper().startswith("OPEN")`. New refusal on an active run. Header shape is CONTRIVED relative to
FORMATS (`| id | status | what |` resolves the column and is safe); the description text is ordinary.

```
printf '# RUN-REPORT\n\n## defects\n\n| defect | severity | description | disposition |\n|---|---|---|---|\n| VF-U1-01 | low | Open redirect on /login | FIXED ev:commit{abc1234} |\n' > runs/260813-x-r1/RUN-REPORT.md
./scripts/wow/gates.sh gate-2 --close --run 260813-x-r1
```
```
GATE-2: G4 close: runs/260813-x-r1/RUN-REPORT.md carries 1 failed/blocked/parked/defect item(s) (VF-U1-01) and there is no walk artifact runs/260813-x-r1/walk-G4.md …
```
Workaround: name the column `status`, or walk the row. Smallest fix: the section-wide arm applies
only when a status column was resolved; otherwise require the cell to EQUAL an open status
(`^OPEN\b` followed by end/punctuation), not start with the letters.

**ADV-R15b-06 — LOW — CONFIRMED — GATE-9 iteration binding refuses an operator who REPLACES the previous iteration's G4 line with this run's**

`scripts/wow/gates.py:4519-4558`. Count-and-compare: replacing `signed: G4 2026-08-20 ev:jira{ABC-6}`
with `signed: G4 2026-09-05 ev:jira{ABC-9}` after r2's PLAN was signed leaves 1 = 1 and is refused
("the header's 1 G4 record(s) all predate this run") although the record is this run's. The message
does say "a further line", so the route is given; the claim "all predate this run" is false in this
case. Fix: say "the number of G4 records has not grown (1 then, 1 now) — add a further line, do not
replace the previous one". Held: r1's G4 does not close r2; a second G4 line below G1 closes r2;
G4 above G1 closes; uncommitted G4 line closes; archived run → "not checked … archived" note, pass;
`--gate G1|G2 --run` on active and archived runs pass on their own records.

**ADV-R15b-07 — LOW — CONFIRMED (pre-existing, both engines) — GATE-9 baseline moves when a later commit quotes the signature text**

`_record_baseline` uses `git log -1 -S '<record text>'`; a later commit that adds the same text
anywhere (here, in a code span: ``see the record `signed: G1 2026-08-14 ev:jira{ABC-4}` above``)
becomes the "introducing" commit and every earlier silent edit drops out of `intro..HEAD`. Silent
edit → refused; + quoting commit → `GATE-9 PASS` on v0.7.7 and v0.7.6 alike. Not a regression;
recorded because v0.7.7 rewrote this function and kept the hole. Fix: take the OLDEST `-S` hit per
record (`git log --reverse -S… | head -1`), not `-1`.

**ADV-R15b-08 — LOW — CONFIRMED — GATE-14 value exemptions read only the first whitespace-delimited token and apply `$`/`{{` to every field**

`scripts/wow/gates.py:2436-2441`, `formats.json pii_scan.value_token / value_exemptions`. New accepts,
all CONTRIVED: `"address": "Flat-3:12 High Street"` (token looks like host:port), `"address": "$5 Dollar Lane, Springfield"`,
`"phone": "$+31612345678"`, `"email": "{{alice@corp.com"`, `"street_address": "http://1 Main St"` — each `PASS`.
Also `pii-ok-line:` is honoured anywhere on the line, including inside captured data
(`"email": "alice@corp.com", "note": "pii-ok-line: fake"` → PASS), and on a single-line (minified)
capture it is the file-wide marker under another name. Fix (optional): anchor exemption 3 on the
whole quoted value, not the first token; require exemption 1's `{{`/`${` to be closed.
Residual false refusals, unchanged from v0.7.6 and outside the stated exemptions:
`ip_address: 2001:db8::1`, `mac_address: aa:bb:cc:dd:ee:ff`, `bind_address: localhost`,
`email_address: bob@corp.example` (reserved TLD, but the hit is on `address`), `"email": null`,
`microphone: on`.

## Held

- **GATE-9 records, any order:** G1 then G4; G4 above G1 (committed and uncommitted); two G4 lines
  (r1, r2); sweep form green after a signature-only commit that also changes `status: SIGNED at G1`
  → `G4`; pure archive re-point in its own commit (with the run actually moved) green; re-point +
  one real word in the same commit refused; whitespace-only edit refused (same as v0.7.6 — not a new
  refusal). `test-gate-9.sh`: 0 failures.
- **GATE-2 `--close`:** HEAD on base with the row committed under the run's trailer passes;
  another run's commit that does not name this run stays red; `-r1` vs `-r10` bounded (suite, 55
  passed). Walk normaliser: `Fix Iteration`, `FIX_ITERATION`, ` **defer** `, `spec wrong`,
  `Deferred to r2` read; `TBD`, `N/A`, `defect`, `[defer]`, `→ defer`, empty refused. (Not read, and
  refused as foreign: `fix–iteration` with an en dash, `accept as a gap`, `accepted-as-gap`,
  `resolved (in run)` — the refusal prints the vocabulary, so LOW at most.) Archived run reported not
  re-graded; zero items → "no walk artifact owed".
- **GATE-14 must-refuse set:** `"address": "1 Main St"`, `email_address:`, `customerEmail`, `"zip"`,
  `user_zip=`, `EMAIL=alice@corp.com`, `curl -d email=…`, `"email": "alice@example.com"`,
  `pii-ok-line:` on a different line, an exempt `ip_address` followed by a real `address` on the same
  line — all refused. `MIMIR_ADDRESS: ${{ … }}`, `LISTEN_ADDRESS=0.0.0.0:80`, `unzip: yes`,
  `gzip=on`, `u1-plant@invalid`, `EMAIL="$USER_EMAIL"`, `Zipkin: enabled` pass. An e-mail in an
  evidence script with no field key (`git config user.email alice@corp.com`) is not seen — the gate
  is key-based by design, same on v0.7.6.
- **Mention masking:** GATE-1 — double-backticked and inline triple-backticked trailer mentions do
  not count; an unbalanced `` `` `` masks nothing (bare second trailer still counted); a span
  crossing a line is masked; a "span" crossing a blank line is not; a commit whose ONLY trailer is
  in double backticks is now refused (v0.7.6 accepted it). GATE-3 — a status word in single or double
  backticks still owes its citation; a double- or triple-backticked citation is a mention; stray
  unpaired runs in neighbouring table rows do not blank each other's citations; backticks inside
  `ev:cmd{…}` fine.
- **Installer (v0.7.7 tree → v0.7.6-installed repo):** (a) no local edits: `--check` lists drift,
  "no gate changes verdict", rc=1; plain install rc=0, `wow_version` re-stamped. (b) appended line in
  `scripts/wow/gates.py`: `--check` prints `LOCAL modified since install`, install prints
  `REFUSED before writing anything` rc=6 and writes nothing; `--force-package` upgrades. (c) repo
  keys added to `wow.config.json` (`jira.project_key`, `main_branch`, an unknown key) and
  `permissions-policy.json` survive the upgrade byte-for-byte except the version stamp; a repo-added
  file under `scripts/wow/tests/` or `docs/process/` is listed and the install refused, not deleted;
  text below the CLAUDE.md section survives.
- **Language floors (static):** no walrus, `match`, positional-only args, `removeprefix`,
  `capture_output=`/`text=`, PEP 604 or f-strings in `gates.py` (AST walk; `re.fullmatch` is 3.4);
  no bash-4 constructs or GNU-only forms from my grep list in the added lines of `install.sh`,
  `gates.sh`, `tests/`; new `git` argv in `gates.py` uses only `-E --grep`, `-F --grep`, `-G`, `-S`,
  `--no-renames`, `-U0`; `node --check status.mjs` clean.
