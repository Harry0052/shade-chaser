class_name Pal
extends RefCounted
## Shade Chaser colour tokens (from the blueprint) and the shades derived from them.

const SAND := Color("F6D06F")
const SHADE := Color("173A47")
const DANGER := Color("FF7448")
const NEUTRAL := Color("F9F6EB")
## Derived: the "cool" accent for water, footprints and the shade state.
const COOL := Color("7FD0DE")
const SHADE_DARK := Color("0E2832")
const SURFACE := Color("1F4A59")
const SURFACE_ALT := Color("2B6073")
const OUTLINE := Color("3F7A8E")
const TEXT_DIM := Color("A9C7CF")
const MINT := Color("8FD6A6")
const INK := Color("0B1E26")


static func ui() -> Dictionary:
	return {
		"bg": SHADE, "surface": SURFACE, "surface_alt": SURFACE_ALT,
		"primary": SAND, "on_primary": Color("2A2205"),
		"accent": COOL, "on_accent": Color("06262E"),
		"text": NEUTRAL, "text_dim": TEXT_DIM,
		"danger": DANGER, "success": MINT, "outline": OUTLINE,
	}


## Heat colour ramp: sand when cool, danger when hot.
static func heat_color(heat: float) -> Color:
	return SAND.lerp(DANGER, clampf((heat - 35.0) / 55.0, 0.0, 1.0))


static func hex(value: Variant) -> Color:
	return Color(str(value))
