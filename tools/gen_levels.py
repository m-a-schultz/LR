#!/usr/bin/env python3
"""Level generator for Loot Rocket (authoring tool, not used by the game).

Builds levels as stacks of floors joined by ladders and diggable floor sections, with
bars, hills (ramps), alcoves, nurseries and guards dropped on free spots. It writes many
seeded candidates per level; tools/analyze.gd scores them and `pick` keeps the best.

  python3 tools/gen_levels.py cands <outdir> [seeds]     write candidate files
  python3 tools/gen_levels.py pick <analysis_out.txt> <outdir> [seeds]   copy winners into levels/

Hand-made levels (the doc teaching levels, and a few early levels in worlds 2 to 6) are
left alone; see HAND below.
"""
import os, random, re, sys

W = 20
GAP = 4
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

TITLES = {
    1: ["Up, Down, Out", "First Guard", "Swing Along", "Trapdoor Hill", "Bellflower Slope", "Chime Terraces",
        "Two Hunters", "Hollow Hill", "Spoil Heaps", "The Treasure Room", "Vault: Resonance", "Vault: Last Chime"],
    2: ["Hide and Slip", "Three Kinds", "Steep Steps", "Glow Gallery", "Lantern Walk", "Crystal Stairs",
        "Quiet Shift", "Deep Seam", "Echo Hall", "The Glow Hall", "Vault: Hush", "Vault: Core Light"],
    3: ["Warm Welcome", "The Door Keeper", "Nursery Rounds", "Canopy Walk", "Rope Bridge", "Hanging Gardens",
        "Under the Boughs", "Lantern Row", "The Elder Tree", "The Heartwood", "Vault: Hollow Trunk", "Vault: Seed Hall"],
    4: ["Low Tide", "Rising Water", "Sea Steps", "Terrace Run", "Salt Stairs", "Ebb and Flow",
        "Wet Floors", "Drowned Arch", "High Water", "The Tidal Hall", "Vault: Undertow", "Vault: Moon Pool"],
    5: ["Warning Shots", "Garden Gate", "Painted Screens", "Lattice Walk", "Reflecting Pool", "Scalloped Arches",
        "Blue Terrace", "Carved Panels", "The Long Gallery", "The Palace Treasury", "Vault: Bronze Court", "Vault: Silent Hall"],
    6: ["Bell Tower", "Step Up", "Shrine Row", "Temple Stairs", "Ringing Walls", "Offering Hall",
        "Inner Court", "Bell Chain", "The Great Stair", "The Great Altar", "Vault: Last Bell", "Vault: The Hollow Altar"],
}

# (n floors, guards [(floor, char)], bars, hills 's'/'h' string, alcoves, nursery, alt (ladder AND dig),
#  oneway connections (dig only), commons, specials, extras)
P = {}
def add(w, l, **k):
    P[(w, l)] = k

# World 1: beam only. Levels 1 and 2 are the doc's teaching puzzles (hand-made).
add(1, 3, n=3, guards=[], bars=1, hills="", oneway=1, commons=3, specials=1)
add(1, 4, n=3, guards=[(1, "T")], oneway=1, commons=2, specials=1)
add(1, 5, n=3, guards=[(1, "T")], hills="h", alt=1, commons=3, specials=1)
add(1, 6, n=4, guards=[(2, "T")], bars=1, hills="h", alt=1, oneway=1, commons=4, specials=1)
add(1, 7, n=4, guards=[(1, "T"), (3, "T")], bars=1, hills="h", alt=1, oneway=1, commons=4, specials=2)
add(1, 8, n=5, guards=[(2, "T"), (4, "T")], bars=2, hills="hh", alt=1, oneway=2, commons=5, specials=2)
add(1, 9, n=5, guards=[(1, "T"), (3, "T"), (4, "T")], bars=2, hills="hh", alt=1, oneway=2, commons=5, specials=2)
add(1, 10, n=6, guards=[(1, "T"), (2, "T"), (4, "T"), (5, "T")], bars=2, hills="hh", alt=1, oneway=2, commons=6, specials=2)
add(1, 11, n=6, guards=[(1, "T"), (2, "T"), (3, "T"), (4, "T"), (5, "T")], bars=3, hills="hh", alt=0, oneway=3, commons=8, specials=2)
add(1, 12, n=7, guards=[(1, "T"), (2, "T"), (3, "T"), (4, "T"), (5, "T"), (6, "T")], bars=3, hills="hhh", alt=0, oneway=4, commons=9, specials=2)

# World 2: alcoves and patrollers (levels 1 to 3 are hand-made).
add(2, 4, n=3, guards=[(1, "Q")], alcoves=1, bars=1, alt=1, commons=3, specials=1)
add(2, 5, n=4, guards=[(1, "Q"), (2, "T")], alcoves=1, hills="s", alt=1, oneway=1, commons=3, specials=1)
add(2, 6, n=4, guards=[(2, "Q"), (3, "Q")], alcoves=2, bars=1, alt=1, oneway=1, commons=4, specials=1)
add(2, 7, n=5, guards=[(1, "Q"), (3, "T"), (3, "Q")], alcoves=2, hills="s", bars=1, alt=1, oneway=1, commons=4, specials=2)
add(2, 8, n=5, guards=[(1, "Q"), (2, "Q"), (4, "T")], alcoves=2, hills="sh", bars=1, alt=1, oneway=2, commons=5, specials=2)
add(2, 9, n=5, guards=[(1, "Q"), (2, "T"), (3, "Q"), (4, "Q")], alcoves=3, hills="ss", bars=2, alt=1, oneway=2, commons=5, specials=2)
add(2, 10, n=6, guards=[(1, "Q"), (2, "Q"), (3, "T"), (4, "Q"), (5, "T")], alcoves=3, hills="ss", bars=2, alt=1, oneway=2, commons=6, specials=2)
add(2, 11, n=6, guards=[(1, "Q"), (2, "Q"), (3, "Q"), (4, "T"), (5, "Q")], alcoves=4, hills="ss", bars=3, oneway=3, commons=8, specials=2)
add(2, 12, n=7, guards=[(1, "Q"), (2, "Q"), (3, "T"), (4, "Q"), (5, "Q"), (6, "T")], alcoves=4, hills="sss", bars=3, oneway=4, commons=9, specials=2)

# World 3: enthrall (optional) and wardens (level 2 is the hand-made door level).
add(3, 1, n=2, guards=[(1, "T")], alt=1, commons=2, specials=1)
add(3, 3, n=3, guards=[(1, "G")], nursery=1, alt=1, commons=3, specials=1)
add(3, 4, n=4, guards=[(1, "G"), (2, "T")], nursery=1, bars=1, alt=1, commons=3, specials=1)
add(3, 5, n=4, guards=[(2, "G"), (3, "Q")], nursery=1, alcoves=1, hills="s", alt=1, oneway=1, commons=4, specials=1)
add(3, 6, n=5, guards=[(1, "G"), (3, "G"), (4, "T")], nursery=2, bars=1, alt=1, oneway=1, commons=4, specials=2)
add(3, 7, n=5, guards=[(1, "G"), (2, "Q"), (4, "G")], nursery=2, alcoves=1, hills="s", alt=1, oneway=1, commons=5, specials=2)
add(3, 8, n=5, guards=[(1, "G"), (2, "T"), (3, "G"), (4, "Q")], nursery=2, alcoves=1, bars=1, alt=1, oneway=2, commons=5, specials=2)
add(3, 9, n=6, guards=[(1, "G"), (2, "G"), (3, "T"), (4, "Q"), (5, "G")], nursery=3, alcoves=2, bars=2, alt=1, oneway=2, commons=6, specials=2)
add(3, 10, n=6, guards=[(1, "G"), (2, "Q"), (3, "G"), (4, "T"), (5, "G")], nursery=3, alcoves=2, hills="ss", bars=2, alt=1, oneway=2, commons=6, specials=2)
add(3, 11, n=6, guards=[(1, "G"), (2, "G"), (3, "G"), (4, "T"), (5, "Q")], nursery=3, alcoves=2, bars=3, oneway=3, commons=8, specials=2)
add(3, 12, n=7, guards=[(1, "G"), (2, "G"), (3, "T"), (4, "G"), (5, "Q"), (6, "G")], nursery=4, alcoves=3, hills="ss", bars=3, oneway=4, commons=9, specials=2)

# World 4: tides on the bottom rows (level 1 is hand-made).
T4 = dict(tide=(4, 18, 5))
add(4, 2, n=3, guards=[(1, "T")], alt=1, commons=3, specials=1, **T4)
add(4, 3, n=3, guards=[(1, "G")], nursery=1, alt=1, commons=3, specials=1, **T4)
add(4, 4, n=4, guards=[(1, "G"), (2, "T")], nursery=1, bars=1, alt=1, commons=4, specials=1, **T4)
add(4, 5, n=4, guards=[(2, "Q"), (3, "T")], alcoves=1, hills="h", alt=1, oneway=1, commons=4, specials=1, **T4)
add(4, 6, n=5, guards=[(1, "G"), (3, "T"), (4, "Q")], nursery=1, alcoves=1, bars=1, alt=1, oneway=1, commons=5, specials=2, **T4)
add(4, 7, n=5, guards=[(1, "Q"), (2, "G"), (4, "T")], nursery=1, alcoves=1, hills="sh", alt=1, oneway=1, commons=5, specials=2, **T4)
add(4, 8, n=5, guards=[(1, "G"), (2, "T"), (3, "Q"), (4, "G")], nursery=2, alcoves=1, bars=2, alt=1, oneway=2, commons=5, specials=2, **T4)
add(4, 9, n=6, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G"), (5, "T")], nursery=2, alcoves=2, hills="sh", bars=2, alt=1, oneway=2, commons=6, specials=2, **T4)
add(4, 10, n=6, guards=[(1, "Q"), (2, "G"), (3, "T"), (4, "G"), (5, "Q")], nursery=2, alcoves=2, hills="ss", bars=2, alt=1, oneway=2, commons=6, specials=2, **T4)
add(4, 11, n=6, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G"), (5, "Q")], nursery=2, alcoves=2, bars=3, oneway=3, commons=8, specials=2, **T4)
add(4, 12, n=7, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G"), (5, "T"), (6, "Q")], nursery=3, alcoves=3, hills="sh", bars=3, oneway=4, commons=9, specials=2, **T4)

# World 5: everything recombined, no new guard type (level 1 is hand-made).
add(5, 2, n=3, guards=[(1, "G")], nursery=1, hills="s", alt=1, commons=3, specials=1)
add(5, 3, n=4, guards=[(1, "G"), (2, "Q")], nursery=1, alcoves=1, bars=1, alt=1, commons=4, specials=1)
add(5, 4, n=4, guards=[(1, "Q"), (2, "T"), (3, "G")], nursery=1, alcoves=1, hills="sh", alt=1, oneway=1, commons=4, specials=1)
add(5, 5, n=5, guards=[(1, "G"), (2, "Q"), (4, "T")], nursery=1, alcoves=1, hills="sh", bars=1, alt=1, oneway=1, commons=5, specials=2)
add(5, 6, n=5, guards=[(1, "G"), (2, "T"), (3, "Q"), (4, "G")], nursery=2, alcoves=2, hills="ss", bars=1, alt=1, oneway=1, commons=5, specials=2)
add(5, 7, n=5, guards=[(1, "Q"), (2, "G"), (3, "T"), (4, "Q")], nursery=2, alcoves=2, hills="sh", bars=2, alt=1, oneway=2, commons=6, specials=2)
add(5, 8, n=6, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G"), (5, "Q")], nursery=2, alcoves=2, hills="sh", bars=2, alt=1, oneway=2, commons=6, specials=2)
add(5, 9, n=6, guards=[(1, "G"), (2, "Q"), (3, "T"), (3, "G"), (4, "Q"), (5, "T")], nursery=3, alcoves=2, hills="ssh", bars=2, alt=1, oneway=2, commons=7, specials=2)
add(5, 10, n=6, guards=[(1, "G"), (2, "Q"), (2, "T"), (3, "G"), (4, "Q"), (5, "T")], nursery=3, alcoves=3, hills="ssh", bars=2, alt=1, oneway=2, commons=7, specials=2)
add(5, 11, n=6, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G"), (5, "Q")], nursery=3, alcoves=3, hills="ssh", bars=3, oneway=3, commons=8, specials=2)
add(5, 12, n=7, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G"), (5, "Q"), (6, "T")], nursery=3, alcoves=3, hills="ssh", bars=3, oneway=4, commons=9, specials=2)

# World 6: alarm shrines and chains (levels 1 and 2 are hand-made).
T6 = dict(shrine=1)
add(6, 3, n=3, guards=[(1, "G")], nursery=1, alt=1, commons=3, specials=1, **T6)
add(6, 4, n=4, guards=[(1, "G"), (2, "Q")], nursery=1, alcoves=1, alt=1, commons=4, specials=1, **T6)
add(6, 5, n=4, guards=[(1, "Q"), (2, "G"), (3, "T")], nursery=1, alcoves=1, hills="s", alt=1, oneway=1, commons=4, specials=1, **T6)
add(6, 6, n=5, guards=[(1, "G"), (2, "T"), (3, "Q"), (4, "G")], nursery=2, alcoves=1, bars=1, alt=1, oneway=1, commons=5, specials=2, **T6)
add(6, 7, n=5, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G")], nursery=2, alcoves=2, hills="sh", alt=1, oneway=1, commons=5, specials=2, **T6)
add(6, 8, n=5, guards=[(1, "G"), (2, "Q"), (3, "G"), (3, "T"), (4, "Q")], nursery=2, alcoves=2, bars=2, alt=1, oneway=2, commons=6, specials=2, **T6)
add(6, 9, n=6, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G"), (5, "Q"), (5, "T")], nursery=3, alcoves=2, hills="ss", bars=2, alt=1, oneway=2, commons=6, specials=2, **T6)
add(6, 10, n=6, guards=[(1, "G"), (2, "Q"), (3, "T"), (3, "G"), (4, "Q"), (5, "G"), (5, "T")], nursery=3, alcoves=3, hills="ssh", bars=2, alt=1, oneway=2, commons=7, specials=2, **T6)
add(6, 11, n=6, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G"), (5, "Q")], nursery=3, alcoves=3, bars=3, oneway=3, commons=8, specials=2, **T6)
add(6, 12, n=7, guards=[(1, "G"), (2, "Q"), (3, "T"), (4, "G"), (5, "Q"), (6, "T")], nursery=4, alcoves=3, hills="ssh", bars=3, oneway=4, commons=9, specials=2, **T6)

HAND = {(1, 1), (1, 2), (2, 1), (2, 2), (2, 3), (3, 2), (4, 1), (5, 1), (6, 1), (6, 2)}


class Floor:
    def __init__(self):
        self.used = set()      # columns taken on the walking row


class B:
    def __init__(self, n):
        self.n = n
        self.wy = [2 + GAP * i for i in range(n)]
        self.fy = [y + 1 for y in self.wy]
        self.H = self.wy[-1] + 2
        self.g = [["."] * W for _ in range(self.H)]
        for y in range(self.H):
            self.g[y][W - 1] = "X"
        for i in range(n):
            for x in range(W):
                self.g[self.fy[i]][x] = "X"
        self.fl = [Floor() for _ in range(n)]
        self.pit = [set() for _ in range(n)]     # columns where the floor tile is open or diggable
        self.lad = []                            # (floor above, x)

    def free(self, i, x0, x1, pad=1):
        for x in range(x0 - pad, x1 + pad + 1):
            if x in self.fl[i].used:
                return False
        return x0 >= 1 and x1 <= W - 3

    def take(self, i, x0, x1, pad=0):
        for x in range(x0 - pad, x1 + pad + 1):
            self.fl[i].used.add(x)

    def pick(self, rng, i, width, lo=2, hi=17, pad=1, tries=60):
        for _ in range(tries):
            x0 = rng.randint(lo, hi - width + 1)
            if self.free(i, x0, x0 + width - 1, pad):
                return x0
        return None

    def put(self, i, x, ch, dy=0):
        self.g[self.wy[i] + dy][x] = ch
        self.fl[i].used.add(x)


def build(w, l, seed):
    p = P[(w, l)]
    rng = random.Random(w * 100000 + l * 1000 + seed)
    n = p["n"]
    b = B(n)
    # connections: ladders at alternating ends, dig sections elsewhere
    oneway = p.get("oneway", 0)
    alt = p.get("alt", 0)
    for i in range(n - 1):
        lx = 17 if i % 2 == 0 else 2
        dig_only = i < oneway
        has_ladder = not dig_only
        has_dig = dig_only or alt
        if has_ladder:
            for y in range(b.fy[i], b.wy[i + 1] + 1):
                b.g[y][lx] = "H"
            b.g[b.wy[i]][lx] = "H"
            b.take(i, lx, lx, 1)
            b.take(i + 1, lx, lx, 1)
        if has_dig:
            width = 3 if dig_only else 2
            for _ in range(2):
                x0 = b.pick(rng, i, width, 4, 15, 1)
                if x0 is not None:
                    break
            if x0 is None:
                x0 = 8
            for x in range(x0, x0 + width):
                b.g[b.fy[i]][x] = "#"
            b.take(i, x0 - 1, x0 + width, 0)
    # start and exit
    b.put(0, 1, "P")
    ex_floor = n - 1
    ex_x = b.pick(rng, ex_floor, 1, 3, 16, 1)
    if ex_x is None:
        ex_x = b.pick(rng, ex_floor, 1, 3, 16, 0)
    if ex_x is None:
        return None
    b.put(ex_floor, ex_x, "E")
    # specials
    spots = []
    sp_floors = [n - 1] if p["specials"] == 1 else [n - 1, max(1, n // 2)]
    for f in sp_floors:
        x = b.pick(rng, f, 1, 3, 16, 1)
        if x is None:
            x = b.pick(rng, f, 1, 3, 16, 0)
        if x is None:
            return None
        b.put(f, x, "*")
    # bars over pits
    for _ in range(p.get("bars", 0)):
        placed = False
        for _t in range(8):
            f = rng.randint(0, n - 2)
            x0 = b.pick(rng, f, 4, 3, 15, 0)
            if x0 is None:
                continue
            for x in range(x0, x0 + 4):
                b.g[b.fy[f]][x] = "."
                b.g[b.wy[f]][x] = "-"
            b.take(f, x0 - 1, x0 + 4, 0)
            placed = True
            break
    # hills
    for kind in p.get("hills", ""):
        for _t in range(8):
            f = rng.randint(1, n - 1) if n > 1 else 0
            wd = 2
            if kind == "s":
                total = wd + 2
            else:
                total = wd + 4
            x0 = b.pick(rng, f, total, 3, 17, 1)
            if x0 is None:
                continue
            y = b.wy[f]
            if kind == "s":
                b.g[y][x0] = "/"
                for x in range(x0 + 1, x0 + 1 + wd):
                    b.g[y][x] = "X"
                b.g[y][x0 + 1 + wd] = "\\"
                top = (x0 + 1, x0 + wd)
            else:
                b.g[y][x0] = "1"
                b.g[y][x0 + 1] = "2"
                for x in range(x0 + 2, x0 + 2 + wd):
                    b.g[y][x] = "X"
                b.g[y][x0 + 2 + wd] = "3"
                b.g[y][x0 + 3 + wd] = "4"
                top = (x0 + 2, x0 + 1 + wd)
            b.take(f, x0 - 1, x0 + total, 0)
            # a common piece on top of the hill
            if rng.random() < 0.7:
                b.g[y - 1][top[0]] = "$"
            break
    # guards, alcoves, nurseries
    nur_n = p.get("nursery", 0)
    placed_nurs = 0
    skipped = 0
    for (f, ch) in p.get("guards", []):
        x = b.pick(rng, f, 1, 4 if f > 0 else 8, 16, 1)
        if x is None:
            x = b.pick(rng, f, 1, 3 if f > 0 else 8, 16, 0)
        if x is None:
            skipped += 1
            if skipped > 1:
                return None
            continue
        b.put(f, x, ch)
        if ch == "G" and placed_nurs < nur_n:
            nx = None
            for dx in (-3, 3, -2, 2, -4, 4):
                cx = x + dx
                if 2 <= cx <= 16 and cx not in b.fl[f].used:
                    nx = cx
                    break
            if nx is not None:
                b.put(f, nx, "N")
                placed_nurs += 1
    for _ in range(p.get("alcoves", 0)):
        f = rng.randint(1, n - 1)
        x = b.pick(rng, f, 1, 2, 17, 1)
        if x is not None:
            b.put(f, x, "a")
    if p.get("shrine"):
        f = rng.randint(1, n - 1)
        x = b.pick(rng, f, 1, 3, 16, 1)
        if x is not None:
            b.put(f, x, "R")
    # commons
    c = 0
    guard = 0
    while c < p["commons"] and guard < 200:
        guard += 1
        f = rng.randint(0, n - 1)
        x = b.pick(rng, f, 1, 2, 17, 0)
        if x is None:
            continue
        b.put(f, x, "$")
        c += 1
    head = ["title: %s" % TITLES[w][l - 1], "par: 60"]
    if p.get("tide"):
        head.append("tide: %d %d %d" % p["tide"])
    if p.get("shrine"):
        head.append("shrine_radius: 9")
    rows = ["".join(r) for r in b.g]
    return "\n".join(head) + "\n---\n" + "\n".join(rows) + "\n"


def cand_list():
    return [(w, l) for (w, l) in sorted(P) if (w, l) not in HAND]


def cmd_cands(outdir, seeds):
    for s in range(seeds):
        d = os.path.join(outdir, "s%d" % s)
        os.makedirs(d, exist_ok=True)
        for (w, l) in cand_list():
            text = build(w, l, s)
            if text is None:
                continue
            with open(os.path.join(d, "w%d_%02d.txt" % (w, l)), "w") as f:
                f.write(text)


LINE = re.compile(r"^(w\d_\d\d)\s+.*?M:(\w+) O:(\w+) G:(\w+) / (\w+)\s+chokes:.*? chains:(\d+)\s+fast:([\d.]+)s par:(\d+)\s+d(\d+) t(\d+) m(-?[\d.]+) D([\d.]+) \[(.)\] ?(.*)$")


def cmd_pick(an_path, outdir, seeds):
    # The analyzer ran over the candidates in the order: seed, then cand_list().
    order = []
    for s in range(seeds):
        d = os.path.join(outdir, "s%d" % s)
        for (w, l) in cand_list():
            fp = os.path.join(d, "w%d_%02d.txt" % (w, l))
            if os.path.exists(fp):
                order.append((s, w, l, fp))
    lines = [m for m in (LINE.match(x.strip()) for x in open(an_path)) if m]
    assert len(lines) == len(order), (len(lines), len(order))
    best = {}
    for (s, w, l, fp), m in zip(order, lines):
        mcls, ocls, g1, g2, chains, fast, par, d, t, mg, D, tier, flags = m.groups()[1:]
        score = 0.0
        if mcls == "Fail":
            score += 10000
        score += 30 * flags.count(",") + (30 if flags.strip() else 0)
        if "UNSOLVABLE" in flags:
            score += 10000
        if ocls == "Ox":
            score += 5000
        if "guard class too high" in flags:
            score += 60
        if "guard post" in flags:
            score -= 10                    # a respawn warning is only a prompt, not a defect
        if l <= 10 and float(fast) < 3.0:
            score += 80                    # too trivial to be a level
        if g1 == "G4":
            score += 100
        if float(fast) <= 0.0:
            score += 8000                  # no route through the specials in one run
        key = (w, l)
        if key not in best or score < best[key][0]:
            best[key] = (score, fp, float(fast), int(float(par)), mcls, g1, g2)
    levels = os.path.join(ROOT, "levels")
    for (w, l), (score, fp, fast, par, mcls, g1, g2) in sorted(best.items()):
        text = open(fp).read()
        suggest = int(-(-(fast * 2.0 + 10.0) // 1))
        text = re.sub(r"^par: .*$", "par: %d" % max(suggest, 20), text, count=1, flags=re.M)
        with open(os.path.join(levels, "w%d_%02d.txt" % (w, l)), "w") as f:
            f.write(text)
        print("w%d_%02d  score %.0f  %s %s/%s  fast %.1f  par %d" % (w, l, score, mcls, g1, g2, fast, max(suggest, 20)))


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "cands":
        cmd_cands(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 8)
    elif cmd == "list":
        print(" ".join("%s/w%d_%02d.txt" % ("{d}", w, l) for (w, l) in cand_list()))
    elif cmd == "pick":
        cmd_pick(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) > 4 else 8)
