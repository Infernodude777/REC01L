extends "res://scripts/clown.gd"

const WALL_NODE := "InvisibleWall"

@export_group("Shove")
@export var shove_damage := 6.0
@export var shove_reach := 0.85
@export var shove_windup := 0.18
@export var shove_recover := 0.45
@export var shove_gap := 0.9

@export_group("Invisible Wall")
@export var wall_cooldown := 6.5
@export var wall_distance := 1.6
@export var wall_width := 1.3
@export var wall_height := 0.95
@export var wall_thickness := 0.12
@export var wall_time := 4.0
@export var wall_min_range := 1.4
@export var wall_max_range := 7.0

var wall_cd := 0.0
var windup := 0.0
var wall: StaticBody3D
var wall_material: StandardMaterial3D

func _ready() -> void:
	super._ready()
	attack_timer = randf_range(0.5, 1.0)
	wall_cd = randf_range(2.0, 3.5)

func is_mime() -> bool:
	return true

func _physics_process(delta: float) -> void:
	if not alive:
		return
	fall_speed = velocity.y
	stun_cooldown_timer = maxf(stun_cooldown_timer - delta, 0.0)
	knockback_lock = maxf(knockback_lock - delta, 0.0)
	wall_cd = maxf(wall_cd - delta, 0.0)
	if windup > 0.0:
		windup = maxf(windup - delta, 0.0)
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
	attack_timer = maxf(attack_timer - delta, 0.0)
	face_towards(flat, delta)

	if wall_cd <= 0.0 and distance >= wall_min_range and distance <= wall_max_range:
		wall_cd = wall_cooldown if raise_wall(flat, distance) else 0.8

	if distance <= shove_reach and absf(to_player.y) < 0.7 and attack_timer <= 0.0 and windup <= 0.0:
		end_duck()
		attack_timer = shove_recover + shove_gap
		windup = shove_windup
		pose(-0.22)
		shove()
	elif windup <= 0.0:
		step(delta, to_player, distance)

func shove() -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.has_method("take_hit"):
		player.take_hit(shove_damage)

func step(delta: float, to_player: Vector3, distance: float) -> void:
	boss_move(delta, Vector3(to_player.x, 0.0, to_player.z), to_player, distance)

func pose(pitch: float) -> void:
	if model == null:
		return
	model.rotation = Vector3(model_home_rotation.x + pitch, model_home_rotation.y, model_home_rotation.z)
	model.position = model_home_position

func clear_pose() -> void:
	if model == null:
		return
	model.rotation = model_home_rotation
	model.position = model_home_position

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

func reset_stance() -> void:
	super.reset_stance()
	windup = 0.0
	clear_pose()
