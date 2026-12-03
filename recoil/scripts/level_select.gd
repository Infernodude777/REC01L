extends Control

const GAME_SCENE := "res://scenes/main.tscn"
const START_SCENE := "res://scenes/start.tscn"

@onready var board: PanelContainer = $Board/Panel
@onready var scroll: ScrollContainer = $Board/Panel/Margin/Content/Scroll
@onready var levels_box: VBoxContainer = $Board/Panel/Margin/Content/Scroll/Pad/Levels
@onready var tabs_box: HBoxContainer = $Board/Panel/Margin/Content/Tabs
@onready var stage_header: Label = $Board/Panel/Margin/Content/StageHeader
@onready var back_button: Button = $Board/Panel/Margin/Content/Footer/Back

@onready var zen_button: Button = $Board/Panel/Margin/Content/Footer/Zen
@onready var zen_popup: Control = $ZenPopup

@onready var cart_button: Button = $Cart
@onready var shop_popup: Control = $ShopPopup

var buttons: Array[Button] = []
var tabs: Array[Button] = []
var tab_stages: Array[int] = []
var level_count := 0
var stage := 1
var leaving := false

func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	stage = Levels.stage_id(Levels.index)
	build_buttons()
	build_tabs()
	show_stage(stage, false)
	back_button.pressed.connect(back)
	zen_button.pressed.connect(zen_popup.open)
	zen_popup.begun.connect(start_zen)
	zen_popup.closed.connect(func() -> void: zen_button.grab_focus())
	cart_button.pressed.connect(shop_popup.open)
	shop_popup.closed.connect(func() -> void: cart_button.grab_focus())
	style_scrollbar()
	if buttons.is_empty():
		return
	var focused := clampi(Levels.index, 0, buttons.size() - 1)
	if not buttons[focused].visible:
		focused = first_row(stage)
	if focused < 0:
		return
	buttons[focused].grab_focus()
	reveal_level.call_deferred(focused)
	animate_in()

func start_zen() -> void:
	if leaving:
		return
	leaving = true
	Transition.change_scene(GAME_SCENE)

func build_buttons() -> void:
	level_count = Levels.count()
	while levels_box.get_child_count() < level_count:
		var template := levels_box.get_child(levels_box.get_child_count() - 1) as Button
		if template == null:
			break
		levels_box.add_child(template.duplicate() as Button)
	var announced := false
	for child in levels_box.get_children():
		var button := child as Button
		if button == null:
			continue
		var level_index := buttons.size()
		if level_index >= level_count:
			button.visible = false
			continue
		var data := Levels.level_data(level_index)
		var number := button.get_node("Row/Number") as Label
		var name_label := button.get_node("Row/Info/Name") as Label
		var detail := button.find_child("Detail", true, false) as Label
		var kills := button.get_node("Row/Kills") as Label
		number.text = String(data.get("number", "%02d" % (level_index + 1)))
		name_label.text = String(data.get("title", "LEVEL %d" % (level_index + 1)))
		if detail != null:
			detail.text = String(data.get("enemies", "")).to_upper()
		kills.text = String(data.get("tag", "PLAY"))
		if is_boss_row(data):
			announced = true
		elif not announced and int(data.get("mimes", 0)) > 0:
			kills.text = "NEW MIME"
			announced = true
		button.pressed.connect(select_level.bind(level_index))
		button.mouse_entered.connect(update_glow.bind(button))
		button.mouse_exited.connect(update_glow.bind(button))
		button.focus_entered.connect(update_glow.bind(button))
		button.focus_entered.connect(reveal_level.bind(level_index))
		button.focus_exited.connect(update_glow.bind(button))
		buttons.append(button)

func is_boss_row(data: Dictionary) -> bool:
	if not String(data.get("boss", "")).is_empty():
		return true
	var roster: Array = data.get("bosses", [])
	return not roster.is_empty()

func build_tabs() -> void:
	for stage_number in Levels.stage_ids():
		var button := Button.new()
		button.text = Levels.stage_title(stage_number)
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(188, 38)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_size_override("font_size", 18)
		button.add_theme_color_override("font_color", Color(0.86, 0.6, 0.52, 1))
		button.add_theme_color_override("font_hover_color", Color(1, 0.93, 0.8, 1))
		button.add_theme_color_override("font_pressed_color", Color(1, 0.85, 0.55, 1))
		button.add_theme_color_override("font_focus_color", Color(1, 0.93, 0.8, 1))
		button.add_theme_color_override("font_outline_color", Color(0.22, 0.04, 0.05, 1))
		button.add_theme_constant_override("outline_size", 5)
		for state in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(state, tab_style(state))
		button.pressed.connect(show_stage.bind(stage_number))
		tabs_box.add_child(button)
		tabs.append(button)
		tab_stages.append(stage_number)

func tab_style(state: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	if state == "pressed":
		style.bg_color = Color(0.3, 0.1, 0.1, 1)
		style.border_color = Color(1, 0.78, 0.4, 1)
	elif state == "hover":
		style.bg_color = Color(0.19, 0.07, 0.075, 0.98)
		style.border_color = Color(0.72, 0.25, 0.22, 0.95)
	elif state == "focus":
		style.draw_center = false
		style.border_color = Color(1, 0.78, 0.4, 0.9)
	else:
		style.bg_color = Color(0.1, 0.045, 0.055, 0.92)
		style.border_color = Color(0.34, 0.12, 0.13, 0.8)
	return style

func show_stage(stage_number: int, focus_row := true) -> void:
	stage = stage_number
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(tab_stages[i] == stage)
	for i in buttons.size():
		buttons[i].visible = i < level_count and Levels.stage_id(i) == stage
	update_stage_header()
	scroll.scroll_vertical = 0
	if not focus_row:
		return
	var row := first_row(stage)
	if row >= 0:
		buttons[row].grab_focus()

func first_row(stage_number: int) -> int:
	for i in buttons.size():
		if buttons[i].visible and Levels.stage_id(i) == stage_number:
			return i
	return -1

func update_stage_header() -> void:
	if stage_header == null:
		return
	stage_header.text = String(Levels.stage_info(stage).get("subtitle", ""))

func style_scrollbar() -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size = Vector2(7, 0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.025, 0.035, 0.9)
	track.set_corner_radius_all(4)
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color(0.55, 0.2, 0.18, 0.9)
	grabber.set_corner_radius_all(4)
	var lit := grabber.duplicate() as StyleBoxFlat
	lit.bg_color = Color(1, 0.78, 0.4, 0.95)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("grabber", grabber)
	bar.add_theme_stylebox_override("grabber_highlight", lit)
	bar.add_theme_stylebox_override("grabber_pressed", lit)

func reveal_level(level_index: int) -> void:
	if level_index < 0 or level_index >= buttons.size():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var button := buttons[level_index]
	var top := button.position.y - 6.0
	var bottom := button.position.y + button.size.y + 6.0
	var view_top := float(scroll.scroll_vertical)
	var view_bottom := view_top + scroll.size.y
	if top < view_top:
		scroll.scroll_vertical = int(top)
	elif bottom > view_bottom:
		scroll.scroll_vertical = int(ceil(bottom - scroll.size.y))

func update_glow(button: Button) -> void:
	if not is_instance_valid(button) or not button.visible:
		return
	var lit := button.has_focus() or button.get_global_rect().has_point(get_global_mouse_position())
	var number := button.get_node("Row/Number") as Label
	var arrow := button.get_node("Row/Arrow") as Label
	var tween := create_tween().set_parallel(true)
	tween.tween_property(button, "modulate", Color(1.12, 1.08, 1.05, 1.0) if lit else Color.WHITE, 0.12)
	tween.tween_property(number, "modulate", Color(1.25, 1.08, 0.8, 1.0) if lit else Color.WHITE, 0.12)
	tween.tween_property(arrow, "modulate:a", 1.0 if lit else 0.3, 0.12)

func animate_in() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	board.pivot_offset = board.size * 0.5
	board.scale = Vector2(0.97, 0.97)
	var pop := create_tween()
	pop.tween_property(board, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func select_level(level_index: int) -> void:
	if leaving:
		return
	leaving = true
	Levels.select(level_index)
	Transition.change_scene(Levels.scene_path(level_index))

func back() -> void:
	if leaving:
		return
	leaving = true
	Transition.change_scene(START_SCENE)

func _unhandled_input(event: InputEvent) -> void:
	if shop_popup.visible or zen_popup.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()
