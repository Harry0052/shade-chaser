extends Screen
## The run itself: owns the RunSession, turns thumb drags into steering, steps
## the simulation at a fixed 60 Hz and turns its events into sound, particles
## and HUD feedback. No game rules live here.

const DEAD_ZONE := 8.0     ## px the thumb may wander before it counts as steering
const FULL_TILT := 56.0    ## px of drag for full speed in a direction
const REASON_TEXT := {"heat": "OVERHEATED", "vent": "STEAM VENT", "cart": "HIT BY A CART"}

var session: RunSession
var sim: ShadeSim
var view: StreetView
var hud: GameHud
var coach: Coach
var clock: SimClock = SimClock.new()
## When true the reference auto-player steers (demo / play-test bot).
var autoplay: bool = false

var _bot: ShadeAutopilot
var _prev_pos: Vector2 = Vector2.ZERO
var _touch_index: int = -1
var _origin: Vector2 = Vector2.ZERO
var _tutorial: bool = false
var _tutorial_chunk: int = 0
var _steered: bool = false
var _sped: bool = false
var _over: bool = false
var _over_left: float = 0.0
var _started: bool = false
var _intro: KitModal
var _hint_text: String = ""
var _hint_left: float = 0.0
var _results_sent: bool = false
var _heat_fx: Control
var _flash: ColorRect
var _time: float = 0.0


func _enter() -> void:
	GameData.ensure_loaded()
	var want_resume := bool(screen_args.get("resume", false)) and Progress.has_resumable_session(Save.data)
	_tutorial = not bool(Save.data["tutorial_complete"]) and not want_resume
	session = RunSession.resume(Save.data) if want_resume else RunSession.start_new(Save.data, _tutorial)
	sim = session.sim
	Save.commit()
	_bot = ShadeAutopilot.new(sim)
	_prev_pos = sim.pos
	_tutorial_chunk = sim.street.first_index()

	view = StreetView.new()
	view.name = "StreetView"
	add_child(view)
	view.setup(sim, Progress.find_item(session.district), Progress.equipped_item(Save.data, "shoes"), session.assist)

	_heat_fx = Control.new()
	_heat_fx.name = "HeatVignette"
	_heat_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_heat_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heat_fx.draw.connect(_draw_heat_fx)
	add_child(_heat_fx)
	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Draw.alpha(Pal.COOL, 0.0)
	add_child(_flash)

	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.pause_pressed.connect(func() -> void: App.pause())
	coach = Coach.new()
	coach.name = "Coach"
	add_child(coach)
	get_viewport().size_changed.connect(_on_resized)
	App.paused_changed.connect(_on_paused_changed)
	_on_resized()
	hud.refresh(sim)

	Audio.play_music("theme")
	App.set_state("TUTORIAL" if _tutorial else "PLAYING")
	if _tutorial and not bool(screen_args.get("skip_intro", false)):
		_show_intro()
	else:
		_started = true
		if session.resumed:
			hud.banner("RUN RESUMED", Pal.COOL)


func _on_resized() -> void:
	if view == null:
		return
	view.set_view_size(size if size.x > 0.0 else App.viewport_size())
	view.update_view(0.0, 1.0, sim.pos)


func _on_paused_changed(paused: bool) -> void:
	if paused:
		_save_checkpoint()
	elif sim != null:
		sim.auto_run = bool(Save.setting("auto_run", false))  # may have been changed in Settings
	_end_touch()  # a finger lifted while the pause menu was open must not keep steering


## The short onboarding card shown before the very first run.
func _show_intro() -> void:
	_intro = KitModal.new("Shadow training", true, 340.0)
	_intro.name = "IntroModal"
	for line in [["sun", "Sunlight fills your HEAT meter"], ["shade", "Shadows cool you down"], ["hand", "DRAG to steer between shadows"]]:
		var row := UI.hbox(14)
		var kind := str(line[0])
		if kind == "hand":
			var ic := KitIcon.new("hand", Pal.NEUTRAL, 30)
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(ic)
		else:
			row.add_child(StateIcon.new(kind, 30.0))
		var text := UI.label(str(line[1]), 18, Pal.NEUTRAL, true, HORIZONTAL_ALIGNMENT_LEFT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # wrap inside the card on narrow phones
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		_intro.add(row)
	_intro.add_button("Let's go", "primary", "go")
	App.push_modal(_intro)
	_intro.closed.connect(func(_r: String) -> void:
		_intro = null
		_started = true)
	var auto := create_tween()  # bound to this screen, so it cannot fire after the screen is gone
	auto.tween_interval(3.5)
	auto.tween_callback(func() -> void:
		if _intro != null and is_instance_valid(_intro):
			_intro.close("timeout"))


# ---- input -----------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if not _started or _over or autoplay or sim == null:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index < 0:
			_touch_index = touch.index
			_origin = touch.position
			sim.set_input(Vector2.ZERO, true)
			hud.set_stick(true, _origin, _origin)
		elif not touch.pressed and touch.index == _touch_index:
			_end_touch()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_steer(drag.position)


## Relative ("floating") stick: the thumb's offset from where it first touched.
## Up = sprint, down = slow to a crawl, sideways = strafe.
func _steer(at: Vector2) -> void:
	var d := at - _origin
	var reach := FULL_TILT * 1.5
	if d.length() > reach:  # the stick follows a thumb that drifts far, so reversing is always quick
		_origin = at - d.normalized() * reach
		d = at - _origin
	var dir := Vector2.ZERO
	if d.length() > DEAD_ZONE:
		dir = Vector2(clampf(d.x / FULL_TILT, -1.0, 1.0), clampf(-d.y / FULL_TILT, -1.0, 1.0))
		if absf(dir.x) > 0.3:
			_steered = true
		if absf(dir.y) > 0.5:
			_sped = true
	sim.set_input(dir, true)
	hud.set_stick(true, _origin, at)


func _end_touch() -> void:
	_touch_index = -1
	if sim != null and not autoplay:
		sim.set_input(Vector2.ZERO, false)
	if hud != null:
		hud.set_stick(false, Vector2.ZERO, Vector2.ZERO)


func on_back() -> bool:
	return false  # default handling: dialogs close first, otherwise App pauses the run


# ---- frame loop -------------------------------------------------------------------
func _process(delta: float) -> void:
	if sim == null:
		return
	_time += delta
	if _over:
		_over_left -= delta
		view.update_view(delta, 1.0, sim.pos)
		if _over_left <= 0.0:
			_after_death()
		return
	if _started:
		var steps := clock.advance(delta)
		for i in steps:
			if autoplay:
				_bot.act()
			_prev_pos = sim.pos
			sim.step()
			_drain_events()
			if sim.dead:
				break
		if steps > 0 and not sim.dead:
			_after_step()
	view.update_view(delta, clock.alpha() if _started else 1.0, _prev_pos)
	hud.refresh(sim)
	_update_coach(delta)
	if sim.heat >= 60.0 or _heat_fx.has_meta("lit"):
		_heat_fx.queue_redraw()


func _after_step() -> void:
	if _tutorial and sim.street.chunk_index_at(sim.pos.y) > _tutorial_chunk:
		_tutorial = false
		session.end_tutorial()
		Save.data["tutorial_complete"] = true
		App.set_state("PLAYING")
		coach.hide_hint()
		hud.banner("TRAINING DONE", Pal.MINT)
		Audio.play("streak")
	if session.maybe_checkpoint(Save.data):
		Save.commit()


func _drain_events() -> void:
	if sim.events.is_empty():
		return
	var events := sim.events.duplicate()
	sim.events.clear()
	for e in events:
		_on_event(e)


func _on_event(e: Dictionary) -> void:
	var at: Vector2 = e["pos"]
	var screen := view.world_to_screen(at)
	var reduced := App.reduced_motion()
	match str(e["type"]):
		"enter_shade":
			Audio.play("shade_in", -7.0, 1.0, 0.04)
			view.fx.dust(StreetView.ds(at), Draw.alpha(Pal.COOL, 0.7), 5)
		"leave_shade":
			view.start_cool_prints()
		"hop":
			var streak := int(e["streak"])
			Audio.play("hop", -3.0, 1.0 + minf(float(streak), 10.0) * 0.05)
			App.haptic(10)
			hud.pop(screen + Vector2(0, -46), "+%d" % (int(sim.t["score"]["hop"]) * sim.multiplier()), Pal.COOL, 20.0)
			if streak == 5 or streak == 10:
				Audio.play("streak")
				hud.banner("%d HOPS!" % streak, Pal.COOL)
		"relief":
			# the signature moment: reaching shade at 90+ heat
			Audio.play("relief")
			App.haptic(40)
			hud.banner("RELIEF  +%d" % int(sim.t["score"]["relief"]), Pal.COOL)
			view.fx.emit(StreetView.ds(at), 22, [Pal.COOL, Pal.NEUTRAL], 190.0, 0.8, 120.0, Burst.Shape.CIRCLE, 5.0)
			if not reduced:
				view.relief_ring(at)
				_flash_screen(Pal.COOL, 0.38, 0.6)
				Fx.slowmo(get_tree(), 0.4, 0.45)
		"streak_lost":
			Audio.play("streak_lost", -6.0)
			hud.pop(screen + Vector2(0, -46), "Streak lost - keep hopping", Pal.TEXT_DIM, 16.0)
		"warn":
			Audio.play("warn")
			App.haptic(25)
			hud.banner("TOO HOT - FIND SHADE", Pal.DANGER)
		"water":
			Audio.play("water")
			App.haptic(14)
			view.fx.sparkle(StreetView.ds(e["at"]), Pal.COOL, 10)
			hud.pop(view.world_to_screen(e["at"]) + Vector2(0, -34), "WATER  -%d heat" % int(sim.t["water_cool"]), Pal.COOL, 19.0)
		"die":
			_on_death(str(e["reason"]))


func _flash_screen(color: Color, alpha: float, secs: float) -> void:
	_flash.color = Draw.alpha(color, alpha)
	var tw := _flash.create_tween()
	tw.tween_property(_flash, "color:a", 0.0, secs)


func _save_checkpoint() -> void:
	if session != null and not session.is_finished() and not sim.dead:
		Progress.checkpoint(Save.data, session.run_id, sim.checkpoint())
		Save.commit()


func _on_death(reason: String) -> void:
	_end_touch()
	Engine.time_scale = 1.0
	Audio.play("die")
	App.haptic(60)
	coach.hide_hint()
	hud.banner(str(REASON_TEXT.get(reason, "RUN OVER")), Pal.DANGER)
	view.fx.emit(StreetView.ds(sim.pos), 18, [Pal.DANGER, Pal.SAND, Pal.NEUTRAL], 240.0, 0.7, 200.0, Burst.Shape.CIRCLE, 6.0)
	if not App.reduced_motion():
		view.shake(9.0, 0.4)
		_flash_screen(Pal.DANGER, 0.3, 0.5)
	_over = true
	_over_left = 0.9 if _tutorial else 1.15


func _after_death() -> void:
	if _tutorial:  # no game over while learning: back to the first shadow
		_over = false
		sim.revive(_tutorial_chunk)
		sim.events.clear()
		_prev_pos = sim.pos
		view.setup(sim, view.district, view.shoes, view.parasol)
		clock.reset()
		_show_hint("No worries - try that again", 2.4)
		return
	if _results_sent:
		return
	_results_sent = true
	var summary := session.summary()
	var banked := session.finish(Save.data)
	var journal := Progress.take_new_journal(Save.data)
	Save.flush()
	App.set_state("RESULTS")
	App.go("results", {"summary": summary, "banked": banked, "journal": journal})


## Pause-menu actions (see main.gd for the menu itself).
func restart() -> void:
	if _results_sent:
		return
	_results_sent = true
	session.finish(Save.data)
	Progress.take_new_journal(Save.data)
	Save.flush()
	App.go("game", {})


func leave_to_home() -> void:
	_save_checkpoint()
	Save.flush()
	App.go("home")


# ---- tutorial / hints ----------------------------------------------------------------
func _show_hint(text: String, secs: float) -> void:
	_hint_text = text
	_hint_left = secs


func _update_coach(delta: float) -> void:
	var anchor := Vector2(size.x * 0.5, size.y * 0.94)
	_hint_left = maxf(0.0, _hint_left - delta)
	if _hint_left > 0.0:
		coach.show_hint(_hint_text, anchor, "none")
		return
	if _tutorial and _started and not sim.dead:
		if not _steered:
			coach.show_hint("DRAG left and right to steer", anchor, "drag_h")
			return
		if not sim.shaded:
			coach.show_hint("Sunlight heats you up - reach the next shadow!", anchor, "none")
			return
		if sim.hops < 1:
			coach.show_hint("Safe in the shade. Now head for the next shadow", anchor, "none")
			return
		if not _sped:
			coach.show_hint("Push UP to sprint, pull DOWN to slow", anchor, "drag_v")
			return
		if sim.waters < 1:
			coach.show_hint("Water bottles cool you off fast", anchor, "none")
			return
	coach.hide_hint()


## Edge glow that builds from 60 heat: the screen itself says "find shade".
func _draw_heat_fx() -> void:
	var k := clampf((sim.heat - 60.0) / 40.0, 0.0, 1.0) if sim != null and not sim.dead else 0.0
	if k <= 0.0:
		_heat_fx.remove_meta("lit")
		return
	_heat_fx.set_meta("lit", true)
	var pulse := 1.0 if App.reduced_motion() or sim.heat < 80.0 else 0.8 + 0.2 * sin(_time * 9.0)
	var inner := Draw.alpha(Pal.DANGER, 0.0)
	var outer := Draw.alpha(Pal.DANGER, 0.5 * k * pulse)
	var w := size.x
	var h := size.y
	var band := minf(w, h) * 0.22
	var cols := PackedColorArray([outer, outer, inner, inner])
	_heat_fx.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, band), Vector2(0, band)]), cols)
	_heat_fx.draw_polygon(PackedVector2Array([Vector2(0, h), Vector2(w, h), Vector2(w, h - band), Vector2(0, h - band)]), cols)
	_heat_fx.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(0, h), Vector2(band, h), Vector2(band, 0)]), cols)
	_heat_fx.draw_polygon(PackedVector2Array([Vector2(w, 0), Vector2(w, h), Vector2(w - band, h), Vector2(w - band, 0)]), cols)
