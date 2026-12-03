extends "res://scripts/clown.gd"

enum Phase { CHASE, WINDUP, RECOVER }

@export_group("Whip")
@export var whip_damage := 11.0
@export var whip_range := 3.2
@export var whip_arc := 55.0
@export var whip_windup := 0.55
@export var whip_recover := 0.45
@export var whip_cooldown := 4.2

@export_group("Spacing")
@export var keep_distance := 2.6
@export var approach_distance := 2.9
@export var strafe_scale := 0.7
@export var strafe_switch_min := 2.0
@export var strafe_switch_max := 4.0

@export_group("Command")
@export var buff_interval := 9.0
@export var buff_radius := 6.5
@export var buff_speed_scale := 1.3
@export var buff_time := 4.0

var phase := Phase.CHASE
var phase_timer := 0.0
var whip_cd := 0.0
var strafe_sign := 1.0
var strafe_timer := 0.0
var buff_timer := 0.0
var buff_left := 0.0
var buffed: Dictionary = {}

func _ready() -> void:
	super._ready()
	attack_timer = randf_range(0.6, 1.2)
	whip_cd = randf_range(1.0, 2.0)
	strafe_sign = 1.0 if randf() < 0.5 else -1.0
	strafe_timer = randf_range(strafe_switch_min, strafe_switch_max)
	buff_timer = randf_range(2.5, 4.5)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	fall_speed = velocity.y
	stun_cooldown_timer = maxf(stun_cooldown_timer - delta, 0.0)
	knockback_lock = maxf(knockback_lock - delta, 0.0)
	whip_cd = maxf(whip_cd - delta, 0.0)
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

	command_tick(delta)

	var to_player := player.global_position - global_position
	var flat := Vector3(to_player.x, 0.0, to_player.z)
	var distance := flat.length()

	match phase:
		Phase.WINDUP:
			tick_windup(delta, flat, distance, to_player)
		Phase.RECOVER:
			tick_recover(delta)
		_:
			tick_chase(delta, flat, distance, to_player)

func tick_chase(delta: float, flat: Vector3, distance: float, to_player: Vector3) -> void:
	attack_timer = maxf(attack_timer - delta, 0.0)
	face_towards(flat, delta)
	if attack_timer <= 0.0 and distance <= whip_range + 0.6 and absf(player.global_position.y - global_position.y) < 0.9:
		if whip_cd <= 0.0:
			begin_whip(flat)
			return
	step(delta, approach_direction(flat, distance), to_player, distance)

func approach_direction(flat: Vector3, distance: float) -> Vector3:
	if flat.length_squared() < 0.0001:
		return -global_basis.z
	var forward := flat.normalized()
	if distance < keep_distance:
		return -forward
	if distance > approach_distance:
		return forward
	var side := Vector3(-forward.z, 0.0, forward.x) * strafe_sign
	if pathfinder != null and pathfinder.clearance(side, 1.2) < 0.6:
		return Vector3.ZERO
	return side

func step(delta: float, direction: Vector3, to_player: Vector3, distance: float) -> void:
	strafe_timer = maxf(strafe_timer - delta, 0.0)
	if strafe_timer <= 0.0:
		strafe_sign = -strafe_sign
		strafe_timer = randf_range(strafe_switch_min, strafe_switch_max)
	var heading := direction if direction.length_squared() > 0.0001 else Vector3.ZERO
	var speed_scale := strafe_scale if heading.length_squared() > 0.01 and heading.dot(-global_basis.z) < 0.4 else 1.0
	boss_move(delta, heading, to_player, distance, speed_scale)

func begin_whip(flat: Vector3) -> void:
	end_duck()
	phase = Phase.WINDUP
	phase_timer = whip_windup
	whip_cd = whip_cooldown
	velocity.x = 0.0
	velocity.z = 0.0
	face_towards(flat, 1.0)
	pose(0.28, 0.03)

func tick_windup(delta: float, flat: Vector3, distance: float, to_player: Vector3) -> void:
	phase_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	if phase_timer > 0.0:
		return
	pose(-0.32, 0.0)
	if in_whip_arc(flat, distance, to_player):
		crack(flat)
	phase = Phase.RECOVER
	phase_timer = whip_recover

func in_whip_arc(flat: Vector3, distance: float, to_player: Vector3) -> bool:
	if distance > whip_range or absf(to_player.y) > 0.9:
		return false
	var facing := -global_basis.z
	facing.y = 0.0
	if facing.length_squared() < 0.0001 or flat.length_squared() < 0.0001:
		return true
	return rad_to_deg(facing.angle_to(flat.normalized())) <= whip_arc * 0.5

func crack(flat: Vector3) -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.has_method("take_hit"):
		player.take_hit(whip_damage)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("clown_laugh"):
		scene.clown_laugh(global_position, self)
	if flat.length_squared() > 0.0001:
		face_towards(flat, 1.0)

func tick_recover(delta: float) -> void:
	phase_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	if phase_timer <= 0.0:
		clear_pose()
		phase = Phase.CHASE
		attack_timer = maxf(attack_timer, 0.3)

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

func command_tick(delta: float) -> void:
	if buff_left > 0.0:
		buff_left = maxf(buff_left - delta, 0.0)
		if buff_left <= 0.0:
			end_command()
	buff_timer = maxf(buff_timer - delta, 0.0)
	if buff_timer <= 0.0:
		buff_timer = buff_interval
		command()

func command() -> void:
	if not alive:
		return
	end_command()
	var rallied := 0
	for other in get_tree().get_nodes_in_group("clown"):
		if other == self or not is_instance_valid(other):
			continue
		var body := other as Node3D
		if body == null:
			continue
		if body.global_position.distance_to(global_position) > buff_radius:
			continue
		var speed = body.get("move_speed")
		if speed == null:
			continue
		buffed[body] = speed
		body.set("move_speed", float(speed) * buff_speed_scale)
		if body.has_method("laugh"):
			body.call("laugh")
		rallied += 1
	if rallied <= 0:
		return
	buff_left = buff_time
	laugh()
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("clown_laugh"):
		scene.clown_laugh(global_position, self)

func end_command() -> void:
	for body in buffed.keys():
		if is_instance_valid(body):
			body.set("move_speed", buffed[body])
	buffed.clear()
	buff_left = 0.0

func die() -> void:
	end_command()
	super.die()

func reset_stance() -> void:
	super.reset_stance()
	phase = Phase.CHASE
	phase_timer = 0.0
