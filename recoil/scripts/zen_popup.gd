extends Control

signal begun
signal closed

const ROWS := {
	"punchers": "PuncherRow",
	"shooters": "ShooterRow",
	"mimes": "MimeRow",
	"slapsticks": "SlapstickRow",
	"strongmen": "StrongmanRow",
	"ringmasters": "RingmasterRow",
	"balloons": "BalloonRow",
}

@onready var panel: PanelContainer = $Center/Panel
@onready var grid: GridContainer = $Center/Panel/Margin/Content/Roster
@onready var health_slider: HSlider = $Center/Panel/Margin/Content/HealthRow/Slider
@onready var health_value: Label = $Center/Panel/Margin/Content/HealthRow/Head/Value
@onready var begin_button: Button = $Center/Panel/Margin/Content/Buttons/Begin
@onready var back_button: Button = $Center/Panel/Margin/Content/Buttons/Back

var sliders := {}
var values := {}
var popup_tween: Tween

func _ready() -> void:
	visible = false
	panel.resized.connect(func() -> void: panel.pivot_offset = panel.size * 0.5)
	for kind in ROWS:
		var row := grid.get_node(ROWS[kind])
		var slider: HSlider = row.get_node("Slider")
		slider.value_changed.connect(refresh_labels)
		sliders[kind] = slider
		values[kind] = row.get_node("Head/Value")
	health_slider.value_changed.connect(refresh_labels)
	begin_button.pressed.connect(begin)
	back_button.pressed.connect(close)

func open() -> void:
	if visible:
		return
	seed_values()
	modulate.a = 0.0
	visible = true
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.94, 0.94)
	if popup_tween != null:
		popup_tween.kill()
	popup_tween = create_tween().set_parallel(true)
	popup_tween.tween_property(self, "modulate:a", 1.0, 0.12)
	popup_tween.tween_property(panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	sliders["punchers"].grab_focus()

func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func seed_values() -> void:
	for kind in sliders:
		sliders[kind].value = Zen.counts[kind]
	health_slider.value = Zen.health
	refresh_labels()

func refresh_labels(_value := 0.0) -> void:
	for kind in sliders:
		values[kind].text = str(int(round(sliders[kind].value)))
	health_value.text = str(int(round(health_slider.value)))

func begin() -> void:
	var roster := {}
	var total := 0
	for kind in sliders:
		var count := int(round(sliders[kind].value))
		roster[kind] = count
		total += count
	if total == 0:
		roster["punchers"] = 1
	Zen.begin(roster, health_slider.value)
	visible = false
	begun.emit()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
