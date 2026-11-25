extends Screen
## City map: spend banked water drops to open districts and gear, and choose
## what to run with. Every card is functional - nothing is a decorative lock.

const SECTIONS := [["district", "DISTRICTS"], ["shoes", "SHOES"], ["assist", "PARASOL"]]
const NOTES := {
	"assist_none": "Standard heat. Scores count for your main best.",
	"assist_parasol": "Assist: heat builds 18% slower. Scores are kept on a separate Parasol best.",
}

var _list: VBoxContainer
var _wallet: Label
var _burst: Burst
var _backdrop: StreetBackdrop


func _enter() -> void:
	App.set_state("HOME")
	_backdrop = StreetBackdrop.new(Progress.equipped_item(Save.data, "district"), Progress.equipped_item(Save.data, "shoes"), Progress.assist_on(Save.data), 0.8)
	add_child(_backdrop)

	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)

	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home"))
	header.add_child(back)
	var title := UI.title("City map", 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var wallet_row := UI.hbox(4)
	wallet_row.custom_minimum_size.x = 52
	wallet_row.alignment = BoxContainer.ALIGNMENT_END
	wallet_row.add_child(StateIcon.new("drop", 24.0))
	_wallet = UI.label("0", 20, Pal.COOL, true)
	_wallet.name = "WalletLabel"
	wallet_row.add_child(_wallet)
	header.add_child(wallet_row)

	_list = UI.vbox(10)
	_list.name = "ItemList"
	col.add_child(UI.scroll(_list))
	_burst = Burst.new()
	add_child(_burst)
	_rebuild()


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()
	_wallet.text = str(int(Save.data["drops"]))
	for section in SECTIONS:
		var slot: String = section[0]
		_list.add_child(UI.label(str(section[1]), 14, Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT))
		for item in Progress.items_in(slot):
			_list.add_child(_card(slot, item))
	_list.add_child(UI.label("Drops come only from water bottles you collect on runs.", 13, Pal.TEXT_DIM))


func _card(slot: String, item: Dictionary) -> Control:
	var id := str(item["id"])
	var owned := Progress.owns(Save.data, id)
	var equipped := str(Save.data["equipped"][slot]) == id
	var cost := int(item["cost"])
	var drops := int(Save.data["drops"])
	var short := cost - drops

	var card := UI.card(12.0, Pal.SURFACE if not equipped else Pal.SURFACE_ALT, false)
	card.name = "Card_" + id
	if equipped:
		var sb := card.get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = Pal.COOL
		sb.set_border_width_all(2)
	var row := UI.hbox(12)
	card.add_child(row)

	var preview := Control.new()
	preview.custom_minimum_size = Vector2(72, 72)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.draw.connect(func() -> void: _draw_preview(preview, slot, item, owned))
	row.add_child(preview)

	var info := UI.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	var name_label := UI.label(str(item["name"]), 18, Pal.NEUTRAL, true, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_label)
	var status := "Selected" if equipped else ("Unlocked" if owned else ("%d drops" % cost if short <= 0 else "Need %d more drop%s" % [short, "" if short == 1 else "s"]))
	var status_label := UI.label(status, 14, Pal.COOL if equipped else (Pal.TEXT_DIM if owned or short > 0 else Pal.SAND), true, HORIZONTAL_ALIGNMENT_LEFT)
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(status_label)
	var note := ""
	if slot == "district" and owned:
		note = "Best here: %d m" % int((Save.data["best_by_district"] as Dictionary).get(id, 0))
	elif slot == "assist":
		note = str(NOTES.get(id, ""))
	if not note.is_empty():
		var note_label := UI.label(note, 13, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
		note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(note_label)
	row.add_child(info)

	var action: KitButton
	if equipped:
		action = UI.icon_button("check", 52.0, "secondary")
		action.disabled = true
	elif owned:
		action = UI.button("Select", "secondary")
		action.pressed.connect(func() -> void: _equip(id))
	elif short <= 0:
		action = UI.button("Open %d" % cost, "accent")
		action.pressed.connect(func() -> void: _buy(item))
	else:
		action = UI.icon_button("lock", 52.0, "ghost")
		action.sound = "locked"
		action.pressed.connect(func() -> void: App.toast("Collect %d more water bottle%s to open %s" % [short, "" if short == 1 else "s", str(item["name"])]))
	action.name = "Action_" + id
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(action)
	return card


func _refresh_backdrop() -> void:
	_backdrop.set_look(Progress.equipped_item(Save.data, "district"), Progress.equipped_item(Save.data, "shoes"), Progress.assist_on(Save.data))


func _equip(id: String) -> void:
	if Progress.equip(Save.data, id):
		Save.commit()
		Audio.play("equip")
		_refresh_backdrop()
		_rebuild()


func _buy(item: Dictionary) -> void:
	var id := str(item["id"])
	var sure: bool = await App.confirm("Open %s?" % str(item["name"]), "This costs %d of your %d drops." % [int(item["cost"]), int(Save.data["drops"])], "Open", "Not now")
	if not sure:
		return
	if Progress.purchase(Save.data, id) != "ok":  # e.g. a double tap: the first purchase already went through
		_rebuild()
		return
	Progress.equip(Save.data, id)
	Save.flush()
	Audio.play("buy")
	App.haptic(30)
	_burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.4), [Pal.SAND, Pal.COOL, Pal.NEUTRAL], 44)
	App.toast("%s unlocked and selected" % str(item["name"]))
	_refresh_backdrop()
	_rebuild()


func _draw_preview(c: Control, slot: String, item: Dictionary, owned: bool) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	Draw.rounded_rect(c, r, Pal.INK, 14.0)
	var inner := r.grow(-5.0)
	match slot:
		"district":
			# a tiny overhead plaza in the district's colours, with its shade shapes
			Draw.rounded_rect(c, inner, Pal.hex(item.get("ground", "F6D06F")), 10.0)
			c.draw_rect(Rect2(inner.position.x + 31.0, inner.position.y + 6.0, 25.0, 25.0), Pal.hex(item.get("ground_alt", "EFC45E")))
			c.draw_rect(Rect2(inner.position.x + 6.0, inner.position.y + 31.0, 25.0, 25.0), Pal.hex(item.get("ground_alt", "EFC45E")))
			c.draw_rect(Rect2(inner.position.x, inner.position.y + 8.0, 6.0, inner.size.y - 16.0), Pal.hex(item.get("side", "D9A94A")))
			c.draw_rect(Rect2(inner.end.x - 6.0, inner.position.y + 8.0, 6.0, inner.size.y - 16.0), Pal.hex(item.get("side", "D9A94A")))
			if str(item["id"]) == "district_harbor":
				c.draw_circle(inner.position + Vector2(22, 20), 11.0, Pal.SHADE)
				c.draw_circle(inner.position + Vector2(44, 34), 9.0, Pal.SHADE)
				c.draw_rect(Rect2(inner.position + Vector2(12, 44), Vector2(30, 11)), Pal.SHADE)
			else:
				c.draw_rect(Rect2(inner.position + Vector2(10, 10), Vector2(24, 15)), Pal.SHADE)
				c.draw_rect(Rect2(inner.position + Vector2(32, 30), Vector2(22, 13)), Pal.SHADE)
				c.draw_circle(inner.position + Vector2(20, 46), 9.0, Pal.SHADE)
		"shoes":
			Draw.rounded_rect(c, inner, Pal.SAND, 10.0)
			var print_col := Pal.hex(item.get("print", "5FB6C9"))
			Draw.ellipse(c, inner.position + Vector2(20, 50), Vector2(3.4, 5.2), print_col, 10)
			Draw.ellipse(c, inner.position + Vector2(30, 40), Vector2(3.4, 5.2), print_col, 10)
			StreetArt.runner(c, inner.position + Vector2(38, 26), 0.35, 180.0, 0.0, item, false, false, 1.5)
		"assist":
			Draw.rounded_rect(c, inner, Pal.SAND, 10.0)
			StreetArt.runner(c, inner.get_center() + Vector2(2, 4), 0.35, 120.0, 0.0, Progress.equipped_item(Save.data, "shoes"), str(item["id"]) == "assist_parasol", false, 1.5)
	if not owned:
		Draw.rounded_rect(c, inner, Draw.alpha(Pal.INK, 0.5), 10.0)
		c.draw_circle(Vector2(r.end.x - 15, r.position.y + 15), 12.0, Pal.INK)
		c.draw_set_transform(Vector2(r.end.x - 23.5, r.position.y + 6.5), 0.0, Vector2(0.7, 0.7))
		KitIcon.paint(c, "lock", Pal.NEUTRAL)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func on_back() -> bool:
	App.go("home")
	return true
