"""Authors the enemy attack clips into the Blender sources and exports them.

The enemy GLBs only ever shipped locomotion clips, so every attack used to be
posed from GDScript at runtime.  This tool imports each exported GLB, bakes the
same attack poses into real actions keyed over the locomotion clip they layer
on, saves `blender/<name>.blend` and writes the GLB back with every clip
(Idle / Walk / Run / Die plus the attacks).

    "/c/Program Files/Blender Foundation/Blender 5.1/blender.exe" \
        -b -P tools/build_attack_anims.py -- strongman mime ringmaster slapstick

Without arguments it rebuilds all four.  Poses are in the model's own space:
+Z forward, +Y up, +X to the clown's left (Blender: -Y forward, +Z up).
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
BLEND_DIR = os.path.join(os.path.dirname(PROJECT), "blender")
FPS = 24

# ---------------------------------------------------------------------------
# pose maths
# ---------------------------------------------------------------------------


def clamp(x, lo=0.0, hi=1.0):
    return max(lo, min(hi, x))


def smoothstep(a, b, x):
    if b <= a:
        return 1.0 if x >= b else 0.0
    t = clamp((x - a) / (b - a))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def v(x, y, z):
    return Vector((x, y, z))


def mixvec(a, b, t):
    return a.lerp(b, t)


def to_blender(direction):
    """Model space (+Z forward, +Y up) -> Blender space (-Y forward, +Z up)."""
    return Vector((direction.x, -direction.z, direction.y))


class Pose:
    def __init__(self):
        self.weight = 0.0
        self.lean = 0.0
        self.twist = 0.0
        self.head = 0.0
        self.scale = 1.0
        self.arms = {}

    def arm(self, side, target, elbow):
        target = Vector(target)
        if target.length < 0.0001:
            return
        self.arms[side] = (target.normalized(), elbow)


def mirror_x(target):
    return Vector((-target.x, target.y, target.z))


# ---------------------------------------------------------------------------
# strongman
# ---------------------------------------------------------------------------


def strongman_slam_raise(w):
    coil = smoothstep(0.0, 0.45, w)
    rise = smoothstep(0.3, 0.95, w)
    shake = math.sin(w * 31.0) * rise
    outward = v(0.62, -0.3, -0.5)
    overhead = v(0.3 + 0.03 * shake, 1.0, 0.12)
    direction = mixvec(outward, overhead, rise).normalized()
    pose = Pose()
    pose.weight = clamp(coil * 1.5)
    pose.lean = -4.0 * coil - 12.0 * rise
    pose.head = -7.0 * rise
    pose.scale = 1.0 - 0.04 * coil + 0.06 * rise
    elbow = 26.0 * coil - 6.0 * rise
    pose.arm("L", direction, elbow)
    pose.arm("R", mirror_x(direction), elbow)
    return pose


def strongman_slam_impact(r):
    strike = smoothstep(0.0, 0.22, r)
    ease = smoothstep(0.35, 1.0, r)
    direction = mixvec(v(0.3, 1.0, 0.12), v(0.42, -0.82, 0.55), strike).normalized()
    pose = Pose()
    pose.weight = 1.0 - ease
    pose.lean = lerp(-14.0, 24.0, strike)
    pose.head = lerp(-7.0, 18.0, strike)
    pose.scale = lerp(1.0, 0.84, strike) + 0.16 * ease
    elbow = lerp(-6.0, 8.0, strike)
    pose.arm("L", direction, elbow)
    pose.arm("R", mirror_x(direction), elbow)
    return pose


def strongman_charge_windup(w):
    coil = smoothstep(0.0, 1.0, w)
    shudder = math.sin(w * 44.0) * 0.5 + 0.5
    direction = v(0.55, -0.2, -0.55)
    pose = Pose()
    pose.weight = clamp(coil * 1.6)
    pose.lean = -11.0 * coil
    pose.head = -9.0 * coil
    pose.scale = 1.0 - 0.09 * coil
    elbow = 40.0 * coil + 4.0 * shudder * coil
    pose.arm("L", direction, elbow)
    pose.arm("R", mirror_x(direction), elbow)
    return pose


def strongman_charge_run(elapsed):
    swing = math.sin(elapsed * 17.0)
    pose = Pose()
    pose.weight = 1.0
    pose.lean = 21.0
    pose.head = 12.0
    pose.scale = 1.03
    pose.arm("L", v(0.35, -0.5, swing), 42.0)
    pose.arm("R", v(-0.35, -0.5, -swing), 42.0)
    return pose


# ---------------------------------------------------------------------------
# mime
# ---------------------------------------------------------------------------

MIME_CHAMBER = v(0.7, -0.15, -0.55)


def mime_shove(elapsed):
    pose = Pose()
    if elapsed < 0.2:
        coil = smoothstep(0.0, 1.0, clamp(elapsed / 0.2))
        pose.weight = clamp(coil * 1.8)
        pose.lean = -10.0 * coil
        pose.head = -4.0 * coil
        pose.scale = 1.0 - 0.04 * coil
        pose.arm("L", MIME_CHAMBER, 85.0 * coil)
        pose.arm("R", mirror_x(MIME_CHAMBER), 85.0 * coil)
        return pose
    r = clamp((elapsed - 0.2) / 0.42)
    push = smoothstep(0.0, 0.22, r)
    ease = smoothstep(0.38, 1.0, r)
    direction = mixvec(MIME_CHAMBER, v(0.24, 0.08, 1.0), push).normalized()
    pose.weight = 1.0 - ease
    pose.lean = lerp(-10.0, 14.0, push)
    pose.head = lerp(-4.0, 6.0, push)
    pose.scale = lerp(0.96, 1.05, push)
    elbow = lerp(85.0, 4.0, push)
    pose.arm("L", direction, elbow)
    pose.arm("R", mirror_x(direction), elbow)
    return pose


def mime_cast(w):
    coil = smoothstep(0.0, 0.4, w)
    push = smoothstep(0.4, 0.75, w)
    settle = smoothstep(0.75, 1.0, w)
    pose = Pose()
    pose.weight = clamp(coil * 2.0) * (1.0 - settle)
    pose.lean = lerp(-8.0, 10.0, push)
    pose.head = -6.0 * coil
    pose.scale = 1.0 - 0.03 * coil + 0.05 * push
    right = mixvec(v(-0.6, 0.6, 0.5), v(-0.2, 0.15, 1.0), push).normalized()
    left = mixvec(v(0.8, -0.35, 0.2), v(0.15, 0.1, 1.0), push).normalized()
    pose.arm("R", right, lerp(40.0, 8.0, push))
    pose.arm("L", left, lerp(50.0, 10.0, push))
    return pose


def mime_phase(progress):
    sway = math.sin(progress * math.tau)
    pose = Pose()
    pose.weight = 1.0
    pose.lean = -6.0
    pose.head = -4.0
    pose.arm("L", v(0.3, 0.05 + 0.04 * sway, 1.0), 18.0)
    pose.arm("R", v(-0.3, 0.05 - 0.04 * sway, 1.0), 18.0)
    return pose


# ---------------------------------------------------------------------------
# ringmaster
# ---------------------------------------------------------------------------


def ringmaster_whip_windup(w):
    coil = smoothstep(0.0, 0.65, w)
    cock = smoothstep(0.25, 1.0, w)
    tremble = math.sin(w * 38.0) * cock
    pose = Pose()
    pose.weight = clamp(coil * 1.5)
    pose.lean = -12.0 * cock
    pose.twist = -26.0 * cock
    pose.head = -4.0 * coil
    pose.scale = 1.0 - 0.03 * coil
    right = mixvec(v(-0.6, 0.75, -0.6), v(-0.45, 0.9, -0.25), cock).normalized()
    pose.arm("R", right, lerp(10.0, 60.0, cock) + 4.0 * tremble)
    pose.arm("L", v(0.8, -0.35, 0.2), 30.0 * coil)
    return pose


def ringmaster_whip_crack(r):
    snap = smoothstep(0.0, 0.26, r)
    ease = smoothstep(0.42, 1.0, r)
    direction = mixvec(v(-0.45, 0.9, -0.25), v(-0.3, -0.15, 1.0), snap).normalized()
    pose = Pose()
    pose.weight = 1.0 - ease
    pose.lean = lerp(-12.0, 16.0, snap)
    pose.twist = lerp(-26.0, 24.0, snap)
    pose.head = lerp(-4.0, 6.0, snap)
    pose.scale = lerp(0.97, 1.05, snap)
    pose.arm("R", direction, lerp(60.0, 4.0, snap))
    pose.arm("L", v(0.8, -0.35, 0.2), 30.0)
    return pose


# ---------------------------------------------------------------------------
# slapstick
# ---------------------------------------------------------------------------


def slapstick_smack_windup(w):
    coil = smoothstep(0.0, 1.0, w)
    pose = Pose()
    pose.weight = clamp(coil * 1.6)
    pose.lean = -8.0 * coil
    pose.twist = -20.0 * coil
    pose.head = 4.0 * coil
    pose.scale = 1.0 - 0.03 * coil
    pose.arm("R", v(-0.85, 0.62, -0.3), 65.0 * coil)
    pose.arm("L", v(0.55, -0.55, 0.35), 24.0 * coil)
    return pose


def slapstick_smack_crack(r):
    snap = smoothstep(0.0, 0.3, r)
    ease = smoothstep(0.4, 1.0, r)
    direction = mixvec(v(-0.85, 0.62, -0.3), v(0.25, -0.5, 0.85), snap).normalized()
    pose = Pose()
    pose.weight = 1.0 - ease
    pose.lean = lerp(-8.0, 18.0, snap)
    pose.twist = lerp(-20.0, 18.0, snap)
    pose.head = 6.0 * (1.0 - snap)
    pose.scale = lerp(0.97, 1.04, snap)
    pose.arm("R", direction, lerp(65.0, 8.0, snap))
    pose.arm("L", v(0.55, -0.55, 0.35), 24.0)
    return pose


def slapstick_dash(elapsed):
    swing = math.sin(elapsed * 20.0)
    pose = Pose()
    pose.weight = clamp(elapsed * 8.0)
    pose.lean = 22.0
    pose.head = 8.0
    pose.scale = 1.03
    pose.arm("L", v(0.4, -0.55, -0.6 + 0.5 * swing), 30.0)
    pose.arm("R", v(-0.4, -0.55, -0.6 - 0.5 * swing), 30.0)
    return pose


# ---------------------------------------------------------------------------
# per-enemy clip list: (clip, base clip, seconds, progress -> Pose)
# ---------------------------------------------------------------------------

CLIPS = {
    "strongman": [
        ("SlamRaise", "Idle", 0.72, strongman_slam_raise),
        ("SlamImpact", "Idle", 0.50, strongman_slam_impact),
        ("ChargeWindup", "Idle", 0.30, strongman_charge_windup),
        ("ChargeRun", "Run", 0.55, lambda p: strongman_charge_run(p * 0.55)),
    ],
    "mime": [
        ("Shove", "Idle", 0.62, lambda p: mime_shove(p * 0.62)),
        ("Cast", "Idle", 0.30, mime_cast),
        ("Phase", "Run", 1.0, mime_phase),
    ],
    "ringmaster": [
        ("WhipWindup", "Idle", 0.42, ringmaster_whip_windup),
        ("WhipCrack", "Idle", 0.34, ringmaster_whip_crack),
    ],
    "slapstick": [
        ("SmackWindup", "Idle", 0.26, slapstick_smack_windup),
        ("SmackCrack", "Idle", 0.32, slapstick_smack_crack),
        ("Dash", "Run", 0.50, lambda p: slapstick_dash(p * 0.5)),
    ],
}


# ---------------------------------------------------------------------------
# rig plumbing
# ---------------------------------------------------------------------------


def update():
    bpy.context.view_layer.update()


def assign_action(rig, action):
    anim = rig.animation_data
    if anim is None:
        anim = rig.animation_data_create()
    anim.action = action
    if hasattr(anim, "action_slot") and action is not None and len(action.slots):
        anim.action_slot = action.slots[0]


def reset_pose(rig):
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"
        bone.matrix_basis = Matrix.Identity(4)
    rig.scale = (1.0, 1.0, 1.0)
    update()


def rotate_bone(rig, name, rotation):
    bone = rig.pose.bones.get(name)
    if bone is None:
        return
    posed = bone.matrix.copy()
    turned = (rotation @ posed.to_3x3()).to_4x4()
    turned.translation = posed.translation
    bone.matrix = turned
    update()


def aim_bone(rig, name, target, weight):
    bone = rig.pose.bones.get(name)
    if bone is None or weight <= 0.0:
        return
    posed = bone.matrix.copy()
    current = posed.col[1].to_3d().normalized()
    swing = current.rotation_difference(target.normalized())
    if swing.angle < 0.0001:
        return
    swing = Quaternion(swing.axis, swing.angle * clamp(weight))
    turned = (swing.to_matrix() @ posed.to_3x3()).to_4x4()
    turned.translation = posed.translation
    bone.matrix = turned
    update()


def aim_arm(rig, side, target, elbow, weight):
    if weight <= 0.0:
        return
    target = Vector(target).normalized()
    hinge = target.cross(Vector((0.0, 1.0, 0.0)))
    if hinge.length < 0.0001:
        hinge = target.cross(Vector((1.0, 0.0, 0.0)))
    aim = target
    if abs(elbow) > 0.0001 and hinge.length > 0.0001:
        bend = Matrix.Rotation(math.radians(elbow * clamp(weight)), 3, hinge.normalized())
        aim = (bend @ target).normalized()
    aim_bone(rig, "upper_arm." + side, to_blender(target), weight)
    aim_bone(rig, "forearm." + side, to_blender(aim), weight)


def apply_pose(rig, pose):
    weight = clamp(pose.weight)
    lean = math.radians(pose.lean * weight)
    twist = math.radians(pose.twist * weight)
    if abs(lean) > 0.00001 or abs(twist) > 0.00001:
        rotate_bone(rig, "spine", Matrix.Rotation(lean, 3, "X") @ Matrix.Rotation(twist, 3, "Z"))
    head = math.radians(pose.head * weight)
    if abs(head) > 0.00001:
        rotate_bone(rig, "head", Matrix.Rotation(head, 3, "X"))
    for side in sorted(pose.arms):
        target, elbow = pose.arms[side]
        aim_arm(rig, side, target, elbow, weight)
    # Squash lives on the root bone: the armature object transform has to stay
    # at identity or the exporter bakes the last sampled pose into the GLB.
    root = rig.pose.bones.get("root")
    if root is not None:
        widen = 1.0 + (1.0 - pose.scale) * 0.6
        root.scale = (widen, lerp(1.0, pose.scale, weight), widen)
        update()


def sample_base(rig, scene, action_name, frames):
    action = bpy.data.actions.get(action_name)
    if action is None:
        return None
    assign_action(rig, action)
    span = max(int(round(action.frame_range[1])), 1)
    samples = []
    for i in range(frames):
        scene.frame_set(1 + i % span)
        samples.append({bone.name: bone.matrix_basis.copy() for bone in rig.pose.bones})
    return samples


def bake(rig, scene, clip, base_name, duration, build):
    frames = max(2, int(round(duration * FPS)) + 1)
    base = sample_base(rig, scene, base_name, frames)
    if base is None:
        raise SystemExit("%s: missing base clip %r" % (rig.name, base_name))
    action = bpy.data.actions.new(clip)
    action.use_fake_user = True
    assign_action(rig, action)
    for i in range(frames):
        frame = i + 1
        scene.frame_set(frame)
        reset_pose(rig)
        for bone in rig.pose.bones:
            bone.matrix_basis = base[i][bone.name]
        update()
        apply_pose(rig, build(i / (frames - 1)))
        for bone in rig.pose.bones:
            bone.keyframe_insert("rotation_quaternion", frame=frame)
            bone.keyframe_insert("location", frame=frame)
            bone.keyframe_insert("scale", frame=frame)
        rig.keyframe_insert("scale", frame=frame)
    rig.animation_data.action = None
    track = rig.animation_data.nla_tracks.new()
    track.name = clip
    track.strips.new(clip, 1, action)
    track.mute = True
    print("  %-14s %d frames (%s)" % (clip, frames, base_name))


def build(name):
    glb = os.path.join(PROJECT, "assets", name, name + ".glb")
    blend = os.path.join(BLEND_DIR, name + ".blend")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    scene = bpy.context.scene
    scene.render.fps = FPS
    rig = next((ob for ob in bpy.data.objects if ob.type == "ARMATURE"), None)
    if rig is None:
        raise SystemExit("%s: no armature in %s" % (name, glb))
    if rig.animation_data and rig.animation_data.nla_tracks:
        for track in rig.animation_data.nla_tracks:
            track.mute = True
    print("==", name, "rig", rig.name)
    for clip, base_name, duration, build_fn in CLIPS[name]:
        if bpy.data.actions.get(clip) is not None:
            raise SystemExit("%s: %s already exists" % (name, clip))
        bake(rig, scene, clip, base_name, duration, build_fn)
    reset_pose(rig)
    scene.frame_set(1)
    if any(abs(value - 1.0) > 0.0001 for value in rig.scale):
        raise SystemExit("%s: armature transform is not identity before export" % name)
    scene.frame_start = 1
    scene.frame_end = int(round(max(d for _, _, d, _ in CLIPS[name]) * FPS)) + 1
    os.makedirs(BLEND_DIR, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_animations=True,
                              use_selection=True)
    print("WROTE", blend)
    print("EXPORTED", glb)


def main():
    names = list(CLIPS)
    if "--" in sys.argv:
        names = sys.argv[sys.argv.index("--") + 1:] or names
    for name in names:
        build(name)


if __name__ == "__main__":
    main()
