class_name GameData
extends RefCounted
## Loads the authored JSON content (tuning, street layouts, unlock catalog).

static var tuning: Dictionary = {}
static var layouts: Dictionary = {}
static var catalog: Dictionary = {}


static func load_all() -> void:
	tuning = read_json("res://data/tuning.json")
	layouts = read_json("res://data/layouts.json")
	catalog = read_json("res://data/catalog.json")


static func ensure_loaded() -> void:
	if tuning.is_empty():
		load_all()


static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameData: %s is missing or not a JSON object" % path)
		return {}
	return parsed


## A fresh street for one run.
static func make_director(seed_value: int, district: String = "district_plaza", with_tutorial: bool = false) -> ShadeDirector:
	ensure_loaded()
	return ShadeDirector.new(seed_value, tuning, layouts, district, with_tutorial)
