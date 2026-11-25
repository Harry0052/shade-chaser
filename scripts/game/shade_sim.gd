class_name ShadeSim
extends RefCounted
## One Shade Chaser run as a deterministic fixed-step simulation (no nodes).
##
## Blueprint subsystems as plain methods:
##   RunnerMotor         -> set_input / _move
##   ShadowArea + Mover  -> ShadeDirector.shadow_contains (shared with rendering)
##   SunExposureSampler  -> shade_at
##   HeatMeter           -> _apply_heat
## Positions are Vector2(x across the street, d distance travelled north).

const DT := 1.0 / 60.0
const MAX_EVENTS := 256

var t: Dictionary
var street: ShadeDirector

var pos: Vector2 = Vector2.ZERO
var vel: Vector2 = Vector2.ZERO
var heat: float = 0.0
var shaded: bool = false
var shadow_uid: String = ""          ## shadow the runner is standing in ("" in the sun)
var last_shadow_uid: String = ""     ## last shadow that gave shade
var sun_time: float = 0.0            ## seconds since last leaving shade
var camp_time: float = 0.0           ## seconds spent in the current patch of shade
var dead: bool = false
var death_reason: String = ""

## Steering: x in [-1, 1] sideways, y in [-1, 1] (+1 sprint, 0 jog, -1 crawl).
var input: Vector2 = Vector2.ZERO
var touching: bool = false
var auto_run: bool = false
## Multiplier on heat gain (tutorial and parasol assist lower it).
var heat_scale: float = 1.0

var time: float = 0.0
var tick: int = 0
var score: int = 0
var start_d: float = 0.0
var meters: int = 0
var hops: int = 0
var streak: int = 0
var best_streak: int = 0
var waters: int = 0
var reliefs: int = 0
var game_overs: int = 0
var events: Array[Dictionary] = []
var pruning: bool = true

var _taken: Dictionary = {}
var _seconds_scored: int = 0
var _warned: bool = false


func _init(tuning: Dictionary, director: ShadeDirector, start_chunk: int = 0) -> void:
	t = tuning
	street = director
	heat = float(t["heat_start"])
	place_in_chunk(street.first_index())
	start_d = pos.y
	if start_chunk != street.first_index():
		place_in_chunk(start_chunk)
	meters = int((pos.y - start_d) / float(t["px_per_meter"]))


## Stands the runner in the first safe shadow of chunk `index` (start / resume).
func place_in_chunk(index: int) -> void:
	var c := street.chunk(index)
	var chain: Array = c["chain"]
	shaded = false
	shadow_uid = ""
	last_shadow_uid = ""
	if chain.is_empty():
		pos = Vector2(float(t["world_width"]) * 0.5, float(c["d0"]) + 40.0)
	else:
		# already standing in this shade: it is the starting point, not a hop
		var s: Dictionary = c["shadows"][int(chain[0])]
		pos = s["centroid"]
		shaded = true
		shadow_uid = str(s["uid"])
		last_shadow_uid = shadow_uid
	vel = Vector2(0.0, float(t["jog_speed"]))
	sun_time = 0.0
	camp_time = 0.0


## Tutorial only: stand the runner back in the first shadow of chunk `index`.
func revive(index: int) -> void:
	dead = false
	death_reason = ""
	heat = float(t["heat_start"])
	streak = 0
	input = Vector2.ZERO
	touching = false
	_warned = false
	place_in_chunk(maxi(index, street.first_index()))


func heat_rise() -> float:
	return minf(float(t["heat_rise_cap"]), float(t["heat_rise"]) + float(t["heat_rise_per_100m"]) * float(meters) / 100.0)


func multiplier() -> int:
	return clampi(streak, 1, int(t["streak_cap"]))


## uid of a shadow covering point `p` at `at_time`, or "" if `p` is in the sun.
func shade_at(p: Vector2, at_time: float) -> String:
	var i := street.chunk_index_at(p.y)
	for j in range(maxi(street.first_index(), i - 1), i + 2):
		for s in street.chunk(j)["shadows"]:
			if ShadeDirector.shadow_contains(s, p, at_time):
				return str(s["uid"])
	return ""


func is_water_taken(chunk_index: int, item: int) -> bool:
	return _taken.has("%d:%d" % [chunk_index, item])


# ---- input ------------------------------------------------------------------
func set_input(dir: Vector2, is_touching: bool) -> void:
	touching = is_touching
	input = Vector2(clampf(dir.x, -1.0, 1.0), clampf(dir.y, -1.0, 1.0)) if is_touching else Vector2.ZERO


# ---- stepping ----------------------------------------------------------------
func step(dt: float = DT) -> void:
	if dead:
		return
	time += dt
	tick += 1
	_move(dt)
	_apply_heat(dt)
	if dead:
		return
	_collect()
	_check_hazards()
	if dead:
		return
	_track_progress()


func target_forward_speed() -> float:
	var jog := float(t["jog_speed"])
	var run := float(t["run_speed"])
	var crawl := float(t["crawl_speed"])
	var base := run if auto_run else jog
	if input.y >= 0.0:
		return lerpf(base, run, input.y)
	return lerpf(base, crawl, -input.y)


func _move(dt: float) -> void:
	var accel := float(t["accel"]) * dt
	vel.x = move_toward(vel.x, input.x * float(t["strafe_speed"]), accel)
	vel.y = move_toward(vel.y, target_forward_speed(), accel)
	pos += vel * dt
	var r := float(t["runner_radius"])
	var x0 := float(t["street_x0"]) + r
	var x1 := float(t["street_x1"]) - r
	if pos.x < x0:
		pos.x = x0
		vel.x = 0.0
	elif pos.x > x1:
		pos.x = x1
		vel.x = 0.0


func _apply_heat(dt: float) -> void:
	var hit := shade_at(pos, time)
	if not hit.is_empty():
		if not shaded:
			if heat >= float(t["relief_threshold"]):
				reliefs += 1
				score += int(t["score"]["relief"])
				_emit("relief", {"heat": heat})
			if hit != last_shadow_uid:
				hops += 1
				streak += 1
				best_streak = maxi(best_streak, streak)
				score += int(t["score"]["hop"]) * multiplier()
				_emit("hop", {"streak": streak})
			camp_time = 0.0
			_emit("enter_shade")
		shaded = true
		shadow_uid = hit
		last_shadow_uid = hit
		sun_time = 0.0
		heat = maxf(0.0, heat - float(t["heat_fall"]) * dt)
		camp_time += dt
		if camp_time > float(t["camp_seconds"]) and streak > 0:
			_emit("streak_lost", {"lost": streak})
			streak = 0
		if heat < 70.0:
			_warned = false
	else:
		if shaded:
			_emit("leave_shade")
		shaded = false
		shadow_uid = ""
		sun_time += dt
		heat += heat_rise() * heat_scale * dt
		if heat >= 80.0 and not _warned:
			_warned = true
			_emit("warn")
		if heat >= float(t["heat_max"]):
			heat = float(t["heat_max"])
			_die("heat")


func _collect() -> void:
	var i := street.chunk_index_at(pos.y)
	var reach := float(t["pickup_radius"])
	for j in range(maxi(street.first_index(), i - 1), i + 2):
		var list: Array = street.chunk(j)["waters"]
		for k in list.size():
			var key := "%d:%d" % [j, k]
			if not _taken.has(key) and (list[k] as Vector2).distance_squared_to(pos) <= reach * reach:
				_taken[key] = true
				waters += 1
				heat = maxf(0.0, heat - float(t["water_cool"]))
				score += int(t["score"]["water"])
				_emit("water", {"at": list[k]})


func _check_hazards() -> void:
	var i := street.chunk_index_at(pos.y)
	var r := float(t["runner_radius"])
	for j in range(maxi(street.first_index(), i - 1), i + 2):
		for h in street.chunk(j)["hazards"]:
			if str(h["kind"]) == "vent":
				var reach := float(h["r"]) + r * 0.8
				if (h["pos"] as Vector2).distance_squared_to(pos) < reach * reach:
					_die("vent")
					return
			else:
				var rect := ShadeDirector.cart_rect(h, time, t)
				var nearest := Vector2(clampf(pos.x, rect.position.x, rect.end.x), clampf(pos.y, rect.position.y, rect.end.y))
				if nearest.distance_squared_to(pos) < r * r:
					_die("cart")
					return


func _track_progress() -> void:
	var now := int((pos.y - start_d) / float(t["px_per_meter"]))
	if now > meters:
		score += (now - meters) * int(t["score"]["meter"])
		meters = now
	var secs := int(time)
	if secs > _seconds_scored:
		score += (secs - _seconds_scored) * int(t["score"]["second"])
		_seconds_scored = secs
	if pruning:
		street.prune(street.chunk_index_at(pos.y) - 2)


func _die(reason: String) -> void:
	if dead:
		return
	dead = true
	game_overs += 1
	death_reason = reason
	_emit("die", {"reason": reason})


func _emit(type: String, extra: Dictionary = {}) -> void:
	var e := {"type": type, "pos": pos, "tick": tick}
	for k in extra:
		e[k] = extra[k]
	events.append(e)
	if events.size() > MAX_EVENTS:
		events.remove_at(0)


# ---- checkpoints (resume after the app was closed) ----------------------------------
func checkpoint() -> Dictionary:
	return {"chunk": street.chunk_index_at(pos.y), "score": score, "waters": waters, "hops": hops, "best_streak": best_streak,
		"reliefs": reliefs, "time": int(time), "meters": meters}


func apply_checkpoint(cp: Dictionary) -> void:
	score = int(cp.get("score", 0))
	waters = int(cp.get("waters", 0))
	hops = int(cp.get("hops", 0))
	best_streak = int(cp.get("best_streak", 0))
	reliefs = int(cp.get("reliefs", 0))
	time = float(cp.get("time", 0))
	_seconds_scored = int(time)
	streak = 0
