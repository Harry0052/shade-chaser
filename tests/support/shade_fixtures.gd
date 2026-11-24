class_name ShadeFixtures
extends RefCounted
## Shared builders for the Shade Chaser tests.


static func tuning() -> Dictionary:
	GameData.ensure_loaded()
	return GameData.tuning


## One long chunk with a single rectangular shadow [x, d, w, h] (plus extras).
static func street_with(shadows: Array, waters: Array = [], hazards: Array = [], length: float = 2000.0) -> ShadeDirector:
	var chain: Array = []
	for s in shadows:
		if not s.has("move") and not s.has("signal"):
			chain.append(s["id"])
	return ShadeDirector.synthetic(tuning(), [{"len": length, "shadows": shadows, "chain": chain, "waters": waters, "hazards": hazards}])


static func rect(id: String, x: float, d: float, w: float, h: float) -> Dictionary:
	return {"id": id, "kind": "awning", "rect": [x, d, w, h]}


## A simulation with the runner at (x, d) in the open, jogging north.
static func sim_at(street: ShadeDirector, x: float, d: float, heat: float = 25.0) -> ShadeSim:
	var s := ShadeSim.new(tuning(), street, 0)
	s.pruning = false
	s.pos = Vector2(x, d)
	s.start_d = d
	s.meters = 0
	s.heat = heat
	s.shaded = false
	s.shadow_uid = ""
	s.last_shadow_uid = ""
	return s


static func step_until(sim: ShadeSim, cond: Callable, max_ticks: int = 3000) -> int:
	for i in max_ticks:
		if cond.call():
			return i
		sim.step()
	return -1 if not cond.call() else max_ticks


static func count_events(sim: ShadeSim, type: String) -> int:
	var n := 0
	for e in sim.events:
		if str(e["type"]) == type:
			n += 1
	return n


## Shortest distance between two polygons (0 if they touch or overlap).
static func polygon_gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	for p in a:
		if Geometry2D.is_point_in_polygon(p, b):
			return 0.0
	for p in b:
		if Geometry2D.is_point_in_polygon(p, a):
			return 0.0
	var best := INF
	for i in a.size():
		var a0 := a[i]
		var a1 := a[(i + 1) % a.size()]
		for j in b.size():
			var b0 := b[j]
			var b1 := b[(j + 1) % b.size()]
			if Geometry2D.segment_intersects_segment(a0, a1, b0, b1) != null:
				return 0.0
			best = minf(best, Geometry2D.get_closest_point_to_segment(a0, b0, b1).distance_to(a0))
			best = minf(best, Geometry2D.get_closest_point_to_segment(a1, b0, b1).distance_to(a1))
			best = minf(best, Geometry2D.get_closest_point_to_segment(b0, a0, a1).distance_to(b0))
			best = minf(best, Geometry2D.get_closest_point_to_segment(b1, a0, a1).distance_to(b1))
	return best


## Distance from a point to a polygon's outline (0 if inside).
static func point_gap(p: Vector2, poly: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(p, poly):
		return 0.0
	var best := INF
	for i in poly.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()]).distance_to(p))
	return best


## Every authored chunk built both ways round: [{id, mirrored, chunk}].
static func all_variants() -> Array:
	GameData.ensure_loaded()
	var out: Array = []
	for id in GameData.layouts["chunks"]:
		for mirrored in [false, true]:
			out.append({"id": id, "mirrored": mirrored,
				"chunk": ShadeDirector.build_chunk(tuning(), GameData.layouts["chunks"][id], 0, 0.0, mirrored, str(id), 0.0)})
	return out
