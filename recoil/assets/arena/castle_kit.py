"""Arena1's bouncy castle, rebuilt as a reusable kit.

The original arena (``assets/arena/bouncy_castle.glb``, built by
``blender/build_bouncy_castle.py``) is the layout every other map should read
as: one tall tower with a staircase and three flumes, a second tower with a
staircase and two flumes, a pillared hall, a gated back room, a ball-pit room,
two sunken pits, a field of bumper posts, hurdles, a hoop tunnel and a small
maze, all wrapped in bunting and striped pillars.

Everything here is authored once, in the original arena's coordinates, and the
other arenas use it verbatim: arenas 2..5 are the same castle with the same
furniture in the same places, and only the palette changes.  Materials are role
names ("main", "deep", "accent", ...) so each theme paints the castle in its
own colours.

Nothing in this module touches Blender: it is imported through
``arena_layout`` when a layout needs to be inspected.
"""

DECK = 0.562
PLAY_X_MIN = -8.06
PLAY_X_MAX = 8.06
PLAY_Z_MIN = -12.28
PLAY_Z_MAX = 4.08

# Fixed spawn markers / player start shared by every arena scene.
MARKERS = [
    (-7.0, 1.0), (-7.0, -5.0), (-5.5, -3.5), (-1.0, -11.0), (-1.0, -8.0),
    (0.5, -2.0), (2.0, -8.0), (3.5, -9.5), (5.0, 1.0), (6.5, -2.0),
]
PLAYER_START = (0.0, 2.0)

_group = 0


def _g():
    global _group
    _group += 1
    return _group


# ---------------------------------------------------------------------------
# spec helpers - one per kind of kit piece
# ---------------------------------------------------------------------------

def platform(out, key, x, z, sx, sz, h, m="main", trim="trim", walls=()):
    out.append({"role": "platform", "key": key, "x": x, "z": z, "sx": sx, "sz": sz,
                "h": h, "m": m, "trim": trim, "walls": list(walls)})


def run(out, role, key, x, z, direction, length, width, h, m="accent", trim="trim"):
    out.append({"role": role, "key": key, "x": x, "z": z, "dir": direction,
                "run": length, "width": width, "h": h, "m": m, "trim": trim})


def wall(out, key, x, z, sx, sz, h, m="main", style="cap", accent="accent"):
    out.append({"s": "box", "key": key, "x": x, "z": z, "sx": sx, "sz": sz, "h": h,
                "m": m, "m2": accent, "style": style, "bevel": 0.07, "_g": _g()})


def post(out, key, x, z, r=0.30, h=0.95, m="accent", cap="main"):
    """Bumper bollard: soft drum, ring base and a squashed dome."""
    group = _g()
    out.append({"s": "cyl", "key": key, "x": x, "z": z, "r": r, "h": h, "m": m,
                "_g": group})
    out.append({"s": "sphere", "key": key, "x": x, "z": z, "r": r * 1.06,
                "squash": 0.62, "m": cap, "y": h - 0.01, "_g": group})


def hop(out, key, x, z, r):
    out.append({"s": "sphere", "key": key, "x": x, "z": z, "r": r, "squash": 1.0,
                "m": "hot", "_g": _g()})


def hurdle(out, key, x0, x1, z, h=0.58):
    """Two posts and a padded bar you can hop over."""
    group = _g()
    for side, px in (("l", x0), ("r", x1)):
        out.append({"s": "cyl", "key": key + " " + side, "x": px, "z": z, "r": 0.1,
                    "h": h, "m": "main", "_g": group})
    out.append({"s": "box", "key": key + " bar", "x": (x0 + x1) * 0.5, "z": z,
                "sx": abs(x1 - x0), "sz": 0.2, "h": 0.2, "y": h - 0.1, "m": "hot",
                "rot": 0.0, "bevel": 0.05, "_g": group})


def rect_pit(out, key, x, z, sx, sz, wall_h=0.44, soft=True):
    out.append({"s": "rectpit", "key": key, "x": x, "z": z, "sx": sx, "sz": sz,
                "h": wall_h, "m": "main", "m2": "accent", "soft": soft, "_g": _g()})


def slide_tower(structs, decor, key, x, z, sx, sz, h, slide_dir, slides,
                slide_run, stair_dir, stair_run, m="main", trim="trim",
                accent="hot"):
    """Platform with a staircase up one side and n side-by-side flumes down."""
    walls = [edge for edge in ("-x", "+x", "-z", "+z")
             if edge not in (slide_dir, stair_dir)]
    platform(structs, key, x, z, sx, sz, h, m, trim, walls)

    if slide_dir in ("-z", "+z"):
        edge = z - sz * 0.5 if slide_dir == "-z" else z + sz * 0.5
        for i in range(slides):
            offset = (i - (slides - 1) * 0.5) * 1.05
            run(structs, "slide", "%s flume %d" % (key, i + 1), x + offset, edge,
                slide_dir, slide_run, 0.8, h, accent, trim)
    else:
        edge = x - sx * 0.5 if slide_dir == "-x" else x + sx * 0.5
        for i in range(slides):
            offset = (i - (slides - 1) * 0.5) * 1.05
            run(structs, "slide", "%s flume %d" % (key, i + 1), edge, z + offset,
                slide_dir, slide_run, 0.8, h, accent, trim)

    if stair_dir in ("-x", "+x"):
        edge = x - sx * 0.5 if stair_dir == "-x" else x + sx * 0.5
        run(structs, "stairs", key + " stairs", edge, z, stair_dir, stair_run,
            min(sz * 0.62, 1.5), h, m, trim)
    else:
        edge = z - sz * 0.5 if stair_dir == "-z" else z + sz * 0.5
        run(structs, "stairs", key + " stairs", x, edge, stair_dir, stair_run,
            min(sx * 0.62, 1.5), h, m, trim)

    # deck dressing: corner pillars, mast and flag
    inset_x = sx * 0.5 - 0.22
    inset_z = sz * 0.5 - 0.22
    if h >= 1.2:
        for sx_sign in (-1.0, 1.0):
            for sz_sign in (-1.0, 1.0):
                decor.append({"s": "pillar", "x": x + sx_sign * inset_x,
                              "z": z + sz_sign * inset_z, "y": DECK + h + 0.02,
                              "h": 0.95, "r": 0.22, "m": "trim", "cap": accent})
        decor.append({"s": "mast", "x": x, "z": z, "y": DECK + h,
                      "h": h * 1.45 + 0.55, "m": "accent", "cap": accent})


def hall(structs, decor, props, x, z, facing="+z"):
    """Four-post hall with a windowed wall, low dividers and benches."""
    h = 0.95
    wall(props, "Hall side", x, z, 0.16, 4.60, h, "main", "cap")
    wall(props, "Hall window L", x + 1.06, z - 2.44, 1.85, 0.16, h, "main", "window")
    wall(props, "Hall window R", x + 3.16, z - 2.44, 1.80, 0.16, h, "main", "window")
    for index, dz in enumerate((-1.62, 1.62)):
        wall(props, "Hall divider %d" % index, x + 4.33, z + dz, 0.16, 1.50, 1.0,
             "main", "divider")
    wall(props, "Hall bench 0", x + 0.68, z + 1.60, 1.00, 0.55, 0.36, "hot", "bench")
    wall(props, "Hall bench 1", x + 2.78, z + 1.75, 1.20, 0.55, 0.36, "extra", "bench")

    for dz in (-2.40, 2.40):
        for dx in (0.08, 2.13, 4.18):
            decor.append({"s": "pillar", "x": x + dx, "z": z + dz, "y": DECK,
                          "h": 1.15, "r": 0.23, "m": "trim", "cap": "deep"})
    decor.append({"s": "arch", "x": x + 1.23, "z": z + 2.62, "half": 0.50, "h": 0.72,
                  "tube": 0.09, "m": "hot", "axis": "x"})
    decor.append({"s": "slab", "x": x + 1.38, "z": z + 3.35, "sx": 1.90, "sz": 1.15,
                  "h": 0.26, "m": "main"})
    decor.append({"s": "bunting", "x0": x + 0.08, "x1": x + 4.18, "y": DECK + 1.10,
                  "z": z + 2.40, "sag": 0.35, "axis": "x"})
    decor.append({"s": "flag", "x": x + 2.13, "y": DECK + 1.75, "z": z + 2.40,
                  "m": "hot", "size": 0.45})


def back_room(structs, decor, props):
    """Gated room at the middle of the map with a mattress and loose balls."""
    wall(props, "Room wall L", -2.08, -3.06, 2.45, 0.16, 0.90, "main", "cap")
    wall(props, "Room wall R", 2.13, -3.06, 2.55, 0.16, 0.90, "main", "cap")
    wall(props, "Room side L", -3.44, -3.55, 0.16, 1.30, 0.95, "main", "cap")
    wall(props, "Room side R", 3.56, -3.55, 0.16, 1.30, 0.95, "main", "cap")
    wall(props, "Room window L", -2.15, -4.16, 2.25, 0.16, 0.95, "main", "window")
    wall(props, "Room window R", 2.45, -4.16, 1.85, 0.16, 0.95, "main", "window")
    wall(props, "Room pad L", -2.90, -3.60, 0.55, 0.55, 0.32, "accent", "bench")
    wall(props, "Room pad R", 3.05, -3.60, 0.55, 0.55, 0.32, "extra", "bench")

    decor.append({"s": "arch", "x": 0.0, "z": -3.06, "half": 0.74, "h": 0.72,
                  "tube": 0.10, "m": "hot", "axis": "x"})
    decor.append({"s": "arch", "x": 0.20, "z": -4.16, "half": 1.05, "h": 0.74,
                  "tube": 0.10, "m": "hot", "axis": "x"})
    decor.append({"s": "slab", "x": 0.15, "z": -3.60, "sx": 4.30, "sz": 0.78,
                  "h": 0.15, "m": "hot"})
    decor.append({"s": "balls", "x": 0.15, "z": -3.60, "sx": 3.90, "n": 8,
                  "r": 0.20, "y": DECK + 0.16})


def pit_room(structs, decor, props):
    """Walled room around the big pit: windowed back wall and an arched entry."""
    for index, (cx, w) in enumerate(((-6.35, 1.95), (-4.35, 1.95), (-2.25, 1.75))):
        wall(props, "Pit room window %d" % index, cx, -9.32, w, 0.16, 1.05,
             "main", "window")
    wall(props, "Pit room side", -7.80, -7.85, 0.16, 3.20, 1.05, "main", "cap")
    wall(props, "Pit room pier L", -5.52, -6.28, 0.32, 0.22, 0.92, "main", "cap")
    wall(props, "Pit room pier R", -3.58, -6.28, 0.32, 0.22, 0.92, "main", "cap")
    decor.append({"s": "arch", "x": -4.55, "z": -6.28, "half": 0.97, "h": 0.80,
                  "tube": 0.10, "m": "hot", "axis": "x"})
    decor.append({"s": "rail", "x0": -7.45, "x1": -1.65, "y": DECK + 1.20,
                  "z": -9.00, "size": 0.10, "m": "rail", "axis": "x"})
    decor.append({"s": "bunting", "x0": -7.45, "x1": -1.65, "y": DECK + 1.34,
                  "z": -6.42, "sag": 0.45, "axis": "x"})
    decor.append({"s": "flag", "x": -1.65, "y": DECK + 2.02, "z": -9.00,
                  "m": "accent", "size": 0.44})


def tunnel(structs, decor, props):
    """Ribbed hoop tunnel along the middle lane, with a padded end stop."""
    wall(props, "Tunnel wall L", 1.20, -0.45, 0.16, 4.00, 0.54, "main", "cap")
    wall(props, "Tunnel wall R", 2.62, -0.45, 0.16, 4.00, 0.54, "main", "cap")
    wall(props, "Tunnel bumper", 1.91, 1.70, 1.55, 0.22, 0.48, "hot", "cap")
    for index, z in enumerate((1.15, 0.15, -0.85, -1.85)):
        decor.append({"s": "arch", "x": 1.91, "z": z, "half": 0.46, "h": 0.52,
                      "tube": 0.15, "m": "rail", "axis": "x"})


def maze(props):
    for index, (x, z, length) in enumerate(((1.20, -6.35, 1.70),
                                            (2.30, -7.45, 1.90),
                                            (1.275, -8.55, 1.85))):
        wall(props, "Maze wall %d" % index, x, z, length, 0.20, 0.72,
             "hot" if index % 2 == 0 else "main", "maze")


def perimeter(decor):
    """Low bunting and striped pillars that frame the playfield like arena1."""
    for index, (x, z) in enumerate(((8.02, 3.55), (8.02, -5.40), (8.02, -8.20),
                                    (8.02, -10.90), (-8.02, 3.55), (-8.02, -10.90))):
        decor.append({"s": "pillar", "x": x, "z": z, "y": DECK, "h": 1.35,
                      "r": 0.23, "m": "trim", "cap": "deep"})
    decor.append({"s": "rail", "x": 8.02, "z0": -5.40, "z1": -10.90,
                  "y": DECK + 0.95, "size": 0.10, "m": "rail", "axis": "z"})
    decor.append({"s": "bunting", "x0": -3.50, "x1": 3.45, "y": DECK + 1.00,
                  "z": 2.40, "sag": 0.22, "axis": "x"})
    decor.append({"s": "bunting", "x0": -7.55, "x1": -1.75, "y": DECK + 1.05,
                  "z": -10.35, "sag": 0.32, "axis": "x"})


# ---------------------------------------------------------------------------
# the canonical castle (arena1 coordinates)
# ---------------------------------------------------------------------------

# The two towers, placed exactly as in arena1.
TOWERS = [
    # big tower, right of the entrance: stairs up the front, three flumes back
    dict(key="Main tower", x=6.0, z=1.2, sx=3.4, sz=2.2, h=1.46,
         slide="-z", n=3, run=5.0, stair="+z", stair_run=1.5, accent="hot"),
    # small tower in the far right corner: two flumes forward, stairs on the left
    dict(key="North tower", x=5.95, z=-10.8, sx=2.4, sz=2.0, h=1.30,
         slide="+z", n=2, run=3.7, stair="-x", stair_run=2.4, accent="accent"),
]

PITS = [dict(key="Front pit", x=0.10, z=3.30, sx=3.30, sz=1.15, h=0.44),
        dict(key="Grand pit", x=-4.55, z=-7.72, sx=5.20, sz=2.10, h=0.56)]


def _castle():
    structs, props, decor = [], [], []

    for tower in TOWERS:
        slide_tower(structs, decor, tower["key"], tower["x"], tower["z"],
                    tower["sx"], tower["sz"], tower["h"], tower["slide"],
                    tower["n"], tower["run"], tower["stair"], tower["stair_run"],
                    "main", "trim", tower["accent"])

    hall(structs, decor, props, -7.78, 0.0)
    back_room(structs, decor, props)
    pit_room(structs, decor, props)
    tunnel(structs, decor, props)
    maze(props)
    perimeter(decor)

    for pit in PITS:
        rect_pit(props, pit["key"], pit["x"], pit["z"], pit["sx"], pit["sz"], pit["h"])

    for index, (x, z) in enumerate(((-2.75, 1.35), (-1.55, 0.25), (-2.55, -0.85),
                                    (-1.05, -1.55), (-2.45, -2.55))):
        post(props, "Bumper %d" % index, x, z)

    for index, (x0, x1, z, h) in enumerate(((-3.05, -1.25, -2.05, 0.58),
                                            (0.35, 2.15, -2.72, 0.58),
                                            (0.45, 2.05, -5.55, 0.50),
                                            (1.20, 3.00, -9.35, 0.55))):
        hurdle(props, "Hurdle %d" % index, x0, x1, z, h)

    hops = ((-5.00, 3.10, 0.42), (-4.10, 3.10, 0.42), (-3.20, 3.10, 0.42),
            (-2.30, 3.10, 0.42), (1.55, -11.60, 0.40), (0.55, -11.85, 0.40),
            (3.05, -6.05, 0.40), (-6.10, -11.45, 0.34), (-4.55, -11.45, 0.34),
            (-3.00, -11.45, 0.34))
    for index, (x, z, r) in enumerate(hops):
        hop(props, "Hop ball %d" % index, x, z, r)

    return structs, props, decor


# ---------------------------------------------------------------------------
# one castle, four themes
# ---------------------------------------------------------------------------

THEMES = ("arena2", "arena3", "arena4", "arena5")


def build():
    """A fresh copy of arena1's castle; arenas 2..5 differ only in palette."""
    return _castle()


def build_all():
    structures, obstacles, decoration = {}, {}, {}
    for theme in THEMES:
        structures[theme], obstacles[theme], decoration[theme] = build()
    return structures, obstacles, decoration
