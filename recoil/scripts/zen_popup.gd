extends Control

signal begun
signal closed

@onready var panel: PanelContainer = $Center/Panel
@onready var puncher_slider: HSlider = $Center/Panel/Margin/Content/PuncherRow/Slider
@onready var shooter_slider: HSlider = $Center/Panel/Margin/Content/ShooterRow/Slider
@onready var health_slider: HSlider = $Center/Panel/Margin/Content/HealthRow/Slider
@onready var puncher_value: Label = $Center/Panel/Margin/Content/PuncherRow/Head/Value
@onready var shooter_value: Label = $Center/Panel/Margin/Content/ShooterRow/Head/Value
@onready var health_value: Label = $Center/Panel/Margin/Content/HealthRow/Head/Value
@onready var begin_button: Button = $Center/Panel/Margin/Content/Buttons/Begin
@onready var back_button: Button = $Center/Panel/Margin/Content/Buttons/Back

var popup_tween: Tween

func _ready() -> void:
	visible = false
	panel.resized.connect(func() -> void: panel.pivot_offset = panel.size * 0.5)
	puncher_slider.value_changed.connect(func(_value: float) -> void: refresh_labels())
	shooter_slider.value_changed.connect(func(_value: float) -> void: refresh_labels())
	health_slider.value_changed.connect(func(_value: float) -> void: refresh_labels())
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
	if popup_tween != null and popup_tween.is_valid():
		popup_tween.kill()
	popup_tween = create_tween().set_parallel(true)
	popup_tween.tween_property(self, "modulate:a", 1.0, 0.12)
	popup_tween.tween_property(panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	puncher_slider.grab_focus()

func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func seed_values() -> void:
	puncher_slider.value = Zen.punchers
	shooter_slider.value = Zen.shooters
	health_slider.value = Zen.health
	refresh_labels()

func refresh_labels() -> void:
	puncher_value.text = str(int(round(puncher_slider.value)))
	shooter_value.text = str(int(round(shooter_slider.value)))
	health_value.text = str(int(round(health_slider.value)))

func begin() -> void:
	if puncher_slider.value <= 0.0 and shooter_slider.value <= 0.0:
		puncher_slider.value = 1.0
	Zen.begin(int(round(puncher_slider.value)), int(round(shooter_slider.value)), roundf(health_slider.value))
	visible = false
	begun.emit()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
