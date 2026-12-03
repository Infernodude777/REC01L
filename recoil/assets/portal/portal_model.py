"""Builds the carnival portal model.

Run headless from the project root:

    "/c/Program Files/Blender Foundation/Blender 5.1/blender.exe" \
        -b --factory-startup -P assets/portal/portal_model.py

Writes assets/portal/portal.glb (what the game loads) plus a .blend with the
lighting/camera setup used for the preview render.

Layout: the model's origin sits on the floor at the portal's centre. The ring
is modelled around the local origin and then lifted to RING_Z, so each part
still spins around its own centre, and glTF's Y-up conversion puts it at the
same height in Godot. The ring lies in Blender's XZ plane, which becomes
Godot's XY plane, so you walk through it along Z.
"""

import math
import os
import tempfile

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLEND_PATH = os.path.join(HERE, "portal.blend")
GLB_PATH = os.path.join(HERE, "portal.glb")
PREVIEW_PATH = os.path.join(tempfile.gettempdir(), "portal_preview.png")

RING_Z = 1.22
RING_MAJOR = 0.8
RING_PROFILE = [
    (-0.125, 0.0),
    (-0.12, 0.06),
    (-0.088, 0.115),
    (-0.02, 0.135),
    (0.058, 0.122),
    (0.112, 0.072),
    (0.125, 0.0),
    (0.112, -0.058),
    (0.055, -0.108),
    (-0.05, -0.118),
    (-0.115, -0.07),
]
VORTEX_RADIUS = 0.67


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


def swirl_material(name, strength=1.6):
    """Vertex-colour emissive material; only used for the .blend and preview."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    emit = nodes.new("ShaderNodeEmission")
    emit.inputs["Strength"].default_value = strength
    attr = nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "Col"
    links.new(attr.outputs["Color"], emit.inputs["Color"])
    links.new(emit.outputs["Emission"], output.inputs["Surface"])
    return mat


def make_object(name, verts, faces, material, smooth=True, colors=None):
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
    if colors is not None:
        layer = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
        for i, col in enumerate(colors):
            layer.data[i].color = (col[0], col[1], col[2], 1.0)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def place(obj, z=RING_Z):
    obj.location = (0.0, 0.0, z)
    return obj


def revolve(profile, radius, segments=96):
    verts = []
    faces = []
    count = len(profile)
    for i in range(segments):
        u = 2.0 * math.pi * i / segments
        cu, su = math.cos(u), math.sin(u)
        for dr, y in profile:
            rr = radius + dr
            verts.append((rr * cu, y, rr * su))
    for i in range(segments):
        for j in range(count):
            a = i * count + j
            b = i * count + (j + 1) % count
            c = ((i + 1) % segments) * count + (j + 1) % count
            d = ((i + 1) % segments) * count + j
            faces.append((a, b, c, d))
    return verts, faces


def torus(R, r, major_seg, minor_seg, y_off=0.0, squash=1.0):
    verts = []
    faces = []
    for i in range(major_seg):
        u = 2.0 * math.pi * i / major_seg
        cu, su = math.cos(u), math.sin(u)
        for j in range(minor_seg):
            v = 2.0 * math.pi * j / minor_seg
            rr = R + r * math.cos(v)
            verts.append((rr * cu, y_off + r * math.sin(v) * squash, rr * su))
    for i in range(major_seg):
        for j in range(minor_seg):
            a = i * minor_seg + j
            b = i * minor_seg + (j + 1) % minor_seg
            c = ((i + 1) % major_seg) * minor_seg + (j + 1) % minor_seg
            d = ((i + 1) % major_seg) * minor_seg + j
            faces.append((a, b, c, d))
    return verts, faces


def spike(angle, base_radius, length, thickness, sides=4):
    d = Vector((math.cos(angle), 0.0, math.sin(angle)))
    t = Vector((-math.sin(angle), 0.0, math.cos(angle)))
    up = Vector((0.0, 1.0, 0.0))
    base = d * base_radius
    apex = d * (base_radius + length)
    verts = []
    for k in range(sides):
        a = 2.0 * math.pi * k / sides
        p = base + t * (thickness * math.cos(a)) + up * (thickness * math.sin(a))
        verts.append((p.x, p.y, p.z))
    verts.append((apex.x, apex.y, apex.z))
    verts.append((base.x, base.y, base.z))
    faces = []
    for k in range(sides):
        n = (k + 1) % sides
        faces.append((k, n, sides))
        faces.append((n, k, sides + 1))
    return verts, faces


def sphere(centre, radius, rings=6, segments=10):
    verts = [(centre[0], centre[1], centre[2] + radius)]
    for i in range(1, rings):
        phi = math.pi * i / rings
        z = math.cos(phi) * radius
        rr = math.sin(phi) * radius
        for j in range(segments):
            a = 2.0 * math.pi * j / segments
            verts.append((centre[0] + rr * math.cos(a), centre[1] + rr * math.sin(a), centre[2] + z))
    bottom = len(verts)
    verts.append((centre[0], centre[1], centre[2] - radius))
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
    return verts, faces


def prism(centre, radius, height, segments=8, top_radius=None, spin=0.0):
    top_radius = radius if top_radius is None else top_radius
    z0 = centre[2] - height * 0.5
    z1 = centre[2] + height * 0.5
    verts = []
    faces = []
    for j in range(segments):
        a = spin + 2.0 * math.pi * j / segments
        verts.append((centre[0] + radius * math.cos(a), centre[1] + radius * math.sin(a), z0))
    for j in range(segments):
        a = spin + 2.0 * math.pi * j / segments
        verts.append((centre[0] + top_radius * math.cos(a), centre[1] + top_radius * math.sin(a), z1))
    for j in range(segments):
        k = (j + 1) % segments
        faces.append((j, k, segments + k, segments + j))
    faces.append(tuple(range(segments - 1, -1, -1)))
    faces.append(tuple(range(segments, segments * 2)))
    return verts, faces


def funnel(radius, depth, rings=14, segments=72, wobble=0.04):
    verts = []
    faces = []
    colors = []
    for i in range(rings):
        t = i / rings
        r = radius * (1.0 - t) ** 0.8
        for j in range(segments):
            a = 2.0 * math.pi * j / segments
            y = -depth * t ** 1.7 + wobble * math.sin(4.0 * a) * (1.0 - t) ** 2
            verts.append((r * math.cos(a), y, r * math.sin(a)))
            swirl = math.sin(3.0 * a + 7.0 * (1.0 - t) + 1.2) * 0.5 + 0.5
            hot = max(0.0, 1.0 - t * 3.0)
            colors.append((
                min(1.0, 0.2 + 0.55 * hot + 0.22 * swirl),
                min(1.0, 0.12 + 0.4 * hot + 0.35 * swirl),
                min(1.0, 0.5 + 0.25 * hot + 0.2 * (1.0 - swirl)),
            ))
    for i in range(rings - 1):
        for j in range(segments):
            a = i * segments + j
            b = i * segments + (j + 1) % segments
            c = (i + 1) * segments + (j + 1) % segments
            d = (i + 1) * segments + j
            faces.append((a, b, c, d))
    centre = len(verts)
    verts.append((0.0, -depth, 0.0))
    colors.append((1.0, 0.92, 1.0))
    last = (rings - 1) * segments
    for j in range(segments):
        faces.append((last + j, last + (j + 1) % segments, centre))
    return verts, faces, colors


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)

    enamel = make_material("PortalEnamel", (0.13, 0.025, 0.21), 0.6, 0.16)
    gold = make_material("PortalGold", (1.0, 0.7, 0.24), 1.0, 0.2, (1.0, 0.55, 0.12), 0.5)
    ivory = make_material("PortalIvory", (1.0, 0.94, 0.8), 0.2, 0.28)
    cyan = make_material("PortalCyan", (0.32, 0.95, 1.0), 0.3, 0.2, (0.3, 0.95, 1.0), 6.0)
    magenta = make_material("PortalMagenta", (0.8, 0.18, 1.0), 0.3, 0.25, (0.85, 0.2, 1.0), 4.0)
    stone = make_material("PortalBase", (0.055, 0.04, 0.085), 0.25, 0.34)
    vortex_mat = swirl_material("PortalVortex", 1.0)

    parts = []

    # Pedestal: octagonal slab, gold band, dark dais, glowing seam.
    verts, faces = prism((0.0, 0.0, 0.06), 0.78, 0.12, 8, 0.75, math.pi / 8.0)
    parts.append(make_object("Base", verts, faces, stone))
    verts, faces = prism((0.0, 0.0, 0.145), 0.64, 0.05, 8, 0.62, math.pi / 8.0)
    parts.append(make_object("BaseBand", verts, faces, gold))
    verts, faces = prism((0.0, 0.0, 0.19), 0.48, 0.08, 48, 0.45)
    parts.append(make_object("BaseDais", verts, faces, stone))
    verts, faces = torus(0.34, 0.018, 48, 8)
    glow_ring = make_object("BaseGlow", verts, faces, magenta)
    glow_ring.location = (0.0, 0.0, 0.245)
    parts.append(glow_ring)

    # Main ring: chunky sculpted profile with a flat front face.
    verts, faces = revolve(RING_PROFILE, RING_MAJOR, 96)
    parts.append(place(make_object("Ring", verts, faces, enamel)))

    verts, faces = torus(RING_MAJOR + 0.125, 0.026, 96, 8)
    parts.append(place(make_object("OuterBand", verts, faces, gold)))

    verts, faces = torus(RING_MAJOR - 0.115, 0.024, 96, 8)
    parts.append(place(make_object("InnerLip", verts, faces, cyan)))

    # Beads around the front face.
    stud_verts = []
    stud_faces = []
    for i in range(16):
        angle = 2.0 * math.pi * (i + 0.5) / 16.0
        centre = (RING_MAJOR * math.cos(angle), 0.13, RING_MAJOR * math.sin(angle))
        v, f = sphere(centre, 0.042, 5, 10)
        offset = len(stud_verts)
        stud_verts.extend(v)
        stud_faces.extend([tuple(idx + offset for idx in face) for face in f])
    parts.append(place(make_object("Studs", stud_verts, stud_faces, ivory)))

    # Sunburst crown across the top arc only, so nothing pierces the pedestal.
    spike_verts = []
    spike_faces = []
    crown = 9
    for i in range(crown):
        angle = math.radians(24.0 + 132.0 * i / (crown - 1))
        v, f = spike(angle, RING_MAJOR + 0.115, 0.19, 0.05, sides=4)
        offset = len(spike_verts)
        spike_verts.extend(v)
        spike_faces.extend([tuple(idx + offset for idx in face) for face in f])
    parts.append(place(make_object("Crown", spike_verts, spike_faces, gold, smooth=False)))

    verts, faces, colors = funnel(VORTEX_RADIUS, 0.3)
    parts.append(place(make_object("Vortex", verts, faces, vortex_mat, colors=colors)))

    root = bpy.data.objects.new("PortalModel", None)
    root.empty_display_size = 0.2
    bpy.context.collection.objects.link(root)
    for part in parts:
        part.parent = root

    return parts


def export():
    kwargs = dict(filepath=GLB_PATH, export_format="GLB")
    try:
        bpy.ops.export_scene.gltf(**kwargs, export_apply=True, export_yup=True)
    except TypeError:
        bpy.ops.export_scene.gltf(**kwargs)
    print("wrote:", GLB_PATH)


def setup_preview():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 760
    scene.render.resolution_y = 860
    scene.render.filepath = PREVIEW_PATH

    world = bpy.data.worlds.new("PortalWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg is not None:
        bg.inputs["Color"].default_value = (0.012, 0.01, 0.022, 1.0)
        bg.inputs["Strength"].default_value = 1.0
    scene.world = world

    floor_mat = make_material("PreviewFloor", (0.03, 0.025, 0.045), 0.1, 0.36)
    verts, faces = prism((0.0, 0.0, -0.02), 7.0, 0.04, 4, spin=math.pi / 4.0)
    floor = make_object("PreviewFloor", verts, faces, floor_mat, smooth=False)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 50.0
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = Vector((0.0, -4.4, 1.55))
    target = Vector((0.0, 0.0, 1.12))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    def area_light(name, location, energy, size, color):
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.size = size
        data.color = color
        light = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(light)
        light.location = Vector(location)
        light.rotation_euler = (target - light.location).to_track_quat("-Z", "Y").to_euler()
        return light

    area_light("Key", (-2.6, -3.2, 3.6), 1100.0, 3.0, (1.0, 0.94, 0.88))
    area_light("Fill", (3.0, -1.8, 1.9), 380.0, 2.5, (0.55, 0.8, 1.0))
    area_light("Rim", (0.4, 2.8, 2.9), 900.0, 2.0, (1.0, 0.4, 0.9))
    area_light("Bounce", (0.0, -1.6, 0.15), 120.0, 1.6, (1.0, 0.75, 0.9))

    return floor


build()
export()
setup_preview()
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
bpy.ops.render.render(write_still=True)
print("preview:", PREVIEW_PATH)
print("saved:", BLEND_PATH)
