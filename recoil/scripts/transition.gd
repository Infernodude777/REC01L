extends CanvasLayer
const FADE_OUT_TIME := 0.18
const FADE_IN_TIME := 0.24

var veil: ColorRect
var busy := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 128
	veil = ColorRect.new()
	veil.color = Color(0, 0, 0, 0)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)

func change_scene(path: String, out_time := FADE_OUT_TIME, in_time := FADE_IN_TIME) -> void:
	if busy:
		return
	busy = true
	await cover(out_time)
	get_tree().change_scene_to_file(path)
	await settle(in_time)

func change_scene_to_packed(packed: PackedScene, out_time := FADE_OUT_TIME, in_time := FADE_IN_TIME) -> void:
	if busy:
		return
	busy = true
	await cover(out_time)
	get_tree().change_scene_to_packed(packed)
	await settle(in_time)

func cover(time: float) -> void:
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	if time <= 0.0:
		veil.color.a = 1.0
		return
	var tween := create_tween()
	tween.tween_property(veil, "color:a", 1.0, time)
	await tween.finished

func settle(time: float) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if time > 0.0:
		var tween := create_tween()
		tween.tween_property(veil, "color:a", 0.0, time)
		await tween.finished
	else:
		veil.color.a = 0.0
	busy = false
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
