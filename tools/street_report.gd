extends SceneTree
## Plays every pooled street with the reference auto-player and reports how it went.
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
	for d in deaths:
		print(d)
	peak_heats.sort()
	print("auto-player: %d streets x %d chunks, %d deaths, peak heat median %.0f / max %.0f, avg score %d, %d ms" % [peak_heats.size(), chunks, deaths.size(), peak_heats[peak_heats.size() / 2], peak_heats[peak_heats.size() - 1], total_score / peak_heats.size(), Time.get_ticks_msec() - t0])
	quit(1 if not deaths.is_empty() else 0)
