"""Builds the shop guns that are not the starting pistol.

Run headless from the project root:

    "/c/Program Files/Blender Foundation/Blender 5.1/blender.exe" \
        -b --factory-startup -P assets/guns/gun_models.py

Writes:
    assets/guns/revolver/revolver.glb
    assets/guns/triple_shot/triple_shot.glb
    C:/Users/<user>/AppData/Local/Temp/revolver_preview.png
    C:/Users/<user>/AppData/Local/Temp/triple_shot_preview.png

Convention: the barrel points down Blender +Y, which the glTF Y-up
conversion turns into Godot -Z, i.e. straight out of the camera. Up is
Blender +Z (Godot +Y). Each gun has a visible mesh named "CanisterBar";
the player script lays the ammo shells along that mesh's longest axis.
"""

import math
import os
import tempfile

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REVOLVER_DIR = os.path.join(HERE, "revolver")
TRIPLE_DIR = os.path.join(HERE, "triple_shot")
REVOLVER_GLB = os.path.join(REVOLVER_DIR, "revolver.glb")
TRIPLE_GLB = os.path.join(TRIPLE_DIR, "triple_shot.glb")
REVOLVER_PREVIEW = os.path.join(tempfile.gettempdir(), "revolver_preview.png")
TRIPLE_PREVIEW = os.path.join(tempfile.gettempdir(), "triple_shot_preview.png")
BLEND_PATH = os.path.join(HERE, "gun_models.blend")


def make_material(name, color, metallic=0.0, roughness=0.5, emission=None, strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is None:
        return mat
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None:
        for key in ("Emission Color", "Emission"):
            if key in bsdf.inputs:
                bsdf.inputs[key].default_value = (*emission, 1.0)
                break
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def new_object(name, verts, faces, material, smooth=True, location=(0.0, 0.0, 0.0), rotation=(0.0, 0.0, 0.0)):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = rotation
    return obj


def rounded_box(name, size, material, location=(0, 0, 0), bevel=0.004, segments=2, rotation=(0, 0, 0), smooth=False):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    if bevel > 0.0:
        geom = list(bm.verts) + list(bm.edges)
        try:
            bmesh.ops.bevel(bm, geom=geom, offset=bevel, offset_type="OFFSET", segments=segments,
                            profile=0.7, affect="EDGES", clamp_overlap=True)
        except TypeError:
            bmesh.ops.bevel(bm, geom=geom, offset=bevel, segments=segments, profile=0.7)
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    verts = [tuple(v.co) for v in bm.verts]
    faces = []
    for face in bm.faces:
        faces.append(tuple(v.index for v in face.verts))
    bm.free()
    return new_object(name, verts, faces, material, smooth=smooth, location=location, rotation=rotation)


def cylinder(name, radius, depth, material, location=(0, 0, 0), axis="Z", segments=24,
             radius_top=None, rotation=0.0, smooth=True):
    radius_top = radius if radius_top is None else radius_top
    verts = []
    faces = []
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        verts.append((radius * math.cos(a), radius * math.sin(a), -depth * 0.5))
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        verts.append((radius_top * math.cos(a), radius_top * math.sin(a), depth * 0.5))
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((i, j, segments + j, segments + i))
    faces.append(tuple(range(segments - 1, -1, -1)))
    faces.append(tuple(range(segments, segments * 2)))
    rotate = {"Z": (0.0, 0.0, rotation), "X": (0.0, math.pi * 0.5, rotation), "Y": (math.pi * 0.5, 0.0, rotation)}[axis]
    return new_object(name, verts, faces, material, smooth=smooth, location=location, rotation=rotate)


def torus(name, major, minor, material, location=(0, 0, 0), axis="Z", rotation=0.0,
          major_segments=40, minor_segments=10, arc=math.tau):
    verts = []
    faces = []
    steps = max(3, int(major_segments * arc / math.tau))
    for i in range(steps):
        u = arc * i / (steps - 1 if arc < math.tau - 0.001 else steps)
        cu, su = math.cos(u), math.sin(u)
        for j in range(minor_segments):
            v = 2.0 * math.pi * j / minor_segments
            rr = major + minor * math.cos(v)
            verts.append((rr * cu, rr * su, minor * math.sin(v)))
    closed = arc >= math.tau - 0.001
    for i in range(steps if closed else steps - 1):
        i2 = (i + 1) % steps
        for j in range(minor_segments):
            j2 = (j + 1) % minor_segments
            a = i * minor_segments + j
            b = i * minor_segments + j2
            c = i2 * minor_segments + j2
            d = i2 * minor_segments + j
            faces.append((a, b, c, d))
    rotate = {"Z": (0.0, 0.0, rotation), "X": (0.0, math.pi * 0.5, rotation), "Y": (math.pi * 0.5, 0.0, rotation)}[axis]
    return new_object(name, verts, faces, material, smooth=True, location=location, rotation=rotate)


def sphere(name, radius, material, location=(0, 0, 0), rings=6, segments=12):
    verts = [(0.0, 0.0, radius)]
    for i in range(1, rings):
        phi = math.pi * i / rings
        z = math.cos(phi) * radius
        rr = math.sin(phi) * radius
        for j in range(segments):
            a = 2.0 * math.pi * j / segments
            verts.append((rr * math.cos(a), rr * math.sin(a), z))
    bottom = len(verts)
    verts.append((0.0, 0.0, -radius))
    faces = []
    for j in range(segments):
        faces.append((0, 1 + (j + 1) % segments, 1 + j))
    for i in range(rings - 2):
        for j in range(segments):
            a = 1 + i * segments + j
            b = 1 + i * segments + (j + 1) % segments
            c = 1 + (i + 1) * segments + (j + 1) % segments
            d = 1 + (i + 1) * segments + j
            faces.append((a, b, c, d))
    last = 1 + (rings - 2) * segments
    for j in range(segments):
        faces.append((bottom, last + j, last + (j + 1) % segments))
    return new_object(name, verts, faces, material, smooth=True, location=location)


def ring_of(name, count, radius, material, centre=(0, 0, 0), size=0.004, depth=0.004, axis="Y"):
    objs = []
    for i in range(count):
        a = math.tau * i / count
        loc = (centre[0] + radius * math.cos(a), centre[1], centre[2] + radius * math.sin(a))
        objs.append(cylinder(name, size, depth, material, loc, axis=axis, segments=12))
    return objs


def root(name, parts):
    empty = bpy.data.objects.new(name, None)
    empty.empty_display_size = 0.05
    bpy.context.collection.objects.link(empty)
    for part in parts:
        part.parent = empty
    return empty


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


# ---------------------------------------------------------------- revolver


def build_revolver():
    steel = make_material("RevolverSteel", (0.022, 0.028, 0.055), 0.92, 0.22)
    silver = make_material("RevolverSilver", (0.82, 0.86, 0.92), 1.0, 0.13)
    brass = make_material("RevolverBrass", (0.95, 0.63, 0.22), 1.0, 0.2, (1.0, 0.55, 0.12), 0.25)
    ivory = make_material("RevolverIvory", (0.94, 0.89, 0.74), 0.05, 0.34)
    glow = make_material("RevolverGlow", (0.22, 0.9, 1.0), 0.2, 0.2, (0.3, 0.95, 1.0), 4.0)
    dark = make_material("RevolverDark", (0.008, 0.01, 0.018), 0.5, 0.4)
    parts = []

    # Frame and grip.
    parts.append(rounded_box("Frame", (0.06, 0.155, 0.072), steel, (0.0, 0.045, 0.012), 0.008))
    parts.append(rounded_box("Backstrap", (0.048, 0.04, 0.14), dark, (0.0, -0.036, -0.058),
                             bevel=0.009, rotation=(math.radians(-17.0), 0.0, 0.0)))
    parts.append(rounded_box("GripPanelL", (0.012, 0.068, 0.115), ivory, (-0.030, -0.046, -0.058),
                             bevel=0.005, rotation=(math.radians(-17.0), 0.0, 0.0)))
    parts.append(rounded_box("GripPanelR", (0.012, 0.068, 0.115), ivory, (0.030, -0.046, -0.058),
                             bevel=0.005, rotation=(math.radians(-17.0), 0.0, 0.0)))
    parts.append(cylinder("MedallionL", 0.014, 0.006, brass, (-0.038, -0.046, -0.058), axis="X", segments=20))
    parts.append(cylinder("MedallionR", 0.014, 0.006, brass, (0.038, -0.046, -0.058), axis="X", segments=20))
    parts.append(rounded_box("GripCap", (0.052, 0.05, 0.012), brass, (0.0, -0.055, -0.124),
                             bevel=0.004, rotation=(math.radians(-17.0), 0.0, 0.0)))

    # Trigger and guard.
    parts.append(torus("TriggerGuard", 0.032, 0.0065, brass, (0.0, 0.005, -0.032), axis="X", rotation=0.0))
    parts.append(rounded_box("Trigger", (0.01, 0.012, 0.034), silver, (0.0, 0.012, -0.02),
                             bevel=0.004, rotation=(math.radians(-14.0), 0.0, 0.0)))
    parts.append(rounded_box("Hammer", (0.018, 0.03, 0.022), silver, (0.0, -0.05, 0.062),
                             bevel=0.005, rotation=(math.radians(-28.0), 0.0, 0.0)))

    # Drum, rings, chambers.
    parts.append(cylinder("Drum", 0.045, 0.078, steel, (0.0, 0.035, 0.018), axis="Y", segments=40))
    parts.append(torus("DrumRingFront", 0.045, 0.0045, silver, (0.0, 0.074, 0.018), axis="Y"))
    parts.append(torus("DrumRingBack", 0.045, 0.0045, silver, (0.0, -0.004, 0.018), axis="Y"))
    for i in range(6):
        a = math.tau * i / 6.0 + math.pi / 6.0
        x = 0.028 * math.cos(a)
        z = 0.018 + 0.028 * math.sin(a)
        parts.append(cylinder("Chamber", 0.0105, 0.006, dark, (x, 0.078, z), axis="Y", segments=14))
        parts.append(cylinder("ChamberCore", 0.0042, 0.008, glow, (x, 0.080, z), axis="Y", segments=12))

    # Barrel, rib, muzzle and glow inlays.
    parts.append(cylinder("Barrel", 0.020, 0.255, steel, (0.0, 0.20, 0.022), axis="Y",
                          segments=8, rotation=math.pi / 8.0))
    parts.append(rounded_box("TopRib", (0.016, 0.23, 0.012), silver, (0.0, 0.19, 0.044), bevel=0.003))
    parts.append(rounded_box("Underlug", (0.02, 0.20, 0.018), brass, (0.0, 0.17, -0.006), bevel=0.004))
    parts.append(cylinder("MuzzleCrown", 0.0245, 0.018, silver, (0.0, 0.322, 0.022), axis="Y", segments=16))
    parts.append(cylinder("MuzzleBore", 0.011, 0.01, dark, (0.0, 0.333, 0.022), axis="Y", segments=14))
    parts.append(rounded_box("FrontSight", (0.007, 0.02, 0.014), glow, (0.0, 0.322, 0.058), bevel=0.002))
    parts.append(rounded_box("GlowLineL", (0.003, 0.20, 0.0035), glow, (-0.0195, 0.195, 0.03), bevel=0.0))
    parts.append(rounded_box("GlowLineR", (0.003, 0.20, 0.0035), glow, (0.0195, 0.195, 0.03), bevel=0.0))
    parts.append(torus("FrameBand", 0.049, 0.0035, brass, (0.0, 0.0, 0.012), axis="Y"))

    # Ammo rail: the player clips the revolver's rounds along this bar.
    parts.append(rounded_box("CanisterBar", (0.022, 0.22, 0.026), dark, (-0.037, 0.14, 0.016), bevel=0.004))

    return root("RevolverModel", parts)


# --------------------------------------------------------------- triple shot


def build_triple():
    teal = make_material("TripleTeal", (0.015, 0.2, 0.21), 0.65, 0.24)
    copper = make_material("TripleCopper", (0.92, 0.44, 0.18), 1.0, 0.19, (1.0, 0.36, 0.08), 0.18)
    brass = make_material("TripleBrass", (0.96, 0.7, 0.28), 1.0, 0.18)
    steel = make_material("TripleSteel", (0.05, 0.055, 0.07), 0.9, 0.26)
    wood = make_material("TripleWood", (0.24, 0.095, 0.045), 0.1, 0.4)
    glow = make_material("TripleGlow", (1.0, 0.52, 0.12), 0.2, 0.2, (1.0, 0.45, 0.08), 5.0)
    parts = []

    # Chunky breech block and stock.
    parts.append(rounded_box("Breech", (0.165, 0.115, 0.088), teal, (0.0, 0.045, 0.018), 0.014))
    parts.append(rounded_box("BreechBand", (0.172, 0.03, 0.096), copper, (0.0, 0.098, 0.018), 0.006))
    parts.append(rounded_box("Stock", (0.072, 0.20, 0.105), wood, (0.0, -0.115, -0.012),
                             bevel=0.016, rotation=(math.radians(7.0), 0.0, 0.0)))
    parts.append(rounded_box("StockCap", (0.078, 0.022, 0.112), brass, (0.0, -0.208, -0.025),
                             bevel=0.007, rotation=(math.radians(7.0), 0.0, 0.0)))
    parts.append(rounded_box("Comb", (0.066, 0.14, 0.026), teal, (0.0, -0.10, 0.052),
                             bevel=0.009, rotation=(math.radians(7.0), 0.0, 0.0)))

    # Three flared barrels in a row.
    barrel_x = (-0.052, 0.0, 0.052)
    for i, x in enumerate(barrel_x):
        parts.append(cylinder("Barrel%d" % i, 0.0165, 0.20, copper, (x, 0.20, 0.018), axis="Y", segments=20))
        parts.append(cylinder("BarrelFlare%d" % i, 0.0185, 0.055, brass, (x, 0.285, 0.018),
                              axis="Y", segments=20, radius_top=0.029))
        parts.append(torus("MuzzleRing%d" % i, 0.028, 0.0046, copper, (x, 0.309, 0.018), axis="Y"))
        parts.append(cylinder("MuzzleBore%d" % i, 0.0175, 0.018, steel, (x, 0.313, 0.018), axis="Y", segments=18))
        parts.append(cylinder("MuzzleGlow%d" % i, 0.011, 0.006, glow, (x, 0.321, 0.018), axis="Y", segments=14))
    parts.append(rounded_box("BarrelBrace", (0.15, 0.024, 0.046), teal, (0.0, 0.145, 0.0), 0.007))
    parts.append(rounded_box("BarrelRail", (0.018, 0.24, 0.014), brass, (0.0, 0.205, 0.05), 0.004))
    parts.append(rounded_box("TopSight", (0.02, 0.03, 0.012), glow, (0.0, 0.313, 0.063), 0.003))

    # Under-barrel pump and trigger.
    parts.append(rounded_box("Pump", (0.07, 0.13, 0.062), wood, (0.0, 0.235, -0.025), bevel=0.015))
    parts.append(torus("TriggerGuard", 0.034, 0.007, brass, (0.0, -0.005, -0.045), axis="X"))
    parts.append(rounded_box("Trigger", (0.011, 0.014, 0.038), steel, (0.0, 0.008, -0.033),
                             bevel=0.004, rotation=(math.radians(-16.0), 0.0, 0.0)))
    parts.append(rounded_box("Hammer", (0.02, 0.03, 0.03), steel, (0.0, -0.028, 0.058),
                             bevel=0.006, rotation=(math.radians(-20.0), 0.0, 0.0)))
    parts.append(rounded_box("SidePlateL", (0.008, 0.10, 0.06), teal, (-0.085, 0.03, 0.018), 0.003))
    parts.append(rounded_box("SidePlateR", (0.008, 0.10, 0.06), teal, (0.085, 0.03, 0.018), 0.003))
    parts.append(cylinder("SideEmblemL", 0.017, 0.008, brass, (-0.091, 0.03, 0.018), axis="X", segments=16))
    parts.append(cylinder("SideEmblemR", 0.017, 0.008, brass, (0.091, 0.03, 0.018), axis="X", segments=16))
    parts.append(cylinder("Crank", 0.02, 0.02, brass, (-0.092, -0.02, 0.0), axis="X", segments=16))
    parts.append(rounded_box("CrankHandle", (0.012, 0.06, 0.014), teal, (-0.104, -0.052, 0.0), 0.004))
    parts.append(rounded_box("GlowStripL", (0.004, 0.11, 0.006), glow, (-0.086, 0.06, 0.052), 0.0))
    parts.append(rounded_box("GlowStripR", (0.004, 0.11, 0.006), glow, (0.086, 0.06, 0.052), 0.0))

    # Ammo rail along the barrel.
    parts.append(rounded_box("CanisterBar", (0.022, 0.24, 0.028), steel, (-0.096, 0.13, 0.018), bevel=0.005))

    return root("TripleShotModel", parts)


# ------------------------------------------------------------------ output


def export(root_object, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in root_object.children_recursive:
        obj.select_set(True)
    root_object.select_set(True)
    bpy.context.view_layer.objects.active = root_object
    kwargs = dict(filepath=path, export_format="GLB", use_selection=True)
    try:
        bpy.ops.export_scene.gltf(**kwargs, export_apply=True, export_yup=True)
    except TypeError:
        bpy.ops.export_scene.gltf(**kwargs)
    print("wrote:", path)


def setup_preview(path, target=(0.0, 0.12, 0.0), distance=0.9):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 760
    scene.render.resolution_y = 560
    scene.render.filepath = path

    world = bpy.data.worlds.new("GunWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg is not None:
        bg.inputs["Color"].default_value = (0.006, 0.005, 0.012, 1.0)
        bg.inputs["Strength"].default_value = 0.6
    scene.world = world

    floor_mat = make_material("PreviewFloor", (0.035, 0.025, 0.04), 0.2, 0.32)
    bpy.ops.mesh.primitive_plane_add(size=4.0, location=(0.0, 0.0, -0.155))
    floor = bpy.context.object
    floor.data.materials.append(floor_mat)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 60.0
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = Vector((0.52 * distance, -0.62 * distance, 0.42 * distance))
    target_v = Vector(target)
    cam.rotation_euler = (target_v - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    def area_light(name, location, energy, size, color):
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.size = size
        data.color = color
        light = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(light)
        light.location = Vector(location)
        light.rotation_euler = (target_v - light.location).to_track_quat("-Z", "Y").to_euler()
        return light

    area_light("Key", (-0.7, -0.5, 1.0), 18.0, 0.7, (1.0, 0.94, 0.88))
    area_light("Fill", (0.8, -0.2, 0.35), 5.0, 0.5, (0.55, 0.8, 1.0))
    area_light("Rim", (0.1, 0.9, 0.7), 14.0, 0.5, (1.0, 0.45, 0.75))
    area_light("Under", (0.0, -0.1, -0.05), 2.0, 0.4, (1.0, 0.6, 0.4))


def main():
    clear_scene()
    revolver = build_revolver()
    export(revolver, REVOLVER_GLB)
    setup_preview(REVOLVER_PREVIEW)
    bpy.ops.render.render(write_still=True)
    print("preview:", REVOLVER_PREVIEW)

    clear_scene()
    triple = build_triple()
    export(triple, TRIPLE_GLB)
    setup_preview(TRIPLE_PREVIEW, target=(0.0, 0.10, 0.0), distance=0.95)
    bpy.ops.render.render(write_still=True)
    print("preview:", TRIPLE_PREVIEW)

    # Reference .blend with both guns side by side and the preview lighting.
    clear_scene()
    revolver = build_revolver()
    revolver.location = (-0.32, 0.0, 0.0)
    triple = build_triple()
    triple.location = (0.32, 0.0, 0.0)
    setup_preview(os.path.join(tempfile.gettempdir(), "guns_both.png"), target=(0.0, 0.12, 0.0), distance=1.5)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    print("saved:", BLEND_PATH)


main()
