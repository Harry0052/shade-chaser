extends SceneTree
## Plays every pooled street with the reference auto-player and reports how it
## went; a full sweep is written to docs/street_report.txt. Exit status is
## non-zero if the auto-player dies anywhere.
##   godot --headless --path . --script res://tools/street_report.gd -- --chunks=40


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	GameData.load_all()
	var chunks := 40
	var seeds := int(GameData.tuning["seed_pool"])
	var cool_to := 35.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chunks="):
			chunks = int(a.trim_prefix("--chunks="))
		elif a.begins_with("--seeds="):
			seeds = int(a.trim_prefix("--seeds="))
		elif a.begins_with("--cool="):
			cool_to = float(a.trim_prefix("--cool="))
	var t := GameData.tuning
	var deaths: Array[String] = []
	var peak_heats: Array[float] = []
	var t0 := Time.get_ticks_msec()
	var total_score := 0
	for entry in GameData.layouts["districts"]:
		for seed_value in range(1, seeds + 1):
			var street := GameData.make_director(seed_value, str(entry["id"]), false)
			var sim := ShadeSim.new(t, street, 0)
			var bot := ShadeAutopilot.new(sim)
			bot.cool_to = cool_to
			var peak := 0.0
			for i in 200000:
				if sim.dead or street.chunk_index_at(sim.pos.y) >= chunks:
					break
				bot.act()
				sim.step()
				peak = maxf(peak, sim.heat)
			peak_heats.append(peak)
			total_score += sim.score
			if sim.dead:
				var c := street.chunk(street.chunk_index_at(sim.pos.y))
				deaths.append("%s seed %2d: died (%s) at %d m in chunk %d [%s%s] heat %.0f time %.0fs" % [entry["id"], seed_value, sim.death_reason, sim.meters, c["i"], c["template"], " mirrored" if c["mirrored"] else "", sim.heat, sim.time])
	peak_heats.sort()
	var lines: PackedStringArray = [
		"Shade Chaser - street survivability sweep",
		"%s, %s" % [Engine.get_version_info()["string"], Time.get_datetime_string_from_system(true)],
		"Every pooled street (%d seeds x %d districts) is played for %d chunks (%d m) by the reference auto-player," % [seeds, (GameData.layouts["districts"] as Array).size(), chunks, int(chunks * 760.0 / float(t["px_per_meter"]))],
		"which only uses each chunk's guaranteed chain of stationary shadows and waits for carts.",
		"",
	]
	for d in deaths:
		lines.append(d)
	lines.append("STREETS: %d played, %d deaths, peak heat median %.0f / max %.0f (limit 100), average score %d, %d s" % [peak_heats.size(), deaths.size(), peak_heats[peak_heats.size() / 2], peak_heats[peak_heats.size() - 1], total_score / peak_heats.size(), (Time.get_ticks_msec() - t0) / 1000])
	for l in lines:
		print(l)
	if chunks >= 40 and seeds >= int(GameData.tuning["seed_pool"]):  # only a full sweep replaces the stored report
		var f := FileAccess.open("res://docs/street_report.txt", FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(lines) + "\n")
			f.close()
	quit(1 if not deaths.is_empty() else 0)
