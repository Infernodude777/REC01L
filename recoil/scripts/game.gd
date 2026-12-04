extends Node3D

const HITBOX_LAYER := 1
const GAME_SCENE := "res://scenes/main.tscn"
const LEVEL_SELECT_SCENE := "res://scenes/level_select.tscn"
const END_CARD := preload("res://scenes/end_card.tscn")

@export_group("Warp")
@export var warp_radius := 3.4
@export var warp_budget := 16
@export var warp_time := 1.3
@export var warp_amount := 0.045

@export_group("Laugh")
@export var laugh_cooldown_min := 10.0
@export var laugh_cooldown_max := 12.0
@export var laugh_volume_db := -5.0
@export var laugh_max_distance := 30.0
@export var laugh_unit_size := 4.0

@export_group("Navigation")
# Baked for the biggest boss body (a promoted clown is ~0.26 m wide and
# ~1.2 m tall, the balloon boss is ~0.3 m wide), not for a basic clown.
# A tiny navmesh lets boss paths shave arch columns their capsules cannot fit
# through, which is what used to wedge them under scenery.
@export var agent_radius := 0.4
@export var agent_height := 0.9
@export var agent_max_climb := 0.3
@export var agent_max_slope := 45.0
@export var cell_size := 0.2
@export var cell_height := 0.1
@export var region_min_size := 2.0
@export var edge_max_error := 0.8
@export var detail_sample_distance := 4.0

@export_group("Spawns")
@export var spawn_clearance := 1.0
@export var spawn_snap_distance := 3.0
@export var spawn_body_radius := 0.16
@export var spawn_body_height := 0.62
@export var spawn_open_sides := 5
@export var spawn_room_reach := 2.5
@export var unstick_interval := 2.0
@export var unstick_radius := 0.35
@export var unstick_strikes := 3
@export var unstick_buried := 0.6

@export_group("Playfield")
@export var playfield_inset := 0.15
@export var playfield_wall_height := 6.0
@export var playfield_wall_thickness := 0.2
@export var playfield_body_margin := 0.2
@export var playfield_bullet_leash := 1.0

const CLOIN_SCENE := preload("res://scenes/cloin.tscn")
const PORTAL_SCENE := preload("res://scenes/portal.tscn")

@export_group("Cloins")
@export var cloin_count := 4
@export var cloin_hover := 0.55
@export var cloin_live_cap := 8
@export var cloin_pad_clearance := 1.1
@export var drop_cloins_on_kill := true

@export_group("Portal")
@export var portal_position := Vector3(0.0, 0.0, -1.5)

var coins: Node3D

@export_group("Match")
@export var max_lives := 3
@export var kills_to_win := 10

@export_group("Kills")
@export var heal_on_kill := 5.0

@export_group("Boss")
@export var boss_coins := 20
@export var escort_coins := 8
const LAUGH_STREAMS := [
	preload("res://sounds/laugh/cartoon-chipmunk-laugh-bosnow-short-1-00-01.mp3"),
	preload("res://sounds/laugh/cartoon-villain-laugh-squeaky-cackle-bosnow-cartoon-bad-guy-laugh-villain-evil-laugh-1-0m01s.mp3"),
	preload("res://sounds/laugh/silly-squeaky-cartoon-giggles-ni-sound-1-00-01.mp3"),
]
const CLOWN_SCENE := preload("res://scenes/clown.tscn")
const CLOWN_GUN_SCENE := preload("res://scenes/gun_clown.tscn")
const MIME_SCENE := preload("res://scenes/mime.tscn")
# One boss per boss level, one level per boss character. Values are multipliers
# on the enemy's exported stats, ordered as a difficulty ramp: the mime is the
# softest, the balloon is the finale. Bigger cooldown/windup numbers mean a
# slower (easier) boss. Health is set for 25% less than the old ramp, while the
# cooldowns run around two thirds of their old values so bosses swing more often.
const BOSS_DEFS := {
	"mime": {"size": 1.7, "health": 9.375, "speed": 1.3, "damage": 1.8, "reach": 1.4, "windup": 1.03, "cooldown": 1.0},
	"strongman": {"size": 1.8, "health": 10.5, "speed": 1.35, "damage": 1.9, "reach": 1.4, "windup": 0.94, "cooldown": 0.95},
	"ringmaster": {"size": 1.8, "health": 10.5, "speed": 1.4, "damage": 2.0, "reach": 1.35, "windup": 0.86, "cooldown": 0.88},
	"puncher": {"size": 1.9, "health": 39.0, "speed": 1.45, "damage": 2.2, "reach": 1.6, "windup": 0.76, "cooldown": 0.78},
	"shooter": {"size": 1.9, "health": 45.0, "speed": 1.45, "damage": 1.8, "reach": 1.25, "windup": 0.72, "cooldown": 0.68},
	"balloon": {"size": 2.0, "health": 82.5, "speed": 1.5, "damage": 2.4, "reach": 1.5, "windup": 0.68, "cooldown": 0.6},
}
const BOSS_SCENES := {
	"mime": MIME_SCENE,
	"strongman": preload("res://scenes/strongman.tscn"),
	"ringmaster": preload("res://scenes/ringmaster.tscn"),
	"puncher": CLOWN_SCENE,
	"shooter": CLOWN_GUN_SCENE,
	"balloon": preload("res://scenes/balloon.tscn"),
}
const VETERAN_SCENES := {
	"mime": MIME_SCENE,
	"strongman": preload("res://scenes/strongman.tscn"),
	"ringmaster": preload("res://scenes/ringmaster.tscn"),
	"balloon": preload("res://scenes/balloon.tscn"),
}

const ZEN_SCENES := {
	"punchers": CLOWN_SCENE,
	"shooters": CLOWN_GUN_SCENE,
	"mimes": MIME_SCENE,
	"slapsticks": preload("res://scenes/slapstick.tscn"),
	"strongmen": preload("res://scenes/strongman.tscn"),
	"ringmasters": preload("res://scenes/ringmaster.tscn"),
	"balloons": preload("res://scenes/balloon.tscn"),
}

@onready var arena: Node3D = $Arena
@onready var clowns: Node3D = $Clowns
@onready var spawn_points: Node3D = get_node_or_null("SpawnPoints")

var score := 0
var lives := 0
var zen := false
var game_over := false
var life_icons: Array[TextureRect] = []
var extra_lives_granted := 0
var kill_label: Label
var unstick_timer := 3.0

var laugh_ready := 0.0
var laugh_player: AudioStreamPlayer3D

var spawn_probe: Shape3D

var play_rect := Rect2()

var wave_punchers := 0
var wave_shooters := 0
var wave_mimes := 0
var wave_escorts: Array[String] = []
var wave_veterans: Array[String] = []
var level_config: Dictionary = {}
var spawn_budget := 0
var nav_baked := false
var portal: Node3D

var warp_meshes: Array[MeshInstance3D] = []
var warp_rest: Array[Transform3D] = []
var warp_centres: Array[Vector3] = []
var warps := {}

func _ready() -> void:
	zen = Zen.active
	apply_level()
	swap_arena()
	extra_lives_granted = Shop.extra_lives()
	lives = max_lives + extra_lives_granted
	collect_life_icons()
	update_lives()
	Shop.changed.connect(sync_extra_lives)
	kill_label = get_node_or_null("Kills/Row/Count")
	update_kills()
	if zen:
		apply_zen_hud()
	build_playfield()
	build_arena_hitboxes()
	collect_warp_meshes()
	build_navigation()

func apply_zen_hud() -> void:
	var lives_hud := get_node_or_null("Lives")
	if lives_hud != null:
		lives_hud.visible = false
	var badge := Label.new()
	badge.name = "ZenBadge"
	badge.text = "ZEN"
	badge.position = Vector2(30, 24)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_size_override("font_size", 36)
	badge.add_theme_color_override("font_color", Color(1, 0.78, 0.4, 1))
	badge.add_theme_color_override("font_outline_color", Color(0.22, 0.04, 0.05, 1))
	badge.add_theme_constant_override("outline_size", 8)
	add_child(badge)

func build_arena_hitboxes() -> void:
	var container := Node3D.new()
	container.name = "Hitboxes"
	arena.add_child(container)
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null or mesh_instance.name.begins_with("NH_"):
			continue
		if belongs_to_prop(mesh_instance):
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

func belongs_to_prop(node: Node) -> bool:
	var walk := node
	while walk != null and walk != arena:
		if walk.is_in_group("jump_pad") or walk.name.begins_with("JumpPad"):
			return true
		if walk.get_parent() == arena:
			return walk.name == "JumpPads" or walk.name.begins_with("JumpPad")
		walk = walk.get_parent()
	return false

func apply_level() -> void:
	level_config = Levels.combat_config()
	if zen:
		kills_to_win = 0
		spawn_zen_roster(Zen.counts)
		apply_zen_health()
		return
	var config := level_config
	wave_punchers = int(config["punchers"])
	wave_shooters = int(config["shooters"])
	wave_mimes = int(config.get("mimes", 0))
	wave_escorts = escort_roster(config)
	var roster := boss_roster(config)
	if not roster.is_empty():
		var sides: Dictionary = config.get("sides", {})
		var side_punchers := maxi(int(sides.get("punchers", 0)), 0)
		var side_shooters := maxi(int(sides.get("shooters", 0)), 0)
		kills_to_win = roster.size() + side_punchers + side_shooters
		spawn_budget = 0
		spawn_bosses(roster)
		spawn_roster(side_punchers, side_shooters, 0, roster.size())
		return
	wave_veterans = veteran_roster()
	kills_to_win = int(config["kills"]) + wave_escorts.size() + wave_veterans.size()
	spawn_budget = int(config["kills"])
	spawn_wave()
	spawn_escorts()
	spawn_veterans()

func swap_arena() -> void:
	var path := Levels.arena_path(Levels.index)
	if path.is_empty() or path == "res://scenes/arena.tscn":
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var next := packed.instantiate() as Node3D
	if next == null:
		return
	var previous := arena
	var parent := previous.get_parent()
	previous.name = "PreviousArena"
	parent.add_child(next)
	next.name = "Arena"
	next.transform = previous.transform
	parent.move_child(next, previous.get_index())
	arena = next
	previous.queue_free()

func apply_zen_health() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	player.health_max = Zen.health
	player.health = Zen.health

func spawn_zen_roster(counts: Dictionary) -> void:
	var markers := spawn_markers()
	var slot := 0
	for kind in counts:
		var scene: PackedScene = ZEN_SCENES.get(kind, null)
		if scene == null:
			continue
		for i in int(counts[kind]):
			slot = spawn_enemy(scene, markers, slot)

func spawn_roster(punchers: int, shooters: int, mimes: int, slot := 0) -> void:
	var markers := spawn_markers()
	for i in punchers:
		slot = spawn_enemy(CLOWN_SCENE, markers, slot)
	for i in shooters:
		slot = spawn_enemy(CLOWN_GUN_SCENE, markers, slot)
	for i in mimes:
		slot = spawn_enemy(MIME_SCENE, markers, slot)

func spawn_wave() -> void:
	var roster := wave_punchers + wave_shooters + wave_mimes
	var count := mini(spawn_budget, roster)
	if count <= 0:
		spawn_portal()
		return
	spawn_budget -= count
	var split := wave_split(count)
	spawn_roster(split[0], split[1], split[2])

func wave_split(count: int) -> Array[int]:
	var split: Array[int] = [0, 0, 0]
	var roster := wave_punchers + wave_shooters + wave_mimes
	if roster <= 0 or count <= 0:
		return split
	split[0] = mini(floori(float(wave_punchers) * float(count) / float(roster)), wave_punchers)
	split[1] = mini(floori(float(wave_shooters) * float(count) / float(roster)), wave_shooters)
	split[2] = mini(floori(float(wave_mimes) * float(count) / float(roster)), wave_mimes)
	var left := count - split[0] - split[1] - split[2]
	var caps := [wave_punchers, wave_shooters, wave_mimes]
	while left > 0:
		var filled := false
		for i in 3:
			if left <= 0:
				break
			if split[i] < int(caps[i]):
				split[i] += 1
				left -= 1
				filled = true
		if not filled:
			break
	return split

func spawn_markers() -> Array[Node3D]:
	var markers: Array[Node3D] = []
	if spawn_points == null:
		return markers
	for child in spawn_points.get_children():
		var marker := child as Node3D
		if marker != null:
			markers.append(marker)
	return markers

func spawn_enemy(scene: PackedScene, markers: Array[Node3D], slot: int) -> int:
	var enemy := scene.instantiate() as Node3D
	if enemy == null:
		return slot + 1
	clowns.add_child(enemy)
	if nav_baked:
		enemy.set("nav_ready", true)
	if not zen:
		enemy.set("respawn_enabled", false)
	if enemy.has_signal("died"):
		enemy.connect("died", on_clown_died.bind(enemy))
	if not markers.is_empty():
		enemy.global_position = markers[slot % markers.size()].global_position
	return slot + 1

func boss_roster(config: Dictionary) -> Array[String]:
	var roster: Array[String] = []
	var single := String(config.get("boss", ""))
	if BOSS_SCENES.has(single):
		roster.append(single)
	for key in config.get("bosses", []):
		var name := String(key)
		if BOSS_SCENES.has(name) and not roster.has(name):
			roster.append(name)
	return roster

func escort_roster(config: Dictionary) -> Array[String]:
	var roster: Array[String] = []
	for key in config.get("escorts", []):
		var name := String(key)
		if BOSS_SCENES.has(name):
			roster.append(name)
	return roster

func spawn_bosses(roster: Array[String]) -> void:
	var slot := 0
	for boss in roster:
		slot = spawn_boss(boss, slot)

func spawn_escorts() -> void:
	var slot := wave_punchers + wave_shooters + wave_mimes
	for boss in wave_escorts:
		slot = spawn_boss(boss, slot, escort_coins)

# After a boss has been beaten, its normal (unpromoted) version can be mixed into
# regular levels. Later stages add more of them, capped at three.
func veteran_roster() -> Array[String]:
	var roster: Array[String] = []
	if zen:
		return roster
	var pool: Array[String] = []
	for id in Levels.defeated_bosses_copy():
		if VETERAN_SCENES.has(id) and not pool.has(id):
			pool.append(id)
	if pool.is_empty():
		return roster
	pool.shuffle()
	var slots := 1 + floori(float(Levels.stage_id(Levels.index) - 1) * 0.5)
	for i in mini(pool.size(), mini(slots, 3)):
		roster.append(pool[i])
	return roster

func spawn_veterans() -> void:
	if wave_veterans.is_empty():
		return
	var markers := spawn_markers()
	var slot := wave_punchers + wave_shooters + wave_mimes + wave_escorts.size()
	for id in wave_veterans:
		var scene: PackedScene = VETERAN_SCENES.get(id, null)
		if scene == null:
			continue
		slot = spawn_enemy(scene, markers, slot)

func spawn_boss(boss: String, slot := 0, coins := -1) -> int:
	var scene: PackedScene = BOSS_SCENES.get(boss, null)
	if scene == null:
		return slot
	var enemy := scene.instantiate() as Node3D
	if enemy == null:
		return slot
	clowns.add_child(enemy)
	enemy.set("nav_ready", nav_baked)
	enemy.set("respawn_enabled", false)
	enemy.set_meta("boss_id", boss)
	enemy.set_meta("coin_drop", boss_coins if coins < 0 else coins)
	if enemy.has_signal("died"):
		enemy.connect("died", on_clown_died.bind(enemy))
	var tuning: Dictionary = (BOSS_DEFS.get(boss, {}) as Dictionary).duplicate()
	var boss_scale := float(level_config.get("boss_scale", 1.0))
	if boss_scale != 1.0:
		tuning["health"] = float(tuning.get("health", 1.0)) * boss_scale
		tuning["damage"] = float(tuning.get("damage", 1.0)) * boss_scale
	if enemy.has_method("promote_boss"):
		enemy.call("promote_boss", tuning)
	var markers := spawn_markers()
	if markers.is_empty():
		enemy.global_position = portal_position + Vector3(0.0, 0.0, 2.0) + Vector3(float(slot) * 1.4, 0.0, 0.0)
	else:
		enemy.global_position = markers[slot % markers.size()].global_position
	return slot + 1

func build_navigation() -> void:
	var nav := NavigationMesh.new()
	nav.agent_radius = agent_radius
	nav.agent_height = agent_height
	nav.agent_max_climb = agent_max_climb
	nav.agent_max_slope = agent_max_slope
	nav.cell_size = cell_size
	nav.cell_height = cell_height
	nav.region_min_size = region_min_size
	nav.edge_max_error = edge_max_error
	nav.detail_sample_distance = detail_sample_distance
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_collision_mask = 1
	nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN

	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, cell_size)
	NavigationServer3D.map_set_cell_height(map, cell_height)

	await get_tree().physics_frame
	await get_tree().physics_frame
	var data := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav, data, arena)
	if data.get_indices().is_empty():
		await get_tree().physics_frame
		NavigationServer3D.parse_source_geometry_data(nav, data, arena)
	NavigationServer3D.bake_from_source_geometry_data(nav, data)

	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	arena.add_child(region)
	region.navigation_mesh = nav

	var tower_link := NavigationLink3D.new()
	tower_link.start_position = Vector3(6.0, 0.7, 3.0)
	tower_link.end_position = Vector3(5.3, 2.3, 1.3)
	tower_link.bidirectional = true
	arena.add_child(tower_link)

	await wait_for_navigation(map)
	for clown in get_tree().get_nodes_in_group("clown"):
		clown.nav_ready = true
	nav_baked = true
	place_clowns()
	spawn_cloins()

func wait_for_navigation(map: RID) -> void:
	var probe := Vector3(0.0, 0.56, 2.0)
	for i in 60:
		await get_tree().physics_frame
		if not NavigationServer3D.map_is_active(map):
			continue
		if NavigationServer3D.map_get_closest_point(map, probe).distance_to(Vector3.ZERO) > 0.05:
			return

func collect_warp_meshes() -> void:
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		if belongs_to_prop(mesh_instance):
			continue
		warp_meshes.append(mesh_instance)
		warp_rest.append(mesh_instance.transform)
		warp_centres.append((mesh_instance.global_transform * mesh_instance.get_aabb()).get_center())

func warp(point: Vector3, strength: float) -> void:
	var nearby := []
	for i in warp_meshes.size():
		var distance := warp_centres[i].distance_to(point)
		if distance < warp_radius:
			nearby.append([distance, i])
	if nearby.is_empty():
		return
	nearby.sort()
	var count := mini(nearby.size(), warp_budget)
	for k in count:
		var index := int(nearby[k][1])
		var distance := float(nearby[k][0])
		var falloff := 1.0 - distance / warp_radius
		var push := warp_centres[index] - point
		push.y = 0.0
		if push.length_squared() < 0.0001:
			push = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
		warps[index] = {
			"time": 0.0,
			"dir": push.normalized(),
			"amount": warp_amount * strength * falloff * falloff,
			"freq": randf_range(15.0, 23.0),
			"decay": randf_range(4.5, 6.5),
		}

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

func inside_playfield(point: Vector3, margin := 0.0) -> bool:
	if not play_rect.has_area():
		return true
	var centre := play_rect.get_center()
	if absf(point.x - centre.x) > play_rect.size.x * 0.5 - margin:
		return false
	return absf(point.z - centre.y) <= play_rect.size.y * 0.5 - margin

func keep_inside(body: Node3D) -> void:
	if body == null or not play_rect.has_area():
		return
	var centre := play_rect.get_center()
	var limit_x := maxf(play_rect.size.x * 0.5 - playfield_body_margin, 0.05)
	var limit_z := maxf(play_rect.size.y * 0.5 - playfield_body_margin, 0.05)
	var point := body.global_position
	var moved := false
	var dx := point.x - centre.x
	if absf(dx) > limit_x:
		point.x = centre.x + signf(dx) * limit_x
		moved = true
	var dz := point.z - centre.y
	if absf(dz) > limit_z:
		point.z = centre.y + signf(dz) * limit_z
		moved = true
	if moved:
		body.global_position = point

func coins_container() -> Node3D:
	if coins == null:
		coins = Node3D.new()
		coins.name = "Cloins"
		add_child(coins)
	return coins

func clear_coins() -> void:
	for node in get_tree().get_nodes_in_group("coin"):
		node.queue_free()
	if coins != null and is_instance_valid(coins):
		for child in coins.get_children():
			child.queue_free()

func spawn_cloins() -> void:
	clear_coins()
	var spots := coin_spawn_positions()
	if spots.is_empty():
		return
	spots.shuffle()
	for i in mini(cloin_count, spots.size()):
		var cloin := CLOIN_SCENE.instantiate() as Node3D
		coins_container().add_child(cloin)
		cloin.global_position = spots[i] + Vector3.UP * cloin_hover

func coin_spawn_positions() -> Array[Vector3]:
	var pads := get_tree().get_nodes_in_group("jump_pad")
	var spots: Array[Vector3] = []
	for spot in collect_spawn_positions(true):
		if not near_jump_pad(spot, pads):
			spots.append(spot)
	return spots

func near_jump_pad(point: Vector3, pads: Array) -> bool:
	for node in pads:
		var pad := node as Node3D
		if pad == null:
			continue
		var offset := point - pad.global_position
		if Vector2(offset.x, offset.z).length() < cloin_pad_clearance:
			return true
	return false

func drop_cloin(at: Vector3) -> void:
	var parent := coins_container()
	if parent.get_child_count() >= maxi(cloin_live_cap, 1):
		var oldest = parent.get_child(0)
		oldest.queue_free()
	var cloin := CLOIN_SCENE.instantiate() as Node3D
	parent.add_child(cloin)
	cloin.global_position = at

func drop_coins(at: Vector3, count: int) -> void:
	var parent := coins_container()
	for i in count:
		var angle := TAU * float(i) / float(maxi(count, 1))
		var cloin := CLOIN_SCENE.instantiate() as Node3D
		parent.add_child(cloin)
		cloin.global_position = at + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(0.5, 1.1)

func _physics_process(delta: float) -> void:
	unstick_clowns(delta)
	if not play_rect.has_area():
		return
	for node in get_tree().get_nodes_in_group("clown"):
		keep_inside(node as Node3D)
	keep_inside(get_tree().get_first_node_in_group("player") as Node3D)
	for node in get_tree().get_nodes_in_group("bullet"):
		var bullet := node as Node3D
		if bullet != null and not inside_playfield(bullet.global_position, -playfield_bullet_leash):
			bullet.queue_free()

func _process(delta: float) -> void:
	if warps.is_empty():
		return
	var done := []
	for index in warps:
		var state: Dictionary = warps[index]
		state.time += delta
		var wave: float = sin(state.time * state.freq) * exp(-state.time * state.decay)
		var mesh := warp_meshes[index]
		var rest := warp_rest[index]
		var amount: float = state.amount
		var squeeze: float = 1.0 + amount * 2.0 * wave
		var offset: Vector3 = state.dir * amount * wave
		var basis := rest.basis * Basis.from_scale(Vector3(squeeze, 1.0 / clampf(squeeze, 0.3, 3.0), squeeze))
		mesh.transform = Transform3D(basis, rest.origin + offset)
		if state.time > warp_time:
			mesh.transform = rest
			done.append(index)
	for index in done:
		warps.erase(index)

func pick_spawn(clown: Node3D) -> Transform3D:
	if spawn_points == null or spawn_points.get_child_count() == 0:
		return clown.global_transform
	var spots := collect_spawn_positions(true)
	if spots.is_empty():
		var fallback := rescue_point()
		if fallback.is_finite():
			return Transform3D(clown.global_basis.rotated(Vector3.UP, randf() * TAU), fallback)
		return clown.global_transform

	var links: Array[int] = []
	links.resize(spots.size())
	links.fill(0)
	for i in spots.size():
		for j in range(i + 1, spots.size()):
			if spawn_linked(spots[i], spots[j]):
				links[i] += 1
				links[j] += 1
	var best_links := 0
	for count in links:
		best_links = maxi(best_links, count)

	var taken := []
	for other in get_tree().get_nodes_in_group("clown"):
		if other != clown:
			taken.append((other as Node3D).global_position)

	var open_choices: Array[Vector3] = []
	var linked_choices: Array[Vector3] = []
	for i in spots.size():
		if links[i] != best_links:
			continue
		linked_choices.append(spots[i])
		var free := true
		for position in taken:
			if spots[i].distance_to(position) < spawn_clearance:
				free = false
				break
		if free:
			open_choices.append(spots[i])
	var pool := open_choices if not open_choices.is_empty() else linked_choices
	if pool.is_empty():
		return clown.global_transform
	var chosen: Vector3 = pool.pick_random()
	return Transform3D(clown.global_basis.rotated(Vector3.UP, randf() * TAU), chosen)

func crowded(point: Vector3, taken: Array[Vector3]) -> bool:
	for other in taken:
		if point.distance_to(other) < spawn_clearance:
			return true
	return false

func place_clowns() -> void:
	var taken: Array[Vector3] = []
	for clown in get_tree().get_nodes_in_group("clown"):
		var body := clown as Node3D
		if body == null:
			continue
		var start := body.global_position
		var point := start
		if not spawn_open(start) or not spawn_headroom(start) or crowded(start, taken):
			point = find_open_near(start, taken)
			if not point.is_finite():
				point = pick_spawn(body).origin
		if not point.is_finite() or point == Vector3.ZERO:
			point = start
		if point.distance_to(start) > 0.01:
			body.global_position = point
			if body.has_method("reset_stance"):
				body.reset_stance()
			taken.append(point)
		else:
			taken.append(start)

func spawn_headroom(point: Vector3) -> bool:
	var from := point + Vector3.UP * 0.1
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * (spawn_body_height + 0.7), HITBOX_LAYER)
	query.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func rescue_point() -> Vector3:
	var anchor := get_tree().get_first_node_in_group("player") as Node3D
	if anchor == null:
		return Vector3(INF, INF, INF)
	var map := get_world_3d().navigation_map
	var base := anchor.global_position
	if NavigationServer3D.map_is_active(map):
		base = NavigationServer3D.map_get_closest_point(map, anchor.global_position)
	for i in 12:
		var angle := TAU * float(i) / 12.0
		var candidate := base + Vector3(sin(angle), 0.0, cos(angle)) * randf_range(2.0, 3.2)
		if NavigationServer3D.map_is_active(map):
			candidate = NavigationServer3D.map_get_closest_point(map, candidate)
		if candidate.distance_to(anchor.global_position) > 4.5:
			continue
		if not inside_playfield(candidate, spawn_body_radius):
			continue
		if spawn_open(candidate) and spawn_headroom(candidate):
			return candidate
	return Vector3(INF, INF, INF)

func unstick_clowns(delta: float) -> void:
	if not nav_baked:
		return
	unstick_timer = maxf(unstick_timer - delta, 0.0)
	if unstick_timer > 0.0:
		return
	unstick_timer = unstick_interval
	var map := get_world_3d().navigation_map
	for node in get_tree().get_nodes_in_group("clown"):
		var body := node as Node3D
		if body == null or not is_instance_valid(body) or not bool(body.get("alive")):
			continue
		if bool(body.get("stunned")) or float(body.get("knockback_lock")) > 0.0:
			body.remove_meta("stuck_anchor")
			body.set_meta("stuck_strikes", 0)
			continue
		if not body.has_meta("stuck_anchor"):
			body.set_meta("stuck_anchor", body.global_position)
			continue
		var anchor: Vector3 = body.get_meta("stuck_anchor")
		body.set_meta("stuck_anchor", body.global_position)
		var buried := NavigationServer3D.map_get_closest_point(map, body.global_position).distance_to(body.global_position) > unstick_buried
		if not buried or body.global_position.distance_to(anchor) >= unstick_radius:
			body.set_meta("stuck_strikes", 0)
			continue
		var strikes := int(body.get_meta("stuck_strikes", 0)) + 1
		body.set_meta("stuck_strikes", strikes)
		if strikes < unstick_strikes:
			continue
		body.set_meta("stuck_strikes", 0)
		rescue_clown(body)

func rescue_clown(body: Node3D) -> void:
	var point := rescue_point_near(body)
	if not point.is_finite():
		point = rescue_point()
	if not point.is_finite():
		return
	body.global_position = point
	body.remove_meta("stuck_anchor")
	if body.has_method("reset_stance"):
		body.reset_stance()
	if body.has_method("launch"):
		body.call("launch", 0.4)

func rescue_point_near(body: Node3D) -> Vector3:
	var map := get_world_3d().navigation_map
	var base := body.global_position
	if NavigationServer3D.map_is_active(map):
		base = NavigationServer3D.map_get_closest_point(map, base)
	if not inside_playfield(base, spawn_body_radius):
		return Vector3(INF, INF, INF)
	var taken: Array[Vector3] = []
	for other in get_tree().get_nodes_in_group("clown"):
		if other != body:
			taken.append((other as Node3D).global_position)
	var near := find_open_near(base, taken)
	if near.is_finite():
		return near
	for i in 16:
		var angle := TAU * float(i) / 16.0
		var candidate := base + Vector3(sin(angle), 0.0, cos(angle)) * randf_range(0.8, 2.4)
		if NavigationServer3D.map_is_active(map):
			candidate = NavigationServer3D.map_get_closest_point(map, candidate)
		if candidate.distance_to(base) > 3.0:
			continue
		if not inside_playfield(candidate, spawn_body_radius):
			continue
		if spawn_open(candidate) and spawn_headroom(candidate):
			return candidate
	return Vector3(INF, INF, INF)

func find_open_near(from: Vector3, taken: Array[Vector3]) -> Vector3:
	var map := get_world_3d().navigation_map
	var radii: Array[float] = [0.7, 1.4, 2.2, 3.2, 4.4, 5.8]
	var best := Vector3(INF, INF, INF)
	var best_distance := INF
	for ring in radii:
		for i in 12:
			var angle := TAU * float(i) / 12.0 + ring
			var candidate := from + Vector3(sin(angle), 0.0, cos(angle)) * ring
			if NavigationServer3D.map_is_active(map):
				candidate = NavigationServer3D.map_get_closest_point(map, candidate)
			if candidate.distance_to(from) > ring + 1.5:
				continue
			if not spawn_open(candidate) or not spawn_headroom(candidate):
				continue
			var shared := false
			for position in taken:
				if candidate.distance_to(position) < spawn_clearance:
					shared = true
					break
			if shared:
				continue
			var distance := candidate.distance_to(from)
			if distance < best_distance:
				best_distance = distance
				best = candidate
		if best.is_finite():
			return best
	return best

func collect_spawn_positions(require_open: bool) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for marker in spawn_points.get_children():
		var spot := marker as Node3D
		if spot == null:
			continue
		var position := spawn_position(spot.global_position, require_open)
		if position.is_finite():
			spots.append(position)
	return spots

func spawn_position(marker_position: Vector3, require_open: bool) -> Vector3:
	var point := marker_position
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_is_active(map):
		var snapped := NavigationServer3D.map_get_closest_point(map, marker_position)
		if snapped.distance_to(marker_position) <= spawn_snap_distance:
			point = snapped
	if not inside_playfield(point, spawn_body_radius):
		return Vector3(INF, INF, INF)
	if require_open and not (spawn_open(point) and spawn_room(point) and spawn_headroom(point)):
		return Vector3(INF, INF, INF)
	return point

func spawn_open(point: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = spawn_body_shape()
	query.collision_mask = HITBOX_LAYER
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.transform = Transform3D(Basis(), point + Vector3.UP * (spawn_body_height * 0.5 + 0.06))
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func spawn_body_shape() -> Shape3D:
	if spawn_probe == null:
		var capsule := CapsuleShape3D.new()
		capsule.radius = spawn_body_radius
		capsule.height = maxf(spawn_body_height, spawn_body_radius * 2.0)
		spawn_probe = capsule
	return spawn_probe

func spawn_room(point: Vector3) -> bool:
	return room_score(point) >= spawn_open_sides

func room_score(point: Vector3) -> int:
	var space := get_world_3d().direct_space_state
	var from := point + Vector3.UP * (spawn_body_height * 0.6)
	var clear := 0
	for i in 8:
		var angle := TAU * float(i) / 8.0
		var to := from + Vector3(sin(angle), 0.0, cos(angle)) * spawn_room_reach
		var query := PhysicsRayQueryParameters3D.create(from, to, HITBOX_LAYER)
		query.collide_with_areas = false
		if space.intersect_ray(query).is_empty():
			clear += 1
	return clear

func spawn_linked(from: Vector3, to: Vector3) -> bool:
	var map := get_world_3d().navigation_map
	if not NavigationServer3D.map_is_active(map):
		return true
	var target := NavigationServer3D.map_get_closest_point(map, to)
	if target.distance_to(to) > spawn_snap_distance:
		return false
	var path := NavigationServer3D.map_get_path(map, from, target, true)
	if path.size() < 2:
		return false
	return path[path.size() - 1].distance_to(target) <= 0.8

func on_clown_died(clown: Node = null) -> void:
	var bonus := 0
	if clown != null and is_instance_valid(clown):
		bonus = clampi(int(clown.get_meta("bank_bonus", 0)), 0, 2)
		clown.remove_meta("bank_bonus")
		var boss_id := String(clown.get_meta("boss_id", ""))
		if not boss_id.is_empty():
			Levels.record_boss_defeat(boss_id)
			clown.remove_meta("boss_id")
		if not zen and drop_cloins_on_kill and clown is Node3D:
			var drop := int(clown.get_meta("coin_drop", 0))
			var spot := (clown as Node3D).global_position + Vector3.UP * 0.45
			if drop > 0:
				drop_coins(spot, drop)
			else:
				drop_cloin(spot)
	if zen:
		score += 1 + bonus
	else:
		score = mini(score + 1 + bonus, kills_to_win)
	update_kills()
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("heal"):
		player.heal(heal_on_kill)
	if not zen:
		advance_wave_or_portal()

func advance_wave_or_portal() -> void:
	if game_over:
		return
	if alive_clowns() > 0:
		return
	if spawn_budget > 0:
		spawn_wave()
		return
	spawn_portal()

func alive_clowns() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("clown"):
		if bool(node.get("alive")):
			count += 1
	return count

func spawn_portal() -> void:
	if zen or game_over or spawn_budget > 0:
		return
	if portal != null and is_instance_valid(portal):
		return
	portal = PORTAL_SCENE.instantiate() as Node3D
	if portal == null:
		return
	add_child(portal)
	portal.global_position = portal_position

func portal_entered() -> void:
	if zen or game_over:
		return
	end_game(true)

func collect_life_icons() -> void:
	life_icons.clear()
	var row := get_node_or_null("Lives/Row")
	if row == null:
		return
	for node in row.get_children():
		var icon := node as TextureRect
		if icon != null:
			life_icons.append(icon)

func update_lives() -> void:
	for i in life_icons.size():
		life_icons[i].visible = i < lives

func update_kills() -> void:
	if kill_label == null:
		return
	if zen:
		kill_label.text = "x %d" % score
		return
	kill_label.text = "x %d / %d" % [score, kills_to_win]

func sync_extra_lives() -> void:
	var owned := Shop.extra_lives()
	if owned <= extra_lives_granted or game_over:
		return
	lives += owned - extra_lives_granted
	extra_lives_granted = owned
	update_lives()

func on_player_died() -> bool:
	if game_over:
		return false
	if zen:
		return true
	lives = maxi(lives - 1, 0)
	update_lives()
	if lives <= 0:
		end_game(false)
		return false
	return true

func end_game(won: bool) -> void:
	if game_over or zen:
		return
	game_over = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var card = END_CARD.instantiate()
	card.won = won
	card.title = "YOU LOSE"
	card.next_scene = LEVEL_SELECT_SCENE
	if won:
		if Levels.is_stage_last(Levels.index):
			card.title = "STAGE %d CLEAR" % Levels.stage_id(Levels.index)
		elif not Levels.stage_auto_advance(Levels.stage_id(Levels.index)):
			card.title = "LEVEL CLEAR"
		else:
			Levels.select(Levels.index + 1)
			card.title = "LEVEL CLEAR"
			card.next_scene = Levels.scene_path(Levels.index)
	card.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(card)
	get_tree().paused = true

func clear_shooter_bullets(shooter: Node, include_resting := false) -> void:
	if shooter == null:
		return
	for node in get_tree().get_nodes_in_group("bullet"):
		if node.get("shooter") != shooter:
			continue
		if not include_resting and node.get("resting") == true:
			continue
		node.queue_free()

func clown_laugh(position: Vector3, clown: Node) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < laugh_ready:
		return
	laugh_ready = now + randf_range(laugh_cooldown_min, laugh_cooldown_max)
	if laugh_player == null:
		laugh_player = AudioStreamPlayer3D.new()
		laugh_player.max_distance = laugh_max_distance
		laugh_player.unit_size = laugh_unit_size
		laugh_player.volume_db = laugh_volume_db
		add_child(laugh_player)
	laugh_player.stream = LAUGH_STREAMS.pick_random()
	laugh_player.global_position = position + Vector3.UP * 0.5
	laugh_player.play()
	if clown != null and is_instance_valid(clown) and clown.has_method("laugh"):
		clown.laugh()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	if zen and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		leave_zen()

func leave_zen() -> void:
	Zen.stop()
	get_tree().paused = false
	Transition.change_scene(LEVEL_SELECT_SCENE)
