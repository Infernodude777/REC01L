extends Node3D

const IMPACT_SCENE := preload("res://scenes/impact.tscn")

@export var speed := 18.0
@export var damage := 20.0
@export var gravity := 16.0
@export var model_length := 0.64
@export var tracer_length := 0.88
@export var tracer_radius := 0.024
@export var tracer_color := Color(1.0, 0.66, 0.22)
@export var body_color := Color(0.93, 0.05, 0.08)
@export_flags_3d_physics var hit_layer := 1 | 8
@export var life := 6.0
@export var shooter: Node3D

var direction := Vector3.FORWARD
var shooter_rid: RID
var velocity := Vector3.ZERO
var resting := false
var prepared := false

func _ready() -> void:
	add_to_group("bullet")
	get_tree().create_timer(life).timeout.connect(queue_free)

func _physics_process(delta: float) -> void:
	if not prepared:
		prepared = true
		velocity = direction * speed
		prepare_visual()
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
	global_position = result.position
	var collider: Object = result.collider
	var target := collider as Node
	while target != null and not target.has_method("take_hit"):
		target = target.get_parent()
	if target != null and not is_shooter_part(target):
		target.take_hit(damage, collider.get_meta("headshot", false))
	spawn_impact(result.position)
	queue_free()

func is_shooter_part(target: Node) -> bool:
	if shooter == null or not is_instance_valid(shooter):
		return false
	return target == shooter or shooter.is_ancestor_of(target)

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
