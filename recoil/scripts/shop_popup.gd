extends Control

signal closed

const ROWS := {
	"ExtraDamage": "extra_damage",
	"ExtraHp": "extra_hp",
	"ExtraBouncy": "extra_bouncy",
	"FireRate": "fire_rate",
	"DoubleAmmo": "double_ammo",
	"HyperPunch": "hyper_punch",
	"Revolver": "revolver",
	"TripleShot": "triple_shot",
	"WhiteGlove": "white_glove",
	"StrongPunch": "strong_punch",
	"ImaginaryDoor": "imaginary_door",
	"QuickFists": "quick_fists",
	"DeepPockets": "deep_pockets",
	"ExtraLife": "extra_life",
}

const DESCRIPTIONS := {
	"ExtraDamage": "+25% bullet damage.",
	"ExtraHp": "+25 max HP.",
	"ExtraBouncy": "+1 wall bounce per bullet.",
	"FireRate": "15% faster trigger.",
	"DoubleAmmo": "2x ammo.",
	"HyperPunch": "Hold right click with the glove to charge a hyper punch.",
	"Revolver": "6 heavy rounds, huge damage and knockback.",
	"TripleShot": "3 pellets per shot, 18 ammo.",
	"WhiteGlove": "Turns the glove white, with +45% punch damage and a bigger hyper-punch splash.",
	"StrongPunch": "Every 5th punch is a haymaker: double damage and a heavier shove.",
	"ImaginaryDoor": "Press Q facing a wall to chalk a door. Only you and the mimes can step through it.",
	"QuickFists": "Punch 15% faster.",
	"DeepPockets": "Scoop up shells and coins from further away.",
	"ExtraLife": "One extra life for the run.",
}

@onready var panel: PanelContainer = $Center/Panel
@onready var balance: Label = $Center/Panel/Margin/Content/Header/Balance/Value
@onready var items: VBoxContainer = $Center/Panel/Margin/Content/Scroll/Pad/Items
@onready var back_button: Button = $Center/Panel/Margin/Content/Footer/Back

var popup_tween: Tween
var coin_held := false

func _ready() -> void:
	visible = false
	panel.resized.connect(func() -> void: panel.pivot_offset = panel.size * 0.5)
	back_button.pressed.connect(close)
	sort_rows_by_price()
	for row in items.get_children():
		var id := row_id(row)
		if id.is_empty():
			continue
		var buy := row.get_node("Row/Buy") as Button
		buy.pressed.connect(buy_item.bind(id))
		var tip := String(DESCRIPTIONS.get(String(row.name), ""))
		if not tip.is_empty():
			row.tooltip_text = tip
			(row.get_node("Row/Name") as Control).tooltip_text = tip
			(row.get_node("Row/Price") as Control).tooltip_text = tip
			buy.tooltip_text = tip
	Wallet.coins_changed.connect(func(_total: int) -> void: refresh())

func _process(_delta: float) -> void:
	var held := visible and (Input.is_physical_key_pressed(KEY_P) or Input.is_key_pressed(KEY_P))
	if held and not coin_held:
		coin_held = true
		grant_coins()
	elif not held:
		coin_held = false

func row_id(row: Node) -> String:
	return String(ROWS.get(String(row.name), ""))

func sort_rows_by_price() -> void:
	var entries: Array[Dictionary] = []
	var order := 0
	for row in items.get_children():
		var id := row_id(row)
		if id.is_empty():
			continue
		entries.append({"row": row, "price": Shop.price(id), "order": order})
		order += 1
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["price"]) == int(b["price"]):
			return int(a["order"]) < int(b["order"])
		return int(a["price"]) < int(b["price"])
	)
	for i in entries.size():
		items.move_child(entries[i]["row"], i)

func open() -> void:
	if visible:
		return
	refresh()
	modulate.a = 0.0
	visible = true
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.94, 0.94)
	if popup_tween != null and popup_tween.is_valid():
		popup_tween.kill()
	popup_tween = create_tween().set_parallel(true)
	popup_tween.tween_property(self, "modulate:a", 1.0, 0.12)
	popup_tween.tween_property(panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	first_buy().grab_focus()

func close() -> void:
	if not visible:
		return
	visible = false
	coin_held = false
	closed.emit()

func first_buy() -> Button:
	for row in items.get_children():
		var buy := row.get_node_or_null("Row/Buy") as Button
		if buy != null and not buy.disabled:
			return buy
	return back_button

func refresh() -> void:
	balance.text = str(Wallet.coins)
	update_weapon_slots()
	for row in items.get_children():
		var id := row_id(row)
		if id.is_empty():
			continue
		var is_maxed := Shop.maxed(id)
		var cost := Shop.price(id)
		var price_label := row.get_node("Row/Price") as Label
		var buy := row.get_node("Row/Buy") as Button
		price_label.text = "OWNED" if is_maxed else str(cost)
		buy.text = "MAX" if is_maxed else "BUY"
		buy.disabled = is_maxed or Wallet.coins < cost

func update_weapon_slots() -> void:
	var revolver_slot := 2
	var triple_slot := 3 if Shop.owns("revolver") else 2
	var revolver_label := items.get_node_or_null("Revolver/Row/Name") as Label
	if revolver_label != null:
		revolver_label.text = "REVOLVER  /  SLOT %d" % revolver_slot
	var triple_label := items.get_node_or_null("TripleShot/Row/Name") as Label
	if triple_label != null:
		triple_label.text = "TRIPLE SHOT  /  SLOT %d" % triple_slot

func buy_item(id: String) -> void:
	if not Shop.buy(id):
		return
	refresh()
	flash(id)

func flash(id: String) -> void:
	for row in items.get_children():
		if row_id(row) != id:
			continue
		var tween := create_tween()
		tween.tween_property(row, "modulate", Color(1.25, 1.1, 0.8, 1.0), 0.08)
		tween.tween_property(row, "modulate", Color.WHITE, 0.22)
		return

func grant_coins() -> void:
	Wallet.add(100)
	refresh()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P:
		get_viewport().set_input_as_handled()
		Wallet.add(100)
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
