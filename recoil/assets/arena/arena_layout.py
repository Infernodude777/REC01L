"""Play layout for the bouncy-house arenas.

Pure Python on purpose (no bpy) so the layout can be inspected without
Blender.  Coordinates are Godot space: X right, Z forward, Y up, and
everything sits on the deck whose top face is ``DECK``.

Every arena is the same castle as the original map (see ``castle_kit.py``):
raised towers with staircases and flumes, a pillared hall, a gated room, two
sunken ball pits, bumper posts, hurdles, a hoop tunnel and a maze.  Arenas 2..5
use that exact layout and only repaint it in their own theme colours; the
geometry helpers below are shared with ``build_arenas.py``.

STRUCTURES
    {"role": "platform", "x", "z", "sx", "sz", "h", "m", "trim", "walls": [...]}
    {"role": "ramp" | "slide" | "stairs", "x", "z", "dir", "run", "width",
     "h", "m", "trim"}

    For ramps, slides and stairs (x, z) is the centre of the *top* edge, which
    sits against a platform edge, and "dir" ("+x" / "-x" / "+z" / "-z") points
    downhill.

OBSTACLES are the solid props on the deck: walls, bumper posts, hurdles, hop
balls, low blocks and sunken ball pits.  DECOR is everything that only needs to
look right (pillars, arches, bunting, rails, flags) and carries no collision.
PADS are jump pad positions (the area trigger, not geometry).
"""

import math

import castle_kit

DECK = 0.562

PLAY_X_MIN = castle_kit.PLAY_X_MIN
PLAY_X_MAX = castle_kit.PLAY_X_MAX
PLAY_Z_MIN = castle_kit.PLAY_Z_MIN
PLAY_Z_MAX = castle_kit.PLAY_Z_MAX

# Spawn markers in main.tscn and the player start, shared by every arena.
MARKERS = list(castle_kit.MARKERS)
PLAYER_START = castle_kit.PLAYER_START

PLAYER_CLEARANCE = 1.0

# Minimum air around a jump pad so the player can actually stand on it.
PAD_GAP_MARKER = 1.3
PAD_GAP_SOLID = 0.4

# Ball pits are shallow padded basins: low walls and a pile of balls.
BALL_PIT_HEIGHT = 0.42

STRUCTURES, OBSTACLES, DECOR = castle_kit.build_all()


def _run_rect(x, z, direction, run, width):
    """Rect covered by a ramp/slide/stairs starting at (x, z) going ``direction``."""
    if direction == "+x":
        return (x, z - width * 0.5, x + run, z + width * 0.5)
    if direction == "-x":
        return (x - run, z - width * 0.5, x, z + width * 0.5)
    if direction == "+z":
        return (x - width * 0.5, z, x + width * 0.5, z + run)
    return (x - width * 0.5, z - run, x + width * 0.5, z)


def footprint(spec):
    """Primitive footprint: ("box", cx, cz, hx, hz, rot) or ("circle", cx, cz, r)."""
    if spec["s"] == "wedge":
        x0, z0, x1, z1 = _run_rect(float(spec["x"]), float(spec["z"]),
                                   spec["dir"], float(spec["run"]),
                                   float(spec["width"]))
        return ("box", (x0 + x1) * 0.5, (z0 + z1) * 0.5,
                (x1 - x0) * 0.5, (z1 - z0) * 0.5, 0.0)
    if spec["s"] in ("box", "rectpit"):
        return ("box", float(spec["x"]), float(spec["z"]), float(spec["sx"]) * 0.5,
                float(spec["sz"]) * 0.5, float(spec.get("rot", 0.0)))
    return ("circle", float(spec["x"]), float(spec["z"]), float(spec.get("fp_r", spec["r"])))


def prop_bounds(spec):
    """World AABB of an obstacle: (x0, z0, x1, z1, y0, y1)."""
    y0 = DECK + float(spec.get("y", 0.0))
    kind = spec["s"]
    if kind == "sphere":
        height = 2.0 * float(spec["r"]) * float(spec.get("squash", 1.0))
    elif kind == "ballpit":
        height = BALL_PIT_HEIGHT
    else:
        height = float(spec["h"])
    x0, z0, x1, z1 = extents(footprint(spec))
    return (x0, z0, x1, z1, y0, y0 + height)


def structure_rect(spec):
    """Axis-aligned footprint of a platform, ramp, slide or stairs."""
    x, z = float(spec["x"]), float(spec["z"])
    if spec["role"] == "platform":
        hx, hz = float(spec["sx"]) * 0.5, float(spec["sz"]) * 0.5
        return (x - hx, z - hz, x + hx, z + hz)
    return _run_rect(x, z, spec["dir"], float(spec["run"]), float(spec["width"]))


def structure_bounds(spec):
    """World AABB of a platform/ramp/slide/stairs."""
    x0, z0, x1, z1 = structure_rect(spec)
    return (x0, z0, x1, z1, DECK, DECK + float(spec["h"]))


def ramp_direction(spec):
    """World unit vector pointing downhill, plus the across-the-slope vector."""
    yaw = {"+x": 0.0, "+z": -math.pi / 2.0, "-z": math.pi / 2.0, "-x": math.pi}[spec["dir"]]
    return (math.cos(yaw), -math.sin(yaw)), (math.sin(yaw), math.cos(yaw))


def rect_distance(rect, px, pz):
    x0, z0, x1, z1 = rect
    dx = max(x0 - px, 0.0, px - x1)
    dz = max(z0 - pz, 0.0, pz - z1)
    return math.hypot(dx, dz)


def point_inside(rect, px, pz, margin=0.0):
    return rect[0] + margin < px < rect[2] - margin and rect[1] + margin < pz < rect[3] - margin


def rects_overlap(a, b, margin=0.0):
    return (a[0] - margin < b[2] and b[0] - margin < a[2]
            and a[1] - margin < b[3] and b[1] - margin < a[3])


def bounds_overlap(a, b, along=0.05, vertical=0.03):
    """True when two 3D AABBs interpenetrate more than the given slack."""
    ox = min(a[2], b[2]) - max(a[0], b[0])
    oz = min(a[3], b[3]) - max(a[1], b[1])
    oy = min(a[5], b[5]) - max(a[4], b[4])
    return ox > along and oz > along and oy > vertical


def distance_to(fp, px, pz):
    """Distance from a point to the edge of a primitive footprint (0 when inside)."""
    if fp[0] == "circle":
        return max(0.0, math.hypot(px - fp[1], pz - fp[2]) - fp[3])
    _, cx, cz, hx, hz, rot = fp
    dx, dz = px - cx, pz - cz
    # Godot's rotate_y(theta) maps local (x, z) to (x cos + z sin, -x sin + z cos).
    cos_r, sin_r = math.cos(rot), math.sin(rot)
    lx = dx * cos_r - dz * sin_r
    lz = dx * sin_r + dz * cos_r
    return math.hypot(max(abs(lx) - hx, 0.0), max(abs(lz) - hz, 0.0))


def touches(fp, px, pz, inflate):
    return distance_to(fp, px, pz) <= inflate


def extents(fp):
    """World-space min/max X and Z of a primitive footprint."""
    if fp[0] == "circle":
        return fp[1] - fp[3], fp[2] - fp[3], fp[1] + fp[3], fp[2] + fp[3]
    _, cx, cz, hx, hz, rot = fp
    cos_r, sin_r = abs(math.cos(rot)), abs(math.sin(rot))
    ex = hx * cos_r + hz * sin_r
    ez = hx * sin_r + hz * cos_r
    return cx - ex, cz - ez, cx + ex, cz + ez


# ---------------------------------------------------------------------------
# jump pads - picked from the layout so no arrangement buries one
# ---------------------------------------------------------------------------

PAD_TARGETS = [(-2.6, 0.6), (3.6, -5.4), (-0.6, -10.4)]
PAD_SIZE = 0.55


def _pad_ok(point, structs, props, chosen):
    px, pz = point
    if not (PLAY_X_MIN + 0.7 < px < PLAY_X_MAX - 0.7
            and PLAY_Z_MIN + 0.7 < pz < PLAY_Z_MAX - 0.7):
        return False
    for spec in props:
        if distance_to(footprint(spec), px, pz) < PAD_SIZE:
            return False
    for spec in structs:
        if rect_distance(structure_rect(spec), px, pz) < PAD_SIZE:
            return False
    for mx, mz in MARKERS:
        if math.hypot(px - mx, pz - mz) < PAD_GAP_MARKER + 0.3:
            return False
    if math.hypot(px - PLAYER_START[0], pz - PLAYER_START[1]) < 1.6:
        return False
    for cx, cz in chosen:
        if math.hypot(px - cx, pz - cz) < 2.6:
            return False
    return True


def _pick_pads(structs, props):
    chosen = []
    for tx, tz in PAD_TARGETS:
        best = None
        best_distance = 1e9
        steps_x = int((PLAY_X_MAX - PLAY_X_MIN - 1.4) / 0.2)
        steps_z = int((PLAY_Z_MAX - PLAY_Z_MIN - 1.4) / 0.2)
        for ix in range(steps_x + 1):
            px = PLAY_X_MIN + 0.7 + ix * 0.2
            for iz in range(steps_z + 1):
                pz = PLAY_Z_MIN + 0.7 + iz * 0.2
                if not _pad_ok((px, pz), structs, props, chosen):
                    continue
                distance = math.hypot(px - tx, pz - tz)
                if distance < best_distance:
                    best_distance = distance
                    best = (round(px, 2), round(pz, 2))
        if best is None:
            raise RuntimeError("no clear jump pad spot near (%.1f, %.1f)" % (tx, tz))
        chosen.append(best)
    return [{"x": x, "y": 0.556, "z": z} for x, z in chosen]


PADS = {theme: _pick_pads(STRUCTURES[theme], OBSTACLES[theme]) for theme in STRUCTURES}

# The original arena keeps the three pads built into scenes/arena.tscn.
PADS["arena1"] = [
    {"x": 3.413215, "y": 0.5490124, "z": -9.856926},
    {"x": -4.0813494, "y": 0.55310726, "z": -1.0840478},
    {"x": -2.2751408, "y": 0.5610427, "z": -5.8353767},
]
