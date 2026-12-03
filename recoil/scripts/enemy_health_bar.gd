extends Node3D

@export_group("Target")
@export var target_path: NodePath = ^".."
@export var hide_when_full := true

@export_group("Layout")
@export var bar_width := 0.3
@export var bar_height := 0.035
@export_range(0.0, 1.0, 0.01) var show_below := 1.0

@export_group("Feel")
@export var lag_speed := 2.4

@export_group("Colours")
@export var full_color := Color(0.28, 0.92, 0.38)
@export var empty_color := Color(0.92, 0.16, 0.12)
@export var ghost_color := Color(1.0, 0.93, 0.72, 0.8)
@export var back_color := Color(0.04, 0.03, 0.05, 0.72)

var target: Node
var ratio := 1.0
var ghost := 1.0

var back_mesh: QuadMesh
var ghost_mesh: QuadMesh
var fill_mesh: QuadMesh
var fill_material: StandardMaterial3D
var ghost_material: StandardMaterial3D
var back_material: StandardMaterial3D

@onready var back: MeshInstance3D = $Back
@onready var ghost_bar: MeshInstance3D = $Ghost
@onready var fill: MeshInstance3D = $Fill

func _ready() -> void:
	build()
	target = get_node_or_null(target_path)
	if target == null:
		push_warning("EnemyHealthBar: no target at %s" % target_path)
		return
	if not target.has_signal("health_changed"):
		push_warning("EnemyHealthBar: %s has no health_changed signal" % target.name)
		return
	target.connect("health_changed", _on_health_changed)
	if target.has_signal("respawned"):
		target.connect("respawned", _on_respawned)
	ratio = 1.0
	ghost = 1.0
	_on_health_changed(float(target.get("health")), float(target.get("max_health")))
	set_process(false)

func build() -> void:
	back_mesh = QuadMesh.new()
	ghost_mesh = QuadMesh.new()
	fill_mesh = QuadMesh.new()
	back_material = bar_material(back_color, 0)
	ghost_material = bar_material(ghost_color, 1)
	fill_material = bar_material(full_color, 2)
	back.mesh = back_mesh
	ghost_bar.mesh = ghost_mesh
	fill.mesh = fill_mesh
	back.material_override = back_material
	ghost_bar.material_override = ghost_material
	fill.material_override = fill_material
	for node in [back, ghost_bar, fill]:
		var mesh_instance := node as MeshInstance3D
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func bar_material(color: Color, priority: int) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.no_depth_test = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	material.render_priority = priority
	return material

func _on_health_changed(current: float, maximum: float) -> void:
	ratio = clampf(current / maxf(maximum, 1.0), 0.0, 1.0)
	apply()
	set_process(not is_equal_approx(ghost, ratio))

func _on_respawned() -> void:
	ratio = 1.0
	ghost = 1.0
	apply()
	set_process(false)

func _process(delta: float) -> void:
	if ghost <= ratio:
		ghost = ratio
		apply()
		set_process(false)
		return
	ghost = move_toward(ghost, ratio, lag_speed * delta)
	apply()

func apply() -> void:
	if fill_mesh == null:
		return
	var fill_width := maxf(bar_width * ratio, 0.0001)
	fill_mesh.size = Vector2(fill_width, bar_height)
	fill.position.x = -bar_width * 0.5 + fill_width * 0.5
	var ghost_width := maxf(bar_width * ghost, 0.0001)
	ghost_mesh.size = Vector2(ghost_width, bar_height)
	ghost_bar.position.x = -bar_width * 0.5 + ghost_width * 0.5
	back_mesh.size = Vector2(bar_width, bar_height)
	fill_material.albedo_color = empty_color.lerp(full_color, ratio)
	if hide_when_full:
		visible = ratio < show_below
