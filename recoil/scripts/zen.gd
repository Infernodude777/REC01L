extends Node

const MAX_PER_KIND := 10

var active := false
var counts := {
	"punchers": 3,
	"shooters": 2,
	"mimes": 0,
	"slapsticks": 0,
	"strongmen": 0,
	"ringmasters": 0,
	"balloons": 0,
}

var health := 150.0

func begin(roster: Dictionary, h: float) -> void:
	var next := {}
	var total := 0
	for kind in counts:
		next[kind] = clampi(int(roster.get(kind, 0)), 0, MAX_PER_KIND)
		total += int(next[kind])
	if total == 0:
		next["punchers"] = 1
	counts = next
	health = clampf(h, 50.0, 500.0)
	active = true

func stop() -> void:
	active = false
