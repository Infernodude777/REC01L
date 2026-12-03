extends Area3D

const PUNCH_ANIMATION := "GlovePunch"

@export var damage := 8.0
@export var knockback := 2.6
@export var cooldown_time := 1.6

var anim_player: AnimationPlayer
var cooldown := 0.0

func _ready() -> void:
	add_to_group("glove")
	anim_player = find_child("AnimationPlayer", true, false) as AnimationPlayer

func _physics_process(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if cooldown > 0.0:
		return
	for body in get_overlapping_bodies():
		if body.has_method("take_hit"):
			strike(body)
			return

func strike(body: Node3D) -> void:
	cooldown = cooldown_time
	punch()
	body.call("take_hit", damage)
	if knockback > 0.0 and body.has_method("launch"):
		body.call("launch", knockback)

func punch() -> void:
	if anim_player == null or not anim_player.has_animation(PUNCH_ANIMATION):
		return
	anim_player.stop()
	anim_player.play(PUNCH_ANIMATION, 0.02)
