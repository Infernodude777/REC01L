class_name ClownPathfinder
extends RefCounted

const MODE_CLEAR := "clear"
const MODE_DUCK := "duck"
const MODE_JUMP := "jump"
const MODE_LEDGE := "ledge"
const MODE_TALL := "tall"
const MODE_FLANK := "flank"
const MODE_RETREAT := "retreat"
const MODE_DOOR := "door"

const PROBE_LIFT := 0.05
const PROBE_STEP := 0.3

var body
var agent: NavigationAgent3D
var player: Node3D
var nav_ready := false

var repath_interval := 0.3
var repath_timer := 0.0
var stuck_sample := 0.0
var stuck_anchor := Vector3.ZERO
var stuck_strikes := 0
var detour := Vector3.ZERO
var detour_timer := 0.0
var hop_request := false
var long_timer := 0.0
var long_timer_left := 0.0
var long_goal := Vector3.ZERO
var long_side := 1.0
var retreat_timer := 0.0
var rng := RandomNumberGenerator.new()
var nav_step_y := 0.0
var warp_cooldown := 0.0
var probe_params := PhysicsShapeQueryParameters3D.new()

func _init() -> void:
	rng.randomize()

func setup(owner_body, nav_agent: NavigationAgent3D) -> void:
	body = owner_body
	agent = nav_agent
	stuck_anchor = body.global_position
	repath_interval = float(body.repath_interval)
	long_timer = rng.randf_range(float(body.flank_interval_min), float(body.flank_interval_max)) * 0.6
	probe_params.collision_mask = 1
	probe_params.collide_with_bodies = true
	probe_params.collide_with_areas = false
	probe_params.exclude = [body.get_rid()]

func set_player(target: Node3D) -> void:
	player = target

func stand_height() -> float:
	var shape := shape_for(false) as CapsuleShape3D
	if shape != null:
		return shape.height
	return float(body.stand_height)

func jump_height() -> float:
	var speed := float(body.jump_speed)
	return (speed * speed) / (2.0 * float(body.gravity))

func start_retreat() -> void:
	retreat_timer = float(body.retreat_time)
	detour_timer = 0.0
	long_timer_left = 0.0

func reset() -> void:
	stuck_sample = 0.0
	stuck_anchor = body.global_position
	stuck_strikes = 0
	detour = Vector3.ZERO
	detour_timer = 0.0
	hop_request = false
	retreat_timer = 0.0
	long_timer_left = 0.0
	long_timer = rng.randf_range(float(body.flank_interval_min), float(body.flank_interval_max)) * 0.6
	repath_timer = 0.0
	nav_step_y = body.global_position.y
	if agent != null:
		agent.target_position = body.global_position

# ---------------------------------------------------------------------------
# Body-sized geometry probes
# ---------------------------------------------------------------------------

func shape_for(crouch: bool) -> Shape3D:
	if body == null:
		return null
	if crouch:
		var crouch_shape = body.get("crouch_shape")
		if crouch_shape is CapsuleShape3D:
			return crouch_shape as Shape3D
	var stand = body.get("stand_shape")
	if stand is Shape3D:
		return stand as Shape3D
	var node = body.get("body_shape")
	if node is CollisionShape3D:
		return (node as CollisionShape3D).shape
	return null

func height_for(crouch: bool) -> float:
	var shape := shape_for(crouch) as CapsuleShape3D
	if shape != null:
		return shape.height
	var value = body.get("crouch_height") if crouch else body.get("stand_height")
	if value == null:
		return stand_height()
	return float(value)

func stand_radius() -> float:
	var shape := shape_for(false) as CapsuleShape3D
	if shape != null:
		return shape.radius
	return 0.18

# Sweep the real capsule through the world and report how far it can travel.
# This is what keeps a 2 m wide boss from clipping an arch column that none of
# its centre raycasts can see.
func probe(direction: Vector3, distance: float, crouch := false) -> float:
	if body == null or distance <= 0.001:
		return distance
	var shape := shape_for(crouch)
	if shape == null:
		return distance
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return distance
	flat = flat.normalized()
	var origin: Vector3 = body.global_position + Vector3.UP * (height_for(crouch) * 0.5 + PROBE_LIFT)
	var samples := maxi(2, ceili(distance / PROBE_STEP))
	probe_params.shape = shape
	probe_params.collision_mask = 1
	probe_params.collide_with_bodies = true
	probe_params.collide_with_areas = false
	for i in samples:
		var reach := distance * float(i + 1) / float(samples)
		probe_params.transform = Transform3D(Basis(), origin + flat * reach)
		if not body.get_world_3d().direct_space_state.intersect_shape(probe_params, 1).is_empty():
			return distance * float(i) / float(samples)
	return distance

func blocked(direction: Vector3, distance: float, crouch := false) -> bool:
	return probe(direction, distance, crouch) < distance - 0.02

func step_clear(direction: Vector3, distance: float) -> bool:
	var reach := maxf(distance, 0.2)
	return not blocked(direction, reach, false)

func can_place(point: Vector3) -> bool:
	var shape := shape_for(false)
	if shape == null:
		return true
	var origin: Vector3 = point + Vector3.UP * (height_for(false) * 0.5 + PROBE_LIFT * 2.0)
	probe_params.shape = shape
	probe_params.transform = Transform3D(Basis(), origin)
	return body.get_world_3d().direct_space_state.intersect_shape(probe_params, 1).is_empty()

# How much room the body has before it hits something in `direction`.
func clearance(direction: Vector3, distance: float) -> float:
	return probe(direction, distance, false)

func avoid_wall(heading: Vector3) -> Vector3:
	if body == null or not body.is_on_wall():
		return heading
	var normal: Vector3 = body.get_wall_normal()
	normal.y = 0.0
	if normal.length_squared() < 0.01:
		return heading
	normal = normal.normalized()
	var along := heading - normal * heading.dot(normal)
	if along.length_squared() < 0.04:
		along = Vector3(-normal.z, 0.0, normal.x)
		if heading.dot(along) < 0.0:
			along = -along
	if along.length_squared() < 0.0001:
		return heading
	return along.normalized()

func duck_ahead(direction: Vector3) -> bool:
	var reach := maxf(stand_height() * 0.8, 0.55)
	if direction.length_squared() < 0.01:
		return false
	if not blocked(direction, reach, false):
		return false
	return not blocked(direction, reach, true)

func wall_ahead(direction: Vector3) -> bool:
	if direction.length_squared() < 0.01:
		return false
	var height := stand_height()
	var flat := direction.normalized()
	var reach := maxf(height * 0.75, 0.45)
	for ratio in [0.35, 0.65, 0.95]:
		var from: Vector3 = body.global_position + Vector3.UP * height * ratio
		if not ray_hit(from, from + flat * reach).is_empty():
			return true
	return false

# ---------------------------------------------------------------------------
# Navigation
# ---------------------------------------------------------------------------

func nav_direction() -> Vector3:
	nav_step_y = body.global_position.y
	if agent == null or not bool(body.nav_ready):
		return Vector3.ZERO
	if agent.is_navigation_finished():
		return Vector3.ZERO
	var next := agent.get_next_path_position()
	nav_step_y = next.y
	var flat := Vector3(next.x - body.global_position.x, 0.0, next.z - body.global_position.z)
	if flat.length() < 0.1:
		flat = Vector3(agent.target_position.x - body.global_position.x, 0.0, agent.target_position.z - body.global_position.z)
	if flat.length() < 0.1:
		return Vector3.ZERO
	return flat.normalized()

func update_target(delta: float) -> void:
	if agent == null or not bool(body.nav_ready):
		return
	repath_timer = maxf(repath_timer - delta, 0.0)
	if repath_timer > 0.0:
		return
	repath_timer = repath_interval
	if player != null and is_instance_valid(player) and agent.target_position.distance_squared_to(player.global_position) > 0.16:
		agent.target_position = player.global_position

# ---------------------------------------------------------------------------
# Planning
# ---------------------------------------------------------------------------

func think(delta: float, to_player: Vector3, distance: float) -> Dictionary:
	var height := stand_height()
	var flat := Vector3(to_player.x, 0.0, to_player.z)
	var direct: Vector3 = -body.global_basis.z
	if flat.length_squared() > 0.0001:
		direct = flat.normalized()

	var plan := {
		"direction": direct,
		"waypoint": body.global_position,
		"jump": false,
		"duck": false,
		"slide": false,
		"climb": false,
		"retreat": false,
		"wall": false,
		"mode": MODE_CLEAR,
		"ledge_top": 0.0,
		"door": false,
		"direct_clear": true,
		"nav": false,
	}

	if player == null or not is_instance_valid(player):
		return plan

	if retreat_timer > 0.0:
		retreat_timer = maxf(retreat_timer - delta, 0.0)
		plan.retreat = true
		plan.mode = MODE_RETREAT
		plan.direction = -direct
		plan.waypoint = body.global_position - direct * height * 2.0
		return plan

	update_target(delta)

	var direct_found := classify(direct, distance)
	if is_mime():
		var route := door_route()
		if not route.is_empty() and (bool(route.get("inside", false)) or direct_found.kind == MODE_TALL):
			var routed := door_plan(plan, route)
			if not routed.is_empty():
				return routed

	var direct_safe := step_clear(direct, maxf(height * 0.55, 0.4))
	plan.direct_clear = direct_safe
	var nav := nav_direction()
	plan.nav = nav.length_squared() > 0.01

	var chosen := direct
	if not direct_safe and nav.length_squared() > 0.01:
		# Ducking under or hopping over a low prop is a shorter route than a
		# long navmesh detour; only take the baked route for real walls.
		if direct_found.kind != MODE_TALL:
			chosen = direct
		else:
			chosen = nav

	plan.direction = chosen
	plan.waypoint = player.global_position
	var found := classify(chosen, distance)
	plan.mode = found.kind

	match found.kind:
		MODE_DUCK:
			plan.duck = true
			plan.slide = distance > height * 2.4
		MODE_JUMP:
			plan.jump = true
		MODE_LEDGE:
			plan.jump = true
			plan.climb = true
			plan.ledge_top = found.top
		MODE_TALL:
			plan.wall = true
			var around := around_direction(chosen)
			plan.direction = around
			plan.waypoint = body.global_position + around * height * 2.0
			var second := classify(around, distance)
			if second.kind == MODE_TALL:
				pick_side(chosen)
				plan.direction = (around + detour * 1.4).normalized()
			elif second.kind == MODE_DUCK:
				plan.duck = true
				plan.slide = distance > height * 2.4
			elif second.kind == MODE_JUMP:
				plan.jump = true
			elif second.kind == MODE_LEDGE:
				plan.jump = true
				plan.climb = true
				plan.ledge_top = second.top

	# A navmesh corner that rises (ramp, box, platform) is a climb for a boss.
	if nav.length_squared() > 0.01 and nav_step_y > body.global_position.y + 0.55 and distance < height * 9.0:
		plan.climb = true
		plan.jump = true
	if to_player.y > height * 1.2 and distance < height * 10.0 and wall_ahead(chosen):
		plan.climb = true

	long_timer = maxf(long_timer - delta, 0.0)
	if long_timer_left > 0.0:
		long_timer_left = maxf(long_timer_left - delta, 0.0)
		var goal_flat: Vector3 = long_goal - body.global_position
		goal_flat.y = 0.0
		if long_timer_left > 0.0 and goal_flat.length() > height * 0.7:
			var long_dir: Vector3 = goal_flat.normalized()
			var long_scan := classify(long_dir, goal_flat.length())
			if long_scan.kind != MODE_TALL:
				plan.direction = long_dir
				plan.mode = MODE_FLANK
				plan.duck = long_scan.kind == MODE_DUCK
				plan.slide = plan.duck and distance > height * 2.4
				plan.jump = long_scan.kind == MODE_JUMP or long_scan.kind == MODE_LEDGE
				plan.climb = long_scan.kind == MODE_LEDGE
				plan.ledge_top = long_scan.top
			else:
				long_timer_left = 0.0
		else:
			long_timer_left = 0.0
	elif long_timer <= 0.0 and distance > height * 3.0 and plan.mode == MODE_CLEAR and plan.direct_clear and not plan.duck and not bool(body.get("ducked")):
		long_timer = rng.randf_range(float(body.flank_interval_min), float(body.flank_interval_max))
		long_side = -1.0 if rng.randf() < 0.5 else 1.0
		var perp := Vector3(-direct.z, 0.0, direct.x) * long_side
		long_goal = body.global_position + direct * height * 2.2
		long_goal += perp * rng.randf_range(height * 1.4, height * 2.8)
		long_timer_left = rng.randf_range(0.8, 1.4)

	if detour_timer > 0.0:
		detour_timer = maxf(detour_timer - delta, 0.0)
		if plan.mode != MODE_TALL and plan.mode != MODE_DUCK and not bool(plan.get("door", false)):
			plan.direction = (plan.direction + detour * 1.3).normalized()

	if hop_request and not bool(body.ducked):
		plan.jump = true
		hop_request = false

	return plan

func is_mime() -> bool:
	if body == null:
		return false
	if not bool(body.has_method("is_mime")):
		return false
	return bool(body.is_mime())

func door_route() -> Dictionary:
	if not is_mime():
		return {}
	if player == null or not is_instance_valid(player):
		return {}
	var tree = body.get_tree()
	if tree == null:
		return {}
	var best := {}
	var best_span := INF
	for node in tree.get_nodes_in_group("imaginary_door"):
		if not is_instance_valid(node):
			continue
		if not bool(node.has_method("route")):
			continue
		var route = node.call("route", body.global_position, player.global_position)
		if not (route is Dictionary) or route.is_empty():
			continue
		var span := float(route.get("span", INF))
		if span < best_span:
			best_span = span
			best = route
	return best

func door_plan(plan: Dictionary, route: Dictionary) -> Dictionary:
	var goal: Vector3 = route.get("waypoint", body.global_position)
	var flat_goal: Vector3 = goal - body.global_position
	flat_goal.y = 0.0
	if flat_goal.length_squared() < 0.0001:
		return {}
	var approach := flat_goal.normalized()
	if not bool(route.get("inside", false)):
		var blocker = route.get("wall")
		var eye: Vector3 = body.global_position + Vector3.UP * stand_height() * 0.5
		var hit := ray_hit(eye, eye + approach * flat_goal.length())
		var collider = hit.get("collider") if not hit.is_empty() else null
		if collider != null and collider != blocker and not (collider is CharacterBody3D):
			return {}
	plan.direction = approach
	plan.waypoint = goal
	plan.mode = MODE_DOOR
	plan.door = true
	plan.jump = false
	plan.duck = false
	plan.slide = false
	plan.climb = false
	plan.wall = false
	plan.retreat = false
	detour_timer = 0.0
	long_timer_left = 0.0
	return plan

# ---------------------------------------------------------------------------
# Obstacle classification
# ---------------------------------------------------------------------------

func classify(direction: Vector3, distance: float) -> Dictionary:
	var height := stand_height()
	var jump_high := jump_height()
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return {"kind": MODE_CLEAR, "top": 0.0}
	flat = flat.normalized()
	var probe_dist := clampf(distance, 0.0, maxf(height * 0.8, 0.55))
	if probe_dist < 0.1:
		return {"kind": MODE_CLEAR, "top": 0.0}
	var stand_safe := probe(flat, probe_dist, false)
	if stand_safe >= probe_dist - 0.02:
		return {"kind": MODE_CLEAR, "top": 0.0}
	var crouch_safe := probe(flat, probe_dist, true)
	if crouch_safe >= probe_dist - 0.02:
		return {"kind": MODE_DUCK, "top": 0.0}
	var low := scan_lateral(flat, 0.18, probe_dist)
	var high := scan_lateral(flat, 0.92, probe_dist)
	var top := obstacle_top(low, high, height, jump_high)
	if top <= jump_high:
		return {"kind": MODE_JUMP, "top": top}
	if top <= height + jump_high:
		return {"kind": MODE_LEDGE, "top": top}
	return {"kind": MODE_TALL, "top": top}

func scan_lateral(direction: Vector3, height_ratio: float, distance: float) -> Dictionary:
	var height := stand_height()
	var base: Vector3 = body.global_position + Vector3.UP * height * height_ratio
	var side := Vector3(-direction.z, 0.0, direction.x)
	var radius := stand_radius()
	for offset in [0.0, radius * 0.6, -radius * 0.6]:
		var from: Vector3 = base + side * offset
		var hit := ray_hit(from, from + direction * distance)
		if not hit.is_empty():
			return hit
	return {}

func obstacle_top(low: Dictionary, high: Dictionary, height: float, jump_high: float) -> float:
	var anchor: Vector3
	if not low.is_empty():
		anchor = low.position
	elif not high.is_empty():
		anchor = high.position
	else:
		return 1000000.0
	var toward: Vector3 = anchor - body.global_position
	toward.y = 0.0
	if toward.length_squared() > 0.0001:
		toward = toward.normalized()
	var probe := maxf(height * 3.0, 4.0) + jump_high
	var best := -INF
	for offset in [0.14, 0.34]:
		var start: Vector3 = anchor + toward * offset + Vector3.UP * probe
		var down := ray_hit(start, start - Vector3.UP * (probe + height + jump_high))
		if down.is_empty():
			continue
		best = maxf(best, down.position.y - body.global_position.y)
	if best > -INF:
		return best
	return 1000000.0

func around_direction(direct: Vector3) -> Vector3:
	var nav := nav_direction()
	if nav.length_squared() > 0.01 and direct.dot(nav) > -0.75:
		return nav
	if detour_timer <= 0.0:
		pick_side(direct)
	detour_timer = maxf(detour_timer, 1.0)
	return (direct + detour * 1.4).normalized()

func pick_side(direct: Vector3) -> void:
	var reach := maxf(stand_height() * 2.4, 1.2)
	var left := Vector3(direct.z, 0.0, -direct.x)
	var right := -left
	if left.length_squared() < 0.01:
		left = Vector3.LEFT
		right = Vector3.RIGHT
	left = left.normalized()
	right = right.normalized()
	var left_clear := clearance(left, reach)
	var right_clear := clearance(right, reach)
	var pick := left if left_clear >= right_clear else right
	if absf(left_clear - right_clear) < 0.12 and detour.length_squared() > 0.01:
		pick = detour
	detour = pick.normalized()
	detour_timer = 1.2

# ---------------------------------------------------------------------------
# Stuck recovery
# ---------------------------------------------------------------------------

func track_stuck(delta: float, direction: Vector3, distance: float) -> void:
	warp_cooldown = maxf(warp_cooldown - delta, 0.0)
	stuck_sample += delta
	if stuck_sample < 0.55:
		return
	var travelled: float = body.global_position.distance_to(stuck_anchor)
	stuck_anchor = body.global_position
	stuck_sample = 0.0
	if distance < stand_height() * 1.1 or travelled > 0.12:
		stuck_strikes = 0
		return
	var base := direction
	if base.length_squared() < 0.01:
		base = -body.global_basis.z
	# A low opening is not a stall: keep ducking through it instead of
	# side-stepping away from the only route.
	if duck_ahead(base):
		stuck_sample = 0.0
		stuck_anchor = body.global_position
		return
	pick_side(base)
	detour_timer = 1.4
	hop_request = true
	repath_timer = 0.0
	if agent != null and bool(body.nav_ready) and player != null:
		agent.target_position = player.global_position
	stuck_strikes += 1
	if stuck_strikes >= 3 and try_warp():
		stuck_strikes = 0

# Last resort for a body wedged in geometry the navmesh does not cover:
# step it back onto the nearest valid nav point, but only a short distance
# and only if the boss actually fits there.
func try_warp() -> bool:
	if warp_cooldown > 0.0 or agent == null or not bool(body.nav_ready):
		return false
	var map := agent.get_navigation_map()
	if not NavigationServer3D.map_is_active(map):
		return false
	var here: Vector3 = body.global_position
	var target := NavigationServer3D.map_get_closest_point(map, here)
	var offset := target - here
	var flat := Vector2(offset.x, offset.z).length()
	if flat < 0.35 or flat > 2.2 or absf(offset.y) > 0.45:
		return false
	if player != null and is_instance_valid(player) and target.distance_to(player.global_position) < 0.9:
		return false
	if not can_place(target):
		return false
	body.global_position = target + Vector3.UP * 0.05
	body.velocity = Vector3.ZERO
	warp_cooldown = 6.0
	reset()
	return true

func ray_hit(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.exclude = [body.get_rid()]
	return body.get_world_3d().direct_space_state.intersect_ray(query)
