class_name GloveWeapon
extends Node3D

signal hit(point: Vector3, normal: Vector3)

const SPRING_NEAR := -0.042
const SPRING_SPAN := 0.176
const KNUCKLE_DEPTH := 0.378
const SHOCKWAVE_SCENE := preload("res://scenes/shockwave.tscn")

@export_group("Punch")
@export var damage := 26.0
@export var reach := 0.26
@export var hit_radius := 0.09
@export var extend_speed := 3.1
@export var retract_speed := 5.4
@export var cooldown_time := 0.42

@export_group("Hyper")
@export var hyper_damage := 3.3
@export var hyper_reach := 2.6
@export var hyper_knockback := 1.7
@export var hyper_splash_radius := 4.2
@export var hyper_splash_damage := 10.0
@export_range(0.0, 1.0) var hyper_recoil_scale := 0.5
@export var charge_pull := 0.06

@export_group("Recoil")
@export var punch_recoil := 4.5
@export var punch_lock := 0.22
@export var punch_recoil_up := 0.0
@export var punch_enemy_knockback := 5.5
@export var punch_enemy_lift := 2.2
@export var haymaker_knock := 1.6
@export var enemy_lock := 0.25

@export_group("Look")
@export var rest_offset := Vector3(0.11, -0.10, -0.07)
@export var rest_rotation := Vector3(0.0, 0.0, 0.0)
@export var glove_size := 0.5

@onready var rig: Node3D = $Rig
@onready var cast: ShapeCast3D = $Cast
@onready var fist: Node3D = rig.find_child("GloveRig", true, false) as Node3D
@onready var spring: Node3D = rig.find_child("Spring", true, false) as Node3D

var player: Node3D
var camera: Camera3D
var travel := 0.0
var punching := false
var retracting := false
var cooldown := 0.0
var equipped := false
var charge_amount := 0.0
var punch_power := 1.0
var punch_knock := 1.0
var punch_recoil_scale := 1.0
var punch_reach := 0.0
var punch_count := 0
var haymaker := false
var fist_rest := Vector3.ZERO
var spring_rest := Vector3.ZERO
var rig_rest := Vector3.ZERO
var flinch_tween: Tween

func _ready() -> void:
	top_level = true
	punch_reach = reach
	rig.scale = Vector3.ONE * glove_size
	rig.rotation_degrees = rest_rotation
	rig.position = rest_offset
	rig_rest = rig.rotation
	if fist != null:
		fist_rest = fist.position
	else:
		push_warning("GloveWeapon: no GloveRig node in the glove model, falling back to sliding the rig")
	if spring != null:
		spring_rest = spring.position
	place_cast()
	var sphere := cast.shape as SphereShape3D
	if sphere != null:
		var sized := sphere.duplicate() as SphereShape3D
		sized.radius = hit_radius
		cast.shape = sized
	follow_camera()
	set_equipped(equipped)

func place_cast() -> void:
	cast.position = Vector3(0.0, 0.0, rest_offset.z - KNUCKLE_DEPTH * glove_size)
	cast.target_position = Vector3.ZERO
	cast.enabled = false

func set_equipped(value: bool) -> void:
	equipped = value
	visible = value
	cast.enabled = false
	if value:
		return
	finish_punch()
	place_rig()

func paint_white() -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_surface_override_material(surface)
			if source == null:
				source = mesh_instance.mesh.surface_get_material(surface)
			var material := source as StandardMaterial3D
			if material == null:
				continue
			var part := material.resource_name
			if part == "GloveMount" or part == "GloveRod" or part == "GloveSpring":
				continue
			var tint := material.albedo_color
			if part.is_empty() and tint.b >= tint.r and tint.b >= tint.g:
				continue
			var white := material.duplicate() as StandardMaterial3D
			white.albedo_texture = null
			white.albedo_color = Color(0.9, 0.9, 0.9) if part == "GloveSeam" else Color(1.0, 1.0, 1.0)
			white.metallic = 0.0
			white.roughness = 0.62 if part == "GloveTrim" else 0.48
			white.emission_enabled = false
			mesh_instance.set_surface_override_material(surface, white)

func setup(player_body: Node3D, view: Camera3D) -> void:
	player = player_body
	camera = view
	var solid := player_body as CollisionObject3D
	if solid != null:
		cast.add_exception(solid)
	follow_camera()

func _physics_process(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	follow_camera()
	if not equipped:
		cast.enabled = false
		return
	if punching:
		if retracting:
			travel = move_toward(travel, 0.0, retract_speed * delta)
			if travel <= 0.0:
				finish_punch()
		else:
			travel = minf(travel + extend_speed * delta, punch_reach)
			cast_punch()
			if travel >= punch_reach:
				retracting = true
	cast.enabled = punching and not retracting
	place_rig()

func follow_camera() -> void:
	if camera == null or not is_instance_valid(camera):
		return
	global_transform = Transform3D(camera.global_basis.orthonormalized(), camera.global_position)

func place_rig() -> void:
	var extend := travel / maxf(glove_size, 0.001)
	var pull := charge_amount * charge_pull
	rig.scale = Vector3.ONE * glove_size * (1.0 + charge_amount * 0.1)
	if fist != null:
		var shiver := Vector3.ZERO
		if charge_amount > 0.0:
			var t := Time.get_ticks_msec() * 0.06
			shiver = Vector3(sin(t), cos(t * 1.3), 0.0) * 0.0025 * charge_amount
		fist.position = fist_rest + Vector3(0.0, 0.0, -extend + pull) + shiver
	else:
		rig.position = rest_offset + Vector3(0.0, 0.0, -travel + pull)
	if spring != null:
		var stretch := clampf(1.0 + extend / SPRING_SPAN, 1.0, 4.0)
		spring.scale = Vector3(1.0, 1.0, stretch)
		spring.position = spring_rest + Vector3(0.0, 0.0, SPRING_NEAR * (1.0 - stretch))

func aim_direction() -> Vector3:
	if camera != null and is_instance_valid(camera):
		return -camera.global_basis.z.normalized()
	return -global_basis.z

func punch(amount := 0.0) -> bool:
	if not equipped or punching or cooldown > 0.0:
		return false
	amount = clampf(amount, 0.0, 1.0)
	charge_amount = 0.0
	punch_power = 1.0 + (hyper_damage - 1.0) * amount
	punch_knock = 1.0 + (hyper_knockback - 1.0) * amount
	punch_recoil_scale = lerpf(1.0, hyper_recoil_scale, amount)
	punch_reach = reach * lerpf(1.0, hyper_reach, amount)
	punch_count += 1
	haymaker = Shop.haymaker_every() > 0 and punch_count % Shop.haymaker_every() == 0
	cooldown = cooldown_time * Shop.punch_cooldown_scale()
	punching = true
	retracting = false
	travel = 0.0
	return true

func set_charge(amount: float) -> void:
	charge_amount = clampf(amount, 0.0, 1.0)

func cast_punch() -> void:
	cast.target_position = Vector3(0.0, 0.0, -(travel + 0.02))
	cast.force_shapecast_update()
	if not cast.is_colliding():
		return
	var origin := cast.global_position
	var forward := -cast.global_basis.z
	var best := 0
	var nearest := INF
	for i in cast.get_collision_count():
		var along := (cast.get_collision_point(i) - origin).dot(forward)
		if along < nearest:
			nearest = along
			best = i
	var collider := cast.get_collider(best) as Node
	if collider == null:
		return
	var stop := clampf(nearest + hit_radius, 0.0, travel)
	strike(collider, cast.get_collision_point(best), cast.get_collision_normal(best), stop)

func strike(collider: Node, point: Vector3, normal: Vector3, stop: float) -> void:
	travel = clampf(stop, 0.0, punch_reach)
	retracting = true
	var body := resolve_body(collider)
	var haymaker_hit := haymaker
	if haymaker_hit:
		punch_knock *= haymaker_knock
	var power := punch_power * (Shop.haymaker_scale() if haymaker_hit else 1.0)
	if body != null:
		body.call("take_hit", damage * power, is_headshot(collider))
	var target := push_target(collider)
	if target != null:
		knock_enemy(target)
	if punch_power > 1.05:
		splash(point, body)
		spawn_shockwave(point)
	elif haymaker_hit:
		spawn_shockwave(point, 1.6)
		haymaker_feedback(point)
	apply_recoil()
	hit.emit(point, normal)

func splash(point: Vector3, primary: Node) -> void:
	for node in get_tree().get_nodes_in_group("clown"):
		var clown := node as Node3D
		if clown == null or clown == primary or not bool(clown.get("alive")):
			continue
		var offset := clown.global_position - point
		if Vector2(offset.x, offset.z).length() > hyper_splash_radius:
			continue
		if clown.has_method("take_hit"):
			clown.call("take_hit", hyper_splash_damage * punch_power)
		if clown.has_method("knockback"):
			var away := offset
			away.y = 0.0
			if away.length_squared() < 0.0001:
				away = aim_direction()
			clown.call("knockback", away.normalized(), punch_enemy_knockback * punch_knock * 0.8, punch_enemy_lift, enemy_lock)

func spawn_shockwave(point: Vector3, radius_scale := 1.0) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var wave := SHOCKWAVE_SCENE.instantiate() as Shockwave
	scene.add_child(wave)
	wave.global_position = point
	wave.play(hyper_splash_radius * 0.6 * radius_scale, aim_direction())

func haymaker_feedback(point: Vector3) -> void:
	if player != null and is_instance_valid(player) and player.has_method("dip"):
		player.call("dip", 1.0)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("warp"):
		scene.warp(point, 1.0)

func resolve_body(collider: Node) -> Node:
	var node := collider
	while node != null:
		if node.has_method("take_hit"):
			return node
		node = node.get_parent()
	return null

func is_headshot(collider: Node) -> bool:
	if collider.has_meta("headshot"):
		return bool(collider.get_meta("headshot"))
	return collider is Area3D and collider.name.to_lower().contains("head")

func push_target(collider: Node) -> Node3D:
	var node := collider
	while node != null:
		if node.is_in_group("clown") and node.has_method("knockback"):
			return node as Node3D
		node = node.get_parent()
	return null

func knock_enemy(target: Node3D) -> void:
	target.call("knockback", aim_direction(), punch_enemy_knockback * punch_knock, punch_enemy_lift * (0.5 + punch_knock * 0.5), enemy_lock)

func apply_recoil() -> void:
	if player == null or not is_instance_valid(player):
		return
	var body := player as CharacterBody3D
	if body == null:
		return
	body.velocity = -aim_direction() * punch_recoil * punch_power * punch_recoil_scale + Vector3.UP * punch_recoil_up
	player.set("recoil_lock", punch_lock * (1.0 + (punch_power - 1.0) * 0.5))

func flinch() -> void:
	if flinch_tween != null:
		flinch_tween.kill()
	rig.rotation = rig_rest
	flinch_tween = create_tween()
	flinch_tween.tween_property(rig, "rotation", rig_rest + Vector3(-0.28, 0.0, 0.0), 0.09)
	flinch_tween.tween_property(rig, "rotation", rig_rest, 0.3)

func finish_punch() -> void:
	punching = false
	retracting = false
	travel = 0.0
	cast.enabled = false
	punch_power = 1.0
	punch_knock = 1.0
	punch_recoil_scale = 1.0
	punch_reach = reach
	charge_amount = 0.0
	haymaker = false
