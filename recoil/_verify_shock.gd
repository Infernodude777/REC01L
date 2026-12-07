extends Node3D

func _ready() -> void:
	print("HELLO_HARNESS")
	var wave := load("res://scenes/shockwave.tscn").instantiate()
	print("CAST=", wave is Shockwave, " RING=", wave.has_node("Ring"), " FLASH=", wave.has_node("Flash"))
	add_child(wave)
	wave.global_position = Vector3(1.0, 2.0, 3.0)
	wave.play(2.52, Vector3(0.0, 0.0, -1.0))
	print("VIS=", wave.visible, " SCALE=", wave.scale.x)
	await get_tree().create_timer(0.6).timeout
	print("FREED=", not is_instance_valid(wave))
	var glove := load("res://scenes/glove_weapon.tscn").instantiate()
	add_child(glove)
	glove.setup(self, null)
	glove.set_equipped(true)
	print("PUNCH=", glove.punch(1.0), " POWER=", glove.punch_power, " REACH=", glove.punch_reach)
	glove.spawn_shockwave(Vector3(0.0, 1.0, 0.0))
	print("SHOCKWAVES=", get_child_count())
	await get_tree().create_timer(0.6).timeout
	print("AFTER=", get_child_count())
	print("DONE")
	get_tree().quit()
