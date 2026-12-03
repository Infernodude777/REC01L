extends CharacterBody3D

signal died
signal health_changed(current: float, maximum: float)
signal respawned

const BULLET_SCENE := preload("res://scenes/clown_bullet.tscn")
const GUN_SCENE := preload("res://scenes/gun.tscn")
const SHOT_SOUND := preload("res://sounds/gun/pistol-sound-effect_zejYI9w.mp3")
const POOF_SCENE := preload("res://scenes/poof.tscn")
const PATHFIND_SCRIPT := preload("res://scripts/pathfind.gd")
const BOSS_SPEED := ["chase_speed", "move_speed"]
const BOSS_COOLDOWN := ["burst_cooldown", "fire_timer"]
const BOSS_WINDUP := ["burst_gap"]
const BOSS_REACH := ["hold_distance", "close_distance", "spot_max_distance"]

@export_group("Health")
@export var max_health := 100.0
@export var respawn_delay := 2.5
@export var headshot_multiplier := 2.0
@export_range(0.0, 0.4, 0.01) var size_spread := 0.08

@export_group("Movement")
@export var chase_speed := 1.5
@export var speed_spread := 0.12
@export var acceleration := 30.0
@export var turn_speed := 10.0
@export var jump_speed := 5.4
@export var gravity := 22.0
@export var duck_speed_scale := 0.55
@export var duck_squash := 0.72

@export_group("Bounce")
@export var bounce_restitution := 0.35
@export var bounce_threshold := 1.6
@export var bob_height := 0.03
@export var bob_speed := 9.0

@export_group("Stomp")
@export var stun_time := 1.6
@export var stun_wobble := 0.22
@export var stun_animation := "Die"
@export var stun_damage := 0.0
@export var stun_cooldown := 5.0

@export_group("Pathfinding")
@export var repath_interval := 0.3
@export var retreat_time := 0.55
@export var flank_interval_min := 4.0
@export var flank_interval_max := 8.0

@export_group("Gun")
@export var hold_pose := "Aim"
@export var hold_blend := 0.2
@export var gun_length := 0.26
@export var shell_color := Color(0.92, 0.09, 0.12)
@export var metal_color := Color(1.0, 0.92, 0.55)
@export var accent_color := Color(0.16, 0.62, 0.3)

@export_group("Shooting")
@export var bullet_color := Color(0.93, 0.05, 0.08)
@export var bullet_damage := 15.0
@export var bullet_speed := 18.0
@export var bullet_gravity := 16.0
@export var burst_size := 3
@export var burst_gap := 0.16
@export var burst_cooldown := 3.0
@export var aim_spread := 1.0
@export var blind_spread := 9.0
@export var blind_lift := 20.0
@export var sight_range := 26.0
@export var lead_factor := 0.75

@export_group("Spacing")
@export var hold_distance := 5.0
@export var close_distance := 3.1
@export var sidestep_time_min := 1.4
@export var sidestep_time_max := 2.8

@export_group("Positioning")
@export var spot_samples := 18
@export var spot_max_distance := 8.5
@export var spot_recheck := 1.4
@export var spot_arrive := 0.45
@export var spot_separation := 3.0
@export var spot_drift := 0.45
@export var body_radius := 0.22

var health := 100.0
var alive := true
var respawn_enabled := true
var nav_ready := false
var ducked := false

var stunned := false
var stun_timer := 0.0
var stun_cooldown_timer := 0.0
var stun_tween: Tween
var knockback_lock := 0.0

var agent: NavigationAgent3D
var pathfinder
var player: Node3D
var home: Transform3D
var move_speed := 1.5
var hop_timer := 0.0
var fall_speed := 0.0
var bob_phase := 0.0

var model: Node3D
var model_scale := Vector3.ONE
var model_home_position := Vector3.ZERO
var model_home_rotation := Vector3.ZERO
var anim_player: AnimationPlayer
var current_animation := ""
var flinch_tween: Tween

var body_shape: CollisionShape3D
var stand_shape: Shape3D
var crouch_shape: CapsuleShape3D
var stand_height := 0.59
var crouch_height := 0.33
var gun_pivot: Node3D
var gun: Node3D
var muzzle: Marker3D
var fire_timer := 0.0
var burst_left := 0
var burst_gap_timer := 0.0
var sidestep_sign := 1.0
var sidestep_timer := 0.0
var blind_yaw := 0.0
var blind_pitch := 0.0
var sees_player := false
var spot := Vector3.ZERO
var spot_timer := 0.0
var spot_lost := 0.0
var spot_progress_timer := 0.0
var spot_progress_anchor := Vector3.ZERO
var shot_players: Array[AudioStreamPlayer3D] = []
var shot_index := 0
var body_probe: Shape3D

func _ready() -> void:
	add_to_group("clown")
	health = max_health
	home = global_transform
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	for node in find_children("*", "AnimationPlayer", true, false):
		anim_player = node as AnimationPlayer
		break
	var size_scale := 1.0 + randf_range(-size_spread, size_spread)
	model = get_node_or_null("clown") as Node3D
	if model != null:
		model_scale = model.scale * size_scale
		model.scale = model_scale
		model_home_position = model.position
		model_home_rotation = model.rotation
	agent = get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	body_shape = get_node_or_null("Body") as CollisionShape3D
	if body_shape != null:
		var capsule := body_shape.shape as CapsuleShape3D
		if capsule != null:
			stand_shape = capsule.duplicate()
			(stand_shape as CapsuleShape3D).height = capsule.height * size_scale
			stand_height = (stand_shape as CapsuleShape3D).height
			crouch_height = maxf(stand_height * 0.55, 0.2)
			crouch_shape = capsule.duplicate() as CapsuleShape3D
			crouch_shape.height = crouch_height
			body_shape.shape = stand_shape
			body_shape.position.y = stand_height * 0.5
	for area_name in ["Hurtbox", "HeadHurtbox"]:
		var area := get_node_or_null(area_name) as Node3D
		if area != null:
			area.scale = Vector3.ONE * size_scale
	move_speed = maxf(0.8, chase_speed + randf_range(-speed_spread, speed_spread))
	fire_timer = randf_range(0.6, 1.3)
	sidestep_sign = 1.0 if randf() < 0.5 else -1.0
	sidestep_timer = randf_range(sidestep_time_min, sidestep_time_max)
	player = get_tree().get_first_node_in_group("player")
	pathfinder = PATHFIND_SCRIPT.new()
	pathfinder.setup(self, agent)
	if player != null:
		pathfinder.set_player(player)
	loop_animations()
	play_animation("Idle")
	setup_gun()
	play_animation(hold_pose, hold_blend)
	health_changed.emit(health, max_health)

func loop_animations() -> void:
	if anim_player == null:
		return
	for animation_name in ["Idle", "Walk", "Run", hold_pose]:
		if anim_player.has_animation(animation_name):
			anim_player.get_animation(animation_name).loop_mode = Animation.LOOP_LINEAR

func promote_boss(tuning: Dictionary) -> void:
	var size_scale := float(tuning.get("size", 1.8))
	var health_scale := float(tuning.get("health", 2.0))
	var speed_scale := float(tuning.get("speed", 1.4))
	var damage_scale := float(tuning.get("damage", 1.4))
	var reach_scale := float(tuning.get("reach", size_scale))
	var windup_scale := float(tuning.get("windup", 1.0))
	var cooldown_scale := float(tuning.get("cooldown", 1.0))
	if size_scale <= 0.0:
		return
	if model != null:
		model_scale *= size_scale
		model.scale = model_scale
	if body_shape != null and stand_shape != null:
		var stand := stand_shape.duplicate() as CapsuleShape3D
		stand.radius *= size_scale
		stand.height *= size_scale
		stand_shape = stand
		stand_height = stand.height
		crouch_height = maxf(stand_height * 0.55, 0.2)
		var crouch := CapsuleShape3D.new()
		if crouch_shape != null:
			crouch = crouch_shape.duplicate() as CapsuleShape3D
		crouch.radius *= size_scale
		crouch.height = crouch_height
		crouch_shape = crouch
		body_shape.shape = stand_shape
		body_shape.position.y = stand_height * 0.5
	for area_name in ["Hurtbox", "HeadHurtbox"]:
		var area := get_node_or_null(area_name) as Node3D
		if area != null:
			area.scale *= size_scale
	var bar := get_node_or_null("HealthBar") as Node3D
	if bar != null:
		bar.position.y *= size_scale
	if agent != null:
		agent.radius *= size_scale
		agent.height *= size_scale
	body_radius *= size_scale
	max_health *= health_scale
	health = max_health
	bullet_damage *= damage_scale
	for property in BOSS_REACH:
		scale_property(property, reach_scale)
	for property in BOSS_WINDUP:
		scale_property(property, windup_scale)
	for property in BOSS_COOLDOWN:
		scale_property(property, cooldown_scale)
	for property in BOSS_SPEED:
		scale_property(property, speed_scale)
	health_changed.emit(health, max_health)

func scale_property(property: String, factor: float) -> void:
	if property in self:
		set(property, float(get(property)) * factor)

func play_animation(animation_name: String, blend := 0.18) -> void:
	if anim_player == null or not anim_player.has_animation(animation_name):
		return
	if current_animation == animation_name:
		if not anim_player.is_playing():
			anim_player.play(animation_name, blend)
		return
	current_animation = animation_name
	anim_player.play(animation_name, blend)
	var horizontal := Vector2(velocity.x, velocity.z).length()
	if animation_name == "Walk":
		anim_player.speed_scale = clampf(horizontal / 1.4, 0.85, 1.6)
	elif animation_name == "Run":
		anim_player.speed_scale = clampf(horizontal / 2.8, 0.85, 1.5)
	elif animation_name != "Die":
		anim_player.speed_scale = 1.0

func update_animation() -> void:
	var horizontal := Vector2(velocity.x, velocity.z).length()
	update_bob(horizontal)
	if horizontal < 0.2:
		play_animation(hold_pose, hold_blend)
	elif horizontal > 1.1:
		play_animation("Run")
	else:
		play_animation("Walk")

func update_bob(horizontal: float) -> void:
	if model == null:
		return
	var pace := clampf(horizontal / maxf(move_speed, 0.1), 0.0, 1.2)
	bob_phase += get_physics_process_delta_time() * bob_speed * (0.4 + pace)
	model.position.y = model_home_position.y + absf(sin(bob_phase)) * bob_height * pace

func apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = -0.5

func launch(force: float) -> void:
	if not alive:
		return
	velocity.y = maxf(velocity.y, force * 1.5)
	hop_timer = maxf(hop_timer, 0.7)

func knockback(direction: Vector3, force: float, lift: float, lock: float) -> void:
	if not alive:
		return
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001 and player != null and is_instance_valid(player):
		flat = global_position - player.global_position
		flat.y = 0.0
	if flat.length_squared() > 0.0001:
		flat = flat.normalized()
	velocity.x = flat.x * force
	velocity.z = flat.z * force
	velocity.y = maxf(velocity.y, lift)
	knockback_lock = lock
	hop_timer = maxf(hop_timer, 0.4)
	burst_left = 0
	fire_timer = maxf(fire_timer, 0.4)
	flinch()

func knockback_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	update_animation()

func stomp(_from: Node3D = null) -> bool:
	if not alive:
		return false
	if stun_cooldown_timer > 0.0:
		return false
	stun_cooldown_timer = stun_cooldown
	if stun_damage > 0.0:
		take_hit(stun_damage)
		if not alive:
			return true
	reset_stance()
	stunned = true
	stun_timer = stun_time
	velocity.x = 0.0
	velocity.z = 0.0
	hop_timer = 0.0
	burst_left = 0
	burst_gap_timer = 0.0
	fire_timer = maxf(fire_timer, 1.0)
	spot = Vector3.ZERO
	spot_timer = 0.0
	spot_lost = 0.0
	if pathfinder != null:
		pathfinder.reset()
	flinch()
	stun_wobble_effect()
	play_animation(stun_animation, 0.08)
	return true

func stun_tick(delta: float) -> void:
	stun_timer = maxf(stun_timer - delta, 0.0)
	if knockback_lock <= 0.0:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	if stun_timer <= 0.0:
		end_stun()

func end_stun() -> void:
	reset_stance()
	fire_timer = maxf(fire_timer, 0.5)
	current_animation = ""
	update_animation()

func stun_wobble_effect() -> void:
	if model == null:
		return
	if stun_tween != null:
		stun_tween.kill()
	stun_tween = create_tween().set_loops()
	stun_tween.tween_property(model, "rotation:z", stun_wobble, 0.14)
	stun_tween.tween_property(model, "rotation:z", -stun_wobble, 0.28)
	stun_tween.tween_property(model, "rotation:z", 0.0, 0.14)

func check_bounce() -> void:
	if fall_speed > -bounce_threshold or not is_on_floor():
		return
	velocity.y = -fall_speed * bounce_restitution

func face_towards(direction: Vector3, delta: float) -> void:
	if direction.length_squared() < 0.001:
		return
	var yaw := atan2(direction.x, direction.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(turn_speed * delta, 0.0, 1.0))

func begin_duck() -> void:
	if ducked:
		return
	ducked = true
	if body_shape != null and crouch_shape != null:
		body_shape.shape = crouch_shape
		body_shape.position.y = crouch_height * 0.5
	if model != null:
		model.scale = Vector3(model_scale.x, model_scale.y * duck_squash, model_scale.z)

func end_duck() -> void:
	if not ducked:
		return
	if not can_stand():
		return
	ducked = false
	if body_shape != null and stand_shape != null:
		body_shape.shape = stand_shape
		body_shape.position.y = stand_height * 0.5
	if model != null:
		model.scale = model_scale

func can_stand() -> bool:
	if not ducked or body_shape == null:
		return true
	return not test_move(global_transform, Vector3.UP * (stand_height - crouch_height))

func reset_stance() -> void:
	if stun_tween != null:
		stun_tween.kill()
		stun_tween = null
	stunned = false
	stun_timer = 0.0
	ducked = false
	if body_shape != null and stand_shape != null:
		body_shape.shape = stand_shape
		body_shape.position.y = stand_height * 0.5
	if model != null:
		model.scale = model_scale
		model.rotation = model_home_rotation
		model.position = model_home_position

func setup_gun() -> void:
	gun_pivot = get_node_or_null("clown/GunHold") as Node3D
	if gun_pivot == null:
		push_warning("GunClown: no clown/GunHold node, gun disabled")
		return
	gun = gun_pivot.get_node_or_null("Gun") as Node3D
	if gun == null:
		gun = GUN_SCENE.instantiate()
		gun.name = "Gun"
		gun_pivot.add_child(gun)
	fit_gun()
	paint_gun()
	build_muzzle()
	build_shot_players()

func fit_gun() -> void:
	var box := gun_box()
	if box.size.z <= 0.0001:
		return
	var length := box.size.z * gun_pivot.global_basis.get_scale().z
	if length <= 0.0001:
		return
	gun.scale = gun.scale * (gun_length / length)
	box = gun_box()
	gun.position.y -= box.get_center().y
	gun.position.x -= box.get_center().x
	gun.position.z -= box.position.z

func gun_box() -> AABB:
	var to_pivot := gun_pivot.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for node in gun.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var mesh_box: AABB = (to_pivot * mesh_instance.global_transform) * mesh_instance.get_aabb()
		box = mesh_box if first else box.merge(mesh_box)
		first = false
	return box

func paint_gun() -> void:
	for node in gun.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_surface_override_material(surface)
			if source == null:
				source = mesh_instance.mesh.surface_get_material(surface)
			var material := source as StandardMaterial3D
			if material == null:
				continue
			var painted := material.duplicate() as StandardMaterial3D
			match material.resource_name:
				"FlatParts":
					painted.albedo_texture = null
					painted.albedo_color = shell_color
					painted.emission_enabled = true
					painted.emission = shell_color
					painted.emission_energy_multiplier = 0.5
				"BotParts":
					painted.albedo_color = metal_color
				_:
					painted.albedo_texture = null
					painted.albedo_color = accent_color
					painted.emission_enabled = false
			painted.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mesh_instance.set_surface_override_material(surface, painted)

func build_muzzle() -> void:
	if muzzle != null:
		return
	var box := gun_box()
	muzzle = Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0.0, 0.0, box.end.z)
	gun_pivot.add_child(muzzle)

func build_shot_players() -> void:
	if gun_pivot == null:
		return
	for i in 3:
		var shot := AudioStreamPlayer3D.new()
		shot.name = "Shot%d" % i
		shot.stream = SHOT_SOUND
		shot.volume_db = -2.0
		shot.unit_size = 2.5
		shot.max_distance = 26.0
		gun_pivot.add_child(shot)
		shot_players.append(shot)

func play_shot() -> void:
	if shot_players.is_empty():
		return
	shot_players[shot_index].play()
	shot_index = (shot_index + 1) % shot_players.size()

func _physics_process(delta: float) -> void:
	if not alive:
		burst_left = 0
		return
	fall_speed = velocity.y
	stun_cooldown_timer = maxf(stun_cooldown_timer - delta, 0.0)
	knockback_lock = maxf(knockback_lock - delta, 0.0)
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
	if pathfinder == null:
		pathfinder = PATHFIND_SCRIPT.new()
		pathfinder.setup(self, agent)
		pathfinder.set_player(player)
	hop_timer = maxf(hop_timer - delta, 0.0)

	var to_player := player.global_position - global_position
	var flat := Vector3(to_player.x, 0.0, to_player.z)
	var distance := flat.length()
	var forward := flat / distance if distance > 0.001 else -global_basis.z

	face_towards(flat, delta)
	aim(delta, distance, to_player)
	shoot_cycle(delta)

	var desired := steer(delta, to_player, distance, forward)
	var probe: Dictionary = {}
	if pathfinder != null:
		probe = pathfinder.classify(desired, distance)
		# A tall prop in the direct line: trust the navmesh corner instead of
		# grinding into it, exactly like the melee bosses do.
		if String(probe.get("kind", "clear")) == "tall":
			var nav: Vector3 = pathfinder.nav_direction()
			if nav.length_squared() > 0.01 and pathfinder.step_clear(nav, pathfinder.stand_height() * 0.55):
				desired = nav
				probe = pathfinder.classify(desired, distance)
	var kind := String(probe.get("kind", "clear"))
	var low_ahead := kind == "duck"
	if ducked:
		if not low_ahead and can_stand():
			end_duck()
	elif low_ahead and is_on_floor():
		begin_duck()

	var speed := move_speed * (duck_speed_scale if ducked else 1.0)
	velocity.x = move_toward(velocity.x, desired.x * speed, acceleration * delta)
	velocity.z = move_toward(velocity.z, desired.z * speed, acceleration * delta)
	if not ducked and is_on_floor() and hop_timer <= 0.0:
		var wants_jump := kind == "jump" or kind == "ledge"
		if not wants_jump and desired.length_squared() > 0.01 and kind == "tall" and pathfinder.wall_ahead(desired):
			wants_jump = true
		if wants_jump:
			velocity.y = jump_speed
			hop_timer = 0.7

	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	pathfinder.track_stuck(delta, forward, distance)
	track_spot_progress(delta)
	update_animation()

func steer(delta: float, to_player: Vector3, distance: float, forward: Vector3) -> Vector3:
	update_spot(delta)
	if distance < close_distance:
		var escape := -forward
		if pathfinder != null and pathfinder.wall_ahead(escape):
			escape = Vector3(-forward.z, 0.0, forward.x) * sidestep_sign
		return escape.normalized() * 0.85
	var to_spot := spot - global_position
	to_spot.y = 0.0
	if to_spot.length() > spot_arrive:
		return path_direction(to_spot)
	return hold_spot(delta, to_spot, forward)

func track_spot_progress(delta: float) -> void:
	spot_progress_timer += delta
	if spot_progress_timer < 1.0:
		return
	var travelled := global_position.distance_to(spot_progress_anchor)
	spot_progress_anchor = global_position
	spot_progress_timer = 0.0
	var to_spot := spot - global_position
	to_spot.y = 0.0
	if to_spot.length() > spot_arrive and travelled < 0.2:
		spot = Vector3.ZERO
		spot_lost = 1.0

func update_spot(delta: float) -> void:
	spot_timer = maxf(spot_timer - delta, 0.0)
	if spot == Vector3.ZERO or not spot_valid():
		spot_lost += delta
	else:
		spot_lost = 0.0
	if spot == Vector3.ZERO or spot_timer <= 0.0 or spot_lost > 0.4:
		pick_spot()

func pick_spot() -> void:
	spot_timer = spot_recheck
	spot_lost = 0.0
	if player == null or not is_instance_valid(player):
		return
	var origin := player.global_position
	if not nav_ready or agent == null:
		var away := global_position - origin
		away.y = 0.0
		if away.length_squared() < 0.01:
			away = -global_basis.z
		spot = origin + away.normalized() * hold_distance
		return
	var claimed: Array[Vector3] = []
	for other in get_tree().get_nodes_in_group("clown"):
		if other == self:
			continue
		var other_body := other as Node3D
		if other_body != null:
			claimed.append(other_body.global_position)
	var start_angle := randf() * TAU
	var best := Vector3.ZERO
	var best_score := -INF
	for i in spot_samples:
		var angle := start_angle + TAU * float(i) / float(spot_samples)
		var radius := randf_range(hold_distance * 0.7, spot_max_distance)
		var candidate := origin + Vector3(sin(angle), 0.0, cos(angle)) * radius
		var snapped := nav_snap(candidate)
		if snapped.distance_to(candidate) > 1.3:
			continue
		if absf(snapped.y - origin.y) > 1.6:
			continue
		if not space_clear(snapped):
			continue
		var score := 8.0 if spot_sight(snapped) else 0.0
		score -= absf(snapped.distance_to(origin) - hold_distance) * 1.2
		score -= snapped.distance_to(global_position) * 0.55
		for other_position in claimed:
			if snapped.distance_to(other_position) < spot_separation:
				score -= 2.5
		if score > best_score:
			best_score = score
			best = snapped
	if best != Vector3.ZERO:
		spot = best

func spot_valid() -> bool:
	if spot == Vector3.ZERO or player == null or not is_instance_valid(player):
		return false
	var reach := Vector2(spot.x - player.global_position.x, spot.z - player.global_position.z).length()
	if reach < hold_distance * 0.5 or reach > spot_max_distance * 1.4:
		return false
	if absf(spot.y - player.global_position.y) > 1.6:
		return false
	return spot_sight(spot)

func spot_sight(point: Vector3) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var from := point + Vector3.UP * 0.45
	var to: Vector3 = player.global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func space_clear(point: Vector3) -> bool:
	var from := point + Vector3.UP * 0.1
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * maxf(stand_height, 0.4), 1)
	query.exclude = [get_rid()]
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return false
	return body_clear(point)

func body_clear(point: Vector3) -> bool:
	var capsule := body_probe as CapsuleShape3D
	if capsule == null:
		capsule = CapsuleShape3D.new()
		body_probe = capsule
	capsule.radius = body_radius
	capsule.height = maxf(stand_height + body_radius * 2.0, body_radius * 2.0 + 0.1)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	query.transform = Transform3D(Basis(), point + Vector3.UP * (capsule.height * 0.5 + 0.05))
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func nav_snap(point: Vector3) -> Vector3:
	var map := get_world_3d().navigation_map
	if not NavigationServer3D.map_is_active(map):
		return point
	return NavigationServer3D.map_get_closest_point(map, point)

func path_direction(to_spot: Vector3) -> Vector3:
	if agent != null and nav_ready:
		if agent.target_position.distance_squared_to(spot) > 0.09:
			agent.target_position = spot
		var step := agent.get_next_path_position() - global_position
		step.y = 0.0
		if step.length() > 0.15:
			return step.normalized()
	return to_spot.normalized()

func hold_spot(delta: float, to_spot: Vector3, forward: Vector3) -> Vector3:
	if to_spot.length() > 0.08:
		return to_spot.normalized() * 0.6
	sidestep_timer = maxf(sidestep_timer - delta, 0.0)
	if sidestep_timer <= 0.0:
		sidestep_sign = -sidestep_sign
		sidestep_timer = randf_range(sidestep_time_min, sidestep_time_max)
	var side := Vector3(-forward.z, 0.0, forward.x) * sidestep_sign
	if pathfinder != null and pathfinder.clearance(side, 1.1) < 0.6:
		sidestep_sign = -sidestep_sign
		return Vector3.ZERO
	if (global_position + side * spot_drift - spot).length() > spot_arrive * 2.0:
		sidestep_sign = -sidestep_sign
		return Vector3.ZERO
	return side * 0.4

func aim(delta: float, distance: float, to_player: Vector3) -> void:
	if gun_pivot == null or muzzle == null:
		return
	var target := aim_point(distance, to_player)
	var offset := target - gun_pivot.global_position
	var flat := Vector2(offset.x, offset.z).length()
	var pitch := atan2(offset.y, maxf(flat, 0.01))
	gun_pivot.rotation.x = lerp_angle(gun_pivot.rotation.x, -pitch, clampf(delta * 9.0, 0.0, 1.0))

func aim_point(distance: float, to_player: Vector3) -> Vector3:
	var origin := gun_pivot.global_position if gun_pivot != null else global_position + Vector3.UP * 0.3
	if player == null or not is_instance_valid(player):
		return origin - global_basis.z * maxf(distance, 2.0)
	var chest: Vector3 = player.global_position + Vector3.UP * 0.35
	sees_player = can_see(chest)
	var travel := distance / maxf(bullet_speed, 1.0)
	if sees_player:
		chest += Vector3.UP * 0.5 * bullet_gravity * travel * travel
		chest += Vector3(player.velocity.x, 0.0, player.velocity.z) * travel * lead_factor
		return chest
	var flat := Vector3(to_player.x, 0.0, to_player.z)
	if flat.length_squared() < 0.0001:
		flat = -global_basis.z
	flat = flat.normalized()
	var lift := deg_to_rad(blind_pitch + blind_lift)
	var direction := flat * cos(lift) + Vector3.UP * sin(lift)
	direction = direction.rotated(Vector3.UP, deg_to_rad(blind_yaw)).normalized()
	return origin + direction * maxf(flat.length(), 1.5)

func can_see(point: Vector3) -> bool:
	var origin := gun_pivot.global_position if gun_pivot != null else global_position + Vector3.UP * 0.3
	if origin.distance_to(point) > sight_range:
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, point, 1)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func shoot_cycle(delta: float) -> void:
	fire_timer = maxf(fire_timer - delta, 0.0)
	if burst_left > 0:
		burst_gap_timer = maxf(burst_gap_timer - delta, 0.0)
		if burst_gap_timer <= 0.0:
			fire()
		return
	if fire_timer <= 0.0:
		burst_left = burst_size
		fire_timer = burst_cooldown
		blind_yaw = randf_range(-blind_spread, blind_spread)
		blind_pitch = randf_range(-4.0, 4.0)
		fire()

func fire() -> void:
	if muzzle == null or gun_pivot == null:
		burst_left = 0
		return
	burst_left -= 1
	burst_gap_timer = burst_gap
	var to_player := Vector3.ZERO
	var distance := 0.0
	if player != null and is_instance_valid(player):
		to_player = player.global_position - global_position
		distance = Vector2(to_player.x, to_player.z).length()
	var target := aim_point(distance, to_player)
	var direction := (target - muzzle.global_position).normalized()
	var spread := deg_to_rad(aim_spread if sees_player else blind_spread * 0.5)
	if spread > 0.0:
		direction = direction.rotated(Vector3.UP, randf_range(-spread, spread))
		var side := direction.cross(Vector3.UP)
		if side.length_squared() > 0.0001:
			direction = direction.rotated(side.normalized(), randf_range(-spread, spread))
		direction = direction.normalized()

	var bullet := BULLET_SCENE.instantiate()
	bullet.direction = direction
	bullet.damage = bullet_damage
	bullet.speed = bullet_speed
	bullet.gravity = bullet_gravity
	bullet.shooter_rid = get_rid()
	bullet.shooter = self
	bullet.hit_layer = 1 | 8
	bullet.body_color = bullet_color
	var parent := get_parent()
	if parent == null:
		parent = get_tree().current_scene
	parent.add_child(bullet)
	bullet.global_position = muzzle.global_position
	play_shot()

func take_hit(amount: float, headshot := false) -> void:
	if not alive:
		return
	health -= amount * (headshot_multiplier if headshot else 1.0)
	health_changed.emit(maxf(health, 0.0), max_health)
	flinch()
	if health <= 0.0:
		die()

func flinch() -> void:
	if model == null:
		return
	if flinch_tween != null:
		flinch_tween.kill()
	model.scale = model_scale * Vector3(1.06, 0.95, 1.06)
	flinch_tween = create_tween()
	flinch_tween.tween_property(model, "scale", model_scale, 0.16)

func set_hurt_layers(enabled: bool) -> void:
	collision_layer = 4 if enabled else 0
	var hurtbox := get_node_or_null("Hurtbox") as Area3D
	if hurtbox != null:
		hurtbox.collision_layer = 2 if enabled else 0
	var head_hurtbox := get_node_or_null("HeadHurtbox") as Area3D
	if head_hurtbox != null:
		head_hurtbox.collision_layer = 2 if enabled else 0

func die() -> void:
	if not alive:
		return
	alive = false
	stun_cooldown_timer = 0.0
	burst_left = 0
	velocity = Vector3.ZERO
	spot = Vector3.ZERO
	spot_timer = 0.0
	spot_lost = 0.0
	reset_stance()
	if pathfinder != null:
		pathfinder.reset()
	set_hurt_layers(false)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("clear_shooter_bullets"):
		scene.clear_shooter_bullets(self)
	died.emit()
	play_animation("Die", 0.08)
	burst()
	await get_tree().create_timer(1.1).timeout
	if model != null:
		model.visible = false
	if not respawn_enabled:
		queue_free()
		return
	await get_tree().create_timer(respawn_delay).timeout
	move_to_spawn()
	if model != null:
		model.visible = true
	burst()
	health = max_health
	alive = true
	fire_timer = randf_range(0.6, 1.3)
	current_animation = ""
	set_hurt_layers(true)
	play_animation("Idle")
	health_changed.emit(health, max_health)
	respawned.emit()
	if nav_ready and agent != null and player != null and is_instance_valid(player):
		agent.target_position = player.global_position

func move_to_spawn() -> void:
	reset_stance()
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("pick_spawn"):
		global_transform = scene.pick_spawn(self)
	else:
		transform = home
	velocity = Vector3.ZERO
	spot = Vector3.ZERO
	spot_progress_anchor = global_position
	if pathfinder != null:
		pathfinder.reset()

func burst() -> void:
	var parent := get_tree().current_scene
	if parent == null:
		return
	var poof := POOF_SCENE.instantiate()
	parent.add_child(poof)
	poof.global_position = global_position + Vector3(0.0, 0.1, 0.0)
