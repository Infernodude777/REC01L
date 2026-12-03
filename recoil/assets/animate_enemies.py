"""Rig and animate the enemy models that shipped without any animation.

Runs on the same pipeline as ../blender/animate_clown.py: each model gets a
simple bone rig, every mesh part is bone-parented to the bone that should move
it, and Idle / Walk / Run / Die actions are written to NLA tracks so the glTF
exporter turns them into animated clips.

    blender -b --factory-startup --python assets/animate_enemies.py -- mime

Without arguments it builds all of them.  Updated .blend sources are saved
next to the originals in ../blender/ and the .glb files are written into
assets/<name>/.
"""

import math
import os
import shutil
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
BLEND_DIR = os.path.join(os.path.dirname(PROJECT), "blender")

HEAD_PARTS = ("Head", "Cheek", "Eye", "Pupil", "Glint", "Brow", "Nose", "Lips",
              "Mouth", "Tooth", "Tongue", "Grin", "Tear", "Moustache", "Goatee",
              "Monocle", "Hat", "Beret", "Fringe", "Hair", "Ear", "Pompom")
ARM_PARTS = ("Upper arm", "UpperArm", "UpperArmL", "UpperArmR", "Forearm", "Cuff",
             "Glove", "Fist", "Knuckle", "Shoulder", "Finger", "Whip",
             "SlapBoard", "SlapHandle", "SlapHinge")
LEG_PARTS = ("Trouser", "Leg", "Thigh", "Shin", "Knee", "Sock", "Shoe", "Boot",
             "Breech", "Foot", "Spur")
SKIP = ("Floor", "Camera", "CamTarget", "AnimTarget", "Key", "Fill", "Rim")

# Bone layout per model (Blender space: Z up, character faces -Y).
RIGS = {
    "mime": {
        "bones": [
            ("root", (0, 0, 0.0), (0, 0, 0.30), None),
            ("hips", (0, 0, 1.00), (0, 0, 1.35), "root"),
            ("spine", (0, 0, 1.35), (0, 0, 2.15), "hips"),
            ("head", (0, 0, 2.15), (0, 0, 4.25), "spine"),
            ("upper_arm.L", (0.46, 0, 2.05), (0.56, -0.22, 1.90), "spine"),
            ("forearm.L", (0.56, -0.22, 1.90), (0.55, -0.67, 1.85), "upper_arm.L"),
            ("hand.L", (0.55, -0.67, 1.85), (0.45, -0.99, 1.88), "forearm.L"),
            ("upper_arm.R", (-0.46, 0, 2.05), (-0.56, -0.22, 1.90), "spine"),
            ("forearm.R", (-0.56, -0.22, 1.90), (-0.55, -0.67, 1.85), "upper_arm.R"),
            ("hand.R", (-0.55, -0.67, 1.85), (-0.45, -0.99, 1.88), "forearm.R"),
            ("thigh.L", (0.22, 0, 1.06), (0.22, 0, 0.30), "hips"),
            ("foot.L", (0.22, 0, 0.30), (0.25, -0.50, 0.13), "thigh.L"),
            ("thigh.R", (-0.22, 0, 1.06), (-0.22, 0, 0.30), "hips"),
            ("foot.R", (-0.22, 0, 0.30), (-0.25, -0.50, 0.13), "thigh.R"),
        ],
        "walk": {"leg": 24, "arm": 18, "sway": 4, "head": 3},
        "run": {"leg": 42, "arm": 36, "lean": 11, "head": 9},
    },
    "ringmaster": {
        "bones": [
            ("root", (0, 0, 0.0), (0, 0, 0.30), None),
            ("hips", (0, 0, 1.25), (0, 0, 1.62), "root"),
            ("spine", (0, 0, 1.62), (0, 0, 2.55), "hips"),
            ("head", (0, 0, 2.55), (0, 0, 5.41), "spine"),
            ("upper_arm.L", (0.50, 0, 2.30), (0.68, -0.15, 1.90), "spine"),
            ("forearm.L", (0.68, -0.15, 1.90), (0.90, -0.49, 1.70), "upper_arm.L"),
            ("hand.L", (0.90, -0.49, 1.70), (0.95, -0.76, 1.66), "forearm.L"),
            ("upper_arm.R", (-0.50, 0, 2.30), (-0.59, -0.03, 1.75), "spine"),
            ("forearm.R", (-0.59, -0.03, 1.75), (-0.65, -0.13, 1.40), "upper_arm.R"),
            ("hand.R", (-0.65, -0.13, 1.40), (-0.61, -0.22, 0.98), "forearm.R"),
            ("thigh.L", (0.24, 0, 1.29), (0.24, 0, 0.67), "hips"),
            ("foot.L", (0.24, 0, 0.67), (0.27, -0.48, 0.14), "thigh.L"),
            ("thigh.R", (-0.24, 0, 1.29), (-0.24, 0, 0.67), "hips"),
            ("foot.R", (-0.24, 0, 0.67), (-0.27, -0.48, 0.14), "thigh.R"),
        ],
        "walk": {"leg": 21, "arm": 13, "sway": 3, "head": 3},
        "run": {"leg": 38, "arm": 26, "lean": 10, "head": 8},
    },
    "strongman": {
        "bones": [
            ("root", (0, 0, 0.0), (0, 0, 0.30), None),
            ("hips", (0, 0, 1.32), (0, 0, 1.72), "root"),
            ("spine", (0, 0, 1.72), (0, 0, 2.94), "hips"),
            ("head", (0, 0, 2.94), (0, 0, 4.13), "spine"),
            ("upper_arm.L", (0.94, 0, 2.55), (1.21, 0.03, 2.48), "spine"),
            ("forearm.L", (1.21, 0.03, 2.48), (1.30, 0.15, 2.68), "upper_arm.L"),
            ("hand.L", (1.30, 0.15, 2.68), (1.14, 0.28, 3.02), "forearm.L"),
            ("upper_arm.R", (-0.94, 0, 2.55), (-1.21, 0.03, 2.48), "spine"),
            ("forearm.R", (-1.21, 0.03, 2.48), (-1.30, 0.15, 2.68), "upper_arm.R"),
            ("hand.R", (-1.30, 0.15, 2.68), (-1.14, 0.28, 3.02), "forearm.R"),
            ("thigh.L", (0.38, 0, 1.34), (0.41, 0, 0.62), "hips"),
            ("foot.L", (0.41, 0, 0.62), (0.44, -0.48, 0.15), "thigh.L"),
            ("thigh.R", (-0.38, 0, 1.34), (-0.41, 0, 0.62), "hips"),
            ("foot.R", (-0.41, 0, 0.62), (-0.44, -0.48, 0.15), "thigh.R"),
        ],
        "walk": {"leg": 16, "arm": 5, "sway": 3, "head": 2},
        "run": {"leg": 28, "arm": 10, "lean": 7, "head": 4},
    },
    "slapstick": {
        "bones": [
            ("root", (0, 0, 0.0), (0, 0, 0.30), None),
            ("hips", (0, 0, 1.00), (0, 0, 1.35), "root"),
            ("spine", (0, 0, 1.35), (0, 0, 2.32), "hips"),
            ("head", (0, 0, 2.32), (0, 0, 4.49), "spine"),
            ("upper_arm.L", (-0.42, 0, 2.05), (-0.51, 0.03, 1.75), "spine"),
            ("forearm.L", (-0.51, 0.03, 1.75), (-0.55, 0.11, 1.10), "upper_arm.L"),
            ("hand.L", (-0.55, 0.11, 1.10), (-0.52, 0.18, 0.70), "forearm.L"),
            ("upper_arm.R", (0.42, 0, 2.05), (0.57, 0.08, 1.85), "spine"),
            ("forearm.R", (0.57, 0.08, 1.85), (0.68, 0.35, 1.85), "upper_arm.R"),
            ("hand.R", (0.68, 0.35, 1.85), (0.65, 0.62, 2.02), "forearm.R"),
            ("thigh.L", (0.25, 0, 1.02), (0.25, 0, 0.30), "hips"),
            ("foot.L", (0.25, 0, 0.30), (0.34, -0.60, 0.14), "thigh.L"),
            ("thigh.R", (-0.25, 0, 1.02), (-0.25, 0, 0.30), "hips"),
            ("foot.R", (-0.25, 0, 0.30), (-0.34, -0.60, 0.14), "thigh.R"),
        ],
        "walk": {"leg": 25, "arm": 16, "sway": 5, "head": 3},
        "run": {"leg": 44, "arm": 30, "lean": 12, "head": 9},
    },
}


def classify(name, x):
    if name.startswith(HEAD_PARTS):
        return "head"
    if name.startswith(ARM_PARTS):
        side = name[-1] if name[-1] in ("L", "R") else ("L" if x > 0 else "R")
        if name.startswith(("Forearm", "Cuff", "Glove")):
            return "forearm." + side
        if name.startswith(("Finger", "Slap")):
            return "hand." + side
        return "upper_arm." + side
    if name.startswith(LEG_PARTS):
        side = name[-1] if name[-1] in ("L", "R") else ("L" if x > 0 else "R")
        if name.startswith(("Shoe", "Boot", "Toe", "Foot")):
            return "foot." + side
        return "thigh." + side
    return "spine"


def build_rig(name, spec):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.object.armature_add(enter_editmode=True, location=(0, 0, 0))
    arm = bpy.context.object
    arm.name = name.title() + "Rig"
    arm.data.name = arm.name
    edit_bones = arm.data.edit_bones
    for bone in list(edit_bones):
        edit_bones.remove(bone)
    for bone_name, head, tail, parent in spec["bones"]:
        bone = edit_bones.new(bone_name)
        bone.head = head
        bone.tail = tail
        bone.use_connect = False
        if parent:
            bone.parent = edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.show_in_front = True
    return arm


def parent_parts(arm, spec):
    groups = {bone[0]: [] for bone in spec["bones"]}
    for ob in [o for o in bpy.data.objects if o.type in ("MESH", "CURVE")]:
        if ob.name in SKIP or ob.name.startswith(SKIP):
            continue
        groups[classify(ob.name, ob.matrix_world.translation.x)].append(ob)
    for bone_name, objects in groups.items():
        if not objects or bone_name == "root":
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for ob in objects:
            ob.select_set(True)
        arm.select_set(True)
        bpy.context.view_layer.objects.active = arm
        arm.data.bones.active = arm.data.bones[bone_name]
        bpy.ops.object.parent_set(type="BONE", keep_transform=True)
    counts = {k: len(v) for k, v in groups.items() if v}
    print("  parts:", counts)


def animate(arm, spec):
    scene = bpy.context.scene
    scene.render.fps = 24
    arm.animation_data_create()
    bones = arm.pose.bones
    for pb in bones:
        pb.rotation_mode = "XYZ"

    def reset_pose():
        for pb in bones:
            pb.rotation_euler = (0, 0, 0)
            pb.location = (0, 0, 0)
        arm.rotation_euler = (0, 0, 0)
        arm.location = (0, 0, 0)

    def new_action(action_name):
        act = bpy.data.actions.new(action_name)
        arm.animation_data.action = act
        reset_pose()
        for pb in bones:
            pb.keyframe_insert("rotation_euler", frame=1)
            pb.keyframe_insert("location", frame=1)
        arm.keyframe_insert("rotation_euler", frame=1)
        arm.keyframe_insert("location", frame=1)
        return act

    def kf(bone_name, frame, rot=None, loc=None):
        pb = bones[bone_name]
        if rot is not None:
            pb.rotation_euler = tuple(math.radians(a) for a in rot)
            pb.keyframe_insert("rotation_euler", frame=frame)
        if loc is not None:
            pb.location = loc
            pb.keyframe_insert("location", frame=frame)

    def okf(frame, rot=None, loc=None):
        if rot is not None:
            arm.rotation_euler = tuple(math.radians(a) for a in rot)
            arm.keyframe_insert("rotation_euler", frame=frame)
        if loc is not None:
            arm.location = loc
            arm.keyframe_insert("location", frame=frame)

    def stash(act):
        arm.animation_data.action = None
        act.use_fake_user = True
        track = arm.animation_data.nla_tracks.new()
        track.name = act.name
        track.strips.new(act.name, 1, act)
        track.mute = True

    walk = spec["walk"]
    run = spec["run"]

    act = new_action("Walk")
    leg, arm_swing = walk["leg"], walk["arm"]
    for frame, angle in ((1, -leg), (7, 0), (13, leg), (19, 0), (25, -leg)):
        kf("thigh.L", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, leg), (7, 0), (13, -leg), (19, 0), (25, leg)):
        kf("thigh.R", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, leg * 0.6), (7, 0), (13, -leg * 0.6), (19, 0), (25, leg * 0.6)):
        kf("foot.L", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, -leg * 0.6), (7, 0), (13, leg * 0.6), (19, 0), (25, -leg * 0.6)):
        kf("foot.R", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, arm_swing), (7, 0), (13, -arm_swing), (19, 0), (25, arm_swing)):
        kf("upper_arm.L", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, -arm_swing), (7, 0), (13, arm_swing), (19, 0), (25, -arm_swing)):
        kf("upper_arm.R", frame, rot=(angle, 0, 0))
    kf("forearm.L", 1, rot=(-10, 0, 0))
    kf("forearm.R", 1, rot=(-10, 0, 0))
    for frame, sway in ((1, walk["sway"]), (13, -walk["sway"]), (25, walk["sway"])):
        kf("spine", frame, rot=(2, sway, 0))
    for frame, tilt in ((1, -walk["head"]), (25, -walk["head"])):
        kf("head", frame, rot=(0, tilt, 0))
    kf("hips", 1, rot=(0, 0, -2))
    kf("hips", 13, rot=(0, 0, 2))
    kf("hips", 25, rot=(0, 0, -2))
    kf("root", 1, loc=(0, 0, 0))
    kf("root", 7, loc=(0, 0, 0.035))
    kf("root", 13, loc=(0, 0, 0))
    kf("root", 19, loc=(0, 0, 0.035))
    kf("root", 25, loc=(0, 0, 0))
    stash(act)

    act = new_action("Run")
    leg, arm_swing = run["leg"], run["arm"]
    for frame, angle in ((1, -leg), (5, 0), (9, leg), (13, 0), (17, -leg)):
        kf("thigh.L", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, leg), (5, 0), (9, -leg), (13, 0), (17, leg)):
        kf("thigh.R", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, leg * 0.7), (5, 0), (9, -leg * 0.7), (13, 0), (17, leg * 0.7)):
        kf("foot.L", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, -leg * 0.7), (5, 0), (13, leg * 0.7), (17, -leg * 0.7)):
        kf("foot.R", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, arm_swing), (5, 0), (9, -arm_swing), (13, 0), (17, arm_swing)):
        kf("upper_arm.L", frame, rot=(angle, 0, 0))
    for frame, angle in ((1, -arm_swing), (5, 0), (9, arm_swing), (13, 0), (17, -arm_swing)):
        kf("upper_arm.R", frame, rot=(angle, 0, 0))
    for side in ("L", "R"):
        kf("forearm." + side, 1, rot=(-40, 0, 0))
        kf("forearm." + side, 17, rot=(-40, 0, 0))
        kf("spine", 1, rot=(run["lean"], 0, 0))
        kf("spine", 17, rot=(run["lean"], 0, 0))
        kf("head", 1, rot=(-run["head"], 0, 0))
        kf("head", 17, rot=(-run["head"], 0, 0))
        kf("root", 1, loc=(0, 0, 0))
        kf("root", 5, loc=(0, 0, 0.07))
        kf("root", 9, loc=(0, 0, 0))
        kf("root", 13, loc=(0, 0, 0.07))
        kf("root", 17, loc=(0, 0, 0))
    stash(act)

    act = new_action("Idle")
    kf("spine", 1, rot=(0, 0, 0))
    kf("spine", 13, rot=(2, 1, 0))
    kf("spine", 25, rot=(0, 0, 0))
    kf("spine", 37, rot=(2, -1, 0))
    kf("spine", 49, rot=(0, 0, 0))
    kf("head", 1, rot=(0, -4, 0))
    kf("head", 25, rot=(0, 4, 0))
    kf("head", 49, rot=(0, -4, 0))
    for side in ("L", "R"):
        kf("upper_arm." + side, 1, rot=(0, 0, 0))
        kf("upper_arm." + side, 25, rot=(3, 0, 0))
        kf("upper_arm." + side, 49, rot=(0, 0, 0))
    kf("root", 1, loc=(0, 0, 0))
    kf("root", 13, loc=(0, 0, 0.012))
    kf("root", 25, loc=(0, 0, 0))
    kf("root", 37, loc=(0, 0, 0.012))
    kf("root", 49, loc=(0, 0, 0))
    stash(act)

    act = new_action("Die")
    okf(4, rot=(-6, 0, 0))
    okf(9, rot=(-20, 0, 0))
    okf(20, rot=(-52, 0, 0), loc=(0, 0, 0.10))
    okf(26, rot=(-58, 0, 0), loc=(0, 0, 0.12))
    okf(32, rot=(-58, 0, 0), loc=(0, 0, 0.12))
    for side in ("L", "R"):
        kf("upper_arm." + side, 6, rot=(-120, 0, 0))
        kf("upper_arm." + side, 20, rot=(-100, 0, 0))
        kf("upper_arm." + side, 32, rot=(-95, 0, 0))
        kf("forearm." + side, 6, rot=(-25, 0, 0))
        kf("forearm." + side, 32, rot=(-15, 0, 0))
        kf("thigh." + side, 20, rot=(18, 0, 0))
        kf("thigh." + side, 32, rot=(22, 0, 0))
    kf("spine", 4, rot=(-8, 0, 0))
    kf("spine", 12, rot=(-16, 0, 0))
    kf("spine", 20, rot=(6, 0, 0))
    kf("spine", 32, rot=(4, 0, 0))
    kf("head", 6, rot=(-14, 0, 0))
    kf("head", 20, rot=(14, 0, 0))
    kf("head", 32, rot=(10, 0, 0))
    stash(act)

    scene.frame_start = 1
    scene.frame_end = 49
    reset_pose()


def render_previews(name, arm):
    scene = bpy.context.scene
    if scene.camera is None:
        return
    scene.render.resolution_x = 420
    scene.render.resolution_y = 420
    try:
        scene.eevee.taa_render_samples = 16
    except AttributeError:
        pass
    for clip, frame in (("Idle", 13), ("Walk", 7), ("Run", 5), ("Die", 26)):
        act = bpy.data.actions[clip]
        arm.animation_data.action = act
        scene.frame_set(frame)
        scene.render.filepath = os.path.join(BLEND_DIR, "anim_%s_%s.png" % (name, clip.lower()))
        bpy.ops.render.render(write_still=True)
    arm.animation_data.action = None
    scene.frame_set(1)


def build(name):
    spec = RIGS[name]
    blend_path = os.path.join(BLEND_DIR, name + ".blend")
    bpy.ops.wm.open_mainfile(filepath=blend_path)
    if (name.title() + "Rig") in bpy.data.objects:
        raise SystemExit("%s.blend is already rigged - rebuild the base model first" % name)
    print("==", name)
    arm = build_rig(name, spec)
    parent_parts(arm, spec)
    animate(arm, spec)
    render_previews(name, arm)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in bpy.data.objects:
        if ob.type == "MESH" and ob.name not in SKIP and not ob.name.startswith(SKIP):
            ob.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    glb_path = os.path.join(BLEND_DIR, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=glb_path, export_format="GLB", export_animations=True,
                              use_selection=True)
    target = os.path.join(PROJECT, "assets", name, name + ".glb")
    shutil.copyfile(glb_path, target)
    print("EXPORTED", target)


def main():
    names = [name for name in RIGS]
    if "--" in sys.argv:
        names = sys.argv[sys.argv.index("--") + 1:] or names
    for name in names:
        build(name)


if __name__ == "__main__":
    main()
