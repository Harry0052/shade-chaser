class_name ChunkGround
extends Node2D
## Static ground art for one street chunk (paving, side buildings, cart-lane
## markings). Drawn once and cached; nodes are pooled by StreetView.

var chunk: Dictionary = {}
var district: Dictionary = {}
var _t: Dictionary = {}
var _span: float = 390.0


func setup(p_chunk: Dictionary, p_district: Dictionary, tuning: Dictionary, visible_width: float) -> void:
	chunk = p_chunk
	district = p_district
	_t = tuning
	_span = maxf(390.0, visible_width)
	visible = true
	queue_redraw()


func _hash(a: int, b: int) -> float:
	var h: int = (int(chunk.get("i", 0)) * 374761393 + a * 668265263 + b * 1013904223) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return float((h ^ (h >> 16)) & 0xFFFF) / 65536.0


func _draw() -> void:
	if chunk.is_empty():
		return
	var d0 := float(chunk["d0"])
	var d1 := float(chunk["d1"])
	var x0 := float(_t["street_x0"])
	var x1 := float(_t["street_x1"])
	var ground := Pal.hex(district.get("ground", "F6D06F"))
	var alt := Pal.hex(district.get("ground_alt", "EFC45E"))
	var line := Pal.hex(district.get("line", "E2B24C"))
	var side := Pal.hex(district.get("side", "D9A94A"))
	var top := -d1
	var height := d1 - d0
	var extra := (_span - 390.0) * 0.5 + 40.0

	# sun-bleached paving: big slabs in two close tones
	draw_rect(Rect2(x0, top, x1 - x0, height + 1.0), ground)
	var slab := 95.0
	var row := 0
	var y := d0
	while y < d1:
		var col := 0
		var x := x0
		while x < x1:
			if (row + col + int(chunk["i"])) % 2 == 0:
				draw_rect(Rect2(x, -(minf(y + slab, d1)), minf(slab, x1 - x), minf(slab, d1 - y)), alt)
			x += slab
			col += 1
		y += slab
		row += 1
	y = d0
	while y < d1:
		draw_line(Vector2(x0, -y), Vector2(x1, -y), line, 2.0)
		y += slab
	var gx := x0 + slab
	while gx < x1:
		draw_line(Vector2(gx, top), Vector2(gx, -d0), line, 2.0)
		gx += slab

	# cart lanes: striped crossing with travel-direction chevrons
	for h in chunk["hazards"]:
		if str(h["kind"]) != "cart":
			continue
		var lane := float(h["d"])
		var half := float(_t["lane_half"])
		draw_rect(Rect2(x0, -(lane + half), x1 - x0, half * 2.0), Draw.alpha(Pal.DANGER, 0.2))
		Draw.dashed_line(self, Vector2(x0, -(lane + half)), Vector2(x1, -(lane + half)), Draw.alpha(Pal.DANGER, 0.9), 3.0, 12.0, 9.0)
		Draw.dashed_line(self, Vector2(x0, -(lane - half)), Vector2(x1, -(lane - half)), Draw.alpha(Pal.DANGER, 0.9), 3.0, 12.0, 9.0)
		var dir := float(int(h["dir"]))
		var cx := x0 + 46.0
		while cx < x1 - 30.0:
			draw_polyline(PackedVector2Array([Vector2(cx - 6.0 * dir, -lane - 9.0), Vector2(cx + 6.0 * dir, -lane), Vector2(cx - 6.0 * dir, -lane + 9.0)]), Draw.alpha(Pal.DANGER, 0.55), 3.0, true)
			cx += 58.0

	# side buildings (rooftops seen from above) fill the screen edges
	for side_sign in [-1.0, 1.0]:
		var edge: float = x0 if side_sign < 0.0 else x1
		var outer: float = edge + float(side_sign) * (28.0 + extra)
		var left: float = minf(edge, outer)
		draw_rect(Rect2(left, top, absf(outer - edge), height + 1.0), side)
		var by := d0
		var k := 0
		while by < d1:
			var bh: float = 110.0 + _hash(k, int(side_sign) + 3) * 110.0
			var roof := Rect2(left + 4.0, -(minf(by + bh, d1)) + 4.0, absf(outer - edge) - 8.0, minf(bh, d1 - by) - 8.0)
			if roof.size.y > 16.0:
				Draw.rounded_rect(self, roof, Draw.darken(side, 0.07 + 0.08 * _hash(k, 9)), 5.0)
				Draw.rounded_rect(self, Rect2(roof.position + Vector2(5, 5), Vector2(minf(14.0, roof.size.x - 10.0), 10.0)), Draw.darken(side, 0.25), 2.0)
			by += bh
			k += 1
		draw_line(Vector2(edge, top), Vector2(edge, -d0), Draw.darken(side, 0.35), 4.0)

	# a few flat plaza details (never where shade, lanes or pickups are, purely decor)
	for k in 3:
		var px := lerpf(x0 + 50.0, x1 - 50.0, _hash(k, 21))
		var pd := lerpf(d0 + 60.0, d1 - 60.0, _hash(k, 22))
		draw_arc(Vector2(px, -pd), 16.0 + 10.0 * _hash(k, 23), 0.0, TAU, 28, Draw.alpha(line, 0.9), 2.0, true)
