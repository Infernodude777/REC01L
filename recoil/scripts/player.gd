extends CharacterBody3D

signal ammo_changed(current: int, maximum: int)
signal weapon_changed(weapon: int)
signal gun_changed(gun_label: String, slot: int)

enum Weapon { GUN, GLOVE }
const GLOVE_WEAPON := -1

const BULLET_SCENE := preload("res://scenes/bullet.tscn")
const SHOT_SOUND := preload("res://sounds/gun/pistol-sound-effect_zejYI9w.mp3")
const GUN_SHELL := Color(0.86, 0.06, 0.09)
const GUN_METAL := Color(1.0, 0.76, 0.2)
const GUN_POSITION := Vector3(0.19, -0.18, -0.42)
const EXTRA_GUN_MODELS := [
	preload("res://assets/guns/revolver/revolver.glb"),
	preload("res://assets/guns/triple_shot/triple_shot.glb"),
]

const GUN_DEFS := [
	{
		"id": "pistol",
		"name": "PISTOL",
		"damage": 1.0,
		"rate": 1.0,
		"ammo": 10,
		"ammo_cost": 1,
		"pellets": 1,
		"spread": 0.0,
		"speed": 36.0,
		"gravity": 8.0,
		"bounces": 4,
		"recoil": 1.0,
		"knockback": 0.0,
		"bank_power": 1.0,
		"tracer": Color(1.0, 0.66, 0.22),
		"pitch": 1.0,
	},
	{
		"id": "revolver",
		"name": "REVOLVER",
		"damage": 2.5,
		"rate": 2.8,
		"ammo": 6,
		"ammo_cost": 1,
		"pellets": 1,
		"spread": 0.3,
		"speed": 46.0,
		"gravity": 5.0,
		"bounces": 5,
		"recoil": 2.4,
		"knockback": 3.2,
		"bank_power": 1.6,
		"tracer": Color(0.55, 0.95, 1.0),
		"pitch": 0.72,
	},
	{
		"id": "triple_shot",
		"name": "TRIPLE SHOT",
		"damage": 0.52,
		"rate": 2.1,
		"ammo": 18,
		"ammo_cost": 3,
		"pellets": 3,
		"spread": 4.2,
		"speed": 29.0,
		"gravity": 10.0,
		"bounces": 3,
		"recoil": 1.8,
		"knockback": 0.0,
		"bank_power": 0.7,
		"tracer": Color(1.0, 0.42, 0.16),
		"pitch": 1.18,
	},
]

const AMMO_STYLES := {
	"pistol": {
		"kind": "shell",
		"body": Color(0.74, 0.035, 0.05),
		"metal": Color(0.97, 0.72, 0.18),
		"accent": Color(0.16, 0.02, 0.03),
		"metallic": 0.3,
		"roughness": 0.38,
		"glow": 0.0,
		"glow_color": Color(0.0, 0.0, 0.0),
		"radius": 1.0,
		"length": 0.7,
	},
	"revolver": {
		"kind": "cartridge",
		"body": Color(0.86, 0.62, 0.2),
		"metal": Color(0.98, 0.8, 0.32),
		"accent": Color(0.58, 0.31, 0.17),
		"metallic": 0.85,
		"roughness": 0.22,
		"glow": 0.0,
		"glow_color": Color(0.0, 0.0, 0.0),
		"radius": 1.4,
		"length": 0.85,
	},
	"triple_shot": {
		"kind": "cell",
		"body": Color(0.04, 0.62, 0.72),
		"metal": Color(0.28, 0.34, 0.38),
		"accent": Color(0.95, 0.52, 0.2),
		"metallic": 0.7,
		"roughness": 0.26,
		"glow": 2.4,
		"glow_color": Color(0.1, 0.95, 1.0),
		"radius": 1.0,
		"length": 0.62,
	},
}

@export var sprint_speed := 2.0
@export var slide_move_speed := 1.0
@export var jump_speed := 3.3
@export var mouse_sensitivity := 0.0022
@export var scope_fov := 50.0
@export var scope_speed := 12.0
@export var scope_sensitivity := 0.6
@export var health_max := 100.0
@export var hunger_max := 100.0
@export var hunger_slide_drain := 4.0
@export var hunger_regen := 10.0
@export var hunger_slide_jump_cost := 30.0
@export var hunger_punch_cost := 6.0

@export_group("Hyper Punch")
@export var hyper_charge_time := 0.9
@export var hyper_hunger_cost := 22.0
@export var hyper_min_charge := 0.35
@export var hyper_move_scale := 0.45

@export var starve_damage := 2.5
@export var damage := 34.0
@export var bullet_speed := 36.0
@export var bullet_gravity := 8.0
@export var fire_rate := 0.12
@export var bounce_restitution := 0.66
@export var bounce_threshold := 1.6
@export var canister_size := 10
@export var pickup_radius := 0.45
@export var coin_reach := 2.2
@export var slide_time := 0.55
@export var slide_speed := 3.1
@export var sidestep_time := 0.18
@export var sidestep_speed := 7.5
@export var stand_height := 1.8
@export var crouch_height := 0.9
@export var stand_head := 1.62
@export var crouch_head := 0.82

@export_group("Stomp")
@export var stomp_bounce := 1.3
@export var stomp_reach := 0.55
@export var stomp_radius := 0.42
@export var stomp_head_slack := 0.05
@export var stomp_min_fall := 1.2

@export_group("Motion")
@export var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
@export var acceleration := 40.0
@export var pitch_limit := 1.45
@export var recoil_kick := 0.01
@export var recoil_recover := 0.06
@export var recoil_limit := 0.05

@export_group("Imaginary Door")
@export var door_reach := 3.4
@export var door_cooldown := 6.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var muzzle: Marker3D = $Head/Camera3D/Muzzle
@onready var gun: Node3D = $Head/Camera3D/Gun
@onready var glove: GloveWeapon = $Head/Camera3D/Glove
@onready var collider: CollisionShape3D = $Collision

var pitch := 0.0
var cooldown := 0.0
var recoil_offset := 0.0
var dry_player: AudioStreamPlayer
var dry_tween: Tween
var tired_player: AudioStreamPlayer
var ammo := 0
var ammo_cost := 1
var camera_rest := Vector3.ZERO
var dip_tween: Tween
var head_tween: Tween
var shells: Array[Node3D] = []
var slide_timer := 0.0
var sidestep_timer := 0.0
var slide_dir := Vector3.FORWARD
var sidestep_dir := Vector3.RIGHT
var slide_jump := false
var low := false
var stand_shape: Shape3D
var crouch_shape: Shape3D
var fov_default := 80.0
var aiming := false
var weapon := Weapon.GUN
var health := 0.0
var hunger := 0.0
var gun_rest := Vector3.ZERO
var gun_aim := Vector3.ZERO
var gun_models: Array[Node3D] = []
var gun_index := 0
var gun_name := "PISTOL"
var gun_ready := false
var ammo_by_gun := {}
var canister_holder: Node3D
var canister_holders: Dictionary = {}
var shells_by_gun: Dictionary = {}
var base_damage := 34.0
var base_fire_rate := 0.12
var base_ammo := 1.0
var shot_players: Array[AudioStreamPlayer] = []
var shot_index := 0
var boosted := false
var recoil_lock := 0.0
var charging := false
var charge := 0.0
var door_cd := 0.0
var door: ImaginaryDoor

func _ready() -> void:
	Shop.apply_to_player(self)
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera_rest = camera.position
	stand_shape = collider.shape
	crouch_shape = (stand_shape as CapsuleShape3D).duplicate()
	(crouch_shape as CapsuleShape3D).height = crouch_height
	fov_default = camera.fov
	health = health_max
	hunger = hunger_max
	build_gun_models()
	build_shot_players()
	glove.setup(self, camera)
	glove.hit.connect(_on_glove_hit)
	if Shop.owns("white_glove"):
		glove.damage *= 1.45
		glove.hyper_splash_damage *= 1.25
		glove.paint_white()
	var starting := owned_guns()
	if starting.is_empty():
		equip(Weapon.GLOVE)
	else:
		equip_gun(starting[0], false)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sensitivity := mouse_sensitivity * (scope_sensitivity if aiming else 1.0)
		rotate_y(-event.relative.x * sensitivity)
		pitch = clampf(pitch - event.relative.y * sensitivity, -pitch_limit, pitch_limit)
		head.rotation.x = pitch + recoil_offset
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("weapon_1"):
		equip_slot(0)
	elif event.is_action_pressed("weapon_2"):
		equip_slot(1)
	elif event.is_action_pressed("weapon_3"):
		equip_slot(2)
	elif event.is_action_pressed("weapon_4"):
		equip_slot(3)
	elif event is InputEventMouseButton and event.pressed:
		var button := (event as InputEventMouseButton).button_index
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif button == MOUSE_BUTTON_WHEEL_UP:
			cycle_weapon(1)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			cycle_weapon(-1)

func _physics_process(delta: float) -> void:
	var grounded := is_on_floor()
	recoil_lock = maxf(recoil_lock - delta, 0.0)
	var slide_held := Input.is_action_pressed("slide")
	var falling := velocity.y
	if not grounded:
		velocity.y -= gravity * delta
	if Input.is_action_just_pressed("jump") and grounded:
		var sliding := slide_timer > 0.0
		velocity.y = jump_speed
		cancel_low()
		if sliding and hunger > 0.0:
			slide_jump = true
			hunger = maxf(hunger - hunger_slide_jump_cost, 0.0)
			velocity.x = slide_dir.x * slide_speed * 2.0
			velocity.z = slide_dir.z * slide_speed * 2.0
	if Input.is_action_just_pressed("slide") and grounded:
		start_slide(grounded)
	if Input.is_action_just_pressed("sidestep") and grounded:
		start_sidestep(grounded)

	if slide_timer > 0.0:
		slide_timer = maxf(slide_timer - delta, 0.0)
		velocity.x = slide_dir.x * slide_speed
		velocity.z = slide_dir.z * slide_speed
		if slide_timer <= 0.0 and not slide_held:
			stand()
	elif sidestep_timer > 0.0:
		sidestep_timer = maxf(sidestep_timer - delta, 0.0)
		var push := sidestep_speed * (sidestep_timer / sidestep_time)
		velocity.x = sidestep_dir.x * push
		velocity.z = sidestep_dir.z * push
		if sidestep_timer <= 0.0 and not slide_held:
			stand()
	else:
		if slide_held and grounded:
			drop()
		elif low:
			stand()
		if grounded and velocity.y <= 0.0:
			slide_jump = false
		if not slide_jump and recoil_lock <= 0.0:
			var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
			var direction := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
			var speed := slide_move_speed if slide_held else sprint_speed
			if charging:
				speed *= hyper_move_scale
			velocity.x = move_toward(velocity.x, direction.x * speed, acceleration * delta)
			velocity.z = move_toward(velocity.z, direction.z * speed, acceleration * delta)

	if slide_held and grounded and low:
		hunger = maxf(hunger - hunger_slide_drain * delta, 0.0)
	elif not low:
		hunger = minf(hunger + hunger_regen * delta, hunger_max)
	if hunger <= 0.0:
		take_hit(starve_damage * delta)

	move_and_slide()

	if grounded and velocity.y <= 0.0:
		boosted = false

	var clown := stomp_target()
	var underfoot: Node3D = clown_floor() if is_on_floor() else null
	if clown != null and not grounded and falling < -stomp_min_fall and clown.stomp(self):
		land(velocity.y, jump_speed * stomp_bounce)
	elif clown != null or underfoot != null:
		shove_off(clown if clown != null else underfoot)
	elif not grounded and is_on_floor() and falling < -bounce_threshold:
		land(falling)
	collect_shells()

func start_slide(grounded: bool) -> void:
	if not grounded or slide_timer > 0.0 or sidestep_timer > 0.0:
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 0.1:
		flat = -global_basis.z
	slide_dir = flat.normalized()
	slide_timer = slide_time
	drop()

func start_sidestep(grounded: bool) -> void:
	if not grounded or slide_timer > 0.0 or sidestep_timer > 0.0:
		return
	var side := 1.0
	if Input.is_action_pressed("move_left"):
		side = -1.0
	elif Input.is_action_pressed("move_right"):
		side = 1.0
	sidestep_dir = Vector3(global_basis.x.x, 0.0, global_basis.x.z).normalized() * side
	sidestep_timer = sidestep_time
	drop()
	dip(0.4)

func drop() -> void:
	if low:
		return
	low = true
	collider.shape = crouch_shape
	collider.position.y = crouch_height * 0.5
	swing_head(crouch_head)

func stand() -> void:
	if not low:
		return
	if test_move(global_transform, Vector3.UP * (stand_height - crouch_height) * scale.y):
		return
	low = false
	collider.shape = stand_shape
	collider.position.y = stand_height * 0.5
	swing_head(stand_head)

func cancel_low() -> void:
	slide_timer = 0.0
	sidestep_timer = 0.0
	stand()

func swing_head(height: float) -> void:
	if head_tween != null:
		head_tween.kill()
	head_tween = create_tween()
	head_tween.tween_property(head, "position:y", height, 0.1)

func land(falling: float, rise_override := 0.0) -> void:
	var rise := minf(-falling * bounce_restitution, jump_speed)
	if rise_override > 0.0:
		rise = rise_override
	if rise < 0.6:
		return
	velocity.y = rise
	var strength := clampf(rise / (jump_speed * 1.6), 0.15, 1.0)
	dip(strength)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("warp"):
		scene.warp(global_position, strength * 0.8)

func shove_off(clown: Node3D) -> void:
	if velocity.y > 0.0 or not is_on_floor():
		return
	var away := global_position - clown.global_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = global_basis.z
	away = away.normalized()
	velocity.x = away.x * slide_speed * 2.5
	velocity.z = away.z * slide_speed * 2.5

func clown_floor() -> Node3D:
	for i in get_slide_collision_count():
		var node := get_slide_collision(i).get_collider() as Node
		while node != null:
			if node.is_in_group("clown"):
				return node as Node3D
			node = node.get_parent()
	return null

func stomp_target() -> Node3D:
	for node in get_tree().get_nodes_in_group("clown"):
		var clown := node as Node3D
		if clown == null or clown.is_queued_for_deletion():
			continue
		if not bool(clown.get("alive")) or not clown.has_method("stomp"):
			continue
		var head := clown.get_node_or_null("HeadHurtbox/Shape") as Node3D
		if head == null:
			continue
		var offset := head.global_position - global_position
		if offset.y > stomp_head_slack:
			continue
		if offset.y < -stomp_reach:
			continue
		if Vector2(offset.x, offset.z).length() > stomp_radius:
			continue
		return clown
	return null

func launch(speed: float) -> void:
	velocity.y = maxf(velocity.y, speed)
	boosted = true
	cancel_low()
	dip(1.0)

func collect_shells() -> void:
	collect_coins()
	for node in get_tree().get_nodes_in_group("shell"):
		var offset := (node as Node3D).global_position - global_position
		if Vector2(offset.x, offset.z).length() > pickup_radius:
			continue
		if absf(offset.y) > 1.0:
			continue
		if ammo >= canister_size:
			continue
		if not pickable_shell(node):
			continue
		var gain := 1
		if node.has_method("ammo_reward"):
			gain = int(node.call("ammo_reward"))
		(node as Node3D).collect()
		ammo = mini(ammo + gain, canister_size)
		update_canister()

func collect_coins() -> void:
	for node in get_tree().get_nodes_in_group("coin"):
		var coin := node as Node3D
		if coin == null or coin.is_queued_for_deletion():
			continue
		var offset := coin.global_position - global_position
		if Vector2(offset.x, offset.z).length() > pickup_radius:
			continue
		if absf(offset.y) > coin_reach:
			continue
		if not pickable_shell(coin):
			continue
		var gain := 1
		if coin.has_method("ammo_reward"):
			gain = int(coin.call("ammo_reward"))
		coin.collect()
		ammo = mini(ammo + gain, canister_size)
		update_canister()

func pickable_shell(node: Node) -> bool:
	if node.has_method("is_pickable"):
		return node.is_pickable()
	return true

func paint_gun_model(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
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
					painted.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					painted.albedo_color = GUN_SHELL
					painted.metallic = 0.3
					painted.roughness = 0.3
					painted.emission_enabled = true
					painted.emission = GUN_SHELL
					painted.emission_energy_multiplier = 0.45
				"BotParts":
					painted.albedo_texture = null
					painted.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					painted.albedo_color = GUN_METAL
					painted.metallic = 0.7
					painted.roughness = 0.25
					painted.emission_enabled = true
					painted.emission = GUN_METAL
					painted.emission_energy_multiplier = 0.15
				_:
					continue
			mesh_instance.set_surface_override_material(surface, painted)

func build_canister() -> void:
	build_canister_for(gun_index)
	canister_holder = canister_holders.get(gun_index) as Node3D
	shells.clear()
	var cached: Array = shells_by_gun.get(gun_index, [])
	for round in cached:
		shells.append(round as Node3D)

func build_canister_for(index: int) -> void:
	if index < 0 or index >= gun_models.size():
		return
	if canister_holders.has(index):
		return
	var model := gun_models[index]
	var bar := model.find_child("CanisterBar", true, false) as MeshInstance3D
	if bar == null:
		bar = model.find_child("defaultMaterial8", true, false) as MeshInstance3D
	if bar == null:
		return
	var count := gun_ammo_max(index)
	if count <= 0:
		return
	var to_gun := model.global_transform.affine_inverse()
	var box: AABB = (to_gun * bar.global_transform) * bar.get_aabb()
	var extents := [box.size.x, box.size.y, box.size.z]
	var row_axis := 0
	if extents[1] > extents[row_axis]:
		row_axis = 1
	if extents[2] > extents[row_axis]:
		row_axis = 2
	var bar_length := float(extents[row_axis])
	if bar_length <= 0.0001:
		return
	var across := INF
	for i in 3:
		if i != row_axis:
			across = minf(across, float(extents[i]))
	var style: Dictionary = AMMO_STYLES.get(String(GUN_DEFS[index]["id"]), AMMO_STYLES["pistol"])
	var step := bar_length * 0.88 / maxf(float(count - 1), 1.0)
	var radius := clampf(across * 0.2, 0.0012, bar_length * 0.055) * float(style["radius"])
	radius = minf(radius, step * 0.4)
	var round_length := clampf(step * float(style["length"]), radius * 1.3, step * 0.9)
	var holder := Node3D.new()
	holder.name = "Canister"
	model.add_child(holder)
	var materials := {
		"body": ammo_material(style["body"], float(style["metallic"]), float(style["roughness"]), style["glow_color"], float(style["glow"])),
		"metal": ammo_material(style["metal"], float(style["metallic"]), float(style["roughness"])),
		"accent": ammo_material(style["accent"], float(style["metallic"]), float(style["roughness"])),
	}
	var to_camera := to_gun * camera.global_position - box.get_center()
	var side_axis := 0
	if row_axis == 0:
		side_axis = 2
	var side_sign := signf(to_camera[side_axis])
	if absf(to_camera[side_axis]) < 0.0001:
		side_sign = 1.0
	var side_reach := box.size[side_axis] * 0.5 + radius * 1.2
	var rounds: Array[Node3D] = []
	for i in count:
		var round := build_ammo_round(String(style["kind"]), radius, round_length, materials)
		var place := box.get_center()
		place[row_axis] = box.position[row_axis] + bar_length * 0.06 + step * i
		place[side_axis] = box.get_center()[side_axis] + side_reach * side_sign
		round.position = place
		if row_axis == 1:
			round.rotation = Vector3(0.0, 0.0, PI * 0.5)
		holder.add_child(round)
		rounds.append(round)
	canister_holders[index] = holder
	shells_by_gun[index] = rounds

func ammo_material(color: Color, metallic: float, roughness: float, glow := Color(0.0, 0.0, 0.0), energy := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = glow
		material.emission_energy_multiplier = energy
	return material

func add_ammo_part(parent: Node3D, radius: float, height: float, y: float, material: Material, top_radius := -1.0, segments := 10) -> void:
	var mesh := CylinderMesh.new()
	mesh.height = height
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.radial_segments = segments
	mesh.rings = 1
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = Vector3(0.0, y, 0.0)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)

func build_ammo_round(kind: String, radius: float, length: float, materials: Dictionary) -> Node3D:
	var round := Node3D.new()
	round.name = "Round"
	match kind:
		"cartridge":
			build_cartridge_round(round, radius, length, materials)
		"cell":
			build_cell_round(round, radius, length, materials)
		_:
			build_shell_round(round, radius, length, materials)
	return round

func build_shell_round(round: Node3D, radius: float, length: float, materials: Dictionary) -> void:
	var base_h := length * 0.16
	var body_h := length * 0.68
	var cap_h := length * 0.08
	var y := -length * 0.5
	add_ammo_part(round, radius * 1.08, base_h, y + base_h * 0.5, materials["metal"], radius * 1.08, 10)
	add_ammo_part(round, radius, body_h, y + base_h + body_h * 0.5, materials["body"], radius * 0.84, 10)
	add_ammo_part(round, radius * 1.04, length * 0.04, y + base_h + length * 0.02, materials["accent"], radius * 1.04, 10)
	add_ammo_part(round, radius * 0.84, cap_h, y + base_h + body_h + cap_h * 0.5, materials["metal"], radius * 0.84, 10)

func build_cartridge_round(round: Node3D, radius: float, length: float, materials: Dictionary) -> void:
	var rim_h := length * 0.1
	var case_h := length * 0.56
	var tip_h := length * 0.22
	var y := -length * 0.5
	add_ammo_part(round, radius * 1.18, rim_h, y + rim_h * 0.5, materials["metal"], radius * 1.18, 10)
	add_ammo_part(round, radius, case_h, y + rim_h + case_h * 0.5, materials["body"], radius, 10)
	add_ammo_part(round, radius * 1.02, length * 0.03, y + rim_h + case_h * 0.9, materials["accent"], radius * 1.02, 10)
	add_ammo_part(round, radius, tip_h, y + rim_h + case_h + tip_h * 0.5, materials["accent"], radius * 0.16, 10)

func build_cell_round(round: Node3D, radius: float, length: float, materials: Dictionary) -> void:
	var cap_h := length * 0.14
	var core_h := length - cap_h * 2.0
	var y := -length * 0.5
	add_ammo_part(round, radius * 1.08, cap_h, y + cap_h * 0.5, materials["metal"], radius * 1.08, 8)
	add_ammo_part(round, radius * 0.8, core_h, 0.0, materials["body"], radius * 0.8, 6)
	add_ammo_part(round, radius * 0.94, length * 0.08, 0.0, materials["accent"], radius * 0.94, 6)
	add_ammo_part(round, radius * 1.08, cap_h, y + length - cap_h * 0.5, materials["metal"], radius * 1.08, 8)

func build_shot_players() -> void:
	for i in 4:
		var source := AudioStreamPlayer.new()
		source.name = "Shot%d" % i
		source.stream = SHOT_SOUND
		source.volume_db = -3.0
		add_child(source)
		shot_players.append(source)
	dry_player = AudioStreamPlayer.new()
	dry_player.name = "DryFire"
	dry_player.stream = SHOT_SOUND
	dry_player.volume_db = -16.0
	dry_player.pitch_scale = 1.7
	add_child(dry_player)
	tired_player = AudioStreamPlayer.new()
	tired_player.name = "TiredPunch"
	tired_player.stream = SHOT_SOUND
	tired_player.volume_db = -18.0
	tired_player.pitch_scale = 0.55
	add_child(tired_player)

func play_shot() -> void:
	if shot_players.is_empty():
		return
	shot_players[shot_index].play()
	shot_index = (shot_index + 1) % shot_players.size()

func update_canister() -> void:
	for i in shells.size():
		shells[i].visible = i < ammo
	ammo_by_gun[String(GUN_DEFS[gun_index]["id"])] = ammo
	ammo_changed.emit(ammo, canister_size)

func refund_round(amount: int) -> void:
	if ammo >= canister_size:
		return
	ammo = mini(ammo + amount, canister_size)
	update_canister()

func heal(amount: float) -> void:
	health = minf(health + amount, health_max)

func clear_bullets(include_resting := false) -> void:
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("clear_shooter_bullets"):
		scene.clear_shooter_bullets(self, include_resting)

func take_hit(amount: float, _headshot := false) -> void:
	health = maxf(health - amount, 0.0)
	if health > 0.0:
		return
	clear_bullets(true)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("on_player_died") and not scene.on_player_died():
		return
	for i in owned_guns():
		ammo_by_gun[String(GUN_DEFS[i]["id"])] = gun_ammo_max(i)
	ammo = canister_size
	update_canister()
	health = health_max
	hunger = hunger_max
	cancel_hyper_charge()
	if scene != null and scene.has_method("pick_spawn"):
		global_position = scene.pick_spawn(self).origin
		velocity = Vector3.ZERO
		slide_timer = 0.0
		sidestep_timer = 0.0

func gun_owned(index: int) -> bool:
	if index < 0 or index >= GUN_DEFS.size():
		return false
	match String(GUN_DEFS[index]["id"]):
		"revolver":
			return Shop.owns("revolver")
		"triple_shot":
			return Shop.owns("triple_shot")
	return true

func owned_guns() -> Array[int]:
	var owned: Array[int] = []
	for i in GUN_DEFS.size():
		if gun_owned(i):
			owned.append(i)
	return owned

func available_weapons() -> Array[int]:
	var slots: Array[int] = []
	slots.append_array(owned_guns())
	slots.append(GLOVE_WEAPON)
	return slots

func slot_for_weapon(weapon_id: int) -> int:
	return available_weapons().find(weapon_id) + 1

func equip_slot(slot: int) -> void:
	var slots := available_weapons()
	if slot < 0 or slot >= slots.size():
		return
	var target := slots[slot]
	if target == GLOVE_WEAPON:
		equip(Weapon.GLOVE)
	else:
		equip_gun(target)

func glove_slot() -> int:
	return slot_for_weapon(GLOVE_WEAPON)

func gun_ammo_max(index: int) -> int:
	return maxi(1, roundi(base_ammo * float(GUN_DEFS[index]["ammo"])))

func build_gun_models() -> void:
	base_damage = float(damage) / float(GUN_DEFS[0]["damage"])
	base_fire_rate = float(fire_rate) / float(GUN_DEFS[0]["rate"])
	base_ammo = float(canister_size) / float(GUN_DEFS[0]["ammo"])
	gun_rest = gun.position
	gun_aim = Vector3(gun_rest.x * 0.38, gun_rest.y + 0.035, gun_rest.z)
	canister_holders.clear()
	shells_by_gun.clear()
	gun_models.clear()
	gun_models.append(gun)
	for model_scene in EXTRA_GUN_MODELS:
		var model := model_scene.instantiate() as Node3D
		if model == null:
			continue
		camera.add_child(model)
		model.position = GUN_POSITION
		model.visible = false
		gun_models.append(model)
	for model in gun_models:
		paint_gun_model(model)
	for i in gun_models.size():
		if gun_owned(i):
			build_canister_for(i)

func equip_gun(index: int, save_current := true) -> void:
	if not gun_owned(index) or index >= gun_models.size():
		return
	if gun_ready and weapon == Weapon.GUN and gun_index == index:
		return
	if weapon == Weapon.GUN and save_current:
		ammo_by_gun[String(GUN_DEFS[gun_index]["id"])] = ammo
	var def: Dictionary = GUN_DEFS[index]
	gun_index = index
	weapon = Weapon.GUN
	gun = gun_models[index]
	gun_name = String(def["name"])
	for i in gun_models.size():
		gun_models[i].visible = i == index
	canister_size = gun_ammo_max(index)
	ammo_cost = maxi(1, int(def.get("ammo_cost", 1)))
	damage = base_damage * float(def["damage"])
	fire_rate = base_fire_rate * float(def["rate"])
	bullet_speed = float(def["speed"])
	bullet_gravity = float(def["gravity"])
	ammo = int(ammo_by_gun.get(String(def["id"]), canister_size))
	for source in shot_players:
		source.pitch_scale = float(def["pitch"])
	build_canister()
	update_canister()
	cancel_hyper_charge()
	glove.set_equipped(false)
	gun.position = gun_rest + Vector3(0.0, -0.1, 0.03)
	gun_ready = true
	weapon_changed.emit(weapon)
	gun_changed.emit(gun_name, slot_for_weapon(index))

func equip(slot: int) -> void:
	if slot == Weapon.GUN:
		equip_gun(gun_index)
		return
	if slot != Weapon.GLOVE or weapon == Weapon.GLOVE:
		return
	if weapon == Weapon.GUN:
		ammo_by_gun[String(GUN_DEFS[gun_index]["id"])] = ammo
	weapon = Weapon.GLOVE
	cancel_hyper_charge()
	for model in gun_models:
		model.visible = false
	glove.set_equipped(true)
	weapon_changed.emit(weapon)

func cycle_weapon(direction := 1) -> void:
	var owned := owned_guns()
	if owned.is_empty():
		return
	if weapon != Weapon.GUN:
		equip_gun(owned[0])
		return
	var slot := owned.find(gun_index)
	if slot < 0:
		equip_gun(owned[0])
		return
	if owned.size() == 1:
		return
	equip_gun(owned[(slot + direction + owned.size()) % owned.size()])

func throw_glove() -> void:
	if hunger < hunger_punch_cost:
		tired_punch()
		return
	if not glove.punch():
		return
	hunger = maxf(hunger - hunger_punch_cost, 0.0)

func update_hyper_charge(delta: float) -> void:
	if not Shop.owns("hyper_punch"):
		cancel_hyper_charge()
		return
	if Input.is_action_just_pressed("aim"):
		start_hyper_charge()
	if charging:
		charge = minf(charge + delta / maxf(hyper_charge_time, 0.01), 1.0)
		glove.set_charge(charge)
	if charging and Input.is_action_just_released("aim"):
		release_hyper_charge()

func start_hyper_charge() -> void:
	if charging or glove.punching or glove.cooldown > 0.0:
		return
	if hunger < hyper_hunger_cost:
		glove.flinch()
		return
	charging = true
	charge = 0.0

func release_hyper_charge() -> void:
	var amount := charge
	cancel_hyper_charge()
	if amount < hyper_min_charge or hunger < hyper_hunger_cost:
		throw_glove()
		return
	if not glove.punch(amount):
		return
	hunger = maxf(hunger - hyper_hunger_cost, 0.0)

func cancel_hyper_charge() -> void:
	if not charging and charge <= 0.0:
		return
	charging = false
	charge = 0.0
	glove.set_charge(0.0)

func tired_punch() -> void:
	if tired_player != null:
		tired_player.play()
	glove.flinch()
	dip(0.35)

func _on_glove_hit(point: Vector3, _normal: Vector3) -> void:
	dip(0.45)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("warp"):
		scene.warp(point, 0.45)

func dip(strength: float) -> void:
	if dip_tween != null:
		dip_tween.kill()
	dip_tween = create_tween()
	dip_tween.tween_property(camera, "position", camera_rest - Vector3(0.0, 0.1 * strength, 0.0), 0.06)
	dip_tween.tween_property(camera, "position", camera_rest, 0.24)

func _process(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	door_cd = maxf(door_cd - delta, 0.0)
	if recoil_offset > 0.0:
		recoil_offset = maxf(recoil_offset - recoil_recover * delta, 0.0)
		head.rotation.x = pitch + recoil_offset
	aiming = Input.is_action_pressed("aim") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not low and weapon == Weapon.GUN
	var target_fov := scope_fov if aiming else fov_default
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * scope_speed, 0.0, 1.0))
	var gun_target := gun_aim if aiming else gun_rest
	gun.position = gun.position.lerp(gun_target, clampf(delta * scope_speed, 0.0, 1.0))
	if weapon == Weapon.GLOVE and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		update_hyper_charge(delta)
	else:
		cancel_hyper_charge()
	if Input.is_action_just_pressed("shoot") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if weapon == Weapon.GLOVE:
			if not charging:
				throw_glove()
		else:
			shoot()
	if Input.is_action_just_pressed("punch") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and weapon == Weapon.GLOVE:
		if not charging:
			throw_glove()
	if Input.is_action_just_pressed("door") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		try_door()

func try_door() -> void:
	if door_cd > 0.0 or not Shop.owns("imaginary_door"):
		return
	var from := camera.global_position
	var to := from - camera.global_basis.z * door_reach
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var wall := hit.get("collider") as CollisionObject3D
	if wall == null or not (wall is StaticBody3D):
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var point: Vector3 = hit.get("position", from)
	var normal: Vector3 = hit.get("normal", Vector3.FORWARD)
	if absf(normal.dot(Vector3.UP)) > 0.7:
		return
	if door != null and is_instance_valid(door):
		door.queue_free()
	door = ImaginaryDoor.new()
	door.name = "ImaginaryDoor"
	scene.add_child(door)
	door.global_position = point
	door.configure(wall, normal)
	door_cd = door_cooldown
	dip(0.35)
	if scene.has_method("warp"):
		scene.warp(point, 0.25)

func dry_fire() -> void:
	cooldown = fire_rate * 2.5
	if dry_player != null:
		dry_player.play()
	if dry_tween != null:
		dry_tween.kill()
	dry_tween = create_tween()
	dry_tween.tween_property(gun, "rotation:z", 0.12, 0.04)
	dry_tween.tween_property(gun, "rotation:z", 0.0, 0.12)

func compensated_aim_point(point: Vector3, collider: Object, from: Vector3) -> Vector3:
	var travel := from.distance_to(point) / maxf(bullet_speed, 1.0)
	var aim := point + Vector3.UP * (0.5 * bullet_gravity * travel * travel)
	var node := collider as Node
	while node != null:
		if node is CharacterBody3D:
			var body := node as CharacterBody3D
			if body.velocity.length_squared() > 0.0001:
				aim += body.velocity * travel
			break
		node = node.get_parent()
	return aim

func shoot() -> void:
	if cooldown > 0.0 or weapon != Weapon.GUN:
		return
	var def: Dictionary = GUN_DEFS[gun_index]
	var cost := maxi(1, int(def.get("ammo_cost", 1)))
	if ammo < cost:
		dry_fire()
		return
	cooldown = fire_rate
	ammo -= cost
	update_canister()
	play_shot()

	var forward := -camera.global_basis.z
	var muzzle_position := muzzle.global_position
	var aim_point := camera.global_position + forward * 250.0

	var aim_query := PhysicsRayQueryParameters3D.create(camera.global_position, aim_point, 1 | 2)
	aim_query.collide_with_areas = true
	aim_query.exclude = [get_rid()]
	var aim_result := get_world_3d().direct_space_state.intersect_ray(aim_query)
	if not aim_result.is_empty():
		aim_point = compensated_aim_point(aim_result.position, aim_result.collider, muzzle_position)

	var aim_direction := (aim_point - muzzle_position).normalized()
	if aim_direction.length_squared() < 0.000001:
		aim_direction = forward
	var pellets := maxi(1, int(def["pellets"]))
	var spread := deg_to_rad(float(def["spread"]))
	for i in pellets:
		var direction := aim_direction
		if pellets > 1:
			direction = direction.rotated(Vector3.UP, (float(i) - float(pellets - 1) * 0.5) * spread)
		if spread > 0.0:
			direction = direction.rotated(Vector3.UP, randf_range(-spread, spread) * 0.35)
			var side := direction.cross(Vector3.UP)
			if side.length_squared() > 0.0001:
				direction = direction.rotated(side.normalized(), randf_range(-spread, spread) * 0.35)
		var bullet := BULLET_SCENE.instantiate()
		bullet.max_bounces = int(def["bounces"]) + Shop.extra_bounces()
		bullet.bank_power = float(def["bank_power"])
		bullet.knockback = float(def["knockback"])
		bullet.tracer_color = def["tracer"]
		bullet.direction = direction.normalized()
		bullet.damage = damage
		bullet.speed = bullet_speed
		bullet.gravity = bullet_gravity
		bullet.shooter_rid = get_rid()
		bullet.shooter = self
		get_parent().add_child(bullet)
		bullet.global_position = muzzle_position

	recoil_offset = clampf(recoil_offset + randf_range(recoil_kick * 0.7, recoil_kick * 1.3) * float(def["recoil"]), 0.0, recoil_limit)
	head.rotation.x = pitch + recoil_offset
