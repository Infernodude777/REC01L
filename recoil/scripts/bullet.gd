extends Node3D

const IMPACT_SCENE := preload("res://scenes/impact.tscn")

@export var speed := 20.0
@export var damage := 34.0
@export var gravity := 8.0
@export var bounce_keep := 0.72
@export var hop := 1.0
@export var max_bounces := 4
@export var bank_power := 1.0
@export var knockback := 0.0

@export var rest_offset := 0.11
@export var model_length := 0.64
@export var tracer_length := 0.88
@export var tracer_radius := 0.024
@export var tracer_color := Color(1.0, 0.66, 0.22)
@export_flags_3d_physics var hit_layer := 1 | 2
@export var body_color := Color(0, 0, 0, 0)
@export var shooter: Node3D
@export var pickable := true
@export var rest_lifetime := 5.0

@export_group("Resting")
@export var floor_normal_y := 0.7
@export var surface_clearance := 0.10
@export var rest_probe_radius := 0.06

@export_group("Banks")
@export var wall_normal_y := 0.5
@export var bank_damage_step := 0.30
@export var bank_damage_cap := 2.2
@export var bank_refund := 1

var direction := Vector3.FORWARD
var shooter_rid: RID

var velocity := Vector3.ZERO
var bounces := 0
var banks := 0
var refunded := false
var base_damage := 0.0
var last_target: Node = null
var prepared := false
var resting := false
var hit_lock := 0.0
var rest_probe: Shape3D

func _ready() -> void:
	add_to_group("bullet")

func _physics_process(delta: float) -> void:
	if not prepared:
		prepared = true
		base_damage = damage
		velocity = direction * speed
		prepare_visual()
	hit_lock = maxf(hit_lock - delta, 0.0)
	velocity.y -= gravity * delta
	var from := global_position
	var to := from + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from, to, hit_layer)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	if shooter_rid.is_valid():
		query.exclude = [shooter_rid]

	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		global_position = to
		face_travel()
		return

	var point: Vector3 = result.position
	var collider: Object = result.collider
	var normal: Vector3 = result.normal
	if normal.dot(velocity) > 0.0:
		normal = -normal

	if collider is Area3D and from.distance_to(point) < 0.6:
		var area_parent := (collider as Node).get_parent()
		if area_parent == null or not area_parent.has_method("take_hit"):
			global_position = to
			return

	var target := collider as Node
	while target != null and not target.has_method("take_hit"):
		target = target.get_parent()
	if target != null and is_shooter_part(target):
		global_position = to
		face_travel()
		return
	if target != null:
		var fresh := hit_lock <= 0.0 or (banks > 0 and target != last_target)
		if fresh:
			last_target = target
			target.set_meta("bank_bonus", mini(banks, 2))
			target.take_hit(hit_damage(), collider.get_meta("headshot", false))
			if knockback > 0.0 and target.has_method("knockback"):
				target.call("knockback", velocity.normalized(), knockback, knockback * 0.55, 0.22)
			hit_lock = 0.25
			refund_bank_round()
		spawn_impact(point)
		global_position = to
		face_travel()
		return

	bounce(point, normal)

func bounce(point: Vector3, normal: Vector3) -> void:
	bounces += 1
	var energy := velocity.length()
	spawn_impact(point)
	if absf(normal.y) < wall_normal_y:
		banks += 1
	velocity = velocity.bounce(normal) * bounce_keep
	if normal.y > 0.6:
		velocity.y = maxf(velocity.y, minf(hop, velocity.length() * 1.4))
	trigger_warp(point, energy)
	if bounces >= max_bounces and normal.y >= floor_normal_y:
		if settle(point, normal):
			return
	var heading := velocity.normalized()
	global_position = point + normal * surface_clearance + heading * 0.02
	face_travel()

func bank_scale() -> float:
	return minf(1.0 + bank_damage_step * banks * bank_power, bank_damage_cap)

func hit_damage() -> float:
	var base := base_damage if base_damage > 0.0 else damage
	return base * bank_scale()

func refund_bank_round() -> void:
	if refunded or banks <= 0 or shooter == null or not is_instance_valid(shooter):
		return
	if not shooter.has_method("refund_round"):
		return
	refunded = true
	shooter.refund_round(bank_refund)

func settle(point: Vector3, normal: Vector3) -> bool:
	var rest := point + normal * rest_offset
	if not rest_clear(rest):
		return false
	global_position = rest
	var flat := Vector3(randf() - 0.5, 0.0, randf() - 0.5)
	if flat.length_squared() < 0.0001:
		flat = Vector3.RIGHT
	look_at(global_position + flat.normalized(), Vector3.UP)
	velocity = Vector3.ZERO
	resting = true
	set_physics_process(false)
	var tracer := get_node_or_null("Tracer") as Node3D
	if tracer != null:
		tracer.visible = false
	add_to_group("shell")
	if not pickable:
		get_tree().create_timer(rest_lifetime).timeout.connect(_expire)
	return true

func rest_clear(point: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = rest_shape()
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.transform = Transform3D(Basis(), point)
	if shooter_rid.is_valid():
		query.exclude = [shooter_rid]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func rest_shape() -> Shape3D:
	if rest_probe == null:
		var sphere := SphereShape3D.new()
		sphere.radius = rest_probe_radius
		rest_probe = sphere
	return rest_probe

func is_pickable() -> bool:
	return pickable

func _expire() -> void:
	if not resting:
		return
	if get_tree() == null:
		return
	queue_free()

func collect() -> void:
	queue_free()

func trigger_warp(point: Vector3, energy: float) -> void:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("warp"):
		return
	scene.warp(point, clampf(energy / speed, 0.12, 1.0))

func face_travel() -> void:
	if velocity.length_squared() < 0.000001:
		return
	var heading := velocity.normalized()
	var up := Vector3.UP
	if absf(heading.dot(up)) > 0.99:
		up = Vector3.RIGHT
	look_at(global_position + heading, up)

func prepare_visual() -> void:
	apply_body_color()
	fit_model()
	build_tracer()
	face_travel()

func is_shooter_part(target: Node) -> bool:
	if shooter == null or not is_instance_valid(shooter):
		return false
	return target == shooter or shooter.is_ancestor_of(target)

func apply_body_color() -> void:
	if body_color.a <= 0.0:
		return
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_surface_override_material(surface) as StandardMaterial3D
			if material == null:
				material = mesh_instance.mesh.surface_get_material(surface) as StandardMaterial3D
			if material == null:
				continue
			var albedo := material.albedo_color
			if albedo.b <= albedo.r or albedo.b <= albedo.g:
				continue
			var tinted := material.duplicate() as StandardMaterial3D
			tinted.albedo_color = body_color
			tinted.emission_enabled = true
			tinted.emission = body_color
			tinted.emission_energy_multiplier = 0.45
			mesh_instance.set_surface_override_material(surface, tinted)

func fit_model() -> void:
	var meshes := find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return
	var origin_inverse := global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for node in meshes:
		var mesh_instance := node as MeshInstance3D
		var mesh_box: AABB = (origin_inverse * mesh_instance.global_transform) * mesh_instance.get_aabb()
		box = mesh_box if first else box.merge(mesh_box)
		first = false
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if longest <= 0.0:
		return
	var fit := model_length / longest
	var model := get_child(0) as Node3D
	if model == null:
		return
	var fitted := global_transform * Transform3D(Basis().scaled(Vector3.ONE * fit), -box.get_center() * fit)
	model.global_transform = fitted * origin_inverse * model.global_transform

func build_tracer() -> void:
	if has_node("Tracer"):
		return
	var mesh := CylinderMesh.new()
	mesh.height = tracer_length
	mesh.top_radius = tracer_radius
	mesh.bottom_radius = tracer_radius
	mesh.radial_segments = 6
	mesh.rings = 1
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(tracer_color, 0.8)
	material.emission_enabled = true
	material.emission = tracer_color
	material.emission_energy_multiplier = 2.0
	var streak := MeshInstance3D.new()
	streak.name = "Tracer"
	streak.mesh = mesh
	streak.material_override = material
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streak.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	streak.position = Vector3(0.0, 0.0, tracer_length * 0.5)
	add_child(streak)

func spawn_impact(point: Vector3) -> void:
	var parent := get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		return
	var impact := IMPACT_SCENE.instantiate()
	parent.add_child(impact)
	impact.global_position = point
