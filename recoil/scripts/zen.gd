extends Node

signal changed

var active := false
var punchers := 3
var shooters := 2
var health := 150.0

func begin(p: int, s: int, h: float) -> void:
	punchers = clampi(p, 0, 10)
	shooters = clampi(s, 0, 10)
	if punchers == 0 and shooters == 0:
		punchers = 1
	health = clampf(h, 50.0, 500.0)
	active = true
	changed.emit()

func stop() -> void:
	active = false
	changed.emit()
