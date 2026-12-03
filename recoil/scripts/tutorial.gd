extends Node3D

const NEXT_SCENE := "res://scenes/level_select.tscn"
const HITBOX_LAYER := 1
const FADE_TIME := 0.45
const MOVE_DISTANCE := 4.0
const LOOK_DISTANCE := 600.0
const AIM_HOLD := 0.35
const STEP_DELAY := 0.8
const AMMO_SCENE := preload("res://scenes/tutorial_ammo.tscn")
const TARGET_STEP := 3
const AIM_STEP := 4
const GLOVE_STEP := 5
const GLOVE_HIT_STEP := 6
const SLIDE_STEP := 7
const SIDESTEP_STEP := 8
const SLIDE_JUMP_STEP := 9
const PAD_STEP := 10
const PICKUP_STEP := 11
const GLOVE_SLOT := 1
const TARGET_ARM_DELAY := 0.35
const PAD_MASK := 12

@export_group("Playfield")
@export var playfield_inset := 0.15
@export var playfield_wall_height := 6.0
@export var playfield_wall_thickness := 0.2

@onready var arena: Node3D = $Arena
@onready var player: CharacterBody3D = $Player
@onready var target: TutorialTarget = $Target
@onready var ammo_spot: Marker3D = $AmmoSpot
@onready var pad: Area3D = $Props/JumpPad
@onready var objective: Panel = $HUD/Objective
@onready var step_label: Label = $HUD/Objective/Margin/VBox/StepLabel
@onready var title_label: Label = $HUD/Objective/Margin/VBox/TitleLabel
@onready var instruction_label: Label = $HUD/Objective/Margin/VBox/InstructionLabel
@onready var result_label: Label = $HUD/Result

@onready var skip_hint: Label = $HUD/SkipHint

var play_rect := Rect2()
var steps: Array[Dictionary] = []
var step := -1
var look_travelled := 0.0
var aim_hold := 0.0
var target_arm := 0.0
var move_origin := Vector3.ZERO
var advancing := false
var finished := false

func _ready() -> void:
	build_playfield()
	build_arena_hitboxes()
	var glove_key := 2
	if player.has_method("glove_slot"):
		glove_key = int(player.call("glove_slot"))
	steps = [
		{"title": "LOOK AROUND", "instruction": "Move the mouse to look around the tent."},
		{"title": "MOVE", "instruction": "WASD to walk. Cover %.0f units." % MOVE_DISTANCE},
		{"title": "JUMP", "instruction": "Press Space to jump."},
		{"title": "SHOOT", "instruction": "Left click to shoot the target."},
		{"title": "AIM", "instruction": "Hold right click to aim down the sights."},
		{"title": "THE GLOVE", "instruction": "Press %d to switch to the glove." % glove_key},
		{"title": "PUNCH A WALL", "instruction": "Go to a wall and hit it with the glove."},
		{"title": "SLIDE", "instruction": "Shift while running to slide."},
		{"title": "SIDESTEP", "instruction": "Press C to sidestep out of the way."},
		{"title": "SLIDE JUMP", "instruction": "Slide, then jump for a long launch."},
		{"title": "JUMP PAD", "instruction": "Walk onto the springy pad to launch yourself."},
		{"title": "PICK UP A BULLET", "instruction": "You're out of ammo. Walk over the bullet in front of the target."}
	]
	target.hit.connect(on_target_hit)
	var glove := player.get_node_or_null("Head/Camera3D/Glove")
	if glove != null and glove.has_signal("hit"):
		glove.connect("hit", on_glove_hit)
	clear_ammo()
	hide_spring()
	result_label.visible = false
	begin_step(0)

func _process(delta: float) -> void:
	target_arm = maxf(target_arm - delta, 0.0)
	if finished or advancing or step != AIM_STEP:
		return
	if bool(player.get("aiming")):
		aim_hold += delta
		if aim_hold >= AIM_HOLD:
			advance()
	else:
		aim_hold = 0.0

func _physics_process(_delta: float) -> void:
	if finished or advancing or step < 0:
		return
	match step:
		1:
			if player.global_position.distance_to(move_origin) >= MOVE_DISTANCE:
				advance()
		2:
			if not player.is_on_floor() and player.velocity.y > 0.1:
				advance()
		GLOVE_STEP:
			if int(player.get("weapon")) == GLOVE_SLOT:
				advance()
		SLIDE_STEP:
			if float(player.get("slide_timer")) > 0.0:
				advance()
		SIDESTEP_STEP:
			if float(player.get("sidestep_timer")) > 0.0:
				advance()
		SLIDE_JUMP_STEP:
			if bool(player.get("slide_jump")):
				advance()
		PAD_STEP:
			if bool(player.get("boosted")):
				advance()
		PICKUP_STEP:
			if int(player.get("ammo")) > 0:
				advance()
		TARGET_STEP:
			if int(player.get("ammo")) <= 0:
				refill_ammo()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		skip()
		return
	if finished or advancing or step != 0:
		return
	if event is InputEventMouseMotion:
		look_travelled += (event as InputEventMouseMotion).relative.length()
		if look_travelled >= LOOK_DISTANCE:
			advance()

func on_target_hit() -> void:
	if step == TARGET_STEP and target_arm <= 0.0:
		advance()

func on_glove_hit(_point: Vector3, _normal: Vector3) -> void:
	if finished or advancing or step != GLOVE_HIT_STEP:
		return
	advance()

func clear_ammo() -> void:
	set_ammo(0)

func refill_ammo() -> void:
	set_ammo(int(player.get("canister_size")))

func set_ammo(value: int) -> void:
	if not player.has_method("update_canister"):
		push_warning("Tutorial: player.gd is not running on %s" % player.get_path())
		return
	player.set("ammo", value)
	player.call("update_canister")

func drop_all_ammo() -> void:
	clear_ammo()
	spawn_pickup()

func spawn_pickup() -> void:
	var pickup := AMMO_SCENE.instantiate()
	add_child(pickup)
	pickup.global_position = ammo_spot.global_position

func show_spring() -> void:
	pad.visible = true
	pad.collision_mask = PAD_MASK
	pad.monitoring = true

func hide_spring() -> void:
	pad.monitoring = false
	pad.collision_mask = 0
	pad.visible = false

func on_player_died() -> bool:
	return true

func advance() -> void:
	if advancing or finished:
		return
	advancing = true
	var dim := create_tween()
	dim.tween_property(objective, "modulate:a", 0.35, 0.15)
	await get_tree().create_timer(STEP_DELAY).timeout
	if finished or not is_inside_tree():
		return
	advancing = false
	begin_step(step + 1)

func begin_step(index: int) -> void:
	step = index
	look_travelled = 0.0
	aim_hold = 0.0
	target_arm = 0.0
	if index >= steps.size():
		finish()
		return
	if index == TARGET_STEP:
		refill_ammo()
		target.reset()
		target_arm = TARGET_ARM_DELAY
	elif index == TARGET_STEP + 1:
		clear_ammo()
	if index == PAD_STEP:
		show_spring()
	elif index == PAD_STEP + 1:
		hide_spring()
	if index == PICKUP_STEP:
		drop_all_ammo()
	move_origin = player.global_position
	step_label.text = "STEP %d / %d" % [index + 1, steps.size()]
	title_label.text = steps[index]["title"]
	instruction_label.text = steps[index]["instruction"]
	objective.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(objective, "modulate:a", 1.0, 0.25)

func go_to_stage() -> void:
	var next_index := Levels.index + 1
	if not Levels.has_level(next_index):
		Transition.change_scene(NEXT_SCENE, FADE_TIME)
		return
	Levels.select(next_index)
	Transition.change_scene(Levels.scene_path(next_index), FADE_TIME)

func skip() -> void:
	if finished:
		return
	finished = true
	advancing = false
	objective.visible = false
	skip_hint.visible = false
	go_to_stage()

func finish() -> void:
	if finished:
		return
	finished = true
	advancing = false
	objective.visible = false
	skip_hint.visible = false
	result_label.text = "TUTORIAL COMPLETE"
	result_label.modulate.a = 0.0
	result_label.visible = true
	var show := create_tween()
	show.tween_property(result_label, "modulate:a", 1.0, 0.3)
	await get_tree().create_timer(1.6).timeout
	go_to_stage()

func build_arena_hitboxes() -> void:
	var container := Node3D.new()
	container.name = "Hitboxes"
	arena.add_child(container)
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null or mesh_instance.name.begins_with("NH_"):
			continue
		var concave := mesh_instance.mesh.create_trimesh_shape()
		if concave == null:
			continue
		concave.backface_collision = true
		var faces := concave.get_faces()
		var placement := mesh_instance.global_transform
		for i in faces.size():
			faces[i] = placement * faces[i]
		concave.set_faces(faces)
		var shape := CollisionShape3D.new()
		shape.shape = concave
		var body := StaticBody3D.new()
		body.name = "Hitbox_%s" % mesh_instance.name
		body.collision_layer = HITBOX_LAYER
		body.collision_mask = 0
		body.add_child(shape)
		container.add_child(body)

func build_playfield() -> void:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var found := false
	for node in arena.find_children("Trim*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
		lo = lo.min(box.position)
		hi = hi.max(box.end)
		found = true
	if not found:
		return
	var rect := Rect2(Vector2(lo.x, lo.z), Vector2(hi.x - lo.x, hi.z - lo.z)).grow(-playfield_inset)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	play_rect = rect
	build_playfield_walls(rect, lo.y)

func build_playfield_walls(rect: Rect2, base_y: float) -> void:
	var container := Node3D.new()
	container.name = "PlayfieldWalls"
	arena.add_child(container)
	var height := playfield_wall_height
	var thickness := playfield_wall_thickness
	var centre := rect.get_center()
	var y := base_y + height * 0.5
	add_playfield_wall(container, Vector3(centre.x, y, rect.position.y), Vector3(rect.size.x + thickness * 2.0, height, thickness))
	add_playfield_wall(container, Vector3(centre.x, y, rect.end.y), Vector3(rect.size.x + thickness * 2.0, height, thickness))
	add_playfield_wall(container, Vector3(rect.position.x, y, centre.y), Vector3(thickness, height, rect.size.y + thickness * 2.0))
	add_playfield_wall(container, Vector3(rect.end.x, y, centre.y), Vector3(thickness, height, rect.size.y + thickness * 2.0))

func add_playfield_wall(parent: Node3D, point: Vector3, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	var body := StaticBody3D.new()
	body.collision_layer = HITBOX_LAYER
	body.collision_mask = 0
	body.add_child(shape)
	parent.add_child(body)
	body.global_position = point
