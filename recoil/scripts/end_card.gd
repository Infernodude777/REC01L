extends Control
const FADE_TIME := 0.35
const ARM_DELAY := 0.2
const TEXT_SPEED := 0.035

@export var title := "YOU WIN"
@export var speaker := "THE CLOWNS"
@export var won := true
@export var next_scene := "res://scenes/level_select.tscn"

@onready var background: TextureRect = $Background
@onready var character_left: TextureRect = $Characters/CharacterLeft
@onready var character_right: TextureRect = $Characters/CharacterRight
@onready var speaker_label: Label = $DialogueUI/MarginContainer/VBox/Speaker
@onready var title_label: Label = $DialogueUI/MarginContainer/VBox/Title
@onready var continue_indicator: Label = $DialogueUI/ContinueIndicator

var leaving := false
var armed := false
var typing := false
var char_timer := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	speaker_label.text = speaker
	title_label.text = title
	style_result()
	title_label.visible_characters = 0
	continue_indicator.visible = false
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, FADE_TIME)
	tween.tween_callback(_start_typing)

func style_result() -> void:
	if won:
		background.modulate = Color(0.88, 0.82, 0.9, 1.0)
		character_left.modulate = Color.WHITE
		character_right.modulate = Color.WHITE
	else:
		background.modulate = Color(0.52, 0.24, 0.26, 1.0)
		character_left.modulate = Color.WHITE
		character_right.modulate = Color(0.46, 0.4, 0.46, 1.0)

func _start_typing() -> void:
	typing = true
	char_timer = 0.0

func _process(delta: float) -> void:
	if typing:
		char_timer += delta
		var shown := int(char_timer / TEXT_SPEED)
		if shown >= title_label.get_total_character_count():
			typing = false
			title_label.visible_characters = -1
			reveal_controls()
		else:
			title_label.visible_characters = shown

	if continue_indicator.visible:
		continue_indicator.modulate.a = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.006)

func reveal_controls() -> void:
	var tween := create_tween()
	tween.tween_interval(ARM_DELAY + 0.2)
	tween.tween_callback(_arm)

func _arm() -> void:
	continue_indicator.visible = true
	armed = true

func _input(event: InputEvent) -> void:
	if leaving:
		return
	var pressed := event.is_action_pressed("ui_accept")
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		pressed = click.button_index == MOUSE_BUTTON_LEFT and click.pressed
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if typing or not armed:
		return
	advance()

func advance() -> void:
	if leaving:
		return
	leaving = true
	get_tree().paused = false
	Transition.change_scene(next_scene)
