extends Screen
## Title screen: one prominent PLAY / CONTINUE button, a compact progress
## badge, and secondary entries for the city map, the journal and settings.


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
	add_child(StreetBackdrop.new(Progress.equipped_item(Save.data, "district"), Progress.equipped_item(Save.data, "shoes"), Progress.assist_on(Save.data), 0.5))

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	var col := UI.vbox(10)
	safe.add_child(col)

	# top row: wallet + settings
	var top := UI.hbox(8)
	col.add_child(top)
	var wallet := UI.card(0.0, Draw.alpha(Pal.INK, 0.78), false)
	wallet.name = "Wallet"
	var wsb := wallet.get_theme_stylebox("panel") as StyleBoxFlat
	wsb.set_corner_radius_all(26)
	wsb.content_margin_left = 12
	wsb.content_margin_right = 16
	wsb.content_margin_top = 8
	wsb.content_margin_bottom = 8
	var wrow := UI.hbox(6)
	wrow.add_child(StateIcon.new("drop", 24.0))
	wrow.add_child(UI.label("%d drops" % int(Save.data["drops"]), 18, Pal.NEUTRAL, true))
	wallet.add_child(wrow)
	wallet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(wallet)
	top.add_child(UI.spacer(true))
	var settings := UI.icon_button("gear", 52.0, "secondary")
	settings.name = "SettingsButton"
	settings.pressed.connect(func() -> void: Panels.open_settings())
	top.add_child(settings)

	col.add_child(UI.spacer(false, Vector2(0, 14)))
	# the logo keeps its size with "Larger text" (it is big already) and shrinks to fit a narrow screen
	var t1 := UI.fit(UI.title("SHADE", 66.0 / UI.text_scale, Pal.NEUTRAL))
	_outlined(t1)
	col.add_child(t1)
	var t2 := UI.fit(UI.title("CHASER", 50.0 / UI.text_scale, Pal.SAND))
	_outlined(t2)
	col.add_child(t2)
	var tag := UI.label("Stay cool. Hop the shadows.", 17, Pal.NEUTRAL, true)
	_outlined(tag, 6)
	col.add_child(tag)
	col.add_child(UI.spacer(true))

	# progress badge
	var best := int(Save.data["best_score"])
	if best > 0 or int(Save.data["best_distance"]) > 0:
		var badge := UI.card(12.0, Draw.alpha(Pal.INK, 0.78), false)
		badge.name = "BestBadge"
		var brow := UI.hbox(10)
		brow.alignment = BoxContainer.ALIGNMENT_CENTER
		brow.add_child(KitIcon.new("trophy", Pal.SAND, 24))
		brow.add_child(UI.label("Best %d   |   %d m   |   %d hops" % [best, int(Save.data["best_distance"]), int(Save.data["best_streak"])], 16, Pal.NEUTRAL, true))
		badge.add_child(brow)
		col.add_child(badge)

	# the one prominent call to action
	var resumable := Progress.has_resumable_session(Save.data)
	var play := UI.button("CONTINUE RUN" if resumable else "PLAY", "primary", "play")
	play.name = "PlayButton"
	play.custom_minimum_size.y = 68
	play.pressed.connect(func() -> void: App.go("game", {"resume": resumable}))
	col.add_child(play)
	if resumable:
		var session: Dictionary = Save.data["session"]
		var note := UI.label("Saved at %d m, score %d" % [int(session["meters"]), int(session["score"])], 14, Pal.NEUTRAL, true)
		_outlined(note, 5)
		col.add_child(note)
		var fresh := UI.button("New run", "secondary", "retry")
		fresh.name = "NewRunButton"
		fresh.pressed.connect(func() -> void: App.go("game", {"resume": false}))
		col.add_child(fresh)

	var row := UI.hbox(10)
	col.add_child(row)
	var map := UI.button("City map", "secondary", "map")
	map.name = "MapButton"
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.pressed.connect(func() -> void: App.go("map"))
	row.add_child(map)
	var journal := UI.button("Journal", "secondary", "book")
	journal.name = "JournalButton"
	journal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal.pressed.connect(func() -> void: App.go("journal"))
	row.add_child(journal)
	var offer := Progress.affordable_item(Save.data)
	if not offer.is_empty():
		var tip := UI.label("New: %s is ready to unlock" % str(offer["name"]), 14, Pal.SAND, true)
		tip.name = "UnlockTip"
		_outlined(tip, 5)
		col.add_child(tip)
	col.add_child(UI.spacer(false, Vector2(0, 4)))

	Fx.rise_in(play, 0.05)
	Fx.rise_in(row, 0.12)


func _outlined(l: Label, width: int = 12) -> void:
	l.add_theme_color_override("font_outline_color", Pal.INK)
	l.add_theme_constant_override("outline_size", width)


func on_back() -> bool:
	return false
