#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""GATE-12 effect-witness walk: exhaustive model (OBL-PKG-38).

Run by test-gate-12.sh. Three parts, in this order:

1. FIDELITY. A pure model of the walk is compared with the real function
   (gates.py `_unwitnessed_effect_releases`, called in process over an
   in-memory registry history) on every path of one row over up to three
   registry versions and on a fixed pseudo-random sample of longer ones.
2. PROPERTIES, enumerated over the model for every path of up to five versions:
     P1  no green without the note of each exact step that stands
     P2  every remedy a refusal prints works in one step
     P3  every step a refusal names is a real step of the path
     P4  no refusal of a version that is in order
   The PO ruled on 2026-12-05 that a return to a blocking value cancels a
   release, witnessed or not. The spec is that answer; the other answer is
   kept beside it only to COUNT the limit the ruling accepts (class D4,
   ADV-R19-01), pinned so that it cannot grow or shrink unseen.
3. PINS. The classes of paths that break a property are compared with the
   table EXPECTED below. A class that appears, disappears or changes size
   fails the suite, so a change to the walk has to change this table in the
   same commit, with the reason.

A version of the row is one of 53 states:
  R  readable and open: effect F|I|A and any of the 16 sets of witness notes
  S  struck (discharged id), effect F|I|A
  U  unreadable (a stray pipe mis-cells the row)
  X  absent (the row is not in that version)
F = blocks-new-feature-work, I = blocks-install, A = advisory.

Not in the model, by construction: note dates (two identical notes are one),
the citation's form, more than one row, the baseline and depth cap, shallow
clones. Those are covered, where they are covered, by test-gate-12.sh.

usage: model-gate-12.py <path to gates.py> [--print] [--depth N]
"""
import importlib.util
import os
import re
import sys

sys.dont_write_bytecode = True          # loading gates.py must leave no file behind

LONG = {"F": "blocks-new-feature-work", "I": "blocks-install", "A": "advisory"}
INV = dict((v, k) for k, v in LONG.items())
BLK = ("F", "I")
PAIRS = [("F", "A"), ("F", "I"), ("I", "A"), ("I", "F")]
NOTESETS = [frozenset(p for b, p in enumerate(PAIRS) if m >> b & 1) for m in range(16)]
NONE = frozenset()
STATES = ([("R", v, ns) for v in "FIA" for ns in NOTESETS]
          + [("S", v, NONE) for v in "FIA"] + [("U", None, NONE), ("X", None, NONE)])
HDR = ("| id | tag | owner | effect | successor | discharge | ev |\n"
       "|---|---|---|---|---|---|---|\n")
ROW = "| %s | impl_gap | maintainer | %s | audit run | audit lands | %s |%s\n"


def note(a, b):
    return 'effect: %s→%s 2026-12-01 ev:attest{PO: "ruling" @2026-12-01}' % (LONG[a], LONG[b])


def text(s):
    """The registry file for one state of the row."""
    k, v, ns = s
    if k == "X":
        return HDR
    ev = " ".join(["ev:commit{abc1234}"] + [note(a, b) for a, b in sorted(ns)])
    if k == "U":
        return HDR + ROW % ("OBL-T-90", LONG["A"], ev, " stray |")
    return HDR + ROW % ("~~OBL-T-90~~" if k == "S" else "OBL-T-90", LONG[v], ev, "")


def fmt(path):
    out = []
    for k, v, ns in path:
        if k == "R":
            out.append("%s{%s}" % (v, ",".join(a + b for a, b in sorted(ns))))
        elif k == "S":
            out.append("S:" + v)
        else:
            out.append(k)
    return " > ".join(out)


def parse(s):
    out = []
    for tok in s.split(">"):
        tok = tok.strip()
        if tok in ("U", "X"):
            out.append((tok, None, NONE))
        elif tok.startswith("S:"):
            out.append(("S", tok[2], NONE))
        else:
            out.append(("R", tok[0], frozenset((x[0], x[1]) for x in tok[2:-1].split(",") if x)))
    return out


# ---------------------------------------------------------------- the model
def step(kept, i, a, b):
    """One step of the walk that ships, between two versions in which the row
    is OPEN and readable: a (index i) and the next such one, b. A version in
    which the row is struck, unreadable or absent lies between them unseen -
    it carries a."""
    assert a[0] == "R" and b[0] == "R"
    o, e = a[1], b[1]
    if o == e:
        return kept
    for j, r in enumerate(kept):
        if r[0] == e:
            return kept[:j]               # back at a value it left
    if o in BLK:
        return kept + ((o, e, i),)        # a release
    return kept


def owed(kept, last, pres, po, i=0):
    """What the walk refuses the last version for: None, a release (old, new,
    index), or ("DEL", value, index) - an open blocking row that is gone.
    pres = the last version in which the row was present, po = the last in
    which it was open and readable (index i). A row that is gone is graded as
    the row it carries; one that is struck, or was struck when it went, is
    not graded; an unreadable one is refused by the row schema, not here."""
    if last[0] == "U" or pres is None or pres[0] != "R":
        return None
    for r in kept:
        if (r[0], r[1]) not in po[2]:
            return r
    if last[0] == "X" and po[1] in BLK:
        return ("DEL", po[1], i)
    return None


def owed_all(kept, po):
    """Every release the row still owes a note for, in order: the refusal
    names the first and lists the rest."""
    return tuple((r[0], r[1]) for r in kept if (r[0], r[1]) not in po[2])


def walk(path):
    kept, pi, pres = (), None, None
    for i, s in enumerate(path):
        if s[0] in "UX":
            continue
        pres = s
        if s[0] == "S":
            continue
        if pi is not None:
            kept = step(kept, pi, path[pi], s)
        pi = i
    r = owed(kept, path[-1], pres, None if pi is None else path[pi], pi)
    return r if r is None or r[0] == "DEL" else r + (owed_all(kept, path[pi])[1:],)


def label(i, path, wt, base=False):
    """What the refusal calls version i: its short sha, HEAD when the last
    version is an uncommitted edit of it, or the rule commit's parent."""
    if base:
        return "fffffff~1" if i == 0 else SHAS[i - 1][:7]
    if wt and i == len(path) - 2 and text(path[-1]) != text(path[-2]):
        return "HEAD"
    return SHAS[i][:7]


SHAS = ["%07x" % (i + 1) + "0" * 33 for i in range(260)]


# ------------------------------------------------- the real loop, in process
def load(pyfile):
    spec = importlib.util.spec_from_file_location("gates_under_model", pyfile)
    g = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(g)
    return g


RULE, DECOY = "f" * 40, "e" * 40
LAST_NOTES = []


def real(g, path, wt, base=False, texts=None):
    """g._unwitnessed_effect_releases() over an in-memory history, one registry
    commit per version; with wt the last version is in the worktree only.
    Without base the rule arrives in the root commit (empty baseline); with
    base the FIRST version is the registry as committed just before the rule
    arrived. The stand-in for git answers only the calls the walk is expected
    to make, with the file and range it is expected to name."""
    txts = list(texts) if texts is not None else [text(s) for s in path]
    basetxt = ""
    if base:
        basetxt, txts = txts[0], txts[1:]
    committed = txts[:-1] if wt else txts
    shas = SHAS[:len(committed)]
    rel = g.F["gap_row"]["file"]

    def show(ref):
        if ref == "HEAD":
            return committed[-1]
        if ref in shas:
            return committed[shas.index(ref)]
        if ref.endswith("~1"):
            if ref[:-2] == RULE:
                return basetxt
            if ref[:-2] in shas:
                k = shas.index(ref[:-2])
                return committed[k - 1] if k else basetxt
        return ""

    def git(*a, **kw):
        if a[0] == "show":
            ref, _sep, f = a[1].partition(":")
            assert f == rel, a
            return show(ref)
        if a[0] == "log" and "-S" in a:
            assert "--" in a, a
            return DECOY + "\n" + RULE + "\n"   # newest first: the rule arrived in the OLDEST
        if a[0] == "log":
            assert a[-2:] == ("--", rel), a
            want = (RULE + "~1..HEAD") if base else "HEAD"
            assert a[-3] == want or len(shas) > g.F["gap_row"]["effect_witness_depth"], a
            return "\n".join(reversed(shas)) + "\n"
        if a[0] == "rev-parse" and "--is-shallow-repository" in a:
            return "false\n"
        if a[0] == "rev-parse" and a[-1] == "HEAD:" + rel:
            return "0" * 40 + "\n"                 # the registry is tracked, whatever it holds
        if a[0] == "rev-parse":
            return (RULE + "\n") if base and a[-1].startswith(RULE + "~1") else ""
        raise AssertionError(a)
    og, orr = g.git, g.read
    g.git, g.read = git, (lambda p: txts[-1])
    try:
        out, notes = g._unwitnessed_effect_releases()
    finally:
        g.git, g.read = og, orr
    LAST_NOTES[:] = notes
    if not out:
        return None
    assert len(out) == 1, out
    m = re.search(r"it was open with effect (\S+) at (\S+)\. An open blocking row", out[0])
    if m:
        return ("DEL", INV[m.group(1)], m.group(2))
    m = re.search(r"effect changed (\S+) \u2192 (\S+) since (\S+) without a witness", out[0])
    r = re.search(r"otherwise restore the cell to (\S+)", out[0])
    q = re.search(r"`effect: (\S+)\u2192(\S+) <YYYY-MM-DD>`", out[0])
    also = out[0].split("ALSO OWED by this row", 1)
    rest = tuple((INV[x], INV[y]) for x, y in
                 re.findall(r"`effect: (\S+)\u2192(\S+) <YYYY-MM-DD>`", also[1])) if len(also) > 1 else ()
    return (INV[m.group(1)], INV[m.group(2)], m.group(3),
            INV[r.group(1)], (INV[q.group(1)], INV[q.group(2)]), "put it back first" in out[0], rest)


def model_refusal(path, wt, base=False):
    r = walk(path)
    if r is None:
        return None
    o, n, i = r[:3]
    if o == "DEL":
        assert path[-1][0] == "X" and path[i][0] == "R" and path[i][1] == n, fmt(path)
        return ("DEL", n, label(i, path, wt, base))
    # P3: the named step is a real step of the path - the row stood open at
    # <old> in the version named and at <new> in the next one in which it is
    # open and readable - and both printed remedies name it (restore to <old>; note
    # <old>-><new>). In the model this holds by construction; its content is
    # the comparison with what the real refusal prints, made on every path of
    # the fidelity check.
    nxt = next(s for s in path[i + 1:] if s[0] == "R")
    assert path[i][0] == "R" and path[i][1] == o and nxt[1] == n, fmt(path)
    return (o, n, label(i, path, wt, base), o, (o, n), path[-1][0] == "X", r[3])


class Lcg(object):
    def __init__(self, seed):
        self.x = seed

    def below(self, n):
        self.x = (self.x * 6364136223846793005 + 1442695040888963407) % (1 << 64)
        return (self.x >> 33) % n


def fidelity(g, sample):
    n = bad = 0
    first = []

    def chk(path, wt, base=False):
        rr, mm = real(g, path, wt, base), model_refusal(path, wt, base)
        if rr != mm and len(first) < 5:
            first.append("%s%s real=%r model=%r" % (fmt(path), " (worktree)" if wt else
                                                    " (first version = baseline)" if base else "", rr, mm))
        return rr != mm
    for a in STATES:
        n += 1
        bad += chk([a], False)
        for b in STATES:
            for wt, base in ((False, False), (True, False), (False, True)):
                n += 1
                bad += chk([a, b], wt, base)
                for c in STATES:
                    n += 1
                    bad += chk([a, b, c], wt, base)
    rnd = Lcg(21)
    for _ in range(sample):
        path = [STATES[rnd.below(len(STATES))] for _ in range(4 + rnd.below(3))]
        n += 1
        bad += chk(path, rnd.below(2) == 1)
    return n, bad, first


# ----------------------------------------------------------- the properties
G0 = (None, (), ())                       # the spec's state before the first version


def reach(route, ns):
    """Is the route witnessed step by step? `route` is the values the cell took,
    in order, since the open row last stood at route[0]. Every step that
    leaves a blocking value owes the note of THAT step (old, new) - a chain of
    notes through a value the cell never took, or a note from the first value
    straight to the last, is not a witness. A step off advisory is free."""
    return all(a not in BLK or (a, b) in ns for a, b in zip(route, route[1:]))


def _routes(routes, v, cancel):
    """The routes after the cell takes the value v: the row standing at g
    again closes g's route; a value already on a route cuts the route back to
    it (the cell went out and came back - what stands is the way to there);
    any other value is one more step. The two readings of the spec differ in
    ONE thing, the rule question above: with `cancel`, a return to a
    held value also drops every value that joined after it (their rulings are
    gone back on and owe nothing); without it they keep their routes, and the
    way back from each owes its notes."""
    routes = list(routes)
    if cancel:
        for i, (g, _r) in enumerate(routes):
            if g == v:
                del routes[i + 1:]
                break
    out = []
    for g, r in routes:
        if v == g:
            r = (g,)
        elif v in r:
            r = r[:r.index(v) + 1]
        else:
            r = r + (v,)
        out.append((g, r))
    return out


def _breach(last, pres, routes, cancel):
    if last[0] == "R":
        if any(not reach(r, last[2]) for _g, r in _routes(routes, last[1], cancel)):
            return "green at a value the row reached by a step with no note of its own"
    elif last[0] == "X" and pres is not None and pres[0] == "R":
        if pres[1] in BLK:
            return "green after the open blocking row was deleted"
        if any(not reach(r, pres[2]) for _g, r in routes):
            return "green after an open row that was not in order was deleted"
    return None


def verdict(last, G):
    """(breach if a return does NOT cancel a witnessed release, breach if it does)."""
    return _breach(last, G[0], G[1], False), _breach(last, G[0], G[2], True)


D4_GREEN = "a breach only if a return does not cancel a witnessed release"


def p1(last, G):
    """The SPEC, stated on the path alone and never on a verdict of the walk,
    so it does not depend on the rule it judges. G = (the last version in
    which the row was present, routes, routes): one route for every blocking
    value the open, readable row has stood at so far (see held), holding the
    values the cell took since - kept twice, once for each answer to the one
    rule question the PO ruled on (see _routes). A version in which the row
    is struck, unreadable or absent carries the last open one: it adds no
    step.

    A readable open version is in order when every route is witnessed step by
    step by the notes of that version (see reach). A deleted row is graded as
    the row it carries: deleting an open blocking row is a breach, and so is
    deleting an open row that was itself not in order. A struck row is not
    graded; an unreadable one is refused by the row schema, not by this walk.

    Returns None (in order) or (kind, name). "P1": a breach under the ruled
    answer - the walk must refuse it. "D4": in order under the ruled answer
    and a breach only under the other one - the limit the ruling accepts
    (ADV-R19-01), counted so that it cannot grow or shrink unseen. P4: the
    walk refuses a version that is in order under the ruled answer."""
    s, c = verdict(last, G)
    if c:
        return ("P1", c)
    if s:
        return ("D4", D4_GREEN)
    return None


def holds(G, v):
    """Has the open row stood at the blocking value v (either answer)?"""
    return any(g == v for g, _r in G[1]) or any(g == v for g, _r in G[2])


def held(G, last, nxt=None):
    """G after version `last`. The routes take the cell's value in every
    version in which the row is open and readable; a struck version carries
    the last open one, as an unreadable or absent one does.

    Under the RULED answer (a return cancels) a blocking value joins when the
    open row STANDS at it, in order or not: the block was in force (the
    installer and the deriver read the cell as it stands), so the step that
    leaves it owes its own note, and a return to an earlier value drops it
    (ADV-R23-03 - an earlier form kept out a value held while the row was out
    of order, and called the walk's correct refusal of
    `F{} > A{} > I{} > A{FA}` a false one). Under the other answer, kept only
    to size the limit of the ruling, a value joins when the row stands at it
    in order: there a return cancels nothing, so going back from a value held
    without its witness has to stay a plain restore."""
    if last[0] in "UX":
        return G
    if last[0] == "S":
        return (last, G[1], G[2])
    out = []
    for routes, cancel in ((G[1], False), (G[2], True)):
        new = _routes(routes, last[1], cancel)
        if (last[1] in BLK and not any(g == last[1] for g, _r in new)
                and (cancel or _breach(last, G[0], routes, cancel) is None)):
            new.append((last[1], (last[1],)))
        out.append(tuple(new))
    return (last, tuple(sorted(out[0])), out[1])


def pairs(kept):
    return tuple((r[0], r[1], 0) for r in kept)


def enumerate_paths(depth):
    stats = {}                            # (class, states) -> [paths, shortest, example]

    def rec(cls, flags, cnt, d, path):
        key = (cls, "R" + "".join(sorted(flags)))
        if key not in stats:
            stats[key] = [0, d, fmt(path)]
        stats[key][0] += cnt

    def judge(tag, flags, cnt, d, path, kept, l2, G, o, n):
        """l2 = the open, readable version a printed remedy produces."""
        ow = owed(kept, l2, l2, l2)
        if ow is not None and (ow[0], ow[1]) == (o, n):
            rec("P2 %s: the same release is still owed" % tag, flags, cnt, d, path)
        elif ow is not None:
            rec("P2 %s: refused again, for another release" % tag, flags, cnt, d, path)
        elif p1(l2, G):
            k = p1(l2, G)
            rec("P2 %s: ends green and breaks P1" % tag if k[0] == "P1" else
                "P2 %s: ends green, %s" % (tag, k[1]), flags, cnt, d, path)

    level = {}
    for s in STATES:
        fl = frozenset([s[0]]) - frozenset("R")
        level[(s, s if s[0] in "RS" else None, s if s[0] == "R" else None, (), G0, fl)] = [1, [s]]
    total = refusing = 0
    for d in range(1, depth + 1):
        nxt = {}
        for (last, pres, po, kept, G, fl), (cnt, path) in sorted(level.items(), key=lambda kv: (sum(len(x[2]) for x in kv[1][1]), fmt(kv[1][1]))):
            total += cnt
            ow = owed(kept, last, pres, po)
            c = p1(last, G)
            G2 = held(G, last)
            if ow is None:
                if c:
                    rec("%s %s" % (c[0], c[1] if c[0] == "P1" else "green: " + c[1]), fl, cnt, d, path)
            else:
                refusing += cnt
                if c is None:
                    # two classes: the row stands at a blocking value it properly
                    # held before (nothing stands released - a false refusal),
                    # or any other version the spec finds in order
                    rec("P4 refused at a blocking value the row properly holds"
                        if last[0] == "R" and holds(G, last[1]) else
                        "P4 refused at another version that is in order", fl, cnt, d, path)
                elif c[0] == "D4":
                    rec("P4 refused at a version only the other answer calls a breach", fl, cnt, d, path)
                if ow[0] == "DEL":
                    # the one remedy: put the row back as it stood
                    judge("put the row back", fl, cnt, d, path + [po], kept, po, G2, None, None)
                else:
                    o, n = ow[0], ow[1]
                    v, ns = po[1], po[2]
                    gone = "" if last[0] == "R" else "the row put back, "
                    # remedy 1: write the note the refusal prints (in the row
                    # as it stands, or in the row put back)
                    # (the one it names and every other it lists)
                    l2 = ("R", v, ns | frozenset(owed_all(kept, po)))
                    judge(gone + "note", fl, cnt, d, path + [l2], kept, l2, G if last[0] == "R" else G2, o, n)
                    # remedy 2: restore the cell, as one more version
                    l2 = ("R", o, ns)
                    if v == o:
                        rec("P2 %srestore: the cell already holds the value" % gone, fl, cnt, d, path)
                    else:
                        judge(gone + "restore", fl, cnt, d, path + [l2], pairs(step(kept, 0, po, l2)), l2, G2, o, n)
            if d == depth:
                continue
            for nv in STATES:
                fl2 = fl | (frozenset([nv[0]]) - frozenset("R"))
                if nv[0] == "S":
                    k2, p2, o2 = kept, nv, po
                elif nv[0] == "R":
                    k2 = pairs(step(kept, 0, po, nv)) if po is not None else kept
                    p2 = o2 = nv
                    ow2 = owed(k2, nv, nv, nv)
                    if ow2 is not None and nv[1] != ow2[0]:
                        # remedy 2 again, when the refused version is an uncommitted
                        # edit: the restore REPLACES it
                        l2 = ("R", ow2[0], nv[2])
                        judge("restore in the worktree", fl2, cnt, d + 1, path + [nv, l2],
                              pairs(step(kept, 0, po, l2)) if po is not None else kept, l2, G2, ow2[0], ow2[1])
                else:
                    k2, p2, o2 = kept, pres, po
                key = (nv, p2, o2, k2, G2, fl2)
                if key in nxt:
                    nxt[key][0] += cnt
                else:
                    nxt[key] = [cnt, path + [nv]]
        level = nxt
    return total, refusing, stats


# ------------------------------------------------------------------ the pins
# (class, states on the path besides R) -> (paths of up to DEPTH versions, shortest)
DEPTH = 5
EXPECTED = {
    ('D4 green: a breach only if a return does not cancel a witnessed release', 'R'): (17532928, 3),   # F{} > I{FI} > F{}
    ('D4 green: a breach only if a return does not cancel a witnessed release', 'RS'): (2881536, 4),   # F{} > I{FI} > S:A > F{}
    ('D4 green: a breach only if a return does not cancel a witnessed release', 'RSU'): (73728, 5),   # F{} > I{FI} > S:A > U > F{}
    ('D4 green: a breach only if a return does not cancel a witnessed release', 'RSX'): (73728, 5),   # F{} > I{FI} > S:A > X > F{}
    ('D4 green: a breach only if a return does not cancel a witnessed release', 'RU'): (935936, 4),   # F{} > I{FI} > U > F{}
    ('D4 green: a breach only if a return does not cancel a witnessed release', 'RUX'): (24576, 5),   # F{} > I{FI} > U > X > F{}
    ('D4 green: a breach only if a return does not cancel a witnessed release', 'RX'): (952320, 4),   # F{} > I{FI} > X > F{}
    ('P2 note: ends green, a breach only if a return does not cancel a witnessed release', 'R'): (1982464, 4),   # F{} > I{FI} > F{} > A{} > A{FA}
    ('P2 note: ends green, a breach only if a return does not cancel a witnessed release', 'RS'): (196608, 5),   # F{} > I{FI} > F{} > S:A > A{} > A{FA}
    ('P2 note: ends green, a breach only if a return does not cancel a witnessed release', 'RU'): (65536, 5),   # F{} > I{FI} > F{} > U > A{} > A{FA}
    ('P2 note: ends green, a breach only if a return does not cancel a witnessed release', 'RX'): (65536, 5),   # F{} > I{FI} > F{} > X > A{} > A{FA}
    ('P2 put the row back: ends green, a breach only if a return does not cancel a witnessed release', 'RSX'): (18432, 5),   # F{} > I{FI} > S:A > F{} > X > F{}
    ('P2 put the row back: ends green, a breach only if a return does not cancel a witnessed release', 'RUX'): (8192, 5),   # F{} > I{FI} > F{} > U > X > F{}
    ('P2 put the row back: ends green, a breach only if a return does not cancel a witnessed release', 'RX'): (223232, 4),   # F{} > I{FI} > F{} > X > F{}
    ('P2 restore in the worktree: ends green, a breach only if a return does not cancel a witnessed release', 'R'): (15550464, 3),   # F{} > I{FI} > I{} > F{}
    ('P2 restore in the worktree: ends green, a breach only if a return does not cancel a witnessed release', 'RS'): (2684928, 4),   # F{} > I{FI} > S:A > I{} > F{}
    ('P2 restore in the worktree: ends green, a breach only if a return does not cancel a witnessed release', 'RSU'): (73728, 5),   # F{} > I{FI} > S:A > U > I{} > F{}
    ('P2 restore in the worktree: ends green, a breach only if a return does not cancel a witnessed release', 'RSX'): (73728, 5),   # F{} > I{FI} > S:A > X > I{} > F{}
    ('P2 restore in the worktree: ends green, a breach only if a return does not cancel a witnessed release', 'RU'): (870400, 4),   # F{} > I{FI} > U > I{} > F{}
    ('P2 restore in the worktree: ends green, a breach only if a return does not cancel a witnessed release', 'RUX'): (24576, 5),   # F{} > I{FI} > U > X > I{} > F{}
    ('P2 restore in the worktree: ends green, a breach only if a return does not cancel a witnessed release', 'RX'): (870400, 4),   # F{} > I{FI} > X > I{} > F{}
    ('P2 restore: ends green, a breach only if a return does not cancel a witnessed release', 'R'): (15550464, 3),   # F{} > I{FI} > A{} > F{}
    ('P2 restore: ends green, a breach only if a return does not cancel a witnessed release', 'RS'): (2684928, 4),   # F{} > I{FI} > S:A > A{} > F{}
    ('P2 restore: ends green, a breach only if a return does not cancel a witnessed release', 'RSU'): (73728, 5),   # F{} > I{FI} > S:A > U > A{} > F{}
    ('P2 restore: ends green, a breach only if a return does not cancel a witnessed release', 'RSX'): (73728, 5),   # F{} > I{FI} > S:A > X > A{} > F{}
    ('P2 restore: ends green, a breach only if a return does not cancel a witnessed release', 'RU'): (870400, 4),   # F{} > I{FI} > U > A{} > F{}
    ('P2 restore: ends green, a breach only if a return does not cancel a witnessed release', 'RUX'): (24576, 5),   # F{} > I{FI} > U > X > A{} > F{}
    ('P2 restore: ends green, a breach only if a return does not cancel a witnessed release', 'RX'): (870400, 4),   # F{} > I{FI} > X > A{} > F{}
    ('P2 the row put back, note: ends green, a breach only if a return does not cancel a witnessed release', 'RX'): (16384, 5),   # F{} > I{FI} > F{} > A{} > X > A{FA}
    ('P2 the row put back, restore: ends green, a breach only if a return does not cancel a witnessed release', 'RSX'): (18432, 5),   # F{} > I{FI} > S:A > A{} > X > F{}
    ('P2 the row put back, restore: ends green, a breach only if a return does not cancel a witnessed release', 'RUX'): (8192, 5),   # F{} > I{FI} > A{} > U > X > F{}
    ('P2 the row put back, restore: ends green, a breach only if a return does not cancel a witnessed release', 'RX'): (223232, 4),   # F{} > I{FI} > A{} > X > F{}
}
EXPECTED_TOTAL = (426237713, 145048384)

# Named paths: one line each, the model's verdict AND the real function's.
NAMED = [
    ("control: an unwitnessed release is refused", "F{} > A{}", False, "refused F>A"),
    ("control: the same release, uncommitted, is refused", "F{} > A{}", True, "refused F>A"),
    ("control: a witnessed release is green", "F{} > A{FA}", False, "green"),
    ("control: a restored row is green", "F{} > A{} > F{}", False, "green"),
    ("control: a release made through an UNREADABLE version is refused (audit cycle 3, 6.1)",
     "F{} > U > A{}", False, "refused F>A"),
    ("control: a row deleted and re-added advisory is refused", "F{} > X > A{}", False, "refused F>A"),
    ("control: a witnessed release made through an unreadable version is green", "F{} > U > A{FA}", False, "green"),
    ("control: a row struck and un-struck advisory is a release", "F{} > S:F > A{}", False, "refused F>A"),
    ("control: a row struck at another value and un-struck at its own is green", "F{} > S:A > F{}", False, "green"),
    ("control: a row that stands struck is not graded", "F{} > A{} > S:A", False, "green"),
    ("control: deleting an open blocking row is refused", "F{} > X", False, "refused: the row is gone"),
    ("control: deleting an open advisory row is green", "A{} > X", False, "green"),
    ("control: deleting a struck row is green", "F{} > S:F > X", False, "green"),
    ("control: deleting a row after an unwitnessed release is refused for the release",
     "F{} > A{} > X", False, "refused F>A"),
    ("PINNED LIMIT: a witnessed re-tier edited back needs no note (ADV-R19-01)",
     "I{} > F{IF} > I{IF}", False, "green"),
    ("control: a restore made through an unreadable version is green",
     "F{} > A{} > U > F{}", False, "green"),
    ("PINNED LIMIT: an earlier identical note covers a later identical release (the model has no dates)",
     "F{FA} > A{FA} > F{FA} > A{FA}", False, "green"),
]


def raw(rid, eff, ev="ev:commit{abc1234}"):
    return ROW % (rid, eff, ev, "")


F_, I_, A_ = LONG["F"], LONG["I"], LONG["A"]
CITE = 'ev:attest{PO: "ruling" @2026-12-01}'
# Shapes outside the model's alphabet: the REAL function's verdict, pinned.
RAW = [
    ("control: a struck twin of the row, listed after it, does not hide the release (ADV-R23-02)",
     [HDR + raw("OBL-T-90", F_), HDR + raw("OBL-T-90", A_) + raw("~~OBL-T-90~~", F_)], "refused", None),
    ("control: the same twins in the other order are refused as well",
     [HDR + raw("OBL-T-90", F_), HDR + raw("~~OBL-T-90~~", F_) + raw("OBL-T-90", A_)], "refused", None),
    ("control: of two OPEN twins the last is the row (no step: green)",
     [HDR + raw("OBL-T-90", F_), HDR + raw("OBL-T-90", A_) + raw("OBL-T-90", F_)], "green", None),
    ("PINNED LIMIT: of two OPEN rows with one id only the last listed is read - a release made on the other is not seen (ADV-R24-01, OBL-PKG-38)",
     [HDR + raw("OBL-T-90", F_) + raw("OBL-T-90", A_), HDR + raw("OBL-T-90", A_) + raw("OBL-T-90", A_)], "green", None),
    ("PINNED LIMIT: the same reading takes a reorder of two open rows with one id for a release (ADV-R24-01, OBL-PKG-38)",
     [HDR + raw("OBL-T-90", A_) + raw("OBL-T-90", F_), HDR + raw("OBL-T-90", F_) + raw("OBL-T-90", A_)], "refused", None),
    ("control: of two STRUCK twins the last is the row; un-struck at its value there is no step",
     [HDR + raw("OBL-T-90", F_), HDR + raw("~~OBL-T-90~~", A_) + raw("~~OBL-T-90~~", F_), HDR + raw("OBL-T-90", F_)], "green", None),
    ("control: a mis-celled twin listed after the row does not hide the release",
     [HDR + raw("OBL-T-90", F_), HDR + raw("OBL-T-90", A_) + ROW % ("OBL-T-90", A_, "ev:commit{abc1234}", " stray |")],
     "refused", None),
    ("control: a registry committed EMPTY deletes its open blocking row and is refused (ADV-R23-01)",
     [HDR + raw("OBL-T-90", F_), ""], "refused", None),
    ("control: an id rename is a deleted row and is refused",
     [HDR + raw("OBL-T-90", F_), HDR + raw("OBL-T-91", A_)], "refused", None),
    ("PINNED LIMIT: a scope change inside blocks-install is not a release",
     [HDR + raw("OBL-T-90", I_ + " (scope: one-repo)"), HDR + raw("OBL-T-90", I_ + " (scope: other-repo)")],
     "green", None),
    ("PINNED LIMIT: an escaped pipe inside the ruling's citation cuts the citation",
     [HDR + raw("OBL-T-90", F_), HDR + raw("OBL-T-90", A_, "ev:commit{abc1234} effect: %s\u2192%s 2026-12-01 "
                                           "ev:cmd{git log \\| wc -l => 3 @2026-12-01}" % (F_, A_))],
     "refused", None),
    ("PINNED LIMIT: an uncited note in an EARLIER cell hides the cited one (first match)",
     [HDR + raw("OBL-T-90", F_), HDR + "| OBL-T-90 | impl_gap | maintainer | %s | audit run | audit lands, effect: %s\u2192%s "
      "2026-12-01 | ev:commit{abc1234} effect: %s\u2192%s 2026-12-01 %s |\n" % (A_, F_, A_, F_, A_, CITE)], "refused", None),
    ("control: an uncited note followed in the same cell by the cited one is a witness",
     [HDR + raw("OBL-T-90", F_), HDR + raw("OBL-T-90", A_, "ev:commit{abc1234} effect: %s\u2192%s 2026-12-01 then "
                                           "effect: %s\u2192%s 2026-12-01 %s" % (F_, A_, F_, A_, CITE))],
     "green", None),
    ("control: a note with no date is not a witness",
     [HDR + raw("OBL-T-90", F_), HDR + raw("OBL-T-90", A_, "ev:commit{abc1234} effect: %s\u2192%s %s" % (F_, A_, CITE))],
     "refused", None),
    ("control: the cited, dated note in the same shape is a witness",
     [HDR + raw("OBL-T-90", F_), HDR + raw("OBL-T-90", A_, "ev:commit{abc1234} effect: %s\u2192%s 2026-12-01 %s" % (F_, A_, CITE))],
     "green", None),
    ("PINNED LIMIT: a release older than the newest 200 registry commits is not seen, and the verdict says so",
     [HDR + raw("OBL-T-90", F_)] + [HDR + raw("OBL-T-90", A_)] * 203, "green", "INCOMPLETE: only the newest 200"),
    ("control: the same release inside the newest 200 registry commits is refused",
     [HDR + raw("OBL-T-90", F_)] + [HDR + raw("OBL-T-90", A_)] * 150, "refused", None),
]


def main(argv):
    pyfile = argv[1]
    show = "--print" in argv
    depth = int(argv[argv.index("--depth") + 1]) if "--depth" in argv else DEPTH
    ok = fail = 0

    def say(good, msg):
        print("  %s %s" % ("ok  " if good else "FAIL", msg))
        return (1, 0) if good else (0, 1)
    g = load(pyfile)
    n, bad, first = fidelity(g, 3000)
    a, b = say(bad == 0, "model: the model and the real walk agree on %d paths "
               "(every path of 1-3 versions: committed, with the last one uncommitted, and with the first one as the baseline; a fixed sample of 4-6)%s"
               % (n, "" if not bad else " -- %d MISMATCH, first: %s" % (bad, "; ".join(first))))
    ok += a
    fail += b
    for lbl, p, wt, want in NAMED:
        path = parse(p)
        rr, mm = real(g, path, wt), model_refusal(path, wt)
        got = ("green" if rr is None else "refused: the row is gone" if rr[0] == "DEL"
               else "refused %s>%s" % (rr[0], rr[1]))
        a, b = say(rr == mm and got == want, "model: %s [%s] -> %s%s"
                   % (lbl, p, got, "" if rr == mm and got == want else " (pinned: %s; model %r)" % (want, mm)))
        ok += a
        fail += b
    for lbl, txts, want, wantnote in RAW:
        rr = real(g, None, False, texts=txts)
        got = "green" if rr is None else "refused"
        noted = wantnote is None or any(wantnote in x for x in LAST_NOTES)
        a, b = say(got == want and noted, "model: %s -> %s%s"
                   % (lbl, got, "" if got == want and noted else " (pinned: %s%s)"
                      % (want, "" if noted else ", with the note '%s'" % wantnote)))
        ok += a
        fail += b
    total, refusing, stats = enumerate_paths(depth)
    if show:
        print("TOTAL = (%d, %d)" % (total, refusing))
        for key in sorted(stats):
            print("    %r: (%d, %d),   # %s" % (key, stats[key][0], stats[key][1], stats[key][2]))
        return 0
    a, b = say((total, refusing) == EXPECTED_TOTAL,
               "model: %d paths of up to %d versions enumerated, %d refused (pinned: %r)"
               % (total, depth, refusing, EXPECTED_TOTAL))
    ok += a
    fail += b
    for key in sorted(set(stats) | set(EXPECTED)):
        got = (stats[key][0], stats[key][1]) if key in stats else None
        want = EXPECTED.get(key)
        ex = stats[key][2] if key in stats else "-"
        a, b = say(got == want, "model: PINNED %s; path states %s: %s (pinned %s), shortest e.g. %s"
                   % (key[0], key[1], got, want, ex))
        ok += a
        fail += b
    print("model: done (%d ok, %d failed)" % (ok, fail))
    return 1 if fail else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
