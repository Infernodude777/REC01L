extends Node3D

const PICKUP_LENGTH := 0.6

func _ready() -> void:
	add_to_group("shell")
	fit_model()

func fit_model() -> void:
	var meshes := find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return
	var origin_inverse := global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for node in meshes:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var mesh_box: AABB = (origin_inverse * mesh_instance.global_transform) * mesh_instance.get_aabb()
		box = mesh_box if first else box.merge(mesh_box)
		first = false
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if longest <= 0.0:
		return
	var fit := PICKUP_LENGTH / longest
	var model := get_child(0) as Node3D
	if model == null:
		return
	var fitted := global_transform * Transform3D(Basis().scaled(Vector3.ONE * fit), -box.get_center() * fit)
	model.global_transform = fitted * origin_inverse * model.global_transform

func collect() -> void:
	queue_free()

func is_pickable() -> bool:
	return true
