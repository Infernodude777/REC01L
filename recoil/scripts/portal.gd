class_name Portal
extends Node3D

const VORTEX_SHADER := preload("res://shaders/portal_vortex.gdshader")

@export var appear_time := 0.5
@export var pulse_speed := 2.2
@export var sway := 0.07

@onready var visual: Node3D = $Visual
@onready var model: Node3D = $Visual/Model
@onready var glow: OmniLight3D = $Visual/Light
@onready var trigger: Area3D = $Trigger

var vortex: MeshInstance3D
var vortex_material: ShaderMaterial
var base_energy := 2.4
var pulse := 0.0
var entered := false

func _ready() -> void:
	vortex = model.find_child("Vortex", true, false) as MeshInstance3D
	if vortex != null:
		vortex_material = ShaderMaterial.new()
		vortex_material.shader = VORTEX_SHADER
		vortex_material.set_shader_parameter("radius", 0.67)
		vortex.material_override = vortex_material
		base_energy = glow.light_energy if glow != null else base_energy
	trigger.body_entered.connect(on_body_entered)
	scale = Vector3.ONE * 0.05
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE, appear_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _process(delta: float) -> void:
	pulse += delta * pulse_speed
	rotation.y = sin(pulse * 0.45) * sway
	if vortex != null:
		vortex.rotate_z(-delta * 0.55)
	if vortex_material != null:
		vortex_material.set_shader_parameter("brightness", 1.0 + sin(pulse * 1.1) * 0.18)
	if glow != null:
		glow.light_energy = base_energy + sin(pulse * 1.3) * 0.7

func on_body_entered(body: Node3D) -> void:
	if entered or body == null or not body.is_in_group("player"):
		return
	entered = true
	trigger.set_deferred("monitoring", false)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("portal_entered"):
		scene.call("portal_entered")
