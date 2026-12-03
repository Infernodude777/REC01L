extends Control

@export var fade_in := 0.4
@export var fade_out := 0.6
@export var drain_time := 0.16

@export_group("Colours")
@export var full_color := Color(0.36, 0.92, 0.42, 1)
@export var empty_color := Color(0.92, 0.18, 0.14, 1)

@onready var name_label: Label = $Center/VBox/Banner/Margin/Name
@onready var bar: ProgressBar = $Center/VBox/Bar

var boss: Node
var fill: StyleBoxFlat
var drain_tween: Tween
var intro_tween: Tween

func _ready() -> void:
	modulate.a = 0.0
	fill = (bar.get_theme_stylebox("fill") as StyleBoxFlat).duplicate() as StyleBoxFlat
	bar.add_theme_stylebox_override("fill", fill)
	intro_tween = create_tween()
	intro_tween.tween_property(self, "modulate:a", 1.0, fade_in)

func bind(enemy: Node, title: String) -> void:
	boss = enemy
	name_label.text = title
	if boss == null:
		return
	if boss.has_signal("health_changed"):
		boss.connect("health_changed", _on_health_changed)
	if boss.has_signal("died"):
		boss.connect("died", leave)
	_on_health_changed(float(boss.get("health")), float(boss.get("max_health")))

func _on_health_changed(current: float, maximum: float) -> void:
	var ratio := clampf(current / maxf(maximum, 1.0), 0.0, 1.0)
	if drain_tween != null and drain_tween.is_valid():
		drain_tween.kill()
	drain_tween = create_tween()
	drain_tween.tween_property(bar, "value", ratio * 100.0, drain_time)
	if fill != null:
		fill.bg_color = empty_color.lerp(full_color, ratio)

func leave() -> void:
	if intro_tween != null and intro_tween.is_valid():
		intro_tween.kill()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, fade_out)
	tween.tween_callback(queue_free)
