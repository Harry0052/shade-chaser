class_name GameHud
extends Control
## In-run HUD: score and pause on top, the heat meter under them (the one
## number that matters, readable at a glance), then distance / time / streak.

signal pause_pressed

var _score: Label
var _info: Label
var _meter: Control
var _streak: Control
var _pause: KitButton
var _float_host: Control
var _stick: Control

var heat: float = 0.0
var shaded: bool = false
var streak: int = 0
var streak_cap: int = 10
var camp_left: float = 1.0
var stick_origin: Vector2 = Vector2.ZERO
var stick_pos: Vector2 = Vector2.ZERO
var stick_on: bool = false
var _clock: float = 0.0
var _last_score: int = -1
var _last_info: String = ""
var _recent: Array[Dictionary] = []


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_stick = Control.new()
	_stick.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick.draw.connect(_draw_stick)
	add_child(_stick)
	_float_host = Control.new()
	_float_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_float_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_float_host)

	var safe := UI.safe_area(12.0, 560.0)
	add_child(safe)
	var col := UI.vbox(6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(col)
	var top := UI.hbox(8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	_score = UI.title("0", 36, Pal.NEUTRAL)
	_score.name = "ScoreLabel"
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_outline(_score)
	top.add_child(_score)
	top.add_child(UI.spacer(true))
	_pause = UI.icon_button("pause", 52.0, "secondary")
	_pause.name = "PauseButton"
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	top.add_child(_pause)

	_meter = Control.new()
	_meter.name = "HeatMeter"
	_meter.custom_minimum_size = Vector2(0, 38)
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.draw.connect(_draw_meter)
	col.add_child(_meter)

	var row := UI.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	_info = UI.label("0 m", 17, Pal.NEUTRAL, true, HORIZONTAL_ALIGNMENT_LEFT)
	_info.name = "InfoLabel"
	_outline(_info)
	row.add_child(_info)
	row.add_child(UI.spacer(true))
	_streak = Control.new()
	_streak.name = "StreakBadge"
	_streak.custom_minimum_size = Vector2(120, 30)
	_streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_streak.draw.connect(_draw_streak)
	row.add_child(_streak)


func _outline(l: Label) -> void:
	l.add_theme_color_override("font_outline_color", Draw.alpha(Pal.INK, 0.9))
	l.add_theme_constant_override("outline_size", 7)


func _process(delta: float) -> void:
	_clock += delta
	if heat >= 80.0 and not App.reduced_motion():
		_meter.queue_redraw()


func refresh(sim: ShadeSim) -> void:
	if sim.score != _last_score:
		_last_score = sim.score
		_score.text = str(sim.score)
	var info := "%d m   %d:%02d" % [sim.meters, int(sim.time) / 60, int(sim.time) % 60]
	if info != _last_info:
		_last_info = info
		_info.text = info
	var camp := clampf(1.0 - sim.camp_time / float(sim.t["camp_seconds"]), 0.0, 1.0) if sim.shaded else 1.0
	if not is_equal_approx(heat, sim.heat) or shaded != sim.shaded:
		heat = sim.heat
		shaded = sim.shaded
		_meter.queue_redraw()
	if streak != sim.streak or not is_equal_approx(camp_left, camp):
		if sim.streak > streak:
			Fx.punch(_streak, 0.14, 0.2)
		streak = sim.streak
		streak_cap = int(sim.t["streak_cap"])
		camp_left = camp
		_streak.queue_redraw()


func set_stick(on: bool, origin: Vector2, at: Vector2) -> void:
	stick_on = on
	stick_origin = origin
	stick_pos = at
	_stick.queue_redraw()


func pop(screen_pos: Vector2, text: String, color: Color, size: float = 22.0) -> void:
	var sz := App.viewport_size()
	var now := Time.get_ticks_msec()
	var p := Vector2(clampf(screen_pos.x, 90.0, sz.x - 90.0), clampf(screen_pos.y, 190.0, sz.y - 60.0))
	_recent = _recent.filter(func(r: Dictionary) -> bool: return now - int(r["msec"]) < 600)
	var moved := true
	while moved:
		moved = false
		for r in _recent:
			var other: Vector2 = r["pos"]
			if absf(other.x - p.x) < 190.0 and absf(other.y - p.y) < 34.0:
				p.y = other.y - 34.0
				moved = true
	p.y = maxf(p.y, 190.0)
	_recent.append({"pos": p, "msec": now})
	Fx.float_text(_float_host, p, text, color, size)


func banner(text: String, color: Color) -> void:
	var sz := App.viewport_size()
	Fx.float_text(_float_host, Vector2(sz.x * 0.5, sz.y * 0.36), text, color, 32.0, 30.0)


func _draw_meter() -> void:
	var w := _meter.size.x
	var h := _meter.size.y
	var bar := Rect2(44.0, 9.0, w - 44.0 - 92.0, 20.0)
	var col := Pal.heat_color(heat)
	# state chip on the left: SUN (heating, arrow up) or SHADE (cooling, arrow down)
	_meter.draw_circle(Vector2(19, h * 0.5), 18.0, Draw.alpha(Pal.INK, 0.8))
	if shaded:
		StreetArt.shade_icon(_meter, Vector2(19, h * 0.5 - 1.0), 11.0, Pal.COOL)
	else:
		StreetArt.sun_icon(_meter, Vector2(19, h * 0.5), 12.5, Pal.SAND)
	Draw.rounded_rect(_meter, bar.grow(3.0), Draw.alpha(Pal.INK, 0.8), 13.0)
	Draw.rounded_rect(_meter, bar, Draw.alpha(Pal.NEUTRAL, 0.16), 10.0)
	var fill_w := maxf(bar.size.y, bar.size.x * clampf(heat / 100.0, 0.0, 1.0))
	var pulse := 1.0
	if heat >= 80.0 and not App.reduced_motion():
		pulse = 0.75 + 0.25 * sin(_clock * 12.0)
	Draw.rounded_rect(_meter, Rect2(bar.position, Vector2(fill_w, bar.size.y)), Draw.alpha(col, pulse), 10.0)
	for k in [0.25, 0.5, 0.75]:
		var x: float = bar.position.x + bar.size.x * float(k)
		_meter.draw_line(Vector2(x, bar.position.y + 3), Vector2(x, bar.end.y - 3), Draw.alpha(Pal.INK, 0.45), 1.5)
	# number + trend arrow on the right
	var font: Font = UI.font_bold
	var label := "%d" % int(round(heat))
	var tx := w - 84.0
	_meter.draw_string_outline(font, Vector2(tx, 26.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(20), 7, Draw.alpha(Pal.INK, 0.9))
	_meter.draw_string(font, Vector2(tx, 26.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(20), col if heat >= 60.0 else Pal.NEUTRAL)
	var ax := w - 22.0
	var ay := h * 0.5
	_meter.draw_circle(Vector2(ax, ay), 14.0, Draw.alpha(Pal.INK, 0.8))
	if shaded:
		Draw.triangle(_meter, Vector2(ax - 7, ay - 4), Vector2(ax + 7, ay - 4), Vector2(ax, ay + 7), Pal.COOL)
	else:
		Draw.triangle(_meter, Vector2(ax - 7, ay + 4), Vector2(ax + 7, ay + 4), Vector2(ax, ay - 7), Pal.DANGER)


func _draw_streak() -> void:
	if streak <= 0:
		return
	var w := _streak.size.x
	var r := Rect2(0, 0, w, _streak.size.y)
	Draw.rounded_rect(_streak, r, Draw.alpha(Pal.INK, 0.8), 15.0)
	var font: Font = UI.font_bold
	# the number shown is the score multiplier the streak is worth (it stops growing at the cap)
	var text := "HOPS x%d" % mini(streak, streak_cap)
	_streak.draw_string(font, Vector2(12, 21), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(15), Pal.COOL if streak < streak_cap else Pal.SAND)
	# ring that empties while you linger in one patch of shade (the streak ends at zero)
	var c := Vector2(w - 16.0, 15.0)
	_streak.draw_arc(c, 8.5, 0.0, TAU, 20, Draw.alpha(Pal.NEUTRAL, 0.25), 3.0, true)
	if camp_left > 0.0:
		_streak.draw_arc(c, 8.5, -PI * 0.5, -PI * 0.5 + TAU * camp_left, 20, Pal.COOL if camp_left > 0.3 else Pal.DANGER, 3.0, true)


func _draw_stick() -> void:
	if not stick_on:
		return
	Draw.ring(_stick, stick_origin, 46.0, Draw.alpha(Pal.NEUTRAL, 0.35), 3.0)
	_stick.draw_circle(stick_origin, 6.0, Draw.alpha(Pal.NEUTRAL, 0.35))
	var knob := stick_origin + (stick_pos - stick_origin).limit_length(46.0)
	_stick.draw_circle(knob, 20.0, Draw.alpha(Pal.INK, 0.45))
	_stick.draw_circle(knob, 16.0, Draw.alpha(Pal.NEUTRAL, 0.55))
