extends Bot
## Captures the store-listing screenshots at full device resolution.
##   tools/run_bot.sh bot_store_shots.gd store/screenshots 430x932
## (430x932 has the same aspect ratio as the 1290x2796 output.)

const SIZE := Vector2i(1290, 2796)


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


func run() -> void:
	var vp := App.viewport_size()
	var thumb := Vector2(vp.x * 0.5, vp.y * 0.84)
	await wait_state("HOME")
	await wait(1.6)
	await shot_hires("01_home", SIZE)

	await tap_node("PlayButton")
	await wait_screen("game")
	await tap_node("GoButton")
	var sim: ShadeSim = App.current.get("sim")
	touch_down(thumb)
	touch_move(thumb + Vector2(-40, 0))
	await wait(0.25)
	touch_move(thumb + Vector2(30, -30))
	await wait_until(func() -> bool: return not sim.shaded, 6.0)
	await wait(0.3)
	await shot_hires("02_training", SIZE)
	touch_up(thumb)

	# finish the training street with the auto-player, then keep playing
	App.current.set("autoplay", true)
	await wait_until(func() -> bool: return App.state == "PLAYING" or sim.dead, 30.0)
	await wait_until(func() -> bool: return (sim.streak >= 4 and not sim.shaded and sim.heat > 30.0 and sim.heat < 60.0) or sim.dead, 60.0)
	await shot_hires("03_hop_the_shadows", SIZE)
	await wait_until(func() -> bool: return (sim.meters >= 110 and sim.streak >= 8 and sim.shaded) or sim.dead, 90.0)
	await wait(0.15)
	await shot_hires("04_streak", SIZE)
	expect(not sim.dead, "auto-player alive for the screenshots")

	# let the heat build for the warning shot, then the run ends by heat
	await wait_until(func() -> bool: return (not sim.shaded and sim.heat < 55.0 and _clear_ahead(sim, 190.0)) or sim.dead, 60.0)
	App.current.set("autoplay", false)
	sim.set_input(Vector2.ZERO, false)
	touch_down(thumb)
	touch_move(thumb + Vector2(0, 30))
	await wait_frames(1)
	touch_move(thumb + Vector2(0, 56))
	await wait_until(func() -> bool: return sim.heat >= 88.0 or sim.dead, 8.0)
	await shot_hires("05_too_hot", SIZE)
	await wait_until(func() -> bool: return sim.dead, 8.0)
	touch_up(thumb)
	await wait_screen("results", 10.0)
	await wait(1.0)
	await shot_hires("06_results", SIZE)

	await tap_node("HomeButton")
	await wait_screen("home")
	Save.data["drops"] = maxi(int(Save.data["drops"]), 31)
	await tap_node("MapButton")
	await wait_screen("map")
	await wait(0.6)
	await shot_hires("07_city_map", SIZE)
