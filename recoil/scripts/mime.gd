extends "res://scripts/clown.gd"

const WALL_NODE := "InvisibleWall"

@export_group("Shove")
@export var shove_damage := 7.0
@export var shove_reach := 0.95
@export var shove_windup := 0.2
@export var shove_recover := 0.42
@export var shove_gap := 0.45
@export var shove_step := 2.2

@export_group("Invisible Wall")
@export var wall_cooldown := 4.6
@export var wall_distance := 1.6
@export var wall_width := 1.3
@export var wall_height := 0.95
@export var wall_thickness := 0.12
@export var wall_time := 4.0
@export var wall_min_range := 1.4
@export var wall_max_range := 7.0
@export var wall_cast := 0.3

@export_group("Phase")
@export var phase_time := 1.0
@export var phase_cooldown := 6.5
@export var phase_chance := 0.8
@export var phase_speed_scale := 1.6
@export var phase_range := 7.5
@export var phase_min_range := 1.2

var wall_cd := 0.0
var wall: StaticBody3D
var wall_material: StandardMaterial3D

var shove_t := 0.0
var shove_hit := false
var shove_dir := Vector3.FORWARD

var cast_t := 0.0
var cast_done := false
var cast_flat := Vector3.FORWARD
var cast_distance := 0.0

var phasing := false
var phase_elapsed := 0.0
var phase_cd := 0.0
var base_mask := 0
var ghost_restore: Dictionary = {}

func _ready() -> void:
	super._ready()
	attack_timer = randf_range(0.4, 0.9)
	wall_cd = randf_range(1.4, 2.4)
	phase_cd = randf_range(1.5, 3.0)
	base_mask = collision_mask

func is_mime() -> bool:
	return true

func _physics_process(delta: float) -> void:
	if not alive:
		return
	fall_speed = velocity.y
	stun_cooldown_timer = maxf(stun_cooldown_timer - delta, 0.0)
	knockback_lock = maxf(knockback_lock - delta, 0.0)
	wall_cd = maxf(wall_cd - delta, 0.0)
	phase_cd = maxf(phase_cd - delta, 0.0)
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
	if phasing:
		phase_tick(delta)
		return

	var to_player := player.global_position - global_position
	var flat := Vector3(to_player.x, 0.0, to_player.z)
	var distance := flat.length()
	attack_timer = maxf(attack_timer - delta, 0.0)
	face_towards(flat, delta)

	if shove_t > 0.0:
		tick_shove(delta)
		return
	if cast_t > 0.0:
		tick_cast(delta)
		return
	if try_phase(flat, distance):
		return
	if wall_cd <= 0.0 and distance >= wall_min_range and distance <= wall_max_range:
		begin_cast(flat, distance)
		return
	if distance <= shove_reach and absf(to_player.y) < 0.75 and attack_timer <= 0.0:
		begin_shove(flat)
		return
	step(delta, to_player, distance)

func step(delta: float, to_player: Vector3, distance: float) -> void:
	boss_move(delta, Vector3(to_player.x, 0.0, to_player.z), to_player, distance)

# ---------------------------------------------------------------------------
# Shove
# ---------------------------------------------------------------------------

func begin_shove(flat: Vector3) -> void:
	end_duck()
	if flat.length_squared() < 0.0001:
		flat = -global_basis.z
	shove_dir = flat.normalized()
	shove_t = shove_windup + shove_recover
	shove_hit = false
	attack_timer = shove_t + shove_gap
	velocity.x = 0.0
	velocity.z = 0.0
	face_towards(shove_dir, 1.0)

func tick_shove(delta: float) -> void:
	var total := shove_windup + shove_recover
	shove_t = maxf(shove_t - delta, 0.0)
	var elapsed := total - shove_t
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta * 0.6)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta * 0.6)
	if not shove_hit and elapsed >= shove_windup:
		shove_hit = true
		velocity.x = shove_dir.x * shove_step
		velocity.z = shove_dir.z * shove_step
		strike_shove()
	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	pose_clip("Shove", elapsed / maxf(shove_windup + shove_recover, 0.01))
	if shove_t <= 0.0:
		attack_rest()

func strike_shove() -> void:
	if player == null or not is_instance_valid(player):
		return
	if not in_shove_range():
		return
	if player.has_method("take_hit"):
		player.take_hit(shove_damage)

func in_shove_range() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var offset := player.global_position - global_position
	return Vector2(offset.x, offset.z).length() <= shove_reach + 0.15 and absf(offset.y) < 0.85

# ---------------------------------------------------------------------------
# Invisible wall
# ---------------------------------------------------------------------------

func begin_cast(flat: Vector3, distance: float) -> void:
	end_duck()
	wall_cd = wall_cooldown
	cast_t = wall_cast
	cast_done = false
	cast_flat = flat
	cast_distance = distance
	velocity.x = 0.0
	velocity.z = 0.0

func tick_cast(delta: float) -> void:
	cast_t = maxf(cast_t - delta, 0.0)
	var w := 1.0 - cast_t / maxf(wall_cast, 0.01)
	if not cast_done and w >= 0.5:
		cast_done = true
		if not raise_wall(cast_flat, cast_distance):
			wall_cd = 1.0
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	apply_gravity(delta)
	move_and_slide()
	check_bounce()
	pose_clip("Cast", w)
	if cast_t <= 0.0:
		attack_rest()

func raise_wall(flat: Vector3, distance: float) -> bool:
	if flat.length_squared() < 0.0001:
		return false
	var dir := flat.normalized()
	var spot := global_position + dir * minf(wall_distance, distance - 0.35)
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.8, spot + Vector3.DOWN * 1.0, 1)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var floor_point: Vector3 = hit.position
	var parent := get_parent()
	if parent == null:
		return false

	clear_wall()
	wall = StaticBody3D.new()
	wall.name = WALL_NODE
	wall.collision_layer = 1
	wall.collision_mask = 0

	var box := BoxShape3D.new()
	box.size = Vector3(wall_width, wall_height, wall_thickness)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = wall_height * 0.5
	wall.add_child(shape)

	var mesh := BoxMesh.new()
	mesh.size = box.size
	wall_material = pane_material()
	var pane := MeshInstance3D.new()
	pane.name = "Pane"
	pane.mesh = mesh
	pane.material_override = wall_material
	pane.position.y = wall_height * 0.5
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.add_child(pane)

	parent.add_child(wall)
	wall.global_position = Vector3(spot.x, floor_point.y + 0.02, spot.z)
	wall.rotation.y = atan2(dir.x, dir.z)
	wall.create_tween().tween_property(wall_material, "albedo_color:a", 0.03, wall_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	get_tree().create_timer(wall_time).timeout.connect(wall.queue_free)
	return true

func pane_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(0.78, 0.90, 1.0, 0.16)
	material.emission_enabled = true
	material.emission = Color(0.62, 0.85, 1.0)
	material.emission_energy_multiplier = 0.5
	return material

func clear_wall() -> void:
	if wall != null and is_instance_valid(wall):
		wall.queue_free()
	wall = null

# ---------------------------------------------------------------------------
# Phase: the mime decides a wall is worth walking through
# ---------------------------------------------------------------------------

func try_phase(flat: Vector3, distance: float) -> bool:
	if phasing or phase_cd > 0.0:
		return false
	if distance < phase_min_range or distance > phase_range:
		return false
	if flat.length_squared() < 0.0001:
		return false
	if not blocked_route(flat.normalized()):
		return false
	if randf() > phase_chance:
		phase_cd = 1.2
		return false
	begin_phase()
	return true

func blocked_route(heading: Vector3) -> bool:
	if player == null or not is_instance_valid(player) or pathfinder == null:
		return false
	# Step through once the wall is at arm's length, or when the only route
	# the navmesh found is a long way round and sight is blocked.
	var reach := maxf(stand_height * 1.1, 0.8)
	if pathfinder.probe(heading, reach) < reach - 0.05:
		return true
	return not path_open() and detour_ratio() > 1.6

func path_open() -> bool:
	if player == null or not is_instance_valid(player):
		return true
	var eye := global_position + Vector3.UP * stand_height * 0.6
	var target := player.global_position + Vector3.UP * 0.3
	var query := PhysicsRayQueryParameters3D.create(eye, target, 1)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func detour_ratio() -> float:
	if agent == null or player == null or not is_instance_valid(player):
		return 1.0
	var path := agent.get_current_navigation_path()
	if path.size() < 2:
		return 1.0
	var walked := 0.0
	for i in range(1, path.size()):
		walked += path[i].distance_to(path[i - 1])
	var straight := global_position.distance_to(player.global_position)
	if straight < 0.6:
		return 1.0
	return walked / straight

func begin_phase() -> void:
	phase_cd = phase_cooldown
	phasing = true
	phase_elapsed = 0.0
	velocity.y = 0.0
	set_collision_mask_value(1, false)
	set_ghost(true)
	burst()

func phase_tick(delta: float) -> void:
	phase_elapsed += delta
	var heading := Vector3.ZERO
	if player != null and is_instance_valid(player):
		var offset := player.global_position - global_position
		heading = Vector3(offset.x, 0.0, offset.z)
	if heading.length_squared() < 0.0001:
		heading = -global_basis.z
	else:
		heading = heading.normalized()
	var speed := move_speed * phase_speed_scale
	velocity.x = heading.x * speed
	velocity.z = heading.z * speed
	velocity.y = 0.0
	face_towards(heading, delta)
	snap_to_floor()
	move_and_slide()
	update_animation()
	pose_clip("Phase", fposmod(phase_elapsed, 1.0))
	if phase_elapsed > 0.22 and path_open() and can_fit():
		end_phase()
		return
	if phase_elapsed >= phase_time * 1.8:
		if not can_fit():
			snap_to_nav()
		end_phase()

func snap_to_floor() -> void:
	var from := global_position + Vector3.UP * 0.6
	var query := PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * 2.6, 1)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	global_position.y = float(hit.position.y) + 0.02

func can_fit() -> bool:
	if pathfinder == null:
		return true
	return pathfinder.can_place(global_position)

func snap_to_nav() -> void:
	var map := get_world_3d().navigation_map
	if not NavigationServer3D.map_is_active(map):
		return
	global_position = NavigationServer3D.map_get_closest_point(map, global_position) + Vector3.UP * 0.05

func end_phase() -> void:
	phasing = false
	phase_elapsed = 0.0
	collision_mask = base_mask
	set_ghost(false)
	velocity.y = 0.0
	if pathfinder != null:
		pathfinder.reset()
	attack_timer = 0.0
	burst()

func set_ghost(on: bool) -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		var pane := node as MeshInstance3D
		if pane == null or pane.mesh == null:
			continue
		if not on:
			var saved = ghost_restore.get(pane)
			if saved == null:
				continue
			for surface in saved.size():
				pane.set_surface_override_material(surface, saved[surface])
			ghost_restore.erase(pane)
			continue
		var originals: Array = []
		for surface in pane.mesh.get_surface_count():
			var original := pane.get_surface_override_material(surface)
			originals.append(original)
			var source := original
			if source == null:
				source = pane.mesh.surface_get_material(surface)
			var material := source as StandardMaterial3D
			if material == null:
				continue
			var ghost := material.duplicate() as StandardMaterial3D
			ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ghost.albedo_color = Color(ghost.albedo_color.r, ghost.albedo_color.g, ghost.albedo_color.b, 0.4)
			ghost.emission_enabled = true
			ghost.emission = Color(0.55, 0.85, 1.0)
			ghost.emission_energy_multiplier = 0.7
			ghost.cull_mode = BaseMaterial3D.CULL_DISABLED
			pane.set_surface_override_material(surface, ghost)
		ghost_restore[pane] = originals

func reset_stance() -> void:
	super.reset_stance()
	shove_t = 0.0
	shove_hit = false
	cast_t = 0.0
	cast_done = false
	if phasing:
		end_phase()
	attack_rest()

func die() -> void:
	shove_t = 0.0
	cast_t = 0.0
	super.die()
