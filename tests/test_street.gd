extends TestCase
## PathChunkDirector + FairnessPreview: every authored chunk, both ways round,
## guarantees a viable route (blueprint test T05) and hazards are never hidden.


func _chain_polys(chunk: Dictionary) -> Array:
	var out: Array = []
	for link in chunk["chain"]:
		out.append(chunk["shadows"][int(link)])
	return out


func test_t05_every_chunk_has_a_viable_shaded_route() -> void:
	var t := ShadeFixtures.tuning()
	var max_gap := float(t["max_sun_gap"])
	for variant in ShadeFixtures.all_variants():
		var chunk: Dictionary = variant["chunk"]
		var label := "%s%s" % [variant["id"], " mirrored" if variant["mirrored"] else ""]
		var chain := _chain_polys(chunk)
		ge(float(chain.size()), 3.0, "%s: at least three stationary shadows in the route" % label)
		for s in chain:
			ok(bool(s["static"]), "%s: route shadow %s is stationary (always there)" % [label, s["id"]])
		for i in range(1, chain.size()):
			var gap := ShadeFixtures.polygon_gap(chain[i - 1]["points"], chain[i]["points"])
			le(gap, max_gap, "%s: sun gap %s -> %s is %.0f px" % [label, chain[i - 1]["id"], chain[i]["id"], gap])
			gt((chain[i]["centroid"] as Vector2).y, (chain[i - 1]["centroid"] as Vector2).y, "%s: the route always leads north" % label)
		le((chain[0]["bounds"] as Rect2).position.y, 40.0, "%s: the route starts at the chunk's entrance" % label)
		ge((chain[chain.size() - 1]["bounds"] as Rect2).end.y, float(chunk["d1"]) - 60.0, "%s: and reaches its exit" % label)
	# worst heat a full-speed crossing of the widest allowed gap can add, late in a run
	var worst_gain := max_gap / float(t["run_speed"]) * float(t["heat_rise_cap"])
	lt(worst_gain, 45.0, "the widest sun gap costs %.0f heat at the highest heat rate (always crossable from 50)" % worst_gain)


func test_t05_routes_connect_across_every_chunk_boundary() -> void:
	var t := ShadeFixtures.tuning()
	GameData.ensure_loaded()
	var by_id := {}
	for variant in ShadeFixtures.all_variants():
		by_id["%s|%s" % [variant["id"], variant["mirrored"]]] = variant["chunk"]
	var pairs := 0
	for district in GameData.layouts["districts"]:
		var ids: Array = (district["chunks"] as Array).duplicate()
		ids.append(GameData.layouts["tutorial"])
		for a_id in ids:
			for b_id in district["chunks"]:
				if a_id == b_id:
					continue
				for am in [false, true]:
					for bm in [false, true]:
						var a: Dictionary = by_id["%s|%s" % [a_id, am]]
						var b: Dictionary = by_id["%s|%s" % [b_id, bm]]
						var last: Dictionary = a["shadows"][int((a["chain"] as Array).back())]
						var first: Dictionary = b["shadows"][int(b["chain"][0])]
						var shifted := PackedVector2Array()
						for p in (first["points"] as PackedVector2Array):
							shifted.append(p + Vector2(0, float(a["d1"])))
						var gap := ShadeFixtures.polygon_gap(last["points"], shifted)
						le(gap, float(t["max_sun_gap"]), "%s%s -> %s%s boundary gap %.0f px" % [a_id, "*" if am else "", b_id, "*" if bm else "", gap])
						pairs += 1
	gt(float(pairs), 90.0, "checked %d chunk-to-chunk boundaries" % pairs)


func test_hazards_are_never_hidden_and_never_on_the_route() -> void:
	var t := ShadeFixtures.tuning()
	var r := float(t["runner_radius"])
	var vents := 0
	var carts := 0
	for variant in ShadeFixtures.all_variants():
		var chunk: Dictionary = variant["chunk"]
		var label := "%s%s" % [variant["id"], " mirrored" if variant["mirrored"] else ""]
		var chain := _chain_polys(chunk)
		for h in chunk["hazards"]:
			if str(h["kind"]) == "vent":
				vents += 1
				var p: Vector2 = h["pos"]
				for s in chunk["shadows"]:
					# moving shadows are checked against everywhere they can reach
					var reach := (s["bounds"] as Rect2).grow(float(h["r"]) + 10.0)
					if bool(s["static"]):
						ge(ShadeFixtures.point_gap(p, s["points"]), float(h["r"]) + 10.0, "%s: vent is clear of shadow %s (never hidden in shade)" % [label, s["id"]])
					else:
						no(reach.has_point(p), "%s: vent is outside the sweep of moving shadow %s" % [label, s["id"]])
				for i in range(1, chain.size()):
					var a: Vector2 = chain[i - 1]["centroid"]
					var b: Vector2 = chain[i]["centroid"]
					var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
					ge(d, float(h["r"]) + r + 6.0, "%s: vent is clear of the route %s -> %s (%.0f px)" % [label, chain[i - 1]["id"], chain[i]["id"], d])
				ok(p.x - float(h["r"]) >= float(t["street_x0"]) and p.x + float(h["r"]) <= float(t["street_x1"]), "%s: vent is on the street" % label)
			else:
				carts += 1
				var lane := float(h["d"])
				var half := float(t["lane_half"])
				var before_ok := false
				var after_ok := false
				for s in chain:
					var bounds: Rect2 = s["bounds"]
					no(bounds.position.y < lane + half and bounds.end.y > lane - half, "%s: no route shadow lies inside a cart lane" % label)
					if bounds.end.y <= lane - half and lane - half - bounds.end.y <= float(t["lane_shade_reach"]) and bounds.size.y >= float(t["lane_shade_min_height"]):
						before_ok = true
					if bounds.position.y >= lane + half and bounds.position.y - (lane + half) <= float(t["lane_shade_reach"]):
						after_ok = true
				ok(before_ok, "%s: a tall strip of shade ends right before the lane at %d (room to watch a full cart cycle)" % [label, int(lane)])
				ok(after_ok, "%s: shade starts right after the lane at %d" % [label, int(lane)])
				# watching time available in that shade at a crawl covers a whole cart period
				ge(float(t["lane_shade_min_height"]) / float(t["crawl_speed"]), float(h["period"]), "%s: crawling through the pre-lane shade takes longer than one cart period" % label)
				# the cart is away from any single column for most of each period
				var blocked := (float(t["cart_w"]) + 2.0 * r) / float(h["speed"])
				gt(float(h["period"]) - blocked, 1.5, "%s: each column is free for at least 1.5 s per cart cycle" % label)
		for w in chunk["waters"]:
			for h in chunk["hazards"]:
				if str(h["kind"]) == "vent":
					gt((h["pos"] as Vector2).distance_to(w), float(h["r"]) + float(t["pickup_radius"]) + 4.0, "%s: water is never bait on top of a vent" % label)
				else:
					gt(absf((w as Vector2).y - float(h["d"])), float(t["lane_half"]) + 12.0, "%s: water is never placed in a cart lane" % label)
	gt(float(vents), 6.0, "vents were checked (%d)" % vents)
	gt(float(carts), 6.0, "cart lanes were checked (%d)" % carts)


func test_launch_content_is_all_present() -> void:
	GameData.ensure_loaded()
	eq((GameData.layouts["districts"] as Array).size(), 2, "two street layouts (districts)")
	var kinds := {}
	var hazard_kinds := {}
	var waters := 0
	for id in GameData.layouts["chunks"]:
		var c: Dictionary = GameData.layouts["chunks"][id]
		waters += (c["waters"] as Array).size()
		for s in c["shadows"]:
			kinds[s["kind"]] = true
		for h in c["hazards"]:
			hazard_kinds[h["kind"]] = true
	ok(kinds.has("signal"), "the crossing-signal shadow exists")
	ok(kinds.has("cloud"), "moving cloud shadows exist")
	eq(hazard_kinds.size(), 2, "two obstacle types (vent, cart)")
	gt(float(waters), 8.0, "water pickups are placed")
	var slice: Dictionary = GameData.layouts["chunks"]["p1"]
	var stationary := 0
	var moving := 0
	for s in slice["shadows"]:
		if s.has("move") or s.has("signal"):
			moving += 1
		else:
			stationary += 1
	eq(stationary, 4, "the first plaza has four stationary shadows")
	eq(moving, 2, "and two moving shadows")
	ok((GameData.layouts["chunks"] as Dictionary).has(str(GameData.layouts["tutorial"])), "the tutorial shadow route exists")
	ok((GameData.layouts["chunks"][GameData.layouts["tutorial"]]["hazards"] as Array).is_empty(), "the tutorial route has no hazards")


func test_same_seed_builds_the_same_street_and_never_repeats_a_chunk() -> void:
	var a := GameData.make_director(12, "district_plaza", true)
	var b := GameData.make_director(12, "district_plaza", true)
	var other := GameData.make_director(13, "district_plaza", true)
	var sig_a: PackedStringArray = []
	var sig_b: PackedStringArray = []
	var sig_o: PackedStringArray = []
	for i in 60:
		sig_a.append("%s%s" % [a.chunk(i)["template"], a.chunk(i)["mirrored"]])
		sig_b.append("%s%s" % [b.chunk(59 - i)["template"], b.chunk(59 - i)["mirrored"]])
		sig_o.append("%s%s" % [other.chunk(i)["template"], other.chunk(i)["mirrored"]])
	sig_b.reverse()
	eq(sig_a, sig_b, "same seed, same street (whatever order chunks are asked for)")
	ne(sig_a, sig_o, "different seed, different street")
	eq(str(a.chunk(0)["template"]), str(GameData.layouts["tutorial"]), "a first run starts with the tutorial route")
	for i in range(2, 60):
		ne(str(a.chunk(i)["template"]), str(a.chunk(i - 1)["template"]), "chunk %d does not repeat the one before it" % i)
	near(float(a.chunk(5)["d0"]), float(a.chunk(4)["d1"]), 0.001, "chunks join end to end")
	var harbor := GameData.make_director(12, "district_harbor", false)
	ok(str(harbor.chunk(0)["template"]).begins_with("h"), "the harbour district uses its own chunks")


func test_memory_stays_bounded_on_very_long_runs() -> void:
	var street := GameData.make_director(4, "district_plaza", false)
	for i in 2000:
		street.chunk(i + 2)
		street.prune(i - 2)
	le(float(street.window_size()), 8.0, "only a small window of chunks is kept (%d)" % street.window_size())
	eq(street.first_index(), 1997, "old chunks were dropped")


func test_careful_play_survives_long_runs_on_every_sampled_street() -> void:
	var t := ShadeFixtures.tuning()
	var deaths: PackedStringArray = []
	var peak := 0.0
	for district in ["district_plaza", "district_harbor"]:
		for seed_value in [1, 9, 17, 25, 33]:
			var street := GameData.make_director(seed_value, district, seed_value == 1)
			var sim := ShadeSim.new(t, street, 0)
			var bot := ShadeAutopilot.new(sim)
			for i in 60000:
				if sim.dead or street.chunk_index_at(sim.pos.y) >= 30:
					break
				bot.act()
				sim.step()
				peak = maxf(peak, sim.heat)
			if sim.dead:
				deaths.append("%s seed %d: %s at %d m" % [district, seed_value, sim.death_reason, sim.meters])
	ok(deaths.is_empty(), "the reference player survives 30 chunks (about 1.1 km) on every sampled street. Deaths: %s" % "; ".join(deaths))
	gt(peak, 45.0, "and heat is a real pressure on the way (peak %.0f)" % peak)
	lt(peak, 99.0, "without ever being forced to the limit (peak %.0f)" % peak)
