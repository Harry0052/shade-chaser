extends Bot
## End-to-end play-test: drives the real game with real touch events through
## every screen and captures screenshots as evidence.
##   tools/run_bot.sh bot_smoke.gd /tmp/shots 390x844

const STICK := 56.0

var _thumb: Vector2 = Vector2.ZERO


func _game() -> Node:
	return App.current


func _sim() -> ShadeSim:
	return App.current.get("sim")


func _view() -> StreetView:
	return App.current.get("view")


## Steers with a real drag: holds the stick towards world x `target_x` with
## `forward` in [-1, 1], until `done` returns true (or the timeout passes).
func _steer_until(target_x: float, forward: float, done: Callable, timeout: float = 8.0) -> bool:
	var sim := _sim()
	var frames := int(timeout * 60.0)
	for i in frames:
		if done.call() or sim.dead:
			break
		var sx := clampf((target_x - sim.pos.x) / 30.0, -1.0, 1.0)
		touch_move(_thumb + Vector2(sx * STICK, -forward * STICK))
		await wait_frames(1)
	return done.call()


## G1 evidence: the shade the player SEES is the shade the rules USE. Samples
## the rendered frame on a grid and compares each pixel's class (sun-bleached
## ground vs teal shade) with ShadeSim.shade_at() for that world position.
func _check_rendered_shade(label: String) -> void:
	var game := _game()
	var sim := _sim()
	var view := _view()
	game.set_process(false)  # freeze so the frame and the rules are the same instant
	await wait_frames(80)    # and let score pop-ups, banners and particles fade out
	var img := get_viewport().get_texture().get_image()
	var xf := get_viewport().get_final_transform()
	var vp := App.viewport_size()
	var district: Dictionary = view.district
	var grounds: Array[Color] = [Pal.hex(district["ground"]), Pal.hex(district["ground_alt"]), Pal.hex(district["line"])]
	var sun: Array[Color] = []
	var shade: Array[Color] = [Pal.SHADE]
	for g in grounds:
		sun.append(g)
		var awning := g.lerp(Pal.SHADE, 0.88)
		var cloud := g.lerp(Pal.SHADE, 0.62)
		shade.append_array([awning, cloud, cloud.lerp(Pal.SHADE, 0.3), awning.lerp(Pal.SHADE, 0.62)])
	var range_d := view.visible_range()
	var x0 := float(sim.t["street_x0"]) + 6.0
	var x1 := float(sim.t["street_x1"]) - 6.0
	var total := 0
	var seen_shade := 0
	var seen_sun := 0
	var skipped := 0
	var wrong := 0
	var first_wrong := ""
	var d := range_d.x + 50.0
	while d < range_d.y - 50.0:
		var x := x0
		while x <= x1:
			var p := Vector2(x, d)
			x += 13.0
			var screen := view.world_to_screen(p)
			if screen.y < 215.0 or screen.y > vp.y - 30.0 or screen.x < 4.0 or screen.x > vp.x - 4.0:
				continue  # under the HUD or off screen
			if p.distance_to(sim.pos) < 46.0 or _near_object(sim, p):
				continue
			# skip the 5 px next to any shade edge (anti-aliasing / sub-pixel camera)
			var here := not sim.shade_at(p, sim.time).is_empty()
			var edge := false
			for off in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5)]:
				if (not sim.shade_at(p + off, sim.time).is_empty()) != here:
					edge = true
			if edge:
				continue
			var px := xf * screen
			if px.x < 0.0 or px.y < 0.0 or px.x >= float(img.get_width()) or px.y >= float(img.get_height()):
				continue
			var c := img.get_pixel(int(px.x), int(px.y))
			var best_sun := 9.0
			var best_shade := 9.0
			for s in sun:
				best_sun = minf(best_sun, _dist(c, s))
			for s in shade:
				best_shade = minf(best_shade, _dist(c, s))
			total += 1
			if minf(best_sun, best_shade) > 0.085:
				skipped += 1  # decoration (awning stripes, tree canopy, footprints...)
				continue
			var looks_shaded := best_shade < best_sun
			if looks_shaded:
				seen_shade += 1
			else:
				seen_sun += 1
			if looks_shaded != here:
				wrong += 1
				if first_wrong.is_empty():
					first_wrong = "world (%d, %d): looks %s, rules say %s" % [int(p.x), int(p.y), "shaded" if looks_shaded else "sunlit", "shade" if here else "sun"]
		d += 17.0
	game.set_process(true)
	expect(seen_shade >= 15 and seen_sun >= 40, "%s: enough of both classes sampled (%d shade, %d sun, %d decor of %d)" % [label, seen_shade, seen_sun, skipped, total])
	expect(wrong == 0, "%s: every sampled pixel agrees with the shade rules (%d mismatches%s)" % [label, wrong, "" if first_wrong.is_empty() else "; " + first_wrong])


## True if no hazard and no shade lies in the next `reach` px straight ahead.
func _clear_ahead(sim: ShadeSim, reach: float) -> bool:
	var i := sim.street.chunk_index_at(sim.pos.y)
	for j in range(i, i + 2):
		for h in sim.street.chunk(j)["hazards"]:
			var hd: float = float((h["pos"] as Vector2).y) if str(h["kind"]) == "vent" else float(h["d"])
			if hd > sim.pos.y - 40.0 and hd < sim.pos.y + reach + 60.0:
				return false
	var step_d := 0.0
	while step_d <= reach:
		if not sim.shade_at(sim.pos + Vector2(0.0, step_d), sim.time + step_d / 28.0).is_empty():
			return false
		step_d += 10.0
	return true


func _dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _near_object(sim: ShadeSim, p: Vector2) -> bool:
	var i := sim.street.chunk_index_at(p.y)
	for j in range(maxi(sim.street.first_index(), i - 1), i + 2):
		var c := sim.street.chunk(j)
		for w in c["waters"]:
			if (w as Vector2).distance_to(p) < 34.0:
				return true
		for h in c["hazards"]:
			if str(h["kind"]) == "vent":
				if (h["pos"] as Vector2).distance_to(p) < float(h["r"]) + 34.0:
					return true
			elif absf(float(h["d"]) - p.y) < float(sim.t["lane_half"]) + 8.0:
				return true
		for s in c["shadows"]:
			var kind := str(s["kind"])
			var b: Rect2 = (s["bounds"] as Rect2).grow(4.0)
			if kind == "signal" and b.grow(22.0).has_point(p):
				return true  # slats, pips and the switch-off flash
			if kind == "awning" and p.x > b.position.x and p.x < b.end.x and p.y > b.position.y - 4.0 and p.y < b.position.y + 16.0:
				return true  # the striped canopy edge
			if kind == "tree" and b.has_point(p):
				return true  # the canopy is drawn on top of its own shade
	return false


func run() -> void:
	var vp := App.viewport_size()
	_thumb = Vector2(vp.x * 0.5, vp.y * 0.82)

	await wait_state("HOME")
	if App.args.has("large-text"):  # accessibility pass: run the whole scenario with larger text
		Save.set_setting("large_text", true)
		UI.text_scale = 1.15
		App.go("home")
		await wait(0.5)
	step("home screen")
	await wait_state("HOME")
	await wait(0.6)
	audit_layout()
	expect(find("PlayButton") != null, "home shows a PLAY button")
	expect(find("NewRunButton") == null, "no 'New run' on a fresh save")
	await shot("home")

	step("settings from home")
	await tap_node("SettingsButton")
	await wait_for("SettingsModal")
	await wait(0.4)
	audit_layout()
	await shot("settings")
	await tap_node("ReducedMotionToggle")
	expect(bool(Save.setting("reduced_motion")), "reduce-motion toggle switches on")
	await tap_node("ReducedMotionToggle")
	expect(not bool(Save.setting("reduced_motion")), "and off again")
	expect(find("AutoRunToggle") != null, "settings offer the auto-run toggle")
	var slider := await wait_for("SfxSlider")
	if slider != null:
		var r := slider.get_global_rect()
		await drag(Vector2(r.position.x + r.size.x * 0.9, r.get_center().y), Vector2(r.position.x + r.size.x * 0.3, r.get_center().y), 0.2)
		expect(float(Save.setting("sfx")) < 0.6, "dragging the SFX slider lowers the volume (now %.2f)" % float(Save.setting("sfx")))
	await tap_node("DoneButton")
	await wait(0.3)
	expect(App.modal_count() == 0, "settings closed")

	step("first run: onboarding card")
	await tap_node("PlayButton")
	await wait_screen("game")
	expect(App.state == "TUTORIAL", "first run starts in TUTORIAL state")
	await wait_for("IntroModal")
	await wait(0.3)
	audit_layout()
	await shot("onboarding")
	var sim := _sim()
	var frozen := sim.tick
	await wait(0.3)
	expect(sim.tick == frozen, "the run waits while the onboarding card is open")
	await tap_node("GoButton")
	await wait(0.4)

	step("shadow training: steer with a real drag")
	expect(sim.shaded and sim.heat <= float(sim.t["heat_start"]), "the run starts safely in shade")
	await shot("tutorial_start")
	touch_down(_thumb)
	await wait_frames(2)
	expect(sim.touching and sim.input == Vector2.ZERO, "a resting thumb does not steer (dead zone)")
	var x_before := sim.pos.x
	touch_move(_thumb + Vector2(-40, 0))
	await wait_frames(12)
	expect(sim.input.x < -0.5 and sim.pos.x < x_before - 10.0, "dragging left steers left (x %.0f -> %.0f)" % [x_before, sim.pos.x])
	x_before = sim.pos.x
	touch_move(_thumb + Vector2(40, 0))
	await wait_frames(26)
	expect(sim.input.x > 0.5 and sim.pos.x > x_before + 10.0, "dragging right steers right")
	await shot("tutorial_steering")

	step("shadow training: sun heats, shade cools, each new shadow is a hop")
	expect(await _steer_until(150.0, 0.0, func() -> bool: return not sim.shaded, 6.0), "the runner leaves the first shadow")
	var heat_out := sim.heat
	await wait_frames(20)
	expect(sim.heat > heat_out + 3.0, "heat rises in the sun (%.1f -> %.1f)" % [heat_out, sim.heat])
	await shot("tutorial_in_sun")
	expect(await _steer_until(150.0, 0.6, func() -> bool: return sim.shaded, 6.0), "reaches the second shadow")
	expect(sim.hops == 1 and sim.streak == 1, "entering a new shadow counts one hop (the starting shadow is not a hop)")
	var heat_in := sim.heat
	await _steer_until(150.0, -1.0, func() -> bool: return sim.heat < heat_in - 8.0, 4.0)
	expect(sim.heat < heat_in - 8.0 and sim.shaded, "heat falls in the shade (%.1f -> %.1f)" % [heat_in, sim.heat])
	expect(sim.vel.y < 60.0, "pulling down slows the runner to a crawl (%.0f px/s)" % sim.vel.y)
	await shot("tutorial_in_shade")
	expect(await _steer_until(250.0, 1.0, func() -> bool: return sim.waters >= 1, 6.0), "collects the water bottle")
	expect(sim.vel.y > 150.0, "pushing up sprints (%.0f px/s)" % sim.vel.y)
	expect(await _steer_until(255.0, 0.5, func() -> bool: return sim.hops >= 2, 6.0), "hops into the third shadow")
	await _check_rendered_shade("tutorial street")
	expect(await _steer_until(255.0, 1.0, func() -> bool: return App.state == "PLAYING", 8.0), "training hands over to PLAYING")
	expect(bool(Save.data["tutorial_complete"]), "tutorial completion is saved")
	touch_up(_thumb)
	await wait_frames(20)
	expect(not sim.touching and absf(sim.vel.y - float(sim.t["jog_speed"])) < 12.0, "lifting the thumb keeps a slow jog (%.0f px/s)" % sim.vel.y)
	await shot("tutorial_done")

	step("auto-player takes over for a longer run")
	_game().set("autoplay", true)
	expect(await wait_until(func() -> bool: return sim.meters >= 55 or sim.dead, 60.0), "auto-player passes 55 m")
	await wait_until(func() -> bool: return (not sim.shaded and sim.heat < 55.0) or sim.dead, 10.0)
	await shot("gameplay_1")
	await _check_rendered_shade("street A")
	expect(await wait_until(func() -> bool: return sim.meters >= 110 or sim.dead, 60.0), "auto-player passes 110 m")
	await wait_until(func() -> bool: return (sim.shaded and sim.heat < 55.0) or sim.dead, 10.0)
	await shot("gameplay_2")
	await _check_rendered_shade("street B")
	expect(not sim.dead, "auto-player is still alive")
	expect(sim.hops >= 6 and sim.score > 100, "hops and score are adding up (%d hops, score %d)" % [sim.hops, sim.score])

	step("pause freezes the run; resume continues")
	await tap_node("PauseButton")
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "pause button pauses")
	var frozen_tick := sim.tick
	var frozen_pos := sim.pos
	var frozen_heat := sim.heat
	await wait(1.0)
	expect(sim.tick == frozen_tick and sim.pos == frozen_pos and sim.heat == frozen_heat, "runner, heat and timers are frozen while paused")
	audit_layout()
	await shot("paused")
	await tap_node("ResumeButton")
	expect(await wait_until(func() -> bool: return App.state == "PLAYING", 2.0), "resume returns to PLAYING")
	await wait(0.3)
	expect(sim.tick > frozen_tick, "simulation runs again after resume")

	step("back button pauses and resumes")
	App.handle_back()
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "back pauses during play")
	App.handle_back()
	expect(await wait_until(func() -> bool: return App.state == "PLAYING", 2.0), "back again resumes")

	step("app sent to background auto-pauses")
	await wait(0.4)
	App.notification(NOTIFICATION_APPLICATION_PAUSED)
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "backgrounding the app pauses the run")
	expect(Save.flush(), "save is flushed on background")

	step("save & go home keeps the run resumable")
	var meters_left := sim.meters
	var waters_left := sim.waters
	await tap_node("PauseHomeButton")
	await wait_screen("home")
	await wait(0.4)
	expect(find("NewRunButton") != null, "home offers CONTINUE RUN + New run")
	await shot("home_continue")
	await tap_node("PlayButton")
	await wait_screen("game")
	sim = _sim()
	expect(sim.meters >= meters_left - 40 and sim.meters > 30, "run resumed near where it stopped (%d m, was %d m)" % [sim.meters, meters_left])
	expect(sim.waters == waters_left, "collected water carried over (%d)" % sim.waters)
	expect(App.state == "PLAYING" and sim.shaded, "resumed straight into PLAYING, standing in shade")
	await wait(0.5)
	await shot("resumed")

	step("game over by heat -> results")
	_game().set("autoplay", true)  # let the reference player find a stretch of open sun with nothing in the way
	expect(await wait_until(func() -> bool: return (not sim.shaded and sim.heat < 60.0 and _clear_ahead(sim, 190.0)) or sim.dead, 40.0), "finds open sun")
	_game().set("autoplay", false)
	sim.set_input(Vector2.ZERO, false)
	touch_down(_thumb)
	touch_move(_thumb + Vector2(0, 30))
	await wait_frames(1)
	touch_move(_thumb + Vector2(0, STICK))  # pull down: crawl in the open sun
	expect(await wait_until(func() -> bool: return sim.heat >= 80.0 or sim.dead, 6.0), "heat climbs past 80 in the sun")
	await wait_frames(4)
	await shot("heat_warning")
	expect(await wait_until(func() -> bool: return sim.dead, 6.0), "heat reaches 100: game over")
	touch_up(_thumb)
	expect(sim.death_reason == "heat" and sim.game_overs == 1, "exactly one game over, by heat")
	var waters := sim.waters
	var score_before := sim.score
	await wait_screen("results", 8.0)
	await wait(0.6)
	expect(App.state == "RESULTS", "state is RESULTS")
	audit_layout()
	expect(find("ReasonLabel") != null, "results explain why the run ended")
	expect(int(Save.data["best_score"]) >= score_before, "best score was banked (%d)" % int(Save.data["best_score"]))
	expect(int(Save.data["drops"]) == waters, "each bottle became exactly one drop (%d)" % waters)
	expect((find("RewardRow") != null) == (waters > 0), "the reward row appears only when drops were earned")
	expect(find("JournalRow_j_first_run") != null, "the first journal entry is announced")
	await shot("results")

	step("retry is instant")
	await tap_node("RetryButton")
	await wait_screen("game")
	sim = _sim()
	expect(sim.score < 30 and sim.meters < 5 and sim.shaded, "retry starts a clean run in the shade")
	expect(App.state == "PLAYING", "no tutorial the second time")

	step("pause menu: starting a new run asks first, then really restarts")
	_game().set("autoplay", true)
	await wait_until(func() -> bool: return sim.meters >= 20 or sim.dead, 30.0)
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseNewRunButton")
	await wait_for("ConfirmModal")
	await shot("confirm_new_run")
	await tap_node("NoButton")
	await wait(0.3)
	expect(App.state == "PAUSED" and _sim() == sim, "'Keep playing' leaves the run untouched")
	await tap_node("PauseNewRunButton")
	await wait_for("ConfirmModal")
	await tap_node("YesButton")
	expect(await wait_until(func() -> bool: return App.state == "PLAYING" and _sim() != sim and not App.transitioning, 4.0), "confirming starts a fresh run")
	sim = _sim()
	expect(sim.meters < 5 and sim.score < 30, "the new run starts from the beginning")
	await wait(0.4)
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseHomeButton")
	await wait_screen("home")

	step("city map: unlock, select, locked items explain themselves")
	Save.data["drops"] = maxi(int(Save.data["drops"]), 31)  # enough for two unlocks, to exercise the purchase path
	var drops := int(Save.data["drops"])
	await tap_node("MapButton")
	await wait_screen("map")
	await wait(0.4)
	audit_layout()
	await shot("map")
	await tap_node("Action_shoes_coral")
	await wait_for("ConfirmModal")
	await wait(0.3)
	await shot("map_confirm")
	await tap_node("YesButton")
	await wait(0.6)
	expect(Progress.owns(Save.data, "shoes_coral"), "purchase unlocked the shoes")
	expect(int(Save.data["drops"]) == drops - 12, "and cost exactly 12 drops")
	expect(str(Save.data["equipped"]["shoes"]) == "shoes_coral", "the new shoes are selected")
	await shot("map_bought")
	if drops - 12 < 30:
		var action := await wait_for("Action_district_harbor")
		if action != null:
			var scroller := action.get_parent()
			while scroller != null and not (scroller is ScrollContainer):
				scroller = scroller.get_parent()
			if scroller != null:
				(scroller as ScrollContainer).ensure_control_visible(action)
				await wait(0.3)
		await tap_node("Action_district_harbor")  # still locked: explains what is missing
		await wait(0.4)
		expect(not Progress.owns(Save.data, "district_harbor"), "a locked district cannot be taken for free")
	await tap_node("BackButton")
	await wait_screen("home")

	step("journal shows real progress")
	await tap_node("JournalButton")
	await wait_screen("journal")
	await wait(0.4)
	audit_layout()
	var count := find("JournalCount") as Label
	expect(count != null and not count.text.begins_with("0/"), "journal counts completed entries (%s)" % (count.text if count != null else "?"))
	await shot("journal")
	App.handle_back()
	await wait_screen("home")
	await wait(0.3)
	await shot("home_end")
