extends TestCase
## Banked water drops, unlocks, the route journal and session resume.
## Rewards are granted exactly once and survive an app restart.


func _fresh() -> Dictionary:
	return Progress.DEFAULTS.duplicate(true)


func test_progress_survives_restart() -> void:
	var path := temp_path("shade")
	var store := SaveStore.new(path, Progress.DEFAULTS, Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	eq(store.load_data(), SaveStore.STATUS_NEW, "first launch starts from defaults")
	var run := RunSession.start_new(store.data)
	run.sim.score = 900
	run.sim.meters = 310
	run.sim.waters = 14
	run.sim.best_streak = 6
	run.sim.reliefs = 1
	var result := run.finish(store.data)
	ok(bool(result["banked"]) and bool(result["new_best"]), "run banked as a new best")
	eq(Progress.purchase(store.data, "shoes_coral"), "ok", "enough drops to unlock the coral shoes")
	ok(Progress.equip(store.data, "shoes_coral"), "equipped")
	ok(store.save_data(), "save written")
	var again := SaveStore.new(path, Progress.DEFAULTS, Progress.SAVE_VERSION)
	again.sanitize_fn = Progress.sanitize
	eq(again.load_data(), SaveStore.STATUS_OK, "clean load after restart")
	eq(int(again.data["best_score"]), 900, "best score survived")
	eq(int(again.data["best_distance"]), 310, "best distance survived")
	eq(int(again.data["drops"]), 2, "wallet survived (14 collected - 12 spent)")
	ok(Progress.owns(again.data, "shoes_coral"), "the unlock survived")
	eq(str(again.data["equipped"]["shoes"]), "shoes_coral", "and is still equipped")
	eq(int(again.data["best_by_district"]["district_plaza"]), 310, "per-district best survived")
	store.delete_files()


func test_a_run_is_banked_exactly_once() -> void:
	var d := _fresh()
	var run := RunSession.start_new(d)
	run.sim.waters = 5
	run.sim.score = 400
	run.finish(d)
	eq(int(d["drops"]), 5, "five bottles pay five drops")
	run.finish(d)
	run.finish(d)
	eq(int(d["drops"]), 5, "finishing again pays nothing more")
	no(bool(Progress.bank_run(d, run.summary())["banked"]), "a second bank with the same run id is refused")
	eq(int(d["total_runs"]), 1, "one run counted")
	eq(int(d["lifetime_drops"]), 5, "lifetime total counted once")


func test_shop_rules() -> void:
	var d := _fresh()
	eq(Progress.purchase(d, "district_harbor"), "poor", "cannot buy without drops")
	eq(int(d["drops"]), 0, "wallet never goes negative")
	no(Progress.equip(d, "district_harbor"), "cannot equip what is locked")
	d["drops"] = 30
	eq(str(Progress.affordable_item(d).get("id", "")), "shoes_coral", "cheapest affordable unlock is suggested")
	eq(Progress.purchase(d, "district_harbor"), "ok", "district unlocked")
	eq(int(d["drops"]), 0, "cost deducted exactly")
	eq(Progress.purchase(d, "district_harbor"), "owned", "cannot be bought twice")
	ok(Progress.equip(d, "district_harbor"), "district selected")
	eq(Progress.purchase(d, "nope"), "unknown", "unknown ids rejected")
	# every launch item can be bought with drops alone
	var total := 0
	for slot in Progress.SLOT_LISTS:
		ge(float(Progress.items_in(slot).size()), 2.0, "%s has at least two options" % slot)
		for item in Progress.items_in(slot):
			total += int(item["cost"])
	var e := _fresh()
	e["drops"] = total
	for slot in Progress.SLOT_LISTS:
		for item in Progress.items_in(slot):
			if not Progress.owns(e, str(item["id"])):
				eq(Progress.purchase(e, str(item["id"])), "ok", "bought %s" % item["id"])
	eq(int(e["drops"]), 0, "everything is affordable with earned drops only")


func test_parasol_assist_is_scored_separately() -> void:
	var d := _fresh()
	d["unlocked_content_ids"].append("assist_parasol")
	ok(Progress.equip(d, "assist_parasol"), "parasol equipped")
	var run := RunSession.start_new(d)
	ok(run.assist, "the run is flagged as an assist run")
	near(run.sim.heat_scale, float(GameData.tuning["parasol_heat_scale"]), 0.0001, "heat builds more slowly with the parasol")
	run.sim.score = 700
	run.finish(d)
	eq(int(d["best_score_assist"]), 700, "assist runs have their own best")
	eq(int(d["best_score"]), 0, "and do not overwrite the standard best")
	Progress.equip(d, "assist_none")
	var plain := RunSession.start_new(d)
	near(plain.sim.heat_scale, 1.0, 0.0001, "without the parasol heat is normal")
	plain.sim.score = 300
	plain.finish(d)
	eq(int(d["best_score"]), 300, "standard best recorded")
	eq(int(d["best_score_assist"]), 700, "assist best untouched")


func test_route_journal_unlocks_from_real_stats_once() -> void:
	var d := _fresh()
	ok(Progress.take_new_journal(d).is_empty(), "nothing to celebrate before playing")
	var run := RunSession.start_new(d)
	run.sim.meters = 120
	run.sim.best_streak = 5
	run.sim.reliefs = 1
	run.finish(d)
	var fresh := Progress.take_new_journal(d)
	var ids: Array = fresh.map(func(e: Dictionary) -> String: return str(e["id"]))
	ok(ids.has("j_first_run") and ids.has("j_100m") and ids.has("j_streak5") and ids.has("j_relief"), "journal entries unlock from the run's real stats: %s" % str(ids))
	no(ids.has("j_300m"), "entries that were not earned stay locked")
	ok(Progress.take_new_journal(d).is_empty(), "each entry is announced only once")
	ge(float(Progress.journal_entries().size()), 8.0, "the journal has a meaningful number of entries")
	for entry in Progress.journal_entries():
		no(str(entry["title"]).is_empty() or str(entry["text"]).is_empty(), "journal entry %s has text" % entry["id"])
		gt(float(entry["goal"]), 0.0, "journal entry %s has a goal" % entry["id"])


func test_interrupted_run_resumes_from_its_checkpoint() -> void:
	var d := _fresh()
	var run := RunSession.start_new(d)
	var bot := ShadeAutopilot.new(run.sim)
	var saved := 0
	for i in 20000:
		if run.sim.dead or run.street.chunk_index_at(run.sim.pos.y) >= 3:
			break
		bot.act()
		run.sim.step()
		if run.maybe_checkpoint(d):
			saved += 1
	no(run.sim.dead, "reached the fourth chunk")
	ge(float(saved), 3.0, "a checkpoint is taken on entering each new chunk")
	ok(Progress.has_resumable_session(d), "the run can be resumed")
	var back := RunSession.resume(d)
	ok(back.resumed, "resumed")
	eq(back.run_id, run.run_id, "same run id (so it can only be banked once)")
	eq(back.street.chunk_index_at(back.sim.pos.y), int(d["session"]["chunk"]), "back at the checkpoint chunk")
	eq(back.sim.score, int(d["session"]["score"]), "score restored")
	eq(back.sim.waters, int(d["session"]["waters"]), "water count restored")
	ok(not back.sim.shade_at(back.sim.pos, back.sim.time).is_empty(), "the runner resumes standing in shade")
	back.sim._die("heat")
	back.finish(d)
	eq(int(d["drops"]), back.sim.waters, "drops banked once for the whole interrupted + resumed run")
	no(Progress.has_resumable_session(d), "nothing left to resume")
	var stale := run.finish(d)
	no(bool(stale["banked"]), "the stale session object cannot bank again")


func test_sanitize_repairs_bad_save_data() -> void:
	var d := _fresh()
	d["drops"] = -9
	d["equipped"]["district"] = "district_harbor"   # not owned
	d["equipped"]["shoes"] = "missing"
	d["equipped"]["assist"] = "shoes_canvas"        # wrong slot
	d["unlocked_content_ids"] = []
	d["best_by_district"] = {"district_plaza": 50, "fake": 999, "district_harbor": "oops"}
	d["journal_seen"] = ["j_100m", "j_100m", 7]
	d["session"]["active"] = true
	d["session"]["run_id"] = 2
	d["last_banked_run_id"] = 4
	Progress.sanitize(d)
	eq(int(d["drops"]), 0, "negative currency clamped")
	eq(str(d["equipped"]["district"]), "district_plaza", "unowned district falls back")
	eq(str(d["equipped"]["shoes"]), "shoes_canvas", "unknown shoes fall back")
	eq(str(d["equipped"]["assist"]), "assist_none", "wrong-slot item falls back")
	eq(d["best_by_district"], {"district_plaza": 50}, "per-district bests keep only valid entries")
	eq(d["journal_seen"], ["j_100m"], "journal list de-duplicated and cleaned")
	no(bool(d["session"]["active"]), "an already-banked session cannot be resumed")
	for id in Progress.FREE_IDS:
		ok(Progress.owns(d, id), "default %s is always owned" % id)
