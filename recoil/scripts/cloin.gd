class_name Cloin
extends Node3D

const POP_SCENE := preload("res://scenes/poof.tscn")

@export_group("Motion")
@export var gravity := 42.0
@export var rest_height := 0.22
@export var floor_probe := 6.0
@export var bob_height := 0.035
@export var bob_speed := 2.4
@export var face_player := true
@export var turn_speed := 6.0
@export var spin_speed := 60.0

@export_group("Pickup")
@export_range(1, 5, 1) var coin_value := 1
@export_range(1, 5, 1) var ammo_gain := 1
@export var pickup_sound: AudioStream

@onready var tilt: Node3D = $Tilt
@onready var anim: AnimationPlayer = $Tilt/AnimationPlayer

var tilt_rest := Vector3.ZERO
var phase := 0.0
var snap_yaw := true
var taken := false
var placed := false
var falling := true
var fall_speed := 0.0
var rest_y := 0.0

func _ready() -> void:
	add_to_group("coin")
	tilt_rest = tilt.position
	phase = randf() * TAU
	var idle := anim.get_animation("CloinIdle")
	if idle != null:
		idle.loop_mode = Animation.LOOP_LINEAR
	anim.animation_finished.connect(_on_animation_finished)
	anim.play("CloinToss")

func _on_animation_finished(animation_name: StringName) -> void:
	if taken:
		return
	if animation_name == &"CloinToss":
		anim.play("CloinIdle", 0.2)

func _process(delta: float) -> void:
	if not placed:
		placed = true
		var floor_y := floor_height()
		rest_y = global_position.y if is_nan(floor_y) else floor_y + rest_height
		if rest_y > global_position.y:
			rest_y = global_position.y

	if falling:
		fall_speed += gravity * delta
		var y := global_position.y - fall_speed * delta
		if y <= rest_y:
			y = rest_y
			falling = false
			fall_speed = 0.0
			phase = 0.0
		global_position.y = y
		tilt.position.y = tilt_rest.y
	else:
		phase += delta * bob_speed
		tilt.position.y = tilt_rest.y + sin(phase) * bob_height

	if not face_player:
		rotation.y += deg_to_rad(spin_speed) * delta
		return

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var offset := player.global_position - global_position
	var target := atan2(offset.x, offset.z)
	var weight := 1.0 if snap_yaw else clampf(delta * turn_speed, 0.0, 1.0)
	rotation.y = lerp_angle(rotation.y, target, weight)
	snap_yaw = false

func floor_height() -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return NAN
	var from := global_position + Vector3.UP * 0.4
	var to := global_position + Vector3.DOWN * floor_probe
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return NAN
	return float(hit["position"].y)

func ammo_reward() -> int:
	return ammo_gain

func is_pickable() -> bool:
	return not taken

func collect() -> void:
	if taken:
		return
	taken = true
	remove_from_group("coin")
	set_process(false)
	Wallet.add(coin_value)
	_play_pickup_sound()
	burst()
	await _play_animation(&"CloinInflate", 0.05)
	await _play_animation(&"CloinPop", 0.03)
	if is_inside_tree():
		queue_free()

func _play_animation(animation_name: StringName, blend: float) -> void:
	var clip := anim.get_animation(animation_name)
	if clip == null:
		return
	anim.play(animation_name, blend)
	await get_tree().create_timer(maxf(clip.length - blend, 0.05)).timeout

func burst() -> void:
	var parent := get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		return
	var poof := POP_SCENE.instantiate()
	parent.add_child(poof)
	(poof as Node3D).global_position = global_position

func _play_pickup_sound() -> void:
	if pickup_sound == null:
		return
	var parent := get_tree().current_scene
	if parent == null:
		return
	var source := AudioStreamPlayer3D.new()
	source.stream = pickup_sound
	source.unit_size = 4.0
	source.max_distance = 25.0
	parent.add_child(source)
	source.global_position = global_position
	source.finished.connect(source.queue_free)
	source.play()
