class_name StreetBackdrop
extends Control
## A live, non-interactive street behind the menus: the reference player
## hopping from shadow to shadow. Dimmed so menu text stays readable.

var _district: Dictionary
var _shoes: Dictionary
var _parasol: bool = false
var _dim: float = 0.5
var _seed: int = 5
var _sim: ShadeSim
var _bot: ShadeAutopilot
var _view: StreetView
var _veil: Control
var _clock: SimClock = SimClock.new()
var _prev: Vector2 = Vector2.ZERO


func _init(district: Dictionary = {}, shoes: Dictionary = {}, parasol: bool = false, dim: float = 0.5) -> void:
	_district = district
	_shoes = shoes
	_parasol = parasol
	_dim = dim
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	_view = StreetView.new()
	_view.runner_from_bottom = 0.46
	add_child(_view)
	_veil = Control.new()
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.draw.connect(_draw_veil)
	add_child(_veil)
	resized.connect(_on_resized)
	_restart()
	_on_resized()


func set_look(district: Dictionary, shoes: Dictionary, parasol: bool) -> void:
	_district = district
	_shoes = shoes
	_parasol = parasol
	_restart()


func _restart() -> void:
	GameData.ensure_loaded()
	var street := GameData.make_director(_seed, str(_district.get("id", "district_plaza")), false)
	_sim = ShadeSim.new(GameData.tuning, street, 0)
	_bot = ShadeAutopilot.new(_sim)
	_prev = _sim.pos
	_clock.reset()
	if _view != null:
		_view.setup(_sim, _district, _shoes, _parasol)
		_view.update_view(0.0, 1.0, _prev)


func _on_resized() -> void:
	if _view == null:
		return
	_view.set_view_size(size if size.x > 0.0 else App.viewport_size())
	_view.update_view(0.0, 1.0, _prev)
	_veil.queue_redraw()


func _process(delta: float) -> void:
	if _sim == null or App.reduced_motion():
		return
	for i in _clock.advance(delta):
		_bot.act()
		_prev = _sim.pos
		_sim.step()
		_sim.events.clear()
		if _sim.dead:
			_seed = 1 + (_seed % 40)
			_restart()
			return
	_view.update_view(delta, _clock.alpha(), _prev)


func _draw_veil() -> void:
	var r := Rect2(Vector2.ZERO, size)
	Draw.v_gradient(_veil, r, [Draw.alpha(Pal.SHADE_DARK, minf(1.0, _dim + 0.42)), Draw.alpha(Pal.SHADE_DARK, minf(1.0, _dim + 0.3)),
		Draw.alpha(Pal.SHADE_DARK, _dim * 0.5), Draw.alpha(Pal.SHADE_DARK, _dim * 0.75), Draw.alpha(Pal.SHADE_DARK, minf(1.0, _dim + 0.42))])
