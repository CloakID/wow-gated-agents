# Disposition of this folder (v0.7.8, 2026-12-05)

The files here are review ADV-R21's own model and its candidate fix, committed unverified in v0.7.7 (audit cycle 3, 6.9). They are superseded and kept as history.

- **The model** is replaced by `scripts/wow/tests/model-gate-12.py`, which runs in the suite: row states (readable, struck, unreadable, absent), five versions, the real function compared in process, pinned classes.
- **The candidate fix** (a witnessed release gone back on is dropped, and going back on an unwitnessed one restores the list as it stood) was measured as a PORT of its rule in an analysis script — the diff here was not applied — against that model as its spec stood before the ruling, beside today's rule and a no-cancel rule, every path of up to five versions. With the row always readable and open it refused 13,699,072 paths that are in order when a return cancels, refused 1,720,320 at a blocking value the row properly held, and still passed 3,833,856 paths of the limit it was written to close (the note deleted first, then the return). It is **not adopted**.
- **The rule question** it answered — does a return to a blocking value cancel a witnessed release — is ruled by the PO (2026-12-05): it does. The limit that ruling accepts (ADV-R19-01) is counted by the model as its class D4.
