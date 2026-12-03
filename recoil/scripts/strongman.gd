extends "res://scripts/clown.gd"

const SHOCKWAVE_SCENE := preload("res://scenes/shockwave.tscn")

enum Phase { CHASE, RAISE, RECOVER }

@export_group("Slam")
@export var slam_damage := 22.0
@export var slam_radius := 1.7
@export var slam_outer_damage := 9.0
@export var slam_outer_radius := 2.8
@export var slam_range := 2.2
@export var slam_windup := 0.85
@export var slam_recover := 0.65
@export var slam_cooldown := 4.0

@export_group("Bulk")
@export var knockback_scale := 0.45

var phase := Phase.CHASE
var phase_timer := 0.0
var slam_cd := 0.0

func _ready() -> void:
	super._ready()
	attack_timer = randf_range(0.8, 1.4)
	slam_cd = randf_range(1.5, 2.5)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	fall_speed = velocity.y
	stun_cooldown_timer = maxf(stun_cooldown_timer - delta, 0.0)
	knockback_lock = maxf(knockback_lock - delta, 0.0)
	slam_cd = maxf(slam_cd - delta, 0.0)
	if stunned:
		stun_tick(delta)
		return
	if knockback_lock > 0.0:
		knockback_tick(delta)
		return
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player")
		if player == null:
			apply_gravity(delta)
			move_and_slide()
			return

	var to_player := player.global_position - global_position
	var flat := Vector3(to_player.x, 0.0, to_player.z)
	var distance := flat.length()

	match phase:
		Phase.RAISE:
			tick_raise(delta, to_player, distance)
		Phase.RECOVER:
			tick_recover(delta)
		_:
			tick_chase(delta, flat, distance, to_player)

func tick_chase(delta: float, flat: Vector3, distance: float, to_player: Vector3) -> void:
	attack_timer = maxf(attack_timer - delta, 0.0)
	face_towards(flat, delta)
	if distance <= slam_range and slam_cd <= 0.0 and absf(player.global_position.y - global_position.y) < 0.9:
		begin_raise(flat)
		return
	step(delta, flat, to_player, distance)

func step(delta: float, flat: Vector3, to_player: Vector3, distance: float) -> void:
	boss_move(delta, flat, to_player, distance)

func begin_raise(flat: Vector3) -> void:
	end_duck()
	phase = Phase.RAISE
	phase_timer = slam_windup
	slam_cd = slam_cooldown
	velocity.x = 0.0
	velocity.z = 0.0
	face_towards(flat, 1.0)
	pose(0.34, 0.05)
	scale_y(1.05)

func tick_raise(delta: float, to_player: Vector3, distance: float) -> void:
	phase_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	if model != null:
		model.rotation.z = model_home_rotation.z + sin(phase_timer * 38.0) * 0.035
	if phase_timer > 0.0:
		return
	pose(-0.30, -0.02)
	scale_y(0.94)
	slam(to_player, distance)
	phase = Phase.RECOVER
	phase_timer = slam_recover

func slam(to_player: Vector3, distance: float) -> void:
	var scene := get_tree().current_scene
	if scene != null:
		var wave := SHOCKWAVE_SCENE.instantiate()
		if wave != null:
			scene.add_child(wave)
			var body := wave as Node3D
			if body != null:
				body.global_position = global_position + Vector3.UP * 0.08
				if wave.has_method("play"):
					wave.call("play", slam_outer_radius, -global_basis.z)
	if player == null or not is_instance_valid(player):
		return
	if distance > slam_outer_radius or absf(to_player.y) > 1.2:
		return
	var amount := slam_damage if distance <= slam_radius else slam_outer_damage
	if player.has_method("take_hit"):
		player.take_hit(amount)

func tick_recover(delta: float) -> void:
	phase_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	if phase_timer > 0.0:
		return
	clear_pose()
	phase = Phase.CHASE
	attack_timer = maxf(attack_timer, 0.4)

func pose(pitch: float, lift: float) -> void:
	if model == null:
		return
	model.rotation = Vector3(model_home_rotation.x + pitch, model_home_rotation.y, model_home_rotation.z)
	model.position = model_home_position + Vector3(0.0, lift, 0.0)

func scale_y(factor: float) -> void:
	if model == null:
		return
	model.scale = Vector3(model_scale.x, model_scale.y * factor, model_scale.z)

func clear_pose() -> void:
	if model == null:
		return
	model.rotation = model_home_rotation
	model.position = model_home_position
	model.scale = model_scale

func knockback(direction: Vector3, force: float, lift: float, lock: float) -> void:
	super.knockback(direction, force * knockback_scale, lift * knockback_scale, lock * 0.7)

func reset_stance() -> void:
	super.reset_stance()
	phase = Phase.CHASE
	phase_timer = 0.0
	clear_pose()
