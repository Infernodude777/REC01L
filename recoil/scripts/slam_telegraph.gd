class_name SlamTelegraph
extends Node3D

# Ground warning for the strongman's slam: a ring around the whole blast area
# plus an inner ring that sweeps out to the edge over the wind-up, so the
# player can read the radius and the timing at a glance.

@onready var danger: MeshInstance3D = $Danger
@onready var sweep: MeshInstance3D = $Sweep

var danger_material: StandardMaterial3D
var sweep_material: StandardMaterial3D
var radius := 1.0
var progress := 0.0

func _ready() -> void:
	danger_material = danger.material_override.duplicate() as StandardMaterial3D
	sweep_material = sweep.material_override.duplicate() as StandardMaterial3D
	danger.material_override = danger_material
	sweep.material_override = sweep_material
	show()

func begin(blast_radius: float) -> void:
	radius = maxf(blast_radius, 0.1)
	progress = 0.0
	scale = Vector3.ONE * radius
	refresh()

func set_progress(value: float) -> void:
	progress = clampf(value, 0.0, 1.0)
	refresh()

# Fade out on the hit frame instead of blinking away.
func release() -> void:
	progress = 0.0
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(danger_material, "albedo_color:a", 0.0, 0.16)
	tween.tween_property(sweep_material, "albedo_color:a", 0.0, 0.16)
	tween.tween_property(self, "scale", Vector3.ONE * radius * 1.08, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(queue_free)

func refresh() -> void:
	var pulse := 0.5 + 0.5 * sin(progress * 34.0)
	danger_material.albedo_color.a = 0.08 + 0.24 * progress + 0.08 * pulse
	sweep.scale = Vector3.ONE * clampf(progress, 0.05, 1.0)
	sweep_material.albedo_color.a = lerpf(0.85, 0.35, progress)
