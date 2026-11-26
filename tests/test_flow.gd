extends TestCase
## Boots the real main scene headless and walks the whole screen flow:
## BOOT -> HOME -> TUTORIAL -> PLAYING -> PAUSED -> PLAYING -> RESULTS -> PLAYING -> HOME.
## Checks that transitions are idempotent, pause really freezes the run, the
## tutorial never ends in a game over, and a real game over reaches the result
## screen (and the bank) exactly once.


func _wait(cond: Callable, max_frames: int = 1800) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await tree.process_frame
	return bool(cond.call())


func test_full_screen_flow_and_state_machine() -> void:
	Save.path_override = temp_path("flow")
	App.reset_for_tests()
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	add(main)
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "boots to HOME")
	eq(App.screen_name, "home", "home screen is showing")
	ok(App.state_log.has("BOOT>HOME"), "BOOT>HOME transition recorded")

	# settings persist
	Save.set_setting("reduced_motion", true)
	Save.set_setting("sfx", 0.25)
	Save.set_setting("auto_run", true)
	ok(Save.flush(), "settings flushed to disk")
	var reread := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	reread.load_data()
	eq(bool(reread.data["settings"]["reduced_motion"]), true, "reduced-motion setting survives a reload")
	near(float(reread.data["settings"]["sfx"]), 0.25, 0.001, "volume setting survives a reload")
	eq(bool(reread.data["settings"]["auto_run"]), true, "auto-run setting survives a reload")
	Save.set_setting("reduced_motion", false)
	Save.set_setting("auto_run", false)

	# first run: shadow training, where failing is never a game over
	var navs := App.nav_count
	App.go("game", {})
	App.go("game", {})
	App.go("home")
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "game screen loaded")
	eq(App.nav_count, navs + 1, "repeated go() calls during a transition are ignored")
	eq(App.state, "TUTORIAL", "a first run starts in TUTORIAL")
	var sim: ShadeSim = App.current.get("sim")
	ok(sim != null and not sim.dead and sim.shaded, "a live simulation is waiting in the shade")
	var before := sim.tick
	await frames(30)
	eq(sim.tick, before, "the run does not start under the onboarding card")
	ok(App.top_modal() != null, "the onboarding card is showing")
	App.top_modal().close("go")
	ok(await _wait(func() -> bool: return sim.tick > 20), "closing the card starts the run")
	lt(sim.heat_scale, 1.0, "heat builds more slowly during training")
	ok(await _wait(func() -> bool: return not sim.shaded, 600), "the runner jogs out into the sun")
	sim.heat = 99.9
	ok(await _wait(func() -> bool: return sim.dead, 30), "overheating during training...")
	ok(await _wait(func() -> bool: return not sim.dead, 300), "...puts the runner back in the first shadow")
	eq(App.state, "TUTORIAL", "still TUTORIAL: no game over while learning")
	eq(App.screen_name, "game", "still on the game screen")
	eq(int(Save.data["total_runs"]), 0, "nothing was banked")
	ok(sim.shaded and sim.heat <= float(sim.t["heat_start"]), "cool and in the shade again")
	App.current.set("autoplay", true)
	ok(await _wait(func() -> bool: return App.state == "PLAYING", 2400), "finishing the training street hands over to PLAYING")
	ok(bool(Save.data["tutorial_complete"]), "tutorial completion is recorded")
	eq(sim.heat_scale, 1.0, "heat is back to its normal rate")
	App.current.set("autoplay", false)
	sim.set_input(Vector2.ZERO, false)

	# pause freezes the run; pausing twice shows one menu; resume continues
	App.pause()
	App.pause()
	eq(App.state, "PAUSED", "pause() enters PAUSED")
	eq(App.modal_count(), 1, "pausing twice opens only one pause menu")
	ok(tree.paused, "the scene tree is paused")
	var frozen := sim.tick
	var frozen_heat := sim.heat
	await frames(40)
	eq(sim.tick, frozen, "no simulation ticks while paused")
	eq(sim.heat, frozen_heat, "heat does not change while paused")
	App.resume()
	App.resume()
	ok(await _wait(func() -> bool: return App.state == "PLAYING" and not tree.paused), "resume() returns to PLAYING")
	ok(await _wait(func() -> bool: return sim.tick > frozen), "the simulation runs again")

	# back button: pause, then resume
	App.handle_back()
	eq(App.state, "PAUSED", "back pauses during play")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.state == "PLAYING"), "back again resumes")

	# backgrounding the app pauses and saves
	App.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	eq(App.state, "PAUSED", "app-pause notification pauses the run")
	App.resume()
	await _wait(func() -> bool: return App.state == "PLAYING")

	# game over: exactly one trip to the result screen, reward banked once
	var waters := sim.waters
	var overs := sim.game_overs  # the training fall above counted once
	ok(await _wait(func() -> bool: return sim.dead, 3600), "with no steering the runner does not last")
	ok(await _wait(func() -> bool: return App.screen_name == "results" and not App.transitioning, 600), "the result screen appears")
	eq(App.state, "RESULTS", "state is RESULTS")
	eq(App.state_log.count("PLAYING>RESULTS"), 1, "exactly one PLAYING>RESULTS transition")
	eq(sim.game_overs, overs + 1, "exactly one game over for this fall")
	eq(int(Save.data["total_runs"]), 1, "the run was banked once")
	var on_disk := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	on_disk.load_data()
	eq(int(on_disk.data["total_runs"]), 1, "and the finished run is already in the save file on disk: closing the app on the result screen loses nothing")
	eq(int(Save.data["drops"]), waters, "each bottle became exactly one drop")
	ok((Save.data["journal_seen"] as Array).has("j_first_run"), "the first journal entry was recorded")
	no(bool(Save.data["session"]["active"]), "no session is left open after a finished run")

	# retry: a clean new run, no tutorial this time
	App.go("game", {})
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "retry loads the game")
	var sim2: ShadeSim = App.current.get("sim")
	ok(sim2 != sim, "retry creates a new simulation")
	eq(sim2.streak, 0, "retry: streak reset")
	eq(App.state, "PLAYING", "retry: straight into PLAYING")
	ok(await _wait(func() -> bool: return sim2.tick > 5), "retry: the run is live")

	# leaving from pause
	App.pause()
	App.current.call("leave_to_home")
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "leaving from pause reaches home")
	eq(App.state, "HOME", "state is HOME")
	no(tree.paused, "the tree is unpaused after leaving")
	eq(App.modal_count(), 0, "no dialog is left open")
	eq(Engine.time_scale, 1.0, "time scale is normal")

	# the other screens open and return
	for screen in ["map", "journal"]:
		App.go(screen)
		ok(await _wait(func() -> bool: return App.screen_name == screen and not App.transitioning), "%s screen opens" % screen)
		App.handle_back()
		ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "back from %s returns home" % screen)

	App.reset_for_tests()
	Save.store.delete_files()
