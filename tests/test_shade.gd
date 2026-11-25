extends TestCase
## ShadowArea, HeatMeter, RunnerMotor and failure rules (blueprint tests T01-T04).


func test_t01_shade_collision_matches_the_visible_shape() -> void:
	# The view draws ShadeDirector.shadow_polygon(); the rules call shadow_contains().
	# Check, point by point, that both describe exactly the same shapes.
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var checked := 0
	var shaded_points := 0
	for variant in ShadeFixtures.all_variants():
		var chunk: Dictionary = variant["chunk"]
		var street := ShadeDirector.synthetic(ShadeFixtures.tuning(), [GameData.layouts["chunks"][variant["id"]]])
		var sim := ShadeSim.new(ShadeFixtures.tuning(), street, 0)
		for time in [0.0, 0.9, 2.31, 4.7, 9.05]:
			var drawn: Array = []
			for s in chunk["shadows"]:
				drawn.append(ShadeDirector.shadow_polygon(s, time))
			for i in 220:
				var p := Vector2(rng.randf_range(0.0, 390.0), rng.randf_range(-20.0, 780.0))
				var visible := false
				for poly in drawn:
					if (poly as PackedVector2Array).size() >= 3 and Geometry2D.is_point_in_polygon(p, poly):
						visible = true
						break
				# the synthetic street is not mirrored, so only compare the un-mirrored variant through the sim
				if not bool(variant["mirrored"]):
					if (not sim.shade_at(p, time).is_empty()) != visible:
						fail("chunk %s t=%.2f: rules and drawing disagree at %s" % [variant["id"], time, p])
						return
				var by_rule := false
				for s in chunk["shadows"]:
					if ShadeDirector.shadow_contains(s, p, time):
						by_rule = true
						break
				if by_rule != visible:
					fail("chunk %s%s t=%.2f: shade test and drawn polygon disagree at %s" % [variant["id"], " (mirrored)" if variant["mirrored"] else "", time, p])
					return
				checked += 1
				if visible:
					shaded_points += 1
	gt(float(checked), 15000.0, "compared %d sample points" % checked)
	gt(float(shaded_points), 2000.0, "a meaningful share of samples were in shade (%d)" % shaded_points)


func test_t02_meter_only_rises_outside_all_shadows() -> void:
	GameData.ensure_loaded()
	var rng := RandomNumberGenerator.new()
	var rises := 0
	var falls := 0
	for seed_value in [3, 11, 27]:
		rng.seed = seed_value
		var street := GameData.make_director(seed_value, "district_plaza" if seed_value % 2 == 1 else "district_harbor", false)
		var sim := ShadeSim.new(ShadeFixtures.tuning(), street, 0)
		for i in 4000:
			if sim.dead:
				break
			if i % 25 == 0:
				sim.set_input(Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)), rng.randf() < 0.8)
			var before := sim.heat
			var waters_before := sim.waters
			sim.step()
			if sim.dead and sim.death_reason != "heat":
				break
			var in_shade := not sim.shade_at(sim.pos, sim.time).is_empty()
			if sim.heat > before + 0.000001:
				rises += 1
				if in_shade:
					fail("heat rose while standing in shade (seed %d tick %d)" % [seed_value, i])
					return
			elif sim.heat < before - 0.000001 and sim.waters == waters_before:
				falls += 1
				if not in_shade:
					fail("heat fell in direct sun without a water pickup (seed %d tick %d)" % [seed_value, i])
					return
			eq(sim.shaded, in_shade, "the shaded flag matches the shade test") if i % 500 == 0 else true
	gt(float(rises), 150.0, "heat rose on %d sunny ticks" % rises)
	gt(float(falls), 150.0, "heat fell on %d shaded ticks" % falls)


func test_t03_water_never_exceeds_max_cooling() -> void:
	var t := ShadeFixtures.tuning()
	var cool := float(t["water_cool"])
	# plenty of heat: one bottle removes exactly water_cool (minus nothing else in the same tick's shade)
	var street := ShadeFixtures.street_with([ShadeFixtures.rect("a", 100, 0, 190, 400)], [[195, 100], [195, 140], [195, 180]])
	var sim := ShadeFixtures.sim_at(street, 195, 60, 80.0)
	sim.step()
	var before := sim.heat
	ShadeFixtures.step_until(sim, func() -> bool: return sim.waters == 1, 400)
	eq(sim.waters, 1, "first bottle collected")
	ge(sim.heat, before - cool - float(t["heat_fall"]) * 2.0, "one bottle cools by at most water_cool (plus normal shade cooling)")
	lt(sim.heat, before, "and it does cool")
	# nearly cold: heat clamps at zero, never negative
	sim.heat = 4.0
	ShadeFixtures.step_until(sim, func() -> bool: return sim.waters == 2, 400)
	eq(sim.waters, 2, "second bottle collected")
	ge(sim.heat, 0.0, "heat never goes below zero")
	near(sim.heat, 0.0, 0.001, "cooling past zero clamps to zero")
	ShadeFixtures.step_until(sim, func() -> bool: return sim.waters == 3, 400)
	ge(sim.heat, 0.0, "still not negative after another bottle")
	eq(ShadeFixtures.count_events(sim, "water"), 3, "three water events for three bottles")
	# a collected bottle is gone: walking the same spot again gives nothing
	var again := ShadeFixtures.sim_at(street, 195, 60, 50.0)
	again._taken = sim._taken.duplicate()
	ShadeFixtures.step_until(again, func() -> bool: return again.pos.y > 260.0, 600)
	eq(again.waters, 0, "bottles are collected once")


func test_t04_entering_shade_at_99_heat_can_save_the_player() -> void:
	var street := ShadeFixtures.street_with([ShadeFixtures.rect("a", 100, 100, 190, 300)])
	var sim := ShadeFixtures.sim_at(street, 195, 98.5, 99.4)
	sim.set_input(Vector2(0, 1), true)
	sim.vel = Vector2(0, float(sim.t["run_speed"]))
	sim.step()  # this step carries the runner over the shadow's edge
	no(sim.dead, "stepping into shade at 99 heat does not kill")
	ok(sim.shaded, "the runner is in shade")
	lt(sim.heat, 99.4, "heat is already falling")
	eq(sim.reliefs, 1, "a close call is recognised (the relief moment)")
	eq(ShadeFixtures.count_events(sim, "relief"), 1, "relief event fires once")
	sim.set_input(Vector2(0, -1), true)  # slow right down to stay in the shade
	for i in 120:
		sim.step()
	ok(sim.shaded, "still in the shade two seconds later")
	no(sim.dead, "and the runner stays alive while shaded")
	lt(sim.heat, 70.0, "heat keeps dropping in the shade")
	# the same run without shade does overheat - and exactly once
	var open := ShadeFixtures.sim_at(ShadeFixtures.street_with([]), 195, 98.5, 99.4)
	ShadeFixtures.step_until(open, func() -> bool: return open.dead, 200)
	ok(open.dead, "with no shade the meter fills")
	eq(open.death_reason, "heat", "the reason is overheating")
	eq(open.game_overs, 1, "one game over")
	for i in 60:
		open.step()
	eq(open.game_overs, 1, "still one game over after more steps")
	eq(ShadeFixtures.count_events(open, "die"), 1, "one die event")


func test_heat_needs_about_two_seconds_of_sun_from_the_start() -> void:
	var t := ShadeFixtures.tuning()
	var sim := ShadeFixtures.sim_at(ShadeFixtures.street_with([]), 195, 0, float(t["heat_start"]))
	var ticks := ShadeFixtures.step_until(sim, func() -> bool: return sim.dead, 2000)
	var secs := float(ticks) * ShadeSim.DT
	ok(secs > 1.5 and secs < 3.5, "a fresh runner lasts %.2f s in open sun (fair warning, real pressure)" % secs)
	eq(ShadeFixtures.count_events(sim, "warn"), 1, "one heat warning before the end")


func test_shadow_hops_streak_and_camping() -> void:
	var t := ShadeFixtures.tuning()
	var street := ShadeFixtures.street_with([
		ShadeFixtures.rect("a", 100, 100, 190, 80), ShadeFixtures.rect("b", 100, 260, 190, 80), ShadeFixtures.rect("c", 100, 420, 190, 900)])
	var sim := ShadeFixtures.sim_at(street, 195, 60, 20.0)
	sim.set_input(Vector2(0, 1), true)
	ShadeFixtures.step_until(sim, func() -> bool: return sim.shaded)
	eq(sim.hops, 1, "entering the first shadow from the sun is a hop")
	eq(sim.streak, 1, "streak 1")
	ShadeFixtures.step_until(sim, func() -> bool: return not sim.shaded)
	ShadeFixtures.step_until(sim, func() -> bool: return sim.shaded)
	eq(sim.hops, 2, "second shadow, second hop")
	eq(sim.streak, 2, "streak 2")
	var score_before := sim.score
	ShadeFixtures.step_until(sim, func() -> bool: return not sim.shaded)
	ShadeFixtures.step_until(sim, func() -> bool: return sim.shaded)
	eq(sim.streak, 3, "streak 3")
	ge(float(sim.score - score_before), float(int(t["score"]["hop"]) * 3), "hop bonus grows with the streak")
	# camping in one shadow for too long drops the streak (keep moving!)
	sim.set_input(Vector2(0, -1), true)
	ShadeFixtures.step_until(sim, func() -> bool: return sim.streak == 0, 600)
	eq(sim.streak, 0, "staying in the same shade past the limit resets the streak")
	eq(sim.best_streak, 3, "best streak is remembered")
	eq(ShadeFixtures.count_events(sim, "streak_lost"), 1, "streak_lost event fires once")
	gt(sim.camp_time, float(t["camp_seconds"]), "camp timer passed the limit")


func test_reentering_the_same_shadow_is_not_a_hop() -> void:
	var street := ShadeFixtures.street_with([ShadeFixtures.rect("a", 100, 100, 100, 900)])
	var sim := ShadeFixtures.sim_at(street, 150, 120, 20.0)
	sim.step()
	eq(sim.hops, 1, "first entry counts")
	sim.set_input(Vector2(1, -1), true)  # step out sideways into the sun...
	ShadeFixtures.step_until(sim, func() -> bool: return not sim.shaded, 300)
	no(sim.shaded, "left the shadow")
	sim.set_input(Vector2(-1, -1), true)  # ...and straight back in
	ShadeFixtures.step_until(sim, func() -> bool: return sim.shaded, 300)
	ok(sim.shaded, "back in the same shadow")
	eq(sim.hops, 1, "weaving in and out of one shadow does not farm hops")


func test_moving_and_signal_shadows_follow_their_timetable() -> void:
	var street := ShadeFixtures.street_with([
		{"id": "m", "kind": "cloud", "rect": [150, 100, 60, 60], "move": {"amp": [100, 0], "period": 4.0}},
		{"id": "s", "kind": "signal", "rect": [150, 300, 60, 60], "signal": {"on": 2.0, "off": 1.0}}])
	var chunk := street.chunk(0)
	var mover: Dictionary = chunk["shadows"][0]
	var sig: Dictionary = chunk["shadows"][1]
	mover["phase"] = 0.0  # start both timetables at zero so the expected times below are exact
	sig["phase"] = 0.0
	near(ShadeDirector.shadow_offset(mover, 1.0).x, 100.0, 0.01, "a quarter period in, the cloud is at full sideways drift")
	near(ShadeDirector.shadow_offset(mover, 3.0).x, -100.0, 0.01, "three quarters in, at the other side")
	ok(ShadeDirector.shadow_contains(mover, Vector2(280, 130), 1.0), "the shade moved with the cloud")
	no(ShadeDirector.shadow_contains(mover, Vector2(180, 130), 1.0), "and left where it used to be")
	ok(ShadeDirector.shadow_active(sig, 0.5), "signal shadow is on at first")
	no(ShadeDirector.shadow_active(sig, 2.5), "then switches off")
	ok(ShadeDirector.shadow_active(sig, 3.2), "and on again, on a fixed cycle")
	near(ShadeDirector.signal_time_left(sig, 1.5), 0.5, 0.001, "the remaining shade time is known (for the countdown pips)")
	eq(ShadeDirector.shadow_polygon(sig, 2.5).size(), 0, "nothing is drawn while it is off")
	no(ShadeDirector.shadow_contains(sig, Vector2(180, 330), 2.5), "and it gives no shade then")
	no(bool(mover["static"]) or bool(sig["static"]), "neither counts as a stationary shadow")


func test_hazards_end_the_run_with_a_reason() -> void:
	var t := ShadeFixtures.tuning()
	var vent_street := ShadeFixtures.street_with([], [], [{"kind": "vent", "pos": [195, 200], "r": 20}])
	var sim := ShadeFixtures.sim_at(vent_street, 195, 150, 10.0)
	sim.set_input(Vector2(0, 1), true)
	ShadeFixtures.step_until(sim, func() -> bool: return sim.dead, 200)
	eq(sim.death_reason, "vent", "walking onto a vent ends the run")
	eq(sim.game_overs, 1, "one game over")
	# a cart only hurts where it actually is
	var cart_street := ShadeFixtures.street_with([], [], [{"kind": "cart", "d": 300, "period": 3.0, "speed": 240, "dir": 1}])
	var lane: Dictionary = cart_street.chunk(0)["hazards"][0]
	var hit_time := 1.0
	var cx := ShadeDirector.cart_x(lane, hit_time, t)
	var hit := ShadeFixtures.sim_at(cart_street, cx, 300, 10.0)
	hit.time = hit_time - ShadeSim.DT
	hit.vel = Vector2.ZERO
	hit.set_input(Vector2(0, -1), true)
	hit.step()
	eq(hit.death_reason, "cart", "standing where the cart is ends the run")
	var safe := ShadeFixtures.sim_at(cart_street, fposmod(cx + 195.0, 334.0) + 28.0, 300, 10.0)
	safe.time = hit_time - ShadeSim.DT
	safe.vel = Vector2.ZERO
	safe.set_input(Vector2(0, -1), true)
	safe.step()
	no(safe.dead, "standing in the same lane away from the cart is safe")
	# the cart keeps a fixed, readable timetable
	near(ShadeDirector.cart_x(lane, 0.4, t), ShadeDirector.cart_x(lane, 0.4 + 3.0, t), 0.001, "the cart repeats exactly every period")
	gt(float(lane["speed"]) * float(lane["period"]), float(t["world_width"]) + float(t["cart_w"]), "the cart leaves the street completely each cycle")


func test_runner_motor_speeds_and_street_bounds() -> void:
	var t := ShadeFixtures.tuning()
	var sim := ShadeFixtures.sim_at(ShadeFixtures.street_with([ShadeFixtures.rect("a", 0, 0, 390, 50000)]), 195, 10, 0.0)
	sim.set_input(Vector2.ZERO, false)
	for i in 60:
		sim.step()
	near(sim.vel.y, float(t["jog_speed"]), 0.5, "hands off: a slow jog")
	sim.set_input(Vector2(0, 1), true)
	for i in 60:
		sim.step()
	near(sim.vel.y, float(t["run_speed"]), 0.5, "drag up: full sprint")
	sim.set_input(Vector2(0, -1), true)
	for i in 60:
		sim.step()
	near(sim.vel.y, float(t["crawl_speed"]), 0.5, "drag down: a crawl, but never a full stop")
	gt(sim.vel.y, 0.0, "the runner always moves forward")
	sim.set_input(Vector2(1, 0), true)
	for i in 240:
		sim.step()
	near(sim.pos.x, float(t["street_x1"]) - float(t["runner_radius"]), 0.01, "cannot leave the street on the right")
	sim.set_input(Vector2(-1, 0), true)
	for i in 240:
		sim.step()
	near(sim.pos.x, float(t["street_x0"]) + float(t["runner_radius"]), 0.01, "nor on the left")
	sim.auto_run = true
	sim.set_input(Vector2.ZERO, false)
	for i in 60:
		sim.step()
	near(sim.vel.y, float(t["run_speed"]), 0.5, "auto-run: sprinting without touching")
	sim.set_input(Vector2(0, -1), true)
	for i in 60:
		sim.step()
	near(sim.vel.y, float(t["crawl_speed"]), 0.5, "auto-run still lets the player slow right down")


func test_score_counts_distance_time_and_cannot_fall() -> void:
	var sim := ShadeFixtures.sim_at(ShadeFixtures.street_with([ShadeFixtures.rect("a", 0, 0, 390, 50000)]), 195, 10, 0.0)
	sim.set_input(Vector2(0, 1), true)
	var last := 0
	for i in 600:
		sim.step()
		if sim.score < last:
			fail("score went down")
			return
		last = sim.score
	near(sim.time, 10.0, 0.02, "ten seconds simulated")
	var meters := int((sim.pos.y - 10.0) / float(sim.t["px_per_meter"]))
	eq(sim.meters, meters, "distance in metres")
	ge(float(sim.score), float(meters + 10), "score includes metres and survival seconds")


func test_same_seed_and_inputs_give_identical_runs() -> void:
	var results: Array[String] = []
	for attempt in 2:
		var street := GameData.make_director(9, "district_harbor", false)
		var sim := ShadeSim.new(ShadeFixtures.tuning(), street, 0)
		var bot := ShadeAutopilot.new(sim)
		for i in 5000:
			if sim.dead:
				break
			bot.act()
			sim.step()
		results.append("%s|%.4f|%d|%d|%d|%d" % [sim.pos, sim.heat, sim.score, sim.hops, sim.waters, sim.tick])
	eq(results[0], results[1], "replaying a seed reproduces the run exactly")


func test_frame_rate_independence_30_vs_60_fps() -> void:
	var outcomes: Array[String] = []
	for fps in [30, 60, 120, 47]:
		var street := GameData.make_director(4, "district_plaza", false)
		var sim := ShadeSim.new(ShadeFixtures.tuning(), street, 0)
		var bot := ShadeAutopilot.new(sim)
		var clock := SimClock.new()
		var ticks := 0
		for frame in int(12.0 * fps):  # twelve seconds of frames
			for step_i in clock.advance(1.0 / float(fps)):
				if ticks < 700:  # compare the same number of fixed steps
					bot.act()
					sim.step()
					ticks += 1
		eq(ticks, 700, "%d fps reaches 700 simulation ticks within 12 s" % fps)
		outcomes.append("%s|%.4f|%d|%d" % [sim.pos, sim.heat, sim.score, sim.hops])
	for i in range(1, outcomes.size()):
		eq(outcomes[i], outcomes[0], "the run is identical whatever the frame rate")
	var clock2 := SimClock.new()
	eq(clock2.advance(3.0), SimClock.MAX_STEPS_PER_FRAME, "a long hitch is capped (no spiral of death)")
	eq(clock2.advance(0.0), 0, "and the backlog is dropped")


func test_a_run_starts_standing_in_shade_and_that_is_not_a_hop() -> void:
	for seed_value in [1, 7, 23]:
		var sim := ShadeSim.new(ShadeFixtures.tuning(), GameData.make_director(seed_value, "district_plaza", false), 0)
		ok(sim.shaded and not sim.shadow_uid.is_empty(), "seed %d: the runner starts in a shadow" % seed_value)
		eq(sim.shade_at(sim.pos, 0.0), sim.shadow_uid, "seed %d: and really is inside it" % seed_value)
		sim.set_input(Vector2(0, -1), true)  # crawl: stay in the starting shadow
		for i in 30:
			sim.step()
		eq(sim.hops, 0, "seed %d: no hop for the starting shadow" % seed_value)
		eq(sim.streak, 0, "seed %d: no streak either" % seed_value)
		eq(ShadeFixtures.count_events(sim, "hop"), 0, "seed %d: and no hop feedback" % seed_value)
		le(sim.heat, float(sim.t["heat_start"]), "seed %d: heat only falls there" % seed_value)


func test_training_revive_puts_the_runner_back_in_the_first_shadow() -> void:
	var t := ShadeFixtures.tuning()
	var sim := ShadeSim.new(t, GameData.make_director(3, "district_plaza", true), 0)
	var start := sim.pos
	sim.set_input(Vector2(1, 1), true)
	ShadeFixtures.step_until(sim, func() -> bool: return not sim.shaded, 600)
	sim.heat = 99.9
	ShadeFixtures.step_until(sim, func() -> bool: return sim.dead, 60)
	ok(sim.dead, "overheats")
	var score := sim.score
	sim.revive(sim.street.first_index())
	no(sim.dead, "revived")
	eq(sim.death_reason, "", "no stale reason")
	eq(sim.pos, start, "back at the starting spot")
	ok(sim.shaded, "standing in shade")
	eq(sim.heat, float(t["heat_start"]), "heat reset")
	eq(sim.streak, 0, "streak reset")
	eq(sim.input, Vector2.ZERO, "no stuck steering")
	eq(sim.score, score, "score kept")
	sim.step()
	no(sim.dead, "and the run goes on")


func test_random_input_stress_keeps_every_invariant() -> void:
	var t := ShadeFixtures.tuning()
	var rng := RandomNumberGenerator.new()
	var total := 0
	var deaths := {}
	var runs := 0
	while total < 40000 and runs < 300:
		runs += 1
		rng.seed = runs * 104729
		var street := GameData.make_director(1 + runs % int(t["seed_pool"]), "district_plaza" if runs % 2 == 0 else "district_harbor", runs % 7 == 0)
		var sim := ShadeSim.new(t, street, 0)
		var bot := ShadeAutopilot.new(sim)
		var chaos_levels: Array[float] = [0.0, 0.15, 0.6]
		var chaos: float = chaos_levels[runs % 3]
		var last_score := 0
		for i in 4000:
			if sim.dead:
				break
			if rng.randf() < chaos:
				sim.set_input(Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)), rng.randf() < 0.85)
			else:
				bot.act()
			sim.step()
			total += 1
			if not (is_finite(sim.pos.x) and is_finite(sim.pos.y) and is_finite(sim.heat)):
				fail("run %d tick %d: non-finite state" % [runs, i])
				return
			if sim.heat < 0.0 or sim.heat > float(t["heat_max"]):
				fail("run %d tick %d: heat %s out of range" % [runs, i, sim.heat])
				return
			if sim.pos.x < float(t["street_x0"]) or sim.pos.x > float(t["street_x1"]):
				fail("run %d tick %d: runner left the street" % [runs, i])
				return
			if sim.score < last_score or sim.streak < 0:
				fail("run %d tick %d: counters went backwards" % [runs, i])
				return
			last_score = sim.score
		if sim.dead:
			deaths[sim.death_reason] = int(deaths.get(sim.death_reason, 0)) + 1
			if sim.game_overs != 1:
				fail("run %d: %d game overs" % [runs, sim.game_overs])
		if sim.events.size() > ShadeSim.MAX_EVENTS or street.window_size() > 8:
			fail("run %d: queues grew without bound" % runs)
	ge(float(total), 40000.0, "stress simulated %d ticks over %d runs" % [total, runs])
	ok(deaths.has("heat"), "overheating was exercised: %s" % JSON.stringify(deaths))
	gt(float(deaths.size()), 1.0, "more than one kind of failure was exercised: %s" % JSON.stringify(deaths))
