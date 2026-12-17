#!/usr/bin/env python3
"""lightsolve.py: a Light Up (Akari) prover restricted to human deductions.

A board is a string of n*n cells, row-major: '.' an open street cell, '#' a
house with no number, '0'..'4' a house with a number (exactly that many lamps
stand orthogonally next to it). A lamp lights its own cell and every street
cell along its row and column up to the next house. Every street cell must be
lit, and no lamp may light another.

The prover works on street cells that are UNKNOWN, LAMP or OUT, cheapest
tier first, to a fixpoint:

  tier 1  SIGHT   a cell a lamp already lights is out
          COUNT   a house with exactly as many free neighbours as lamps still
                  owed takes them all; a house owed nothing rules the rest out
          ONLY    a dark cell that only one free cell can still light: lamp
  tier 2  LOOK    a lamp here would leave a house short of room, or leave some
                  dark cell with nothing left that could light it: out
  tier 3  TRY     assume a lamp (or no lamp) here, run tier 1 to its fixpoint;
                  a contradiction proves the opposite

Every step is sound, so a finished run proves the board unique and that no
guess is needed. The lamp order of the proof is the hint order.
"""
from dataclasses import dataclass, field

UNK, LAMP, OUT = 0, 1, 2


class Contra(Exception):
    pass


@dataclass
class Result:
    solved: bool
    lamps: list            # bool per cell (street cells only)
    order: list = field(default_factory=list)   # (cell, tier) per lamp, proof order
    steps: int = 0         # deductions made (lamps and outs)
    maxtier: int = 0
    tiers: dict = field(default_factory=dict)   # tier -> count of deductions


def is_wall(ch):
    return ch != "." and ch != "L"


class Geo:
    """Board geometry: runs (sight lines) and neighbours, computed once."""

    def __init__(self, n, cells):
        self.n = n
        self.cells = cells
        N = n * n
        self.street = [not is_wall(cells[i]) for i in range(N)]
        self.num = [int(cells[i]) if cells[i] in "01234" else -1 for i in range(N)]
        self.adj = []
        for i in range(N):
            r, c = divmod(i, n)
            a = []
            if r > 0: a.append(i - n)
            if r < n - 1: a.append(i + n)
            if c > 0: a.append(i - 1)
            if c < n - 1: a.append(i + 1)
            self.adj.append(a)
        # sight[i]: every street cell i sees (its row run and column run, i excluded)
        self.rowrun = [None] * N
        self.colrun = [None] * N
        for r in range(n):
            c = 0
            while c < n:
                i = r * n + c
                if not self.street[i]:
                    c += 1
                    continue
                run = []
                while c < n and self.street[r * n + c]:
                    run.append(r * n + c)
                    c += 1
                for j in run:
                    self.rowrun[j] = run
        for c in range(n):
            r = 0
            while r < n:
                i = r * n + c
                if not self.street[i]:
                    r += 1
                    continue
                run = []
                while r < n and self.street[r * n + c]:
                    run.append(r * n + c)
                    r += 1
                for j in run:
                    self.colrun[j] = run
        self.sight = [None] * N
        self.reach = [None] * N   # cells that could light i: i itself and all it sees
        for i in range(N):
            if self.street[i]:
                s = set(self.rowrun[i]) | set(self.colrun[i])
                self.reach[i] = sorted(s)
                s.discard(i)
                self.sight[i] = sorted(s)
        self.houses = [i for i in range(N) if self.num[i] >= 0]
        self.streets = [i for i in range(N) if self.street[i]]


class State:
    def __init__(self, geo):
        self.g = geo
        self.v = [UNK] * (geo.n * geo.n)
        self.lit = [0] * (geo.n * geo.n)

    def copy(self):
        s = State.__new__(State)
        s.g, s.v, s.lit = self.g, self.v[:], self.lit[:]
        return s

    def lamp(self, i):
        g = self.g
        if self.v[i] == LAMP:
            return False
        if self.v[i] == OUT or self.lit[i]:
            raise Contra()
        self.v[i] = LAMP
        self.lit[i] += 1
        for j in g.sight[i]:
            if self.v[j] == LAMP:
                raise Contra()
            self.lit[j] += 1
        return True

    def out(self, i):
        if self.v[i] == OUT:
            return False
        if self.v[i] == LAMP:
            raise Contra()
        self.v[i] = OUT
        return True

    def free(self, i):
        return self.v[i] == UNK and not self.lit[i]

    def solved(self):
        g = self.g
        for i in g.streets:
            if not self.lit[i]:
                return False
        for h in g.houses:
            if sum(1 for j in g.adj[h] if self.v[j] == LAMP) != g.num[h]:
                return False
        return True


def tier1(s, log=None, tier=1):
    """SIGHT, COUNT and ONLY to a fixpoint. Returns the number of deductions.
    Raises Contra on a contradiction."""
    g = s.g
    made = 0
    changed = True
    while changed:
        changed = False
        # SIGHT: lit unknown cells are out (bookkeeping, not counted as a step)
        for i in g.streets:
            if s.v[i] == UNK and s.lit[i]:
                s.v[i] = OUT
        # COUNT
        for h in g.houses:
            lamps = 0
            free = []
            for j in g.adj[h]:
                if not g.street[j]:
                    continue
                if s.v[j] == LAMP:
                    lamps += 1
                elif s.free(j):
                    free.append(j)
            need = g.num[h] - lamps
            if need < 0 or need > len(free):
                raise Contra()
            if free and need == 0:
                for j in free:
                    s.out(j)
                    made += 1
                    if log is not None: log.append((j, OUT, tier))
                changed = True
            elif free and need == len(free):
                for j in free:
                    if s.free(j):
                        s.lamp(j)
                        made += 1
                        if log is not None: log.append((j, LAMP, tier))
                changed = True
        # ONLY
        for i in g.streets:
            if s.lit[i]:
                continue
            cand = [j for j in g.reach[i] if s.free(j)]
            if not cand:
                raise Contra()
            if len(cand) == 1:
                s.lamp(cand[0])
                made += 1
                if log is not None: log.append((cand[0], LAMP, tier))
                changed = True
    return made


def look_kills(s, x):
    """Tier 2 LOOK: would a lamp at x directly leave a house short of room or
    a dark cell with no possible light? (no propagation)"""
    g = s.g
    lights = set(g.sight[x]) | {x}
    gone = {j for j in lights if s.v[j] == UNK}   # these could no longer take a lamp
    for h in g.houses:
        lamps = 0
        free = 0
        near_x = False
        for j in g.adj[h]:
            if not g.street[j]:
                continue
            if j == x:
                near_x = True
            elif s.v[j] == LAMP:
                lamps += 1
            elif s.free(j) and j not in gone:
                free += 1
        need = g.num[h] - lamps - (1 if near_x else 0)
        if need < 0 or need > free:
            return True
    for i in g.streets:
        if s.lit[i] or i in lights:
            continue
        if not any(s.free(j) and j not in gone for j in g.reach[i]):
            return True
    return False


def solve(n, cells, maxtier=3):
    g = Geo(n, cells)
    s = State(g)
    log = []
    tiers = {}
    try:
        while True:
            k = len(log)
            tier1(s, log, 1)
            if s.solved():
                break
            progressed = False
            if maxtier >= 2:
                for x in g.streets:
                    if s.free(x) and look_kills(s, x):
                        s.out(x)
                        log.append((x, OUT, 2))
                        progressed = True
                        break
            if not progressed and maxtier >= 3:
                for x in g.streets:
                    if not s.free(x):
                        continue
                    for val in (LAMP, OUT):
                        t = s.copy()
                        try:
                            (t.lamp if val == LAMP else t.out)(x)
                            tier1(t)
                        except Contra:
                            if val == LAMP:
                                s.out(x)
                                log.append((x, OUT, 3))
                            else:
                                s.lamp(x)
                                log.append((x, LAMP, 3))
                            progressed = True
                            break
                    if progressed:
                        break
            if not progressed and len(log) == k:
                break
    except Contra:
        return Result(False, [v == LAMP for v in s.v])
    for _, _, t in log:
        tiers[t] = tiers.get(t, 0) + 1
    order = [(c, t) for c, v, t in log if v == LAMP]
    # lamps placed implicitly never happen: every lamp is logged
    return Result(s.solved(), [v == LAMP for v in s.v], order, len(log), max(tiers) if tiers else 0, tiers)


def check_solution(n, cells, lamps):
    """lamps: set of cells. True if it is a valid answer."""
    g = Geo(n, cells)
    s = State(g)
    try:
        for i in lamps:
            if not g.street[i]:
                return False
            s.lamp(i)
    except Contra:
        return False
    return s.solved()


def grade(res):
    """tier first, then how much of the higher-tier work it needed"""
    t2 = res.tiers.get(2, 0)
    t3 = res.tiers.get(3, 0)
    return res.maxtier * 100 + min(99, t2 * 3 + t3 * 9)


def parse_rows(rows):
    """rows of '.', 'L', '#', '0'-'4' -> (n, cells string with L as '.', lamp set)"""
    n = len(rows)
    cells, lamps = [], set()
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == "L":
                lamps.add(r * n + c)
                cells.append(".")
            else:
                cells.append(ch)
    return n, "".join(cells), lamps


if __name__ == "__main__":
    demo = [
        "..1....",
        ".......",
        "#..2..#",
        "...#...",
        "#..0..#",
        ".......",
        "....1..",
    ]
    n, cells, _ = parse_rows(demo)
    r = solve(n, cells)
    print(r.solved, r.maxtier, r.tiers, grade(r))
