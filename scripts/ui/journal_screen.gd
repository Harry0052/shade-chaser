extends Screen
## Route journal: long-term goals with real progress read from the save file.


func _enter() -> void:
	App.set_state("HOME")
	add_child(StreetBackdrop.new(Progress.equipped_item(Save.data, "district"), Progress.equipped_item(Save.data, "shoes"), Progress.assist_on(Save.data), 0.8))

	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)

	var entries := Progress.journal_entries()
	var done := 0
	for entry in entries:
		if Progress.journal_done(Save.data, entry):
			done += 1

	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home"))
	header.add_child(back)
	var title := UI.title("Journal", 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var count := UI.label("%d/%d" % [done, entries.size()], 20, Pal.MINT, true, HORIZONTAL_ALIGNMENT_RIGHT)
	count.name = "JournalCount"
	count.custom_minimum_size.x = 52
	header.add_child(count)

	var list := UI.vbox(10)
	list.name = "JournalList"
	col.add_child(UI.scroll(list))
	for entry in entries:
		list.add_child(_card(entry))
	list.add_child(UI.label("Entries fill in as you play. Nothing here can be bought.", 13, Pal.TEXT_DIM))
	# anything completed outside a run (for example on first opening) is now seen
	if not Progress.take_new_journal(Save.data).is_empty():
		Save.commit()


func _card(entry: Dictionary) -> Control:
	var complete := Progress.journal_done(Save.data, entry)
	var goal := int(entry["goal"])
	var have := mini(goal, Progress.stat_value(Save.data, str(entry["stat"])))
	var card := UI.card(12.0, Pal.SURFACE_ALT if complete else Pal.SURFACE, false)
	card.name = "Entry_" + str(entry["id"])
	var row := UI.hbox(12)
	card.add_child(row)
	var icon := KitIcon.new("check" if complete else "flag", Pal.MINT if complete else Pal.TEXT_DIM, 30)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var info := UI.vbox(3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	info.add_child(UI.label(str(entry["title"]), 18, Pal.NEUTRAL, true, HORIZONTAL_ALIGNMENT_LEFT))
	var text := UI.label(str(entry["text"]), 14, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(text)
	if complete:
		var state := UI.label("Done", 14, Pal.MINT, true, HORIZONTAL_ALIGNMENT_LEFT)
		state.name = "State"
		info.add_child(state)
	else:
		var prog := UI.hbox(8)
		var bar := KitBar.new(float(have) / float(maxi(1, goal)), Pal.SAND, 10.0)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prog.add_child(bar)
		var state2 := UI.label("%d / %d" % [have, goal], 14, Pal.SAND, true, HORIZONTAL_ALIGNMENT_RIGHT)
		state2.name = "State"
		prog.add_child(state2)
		info.add_child(prog)
	return card


func on_back() -> bool:
	App.go("home")
	return true
