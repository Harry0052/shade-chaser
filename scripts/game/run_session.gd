class_name RunSession
extends RefCounted
## One run from start (or resume) to the banked result.

var sim: ShadeSim
var street: ShadeDirector
var run_id: int = 0
var seed_value: int = 0
var district: String = "district_plaza"
var assist: bool = false
var with_tutorial: bool = false
var resumed: bool = false
var banked: Dictionary = {}

var _finished: bool = false
var _last_chunk: int = 0


static func start_new(save: Dictionary, with_tutorial_chunk: bool = false) -> RunSession:
	GameData.ensure_loaded()
	Progress.bank_interrupted(save)
	var s := RunSession.new()
	s.run_id = Progress.begin_run(save)
	var session: Dictionary = save["session"]
	s.seed_value = int(session["seed"])
	s.district = str(session["district"])
	s.assist = bool(session["assist"])
	s.with_tutorial = with_tutorial_chunk
	s.street = GameData.make_director(s.seed_value, s.district, with_tutorial_chunk)
	s.sim = ShadeSim.new(GameData.tuning, s.street, 0)
	s._configure(save)
	if with_tutorial_chunk:
		s.sim.heat_scale *= float(GameData.tuning["tutorial_heat_scale"])
	return s


static func resume(save: Dictionary) -> RunSession:
	GameData.ensure_loaded()
	if not Progress.has_resumable_session(save):
		return start_new(save)
	var session: Dictionary = save["session"]
	var s := RunSession.new()
	s.resumed = true
	s.run_id = int(session["run_id"])
	s.seed_value = int(session["seed"])
	s.district = str(session["district"])
	s.assist = bool(session["assist"])
	s.street = GameData.make_director(s.seed_value, s.district, false)
	s.sim = ShadeSim.new(GameData.tuning, s.street, int(session["chunk"]))
	s.sim.apply_checkpoint(session)
	s._last_chunk = int(session["chunk"])
	s._configure(save)
	return s


func _configure(save: Dictionary) -> void:
	sim.auto_run = bool((save["settings"] as Dictionary).get("auto_run", false))
	sim.heat_scale = float(GameData.tuning["parasol_heat_scale"]) if assist else 1.0


## Shadow-training is over: heat rises at the normal rate from here on.
func end_tutorial() -> void:
	with_tutorial = false
	sim.heat_scale = float(GameData.tuning["parasol_heat_scale"]) if assist else 1.0


func retry(save: Dictionary) -> RunSession:
	finish(save)
	return RunSession.start_new(save, false)


## Saves a checkpoint when the runner enters a new chunk. Returns true if it did.
func maybe_checkpoint(save: Dictionary) -> bool:
	if _finished or sim.dead:
		return false
	var chunk := street.chunk_index_at(sim.pos.y)
	if chunk <= _last_chunk:
		return false
	_last_chunk = chunk
	Progress.checkpoint(save, run_id, sim.checkpoint())
	return true


func summary() -> Dictionary:
	return {"run_id": run_id, "score": sim.score, "meters": sim.meters, "waters": sim.waters, "hops": sim.hops,
		"best_streak": sim.best_streak, "reliefs": sim.reliefs, "time": int(sim.time), "reason": sim.death_reason,
		"district": district, "assist": assist}


func finish(save: Dictionary) -> Dictionary:
	if _finished:
		return banked
	_finished = true
	banked = Progress.bank_run(save, summary())
	return banked


func is_finished() -> bool:
	return _finished
