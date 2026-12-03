class_name ImaginaryDoor
extends Node3D

const CHALK := Color(0.93, 0.96, 1.0, 1.0)
const CHALK_SOFT := Color(0.74, 0.86, 1.0, 0.22)
const DOOR_WIDTH := 1.02
const DOOR_HEIGHT := 2.04
const ROUTE_REACH := 10.0
const ROUTE_APPROACH := 0.5
const ROUTE_THROUGH := 1.55

@export var lifetime := 14.0
@export var doorway_half_width := DOOR_WIDTH * 0.5 + 0.15
@export var doorway_depth := 0.8
@export var doorway_height := 2.6
@export var vanish_time := 0.35

var wall: CollisionObject3D
var granted: Array[PhysicsBody3D] = []
var door_normal := Vector3.FORWARD
var age := 0.0
var closing := false
var vanish_tween: Tween

func _ready() -> void:
	add_to_group("imaginary_door")
	build_visual()

func configure(target: CollisionObject3D, normal: Vector3) -> void:
	wall = target
	door_normal = normal.normalized()
	var up := Vector3.UP
	var right := normal.cross(up)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	right = right.normalized()
	global_transform = Transform3D(Basis(right, up, normal.normalized()), global_position + normal.normalized() * 0.015)

func _physics_process(delta: float) -> void:
	if closing:
		return
	if wall == null or not is_instance_valid(wall):
		queue_free()
		return
	age += delta
	if age >= lifetime:
		close()
		return
	sync_exceptions()

func _exit_tree() -> void:
	release_all()

func build_visual() -> void:
	var frame := chalk_material(CHALK)
	var soft := soft_material()
	var half := DOOR_WIDTH * 0.5
	bar_mesh("ChalkPostL", Vector3(-half, DOOR_HEIGHT * 0.5, 0.0), Vector3(0.055, DOOR_HEIGHT, 0.02), frame)
	bar_mesh("ChalkPostR", Vector3(half, DOOR_HEIGHT * 0.5, 0.0), Vector3(0.055, DOOR_HEIGHT, 0.02), frame)
	bar_mesh("ChalkLintel", Vector3(0.0, DOOR_HEIGHT, 0.0), Vector3(DOOR_WIDTH + 0.055, 0.055, 0.02), frame)
	bar_mesh("ChalkThreshold", Vector3(0.0, 0.02, 0.0), Vector3(DOOR_WIDTH + 0.055, 0.045, 0.02), frame)
	bar_mesh("ChalkPanel", Vector3(0.0, DOOR_HEIGHT * 0.5, 0.006), Vector3(DOOR_WIDTH, DOOR_HEIGHT * 0.97, 0.006), soft)
	bar_mesh("ChalkMidRail", Vector3(0.0, DOOR_HEIGHT * 0.55, 0.012), Vector3(DOOR_WIDTH * 0.92, 0.035, 0.012), frame)
	bar_mesh("ChalkKick", Vector3(0.0, DOOR_HEIGHT * 0.18, 0.012), Vector3(DOOR_WIDTH * 0.92, 0.035, 0.012), frame)
	var knob := MeshInstance3D.new()
	knob.name = "ChalkKnob"
	var ball := SphereMesh.new()
	ball.radius = 0.045
	ball.height = 0.09
	ball.radial_segments = 16
	ball.rings = 8
	knob.mesh = ball
	knob.material_override = frame
	knob.position = Vector3(half - 0.16, DOOR_HEIGHT * 0.52, 0.03)
	knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(knob)
	bar_mesh("ChalkHingeTop", Vector3(-half + 0.02, DOOR_HEIGHT * 0.78, 0.02), Vector3(0.09, 0.035, 0.03), frame)
	bar_mesh("ChalkHingeBottom", Vector3(-half + 0.02, DOOR_HEIGHT * 0.22, 0.02), Vector3(0.09, 0.035, 0.03), frame)

func bar_mesh(node_name: String, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	mesh_instance.position = at
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)

func chalk_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission = Color(0.68, 0.82, 1.0)
	material.emission_energy_multiplier = 0.85
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material

func soft_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = CHALK_SOFT
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func sync_exceptions() -> void:
	if wall == null or not is_instance_valid(wall):
		return
	for body in tracked():
		if body == null or not is_instance_valid(body):
			continue
		var inside := within_point(body.global_position)
		var has := granted.has(body)
		if inside and not has:
			body.add_collision_exception_with(wall)
			granted.append(body)
		elif not inside and has:
			body.remove_collision_exception_with(wall)
			granted.erase(body)

func tracked() -> Array[PhysicsBody3D]:
	var bodies: Array[PhysicsBody3D] = []
	for node in get_tree().get_nodes_in_group("player"):
		var body := node as PhysicsBody3D
		if body != null:
			bodies.append(body)
	for node in get_tree().get_nodes_in_group("clown"):
		if not node.has_method("is_mime"):
			continue
		var body := node as PhysicsBody3D
		if body != null:
			bodies.append(body)
	return bodies

func is_passable() -> bool:
	return not closing and wall != null and is_instance_valid(wall) and age < lifetime

func route(from: Vector3, target: Vector3) -> Dictionary:
	if not is_passable():
		return {}
	if from.distance_to(global_position) > ROUTE_REACH:
		return {}
	var plane := Vector3(door_normal.x, 0.0, door_normal.z)
	if plane.length_squared() < 0.0001:
		return {}
	plane = plane.normalized()
	var from_offset := from - global_position
	var target_offset := target - global_position
	var side_body := signf(from_offset.x * plane.x + from_offset.z * plane.z)
	var side_target := signf(target_offset.x * plane.x + target_offset.z * plane.z)
	if side_body == 0.0 or side_target == 0.0 or side_body == side_target:
		return {}
	var door_flat := Vector3(global_position.x, from.y, global_position.z)
	var through := door_flat + plane * side_target * ROUTE_THROUGH
	var inside := within_point(from)
	var waypoint := through
	if not inside:
		waypoint = door_flat + plane * side_body * ROUTE_APPROACH
	var span := Vector2(from.x - global_position.x, from.z - global_position.z).length()
	return {"waypoint": waypoint, "span": span, "through": through, "side": side_body, "inside": inside, "wall": wall}

func within_point(at: Vector3) -> bool:
	var local := to_local(at)
	return absf(local.x) <= doorway_half_width and absf(local.y) <= doorway_height and absf(local.z) <= doorway_depth

func release_all() -> void:
	for body in granted:
		if body != null and is_instance_valid(body) and wall != null and is_instance_valid(wall):
			body.remove_collision_exception_with(wall)
	granted.clear()

func close() -> void:
	if closing:
		return
	closing = true
	release_all()
	if vanish_tween != null and vanish_tween.is_valid():
		vanish_tween.kill()
	vanish_tween = create_tween()
	vanish_tween.tween_property(self, "scale", Vector3(0.92, 0.92, 1.0), vanish_time * 0.4)
	vanish_tween.tween_property(self, "scale", Vector3(0.02, 0.02, 1.0), vanish_time)
	vanish_tween.tween_callback(queue_free)
