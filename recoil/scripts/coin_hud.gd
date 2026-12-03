extends CanvasLayer
@export var show_time := 2.0
@export var fade_in := 0.1
@export var fade_out := 0.35
@export var pop_scale := 1.2

@onready var panel: Control = $Panel
@onready var readout: Label = $Panel/Readout

var hide_tween: Tween

func _ready() -> void:
	panel.visible = false
	panel.modulate.a = 0.0
	Wallet.coins_changed.connect(_on_coins_changed)

func _on_coins_changed(total: int) -> void:
	readout.text = str(total)
	panel.visible = true
	if hide_tween != null and hide_tween.is_valid():
		hide_tween.kill()
	hide_tween = create_tween()
	hide_tween.tween_property(panel, "modulate:a", 1.0, fade_in)
	hide_tween.tween_interval(show_time)
	hide_tween.tween_property(panel, "modulate:a", 0.0, fade_out)
	hide_tween.tween_callback(func() -> void: panel.visible = false)
	pulse()

func pulse() -> void:
	readout.pivot_offset = readout.size * 0.5
	readout.scale = Vector2.ONE
	var tween := create_tween()
	tween.tween_property(readout, "scale", Vector2.ONE * pop_scale, 0.07)
	tween.tween_property(readout, "scale", Vector2.ONE, 0.16)
