extends Area3D

const GLOW_ENERGY := 1.8
const GLOW_PULSE := 0.4
const GLOW_SPEED := 2.6
const SQUASH := 0.62
const PLATE_DROP := 0.09

@export var force := 6.0
@export var cooldown_time := 0.35

@onready var spring: Node3D = find_child("Spring", true, false) as Node3D
@onready var plate: Node3D = find_child("Plate", true, false) as Node3D
@onready var glow: MeshInstance3D = find_child("Glow", true, false) as MeshInstance3D

var spring_home := Vector3.ONE
var plate_home := Vector3.ZERO
var glow_material: StandardMaterial3D
var boing_tween: Tween
var cooldown := 0.0
var clock := 0.0

func _ready() -> void:
	add_to_group("jump_pad")
	if spring != null:
		spring_home = spring.scale
	if plate != null:
		plate_home = plate.position
	if glow != null and glow.mesh != null:
		var source: Material = glow.get_surface_override_material(0)
		if source == null:
			source = glow.mesh.surface_get_material(0)
		if source is StandardMaterial3D:
			glow_material = (source as StandardMaterial3D).duplicate()
			glow.set_surface_override_material(0, glow_material)
	body_entered.connect(on_body_entered)

func _process(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	clock += delta
	if glow_material != null:
		glow_material.emission_energy_multiplier = GLOW_ENERGY + sin(clock * GLOW_SPEED) * GLOW_PULSE

func on_body_entered(body: Node3D) -> void:
	if cooldown > 0.0 or body == null:
		return
	if not body.has_method("launch"):
		return
	cooldown = cooldown_time
	boing()
	body.call("launch", force)

func boing() -> void:
	if spring == null or plate == null:
		return
	if boing_tween != null:
		boing_tween.kill()
	var squash := Vector3(spring_home.x * 1.06, spring_home.y * SQUASH, spring_home.z * 1.06)
	var stretch := Vector3(spring_home.x * 0.97, spring_home.y * 1.08, spring_home.z * 0.97)
	boing_tween = create_tween()
	boing_tween.set_parallel(true)
	boing_tween.tween_property(spring, "scale", squash, 0.06)
	boing_tween.tween_property(plate, "position", plate_home - Vector3(0.0, PLATE_DROP, 0.0), 0.06)
	boing_tween.chain().tween_property(spring, "scale", stretch, 0.15)
	boing_tween.tween_property(plate, "position", plate_home + Vector3(0.0, PLATE_DROP * 0.25, 0.0), 0.15)
	boing_tween.chain().tween_property(spring, "scale", spring_home, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	boing_tween.tween_property(plate, "position", plate_home, 0.2)
