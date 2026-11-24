class_name ShadeAutopilot
extends RefCounted
## Reference player: follows each chunk's guaranteed chain of stationary
## shadows, cools down in the shade, and waits for carts to pass. Used by the
## tests to prove the street is survivable and by the play-test bot.

var sim: ShadeSim
## Cool down to this heat before leaving a shadow.
var cool_to: float = 35.0

var _target_chunk: int = -1
var _target_link: int = 0


func _init(p_sim: ShadeSim) -> void:
	sim = p_sim


## Sets this tick's steering. Call once per tick, before sim.step().
func act() -> void:
	if sim.dead:
		return
	var target := _next_target()
	var steer_x := clampf((target.x - sim.pos.x) / 40.0, -1.0, 1.0)
	var forward := 1.0
	var lane := _next_lane()
	if not lane.is_empty():
		# cross cart lanes in a straight line, and only when the cart is clear of our column
		var band := float(sim.t["lane_half"]) + float(sim.t["runner_radius"]) + 4.0
		var gap := float(lane["d"]) - band - sim.pos.y
		if gap < 110.0:
			steer_x = 0.0
			if gap > -2.0 * band and not _lane_is_clear(lane):
				forward = -1.0
	if sim.shaded and sim.heat > cool_to:
		forward = -1.0
		var here := _shadow(sim.shadow_uid)
		if not here.is_empty():  # stay inside the shade while cooling
			var c: Vector2 = (here["centroid"] as Vector2) + ShadeDirector.shadow_offset(here, sim.time)
			steer_x = clampf((c.x - sim.pos.x) / 40.0, -1.0, 1.0)
	sim.set_input(Vector2(steer_x, forward), true)


## The next chain anchor that is still ahead of the runner.
func _next_target() -> Vector2:
	var i := sim.street.chunk_index_at(sim.pos.y)
	for j in range(i, i + 3):
		var c := sim.street.chunk(j)
		for link in c["chain"]:
			var s: Dictionary = c["shadows"][int(link)]
			var anchor: Vector2 = s["centroid"]
			if anchor.y > sim.pos.y + 6.0:
				return anchor
	return sim.pos + Vector2(0, 200)


func _shadow(uid: String) -> Dictionary:
	var i := sim.street.chunk_index_at(sim.pos.y)
	for j in range(maxi(sim.street.first_index(), i - 1), i + 2):
		for s in sim.street.chunk(j)["shadows"]:
			if str(s["uid"]) == uid:
				return s
	return {}


## The nearest cart lane the runner has not fully crossed yet ({} if none is close).
func _next_lane() -> Dictionary:
	var best: Dictionary = {}
	var band := float(sim.t["lane_half"]) + float(sim.t["runner_radius"]) + 4.0
	var i := sim.street.chunk_index_at(sim.pos.y)
	for j in range(maxi(sim.street.first_index(), i - 1), i + 2):
		for h in sim.street.chunk(j)["hazards"]:
			if str(h["kind"]) == "cart" and float(h["d"]) + band > sim.pos.y and float(h["d"]) - sim.pos.y < 260.0:
				if best.is_empty() or float(h["d"]) < float(best["d"]):
					best = h
	return best


## Will the cart stay clear of the runner's column for as long as a sprint across takes?
func _lane_is_clear(lane: Dictionary) -> bool:
	var t := sim.t
	var run := float(t["run_speed"])
	var band := float(t["lane_half"]) + float(t["runner_radius"]) + 4.0
	var reach := float(t["cart_w"]) * 0.5 + float(t["runner_radius"]) + 12.0
	var t_enter := maxf(0.0, (float(lane["d"]) - band - sim.pos.y) / run) - 0.1
	var t_exit := maxf(0.0, (float(lane["d"]) + band - sim.pos.y) / run) + 0.25
	for k in 15:
		var cx := ShadeDirector.cart_x(lane, sim.time + lerpf(t_enter, t_exit, float(k) / 14.0), t)
		if absf(cx - sim.pos.x) < reach:
			return false
	return true
