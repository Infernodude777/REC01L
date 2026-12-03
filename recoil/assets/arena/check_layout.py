"""Validate the arena play layout without opening Blender or Godot.

    python assets/arena/check_layout.py

Per arena it checks that
  * every prop and structure stays inside the playfield rectangle
  * spawn markers, jump pads and the player start stay clear of solids
  * jump pads sit on open floor and are usable
  * each ramp/slide actually meets its platform edge, and every platform has
    a way up
  * no two props, and no prop and structure, interpenetrate in 3D (the
    "meshes are colliding" case); stacked pieces only touch, never overlap
  * a 0.1 m grid flood fill from the player start still reaches all markers

game.gd builds trimesh collision from every arena mesh and bakes the navmesh
from those colliders, so anything reported here as blocking really does block
players, bullets and clown pathing.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import arena_layout as L  # noqa: E402

STEP = 0.1
BODY_INFLATE = 0.26  # clown/player capsule radius plus a little slack
EDGE_TOLERANCE = 0.06


def solid_rects(specs):
    rects = []
    for spec in specs:
        x0, z0, x1, z1 = L.extents(L.footprint(spec))
        rects.append((x0, z0, x1, z1))
    return rects


def check_bounds(key, specs, structures):
    problems = []
    for i, spec in enumerate(specs):
        x0, z0, x1, z1 = L.extents(L.footprint(spec))
        if x0 < L.PLAY_X_MIN or x1 > L.PLAY_X_MAX or z0 < L.PLAY_Z_MIN or z1 > L.PLAY_Z_MAX:
            problems.append("  %s prop %d leaves the playfield (%.2f..%.2f, %.2f..%.2f)"
                            % (key, i, x0, x1, z0, z1))
    for i, spec in enumerate(structures):
        x0, z0, x1, z1 = L.structure_rect(spec)
        if x0 < L.PLAY_X_MIN or x1 > L.PLAY_X_MAX or z0 < L.PLAY_Z_MIN or z1 > L.PLAY_Z_MAX:
            problems.append("  %s structure %d (%s) leaves the playfield (%.2f..%.2f, %.2f..%.2f)"
                            % (key, i, spec["role"], x0, x1, z0, z1))
    return problems


def check_clearance(key, specs, structures):
    """Spawn points must not end up buried inside a solid.

    Markers snap to the navmesh and pass game.gd's own open-space probe, so a
    marker next to a wall - or standing on a tower deck, which the original
    arena does on purpose - is fine.  A marker *inside* a wall, bollard or pit
    wall is not, because the capsule probe would reject it there.  Low walk-in
    basins (ball pits) are allowed to sit under a marker.
    """
    problems = []
    for i, spec in enumerate(specs):
        if spec.get("soft"):
            continue
        rect = L.extents(L.footprint(spec))
        label = "%s prop at (%.1f, %.1f)" % (spec["s"], spec["x"], spec["z"])
        for j, (mx, mz) in enumerate(L.MARKERS):
            if L.point_inside(rect, mx, mz, 0.05):
                problems.append("  %s: spawn %d is inside %s" % (key, j + 1, label))
        if L.point_inside(rect, *L.PLAYER_START, 0.05):
            problems.append("  %s: player start is inside %s" % (key, label))
        gap = L.rect_distance(rect, *L.PLAYER_START)
        if gap < L.PLAYER_CLEARANCE:
            problems.append("  %s: %s crowds the player start (gap %.2f < %.2f)"
                            % (key, label, gap, L.PLAYER_CLEARANCE))
    for i, spec in enumerate(structures):
        rect = L.structure_rect(spec)
        label = "%s %d (%s)" % (spec["role"], i, spec["dir"] if "dir" in spec else "")
        if L.point_inside(rect, *L.PLAYER_START, 0.05):
            problems.append("  %s: player start is inside %s" % (key, label))
        gap = L.rect_distance(rect, *L.PLAYER_START)
        if gap < L.PLAYER_CLEARANCE:
            problems.append("  %s: %s crowds the player start (gap %.2f < %.2f)"
                            % (key, label, gap, L.PLAYER_CLEARANCE))
    return problems


def check_structures(key, structures):
    problems = []
    platforms = [L.structure_rect(s) for s in structures if s["role"] == "platform"]
    if not platforms:
        problems.append("  %s has no platform" % key)
    for platform_spec in [s for s in structures if s["role"] == "platform"]:
        rect = L.structure_rect(platform_spec)
        ramps = [s for s in structures if s["role"] in ("ramp", "stairs")
                 and rects_touch(L.structure_rect(s), rect)]
        if not ramps:
            problems.append("  %s platform at (%.1f, %.1f) has no ramp or stairs up"
                            % (key, platform_spec["x"], platform_spec["z"]))
    for i, spec in enumerate(structures):
        if spec["role"] == "platform":
            continue
        rect = L.structure_rect(spec)
        if not any(rects_touch(rect, platform) for platform in platforms):
            problems.append("  %s %s %d (%s at %.1f, %.1f) is detached from every platform"
                            % (key, spec["role"], i, spec["dir"], spec["x"], spec["z"]))
        down, _across = L.ramp_direction(spec)
        foot = (spec["x"] + down[0] * spec["run"], spec["z"] + down[1] * spec["run"])
        if (foot[0] < L.PLAY_X_MIN or foot[0] > L.PLAY_X_MAX
                or foot[1] < L.PLAY_Z_MIN or foot[1] > L.PLAY_Z_MAX):
            problems.append("  %s %s %d lands outside the playfield"
                            % (key, spec["role"], i))
    return problems


def rects_touch(a, b):
    """True when two rects share or nearly share an edge."""
    overlap_x = min(a[2], b[2]) - max(a[0], b[0])
    overlap_z = min(a[3], b[3]) - max(a[1], b[1])
    if overlap_x < -EDGE_TOLERANCE or overlap_z < -EDGE_TOLERANCE:
        return False
    return abs(overlap_x) <= EDGE_TOLERANCE or abs(overlap_z) <= EDGE_TOLERANCE


def props_by_group(specs):
    """Collapse each prop cluster into one AABB: (first index, spec, bounds)."""
    groups = {}
    order = []
    for index, spec in enumerate(specs):
        key = spec.get("_g", -index - 1)
        bounds = L.prop_bounds(spec)
        if key not in groups:
            groups[key] = [index, spec, list(bounds)]
            order.append(key)
        else:
            box = groups[key][2]
            box[0] = min(box[0], bounds[0])
            box[1] = min(box[1], bounds[1])
            box[2] = max(box[2], bounds[2])
            box[3] = max(box[3], bounds[3])
            box[4] = min(box[4], bounds[4])
            box[5] = max(box[5], bounds[5])
    return [(groups[key][0], groups[key][1], tuple(groups[key][2])) for key in order]


def check_overlaps(key, specs, structures):
    """Report solids that actually interpenetrate, not just touch.

    Stacked props (a crate on a crate, a dome on a drum) share a face at most,
    so an overlap of exactly zero passes.  Anything deeper than a couple of
    centimetres is a real collision and reads as broken geometry in game.
    """
    problems = []
    groups = props_by_group(specs)
    labels = ["%s prop at (%.1f, %.1f)" % (spec["s"], spec["x"], spec["z"])
              for _index, spec, _bounds in groups]
    labels += ["structure %d (%s at %.1f, %.1f)" % (i, s["role"], s["x"], s["z"])
               for i, s in enumerate(structures)]
    bounds = [entry[2] for entry in groups]
    bounds += [L.structure_bounds(s) for s in structures]
    for i in range(len(bounds)):
        for j in range(i + 1, len(bounds)):
            if L.bounds_overlap(bounds[i], bounds[j]):
                a, b = bounds[i], bounds[j]
                problems.append("  %s: %s collides with %s (x %.2f..%.2f, z %.2f..%.2f)"
                                % (key, labels[i], labels[j],
                                   max(a[0], b[0]), min(a[2], b[2]),
                                   max(a[1], b[1]), min(a[3], b[3])))
    for i, spec in enumerate(structures):
        for j, other in enumerate(structures):
            if i >= j:
                continue
            a, b = L.structure_rect(spec), L.structure_rect(other)
            overlap_x = min(a[2], b[2]) - max(a[0], b[0])
            overlap_z = min(a[3], b[3]) - max(a[1], b[1])
            if overlap_x > 0.08 and overlap_z > 0.08:
                problems.append("  %s: structure %d (%s) collides with structure %d (%s)"
                                % (key, i, spec["role"], j, other["role"]))
    return problems


def check_slide_landings(key, structures):
    """A slide that dumps you into a ball pit or a crate is a bug."""
    problems = []
    platforms = [s for s in structures if s["role"] == "platform"]
    for i, spec in enumerate(structures):
        if spec["role"] != "slide":
            continue
        down, across = L.ramp_direction(spec)
        foot = (spec["x"] + down[0] * spec["run"], spec["z"] + down[1] * spec["run"])
        for px, pz in [(-0.5, 0.0), (0.0, 0.0), (0.5, 0.0)]:
            point = (foot[0] + across[0] * spec["width"] * px,
                     foot[1] + across[1] * spec["width"] * px)
            for other in platforms:
                if L.rect_distance(L.structure_rect(other), *point) < 0.5:
                    problems.append("  %s slide %d lands against platform at (%.1f, %.1f)"
                                    % (key, i, other["x"], other["z"]))
    return problems


def check_pads(key, pads, specs, structures):
    problems = []
    solids = solid_rects(specs) + [L.structure_rect(s) for s in structures]
    for i, pad in enumerate(pads):
        point = (pad["x"], pad["z"])
        if not (L.PLAY_X_MIN <= pad["x"] <= L.PLAY_X_MAX
                and L.PLAY_Z_MIN <= pad["z"] <= L.PLAY_Z_MAX):
            problems.append("  %s pad %d is outside the playfield" % (key, i + 1))
        for j, (mx, mz) in enumerate(L.MARKERS):
            gap = math.hypot(pad["x"] - mx, pad["z"] - mz)
            if gap < L.PAD_GAP_MARKER:
                problems.append("  %s pad %d is on spawn %d (%.2f < %.2f)"
                                % (key, i + 1, j + 1, gap, L.PAD_GAP_MARKER))
        for rect in solids:
            gap = L.rect_distance(rect, *point)
            if gap < L.PAD_GAP_SOLID:
                problems.append("  %s pad %d is buried in a solid (gap %.2f < %.2f)"
                                % (key, i + 1, gap, L.PAD_GAP_SOLID))
        for j in range(i + 1, len(pads)):
            gap = math.hypot(pad["x"] - pads[j]["x"], pad["z"] - pads[j]["z"])
            if gap < 1.2:
                problems.append("  %s pads %d and %d are stacked" % (key, i + 1, j + 1))
    return problems


def build_grid(specs, structures):
    nx = int(round((L.PLAY_X_MAX - L.PLAY_X_MIN) / STEP))
    nz = int(round((L.PLAY_Z_MAX - L.PLAY_Z_MIN) / STEP))
    blocked = bytearray(nx * nz)
    footprints = [L.footprint(spec) for spec in specs]
    rects = [L.structure_rect(spec) for spec in structures]
    for ix in range(nx):
        wx = L.PLAY_X_MIN + (ix + 0.5) * STEP
        for iz in range(nz):
            wz = L.PLAY_Z_MIN + (iz + 0.5) * STEP
            hit = any(L.touches(fp, wx, wz, BODY_INFLATE) for fp in footprints)
            if not hit:
                hit = any(L.rect_distance(rect, wx, wz) <= BODY_INFLATE for rect in rects)
            if hit:
                blocked[ix * nz + iz] = 1
    return nx, nz, blocked


def cell_of(point):
    return (int((point[0] - L.PLAY_X_MIN) / STEP),
            int((point[1] - L.PLAY_Z_MIN) / STEP))


def reachable(nx, nz, blocked, start):
    sx, sz = cell_of(start)
    free = bytearray(nx * nz)
    if blocked[sx * nz + sz]:
        return free
    stack = [(sx, sz)]
    free[sx * nz + sz] = 1
    while stack:
        ix, iz = stack.pop()
        for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            jx, jz = ix + dx, iz + dz
            if not (0 <= jx < nx and 0 <= jz < nz):
                continue
            index = jx * nz + jz
            if blocked[index] or free[index]:
                continue
            free[index] = 1
            stack.append((jx, jz))
    return free


def near_free(nx, nz, free, point, reach=0.45):
    steps = int(reach / STEP)
    ix0, iz0 = cell_of(point)
    for dx in range(-steps, steps + 1):
        for dz in range(-steps, steps + 1):
            ix, iz = ix0 + dx, iz0 + dz
            if not (0 <= ix < nx and 0 <= iz < nz) or not free[ix * nz + iz]:
                continue
            if math.hypot(dx, dz) * STEP <= reach + 1e-6:
                return True
    return False


def check_connectivity(key, specs, structures):
    problems = []
    nx, nz, blocked = build_grid(specs, structures)
    free = reachable(nx, nz, blocked, L.PLAYER_START)
    walkable = [L.structure_rect(s) for s in structures]
    points = list(L.MARKERS) + [L.PLAYER_START]
    for j, (mx, mz) in enumerate(points):
        # Spawns snap to the navmesh up to 3 m away, so a free cell next to the
        # marker is enough; only a marker in a sealed pocket is a bug.
        if near_free(nx, nz, free, (mx, mz)):
            continue
        # A marker standing on a tower deck or on a flume (even in the narrow
        # gap between two chutes) reaches that surface by snapping to it.
        if any(L.rect_distance(rect, mx, mz) <= 0.35 for rect in walkable):
            continue
        label = "player start" if j == len(points) - 1 else "spawn %d" % (j + 1)
        problems.append("  %s: %s at (%.1f, %.1f) is walled off" % (key, label, mx, mz))
    open_ratio = 1.0 - sum(blocked) / float(nx * nz)
    return problems, open_ratio


def main():
    failed = 0
    for key in sorted(L.STRUCTURES):
        structures = L.STRUCTURES[key]
        specs = L.OBSTACLES.get(key, [])
        pads = L.PADS.get(key, [])
        problems = check_bounds(key, specs, structures)
        problems += check_clearance(key, specs, structures)
        problems += check_structures(key, structures)
        problems += check_overlaps(key, specs, structures)
        problems += check_pads(key, pads, specs, structures)
        nav_problems, open_ratio = check_connectivity(key, specs, structures)
        problems += nav_problems
        if problems:
            failed += 1
            print("%s: %d problem(s)" % (key, len(problems)))
            for line in problems:
                print(line)
        else:
            print("%s: OK  %d props, %d structures, %d pads, %.0f%% open deck, markers reachable"
                  % (key, len(specs), len(structures), len(pads), open_ratio * 100.0))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
