"""Build arena2..arena5 as exact re-coloured clones of level 1 / the tutorial.

Level 1 and the tutorial both play in ``scenes/arena.tscn``, which is:

    assets/arena/bouncy_castle.glb   at the origin
    assets/arena/circus_tent.glb     at Godot (0, 0.545, -4.1)

These arenas import those two exact models (so the layout can never drift from
level 1), paint every material in the theme's palette, and export the result as
``arenaN.glb``.  Nothing is added, moved or rebuilt: the castle furniture,
collision, trims and the tent are byte-for-byte the level 1 layout, and only
the colours differ.

Run with:
    blender -b --factory-startup --python assets/arena/build_arenas.py
"""

import math
import os
import sys

import bpy
from mathutils import Vector

ARENA_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.dirname(os.path.dirname(ARENA_DIR))
BLEND_DIR = os.path.join(os.path.dirname(PROJECT_DIR), "blender")

CASTLE_PATH = os.path.join(ARENA_DIR, "bouncy_castle.glb")
TENT_PATH = os.path.join(ARENA_DIR, "circus_tent.glb")

# scenes/arena.tscn places the tent here (Godot coordinates, meters).
TENT_OFFSET = (0.0, 0.545, -4.1)


def g2b(point):
    """Godot (x right, y up, z forward) -> Blender (x, -z, y)."""
    x, y, z = point
    return (x, -z, y)


# ---------------------------------------------------------------------------
# themes - one palette of named roles per arena
# ---------------------------------------------------------------------------

# role: (colour, roughness, emission colour or None, emission strength)
PALETTES = {
    "arena2": {
        "label": "Bubblegum",
        "palette": {
            "main": ((0.97, 0.33, 0.61), 0.46, None, 0.0),
            "deep": ((0.55, 0.08, 0.31), 0.46, None, 0.0),
            "accent": ((0.38, 0.94, 0.74), 0.46, None, 0.0),
            "hot": ((0.67, 0.50, 0.99), 0.46, None, 0.0),
            "extra": ((1.00, 0.90, 0.55), 0.40, (1.0, 0.85, 0.35), 0.45),
            "trim": ((1.00, 0.95, 0.84), 0.42, None, 0.0),
            "glow": ((1.00, 0.92, 0.60), 0.32, (1.0, 0.85, 0.40), 0.85),
            "ground": ((0.07, 0.035, 0.09), 0.85, None, 0.0),
        },
    },
    "arena3": {
        "label": "Tiki",
        "palette": {
            "main": ((0.95, 0.82, 0.55), 0.34, None, 0.0),
            "deep": ((0.33, 0.19, 0.09), 0.34, None, 0.0),
            "accent": ((0.05, 0.67, 0.61), 0.34, None, 0.0),
            "hot": ((0.98, 0.40, 0.27), 0.34, None, 0.0),
            "extra": ((0.13, 0.54, 0.23), 0.34, None, 0.0),
            "trim": ((0.98, 0.40, 0.27), 0.34, None, 0.0),
            "glow": ((1.00, 0.30, 0.02), 0.30, (1.0, 0.20, 0.0), 0.8),
            "ground": ((0.09, 0.15, 0.07), 0.90, None, 0.0),
        },
    },
    "arena4": {
        "label": "Neon",
        "palette": {
            "main": ((0.20, 0.06, 0.38), 0.46, None, 0.0),
            "deep": ((0.025, 0.03, 0.09), 0.46, None, 0.0),
            "accent": ((0.10, 0.85, 1.00), 0.36, (0.1, 0.9, 1.0), 0.55),
            "hot": ((1.00, 0.14, 0.70), 0.36, (1.0, 0.12, 0.68), 0.55),
            "extra": ((1.00, 0.86, 0.40), 0.36, (1.0, 0.82, 0.3), 0.45),
            "trim": ((0.82, 0.90, 1.00), 0.34, None, 0.0),
            "glow": ((0.10, 0.90, 1.00), 0.32, (0.1, 0.9, 1.0), 0.9),
            "ground": ((0.006, 0.006, 0.018), 0.60, None, 0.0),
        },
    },
    "arena5": {
        "label": "Spooky",
        "palette": {
            "main": ((0.29, 0.09, 0.45), 0.46, None, 0.0),
            "deep": ((0.045, 0.04, 0.085), 0.46, None, 0.0),
            "accent": ((0.40, 0.85, 0.30), 0.46, None, 0.0),
            "hot": ((1.00, 0.36, 0.02), 0.46, None, 0.0),
            "extra": ((1.00, 0.45, 0.10), 0.40, (1.0, 0.42, 0.08), 0.5),
            "trim": ((0.90, 0.86, 0.73), 0.42, None, 0.0),
            "glow": ((1.00, 0.45, 0.10), 0.32, (1.0, 0.42, 0.08), 0.95),
            "ground": ((0.04, 0.05, 0.04), 0.90, None, 0.0),
        },
    },
}

# Source material on the castle -> role in the palette.
CASTLE_MATS = {
    "Inflatable Blue": "main",
    "Inflatable Blue Deep": "deep",
    "Inflatable Green": "accent",
    "Inflatable Green.001": "accent",
    "Inflatable Yellow": "hot",
    "Inflatable Yellow.001": "hot",
    "Inflatable Red": "extra",
    "Inflatable Orange": "trim",
    "Ground": "ground",
}

# Source material on the circus tent -> role in the palette.
TENT_MATS = {
    "Tent Crimson": "main",
    "Tent Blood": "deep",
    "Tent Bone": "trim",
    "Tent Brass": "hot",
    "Tent Wood": "deep",
    "Tent Sawdust": "accent",
    "Tent Bulb": "glow",
    "Tent Rope": "deep",
    "Pennant Red": "extra",
    "Pennant Bone": "accent",
    "Pennant Brass": "hot",
}


# ---------------------------------------------------------------------------
# import / paint / export
# ---------------------------------------------------------------------------

def material(name, color, rough=0.34, emission=None, strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1.0)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = 0.0
        if emission is not None:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def import_model(path, offset=(0.0, 0.0, 0.0)):
    """Import a glb at its authored position, moved by ``offset`` (Godot space)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    added = [obj for obj in bpy.data.objects if obj not in before]
    meshes = [obj for obj in added if obj.type == "MESH"]
    if not meshes:
        raise RuntimeError("no meshes imported from %s" % path)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    for obj in added:
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)

    shift = Vector(g2b(offset))
    if shift.length:
        for obj in meshes:
            obj.matrix_world.translation = obj.matrix_world.translation + shift
    return meshes


def paint(materials, meshes, mapping, source):
    """Replace every imported material with the theme material for its role."""
    for obj in meshes:
        for slot in obj.material_slots:
            if slot.material is None:
                continue
            key = slot.material.name
            role = mapping.get(key)
            if role is None:
                raise RuntimeError("%s: no role for material %r" % (source, key))
            slot.material = materials[role]


def join_by_material(theme):
    """Collapse the hundreds of castle parts into one mesh per material.

    Ground, the four Trim meshes and NH_ decor stay separate: game.gd uses the
    trims to derive the playfield and skips NH_ nodes when it builds collision.
    """
    groups = {}
    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            continue
        if obj.name == "Ground" or obj.name.startswith("Trim ") or obj.name.startswith("NH_"):
            continue
        key = obj.data.materials[0].name if obj.data.materials else "Unmat"
        groups.setdefault(key, []).append(obj)

    for key, objects in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        joined = bpy.context.object
        joined.name = ("%s %s" % (theme, key)).replace(".", "")
        joined.select_set(False)


def build_theme(theme):
    spec = PALETTES[theme]
    bpy.ops.wm.read_factory_settings(use_empty=True)

    materials = {}
    for role, (color, rough, emission, strength) in spec["palette"].items():
        name = "%s %s %s" % (theme.title(), spec["label"], role.title())
        materials[role] = material(name, color, rough, emission, strength)

    castle = import_model(CASTLE_PATH)
    tent = import_model(TENT_PATH, TENT_OFFSET)
    paint(materials, castle, CASTLE_MATS, "castle")
    paint(materials, tent, TENT_MATS, "tent")
    print("%s: %d castle parts + %d tent parts painted" % (theme, len(castle), len(tent)))

    join_by_material(theme)

    triangles = 0
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.data.calc_loop_triangles()
            triangles += len(obj.data.loop_triangles)
    print("%s: %d meshes, %d triangles" % (theme, len([o for o in bpy.data.objects if o.type == "MESH"]), triangles))

    glb_path = os.path.join(ARENA_DIR, theme + ".glb")
    bpy.ops.export_scene.gltf(filepath=glb_path, export_format="GLB", export_apply=True,
                              export_yup=True, export_cameras=False, export_lights=False,
                              use_selection=False, export_animations=False,
                              export_extras=False)

    os.makedirs(BLEND_DIR, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLEND_DIR, theme + ".blend"),
                                compress=True)
    print("EXPORTED", glb_path)


def main():
    themes = ["arena2", "arena3", "arena4", "arena5"]
    if "--" in sys.argv:
        themes = sys.argv[sys.argv.index("--") + 1:] or themes
    for theme in themes:
        build_theme(theme)


if __name__ == "__main__":
    main()
