class_name TutorialTarget
extends StaticBody3D

signal hit

@onready var visual: Node3D = $Visual

var struck := false

func _ready() -> void:
	collision_layer = 1
	collision_mask = 0

func take_hit(_amount: float, _headshot := false) -> void:
	if struck:
		return
	struck = true
	hit.emit()
	pop()

func reset() -> void:
	struck = false
	if visual != null:
		visual.scale = Vector3.ONE

func pop() -> void:
	var tween := create_tween()
	tween.tween_property(visual, "scale", Vector3(1.25, 0.8, 1.25), 0.06)
	tween.tween_property(visual, "scale", Vector3.ONE, 0.2)
