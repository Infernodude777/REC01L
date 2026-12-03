extends "res://scripts/clown.gd"

enum Phase { CHASE, WINDUP, RECOVER, DASH, PRONE }

@export_group("Smack")
@export var smack_damage := 7.0
@export var smack_reach := 1.05
@export var smack_windup := 0.30
@export var smack_recover := 0.40

@export_group("Dash")
@export var dash_speed := 5.2
@export var dash_time := 0.50
@export var dash_min_range := 2.2
@export var dash_max_range := 5.2
@export var dash_hit_range := 0.85
@export var dash_damage := 9.0
@export var dash_cooldown := 5.0

@export_group("Pratfall")
@export var prone_time := 0.90
@export var prone_damage_multiplier := 1.6

var phase := Phase.CHASE
var phase_timer := 0.0
var dash_left := 0.0
var dash_cd := 0.0
var dash_dir := Vector3.FORWARD
var dash_hit := false
var prone := false

func _ready() -> void:
	super._ready()
	attack_timer = randf_range(0.4, 1.0)
	dash_cd = randf_range(1.0, 2.5)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	fall_speed = velocity.y
	stun_cooldown_timer = maxf(stun_cooldown_timer - delta, 0.0)
	knockback_lock = maxf(knockback_lock - delta, 0.0)
	dash_cd = maxf(dash_cd - delta, 0.0)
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
		Phase.WINDUP:
			tick_windup(delta, to_player, distance)
		Phase.RECOVER:
			tick_recover(delta)
		Phase.DASH:
			tick_dash(delta, distance, flat)
		Phase.PRONE:
			tick_prone(delta)
		_:
			tick_chase(delta, flat, distance)

func tick_chase(delta: float, flat: Vector3, distance: float) -> void:
	attack_timer = maxf(attack_timer - delta, 0.0)
	face_towards(flat, delta)
	if attack_timer <= 0.0 and absf(player.global_position.y - global_position.y) < 0.7:
		if distance <= smack_reach:
			begin_smack(flat)
			return
		if dash_cd <= 0.0 and distance >= dash_min_range and distance <= dash_max_range:
			begin_dash(flat)
			return
	step(delta, flat, move_speed)

func step(delta: float, direction: Vector3, speed: float) -> void:
	var heading := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.ZERO
	velocity.x = move_toward(velocity.x, heading.x * speed, acceleration * delta)
	velocity.z = move_toward(velocity.z, heading.z * speed, acceleration * delta)
	if is_on_floor() and hop_timer <= 0.0 and heading.length_squared() > 0.01 and pathfinder != null and pathfinder.wall_ahead(heading):
		velocity.y = jump_speed
		hop_timer = 0.7
	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	update_animation()

func begin_smack(flat: Vector3) -> void:
	phase = Phase.WINDUP
	phase_timer = smack_windup
	velocity.x = 0.0
	velocity.z = 0.0
	face_towards(flat, 1.0)
	pose(0.18, 0.0)

func tick_windup(delta: float, to_player: Vector3, distance: float) -> void:
	phase_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	if phase_timer > 0.0:
		return
	pose(-0.30, 0.0)
	if distance <= smack_reach + 0.15 and absf(to_player.y) < 0.7:
		land_smack()
		attack_timer = randf_range(1.0, 1.7)
	else:
		attack_timer = 0.35
	phase = Phase.RECOVER
	phase_timer = smack_recover

func tick_recover(delta: float) -> void:
	phase_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	if phase_timer <= 0.0:
		clear_pose()
		phase = Phase.CHASE

func begin_dash(flat: Vector3) -> void:
	if flat.length_squared() < 0.0001:
		return
	phase = Phase.DASH
	dash_left = dash_time
	dash_hit = false
	dash_dir = flat.normalized()
	dash_cd = dash_cooldown
	face_towards(dash_dir, 1.0)
	pose(-0.40, 0.02)
	if pathfinder != null:
		pathfinder.reset()

func tick_dash(delta: float, distance: float, flat: Vector3) -> void:
	dash_left = maxf(dash_left - delta, 0.0)
	velocity.x = dash_dir.x * dash_speed
	velocity.z = dash_dir.z * dash_speed
	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	update_animation()
	if distance < 0.25 and flat.length_squared() > 0.0001:
		face_towards(flat, 1.0)
	if not dash_hit and distance <= dash_hit_range and absf(player.global_position.y - global_position.y) < 0.8:
		dash_hit = true
		hit_player(dash_damage)
		attack_timer = randf_range(1.0, 1.5)
	if dash_hit:
		clear_pose()
		phase = Phase.RECOVER
		phase_timer = smack_recover
		return
	if dash_left <= 0.0:
		trip()

func trip() -> void:
	if not alive:
		return
	phase = Phase.PRONE
	phase_timer = prone_time
	prone = true
	velocity.x = 0.0
	velocity.z = 0.0
	attack_timer = prone_time
	if pathfinder != null:
		pathfinder.reset()
	if model != null:
		model.rotation = Vector3(model_home_rotation.x - 1.35, model_home_rotation.y, model_home_rotation.z + 0.25)
		model.position = model_home_position + Vector3(0.0, -0.02, 0.18)

func tick_prone(delta: float) -> void:
	phase_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	if phase_timer > 0.0:
		return
	prone = false
	phase = Phase.CHASE
	clear_pose()
	attack_timer = randf_range(0.6, 1.0)

func pose(pitch: float, lift: float) -> void:
	if model == null:
		return
	model.rotation = Vector3(model_home_rotation.x + pitch, model_home_rotation.y, model_home_rotation.z)
	model.position = model_home_position + Vector3(0.0, lift, 0.0)

func clear_pose() -> void:
	if model == null:
		return
	model.rotation = model_home_rotation
	model.position = model_home_position

func land_smack() -> void:
	hit_player(smack_damage)

func hit_player(amount: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.has_method("take_hit"):
		player.take_hit(amount)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("clown_laugh"):
		scene.clown_laugh(global_position, self)

func take_hit(amount: float, headshot := false) -> void:
	var factor := prone_damage_multiplier if prone else 1.0
	super.take_hit(amount * factor, headshot)

func reset_stance() -> void:
	super.reset_stance()
	prone = false
	phase = Phase.CHASE
	phase_timer = 0.0
	dash_left = 0.0
	dash_hit = false
