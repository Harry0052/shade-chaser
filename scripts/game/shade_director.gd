class_name ShadeDirector
extends RefCounted
## PathChunkDirector: lays the endless street out of authored chunks.
##
## Each chunk carries its shadows (stationary, drifting, or switching on and
## off), water bottles, hazards and a "chain": the ordered stationary shadows
## that guarantee a viable route north. The same polygons are used for drawing
## and for the shade test, so what the player sees is exactly what counts.
## Everything is a pure function of (seed, index, time): same seed, same street.

var seed_value: int
var district: String
var tutorial: bool

var _t: Dictionary
var _data: Dictionary
var _pool: Array = []
var _chunks: Array[Dictionary] = []
var _first: int = 0
var _cursor: float = 0.0
var _pick_cache: Dictionary = {}


func _init(p_seed: int, tuning: Dictionary, layout_data: Dictionary, p_district: String = "district_plaza", p_tutorial: bool = false) -> void:
	seed_value = p_seed
	_t = tuning
	_data = layout_data
	tutorial = p_tutorial
	district = p_district
	for entry in layout_data.get("districts", []):
		if str(entry["id"]) == p_district:
			_pool = entry["chunks"]
	if _pool.is_empty() and not (layout_data.get("districts", []) as Array).is_empty():
		district = str(layout_data["districts"][0]["id"])
		_pool = layout_data["districts"][0]["chunks"]


## A hand-built street for unit tests: `templates` is an array of chunk
## dictionaries in the layouts.json format, used in order (no mirroring).
static func synthetic(tuning: Dictionary, templates: Array) -> ShadeDirector:
	var d := ShadeDirector.new(0, tuning, {})
	for i in templates.size():
		var c := build_chunk(tuning, templates[i], i, d._cursor, false, "synthetic_%d" % i, 0.0)
		d._cursor = float(c["d1"])
		d._chunks.append(c)
	d._pool = ["__fixed__"]
	return d


func rnd(index: int, salt: int) -> float:
	var h: int = ((seed_value & 0x7FFFFFFF) * 374761393 + index * 668265263 + salt * 1013904223) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


## [template id, mirrored] for chunk `i`. A template never repeats back to back.
func template_for(i: int) -> Array:
	if tutorial and i == 0:
		return [str(_data["tutorial"]), false]
	var k := i - (1 if tutorial else 0)
	return [str(_pool[_pick(k)]), rnd(k, 3) < 0.5]


## Pool index for the k-th regular chunk (cached; resolved in order so the
## no-repeat rule is stable whatever order chunks are asked for).
func _pick(k: int) -> int:
	if not _pick_cache.has(k):
		var start := k
		while start > 0 and not _pick_cache.has(start - 1):
			start -= 1
		for j in range(start, k + 1):
			var pick := int(rnd(j, 1) * _pool.size()) % _pool.size()
			if j > 0 and _pool.size() > 1 and pick == int(_pick_cache[j - 1]):
				pick = (pick + 1 + int(rnd(j, 2) * float(_pool.size() - 1))) % _pool.size()
				if pick == int(_pick_cache[j - 1]):
					pick = (pick + 1) % _pool.size()
			_pick_cache[j] = pick
	return int(_pick_cache[k])


## Chunk `i` (generated on demand, in order).
func chunk(i: int) -> Dictionary:
	assert(i >= _first, "chunk %d was already pruned" % i)
	while _first + _chunks.size() <= i:
		_chunks.append(_generate(_first + _chunks.size()))
	return _chunks[i - _first]


## Index of the chunk containing distance `d`.
func chunk_index_at(d: float) -> int:
	var i := _first
	while true:
		var c := chunk(i)
		if d < float(c["d1"]):
			return i
		i += 1
	return i


func first_index() -> int:
	return _first


func window_size() -> int:
	return _chunks.size()


func prune(keep_from: int) -> void:
	while _first < keep_from and _chunks.size() > 1:
		_chunks.pop_front()
		_first += 1


func _generate(i: int) -> Dictionary:
	if _pool == ["__fixed__"]:  # synthetic streets end in open, shadeless ground
		var c := build_chunk(_t, {"len": 760, "shadows": [], "chain": [], "waters": [], "hazards": []}, i, _cursor, false, "open", 0.0)
		_cursor = float(c["d1"])
		return c
	var pick := template_for(i)
	var template: Dictionary = _data["chunks"][pick[0]]
	var c2 := build_chunk(_t, template, i, _cursor, bool(pick[1]), str(pick[0]), 0.0 if (tutorial and i == 0) else rnd(i, 7))
	_cursor = float(c2["d1"])
	return c2


## Turns one authored chunk into world-space geometry.
static func build_chunk(t: Dictionary, template: Dictionary, index: int, base_d: float, mirrored: bool, template_id: String, phase_seed: float) -> Dictionary:
	var width := float(t["world_width"])
	var length := float(template["len"])
	var shadows: Array[Dictionary] = []
	var by_id := {}
	var n := 0
	for src in template["shadows"]:
		var pts := PackedVector2Array()
		if src.has("rect"):
			var r: Array = src["rect"]
			pts = PackedVector2Array([Vector2(r[0], r[1]), Vector2(r[0] + r[2], r[1]), Vector2(r[0] + r[2], r[1] + r[3]), Vector2(r[0], r[1] + r[3])])
		elif src.has("circle"):
			var c: Array = src["circle"]
			for k in 18:
				var a := TAU * float(k) / 18.0
				pts.append(Vector2(float(c[0]) + cos(a) * float(c[2]), float(c[1]) + sin(a) * float(c[2])))
		else:
			for p in src["poly"]:
				pts.append(Vector2(p[0], p[1]))
		var amp := Vector2.ZERO
		var period := 0.0
		if src.has("move"):
			amp = Vector2(src["move"]["amp"][0], src["move"]["amp"][1])
			period = float(src["move"]["period"])
		if mirrored:
			for k in pts.size():
				pts[k] = Vector2(width - pts[k].x, pts[k].y)
			amp.x = -amp.x
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		var centroid := Vector2.ZERO
		for k in pts.size():
			pts[k] = Vector2(pts[k].x, pts[k].y + base_d)
			lo = Vector2(minf(lo.x, pts[k].x), minf(lo.y, pts[k].y))
			hi = Vector2(maxf(hi.x, pts[k].x), maxf(hi.y, pts[k].y))
			centroid += pts[k]
		centroid /= float(pts.size())
		var grow := Vector2(absf(amp.x), absf(amp.y))
		var on := 0.0
		var off := 0.0
		if src.has("signal"):
			on = float(src["signal"]["on"])
			off = float(src["signal"]["off"])
		var shadow := {
			"uid": "%d:%s" % [index, src["id"]], "id": str(src["id"]), "kind": str(src["kind"]), "points": pts,
			"amp": amp, "period": period, "phase": fposmod(phase_seed + 0.37 * float(n), 1.0), "on": on, "off": off,
			"bounds": Rect2(lo - grow, hi - lo + grow * 2.0), "centroid": centroid, "static": period <= 0.0 and on <= 0.0,
		}
		by_id[str(src["id"])] = shadows.size()
		shadows.append(shadow)
		n += 1
	var chain: Array[int] = []
	for id in template["chain"]:
		chain.append(int(by_id[str(id)]))
	var waters: Array[Vector2] = []
	for w in template["waters"]:
		waters.append(Vector2((width - float(w[0])) if mirrored else float(w[0]), float(w[1]) + base_d))
	var hazards: Array[Dictionary] = []
	var hn := 0
	for h in template["hazards"]:
		if str(h["kind"]) == "vent":
			hazards.append({"kind": "vent", "pos": Vector2((width - float(h["pos"][0])) if mirrored else float(h["pos"][0]), float(h["pos"][1]) + base_d), "r": float(h["r"])})
		else:
			hazards.append({"kind": "cart", "d": float(h["d"]) + base_d, "period": float(h["period"]), "speed": float(h["speed"]),
				"dir": int(h["dir"]) * (-1 if mirrored else 1), "phase": fposmod(phase_seed * 1.7 + 0.5 * float(hn), 1.0)})
		hn += 1
	return {"i": index, "template": template_id, "mirrored": mirrored, "d0": base_d, "d1": base_d + length,
		"shadows": shadows, "chain": chain, "waters": waters, "hazards": hazards}


# ---- time-dependent queries (shared by rules and rendering) -------------------------
static func shadow_offset(s: Dictionary, time: float) -> Vector2:
	if float(s["period"]) <= 0.0:
		return Vector2.ZERO
	return (s["amp"] as Vector2) * sin(TAU * (time / float(s["period"]) + float(s["phase"])))


## Is this shadow giving shade at `time`? (Signal shadows switch on and off.)
static func shadow_active(s: Dictionary, time: float) -> bool:
	if float(s["on"]) <= 0.0:
		return true
	var cycle := float(s["on"]) + float(s["off"])
	return fposmod(time + float(s["phase"]) * cycle, cycle) < float(s["on"])


## Seconds until a signal shadow next changes state (0 for non-signal shadows).
static func signal_time_left(s: Dictionary, time: float) -> float:
	if float(s["on"]) <= 0.0:
		return 0.0
	var cycle := float(s["on"]) + float(s["off"])
	var at := fposmod(time + float(s["phase"]) * cycle, cycle)
	return float(s["on"]) - at if at < float(s["on"]) else cycle - at


## The polygon to DRAW for this shadow at `time` (empty while a signal shadow
## is switched off). The shade test below is the same shape, so art and rules
## cannot drift apart.
static func shadow_polygon(s: Dictionary, time: float) -> PackedVector2Array:
	if not shadow_active(s, time):
		return PackedVector2Array()
	var off := shadow_offset(s, time)
	if off == Vector2.ZERO:
		return s["points"]
	var out := PackedVector2Array()
	for p in (s["points"] as PackedVector2Array):
		out.append(p + off)
	return out


static func shadow_contains(s: Dictionary, p: Vector2, time: float) -> bool:
	if not (s["bounds"] as Rect2).has_point(p) or not shadow_active(s, time):
		return false
	return Geometry2D.is_point_in_polygon(p - shadow_offset(s, time), s["points"])


## Centre x of a cart at `time` (it crosses the whole street once per period).
static func cart_x(h: Dictionary, time: float, t: Dictionary) -> float:
	var width := float(t["world_width"])
	var half := float(t["cart_w"]) * 0.5
	var at := fposmod(time + float(h["phase"]) * float(h["period"]), float(h["period"]))
	var travelled := float(h["speed"]) * at
	return (-half + travelled) if int(h["dir"]) > 0 else (width + half - travelled)


static func cart_rect(h: Dictionary, time: float, t: Dictionary) -> Rect2:
	var w := float(t["cart_w"])
	var hh := float(t["cart_h"])
	return Rect2(cart_x(h, time, t) - w * 0.5, float(h["d"]) - hh * 0.5, w, hh)
