extends Screen
## Run summary: says what happened and why, shows only rewards that were
## actually granted, and offers an instant retry.

const HEADINGS := {"heat": "OVERHEATED", "vent": "SCALDED", "cart": "RUN OVER"}
const REASONS := {
	"heat": "Your heat meter reached 100. Shadows and water cool you down.",
	"vent": "You ran into a steam vent. Steer around the red grates.",
	"cart": "A market cart hit you. Wait for the lane to clear.",
}


func _enter() -> void:
	App.set_state("RESULTS")
	var summary: Dictionary = screen_args.get("summary", {})
	var banked: Dictionary = screen_args.get("banked", {})
	var journal: Array = screen_args.get("journal", [])
	var drops := int(banked.get("drops", 0)) if bool(banked.get("banked", false)) else 0
	var new_best := bool(banked.get("new_best", false))
	var assist := bool(summary.get("assist", false))
	var reason_id := str(summary.get("reason", ""))

	add_child(StreetBackdrop.new(Progress.find_item(str(summary.get("district", "district_plaza"))), Progress.equipped_item(Save.data, "shoes"), assist, 0.72))
	var burst := Burst.new()
	add_child(burst)

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	# the summary scrolls if a small screen (or larger text) cannot show all of it; the buttons stay pinned below
	var page := UI.scroll_page(safe, 10.0)
	var col: VBoxContainer = page["body"]
	var actions: VBoxContainer = page["actions"]

	var heading := UI.title(str(HEADINGS.get(reason_id, "RUN ENDED")), 42, Pal.DANGER if not reason_id.is_empty() else Pal.NEUTRAL)
	UI.fit(heading)  # never wider than the screen, whatever the text size
	heading.name = "Heading"
	heading.add_theme_color_override("font_outline_color", Pal.INK)
	heading.add_theme_constant_override("outline_size", 10)
	col.add_child(heading)
	var reason := UI.label(str(REASONS.get(reason_id, "This run was ended early.")), 16, Pal.NEUTRAL, true)
	reason.name = "ReasonLabel"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.add_theme_color_override("font_outline_color", Pal.INK)
	reason.add_theme_constant_override("outline_size", 6)
	col.add_child(reason)

	var card := UI.card(18.0, Draw.alpha(Pal.SURFACE, 0.96))
	card.name = "SummaryCard"
	col.add_child(card)
	var body := UI.vbox(7)
	card.add_child(body)
	body.add_child(UI.label("SCORE" if not assist else "SCORE (PARASOL)", 14, Pal.TEXT_DIM, true))
	var score := UI.title(str(int(summary.get("score", 0))), 54, Pal.NEUTRAL)
	UI.fit(score)  # never wider than the screen, whatever the text size
	score.name = "ScoreValue"
	body.add_child(score)
	if new_best:
		var nb := UI.center(UI.badge("NEW BEST", Pal.SAND, Color("2A2205"), 15))
		nb.name = "NewBestBadge"
		body.add_child(nb)
	else:
		body.add_child(UI.label("Best %d" % int(Save.data["best_score_assist" if assist else "best_score"]), 15, Pal.TEXT_DIM, true))
	body.add_child(_rule())
	var secs := int(summary.get("time", 0))
	body.add_child(_stat("Distance", "%d m" % int(summary.get("meters", 0))))
	body.add_child(_stat("Time survived", "%d:%02d" % [secs / 60, secs % 60]))
	body.add_child(_stat("Best hop streak", str(int(summary.get("best_streak", 0)))))
	body.add_child(_stat("Close calls (90+ heat)", str(int(summary.get("reliefs", 0)))))
	body.add_child(_rule())
	if drops > 0:
		var reward := UI.hbox(8)
		reward.alignment = BoxContainer.ALIGNMENT_CENTER
		reward.name = "RewardRow"
		reward.add_child(StateIcon.new("drop", 26.0))
		reward.add_child(UI.label("+%d drop%s   (wallet %d)" % [drops, "" if drops == 1 else "s", int(Save.data["drops"])], 18, Pal.COOL, true))
		body.add_child(reward)
	else:
		var tip := UI.body("No water collected. Each bottle becomes a drop to spend on the city map.", 15)
		tip.name = "NoRewardTip"
		body.add_child(tip)
	for entry in journal:
		var jrow := UI.hbox(8)
		jrow.alignment = BoxContainer.ALIGNMENT_CENTER
		jrow.name = "JournalRow_" + str(entry["id"])
		jrow.add_child(KitIcon.new("book", Pal.MINT, 22))
		jrow.add_child(UI.label("Journal: %s" % str(entry["title"]), 16, Pal.MINT, true))
		body.add_child(jrow)

	var offer := Progress.affordable_item(Save.data)
	if not offer.is_empty():
		var unlock := UI.button("Unlock %s" % str(offer["name"]), "accent", "map")
		unlock.name = "UnlockButton"
		unlock.pressed.connect(func() -> void: App.go("map"))
		actions.add_child(unlock)

	var retry := UI.button("RETRY", "primary", "retry")
	retry.name = "RetryButton"
	retry.custom_minimum_size.y = 66
	retry.pressed.connect(func() -> void: App.go("game", {}))
	actions.add_child(retry)
	var home := UI.button("Home", "secondary", "home")
	home.name = "HomeButton"
	home.pressed.connect(func() -> void: App.go("home"))
	actions.add_child(home)

	Fx.rise_in(card, 0.05)
	Fx.rise_in(retry, 0.15)
	if new_best:
		Audio.play("new_best")
		burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.4), [Pal.SAND, Pal.COOL, Pal.NEUTRAL], 46)
	elif not journal.is_empty():
		Audio.play("streak")


func _stat(label_text: String, value: String) -> HBoxContainer:
	var row := UI.hbox(8)
	var l := UI.label(label_text, 16, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(UI.label(value, 17, Pal.NEUTRAL, true, HORIZONTAL_ALIGNMENT_RIGHT))
	return row


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Draw.alpha(Pal.NEUTRAL, 0.12)
	r.custom_minimum_size = Vector2(0, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func on_back() -> bool:
	App.go("home")
	return true
