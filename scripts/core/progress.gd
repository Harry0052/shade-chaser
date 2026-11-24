class_name Progress
extends RefCounted
## Persistent progression rules: banked water drops, unlocks, bests and the
## route journal. Pure functions on the save Dictionary; rewards are granted
## exactly once per run (keyed by run id).

const SAVE_VERSION := 1

const DEFAULTS := {
	"settings": {"auto_run": false},
	"drops": 0,
	"lifetime_drops": 0,
	"total_runs": 0,
	"total_reliefs": 0,
	"best_score": 0,
	"best_score_assist": 0,
	"best_distance": 0,
	"best_streak": 0,
	"best_time": 0,
	"best_by_district": {},
	"equipped": {"district": "district_plaza", "shoes": "shoes_canvas", "assist": "assist_none"},
	"unlocked_content_ids": ["district_plaza", "shoes_canvas", "assist_none"],
	"journal_seen": [],
	"next_run_id": 1,
	"last_banked_run_id": 0,
	"session": {
		"active": false, "run_id": 0, "seed": 1, "district": "district_plaza", "assist": false, "chunk": 0,
		"score": 0, "waters": 0, "hops": 0, "best_streak": 0, "reliefs": 0, "time": 0, "meters": 0,
	},
}
const FREE_IDS: PackedStringArray = ["district_plaza", "shoes_canvas", "assist_none"]
const SLOT_LISTS := {"district": "districts", "shoes": "shoes", "assist": "assists"}
const SESSION_COUNTERS: PackedStringArray = ["chunk", "score", "waters", "hops", "best_streak", "reliefs", "time", "meters"]


static func sanitize(d: Dictionary) -> void:
	for key in ["drops", "lifetime_drops", "total_runs", "total_reliefs", "best_score", "best_score_assist", "best_distance", "best_streak", "best_time", "last_banked_run_id"]:
		d[key] = maxi(0, int(d[key]))
	d["next_run_id"] = maxi(int(d["last_banked_run_id"]) + 1, int(d["next_run_id"]))
	var unlocked: Array = d["unlocked_content_ids"]
	for id in FREE_IDS:
		if not unlocked.has(id):
			unlocked.append(id)
	var equipped: Dictionary = d["equipped"]
	for slot in SLOT_LISTS:
		var id := str(equipped.get(slot, ""))
		if find_item(id).is_empty() or not unlocked.has(id) or slot_of(id) != slot:
			equipped[slot] = str((DEFAULTS["equipped"] as Dictionary)[slot])
	var bests: Dictionary = d["best_by_district"]
	for key in bests.keys():
		if typeof(bests[key]) not in [TYPE_INT, TYPE_FLOAT] or find_item(str(key)).is_empty():
			bests.erase(key)
		else:
			bests[key] = maxi(0, int(bests[key]))
	var seen: Array = d["journal_seen"]
	var clean: Array = []
	for id in seen:
		if typeof(id) == TYPE_STRING and not clean.has(id):
			clean.append(id)
	d["journal_seen"] = clean
	var session: Dictionary = d["session"]
	for key in SESSION_COUNTERS + PackedStringArray(["run_id"]):
		session[key] = maxi(0, int(session[key]))
	if bool(session["active"]) and int(session["run_id"]) <= int(d["last_banked_run_id"]):
		session["active"] = false


# ---- catalog ---------------------------------------------------------------
static func find_item(id: String) -> Dictionary:
	GameData.ensure_loaded()
	for list_name in SLOT_LISTS.values():
		for item in GameData.catalog.get(list_name, []):
			if str(item["id"]) == id:
				return item
	return {}


static func slot_of(id: String) -> String:
	GameData.ensure_loaded()
	for slot in SLOT_LISTS:
		for item in GameData.catalog.get(SLOT_LISTS[slot], []):
			if str(item["id"]) == id:
				return slot
	return ""


static func items_in(slot: String) -> Array:
	GameData.ensure_loaded()
	return GameData.catalog.get(str(SLOT_LISTS.get(slot, "")), [])


static func owns(d: Dictionary, id: String) -> bool:
	return (d["unlocked_content_ids"] as Array).has(id)


static func equipped_item(d: Dictionary, slot: String) -> Dictionary:
	return find_item(str((d["equipped"] as Dictionary)[slot]))


static func assist_on(d: Dictionary) -> bool:
	return str((d["equipped"] as Dictionary)["assist"]) == "assist_parasol"


static func affordable_item(d: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	for slot in SLOT_LISTS:
		for item in items_in(slot):
			if not owns(d, str(item["id"])) and int(item["cost"]) <= int(d["drops"]):
				if best.is_empty() or int(item["cost"]) < int(best["cost"]):
					best = item
	return best


## Returns "ok", "owned", "poor" or "unknown".
static func purchase(d: Dictionary, id: String) -> String:
	var item := find_item(id)
	if item.is_empty():
		return "unknown"
	if owns(d, id):
		return "owned"
	var cost := int(item["cost"])
	if int(d["drops"]) < cost:
		return "poor"
	d["drops"] = int(d["drops"]) - cost
	(d["unlocked_content_ids"] as Array).append(id)
	return "ok"


static func equip(d: Dictionary, id: String) -> bool:
	var slot := slot_of(id)
	if slot.is_empty() or not owns(d, id):
		return false
	(d["equipped"] as Dictionary)[slot] = id
	return true


# ---- journal ---------------------------------------------------------------
static func stat_value(d: Dictionary, stat: String) -> int:
	if stat.begins_with("best_distance_"):
		return int((d["best_by_district"] as Dictionary).get(stat.trim_prefix("best_distance_"), 0))
	return int(d.get(stat, 0))


static func journal_entries() -> Array:
	GameData.ensure_loaded()
	return GameData.catalog.get("journal", [])


static func journal_done(d: Dictionary, entry: Dictionary) -> bool:
	return stat_value(d, str(entry["stat"])) >= int(entry["goal"])


## Journal entries completed but not yet shown to the player; marks them seen.
static func take_new_journal(d: Dictionary) -> Array:
	var fresh: Array = []
	var seen: Array = d["journal_seen"]
	for entry in journal_entries():
		if journal_done(d, entry) and not seen.has(str(entry["id"])):
			seen.append(str(entry["id"]))
			fresh.append(entry)
	return fresh


# ---- runs --------------------------------------------------------------------
static func seed_for_run(run_id: int) -> int:
	GameData.ensure_loaded()
	return 1 + ((run_id * 7 + 3) % int(GameData.tuning["seed_pool"]))


static func begin_run(d: Dictionary) -> int:
	var run_id := int(d["next_run_id"])
	d["next_run_id"] = run_id + 1
	d["session"] = {
		"active": true, "run_id": run_id, "seed": seed_for_run(run_id), "district": str((d["equipped"] as Dictionary)["district"]),
		"assist": assist_on(d), "chunk": 0, "score": 0, "waters": 0, "hops": 0, "best_streak": 0, "reliefs": 0, "time": 0, "meters": 0,
	}
	return run_id


static func checkpoint(d: Dictionary, run_id: int, cp: Dictionary) -> void:
	var session: Dictionary = d["session"]
	if not bool(session["active"]) or int(session["run_id"]) != run_id:
		return
	for key in SESSION_COUNTERS:
		session[key] = int(cp.get(key, session[key]))


static func has_resumable_session(d: Dictionary) -> bool:
	var session: Dictionary = d["session"]
	return bool(session["active"]) and int(session["run_id"]) > int(d["last_banked_run_id"]) and int(session["chunk"]) > 0


## Pays out a finished run exactly once.
## summary = {run_id, score, meters, waters, best_streak, reliefs, time, district, assist}
static func bank_run(d: Dictionary, summary: Dictionary) -> Dictionary:
	var run_id := int(summary.get("run_id", 0))
	if run_id <= int(d["last_banked_run_id"]):
		return {"banked": false, "drops": 0, "new_best": false}
	var waters := maxi(0, int(summary.get("waters", 0)))
	var score := maxi(0, int(summary.get("score", 0)))
	var meters := maxi(0, int(summary.get("meters", 0)))
	var assist := bool(summary.get("assist", false))
	d["last_banked_run_id"] = run_id
	d["drops"] = int(d["drops"]) + waters
	d["lifetime_drops"] = int(d["lifetime_drops"]) + waters
	d["total_runs"] = int(d["total_runs"]) + 1
	d["total_reliefs"] = int(d["total_reliefs"]) + maxi(0, int(summary.get("reliefs", 0)))
	var key := "best_score_assist" if assist else "best_score"
	var new_best := score > int(d[key])
	d[key] = maxi(int(d[key]), score)
	d["best_distance"] = maxi(int(d["best_distance"]), meters)
	d["best_streak"] = maxi(int(d["best_streak"]), int(summary.get("best_streak", 0)))
	d["best_time"] = maxi(int(d["best_time"]), int(summary.get("time", 0)))
	var district := str(summary.get("district", "district_plaza"))
	var bests: Dictionary = d["best_by_district"]
	bests[district] = maxi(int(bests.get(district, 0)), meters)
	var session: Dictionary = d["session"]
	if int(session["run_id"]) == run_id:
		session["active"] = false
	return {"banked": true, "drops": waters, "new_best": new_best}


static func bank_interrupted(d: Dictionary) -> Dictionary:
	var session: Dictionary = d["session"]
	if not bool(session["active"]):
		return {"banked": false, "drops": 0, "new_best": false}
	return bank_run(d, {"run_id": int(session["run_id"]), "score": int(session["score"]), "meters": int(session["meters"]),
		"waters": int(session["waters"]), "best_streak": int(session["best_streak"]), "reliefs": int(session["reliefs"]),
		"time": int(session["time"]), "district": str(session["district"]), "assist": bool(session["assist"])})
