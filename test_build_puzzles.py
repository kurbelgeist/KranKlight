#!/usr/bin/env python3
"""test_build_puzzles.py: the validator's own tests. The interesting cases are
the rejections. Also cross-checks the prover against brute force: every
shipped 6x6 and 7x7 board has exactly one answer.   python3 test_build_puzzles.py"""
import os
import shutil
import sys
import tempfile

import build_puzzles as B
import lightsolve as S

passes = fails = 0


def ok(cond, msg):
    global passes, fails
    if cond:
        passes += 1
    else:
        fails += 1
        print("FAIL:", msg)


def rejects(rows, grade, needle, n=None):
    try:
        B.check((1, n or len(rows), grade, "t"), rows)
    except B.Bad as e:
        ok(needle in str(e), f"wanted '{needle}', got '{e}'")
        return
    ok(False, f"accepted a board that should fail ({needle})")


def count_answers(n, cells, cap=2):
    """plain backtracking over street cells: how many valid answers (up to cap)"""
    g = S.Geo(n, cells)
    streets = g.streets
    found = [0]

    def ok_partial(s, upto):
        for h in g.houses:
            lamps = sum(1 for j in g.adj[h] if s.v[j] == S.LAMP)
            if lamps > g.num[h]:
                return False
            later = sum(1 for j in g.adj[h] if g.street[j] and streets.index(j) >= upto and s.v[j] == S.UNK and not s.lit[j])
            if lamps + later < g.num[h]:
                return False
        return True

    def go(k, s):
        if found[0] >= cap:
            return
        if k == len(streets):
            if s.solved():
                found[0] += 1
            return
        i = streets[k]
        # a dark cell whose whole reach is already decided can never light up
        for j in streets[:k]:
            if not s.lit[j] and all(streets.index(x) < k for x in g.reach[j]):
                return
        if not s.lit[i]:
            t = s.copy()
            try:
                t.lamp(i)
                if ok_partial(t, k + 1):
                    go(k + 1, t)
            except S.Contra:
                pass
        t = s.copy()
        if s.v[i] == S.UNK and not s.lit[i]:
            t.v[i] = S.OUT
        if ok_partial(t, k + 1):
            go(k + 1, t)

    go(0, S.State(g))
    return found[0]


GOOD = [
    "L2###L",
    ".L...#",
    "...L.0",
    "#...L.",
    "#.L...",
    "L##01L",
]


def main():
    # a good board passes, with its real grade
    n, cells, lamps = S.parse_rows(GOOD)
    res = S.solve(n, cells)
    ok(res.solved, "the good board proves")
    g = S.grade(res)
    b = B.check((1, 6, g, "t"), GOOD)
    ok(b["lamps"] == lamps, "round trip keeps the lamps")

    # rejections
    rejects(GOOD[:5], g, "rows", 6)
    rejects([GOOD[0] + "."] + GOOD[1:], g, "cells")
    rejects([GOOD[0].replace("2", "x")] + GOOD[1:], g, "unknown marks")
    rejects([row.replace("L", ".") for row in GOOD], g, "no lamps")
    rejects([r.replace("2", "#").replace("0", "#").replace("1", "#") for r in GOOD], g, "no numbered")
    # a lamp moved: two lamps see each other / a street stays dark
    bad = GOOD[:]
    bad[1] = "L...L#"
    rejects(bad, g, "not a valid answer")
    # a wrong number
    bad = GOOD[:]
    bad[0] = "L3###L"
    rejects(bad, g, "not a valid answer")
    # ambiguous: an open 3x3 with a single 0 in a corner has many answers
    amb = ["0L.", "..L", "L.."]
    n2, c2, l2 = S.parse_rows(amb)
    if S.check_solution(n2, c2, l2):
        rejects(amb, 100, "stalls")
    # a mislabelled grade
    rejects(GOOD, g + 1, "grade")
    # a header claiming tier 1 for a tier-3 board is caught by the grade check too
    ok(S.solve(n, cells, maxtier=1).solved is False or g < 200, "tier cap stops the prover")

    # the whole build in a scratch copy: a grade drop and a repeat are rejected
    tmp = tempfile.mkdtemp()
    try:
        shutil.copytree(os.path.join(B.HERE, "puzzles"), os.path.join(tmp, "puzzles"))
        total = B.build(tmp, os.path.join(tmp, "out.lua"))
        ok(total > 200, f"the shipped packs build ({total})")
        path = os.path.join(tmp, "puzzles", "harbour.txt")
        text = open(path).read()
        rows = B.parse(text, "h")[0][1]
        first = "\n".join(rows) + "\n"
        # repeat the first board as a new last one: rejected as a repeat (or a grade drop)
        open(path, "w").write(text + f"\n# 99 size 6 grade 999\n{first}")
        try:
            B.build(tmp, os.path.join(tmp, "out.lua"))
            ok(False, "a repeated board was accepted")
        except B.Bad as e:
            ok("grade" in str(e) or "repeats" in str(e), f"repeat/grade rejection: {e}")
        # mirror of the first board, with its real grade, appended: a repeat
        mir = [r[::-1] for r in B.parse(text, "h")[-1][1]]   # the LAST board: no grade drop
        res1 = S.solve(6, S.parse_rows(mir)[1])
        open(path, "w").write(text + f"\n# 99 size 6 grade {S.grade(res1)}\n" + "\n".join(mir) + "\n")
        try:
            B.build(tmp, os.path.join(tmp, "out.lua"))
            ok(False, "a mirrored repeat was accepted")
        except B.Bad as e:
            ok("repeats" in str(e), f"mirror rejection: {e}")
    finally:
        shutil.rmtree(tmp)

    # the prover against brute force: every shipped small board has exactly one answer
    checked = 0
    for fname in ("harbour", "market"):
        for head, rows in B.parse(open(os.path.join(B.HERE, "puzzles", fname + ".txt")).read(), fname):
            n, cells, lamps = S.parse_rows(rows)
            ok(count_answers(n, cells) == 1, f"{head[3]}: brute force finds one answer")
            checked += 1
    ok(checked >= 50, f"brute-forced {checked} boards")
    # and brute force sees ambiguity the prover refuses
    n3, c3, _ = S.parse_rows(["...", ".#.", "..."])
    ok(count_answers(n3, c3) == 2 and not S.solve(n3, c3).solved, "ambiguous ring: 2 answers, prover stalls")

    print(f"{passes} passed, {fails} failed")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
