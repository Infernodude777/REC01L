extends CanvasLayer

@export var player_path: NodePath = ^"../Player"
@export var crosshair_path: NodePath = ^"../Crosshair/Reticle"

@export_group("Colours")
@export var normal_color := Color(1, 0.9, 0.85, 1)
@export var low_color := Color(1, 0.62, 0.12, 1)
@export var empty_color := Color(1, 0.16, 0.16, 1)

@export_group("Feel")
@export var low_threshold := 3
@export var pop_scale := 1.16

var player: Node
var crosshair: Node
var ammo_current := 0
var holding_gun := true

@onready var panel: Control = $Panel
@onready var caption: Label = $Panel/Caption
@onready var readout: Label = $Panel/Readout

func _ready() -> void:
	player = get_node_or_null(player_path)
	crosshair = get_node_or_null(crosshair_path)
	if player == null:
		push_warning("AmmoHud: player not found at %s" % player_path)
		return
	if not player.has_signal("ammo_changed"):
		push_warning("AmmoHud: player has no ammo_changed signal")
		return
	player.connect("ammo_changed", _on_ammo_changed)
	_on_ammo_changed(int(player.get("ammo")), int(player.get("canister_size")))
	if player.has_signal("weapon_changed"):
		player.connect("weapon_changed", _on_weapon_changed)
	_on_weapon_changed(int(player.get("weapon")))
	if player.has_signal("gun_changed"):
		player.connect("gun_changed", _on_gun_changed)
	_on_gun_changed(String(player.get("gun_name")), int(player.call("slot_for_weapon", int(player.get("gun_index")))))

func _on_gun_changed(gun_label: String, slot: int) -> void:
	if caption != null:
		caption.text = "%s  /  SLOT %d" % [gun_label, slot]
		var cost := ammo_cost()
		if cost > 1:
			caption.text += "  /  %d AMMO" % cost

func _on_weapon_changed(weapon: int) -> void:
	holding_gun = weapon == 0
	panel.visible = holding_gun
	if crosshair != null and crosshair.has_method("set_empty"):
		crosshair.set_empty(holding_gun and ammo_current < ammo_cost())

func _on_ammo_changed(current: int, maximum: int) -> void:
	if readout == null:
		return
	ammo_current = current
	readout.text = "%d / %d" % [current, maximum]
	var cost := ammo_cost()
	if current < cost:
		readout.add_theme_color_override("font_color", empty_color)
	elif current <= low_threshold:
		readout.add_theme_color_override("font_color", low_color)
	else:
		readout.add_theme_color_override("font_color", normal_color)
	if crosshair != null and crosshair.has_method("set_empty"):
		crosshair.set_empty(holding_gun and current < cost)
	pulse()

func ammo_cost() -> int:
	if player == null:
		return 1
	return maxi(1, int(player.get("ammo_cost")))

func pulse() -> void:
	if readout == null:
		return
	readout.pivot_offset = readout.size * 0.5
	var tween := create_tween()
	tween.tween_property(readout, "scale", Vector2.ONE * pop_scale, 0.05)
	tween.tween_property(readout, "scale", Vector2.ONE, 0.13)
