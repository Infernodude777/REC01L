extends Node

signal changed

const STRONG_PUNCH_EVERY := 5
const STRONG_PUNCH_SCALE := 2.0

const ITEMS := {
	"extra_damage": {"price": 10, "max": 3},
	"extra_hp": {"price": 15, "max": 5},
	"extra_bouncy": {"price": 20, "max": 2},
	"fire_rate": {"price": 25, "max": 2},
	"double_ammo": {"price": 30, "max": 1},
	"hyper_punch": {"price": 40, "max": 1},
	"revolver": {"price": 50, "max": 1},
	"triple_shot": {"price": 60, "max": 1},
	"white_glove": {"price": 65, "max": 1},
	"strong_punch": {"price": 45, "max": 1},
	"imaginary_door": {"price": 55, "max": 1},
	"quick_fists": {"price": 30, "max": 2},
	"deep_pockets": {"price": 20, "max": 3},
	"extra_life": {"price": 100, "max": 1},
}

var levels := {}

func _ready() -> void:
	for id in ITEMS:
		levels[id] = 0

func level(id: String) -> int:
	return int(levels.get(id, 0))

func max_level(id: String) -> int:
	return int(ITEMS.get(id, {}).get("max", 1))

func price(id: String) -> int:
	return int(ITEMS.get(id, {}).get("price", 0))

func maxed(id: String) -> bool:
	return level(id) >= max_level(id)

func owns(id: String) -> bool:
	return level(id) > 0

func buy(id: String) -> bool:
	if not ITEMS.has(id) or maxed(id):
		return false
	if not Wallet.spend(price(id)):
		return false
	levels[id] = level(id) + 1
	changed.emit()
	return true

func damage_scale() -> float:
	return pow(1.25, level("extra_damage"))

func health_bonus() -> float:
	return 25.0 * level("extra_hp")

func fire_rate_scale() -> float:
	return pow(0.85, level("fire_rate"))

func extra_bounces() -> int:
	return level("extra_bouncy")

func ammo_scale() -> int:
	return 2 if level("double_ammo") > 0 else 1

func haymaker_every() -> int:
	return STRONG_PUNCH_EVERY if owns("strong_punch") else 0

func haymaker_scale() -> float:
	return STRONG_PUNCH_SCALE

func punch_cooldown_scale() -> float:
	return pow(0.85, level("quick_fists"))

func pickup_bonus() -> float:
	return 0.12 * level("deep_pockets")

func extra_lives() -> int:
	return level("extra_life")

func apply_to_player(player: Node) -> void:
	if player == null:
		return
	player.set("damage", float(player.get("damage")) * damage_scale())
	player.set("fire_rate", float(player.get("fire_rate")) * fire_rate_scale())
	player.set("canister_size", int(player.get("canister_size")) * ammo_scale())
	player.set("pickup_radius", float(player.get("pickup_radius")) + pickup_bonus())
	player.set("health_max", float(player.get("health_max") + health_bonus()))
