class_name StreetView
extends Node2D
## Top-down renderer + camera for a ShadeSim. The static ground of each chunk
## is drawn once by a pooled ChunkGround node; shadows, pickups, hazards and the
## runner are drawn every frame. Shadows are drawn from
## ShadeDirector.shadow_polygon() - the very polygons the rules test against.
##
## Draw space: x across the street, y = -distance, so north is up the screen.

const WORLD_W := 390.0
const VISIBLE_H := 760.0

var sim: ShadeSim
var district: Dictionary = {}
var shoes: Dictionary = {}
var parasol: bool = false
var view_size: Vector2 = Vector2(390, 844)
var unit: float = 1.0          ## screen px per world px
var cam_d: float = 0.0
var clock: float = 0.0
var fx: Burst
var draw_pos: Vector2 = Vector2.ZERO
## Where the runner sits, as a fraction of the screen height from the bottom
## (negative = use the tuning value). Menus use a higher position.
var runner_from_bottom: float = -1.0

var _ground: Node2D
var _apron: Node2D
var _dyn: Node2D
var _nodes: Dictionary = {}
var _pool: Array[ChunkGround] = []
var _prints: Array[Dictionary] = []
var _print_side: float = 1.0
var _last_print_d: float = -1000.0
var _cool_feet: float = 0.0
var _shake_left: float = 0.0
var _shake_time: float = 0.3
var _shake_strength: float = 0.0
var _dead_clock: float = 0.0
var _rings: Array[Dictionary] = []


func _init() -> void:
	_ground = Node2D.new()
	_ground.name = "Ground"
	add_child(_ground)
	_apron = Node2D.new()
	_apron.name = "Apron"
	_apron.draw.connect(_draw_apron)
	_ground.add_child(_apron)
	_dyn = Node2D.new()
	_dyn.name = "Dynamic"
	_dyn.draw.connect(_draw_dynamic)
	add_child(_dyn)
	fx = Burst.new()
	fx.name = "Fx"
	add_child(fx)


func setup(p_sim: ShadeSim, p_district: Dictionary, p_shoes: Dictionary, p_parasol: bool) -> void:
	sim = p_sim
	district = p_district
	shoes = p_shoes
	parasol = p_parasol
	draw_pos = sim.pos
	cam_d = sim.pos.y
	_prints.clear()
	_rings.clear()
	_last_print_d = sim.pos.y
	_dead_clock = 0.0
	for key in _nodes.keys():
		_recycle(int(key))
	fx.clear()
	_apply_camera(Vector2.ZERO)
	_sync_chunks()
	_apron.queue_redraw()
	_dyn.queue_redraw()


func set_view_size(sz: Vector2) -> void:
	view_size = sz
	unit = minf(sz.x / WORLD_W, sz.y / VISIBLE_H)
	_apply_camera(Vector2.ZERO)
	_apron.queue_redraw()
	for key in _nodes:  # side strips must reach the new screen edges
		var node: ChunkGround = _nodes[key]
		node.setup(node.chunk, district, sim.t, view_size.x / unit)


## World (x, d) -> draw space (x, -d).
static func ds(p: Vector2) -> Vector2:
	return Vector2(p.x, -p.y)


func world_to_screen(p: Vector2) -> Vector2:
	return position + ds(p) * unit


func shake(strength: float, secs: float = 0.3) -> void:
	_shake_strength = strength
	_shake_time = secs
	_shake_left = secs


## The "relief" moment: a cool ring bursts out from the runner.
func relief_ring(at: Vector2) -> void:
	_rings.append({"pos": at, "age": 0.0})


## Called from the game screen when the runner steps out of shade: the next few
## footprints are cool-blue.
func start_cool_prints() -> void:
	_cool_feet = 1.6


func update_view(delta: float, alpha: float, prev_pos: Vector2) -> void:
	if sim == null:
		return
	clock += delta
	if sim.dead:
		_dead_clock += delta
	else:
		draw_pos = prev_pos.lerp(sim.pos, alpha)
		cam_d = lerpf(cam_d, draw_pos.y, 1.0 - exp(-delta * 10.0))
		_cool_feet = maxf(0.0, _cool_feet - delta)
		if draw_pos.y - _last_print_d > 15.0:
			_last_print_d = draw_pos.y
			_print_side = -_print_side
			_prints.append({"pos": draw_pos + Vector2(_print_side * 5.0, -6.0), "life": 2.6, "cool": _cool_feet > 0.0})
			if _prints.size() > 44:
				_prints.remove_at(0)
	for p in _prints:
		p["life"] = float(p["life"]) - delta
	while not _prints.is_empty() and float(_prints[0]["life"]) <= 0.0:
		_prints.remove_at(0)
	for r in _rings:
		r["age"] = float(r["age"]) + delta
	while not _rings.is_empty() and float(_rings[0]["age"]) > 0.7:
		_rings.remove_at(0)
	_shake_left = maxf(0.0, _shake_left - delta)
	_apply_camera(Fx.shake_offset(_shake_left, _shake_time, _shake_strength))
	_sync_chunks()
	_dyn.queue_redraw()


func _apply_camera(offset: Vector2) -> void:
	scale = Vector2(unit, unit)
	var runner_y := view_size.y * (1.0 - _from_bottom())
	position = Vector2(view_size.x * 0.5 - WORLD_W * 0.5 * unit, runner_y + cam_d * unit) + offset


func _from_bottom() -> float:
	if runner_from_bottom >= 0.0:
		return runner_from_bottom
	return float(sim.t["camera_runner_from_bottom"]) if sim != null else 0.3


## Visible distance range [d_min, d_max].
func visible_range() -> Vector2:
	var runner_y := view_size.y * (1.0 - _from_bottom())
	return Vector2(cam_d - (view_size.y - runner_y) / unit - 40.0, cam_d + runner_y / unit + 40.0)


func _sync_chunks() -> void:
	var vis := visible_range()
	var wanted := {}
	var j := sim.street.first_index()
	while true:
		var c := sim.street.chunk(j)
		if float(c["d0"]) > vis.y:
			break
		if float(c["d1"]) >= vis.x:
			wanted[j] = true
			if not _nodes.has(j):
				var node: ChunkGround = _pool.pop_back() if not _pool.is_empty() else null
				if node == null:
					node = ChunkGround.new()
					_ground.add_child(node)
				node.setup(c, district, sim.t, view_size.x / unit)
				_nodes[j] = node
		j += 1
		if j > sim.street.first_index() + 12:
			break
	for key in _nodes.keys():
		if not wanted.has(key):
			_recycle(int(key))


func _recycle(index: int) -> void:
	var node: ChunkGround = _nodes[index]
	node.visible = false
	_nodes.erase(index)
	_pool.append(node)


## The plaza behind the starting line (the street itself begins at distance 0).
func _draw_apron() -> void:
	if sim == null:
		return
	var x0 := float(sim.t["street_x0"])
	var x1 := float(sim.t["street_x1"])
	var depth := 900.0
	var span := maxf(WORLD_W, view_size.x / unit) + 80.0
	var side := Pal.hex(district.get("side", "D9A94A"))
	var ground := Pal.hex(district.get("ground", "F6D06F"))
	var line := Pal.hex(district.get("line", "E2B24C"))
	_apron.draw_rect(Rect2(WORLD_W * 0.5 - span * 0.5, 0.0, span, depth), side)
	_apron.draw_rect(Rect2(x0, 0.0, x1 - x0, depth), Pal.hex(district.get("ground_alt", "EFC45E")))
	var y := 95.0
	while y < depth:
		_apron.draw_line(Vector2(x0, y), Vector2(x1, y), line, 2.0)
		y += 95.0
	var gx := x0 + 95.0
	while gx < x1:
		_apron.draw_line(Vector2(gx, 0.0), Vector2(gx, depth), line, 2.0)
		gx += 95.0
	for edge in [x0, x1]:
		_apron.draw_line(Vector2(edge, 0.0), Vector2(edge, depth), Draw.darken(side, 0.35), 4.0)
	# starting line
	var sq := 12.0
	var n := int((x1 - x0) / sq)
	for k in n:
		_apron.draw_rect(Rect2(x0 + k * sq, 2.0, sq, sq * 0.5), Pal.NEUTRAL if k % 2 == 0 else Draw.darken(ground, 0.45))
		_apron.draw_rect(Rect2(x0 + k * sq, 2.0 + sq * 0.5, sq, sq * 0.5), Draw.darken(ground, 0.45) if k % 2 == 0 else Pal.NEUTRAL)


# ---- dynamic layer ---------------------------------------------------------------
func _draw_dynamic() -> void:
	if sim == null:
		return
	var d := _dyn
	var reduced := App.reduced_motion()
	var indices: Array = _nodes.keys()
	indices.sort()

	# footprints: cool-blue right after leaving shade, faint sand otherwise
	for p in _prints:
		var k := clampf(float(p["life"]) / 2.6, 0.0, 1.0)
		var col: Color = Pal.hex(shoes.get("print", "5FB6C9")) if bool(p["cool"]) else Draw.darken(Pal.SAND, 0.22)
		Draw.ellipse(d, ds(p["pos"]), Vector2(3.0, 4.6), Draw.alpha(col, (0.85 if bool(p["cool"]) else 0.4) * k), 10)

	# shadows
	for j in indices:
		var chunk: Dictionary = (_nodes[j] as ChunkGround).chunk
		for s in chunk["shadows"]:
			_draw_shadow(d, s, reduced)
	# things that stand on the ground
	for j in indices:
		var chunk: Dictionary = (_nodes[j] as ChunkGround).chunk
		var waters: Array = chunk["waters"]
		for k in waters.size():
			if not sim.is_water_taken(int(j), k):
				StreetArt.water(d, ds(waters[k]), clock, float(int(j) * 3 + k), reduced)
		for h in chunk["hazards"]:
			if str(h["kind"]) == "vent":
				StreetArt.vent(d, ds(h["pos"]), float(h["r"]), clock, reduced)
			else:
				_draw_cart(d, h)
	for r in _rings:
		var k := float(r["age"]) / 0.7
		Draw.ring(d, ds(r["pos"]), 18.0 + k * 230.0, Draw.alpha(Pal.COOL, (1.0 - k) * 0.9), 7.0 * (1.0 - k) + 1.5, 48)
		Draw.ring(d, ds(r["pos"]), 10.0 + k * 150.0, Draw.alpha(Pal.NEUTRAL, (1.0 - k) * 0.7), 4.0 * (1.0 - k) + 1.0, 40)
	StreetArt.runner(d, ds(draw_pos), clock if not sim.dead else _dead_clock, sim.vel.length(), sim.heat, shoes, parasol, sim.dead, 1.25)


func _draw_shadow(d: Node2D, s: Dictionary, reduced: bool) -> void:
	var kind := str(s["kind"])
	var poly := ShadeDirector.shadow_polygon(s, sim.time)
	var pts := PackedVector2Array()
	for p in (poly if poly.size() >= 3 else ShadeDirector.shadow_polygon(s, sim.time + ShadeDirector.signal_time_left(s, sim.time) + 0.01)):
		pts.append(ds(p))
	if poly.size() < 3:  # a signal shadow that is switched off: show where it will be
		var outline := pts.duplicate()
		outline.append(outline[0])
		for i in outline.size() - 1:
			Draw.dashed_line(d, outline[i], outline[i + 1], Draw.alpha(Pal.SHADE, 0.55), 2.5, 7.0, 6.0)
		_draw_signal_pips(d, s, pts, false)
		return
	var fill := Draw.alpha(Pal.SHADE, 0.62 if kind == "cloud" else 0.88)
	d.draw_colored_polygon(pts, fill)
	var centre := ds((s["centroid"] as Vector2) + ShadeDirector.shadow_offset(s, sim.time))
	match kind:
		"tree":
			var r := (s["bounds"] as Rect2).size.x * 0.5
			d.draw_circle(centre + Vector2(-9, -11), r * 0.6, Pal.INK)
			d.draw_circle(centre + Vector2(-9, -11), r * 0.6 - 3.0, Color("2E7C6B"))
			d.draw_circle(centre + Vector2(-15, -17), r * 0.26, Color("4CA08C"))
			d.draw_circle(centre + Vector2(-2, -4), r * 0.2, Color("256A5B"))
		"awning":
			# striped canopy edge along the south side of the shade
			var b: Rect2 = s["bounds"]
			var y := -b.position.y
			var x := b.position.x
			var stripe := 0
			while x < b.end.x - 0.5:
				var w := minf(16.0, b.end.x - x)
				d.draw_rect(Rect2(x, y - 9.0, w, 9.0), Pal.NEUTRAL if stripe % 2 == 0 else Pal.DANGER)
				x += 16.0
				stripe += 1
			d.draw_rect(Rect2(b.position.x, y - 11.0, b.size.x, 2.5), Pal.INK)
		"cloud":
			var r2 := (s["bounds"] as Rect2).size.y * 0.5 - absf((s["amp"] as Vector2).y)
			d.draw_circle(centre, maxf(18.0, r2 * 0.62), Draw.alpha(Pal.SHADE, 0.3))
		"signal":
			_draw_signal_pips(d, s, pts, true)
			var b2: Rect2 = s["bounds"]
			var n := 5
			for k in n:  # pergola slats
				var sx := lerpf(b2.position.x + 8.0, b2.end.x - 8.0, float(k) / float(n - 1))
				d.draw_line(Vector2(sx, -b2.position.y), Vector2(sx, -b2.end.y), Draw.alpha(Pal.NEUTRAL, 0.25), 3.0)
			if ShadeDirector.signal_time_left(s, sim.time) < 0.8 and not reduced and fposmod(clock, 0.24) < 0.12:
				d.draw_colored_polygon(pts, Draw.alpha(Pal.SAND, 0.35))  # about to switch off


## Countdown pips: how long until a signal shadow switches (filled = time left).
func _draw_signal_pips(d: Node2D, s: Dictionary, pts: PackedVector2Array, active: bool) -> void:
	var b: Rect2 = s["bounds"]
	var left := ShadeDirector.signal_time_left(s, sim.time)
	var total := float(s["on"]) if active else float(s["off"])
	var count := 4
	var lit := int(ceil(left / total * float(count)))
	for k in count:
		var c := Vector2(b.get_center().x - 21.0 + k * 14.0, -b.end.y - 12.0)
		d.draw_circle(c, 5.6, Pal.INK)
		d.draw_circle(c, 4.0, (Pal.COOL if active else Pal.SAND) if k < lit else Draw.alpha(Pal.NEUTRAL, 0.25))


func _draw_cart(d: Node2D, h: Dictionary) -> void:
	var rect := ShadeDirector.cart_rect(h, sim.time, sim.t)
	var dir := int(h["dir"])
	var draw_rect_ := Rect2(rect.position.x, -rect.end.y, rect.size.x, rect.size.y)
	var on_street := rect.end.x > 0.0 and rect.position.x < WORLD_W
	if on_street:
		StreetArt.cart(d, draw_rect_, dir)
	# warn at the entry edge shortly before the cart arrives
	var entry_x := 34.0 if dir > 0 else WORLD_W - 34.0
	var lead := (entry_x - rect.get_center().x) * float(dir) / float(h["speed"])
	if lead > 0.0 and lead < 0.9:
		var c := Vector2(entry_x, -float(h["d"]))
		var a := 1.0 if App.reduced_motion() else 0.55 + 0.45 * sin(clock * 22.0)
		d.draw_circle(c, 15.0, Draw.alpha(Pal.INK, 0.85))
		Draw.triangle(d, c + Vector2(-6.0 * dir, -8), c + Vector2(-6.0 * dir, 8), c + Vector2(8.0 * dir, 0), Draw.alpha(Pal.DANGER, a))
