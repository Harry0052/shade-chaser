class_name StateIcon
extends Control
## Small drawn glyphs used in menus: sun, shade (awning), water drop.

var kind: String = "sun"
var tint: Color = Color(0, 0, 0, 0)


func _init(p_kind: String = "sun", p_size: float = 28.0, p_tint: Color = Color(0, 0, 0, 0)) -> void:
	kind = p_kind
	tint = p_tint
	custom_minimum_size = Vector2(p_size, p_size)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	var custom := tint.a > 0.0
	match kind:
		"sun":
			StreetArt.sun_icon(self, c, r * 0.9, tint if custom else Pal.SAND)
		"shade":
			StreetArt.shade_icon(self, c, r * 0.8, tint if custom else Pal.COOL)
		"drop":
			StreetArt.drop_icon(self, c, r * 0.9, tint if custom else Pal.COOL)
