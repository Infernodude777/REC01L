class_name Shockwave
extends Node3D

@export var grow_time := 0.3
@export var start_radius := 0.25
@export var flash_time := 0.12

@onready var ring: MeshInstance3D = $Ring
@onready var flash: MeshInstance3D = $Flash

var ring_material: StandardMaterial3D
var flash_material: StandardMaterial3D

func _ready() -> void:
	ring_material = ring.material_override.duplicate() as StandardMaterial3D
	flash_material = flash.material_override.duplicate() as StandardMaterial3D
	ring.material_override = ring_material
	flash.material_override = flash_material
	visible = false

func play(radius: float, facing: Vector3) -> void:
	var flat := facing
	flat.y = 0.0
	if flat.length_squared() < 0.0001:
		flat = Vector3.FORWARD
	look_at(global_position + flat.normalized(), Vector3.UP)
	visible = true
	scale = Vector3.ONE * start_radius
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector3.ONE * maxf(radius, 0.1), grow_time).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring_material, "albedo_color:a", 0.0, grow_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(ring_material, "emission_energy_multiplier", 0.0, grow_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(flash, "scale", Vector3.ONE * 2.2, flash_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(flash_material, "albedo_color:a", 0.0, flash_time)
	tween.chain().tween_callback(queue_free)
