# GATE-12 effect-witness walk — model and parked attempts (input to v0.7.8, UNVERIFIED)

Kept in git because OBL-PKG-38's entry condition names them (audit cycle 3, §6.9). **Nothing here is installed, run by the suite, or verified by the maintainer.** The files carry a `.txt` suffix so that no tool treats them as part of the package.

- `m.py.txt`, `en.py.txt`, `fid.py.txt`, `g.py.txt` — the model review ADV-R21 wrote: every path of one registry row over up to five versions, three effect values and sixteen note sets, with a fidelity check of the model against the real loop and an enumeration of the properties (no green without a note for the release that stands; every printed remedy works in one step; every named step is real). Paths inside them are placeholders (`<here>`, `<scratch>`); they do not run as they stand.
- `d22-attempt2-walk.diff.txt` — the second attempt at D22 (a ruling the row went back on is dropped from the check), as a diff of the function against the walk that ships. Refused by ADV-R21-01 (HIGH): the printed remedy releases the row green.
- `adv-r21-candidate-fix.diff.txt` — ADV-R21's four-line candidate on top of that attempt (an undo restores what was owed when the release was made). The reviewer reports it satisfies the properties in the model; that claim has not been reproduced.

What v0.7.8 owes before any edit to the walk (OBL-PKG-38; audit cycle 3, action C5): the model in the suite, with ROW states (readable, unreadable, absent, struck) and not only effect values; today's limits pinned as expected outputs against the walk that ships; then the decision, by model, whether "a return cancels a release" survives at all.
