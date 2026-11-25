class_name StreetArt
extends RefCounted
## Original top-down art drawn from shapes: the runner, pickups and hazards.
## Draw space: x across the street, y = -distance (north is up the screen).


static func runner(ci: CanvasItem, pos: Vector2, clock: float, speed: float, heat: float, shoes: Dictionary, parasol: bool, dead: bool = false, scale: float = 1.0) -> void:
	var shoe := Pal.hex(shoes.get("color", "F9F6EB"))
	var shirt := Pal.NEUTRAL.lerp(Pal.DANGER, clampf((heat - 55.0) / 45.0, 0.0, 0.75))
	var stride := 0.0 if dead else sin(clock * (6.0 + speed * 0.06)) * clampf(speed / 160.0, 0.25, 1.0)
	ci.draw_set_transform(pos, (clock * 7.0) if dead else 0.0, Vector2(scale, scale))
	Draw.ellipse(ci, Vector2(3, 4), Vector2(13, 10), Color(0, 0, 0, 0.22), 16)
	# feet
	for side in [-1.0, 1.0]:
		var foot := Vector2(side * 5.0, 2.0 - side * stride * 8.0)
		Draw.ellipse(ci, foot, Vector2(4.6, 6.4), Pal.INK, 12)
		Draw.ellipse(ci, foot, Vector2(3.2, 5.0), shoe, 12)
	# arms
	for side in [-1.0, 1.0]:
		var hand := Vector2(side * 12.5, 1.0 + side * stride * 6.0)
		ci.draw_circle(hand, 4.6, Pal.INK)
		ci.draw_circle(hand, 3.2, Color("E9B48A"))
	# torso
	ci.draw_circle(Vector2.ZERO, 11.6, Pal.INK)
	ci.draw_circle(Vector2.ZERO, 9.6, shirt)
	ci.draw_line(Vector2(-6.5, 3.5), Vector2(6.5, 3.5), Draw.darken(shirt, 0.2), 2.0)
	# head with a sun cap (the peak points the way the runner faces)
	ci.draw_circle(Vector2(0, -2.5), 7.6, Pal.INK)
	ci.draw_circle(Vector2(0, -2.5), 6.0, Pal.SAND)
	Draw.ellipse(ci, Vector2(0, -8.2), Vector2(5.2, 3.4), Pal.INK, 12)
	Draw.ellipse(ci, Vector2(0, -8.2), Vector2(4.0, 2.4), Draw.darken(Pal.SAND, 0.18), 12)
	if parasol and not dead:
		ci.draw_circle(Vector2(-2, -3), 21.0, Draw.alpha(Pal.INK, 0.5))
		for k in 8:
			var a0 := TAU * float(k) / 8.0
			var pts := PackedVector2Array([Vector2(-2, -3)])
			for q in 5:
				var a := a0 + TAU / 8.0 * float(q) / 4.0
				pts.append(Vector2(-2, -3) + Vector2(cos(a), sin(a)) * 19.0)
			ci.draw_colored_polygon(pts, Draw.alpha(Pal.DANGER if k % 2 == 0 else Pal.NEUTRAL, 0.72))
		ci.draw_circle(Vector2(-2, -3), 2.6, Pal.INK)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func water(ci: CanvasItem, pos: Vector2, clock: float, phase: float, reduced: bool) -> void:
	var bob := 0.0 if reduced else sin(clock * 3.0 + phase) * 2.0
	var c := pos + Vector2(0, bob)
	Draw.glow(ci, c, 26.0, Draw.alpha(Pal.COOL, 0.45), 14)
	Draw.rounded_rect(ci, Rect2(c.x - 8.5, c.y - 11.5, 17, 25), Pal.INK, 6.0)
	Draw.rounded_rect(ci, Rect2(c.x - 6.5, c.y - 9.5, 13, 21), Pal.COOL, 4.5)
	Draw.rounded_rect(ci, Rect2(c.x - 4.0, c.y - 15.5, 8, 6), Pal.INK, 2.0)
	Draw.rounded_rect(ci, Rect2(c.x - 2.6, c.y - 14.2, 5.2, 4), Pal.NEUTRAL, 1.2)
	ci.draw_rect(Rect2(c.x - 6.5, c.y - 2.0, 13, 5), Pal.NEUTRAL)
	ci.draw_line(Vector2(c.x - 3.5, c.y - 7.0), Vector2(c.x - 3.5, c.y + 8.0), Draw.alpha(Pal.NEUTRAL, 0.6), 1.6)


## A hot steam vent: a grate with a warning ring and rising heat ripples.
static func vent(ci: CanvasItem, pos: Vector2, r: float, clock: float, reduced: bool) -> void:
	Draw.glow(ci, pos, r + 22.0, Draw.alpha(Pal.DANGER, 0.3), 16)
	if not reduced:
		for k in 2:
			var grow := fposmod(clock * 0.7 + float(k) * 0.5, 1.0)
			Draw.ring(ci, pos, r + grow * 16.0, Draw.alpha(Pal.DANGER, 0.55 * (1.0 - grow)), 2.5)
	ci.draw_circle(pos, r + 3.0, Pal.INK)
	ci.draw_circle(pos, r, Pal.DANGER)
	ci.draw_circle(pos, r - 5.0, Color("5A2416"))
	for k in 3:
		var y := pos.y - r * 0.45 + float(k) * r * 0.45
		var half := sqrt(maxf(1.0, (r - 6.0) * (r - 6.0) - (y - pos.y) * (y - pos.y)))
		ci.draw_line(Vector2(pos.x - half, y), Vector2(pos.x + half, y), Pal.DANGER, 2.6)
	# warning mark above it: danger is a shape, not only a colour
	var m := pos + Vector2(0, -r - 15.0)
	Draw.triangle(ci, m + Vector2(-10, 8), m + Vector2(10, 8), m + Vector2(0, -9), Pal.INK)
	Draw.triangle(ci, m + Vector2(-6.5, 5.8), m + Vector2(6.5, 5.8), m + Vector2(0, -5), Pal.SAND)
	ci.draw_line(m + Vector2(0, -1.5), m + Vector2(0, 2.2), Pal.INK, 1.8)
	ci.draw_circle(m + Vector2(0, 4.2), 0.9, Pal.INK)


## A delivery cart seen from above, travelling along its lane.
static func cart(ci: CanvasItem, rect: Rect2, dir: int) -> void:
	Draw.rounded_rect(ci, Rect2(rect.position + Vector2(3, 5), rect.size), Color(0, 0, 0, 0.25), 8.0)
	Draw.rounded_rect(ci, rect.grow(2.5), Pal.INK, 9.0)
	Draw.rounded_rect(ci, rect, Pal.DANGER, 7.0)
	var x := rect.position.x + 10.0
	while x < rect.end.x - 14.0:
		ci.draw_line(Vector2(x, rect.end.y - 3), Vector2(x + 9, rect.position.y + 3), Pal.NEUTRAL, 3.5)
		x += 13.0
	var nose := rect.end.x - 9.0 if dir > 0 else rect.position.x + 9.0
	Draw.rounded_rect(ci, Rect2(nose - 6.0, rect.position.y + 5.0, 12.0, rect.size.y - 10.0), Pal.INK, 4.0)
	for wy in [rect.position.y - 2.0, rect.end.y + 2.0]:
		for wx in [rect.position.x + 14.0, rect.end.x - 14.0]:
			Draw.rounded_rect(ci, Rect2(wx - 6, wy - 2.5, 12, 5), Pal.INK, 2.0)


static func sun_icon(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	ci.draw_circle(c, r * 0.5, color)
	for k in 8:
		var a := TAU * float(k) / 8.0
		ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.72, c + Vector2(cos(a), sin(a)) * r, color, maxf(1.6, r * 0.16), true)


static func shade_icon(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	# a little parasol
	var pts := PackedVector2Array()
	for k in 13:
		var a := PI + PI * float(k) / 12.0
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * 0.9 + r * 0.1))
	ci.draw_colored_polygon(pts, color)
	ci.draw_line(c + Vector2(0, r * 0.1), c + Vector2(0, r), color, maxf(1.6, r * 0.16), true)


static func drop_icon(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	ci.draw_circle(c + Vector2(0, r * 0.25), r * 0.62, color)
	Draw.triangle(ci, c + Vector2(-r * 0.55, r * 0.05), c + Vector2(r * 0.55, r * 0.05), c + Vector2(0, -r), color)
