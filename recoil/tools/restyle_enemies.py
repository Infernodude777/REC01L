"""Rebuilds the Recoil clown enemies in the painted, storybook circus style
of the reference art (puncher = blue ringmaster-clown, shooter = green cone-hat
clown) and upgrades the boss models.

Run headless:

    "/c/Program Files/Blender Foundation/Blender 5.1/blender.exe" \
        -b -P restyle_enemies.py -- puncher shooter mime slapstick ringmaster strongman balloon

Each pass opens the existing <name>.blend, keeps the armature and every action,
rebuilds / repaints the mesh, then writes <name>.blend, <name>.glb,
<name>_preview.png and (heroes) concept_<name>_2d.png back into this folder.

Z up, feet near z = 0, the face looks down -Y. Models stay 4.2-5.4 units tall so
the 0.1205 instance scale used by the Godot scenes keeps them player sized.
"""

import math
import os
import random
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
RNG = random.Random(7)


# --------------------------------------------------------------- scene utils

def open_file(name):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, name + ".blend"))
    for ob in bpy.data.objects:
        if ob.type == "ARMATURE" and ob.animation_data:
            ob.animation_data.action = None
            for track in ob.animation_data.nla_tracks:
                track.mute = True
    bpy.context.scene.frame_set(1)
    reset_pose()
    purge_orphans()


def reset_pose():
    for ob in bpy.data.objects:
        if ob.type != "ARMATURE":
            continue
        for pb in ob.pose.bones:
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (0.0, 0.0, 0.0)
            pb.location = (0.0, 0.0, 0.0)
            pb.scale = (1.0, 1.0, 1.0)
        ob.rotation_euler = (0.0, 0.0, 0.0)
        ob.location = (0.0, 0.0, 0.0)
        ob.scale = (1.0, 1.0, 1.0)
        bpy.context.view_layer.update()


def purge_orphans():
    for block in (bpy.data.meshes, bpy.data.curves, bpy.data.materials):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def clear_meshes(keep=("Floor",)):
    for ob in list(bpy.data.objects):
        if ob.type in ("MESH", "CURVE") and ob.name not in keep:
            bpy.data.objects.remove(ob, do_unlink=True)
    purge_orphans()


def rig_of(name):
    for ob in bpy.data.objects:
        if ob.type == "ARMATURE" and ob.name.startswith(name):
            return ob
    for ob in bpy.data.objects:
        if ob.type == "ARMATURE":
            return ob
    return None


def bone_points(arm):
    pts = {}
    for b in arm.data.bones:
        head = arm.matrix_world @ b.head_local
        tail = arm.matrix_world @ b.tail_local
        pts[b.name] = (head.copy(), tail.copy())
    return pts


def parent_to_bones(parts, arm):
    """parts: list of (object, bone name)."""
    for bone_name, group in group_by_bone(parts).items():
        bpy.ops.object.select_all(action="DESELECT")
        for ob in group:
            ob.select_set(True)
        arm.select_set(True)
        bpy.context.view_layer.objects.active = arm
        arm.data.bones.active = arm.data.bones[bone_name]
        bpy.ops.object.parent_set(type="BONE", keep_transform=True)


def group_by_bone(parts):
    groups = {}
    for ob, bone in parts:
        groups.setdefault(bone, []).append(ob)
    return groups


def world_bounds(obj):
    mw = obj.matrix_world
    pts = [mw @ Vector(corner) for corner in obj.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def named(*prefixes):
    out = []
    for ob in bpy.data.objects:
        if ob.type in ("MESH", "CURVE") and ob.name.startswith(prefixes):
            out.append(ob)
    return out


# ---------------------------------------------------------------- materials

def make_mat(name, rgb, rough=0.62, metal=0.0):
    old = bpy.data.materials.get(name)
    if old is not None:
        bpy.data.materials.remove(old)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if "Coat Weight" in bsdf.inputs:
            bsdf.inputs["Coat Weight"].default_value = 0.0
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.35
    mat.diffuse_color = (*rgb, 1.0)
    mat.roughness = rough
    mat.metallic = metal
    return mat


def repaint(mat, rgb, rough=None, metal=None):
    if mat is None:
        return
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        if rough is not None:
            bsdf.inputs["Roughness"].default_value = rough
        if metal is not None:
            bsdf.inputs["Metallic"].default_value = metal
        if "Coat Weight" in bsdf.inputs:
            bsdf.inputs["Coat Weight"].default_value = 0.0
    mat.diffuse_color = (*rgb, 1.0)
    if rough is not None:
        mat.roughness = rough
    if metal is not None:
        mat.metallic = metal


def palette(**kw):
    """Convenience: build a materials dict from colour tuples."""
    mats = {}
    for key, value in kw.items():
        mats[key] = make_mat("New " + key, value)
    return mats


# --------------------------------------------------------------- primitives

def smooth(ob):
    for poly in ob.data.polygons:
        poly.use_smooth = True


def finish(ob, mat, shade=True):
    ob.data.materials.append(mat)
    if shade:
        smooth(ob)
    return ob


def sphere(name, loc, radius, mat, segs=32, scale=(1, 1, 1), rot=(0, 0, 0), shade=True):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=max(8, segs // 2),
                                         radius=radius, location=loc)
    ob = bpy.context.object
    ob.name = name
    ob.rotation_euler = rot
    ob.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return finish(ob, mat, shade)


def cone(name, loc, r1, r2, depth, mat, rot=(0, 0, 0), verts=32, shade=True):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2,
                                    depth=depth, location=loc, rotation=rot)
    ob = bpy.context.object
    ob.name = name
    return finish(ob, mat, shade)


def cyl(name, loc, radius, depth, mat, rot=(0, 0, 0), verts=32, scale=(1, 1, 1), shade=True):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth,
                                        location=loc, rotation=rot)
    ob = bpy.context.object
    ob.name = name
    ob.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return finish(ob, mat, shade)


def box(name, loc, size, mat, bevel=0.03, segs=2, rot=(0, 0, 0), shade=False):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    ob = bpy.context.object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.data.materials.append(mat)
    if bevel > 0:
        mod = ob.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segs
        mod.limit_method = "ANGLE"
        bpy.context.view_layer.objects.active = ob
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except RuntimeError:
            pass
    if shade:
        smooth(ob)
    return ob


def torus(name, loc, major, minor, mat, rot=(0, 0, 0), scale=(1, 1, 1),
          mseg=28, nseg=10):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=mseg, minor_segments=nseg,
                                     location=loc)
    ob = bpy.context.object
    ob.name = name
    ob.rotation_euler = rot
    ob.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return finish(ob, mat)


def bar(name, p1, p2, radius, mat, verts=20, r2=None):
    p1, p2 = Vector(p1), Vector(p2)
    delta = p2 - p1
    if delta.length < 0.0001:
        return None
    if r2 is None:
        ob = cyl(name, (p1 + p2) / 2, radius, delta.length, mat, verts=verts)
    else:
        ob = cone(name, (p1 + p2) / 2, radius, r2, delta.length, mat, verts=verts)
    ob.rotation_mode = "QUATERNION"
    ob.rotation_quaternion = delta.to_track_quat("Z", "Y")
    bpy.context.view_layer.update()
    return ob


def polygon(name, points, mat):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p) for p in points], [], [list(range(len(points)))])
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(mat)
    return ob


def checkered_dome(name, loc, radius, mats, columns=10, rows=5, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=columns * 2, ring_count=rows * 2,
                                         radius=radius, location=loc)
    ob = bpy.context.object
    ob.name = name
    for m in mats:
        ob.data.materials.append(m)
    ob.scale = scale
    for poly in ob.data.polygons:
        c = poly.center
        lon = math.atan2(c.y, c.x)
        col = int(((lon + math.pi) / math.tau) * columns)
        lat = math.acos(max(-1.0, min(1.0, c.z / radius)))
        row = int((lat / math.pi) * rows)
        poly.material_index = (col + row) % len(mats)
        poly.use_smooth = True
    return ob


def tube(name, points, radius, mat, cyclic=False):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for bp, co in zip(spline.bezier_points, points):
        bp.co = Vector(co)
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    spline.use_cyclic_u = cyclic
    curve.bevel_depth = radius
    curve.bevel_resolution = 4
    curve.use_fill_caps = True
    ob = bpy.data.objects.new(name, curve)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat)
    return ob


def mix(a, b, t):
    return tuple(a[i] * (1.0 - t) + b[i] * t for i in range(3))


def shade(rgb, factor):
    return tuple(min(1.0, max(0.0, c * factor)) for c in rgb)


# ---------------------------------------------------------------- head frame

class Head:
    def __init__(self, center, rx, ry, rz, s):
        self.c = center
        self.rx = rx
        self.ry = ry
        self.rz = rz
        self.s = s

    def surface(self, x, z, inset=0.0):
        t = 1.0 - (x / self.rx) ** 2 - ((z - self.c.z) / self.rz) ** 2
        return -self.ry * math.sqrt(max(t, 0.0)) + inset

    def point(self, x, z, inset=0.0):
        return Vector((x, self.surface(x, z, inset), z))

    def taper(self, z):
        t = max(0.0, (self.c.z - z) / self.rz)
        return 1.0 - 0.35 * max(0.0, (t - 0.35) / 0.65) ** 1.8

    def surface_t(self, x, z, inset=0.0):
        f = self.taper(z)
        return self.surface(x / f, z, 0.0) * f + inset

    def point_t(self, x, z, inset=0.0):
        return Vector((x, self.surface_t(x, z, inset), z))


def head_frame(bones, factor=1.0):
    head0, head1 = bones["head"]
    length = (head1 - head0).length * factor
    s = length / 1.55
    center = head0 + (head1 - head0) * 0.70
    return Head(center, 1.00 * s, 0.88 * s, 1.02 * s, s)


# ------------------------------------------------------------------- the face
#
#  Everything below replaces the old primitive-built hero.  The head is a
#  custom superellipsoid "mask", the grin and eyes are modelled as separate
#  painted shells, and the hair / ruff are built from swept locks and folded
#  cloth panels instead of smooth spheres.

import bmesh
from mathutils import Matrix

# relative head profile: z / half width / front depth, measured in head radii
HEAD_W = (
    (-1.44, 0.012), (-1.38, 0.055), (-1.30, 0.13), (-1.22, 0.24),
    (-1.14, 0.36), (-1.06, 0.47), (-0.98, 0.57), (-0.90, 0.66),
    (-0.80, 0.78), (-0.68, 0.91), (-0.55, 0.98), (-0.35, 1.00),
    (0.00, 1.00), (0.30, 0.98), (0.55, 0.93), (0.74, 0.84),
    (0.88, 0.69), (0.97, 0.47), (1.02, 0.24),
)
HEAD_D = (
    (-1.44, 0.05), (-1.38, 0.14), (-1.30, 0.26), (-1.22, 0.38),
    (-1.14, 0.50), (-1.06, 0.60), (-0.98, 0.68), (-0.90, 0.75),
    (-0.80, 0.82), (-0.68, 0.87), (-0.55, 0.90), (-0.35, 0.93),
    (0.00, 0.94), (0.30, 0.92), (0.55, 0.88), (0.74, 0.80),
    (0.88, 0.67), (0.97, 0.48), (1.02, 0.24),
)


def _smooth_profile(zz, table):
    if zz <= table[0][0]:
        return table[0][1]
    if zz >= table[-1][0]:
        return table[-1][1]
    for i in range(len(table) - 1):
        z0, v0 = table[i]
        z1, v1 = table[i + 1]
        if z0 <= zz <= z1:
            t = (zz - z0) / (z1 - z0)
            t = t * t * (3.0 - 2.0 * t)
            return v0 + (v1 - v0) * t
    return table[-1][1]


def _super_ring(cx, cy, z, rx, ry, n=3.0, segs=24, phase=0.0):
    """Horizontal superellipse ring.  n>2 flattens the front and sides."""
    pts = []
    for i in range(segs):
        a = math.tau * i / segs + phase
        ca, sa = math.cos(a), math.sin(a)
        x = rx * math.copysign(abs(ca) ** (2.0 / n), ca)
        y = ry * math.copysign(abs(sa) ** (2.0 / n), sa)
        pts.append(Vector((cx + x, cy + y, z)))
    return pts


def _recalc(ob):
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.update()


def loft(name, rings, mat, cap=True, smooth_shade=True):
    """Build a quad tube through equal-length rings of points."""
    if not rings or len(rings) < 2:
        return None
    segs = len(rings[0])
    verts = []
    for ring in rings:
        verts.extend(tuple(v) for v in ring)
    faces = []
    for i in range(len(rings) - 1):
        for j in range(segs):
            a = i * segs + j
            b = i * segs + (j + 1) % segs
            c = (i + 1) * segs + (j + 1) % segs
            d = (i + 1) * segs + j
            faces.append((a, b, c, d))
    if cap:
        faces.append(tuple(range(segs - 1, -1, -1)))
        base = (len(rings) - 1) * segs
        faces.append(tuple(base + j for j in range(segs)))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(mat)
    _recalc(ob)
    if smooth_shade:
        smooth(ob)
    return ob


def sweep(name, points, radii, mat, sides=8, flatten=1.0, smooth_shade=True):
    """Round tapered tube along an arbitrary polyline (parallel transport)."""
    pts = [Vector(p) for p in points]
    if len(pts) < 2:
        return None
    tangents = []
    for i in range(len(pts)):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == len(pts) - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        if t.length < 0.00001:
            t = Vector((0, 0, 1))
        tangents.append(t.normalized())
    ref = Vector((0, 0, 1))
    if abs(tangents[0].dot(ref)) > 0.92:
        ref = Vector((0, 1, 0))
    nrm = (ref - tangents[0] * ref.dot(tangents[0])).normalized()
    rings = []
    for i, p in enumerate(pts):
        t = tangents[i]
        if i > 0:
            q = tangents[i - 1].rotation_difference(t)
            nrm = q @ nrm
            nrm = (nrm - t * nrm.dot(t)).normalized()
        b = t.cross(nrm).normalized()
        r = max(float(radii[i]), 0.0004)
        ring = []
        for j in range(sides):
            a = math.tau * j / sides
            ring.append(p + nrm * (math.cos(a) * r) + b * (math.sin(a) * r * flatten))
        rings.append(ring)
    return loft(name, rings, mat, cap=True, smooth_shade=smooth_shade)


def smooth_sweep(name, points, radii, mat, sides=9, flatten=0.95, subdiv=3):
    """Catmull-Rom smoothed version of sweep, for flowing hair locks."""
    pts = [Vector(p) for p in points]
    rads = list(radii)
    if len(pts) < 2:
        return None
    dense = []
    dense_r = []
    for i in range(len(pts) - 1):
        p0 = pts[max(i - 1, 0)]
        p1 = pts[i]
        p2 = pts[i + 1]
        p3 = pts[min(i + 2, len(pts) - 1)]
        for s in range(subdiv):
            t = s / float(subdiv)
            pos = 0.5 * ((2.0 * p1) + (-p0 + p2) * t
                         + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
                         + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)
            dense.append(pos)
            dense_r.append(rads[i] * (1.0 - t) + rads[i + 1] * t)
    dense.append(pts[-1])
    dense_r.append(rads[-1])
    return sweep(name, dense, dense_r, mat, sides=sides, flatten=flatten)


def ellipsoid(name, center, xaxis, yaxis, zaxis, rx, ry, rz, mat, segs=24):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=max(10, segs // 2),
                                         radius=1.0, location=(0, 0, 0))
    ob = bpy.context.object
    ob.name = name
    c = Vector(center)
    xa, ya, za = Vector(xaxis), Vector(yaxis), Vector(zaxis)
    for v in ob.data.vertices:
        v.co = c + xa * (v.co.x * rx) + ya * (v.co.y * ry) + za * (v.co.z * rz)
    ob.data.update()
    return finish(ob, mat, True)


def join_objects(objs, name):
    objs = [o for o in objs if o is not None and o.name in bpy.data.objects]
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    return joined


class HeroHead(Head):
    """Head frame with the mask profile used by the new face."""

    def width_scale(self, z):
        return _smooth_profile((z - self.c.z) / self.rz, HEAD_W)

    def depth_scale(self, z):
        return _smooth_profile((z - self.c.z) / self.rz, HEAD_D)

    def front_y(self, x, z):
        w = max(self.width_scale(z), 0.02)
        d = max(self.depth_scale(z), 0.02)
        a = min(abs(x) / (self.rx * w), 1.0)
        return -self.ry * d * (1.0 - a ** 3.35) ** (1.0 / 3.35)

    def face_point(self, x, z, out=0.0):
        return Vector((x, self.front_y(x, z) - out, z))


def hero_head(bones):
    head0, head1 = bones["head"]
    s = (head1 - head0).length / 1.55
    center = head0 + (head1 - head0) * 0.70
    return HeroHead(center, 1.00 * s, 0.88 * s, 1.02 * s, s)


def build_head_mesh(head, mat):
    zs = []
    steps = 30
    for i in range(steps + 1):
        zs.append(-1.44 + (1.02 + 1.44) * i / steps)
    rings = []
    for zz in zs:
        w = _smooth_profile(zz, HEAD_W)
        d = _smooth_profile(zz, HEAD_D)
        rings.append(_super_ring(head.c.x, head.c.y, head.c.z + zz * head.rz,
                                 head.rx * w, head.ry * d, n=3.35, segs=28))
    return loft("Head shell", rings, mat, cap=True, smooth_shade=True)


def face_y(head, x, z, out=0.0):
    if hasattr(head, "front_y"):
        return head.front_y(x, z) - out
    return head.surface_t(x, z, -out)


def face_pos(head, x, z, out=0.0):
    return Vector((x, face_y(head, x, z, out), z))


def build_face(head, mats, cfg):
    parts = []
    s = head.s
    cz = head.c.z
    crease = mats.get("crease", mats["socket"])

    mouth_z = cz - 0.62 * head.rz
    nose_z = mouth_z + 0.25 * head.rz

    # ------------------------------------------------------------- eyes
    eye_z = cz + 0.34 * head.rz
    for side in (-1, 1):
        ex = side * 0.45 * s
        outer = (ex + side * 0.36 * s, eye_z + 0.16 * s)
        inner_up = (ex - side * 0.22 * s, eye_z - 0.00 * s)
        inner_low = (ex - side * 0.19 * s, eye_z - 0.24 * s)
        mid_up = (ex + side * 0.09 * s, eye_z + 0.09 * s)
        mid_low = (ex + side * 0.06 * s, eye_z - 0.09 * s)

        socket_pts = [
            face_pos(head, outer[0], outer[1], 0.0018 * s),
            face_pos(head, mid_up[0], mid_up[1], 0.0014 * s),
            face_pos(head, inner_up[0], inner_up[1], 0.0012 * s),
            face_pos(head, inner_low[0], inner_low[1], 0.0010 * s),
            face_pos(head, mid_low[0], mid_low[1], 0.0014 * s),
        ]
        if side < 0:
            socket_pts = list(reversed(socket_pts))
        parts.append((polygon("Eye paint", socket_pts, mats["skin_shadow"]), "head"))

        upper = [face_pos(head, outer[0], outer[1], 0.0085 * s),
                 face_pos(head, mid_up[0], mid_up[1], 0.0090 * s),
                 face_pos(head, inner_up[0], inner_up[1], 0.0085 * s)]
        lower = [face_pos(head, outer[0], outer[1] - 0.01 * s, 0.0080 * s),
                 face_pos(head, mid_low[0], mid_low[1], 0.0085 * s),
                 face_pos(head, inner_low[0], inner_low[1], 0.0080 * s)]
        parts.append((sweep("Upper lid", upper, [0.040 * s, 0.038 * s, 0.026 * s],
                            mats["ink"], sides=7, flatten=0.78), "head"))
        parts.append((sweep("Lower lid", lower, [0.032 * s, 0.030 * s, 0.020 * s],
                            mats["ink"], sides=7, flatten=0.72), "head"))
        glint = sphere("Eye glint", face_pos(head, ex + side * 0.060 * s,
                                             eye_z + 0.070 * s, 0.010 * s),
                       0.020 * s, mats["teeth"], segs=10)
        parts.append((glint, "head"))
        corner = sphere("Eye corner", face_pos(head, outer[0], outer[1], 0.006 * s),
                        0.032 * s, mats["ink"], segs=12, scale=(1.0, 0.65, 0.8))
        parts.append((corner, "head"))

        brow = [face_pos(head, ex + side * 0.31 * s, eye_z + 0.20 * s, 0.002 * s),
                face_pos(head, ex + side * 0.15 * s, eye_z + 0.155 * s, 0.002 * s),
                face_pos(head, ex - side * 0.10 * s, eye_z + 0.075 * s, 0.002 * s)]
        parts.append((sweep("Brow crease", brow, [0.009 * s, 0.012 * s, 0.007 * s],
                            crease, sides=6), "head"))

    # angry frown creases between the brows
    for side in (-1, 1):
        fr = [face_pos(head, side * 0.055 * s, eye_z + 0.12 * s, 0.0015 * s),
              face_pos(head, side * 0.095 * s, eye_z + 0.20 * s, 0.0015 * s)]
        parts.append((sweep("Frown", fr, [0.011 * s, 0.006 * s], crease, sides=6), "head"))

    # ------------------------------------------------------------- nose
    nose_c = Vector((0, head.front_y(0, nose_z) - 0.082 * s, nose_z))
    nose = sphere("Nose", nose_c, 0.326 * s, mats["nose"], segs=36,
                  scale=(1.05, 1.0, 0.97))
    parts.append((nose, "head"))

    # ------------------------------------------------------------- cheeks
    for side in (-1, 1):
        c1 = [face_pos(head, side * 0.10 * s, nose_z - 0.055 * s, 0.0015 * s),
              face_pos(head, side * 0.235 * s, nose_z - 0.14 * s, 0.0015 * s),
              face_pos(head, side * 0.34 * s, mouth_z + 0.16 * head.rz, 0.0015 * s),
              face_pos(head, side * 0.40 * s, mouth_z + 0.30 * head.rz, 0.0015 * s)]
        parts.append((sweep("Cheek crease", c1, [0.011 * s, 0.014 * s, 0.012 * s, 0.006 * s],
                            crease, sides=6), "head"))
        c2 = [face_pos(head, side * 0.40 * s, mouth_z + 0.28 * head.rz, 0.0015 * s),
              face_pos(head, side * 0.42 * s, mouth_z - 0.11 * head.rz, 0.0015 * s),
              face_pos(head, side * 0.27 * s, mouth_z - 0.34 * head.rz, 0.0015 * s)]
        parts.append((sweep("Jaw crease", c2, [0.012 * s, 0.011 * s, 0.006 * s],
                            crease, sides=6), "head"))

    # vertical chin grooves
    for gx in (-0.20, 0.0, 0.20):
        z0 = mouth_z - 0.18 * head.rz
        z1 = cz - 1.34 * head.rz
        pts = [face_pos(head, gx * s, z0, 0.0015 * s),
               face_pos(head, gx * s * 0.48, z1, 0.0012 * s)]
        parts.append((sweep("Chin groove", pts, [0.010 * s, 0.005 * s], crease, sides=5),
                      "head"))

    # projecting lower jaw so the chin reads in front of the starched collar
    chin_rows = (
        (2.960, 0.230, 0.080, -0.265),
        (2.925, 0.215, 0.100, -0.285),
        (2.890, 0.180, 0.100, -0.300),
        (2.845, 0.120, 0.075, -0.315),
        (2.800, 0.045, 0.032, -0.325),
    )
    chin_rings = [_super_ring(0, cy, z, w, d, n=2.6, segs=22)
                  for z, w, d, cy in chin_rows]
    parts.append((loft("Chin wedge", chin_rings, mats["skin"], cap=True), "head"))
    for gx in (-0.075, 0.075):
        pts = []
        for z, w, d, cy in chin_rows[:-1]:
            pts.append(Vector((gx * (w / 0.230), cy - d * 0.985, z + 0.004)))
        parts.append((sweep("Chin wedge fold", pts, [0.004] * len(pts),
                            crease, sides=4), "head"))

    parts.extend(build_hero_grin(head, mats, cfg))
    return parts


def build_hero_grin(head, mats, cfg):
    """Wide painted grin: dark border, near-black cavity and chunky teeth."""
    parts = []
    s = head.s
    half_w = 1.00 * head.rx
    mouth_z = head.c.z - 0.62 * head.rz
    open_h = 0.33 * head.rz
    lift = 0.40 * head.rz

    def upper(t):
        return mouth_z + lift * t * t + open_h * 0.5 * (1.0 - t * t)

    def lower(t):
        return mouth_z + lift * t * t - open_h * 0.5 * (1.0 - t * t)

    steps = 33
    ts = [-1.0 + 2.0 * i / (steps - 1) for i in range(steps)]
    border_up = [(t * half_w * 1.015, upper(t) + 0.022 * head.rz) for t in ts]
    border_lo = [(t * half_w * 1.015, lower(t) - 0.028 * head.rz) for t in ts]
    border_pts = [Vector((x, face_y(head, x, z) - 0.004 * s, z))
                  for x, z in border_up]
    border_pts += [Vector((x, face_y(head, x, z) - 0.004 * s, z))
                   for x, z in reversed(border_lo)]
    parts.append((polygon("Grin border", border_pts,
                          mats.get("lip", mats["mouth"])), "head"))

    cav_up = [(t * half_w * 0.975, upper(t) + 0.004 * head.rz) for t in ts]
    cav_lo = [(t * half_w * 0.975, lower(t) - 0.006 * head.rz) for t in ts]
    cav = [Vector((x, face_y(head, x, z) - 0.008 * s, z)) for x, z in cav_up]
    cav += [Vector((x, face_y(head, x, z) - 0.008 * s, z)) for x, z in reversed(cav_lo)]
    parts.append((polygon("Mouth cavity", cav, mats["mouth"]), "head"))

    for label, edge, rad in (("Lip upper", upper, 0.052), ("Lip lower", lower, 0.046)):
        pts = [face_pos(head, t * half_w * 1.015, edge(t), 0.012 * s) for t in ts]
        parts.append((sweep(label, pts, [rad * s] * steps, mats["lip"], sides=8,
                            flatten=0.85), "head"))

    for side in (-1, 1):
        corner = sphere("Grin corner",
                        face_pos(head, side * half_w * 1.015, mouth_z + lift, 0.008 * s),
                        0.049 * s, mats["lip"], segs=12)
        parts.append((corner, "head"))
        hook = [face_pos(head, side * half_w * 1.00, mouth_z + lift, 0.008 * s),
                face_pos(head, side * half_w * 1.06, mouth_z + lift + 0.07 * head.rz, 0.006 * s)]
        parts.append((sweep("Grin hook", hook, [0.028 * s, 0.010 * s],
                            mats["lip"], sides=6), "head"))

    teeth = 12
    for i in range(teeth):
        t = -0.90 + 1.80 * i / (teeth - 1)
        x = t * half_w
        op = max(upper(t) - lower(t), 0.012 * head.rz)
        th = max(0.040 * head.rz, op * 0.90)
        top = upper(t) - 0.05 * op
        zc = top - th * 0.5
        wcell = (1.80 * half_w / teeth)
        tw = wcell * RNG.uniform(0.86, 0.99)
        th = th * RNG.uniform(0.82, 1.10)
        y = face_y(head, x, zc) - 0.016 * s
        ob = box("Tooth", (x, y, zc), (tw, 0.030 * s, th), mats["teeth"],
                 bevel=0.006 * s, segs=2)
        parts.append((ob, "head"))
    # thin shadow line where the teeth meet the upper lip
    gum = [face_pos(head, t * half_w * 0.90, upper(t) - 0.12 * (upper(t) - lower(t)),
                    0.011 * s) for t in ts[2:-2]]
    parts.append((sweep("Gum line", gum, [0.006 * s] * len(gum), mats["mouth"],
                        sides=5), "head"))
    return parts


def build_grin(head, mats, cfg):
    # compatibility for the boss restyle (they pass a plain Head frame)
    return build_hero_grin(head, mats, cfg)


# --------------------------------------------------------------------- hair

def hp(head, x, y, z):
    """s-unit coordinates relative to the head centre -> world point."""
    return head.c + Vector((x * head.s, y * head.s, z * head.s))


def build_hair(head, mats, color_key="hair", curls=8, side_scale=1.0):
    """Layered swept locks and curls built around a dark inner mass."""
    parts = []
    s = head.s
    cz = head.c.z
    hair = mats[color_key]
    hair_light = mats.get("hair_light", hair)
    hair_mid = mats.get("hair_mid", hair)
    hair_dark = mats.get("hair_dark", hair)

    parts.append((sphere("Hair back",
                         (head.c.x, head.c.y + 0.38 * s, cz - 0.08 * s),
                         0.78 * s, hair_dark, segs=24,
                         scale=(1.45, 0.65, 1.42)), "head"))
    for side in (-1, 1):
        parts.append((sphere("Hair core",
                             (head.c.x + side * 1.18 * s, head.c.y + 0.10 * s,
                              cz - 0.10 * s),
                             0.62 * s, hair_mid, segs=20,
                             scale=(0.95, 0.80, 1.26)), "head"))

        # long S-curved locks that build the outer silhouette
        for i in range(10):
            rz = RNG.uniform(-0.62, 0.60)
            ry = RNG.uniform(-0.22, 0.36)
            rx = RNG.uniform(0.58, 0.92)
            reach = RNG.uniform(0.62, 1.00) * side_scale
            zend = rz + RNG.uniform(-0.78, 0.55)
            p0 = hp(head, side * rx, ry, rz)
            p1 = hp(head, side * (rx + 0.22), ry + RNG.uniform(-0.08, 0.10),
                    rz + RNG.uniform(-0.02, 0.16))
            p2 = hp(head, side * (rx + 0.48), ry + RNG.uniform(-0.12, 0.14),
                    (rz + zend) * 0.55)
            p3 = hp(head, side * (rx + 0.52 + reach * 0.55),
                    ry + RNG.uniform(-0.14, 0.16),
                    zend + RNG.uniform(-0.12, 0.10))
            p4 = hp(head, side * (rx + 0.54 + reach),
                    ry + RNG.uniform(-0.10, 0.20),
                    zend + RNG.uniform(-0.25, 0.05))
            p5 = hp(head, side * (rx + 0.44 + reach),
                    ry + RNG.uniform(-0.10, 0.18),
                    zend + RNG.uniform(-0.10, 0.20))
            base = RNG.uniform(0.195, 0.265) * side_scale
            mat = hair_light if i % 3 == 0 else (hair if i % 4 else hair_mid)
            parts.append((smooth_sweep("Hair lock", [p0, p1, p2, p3, p4, p5],
                                       [base * s, base * 0.96 * s, base * 0.82 * s,
                                        base * 0.62 * s, base * 0.34 * s, 0.020 * s],
                                       mat, sides=9, flatten=0.95), "head"))

        # fat curled locks covering the front of the side mass
        for i in range(8):
            cx = side * RNG.uniform(0.72, 1.55)
            cy = RNG.uniform(-0.44, -0.20)
            czz = RNG.uniform(-0.72, 0.55)
            p0 = hp(head, cx, cy, czz)
            p1 = hp(head, cx + side * 0.07, cy - 0.02, czz - 0.10)
            p2 = hp(head, cx + side * 0.18, cy - 0.04, czz - 0.20)
            p3 = hp(head, cx + side * 0.29, cy - 0.03, czz - 0.12)
            p4 = hp(head, cx + side * 0.31, cy - 0.05, czz + 0.02)
            base = RNG.uniform(0.185, 0.245)
            mat = hair_light if i % 3 == 0 else hair
            parts.append((smooth_sweep("Hair front curl", [p0, p1, p2, p3, p4],
                                       [base * s, base * 0.98 * s, base * 0.82 * s,
                                        base * 0.55 * s, 0.024 * s],
                                       mat, sides=9, flatten=0.95), "head"))

        # crown curls filling the gap between the cap and the side mass
        for i in range(2):
            x0 = RNG.uniform(0.40, 0.62)
            z0 = RNG.uniform(0.46, 0.58)
            p0 = hp(head, side * x0, RNG.uniform(-0.10, 0.12), z0)
            p1 = hp(head, side * (x0 + 0.16), RNG.uniform(-0.10, 0.16), z0 + 0.15)
            p2 = hp(head, side * (x0 + 0.38), RNG.uniform(-0.05, 0.22), z0 + 0.10)
            p3 = hp(head, side * (x0 + 0.52), RNG.uniform(-0.10, 0.20), z0 - 0.06)
            parts.append((smooth_sweep("Hair crown curl", [p0, p1, p2, p3],
                                       [0.160 * s, 0.150 * s, 0.110 * s, 0.030 * s],
                                       hair if i % 2 else hair_light, sides=9,
                                       flatten=0.95), "head"))

        # broad locks across the smooth side of the rear hair mass
        for i in range(4):
            y0 = RNG.uniform(0.26, 0.48)
            z0 = RNG.uniform(-0.42, 0.42)
            p0 = hp(head, side * RNG.uniform(0.30, 0.48), y0, z0 + 0.24)
            p1 = hp(head, side * RNG.uniform(0.56, 0.74), y0 + 0.24, z0 + 0.14)
            p2 = hp(head, side * RNG.uniform(0.76, 0.94), y0 + 0.44, z0 - 0.06)
            p3 = hp(head, side * RNG.uniform(0.86, 1.00), y0 + 0.56, z0 - 0.26)
            parts.append((smooth_sweep("Hair side-back lock", [p0, p1, p2, p3],
                                       [0.180 * s, 0.155 * s, 0.105 * s, 0.022 * s],
                                       hair if i % 3 else hair_light, sides=9,
                                       flatten=0.95), "head"))

        # locks hanging toward the ruff
        for i in range(5):
            cx = side * RNG.uniform(0.70, 1.45)
            cy = RNG.uniform(-0.32, 0.12)
            z0 = RNG.uniform(-0.30, 0.15)
            p0 = hp(head, cx, cy, z0)
            p1 = hp(head, cx + side * 0.10, cy - 0.03, z0 - 0.30)
            p2 = hp(head, cx + side * 0.16, cy - 0.02, z0 - 0.64)
            p3 = hp(head, cx + side * 0.10, cy - 0.01, z0 - 0.88)
            parts.append((smooth_sweep("Hair drop", [p0, p1, p2, p3],
                                       [0.150 * s, 0.120 * s, 0.078 * s, 0.018 * s],
                                       hair if i % 2 else hair_mid, sides=8,
                                       flatten=0.95), "head"))

        # small embedded ringlets
        for i in range(curls):
            cx = side * RNG.uniform(1.0, 1.68)
            cy = RNG.uniform(-0.46, -0.20)
            czz = RNG.uniform(-0.68, 0.55)
            rad = RNG.uniform(0.045, 0.075) * side_scale
            turns = RNG.uniform(1.1, 1.7)
            pts = []
            steps = 9
            for k in range(steps):
                u = k / (steps - 1.0)
                a = math.tau * turns * u
                rr = rad * (1.0 - 0.5 * u)
                pts.append(hp(head, cx + math.cos(a) * rr * 0.8,
                              cy - 0.02 + math.sin(a) * 0.015,
                              czz + math.sin(a) * rr))
            parts.append((sweep("Hair ringlet", pts,
                                [0.024 * s * (1.0 - 0.5 * k / 8) for k in range(steps)],
                                hair_light if i % 2 == 0 else hair, sides=5), "head"))


    # locks behind the head for a full side / back silhouette
    for i in range(12):
        sx = RNG.uniform(-0.95, 0.95)
        z0 = RNG.uniform(-0.55, 0.65)
        p0 = hp(head, sx * 0.75, 0.72, z0)
        p1 = hp(head, sx * 1.05, 0.96, z0 + RNG.uniform(-0.3, 0.3))
        p2 = hp(head, sx * 1.22, 1.14, z0 + RNG.uniform(-0.5, 0.35))
        parts.append((smooth_sweep("Hair back lock", [p0, p1, p2],
                                   [0.17 * s, 0.12 * s, 0.016 * s],
                                   hair if i % 2 else hair_mid,
                                   sides=8, flatten=0.95), "head"))
    # thick central back locks so the rear silhouette is not a smooth shell
    for i in range(6):
        sx = RNG.uniform(-0.45, 0.45)
        z0 = RNG.uniform(-0.45, 0.55)
        p0 = hp(head, sx, 0.75, z0)
        p1 = hp(head, sx * 1.15, 1.00, z0 + RNG.uniform(-0.05, 0.22))
        p2 = hp(head, sx * 1.28, 1.18, z0 + RNG.uniform(-0.10, 0.12))
        p3 = hp(head, sx * 1.15, 1.28, z0 - RNG.uniform(0.10, 0.30))
        parts.append((smooth_sweep("Hair back crown lock", [p0, p1, p2, p3],
                                   [0.180 * s, 0.150 * s, 0.100 * s, 0.022 * s],
                                   hair if i % 2 else hair_light, sides=9,
                                   flatten=0.95), "head"))

    for side in (-1, 1):
        for i in range(3):
            cx = side * RNG.uniform(0.25, 0.75)
            cy = RNG.uniform(0.85, 1.15)
            czz = RNG.uniform(-0.35, 0.45)
            rad = RNG.uniform(0.045, 0.070)
            pts = []
            for k in range(9):
                u = k / 8.0
                a = math.tau * 1.35 * u
                rr = rad * (1.0 - 0.5 * u)
                pts.append(hp(head, cx + math.cos(a) * rr * 0.8,
                              cy + math.sin(a) * 0.015,
                              czz + math.sin(a) * rr))
            parts.append((sweep("Hair back ringlet", pts,
                                [0.022 * s * (1.0 - 0.5 * k / 8) for k in range(9)],
                                hair_light if i % 2 == 0 else hair, sides=5), "head"))
    return parts


# ---------------------------------------------------------------------- hats

def _tilt_group(objs, pivot, rx_deg, ry_deg):
    pivot = Vector(pivot)
    M = (Matrix.Translation(pivot)
         @ Matrix.Rotation(math.radians(rx_deg), 4, "X")
         @ Matrix.Rotation(math.radians(ry_deg), 4, "Y")
         @ Matrix.Translation(-pivot))
    for ob in objs:
        ob.matrix_world = M @ ob.matrix_world
    bpy.context.view_layer.update()


def build_hat(head, mats, style):
    parts = []
    s = head.s
    if style == "cap":
        base_z = head.c.z + 0.49 * head.rz
        pivot = (head.c.x, head.c.y, base_z)
        dome = checkered_dome("Cap dome",
                              (head.c.x, head.c.y + 0.01 * s, base_z + 0.06 * s),
                              0.84 * s,
                              (mats["cap_cream"], mats["cap_red"],
                               mats["cap_navy"], mats["cap_tan"]),
                              columns=14, rows=5, scale=(1.0, 1.03, 0.80))
        knob_stem = cyl("Cap stem", (head.c.x, head.c.y + 0.01 * s,
                                     base_z + 0.78 * s), 0.048 * s, 0.12 * s,
                        mats["hat_dark"], verts=14)
        knob = sphere("Cap knob", (head.c.x, head.c.y + 0.01 * s,
                                   base_z + 0.86 * s), 0.064 * s,
                      mats["hat_dark"], segs=14)
        objs = [dome, knob_stem, knob]
        _tilt_group(objs, pivot, 6.0, -7.0)
        parts.extend([(ob, "head") for ob in objs])
    elif style == "cone":
        base = head.c.z + 0.72 * head.rz
        brim = cyl("Hat brim", (0, 0.0, base), 0.58 * s, 0.045 * s,
                   mats["hat_dark"], verts=36)
        lower = cone("Hat cone", (0, 0.0, base + 0.35 * s), 0.55 * s, 0.18 * s,
                     0.72 * s, mats["hat"], verts=32)
        upper = cone("Hat tip", (0.10 * s, 0.0, base + 0.85 * s), 0.18 * s, 0.015 * s,
                     0.40 * s, mats["hat"], rot=(0, math.radians(18), 0), verts=24)
        band = torus("Hat band", (0, 0.0, base + 0.10 * s), 0.51 * s, 0.045 * s,
                     mats["hat_band"], mseg=32, nseg=8)
        parts.extend([(brim, "head"), (lower, "head"), (upper, "head"), (band, "head")])
    else:
        base = head.c.z + 0.82 * head.rz
        parts.append((cyl("Hat brim", (0, 0.0, base), 0.56 * s, 0.05 * s,
                          mats["hat"], verts=32), "head"))
        parts.append((cyl("Hat crown", (0, 0.0, base + 0.18 * s), 0.45 * s,
                          0.30 * s, mats["hat"], verts=32), "head"))
    return parts


# ------------------------------------------------------------------- the ruff

def make_petal(name, L, W, T, mat, mat_crease=None, ush=8, vsh=6):
    """Closed folded cloth lobe: rounded shoulder, ridge and rounded tip."""
    verts = []
    top = []
    bot = []
    nrow = vsh + 1
    for i in range(ush + 1):
        u = i / ush
        hw = W * math.sin(math.pi * (0.055 + 0.90 * u)) ** 0.55
        if u > 0.93:
            hw *= max(0.035, (1.0 - u) / 0.07) ** 0.65
        for j in range(nrow):
            v = -1.0 + 2.0 * j / vsh
            x = v * hw
            y = u * L
            ridge = T * (0.55 + 1.05 * (1.0 - v * v) * math.sin(math.pi * u) ** 0.7)
            top.append((x, y, ridge))
            bot.append((x, y, -T * 0.55))
    verts = top + bot
    faces = []
    n = len(top)
    for i in range(ush):
        for j in range(vsh):
            a = i * nrow + j
            b = a + 1
            c = (i + 1) * nrow + j + 1
            d = (i + 1) * nrow + j
            faces.append((a, b, c, d))
            faces.append((a + n, d + n, c + n, b + n))
    for i in range(ush):
        a = i * nrow
        b = (i + 1) * nrow
        faces.append((a, b, b + n, a + n))
        a = i * nrow + vsh
        b = (i + 1) * nrow + vsh
        faces.append((a + n, b + n, b, a))
    for j in range(vsh):
        a = j
        b = j + 1
        faces.append((a + n, b + n, b, a))
        a = ush * nrow + j
        b = a + 1
        faces.append((a, b, b + n, a + n))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(mat)
    if mat_crease is not None:
        ob.data.materials.append(mat_crease)
        for poly in ob.data.polygons:
            if poly.material_index == 0 and poly.center.z > 0.0:
                # only the two central strips of the top face read as a fold
                if abs(poly.center.x) < W * 0.16:
                    poly.material_index = 1
    _recalc(ob)
    smooth(ob)
    return ob


def place_petal(ob, center, angle, tilt, root_rad, root_z, twist=0.0):
    c = Vector(center) + Vector((math.cos(angle) * root_rad,
                                math.sin(angle) * root_rad, root_z))
    radial = Vector((math.cos(angle), math.sin(angle), 0.0))
    tangent = Vector((-math.sin(angle), math.cos(angle), 0.0))
    if twist:
        q = Matrix.Rotation(twist, 3, radial)
        tangent = (q @ tangent).normalized()
    ydir = (radial * math.cos(tilt) - Vector((0, 0, 1)) * math.sin(tilt)).normalized()
    zdir = (radial * math.sin(tilt) + Vector((0, 0, 1)) * math.cos(tilt)).normalized()
    M = Matrix(((tangent.x, ydir.x, zdir.x, c.x),
                (tangent.y, ydir.y, zdir.y, c.y),
                (tangent.z, ydir.z, zdir.z, c.z),
                (0, 0, 0, 1)))
    ob.data.transform(M)
    return ob


def build_hero_ruff(center, mats):
    """Two layers of big starched cloth lobes plus an upright back fan."""
    parts = []
    center = Vector(center)
    base_z = center.z - 0.16

    parts.append((cone("Ruff neck", (0, 0, base_z + 0.09), 0.26, 0.18, 0.26,
                       mats["cream"], verts=32), "spine"))
    parts.append((cyl("Ruff throat fill", (0, 0, base_z + 0.025), 0.270, 0.55,
                     mats["cream"], verts=28), "spine"))
    parts.append((ellipsoid("Ruff chest bib", (0, 0, base_z + 0.14),
                            Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)),
                            0.55, 0.28, 0.30, mats["cream"], segs=28), "spine"))
    fan = [Vector((0, 0, base_z + 0.12))]
    for i in range(17):
        a = math.pi * i / 16.0
        fan.append(Vector((0.52 * math.cos(a), 0.52 * math.sin(a), base_z + 0.12)))
    parts.append((polygon("Ruff back underlay", fan, mats["cream_shadow"]), "spine"))
    parts.append((cyl("Ruff underlay", (0, 0, base_z + 0.12), 0.300, 0.05,
                     mats["cream_shadow"], verts=32), "spine"))

    # upright fan behind the neck
    for i in range(7):
        ang = math.radians(30 + 120 * i / 6.0)
        ob = make_petal("Ruff stand", 0.36, 0.13, 0.022, mats["cream"],
                        None, ush=5, vsh=4)
        place_petal(ob, center, ang, math.radians(-58), 0.14, -0.04,
                    twist=math.radians(RNG.uniform(-7, 7)))
        parts.append((ob, "spine"))

    # outer tier of broad scalloped lobes
    count = 15
    for i in range(count):
        ang = math.tau * i / count
        frontness = max(0.0, -math.sin(ang))
        backness = max(0.0, math.sin(ang))
        tilt = math.radians(42 + 10 * frontness - 4 * backness)
        L = 0.64 + 0.02 * frontness
        root_z = 0.02 - 0.12 * frontness + 0.06 * backness
        ob = make_petal("Ruff lobe", L, 0.255, 0.030, mats["cream"],
                        None, ush=9, vsh=6)
        twist = math.radians(RNG.uniform(-5, 5))
        place_petal(ob, center, ang, tilt, 0.24, root_z, twist=twist)
        parts.append((ob, "spine"))
        fold = sweep("Ruff fold",
                     [Vector((0, 0.20 * L, 0.040)),
                      Vector((0, 0.55 * L, 0.045)),
                      Vector((0, 0.90 * L, 0.022))],
                     [0.008, 0.009, 0.004], mats["cream_shadow"], sides=4)
        place_petal(fold, center, ang, tilt, 0.24, root_z, twist=twist)
        parts.append((fold, "spine"))
        for sx in (-0.075, 0.075):
            side_fold = sweep("Ruff side fold",
                              [Vector((sx, 0.20 * L, 0.032)),
                               Vector((sx * 0.85, 0.55 * L, 0.034)),
                               Vector((sx * 0.45, 0.86 * L, 0.014))],
                              [0.005, 0.006, 0.003], mats["cream_shadow"],
                              sides=4)
            place_petal(side_fold, center, ang, tilt, 0.24, root_z, twist=twist)
            parts.append((side_fold, "spine"))

    # shallow shoulder drapes hiding the sleeve caps
    for side in (-1, 1):
        ang = 0.0 if side > 0 else math.pi
        ob = make_petal("Shoulder drape", 0.46, 0.300, 0.026, mats["cream"],
                        None, ush=6, vsh=5)
        place_petal(ob, center, ang, math.radians(8), 0.28, 0.065,
                    twist=math.radians(side * 4))
        parts.append((ob, "spine"))

    # inner tier tucked under the gaps
    count2 = 13
    for i in range(count2):
        ang = math.tau * (i + 0.5) / count2
        frontness = max(0.0, -math.sin(ang))
        tilt = math.radians(55 + 6 * frontness)
        root_z = 0.01 - 0.10 * frontness
        ob = make_petal("Ruff under", 0.58, 0.235, 0.030,
                        mats["cream_shadow"], None, ush=8, vsh=5)
        place_petal(ob, center, ang, tilt, 0.16, root_z,
                    twist=math.radians(RNG.uniform(-5, 5)))
        parts.append((ob, "spine"))
    return parts


def build_spike_collar(center, mats):
    parts = []
    base_z = center.z - 0.10
    parts.append((cone("Collar base", (0, 0, base_z), 0.26, 0.18, 0.14,
                       mats["cream"], verts=28), "spine"))
    layers = (
        (14, 0.34, 0.00, 0.46, 0.26, 58.0),
        (11, 0.26, 0.10, 0.38, 0.21, 38.0),
    )
    for layer, (count, rad, zoff, length, width, tilt_deg) in enumerate(layers):
        tilt = math.radians(tilt_deg)
        for i in range(count):
            ang = (i / count) * math.tau + layer * 0.16
            radial = Vector((math.cos(ang), math.sin(ang), 0.0))
            direction = (radial * math.cos(tilt) - Vector((0, 0, math.sin(tilt)))).normalized()
            loc = (Vector((0, 0, base_z + zoff)) + radial * rad
                   + direction * (length * 0.45))
            ob = cone("Collar spike", loc, width, 0.005, length,
                      mats["cream"], verts=4, shade=False)
            ob.scale = (1.0, 0.32, 1.0)
            ob.rotation_mode = "QUATERNION"
            ob.rotation_quaternion = direction.to_track_quat("Z", "Y")
            parts.append((ob, "spine"))
    return parts


# ---------------------------------------------------------------- body / clothing

TORSO_ROWS = (
    (1.90, 0.265, 0.190), (2.02, 0.295, 0.205), (2.16, 0.325, 0.225),
    (2.30, 0.360, 0.240), (2.44, 0.385, 0.245), (2.58, 0.400, 0.238),
    (2.70, 0.410, 0.225), (2.80, 0.400, 0.205), (2.87, 0.300, 0.170),
    (2.91, 0.200, 0.130),
)


def torso_profile(z):
    if z <= TORSO_ROWS[0][0]:
        return TORSO_ROWS[0][1], TORSO_ROWS[0][2]
    if z >= TORSO_ROWS[-1][0]:
        return TORSO_ROWS[-1][1], TORSO_ROWS[-1][2]
    for i in range(len(TORSO_ROWS) - 1):
        z0, rx0, ry0 = TORSO_ROWS[i]
        z1, rx1, ry1 = TORSO_ROWS[i + 1]
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0)
            t = t * t * (3.0 - 2.0 * t)
            return rx0 + (rx1 - rx0) * t, ry0 + (ry1 - ry0) * t
    return TORSO_ROWS[-1][1], TORSO_ROWS[-1][2]


def torso_front(x, z):
    rx, ry = torso_profile(z)
    a = min(abs(x) / max(rx, 0.001), 1.0)
    return -ry * (1.0 - a ** 2.4) ** (1.0 / 2.4)


def torso_point(x, z, out=0.0):
    return Vector((x, torso_front(x, z) - out, z))


def build_lanky_body(bones, mats, cfg, shooter=False):
    """Tailored coat, starched waist, long limbs, sculpted hands and shoes."""
    parts = []
    s = cfg.get("s", 0.4516)

    # --------------------------------------------------------------- torso
    rings = []
    for z, rx, ry in TORSO_ROWS:
        rings.append(_super_ring(0, 0, z, rx, ry, n=2.5, segs=30))
    torso = loft("Jacket body", rings, mats["coat"], cap=True, smooth_shade=True)
    parts.append((torso, "spine"))

    # cream shirt in the V of the coat
    shirt_pts = [torso_point(0.0, 2.87, 0.006),
                 torso_point(0.075, 2.78, 0.006),
                 torso_point(0.055, 2.62, 0.006),
                 torso_point(0.0, 2.54, 0.006),
                 torso_point(-0.055, 2.62, 0.006),
                 torso_point(-0.075, 2.78, 0.006)]
    parts.append((polygon("Shirt V", shirt_pts, mats["shirt"]), "spine"))

    # collar band at the neck
    for zz, rad in ((2.87, 0.19), (2.82, 0.22)):
        parts.append((torus("Collar band", (0, 0, zz), rad, 0.022,
                            mats["shirt"], mseg=28, nseg=8), "spine"))

    # lapels: thin plates with a lighter edge
    for side in (-1, 1):
        pts = [torso_point(side * 0.012, 2.86, 0.006),
               torso_point(side * 0.135, 2.79, 0.006),
               torso_point(side * 0.105, 2.57, 0.006),
               torso_point(side * 0.038, 2.48, 0.006)]
        if side < 0:
            pts = list(reversed(pts))
        parts.append((polygon("Lapel", pts, mats["lapel"]), "spine"))
        edge = [torso_point(side * 0.012, 2.86, 0.010),
                torso_point(side * 0.135, 2.79, 0.010),
                torso_point(side * 0.105, 2.57, 0.010),
                torso_point(side * 0.038, 2.48, 0.010)]
        parts.append((sweep("Lapel piping", edge, [0.008] * 4,
                            mats["coat_light"], sides=5), "spine"))

    # double-breasted front seam
    seam = [torso_point(0.045, 2.82, 0.003), torso_point(0.045, 2.35, 0.003),
            torso_point(0.045, 1.99, 0.003)]
    parts.append((sweep("Coat seam", seam, [0.008, 0.007, 0.007],
                        mats["coat_light"], sides=5), "spine"))

    # brass buttons: four pairs
    for i in range(3):
        bz = 2.20 - i * 0.12
        for side in (-1, 1):
            bx = side * 0.10
            by = torso_front(bx, bz) - 0.020
            parts.append((sphere("Brass button", (bx, by, bz), 0.044,
                                 mats["gold"], segs=16, scale=(1.0, 0.55, 1.0)),
                          "spine"))
            parts.append((sphere("Button dimple", (bx, by - 0.022, bz),
                                 0.016, mats["gold_dark"], segs=10,
                                 scale=(1.0, 0.4, 1.0)), "spine"))

    # --------------------------------------------------------------- belt
    belt_rings = [_super_ring(0, 0, 1.86, 0.288, 0.213, n=2.4, segs=32),
                  _super_ring(0, 0, 1.90, 0.296, 0.220, n=2.4, segs=32),
                  _super_ring(0, 0, 1.95, 0.293, 0.217, n=2.4, segs=32)]
    parts.append((loft("Belt", belt_rings, mats["leather"], cap=True), "spine"))
    parts.append((box("Belt buckle", (0, -0.225, 1.905), (0.105, 0.035, 0.075),
                      mats["gold"], bevel=0.012, segs=2), "spine"))
    parts.append((box("Belt keeper", (0, -0.224, 1.905), (0.045, 0.045, 0.05),
                      mats["gold_dark"], bevel=0.008), "spine"))

    # --------------------------------------------------------------- coat skirt
    front_rows = (
        (1.92, 0.175, 0.195), (1.78, 0.185, 0.200), (1.58, 0.200, 0.210),
        (1.38, 0.215, 0.220), (1.22, 0.190, 0.205),
    )
    for side in (-1, 1):
        rings = []
        for z, rx, ry in front_rows:
            rings.append(_super_ring(side * 0.215, 0.0, z, rx, ry, n=2.3, segs=24))
        panel = loft("Coat front tail", rings, mats["coat"], cap=True)
        parts.append((panel, "spine"))
        hem = []
        for i in range(24):
            a = math.tau * i / 24
            hem.append(Vector((side * 0.215 + 0.195 * math.copysign(abs(math.cos(a)) ** 0.87, math.cos(a)),
                               0.210 * math.copysign(abs(math.sin(a)) ** 0.87, math.sin(a)),
                               1.22)))
        parts.append((sweep("Coat hem", hem + [hem[0]], [0.010] * 25,
                            mats["coat_light"], sides=5), "spine"))
        crease = [Vector((side * 0.215, -0.206, 1.90)),
                  Vector((side * 0.215, -0.216, 1.55)),
                  Vector((side * 0.215, -0.210, 1.25))]
        parts.append((sweep("Coat crease", crease, [0.009, 0.010, 0.007],
                            mats["coat_light"], sides=5), "spine"))

    back_rows = (
        (1.92, 0.295, 0.155), (1.78, 0.310, 0.165), (1.58, 0.330, 0.175),
        (1.38, 0.345, 0.185), (1.24, 0.330, 0.170),
    )
    rings = []
    for z, rx, ry in back_rows:
        rings.append(_super_ring(0, 0.085, z, rx, ry, n=2.4, segs=28))
    parts.append((loft("Coat back tail", rings, mats["coat"], cap=True), "spine"))
    parts.append((box("Back vent", (0, 0.255, 1.48), (0.012, 0.012, 0.40),
                      mats["coat_light"], bevel=0.004), "spine"))

    # --------------------------------------------------------------- neck
    parts.append((cyl("Neck", (0, 0, 2.94), 0.105, 0.20, mats["skin"], verts=22),
                  "spine"))

    # --------------------------------------------------------------- arms
    for side, suffix in ((1, "L"), (-1, "R")):
        up0, up1 = bones["upper_arm." + suffix]
        fo0, fo1 = bones["forearm." + suffix]
        ha0, ha1 = bones["hand." + suffix]
        shoulder_dir = (up1 - up0).normalized()
        parts.append((ellipsoid("Shoulder", up0 + shoulder_dir * 0.07,
                                Vector((0, 1, 0)),
                                shoulder_dir.cross(Vector((0, 1, 0))).normalized(),
                                shoulder_dir, 0.110, 0.118, 0.118,
                                mats["coat"], segs=22), "upper_arm." + suffix))
        parts.append((sweep("Upper sleeve",
                            [up0 + shoulder_dir * 0.05, up0 + (up1 - up0) * 0.55, up1],
                            [0.105, 0.095, 0.082], mats["coat"], sides=14,
                            flatten=0.88), "upper_arm." + suffix))
        parts.append((torus("Elbow seam", up1, 0.084, 0.012, mats["coat_light"],
                            rot=(0, 0, 0), mseg=18, nseg=6), "upper_arm." + suffix))
        parts.append((sweep("Forearm sleeve",
                            [fo0, fo0 + (fo1 - fo0) * 0.55, fo1],
                            [0.080, 0.071, 0.061], mats["coat"], sides=12,
                            flatten=0.9), "forearm." + suffix))

        fdir = (fo1 - fo0).normalized()
        parts.append((bar("Glove cuff", fo1 - fdir * 0.10, fo1 + fdir * 0.015,
                          0.100, mats["cuff"], verts=18, r2=0.086), "forearm." + suffix))
        parts.append((torus("Cuff edge", fo1 - fdir * 0.095, 0.100, 0.012,
                            mats["leather"], rot=(0, 0, 0), mseg=18, nseg=6),
                      "forearm." + suffix))

        # ------------------------------------------------------------ glove
        hdir = (ha1 - ha0).normalized()
        xaxis = Vector((1, 0, 0))
        xaxis = (xaxis - hdir * xaxis.dot(hdir)).normalized()
        yaxis = hdir.cross(xaxis).normalized()
        palm_c = ha0 + hdir * 0.110
        parts.append((ellipsoid("Glove palm", palm_c, xaxis, yaxis, hdir,
                                0.125, 0.078, 0.170, mats["glove"], segs=22),
                      "hand." + suffix))
        parts.append((ellipsoid("Glove thumb pad", palm_c - xaxis * 0.090 - yaxis * 0.030,
                                xaxis, yaxis, hdir, 0.055, 0.055, 0.085,
                                mats["glove"], segs=14), "hand." + suffix))

        lengths = (0.200, 0.260, 0.250, 0.200)
        offsets = (-0.083, -0.028, 0.028, 0.083)
        for fi, (off, ln) in enumerate(zip(offsets, lengths)):
            base = palm_c + xaxis * off + hdir * 0.105 + yaxis * 0.005
            p1 = base + hdir * (ln * 0.42) + yaxis * 0.012
            p2 = base + hdir * (ln * 0.78) + yaxis * 0.035
            p3 = base + hdir * ln + yaxis * 0.060
            rad = 0.042 if fi in (1, 2) else 0.038
            parts.append((sweep("Glove finger", [base, p1, p2, p3],
                                [rad, rad * 0.92, rad * 0.72, 0.011],
                                mats["glove"], sides=7, flatten=0.9),
                          "hand." + suffix))
        thumb0 = palm_c - xaxis * 0.105 + hdir * 0.020
        thumb1 = thumb0 + hdir * 0.070 - yaxis * 0.050
        thumb2 = thumb0 + hdir * 0.130 - yaxis * 0.100
        parts.append((sweep("Glove thumb", [thumb0, thumb1, thumb2],
                            [0.044, 0.036, 0.012], mats["glove"], sides=7),
                      "hand." + suffix))
        seam = [ha0 + hdir * 0.02 + yaxis * 0.05,
                palm_c + yaxis * 0.055 + hdir * 0.01,
                palm_c + yaxis * 0.05 + hdir * 0.10]
        parts.append((sweep("Glove seam", seam, [0.006, 0.007, 0.005],
                            mats["glove_dark"], sides=5), "hand." + suffix))

        # ------------------------------------------------------------ legs
        th0, th1 = bones["thigh." + suffix]
        leg_dir = (th0 - th1).normalized()
        knee = th0 + (th1 - th0) * 0.55 + Vector((0, -0.015, 0))
        parts.append((sweep("Trouser leg", [th0, knee, th1 + Vector((0, 0, 0.03))],
                            [0.105, 0.080, 0.086], mats["pants"], sides=12,
                            flatten=0.92), "thigh." + suffix))
        parts.append((torus("Trouser cuff", th1 + Vector((0, 0, 0.035)), 0.088, 0.020,
                            mats["pants_light"], rot=(0, 0, 0), mseg=16, nseg=6),
                      "thigh." + suffix))
        crease = [th0 + Vector((0, -0.095, 0)),
                  knee + Vector((0, -0.074, 0)),
                  th1 + Vector((0, -0.082, 0.06))]
        parts.append((sweep("Trouser crease", crease, [0.006] * 3,
                            mats["pants_light"], sides=4), "thigh." + suffix))

        parts.extend(build_shoe(bones, side, suffix, mats))

    return parts


def build_shoe(bones, side, suffix, mats):
    parts = []
    ft0, ft1 = bones["foot." + suffix]
    x = ft1.x
    s = 0.4516

    rows = (
        (0.130, 0.130, 0.045, 0.300),
        (-0.040, 0.170, 0.045, 0.350),
        (-0.240, 0.185, 0.045, 0.330),
        (-0.440, 0.175, 0.045, 0.260),
        (-0.600, 0.135, 0.045, 0.190),
        (-0.705, 0.070, 0.045, 0.140),
    )
    rings = []
    for y, w, zb, zt in rows:
        zc = (zb + zt) * 0.5
        hz = (zt - zb) * 0.5
        ring = []
        for i in range(26):
            a = math.tau * i / 26
            ca, sa = math.cos(a), math.sin(a)
            xx = x + w * math.copysign(abs(ca) ** 0.8, ca)
            zz = zc + hz * math.copysign(abs(sa) ** 0.8, sa)
            ring.append(Vector((xx, y, zz)))
        rings.append(ring)
    parts.append((loft("Shoe upper", rings, mats["boot"], cap=True, smooth_shade=True),
                  "foot." + suffix))

    sole_rows = []
    for y, w, zb, zt in rows:
        sole_rows.append((y, w + 0.012))
    sole_rings = []
    for y, w in sole_rows:
        ring = []
        for i in range(26):
            a = math.tau * i / 26
            ca, sa = math.cos(a), math.sin(a)
            xx = x + w * math.copysign(abs(ca) ** 0.8, ca)
            zz = 0.035 + 0.026 * math.copysign(abs(sa) ** 0.8, sa)
            ring.append(Vector((xx, y, zz)))
        sole_rings.append(ring)
    parts.append((loft("Shoe sole", sole_rings, mats["sole"], cap=True,
                       smooth_shade=True), "foot." + suffix))

    parts.append((box("Shoe heel", (x, 0.090, 0.042), (0.250, 0.180, 0.085),
                      mats["sole"], bevel=0.02, segs=2), "foot." + suffix))
    parts.append((ellipsoid("Shoe toe cap", (x, -0.600, 0.140),
                            Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)),
                            0.145, 0.120, 0.085, mats["boot_light"], segs=20),
                  "foot." + suffix))
    parts.append((sweep("Shoe welt", [Vector((x - 0.17, -0.05, 0.065)),
                                      Vector((x - 0.18, -0.32, 0.065)),
                                      Vector((x - 0.11, -0.60, 0.065))],
                        [0.007, 0.006, 0.004], mats["boot_light"], sides=4),
                  "foot." + suffix))
    parts.append((sweep("Shoe welt outer", [Vector((x + 0.17, -0.05, 0.065)),
                                            Vector((x + 0.18, -0.32, 0.065)),
                                            Vector((x + 0.11, -0.60, 0.065))],
                        [0.007, 0.006, 0.004], mats["boot_light"], sides=4),
                  "foot." + suffix))
    parts.append((box("Shoe strap", (x, -0.255, 0.315), (0.315, 0.050, 0.030),
                      mats["leather"], bevel=0.010, segs=2), "foot." + suffix))
    parts.append((box("Shoe buckle", (x + side * 0.170, -0.255, 0.30),
                      (0.060, 0.028, 0.050), mats["gold"], bevel=0.008, segs=2),
                  "foot." + suffix))
    parts.append((box("Shoe buckle hole", (x + side * 0.170, -0.272, 0.30),
                      (0.028, 0.010, 0.022), mats["gold_dark"], bevel=0.004),
                  "foot." + suffix))
    return parts


# ------------------------------------------------------------------ materials

def make_hero_mats(style):
    mats = {}
    for key, rgb in style["colors"].items():
        rough = 0.72
        metal = 0.0
        if key in ("gold", "gold_dark"):
            rough = 0.30
            metal = 0.85
        elif key in ("nose",):
            rough = 0.55
        elif key in ("nose_glint",):
            rough = 0.25
        elif key in ("teeth",):
            rough = 0.42
        elif key in ("hair", "hair_light", "hair_mid", "hair_dark"):
            rough = 0.90
        elif key in ("boot", "boot_light", "glove", "glove_light", "leather",
                     "sole", "glove_dark"):
            rough = 0.50
        elif key in ("coat", "coat_light", "lapel", "pants", "pants_light",
                     "cap_cream", "cap_red", "cap_navy", "cap_tan", "hat",
                     "hat_dark", "hat_band"):
            rough = 0.86
        elif key in ("cream", "cream_shadow"):
            rough = 0.95
        elif key in ("skin", "skin_shadow", "crease", "socket"):
            rough = 0.82
        mats[key] = make_mat("New " + key, rgb, rough, metal)
    return mats


HERO_STYLES = {
    "puncher": {
        "file": "clown",
        "rig": "Clown",
        "hat": "cap",
        "colors": {
            "skin": (0.285, 0.092, 0.043), "skin_shadow": (0.095, 0.032, 0.015),
            "crease": (0.065, 0.025, 0.014), "socket": (0.010, 0.007, 0.005),
            "ink": (0.004, 0.003, 0.003), "eye": (0.93, 0.91, 0.82),
            "iris": (0.060, 0.025, 0.012),
            "nose": (0.620, 0.022, 0.012), "nose_dark": (0.150, 0.006, 0.004),
            "nose_glint": (0.950, 0.400, 0.220),
            "mouth": (0.008, 0.004, 0.003), "lip": (0.075, 0.024, 0.015),
            "teeth": (0.740, 0.650, 0.480),
            "hair": (0.560, 0.130, 0.018), "hair_light": (0.900, 0.290, 0.045),
            "hair_mid": (0.300, 0.060, 0.008), "hair_dark": (0.120, 0.024, 0.004),
            "coat": (0.028, 0.038, 0.075), "coat_light": (0.060, 0.080, 0.140),
            "lapel": (0.045, 0.060, 0.105), "shirt": (0.750, 0.650, 0.470),
            "cream": (0.660, 0.530, 0.320), "cream_shadow": (0.360, 0.270, 0.150),
            "pants": (0.012, 0.016, 0.028), "pants_light": (0.030, 0.040, 0.060),
            "boot": (0.050, 0.026, 0.012), "boot_light": (0.100, 0.052, 0.025),
            "sole": (0.006, 0.005, 0.004),
            "glove": (0.095, 0.045, 0.022), "glove_light": (0.160, 0.080, 0.040),
            "glove_dark": (0.030, 0.014, 0.007),
            "cuff": (0.290, 0.130, 0.045), "leather": (0.030, 0.015, 0.008),
            "gold": (0.740, 0.460, 0.100), "gold_dark": (0.250, 0.140, 0.025),
            "cap_cream": (0.800, 0.660, 0.440), "cap_red": (0.420, 0.040, 0.030),
            "cap_navy": (0.028, 0.040, 0.080), "cap_tan": (0.500, 0.280, 0.100),
            "hat_band": (0.160, 0.055, 0.022), "hat_dark": (0.055, 0.032, 0.016),
            "hat": (0.050, 0.035, 0.020), "hat_top": (0.080, 0.100, 0.160),
        },
    },
    "shooter": {
        "file": "gun_clown",
        "rig": "GunClown",
        "hat": "cone",
        "colors": {
            "skin": (0.300, 0.280, 0.240), "skin_shadow": (0.100, 0.090, 0.075),
            "crease": (0.080, 0.070, 0.060), "socket": (0.020, 0.017, 0.013),
            "ink": (0.005, 0.004, 0.003), "eye": (0.88, 0.85, 0.74),
            "iris": (0.070, 0.030, 0.014),
            "nose": (0.560, 0.020, 0.010), "nose_dark": (0.130, 0.006, 0.004),
            "nose_glint": (0.900, 0.380, 0.210),
            "mouth": (0.008, 0.004, 0.003), "lip": (0.100, 0.040, 0.028),
            "teeth": (0.700, 0.620, 0.460),
            "hair": (0.480, 0.160, 0.130), "hair_light": (0.780, 0.330, 0.270),
            "hair_mid": (0.300, 0.090, 0.070), "hair_dark": (0.130, 0.032, 0.024),
            "coat": (0.080, 0.100, 0.035), "coat_light": (0.140, 0.170, 0.060),
            "lapel": (0.100, 0.120, 0.045), "shirt": (0.700, 0.610, 0.390),
            "cream": (0.760, 0.650, 0.430), "cream_shadow": (0.480, 0.380, 0.220),
            "pants": (0.045, 0.050, 0.028), "pants_light": (0.080, 0.090, 0.050),
            "boot": (0.045, 0.024, 0.012), "boot_light": (0.090, 0.048, 0.024),
            "sole": (0.006, 0.005, 0.004),
            "glove": (0.090, 0.048, 0.025), "glove_light": (0.150, 0.080, 0.042),
            "glove_dark": (0.030, 0.015, 0.008),
            "cuff": (0.340, 0.160, 0.045), "leather": (0.030, 0.017, 0.009),
            "gold": (0.720, 0.450, 0.100), "gold_dark": (0.240, 0.140, 0.026),
            "cap_cream": (0.600, 0.500, 0.320), "cap_red": (0.280, 0.040, 0.030),
            "cap_navy": (0.025, 0.040, 0.070), "cap_tan": (0.420, 0.250, 0.100),
            "hat_band": (0.220, 0.100, 0.030), "hat_dark": (0.150, 0.090, 0.030),
            "hat": (0.420, 0.280, 0.100), "hat_top": (0.300, 0.200, 0.080),
        },
    },
}


def humanize_hero_rig(arm, shooter=False):
    """Re-proportion the chibi rig into the tall, thin reference silhouette."""
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    parents = {b.name: (b.parent.name if b.parent else None) for b in eb}
    for b in eb:
        b.parent = None
        b.use_connect = False

    pos = {
        "root": ((0, 0, 0), (0, 0, 0.22)),
        "hips": ((0, 0, 1.78), (0, 0, 2.06)),
        "spine": ((0, 0, 2.06), (0, 0, 2.90)),
        "head": ((0, 0, 2.90), (0, 0, 3.60)),
        "thigh.L": ((0.21, 0, 1.80), (0.23, 0, 0.28)),
        "thigh.R": ((-0.21, 0, 1.80), (-0.23, 0, 0.28)),
        "foot.L": ((0.22, 0, 0.28), (0.23, -0.38, 0.07)),
        "foot.R": ((-0.22, 0, 0.28), (-0.23, -0.38, 0.07)),
    }
    if shooter:
        pos.update({
            "upper_arm.L": ((0.40, 0, 2.80), (0.54, -0.22, 2.44)),
            "forearm.L": ((0.54, -0.22, 2.44), (0.18, -0.54, 2.24)),
            "hand.L": ((0.18, -0.54, 2.24), (0.11, -0.76, 2.20)),
            "upper_arm.R": ((-0.40, 0, 2.80), (-0.54, -0.22, 2.44)),
            "forearm.R": ((-0.54, -0.22, 2.44), (-0.18, -0.54, 2.24)),
            "hand.R": ((-0.18, -0.54, 2.24), (-0.11, -0.76, 2.20)),
        })
    else:
        pos.update({
            "upper_arm.L": ((0.42, 0, 2.82), (0.56, -0.04, 2.20)),
            "forearm.L": ((0.56, -0.04, 2.20), (0.66, -0.09, 1.58)),
            "hand.L": ((0.66, -0.09, 1.58), (0.68, -0.12, 1.36)),
            "upper_arm.R": ((-0.42, 0, 2.82), (-0.56, -0.04, 2.20)),
            "forearm.R": ((-0.56, -0.04, 2.20), (-0.66, -0.09, 1.58)),
            "hand.R": ((-0.66, -0.09, 1.58), (-0.68, -0.12, 1.36)),
        })
    for name, (head, tail) in pos.items():
        if name in eb:
            eb[name].head = Vector(head)
            eb[name].tail = Vector(tail)
    for name, parent in parents.items():
        if parent and name in eb and parent in eb:
            eb[name].parent = eb[parent]
    bpy.ops.object.mode_set(mode="OBJECT")


def build_hero_ruff_compat(center, radius, mats, petals=16, drop=0.0,
                           mat_key="cream", size=1.0):
    return [ob for ob, _bone in build_hero_ruff(center, mats)]


build_ruff = build_hero_ruff_compat


def join_bone_groups(parts):
    groups = {}
    for ob, bone in parts:
        if ob is None:
            continue
        groups.setdefault(bone, []).append(ob)
    out = []
    for bone, objs in groups.items():
        joined = join_objects(objs, "Clown_" + bone.replace(".", "_"))
        if joined is not None:
            out.append((joined, bone))
    return out


def build_hero(key):
    style = HERO_STYLES[key]
    open_file(style["file"])
    clear_meshes()
    arm = rig_of(style["rig"])
    if arm is None:
        print("NO RIG in", style["file"])
        return
    humanize_hero_rig(arm, shooter=(key == "shooter"))
    bones = bone_points(arm)
    head = hero_head(bones)
    mats = make_hero_mats(style)
    neck_z = bones["spine"][1].z - 0.02

    parts = []
    parts.extend(build_lanky_body(bones, mats, dict(style, s=head.s),
                                  shooter=(key == "shooter")))
    if key == "puncher":
        parts.extend(build_hero_ruff(Vector((0, 0, neck_z)), mats))
    else:
        parts.extend(build_spike_collar(Vector((0, 0, neck_z)), mats))

    head_parts = []
    head_parts.extend(build_face(head, mats, style))
    head_parts.extend(build_hair(head, mats, "hair", curls=6))
    head_parts.extend(build_hat(head, mats, style["hat"]))
    head_parts.append((build_head_mesh(head, mats["skin"]), "head"))
    parts.extend(head_parts)

    parts = join_bone_groups(parts)
    parent_to_bones(parts, arm)
    bpy.context.view_layer.update()

    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for ob, _bone in parts:
        l, h = world_bounds(ob)
        lo = Vector((min(lo.x, l.x), min(lo.y, l.y), min(lo.z, l.z)))
        hi = Vector((max(hi.x, h.x), max(hi.y, h.y), max(hi.z, h.z)))
    print("BUILT", key, len(parts), "bone meshes", "bounds", tuple(round(v, 2) for v in lo),
          tuple(round(v, 2) for v in hi))
    save_and_export(style["file"])
    render_previews(style["file"], hero=True)


# ------------------------------------------------------------ boss restyles

BOSS_STYLES = {
    "mime": {
        "palette": {
            "MimeBrow": (0.05, 0.05, 0.055), "MimeFacePaint": (0.86, 0.86, 0.83),
            "MimeGlove": (0.80, 0.79, 0.76), "MimeInk": (0.045, 0.045, 0.05),
            "MimeJersey": (0.16, 0.16, 0.19), "MimeRose": (0.52, 0.07, 0.10),
            "MimeScarf": (0.42, 0.06, 0.07), "MimeStem": (0.16, 0.30, 0.10),
            "MimeStripe": (0.72, 0.72, 0.70),
        },
        "rough": 0.7,
        "ruff": False,
    },
    "slapstick": {
        "palette": {
            "SlapstickBrow": (0.20, 0.09, 0.04), "SlapstickCheek": (0.86, 0.70, 0.52),
            "SlapstickGold": (0.74, 0.56, 0.22), "SlapstickHair": (0.55, 0.20, 0.06),
            "SlapstickInk": (0.05, 0.045, 0.04), "SlapstickLip": (0.30, 0.06, 0.05),
            "SlapstickMouth": (0.12, 0.03, 0.03), "SlapstickRed": (0.48, 0.07, 0.07),
            "SlapstickShoe": (0.16, 0.10, 0.07), "SlapstickSkin": (0.88, 0.81, 0.68),
            "SlapstickWhite": (0.84, 0.78, 0.62), "SlapstickWood": (0.52, 0.34, 0.16),
        },
        "rough": 0.68,
        "ruff": False,
    },
    "ringmaster": {
        "palette": {
            "RingmasterBoot": (0.12, 0.09, 0.07), "RingmasterBrow": (0.22, 0.11, 0.05),
            "RingmasterCheek": (0.88, 0.72, 0.56), "RingmasterCoat": (0.45, 0.06, 0.07),
            "RingmasterGlass": (0.80, 0.82, 0.80), "RingmasterGold": (0.76, 0.57, 0.22),
            "RingmasterInk": (0.045, 0.045, 0.05), "RingmasterLeather": (0.18, 0.11, 0.07),
            "RingmasterMouth": (0.10, 0.03, 0.03), "RingmasterSkin": (0.90, 0.84, 0.72),
            "RingmasterWhite": (0.84, 0.78, 0.63),
        },
        "rough": 0.62,
        "ruff": False,
    },
    "strongman": {
        "palette": {
            "StrongmanBoot": (0.14, 0.10, 0.07), "StrongmanBrow": (0.26, 0.13, 0.06),
            "StrongmanCream": (0.85, 0.79, 0.64), "StrongmanGold": (0.75, 0.56, 0.22),
            "StrongmanInk": (0.05, 0.045, 0.04), "StrongmanIron": (0.30, 0.31, 0.33),
            "StrongmanLip": (0.30, 0.06, 0.05), "StrongmanRed": (0.50, 0.07, 0.07),
            "StrongmanSkin": (0.90, 0.83, 0.71), "StrongmanTape": (0.90, 0.87, 0.80),
            "StrongmanWhite": (0.86, 0.82, 0.72),
        },
        "rough": 0.66,
        "ruff": False,
    },
    "balloon": {
        "palette": {
            "BalloonCheek": (0.82, 0.34, 0.34), "BalloonCream": (0.88, 0.82, 0.68),
            "BalloonDeep": (0.30, 0.05, 0.06), "BalloonInk": (0.06, 0.05, 0.05),
            "BalloonLatex": (0.60, 0.07, 0.09), "BalloonString": (0.55, 0.42, 0.24),
            "BalloonWhite": (0.92, 0.90, 0.84),
        },
        "rough": 0.35,
        "ruff": False,
    },
}


BOSS_GRINS = {
    "slapstick": {"teeth": "SlapstickWhite", "mouth": "SlapstickMouth", "lip": "SlapstickLip"},
    "ringmaster": {"teeth": "RingmasterWhite", "mouth": "RingmasterMouth", "lip": "RingmasterInk"},
    "strongman": {"teeth": "StrongmanWhite", "mouth": "StrongmanInk", "lip": "StrongmanLip"},
}


def restyle_boss(key):
    style = BOSS_STYLES[key]
    open_file(key)
    arm = rig_of(key.capitalize())
    for name, rgb in style["palette"].items():
        mat = bpy.data.materials.get(name)
        if mat is None:
            continue
        metal = 0.85 if "Gold" in name or "Brass" in name else 0.0
        rough = 0.32 if metal > 0 else style.get("rough", 0.65)
        repaint(mat, rgb, rough, metal)

    # the painted blush is what made the old faces read as toy-like
    for ob in list(bpy.data.objects):
        if ob.type == "MESH" and ob.name.startswith("Cheek"):
            bpy.data.objects.remove(ob, do_unlink=True)

    # swap the old soft smile for the same jagged painted grin as the heroes
    if key in BOSS_GRINS and arm is not None:
        skull = bpy.data.objects.get("Head")
        if skull is not None:
            for ob in named("Grin", "Mouth", "Lips", "Tooth", "Smile", "Cheek"):
                bpy.data.objects.remove(ob, do_unlink=True)
            lo, hi = world_bounds(skull)
            center = (lo + hi) * 0.5
            rx = max((hi.x - lo.x) * 0.5, 0.01)
            ry = max((hi.y - lo.y) * 0.5, 0.01)
            rz = max((hi.z - lo.z) * 0.5, 0.01)
            head = Head(center, rx * 0.97, ry * 0.97, rz * 0.97, rz / 1.09)
            grin_mats = {}
            for role, mat_name in BOSS_GRINS[key].items():
                grin_mats[role] = bpy.data.materials.get(mat_name)
            if all(m is not None for m in grin_mats.values()):
                parts = build_grin(head, grin_mats,
                                   {"grin_width": 0.58, "grin_drop": 0.30,
                                    "teeth_upper": 8, "teeth_lower": 6})
                parent_to_bones(parts, arm)

    if style.get("ruff") and arm is not None:
        torso = None
        for candidate in named("Torso"):
            torso = candidate
            break
        if torso is not None:
            lo, hi = world_bounds(torso)
            center = Vector((0.0, 0.0, hi.z - (hi.z - lo.z) * 0.08))
            radius = (hi.x - lo.x) * 0.55
            for ob in named("Ruffle", "CollarPearl"):
                bpy.data.objects.remove(ob, do_unlink=True)
            ruff_mat = bpy.data.materials.get(style.get("ruff_mat", ""))
            if ruff_mat is None:
                ruff_mat = bpy.data.materials.new("Ruff")
                repaint(ruff_mat, (0.84, 0.78, 0.62), 0.7)
            parts = []
            for ob in build_ruff(Vector((0.0, 0.0, center.z)), radius,
                                 {"cream": ruff_mat}, petals=14, size=1.0):
                parts.append((ob, "spine"))
            parent_to_bones(parts, arm)

    bpy.context.view_layer.update()
    print("RESTYLED", key)
    save_and_export(key)
    render_previews(key, hero=False)


# ------------------------------------------------------------------ output

def save_and_export(name):
    # the Floor is a modelling / preview aid only: never ship it in the model
    floor = bpy.data.objects.get("Floor")
    if floor is not None:
        bpy.data.objects.remove(floor, do_unlink=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, name + ".blend"))
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, name + ".glb"),
                              export_format="GLB", export_animations=True)


def set_engine(scene, wanted):
    for engine in (wanted, "BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
        try:
            scene.render.engine = engine
            return
        except TypeError:
            continue


def look_at(ob, target):
    direction = Vector(target) - ob.location
    ob.rotation_mode = "QUATERNION"
    ob.rotation_quaternion = direction.to_track_quat("-Z", "Y")


def find_camera():
    for ob in bpy.data.objects:
        if ob.type == "CAMERA" and ob.name != "ConceptCam":
            return ob
    cam_data = bpy.data.cameras.new("Camera")
    cam = bpy.data.objects.new("Camera", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    return cam


def add_preview_stage(scene):
    """Neutral studio floor and three soft area lights (never exported)."""
    for ob in list(bpy.data.objects):
        if ob.name.startswith("Preview"):
            bpy.data.objects.remove(ob, do_unlink=True)
    world = scene.world
    if world is None:
        world = bpy.data.worlds.new("World")
        scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg is not None:
        bg.inputs[0].default_value = (0.100, 0.095, 0.090, 1.0)
        bg.inputs[1].default_value = 0.35

    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    floor = bpy.context.object
    floor.name = "PreviewFloor"
    mat = bpy.data.materials.get("PreviewFloorMat")
    if mat is None:
        mat = make_mat("PreviewFloorMat", (0.220, 0.205, 0.185), rough=0.95)
    floor.data.materials.append(mat)

    def area(light_name, loc, energy, color, size):
        data = bpy.data.lights.new(light_name, "AREA")
        data.energy = energy
        data.color = color
        data.size = size
        ob = bpy.data.objects.new(light_name, data)
        scene.collection.objects.link(ob)
        ob.location = loc
        look_at(ob, (0, 0, 2.0))
        return ob

    area("PreviewKey", (3.4, -5.0, 6.4), 550.0, (1.0, 0.93, 0.85), 3.5)
    area("PreviewFill", (-4.6, -4.2, 3.6), 380.0, (0.95, 0.88, 0.80), 6.0)
    area("PreviewRim", (0.8, 4.6, 5.2), 450.0, (1.0, 0.80, 0.62), 3.5)
    return floor


def render_previews(name, hero=False):
    scene = bpy.context.scene
    cam = find_camera()
    scene.camera = cam
    target = bpy.data.objects.get("CamTarget")
    if target is None:
        target = bpy.data.objects.new("CamTarget", None)
        scene.collection.objects.link(target)
    floor = add_preview_stage(scene)

    set_engine(scene, "BLENDER_EEVEE")
    try:
        scene.eevee.taa_render_samples = 64
    except AttributeError:
        pass
    try:
        scene.view_settings.view_transform = "AgX"
        scene.view_settings.look = "AgX - Medium High Contrast"
        scene.view_settings.exposure = 0.0
    except Exception:
        pass
    scene.render.film_transparent = False
    scene.render.resolution_x = 900
    scene.render.resolution_y = 1150
    cam.data.type = "PERSP"
    cam.data.lens = 62

    if hero:
        cam.location = (4.8, -7.4, 2.55)
        target.location = (0, 0, 2.0)
        look_at(cam, target.location)
        scene.render.filepath = os.path.join(HERE, name + "_preview.png")
        bpy.ops.render.render(write_still=True)

        # face close-up for expression / material verification
        cam.data.lens = 85
        cam.location = (1.25, -3.9, 3.55)
        target.location = (0, 0, 3.36)
        look_at(cam, target.location)
        scene.render.resolution_x = 900
        scene.render.resolution_y = 900
        scene.render.filepath = os.path.join(HERE, name + "_face.png")
        bpy.ops.render.render(write_still=True)

        # side profile: ruff depth, hair silhouette, shoe / coat construction
        cam.data.lens = 62
        cam.location = (8.4, 0.6, 2.5)
        target.location = (0, 0, 2.0)
        look_at(cam, target.location)
        scene.render.resolution_x = 800
        scene.render.resolution_y = 1100
        scene.render.filepath = os.path.join(HERE, name + "_side.png")
        bpy.ops.render.render(write_still=True)

        # flat, front-on "2D" concept sheet
        scene.render.engine = "BLENDER_WORKBENCH"
        scene.display.shading.light = "FLAT"
        scene.display.shading.color_type = "MATERIAL"
        scene.display.shading.show_object_outline = True
        scene.display.shading.background_type = "VIEWPORT"
        scene.display.shading.background_color = (0.12, 0.12, 0.12)
        floor.hide_render = True
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = 5.6
        cam.location = (0, -12.0, 1.95)
        look_at(cam, (0, 0, 1.95))
        scene.render.resolution_x = 700
        scene.render.resolution_y = 1100
        scene.render.filepath = os.path.join(HERE, "concept_" + name + "_2d.png")
        bpy.ops.render.render(write_still=True)
        floor.hide_render = False
        cam.data.type = "PERSP"
        set_engine(scene, "BLENDER_EEVEE")
    else:
        cam.data.lens = 55
        cam.location = (3.1, -8.2, 3.4)
        target.location = (0, 0, 2.55)
        look_at(cam, target.location)
        scene.render.filepath = os.path.join(HERE, name + "_preview.png")
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not args:
        args = ["puncher", "shooter", "mime", "slapstick", "ringmaster", "strongman", "balloon"]
    if args == ["exportbosses"]:
        for key in ("mime", "slapstick", "ringmaster", "strongman", "balloon"):
            open_file(key)
            save_and_export(key)
        return
    for key in args:
        if key in HERO_STYLES:
            build_hero(key)
        elif key in BOSS_STYLES:
            restyle_boss(key)
        else:
            print("unknown target", key)


main()
