extends "res://scripts/clown.gd"

const REPATH_INTERVAL := 0.3
const ARRIVE_RADIUS := 0.55
const STUCK_SAMPLE := 0.7
const STUCK_TRAVEL := 0.15
const DETOUR_TIME := 1.1
const CLIMB_RISE := 2.5

@export_group("Float")
@export var hover_height := 1.10
@export var hover_variation := 0.35
@export var buoyancy := 6.0
@export var drift_accel := 8.0
@export var wobble_speed := 1.6

@export_group("Pop")
@export var pop_damage := 14.0
@export var pop_radius := 1.3
@export var contact_radius := 0.72

@export_group("Pounce")
@export var pounce_range := 2.0
@export var pounce_windup := 0.34
@export var pounce_time := 0.22
@export var pounce_speed := 5.2
@export var pounce_cooldown := 2.6
@export var pounce_inflate := 1.22

@export_group("Boss")
@export var contact_damage := 16.0
@export var contact_cooldown := 0.9
@export var contact_bounce := 5.0
@export var death_blast := true

var time_alive := 0.0
var hover_offset := 0.0
var contact_cd := 0.0
var pounce_cd := 0.0
var pounce_timer := 0.0
var pounce_dir := Vector3.ZERO
var pouncing := false
var boss := false
var nav_path := PackedVector3Array()
var nav_step := 0
var nav_anchor_y := -1000.0
var nav_following := false
var repath_timer := 0.0
var stuck_sample := 0.0
var stuck_anchor := Vector3.ZERO
var detour := Vector3.ZERO
var detour_timer := 0.0
var climb_boost := 0.0

func _ready() -> void:
	super._ready()
	hover_offset = randf_range(-hover_variation, hover_variation)
	attack_timer = 0.0
	stuck_anchor = global_position

func _physics_process(delta: float) -> void:
	if not alive:
		return
	fall_speed = velocity.y
	stun_cooldown_timer = maxf(stun_cooldown_timer - delta, 0.0)
	knockback_lock = maxf(knockback_lock - delta, 0.0)
	contact_cd = maxf(contact_cd - delta, 0.0)
	pounce_cd = maxf(pounce_cd - delta, 0.0)
	climb_boost = maxf(climb_boost - delta, 0.0)
	time_alive += delta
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
	face_towards(flat, delta)
	if pounce_timer > 0.0:
		tick_pounce(delta)
	else:
		drift(delta, flat, distance)
		if pounce_cd <= 0.0 and distance <= pounce_range and absf(to_player.y) <= 1.2:
			begin_pounce(flat)
	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	tilt()
	if distance <= contact_radius and absf(to_player.y) <= 1.4:
		if boss:
			contact()
		else:
			die()

func begin_pounce(flat: Vector3) -> void:
	pounce_cd = pounce_cooldown
	pounce_timer = pounce_windup + pounce_time
	pouncing = false
	pounce_dir = flat.normalized() if flat.length_squared() > 0.0001 else -global_basis.z
	velocity.x = 0.0
	velocity.z = 0.0
	puff(Vector3(pounce_inflate, pounce_inflate, pounce_inflate), pounce_windup)

func tick_pounce(delta: float) -> void:
	pounce_timer -= delta
	if pounce_timer > pounce_time:
		velocity.x = move_toward(velocity.x, 0.0, drift_accel * delta)
		velocity.z = move_toward(velocity.z, 0.0, drift_accel * delta)
		return
	if not pouncing:
		pouncing = true
		velocity.x = pounce_dir.x * pounce_speed
		velocity.z = pounce_dir.z * pounce_speed
		puff(Vector3(0.94, 0.9, 0.94), pounce_time)
	if pounce_timer <= 0.0:
		pouncing = false
		puff(Vector3.ONE, 0.25)

func puff(target: Vector3, time: float) -> void:
	if model == null:
		return
	if laugh_tween != null:
		laugh_tween.kill()
	laugh_tween = create_tween()
	laugh_tween.tween_property(model, "scale", model_scale * target, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func contact() -> void:
	if contact_cd > 0.0:
		return
	contact_cd = contact_cooldown
	var offset := player.global_position - global_position
	var flat := Vector3(offset.x, 0.0, offset.z)
	if player.has_method("take_hit"):
		player.take_hit(contact_damage)
	if flat.length() > 0.001:
		velocity += flat.normalized() * contact_bounce
	laugh()

func drift(delta: float, flat: Vector3, distance: float) -> void:
	var forward := flat.normalized() if distance > 0.001 else -global_basis.z
	var steer := nav_heading(delta, forward)
	if detour_timer > 0.0:
		detour_timer = maxf(detour_timer - delta, 0.0)
		steer = (steer + detour * 1.4).normalized()
	var side := Vector3(-steer.z, 0.0, steer.x)
	var wander := sin(time_alive * wobble_speed + hover_offset) * (0.25 if nav_following else 0.6)
	var heading := (steer + side * wander).normalized()
	velocity.x = move_toward(velocity.x, heading.x * move_speed, drift_accel * delta)
	velocity.z = move_toward(velocity.z, heading.z * move_speed, drift_accel * delta)
	track_stuck(delta, steer, distance)

func nav_heading(delta: float, direct: Vector3) -> Vector3:
	nav_following = false
	nav_anchor_y = -1000.0
	if player == null or not is_instance_valid(player):
		return direct
	var map := get_world_3d().navigation_map
	if not NavigationServer3D.map_is_active(map):
		return direct
	repath_timer = maxf(repath_timer - delta, 0.0)
	if repath_timer <= 0.0 or nav_path.is_empty():
		repath_timer = REPATH_INTERVAL
		nav_path = NavigationServer3D.map_get_path(map, global_position, player.global_position, true)
		nav_step = 0
	while nav_step < nav_path.size():
		var offset := nav_path[nav_step] - global_position
		var flat := Vector3(offset.x, 0.0, offset.z)
		if flat.length() > ARRIVE_RADIUS:
			nav_following = true
			nav_anchor_y = nav_path[nav_step].y
			return flat.normalized()
		nav_step += 1
	return direct

func track_stuck(delta: float, steer: Vector3, distance: float) -> void:
	stuck_sample += delta
	if stuck_sample < STUCK_SAMPLE:
		return
	var travelled := global_position.distance_to(stuck_anchor)
	stuck_anchor = global_position
	stuck_sample = 0.0
	if distance <= contact_radius * 2.0 or travelled > STUCK_TRAVEL:
		return
	pick_detour(steer)
	detour_timer = DETOUR_TIME
	climb_boost = minf(climb_boost + 0.7, 1.4)
	repath_timer = 0.0

func pick_detour(steer: Vector3) -> void:
	var base := steer if steer.length_squared() > 0.0001 else -global_basis.z
	var left := Vector3(base.z, 0.0, -base.x)
	var right := -left
	var left_room := side_room(left)
	var right_room := side_room(right)
	detour = left if left_room >= right_room else right
	if detour.length_squared() < 0.01:
		detour = Vector3.RIGHT

func side_room(direction: Vector3) -> float:
	if pathfinder != null:
		return float(pathfinder.clearance(direction, 2.4))
	return 2.4

func apply_gravity(delta: float) -> void:
	var anchor := home.origin.y
	if player != null and is_instance_valid(player):
		var ground := player.global_position.y
		anchor = ground
		if nav_anchor_y > ground:
			anchor = minf(nav_anchor_y, ground + CLIMB_RISE)
	var target := anchor + hover_height + hover_offset + climb_boost
	var lift := clampf((target - global_position.y) * 2.4, -4.0, 4.0)
	velocity.y = move_toward(velocity.y, lift, buoyancy * delta)
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = 0.0

func tilt() -> void:
	if model == null:
		return
	var sway := sin(time_alive * wobble_speed * 1.3 + hover_offset) * 0.09
	var bob := sin(time_alive * 0.9 + hover_offset) * 0.02
	model.rotation = Vector3(model_home_rotation.x, model_home_rotation.y, model_home_rotation.z + sway)
	model.position = model_home_position + Vector3(0.0, bob, 0.0)

func laugh() -> void:
	if model == null:
		return
	if laugh_tween != null:
		laugh_tween.kill()
	laugh_tween = create_tween()
	laugh_tween.tween_property(model, "scale", model_scale * Vector3(1.12, 0.86, 1.12), 0.10)
	laugh_tween.tween_property(model, "scale", model_scale, 0.18)

func promote_boss(tuning: Dictionary) -> void:
	boss = true
	death_blast = false
	super.promote_boss(tuning)

func die() -> void:
	if not alive:
		return
	pounce_timer = 0.0
	pouncing = false
	if death_blast:
		explode()
	super.die()

func explode() -> void:
	if player == null or not is_instance_valid(player):
		return
	var offset := player.global_position - global_position
	if Vector2(offset.x, offset.z).length() > pop_radius:
		return
	if absf(offset.y) > 1.6:
		return
	if player.has_method("take_hit"):
		player.take_hit(pop_damage)
