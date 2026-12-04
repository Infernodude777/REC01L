extends "res://scripts/clown.gd"

const SHOCKWAVE_SCENE := preload("res://scenes/shockwave.tscn")
const TELEGRAPH_SCENE := preload("res://scenes/slam_telegraph.tscn")

enum Phase { CHASE, CHARGE, RAISE, RECOVER }

@export_group("Slam")
@export var slam_damage := 20.0
@export var slam_radius := 1.9
@export var slam_outer_damage := 8.0
@export var slam_outer_radius := 3.0
@export var slam_range := 2.3
@export var slam_windup := 0.72
@export var slam_recover := 0.5
@export var slam_cooldown := 3.4

@export_group("Charge")
@export var charge_range := 7.0
@export var charge_speed := 4.6
@export var charge_windup := 0.3
@export var charge_time := 0.55
@export var charge_cooldown := 3.4

@export_group("Bulk")
@export var knockback_scale := 0.45

var phase := Phase.CHASE
var phase_timer := 0.0
var slam_cd := 0.0
var charge_cd := 0.0
var launched := false
var run_time := 0.0
var telegraph: Node3D

func _ready() -> void:
	super._ready()
	attack_timer = randf_range(0.5, 1.0)
	slam_cd = randf_range(0.8, 1.6)
	charge_cd = randf_range(0.6, 1.4)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	sync_telegraph()
	fall_speed = velocity.y
	stun_cooldown_timer = maxf(stun_cooldown_timer - delta, 0.0)
	knockback_lock = maxf(knockback_lock - delta, 0.0)
	slam_cd = maxf(slam_cd - delta, 0.0)
	charge_cd = maxf(charge_cd - delta, 0.0)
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
		Phase.CHARGE:
			tick_charge(delta, to_player)
		Phase.RAISE:
			tick_raise(delta, to_player)
		Phase.RECOVER:
			tick_recover(delta, to_player)
		_:
			tick_chase(delta, flat, distance, to_player)

func tick_chase(delta: float, flat: Vector3, distance: float, to_player: Vector3) -> void:
	attack_timer = maxf(attack_timer - delta, 0.0)
	face_towards(flat, delta)
	var level := absf(to_player.y) < 1.1
	if level and distance <= slam_range:
		# Stay dangerous in melee instead of pacing out a full cooldown.
		slam_cd = minf(slam_cd, 1.5)
		if slam_cd <= 0.0:
			begin_raise(flat)
			return
	if level and distance > slam_range and distance <= charge_range and charge_cd <= 0.0 and lane_clear(flat, distance):
		begin_charge(flat)
		return
	step(delta, flat, to_player, distance)

func step(delta: float, flat: Vector3, to_player: Vector3, distance: float) -> void:
	boss_move(delta, flat, to_player, distance)

func lane_clear(flat: Vector3, distance: float) -> bool:
	if flat.length_squared() < 0.0001:
		return false
	var from := global_position + Vector3.UP * stand_height * 0.55
	var to := from + flat.normalized() * minf(distance, charge_range)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# ---------------------------------------------------------------------------
# Slam
# ---------------------------------------------------------------------------

func begin_raise(flat: Vector3) -> void:
	end_duck()
	phase = Phase.RAISE
	phase_timer = slam_windup
	slam_cd = slam_cooldown
	velocity.x = 0.0
	velocity.z = 0.0
	face_towards(flat, 1.0)

func tick_raise(delta: float, to_player: Vector3) -> void:
	phase_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	pose_clip("SlamRaise", clampf(1.0 - phase_timer / maxf(slam_windup, 0.01), 0.0, 1.0))
	if phase_timer > 0.0:
		return
	impact()
	phase = Phase.RECOVER
	phase_timer = slam_recover

func impact() -> void:
	hide_telegraph()
	shockwave()
	if player == null or not is_instance_valid(player):
		return
	var offset := player.global_position - global_position
	var distance := Vector2(offset.x, offset.z).length()
	if distance > slam_outer_radius or absf(offset.y) > 1.2:
		return
	if player.has_method("take_hit"):
		player.take_hit(slam_damage if distance <= slam_radius else slam_outer_damage)

func shockwave() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var wave := SHOCKWAVE_SCENE.instantiate()
	if wave == null:
		return
	scene.add_child(wave)
	var body := wave as Node3D
	if body != null:
		body.global_position = global_position + Vector3.UP * 0.08
	if wave.has_method("play"):
		wave.call("play", slam_outer_radius, -global_basis.z)

# The slam telegraph follows the wind-up: a ring around the blast radius and an
# inner ring that sweeps out to it, so the tell is readable before the hit.
func sync_telegraph() -> void:
	if phase != Phase.RAISE:
		hide_telegraph()
		return
	if telegraph == null:
		show_telegraph()
	if telegraph == null:
		return
	telegraph.global_position = global_position + Vector3.UP * 0.04
	telegraph.call("set_progress", clampf(1.0 - phase_timer / maxf(slam_windup, 0.01), 0.0, 1.0))

func show_telegraph() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var node := TELEGRAPH_SCENE.instantiate() as Node3D
	if node == null:
		return
	scene.add_child(node)
	node.global_position = global_position + Vector3.UP * 0.04
	node.call("begin", slam_outer_radius)
	telegraph = node

func hide_telegraph() -> void:
	if telegraph == null:
		return
	var node := telegraph
	telegraph = null
	if is_instance_valid(node):
		node.call("release")

func tick_recover(delta: float, to_player: Vector3) -> void:
	phase_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	pose_clip("SlamImpact", clampf(1.0 - phase_timer / maxf(slam_recover, 0.01), 0.0, 1.0))
	if phase_timer > 0.0:
		return
	attack_rest()
	phase = Phase.CHASE
	attack_timer = maxf(attack_timer, 0.3)
	slam_cd = minf(slam_cd, 1.5)
	charge_cd = minf(charge_cd, 1.2)

# ---------------------------------------------------------------------------
# Charge
# ---------------------------------------------------------------------------

func begin_charge(flat: Vector3) -> void:
	end_duck()
	phase = Phase.CHARGE
	phase_timer = charge_windup + charge_time
	charge_cd = charge_cooldown
	launched = false
	run_time = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	face_towards(flat, 1.0)

func tick_charge(delta: float, to_player: Vector3) -> void:
	phase_timer -= delta
	if phase_timer > charge_time:
		var w := clampf(1.0 - (phase_timer - charge_time) / maxf(charge_windup, 0.01), 0.0, 1.0)
		pose_clip("ChargeWindup", w)
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
		apply_gravity(delta)
		move_and_slide()
		return
	if not launched:
		launched = true
		run_time = 0.0
		burst()
	run_time += delta
	var heading := charge_heading(to_player)
	velocity.x = heading.x * charge_speed
	velocity.z = heading.z * charge_speed
	face_towards(heading, delta)
	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	pose_clip("ChargeRun", run_time / maxf(charge_time, 0.01))
	if phase_timer <= 0.0 or (is_on_wall() and run_time > 0.12):
		impact()
		phase = Phase.RECOVER
		phase_timer = slam_recover

func charge_heading(to_player: Vector3) -> Vector3:
	var aim := Vector3(to_player.x, 0.0, to_player.z)
	if player != null and is_instance_valid(player):
		aim += Vector3(player.velocity.x, 0.0, player.velocity.z) * 0.16
	if aim.length_squared() < 0.0001:
		aim = -global_basis.z
	return aim.normalized()

func knockback(direction: Vector3, force: float, lift: float, lock: float) -> void:
	super.knockback(direction, force * knockback_scale, lift * knockback_scale, lock * 0.7)

func reset_stance() -> void:
	super.reset_stance()
	hide_telegraph()
	phase = Phase.CHASE
	phase_timer = 0.0
	launched = false
	run_time = 0.0
	attack_rest()

func die() -> void:
	hide_telegraph()
	phase = Phase.CHASE
	super.die()
