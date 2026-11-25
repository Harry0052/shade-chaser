extends Node
## Boot: load content and the save file, configure the UI kit, start the flow.


func _ready() -> void:
	GameData.load_all()
	Save.setup(Progress.DEFAULTS, Progress.SAVE_VERSION, Callable(), Progress.sanitize)
	var font: FontFile = load("res://assets/fonts/Outfit-Variable.ttf")
	UI.configure(Pal.ui(), UI.weight(font, 500), UI.weight(font, 700), UI.weight(font, 800), 18.0)
	UI.text_scale = 1.15 if bool(Save.setting("large_text", false)) else 1.0

	App.start(self, {
		"screens": {
			"home": load("res://scenes/home.tscn"),
			"game": load("res://scenes/game.tscn"),
			"results": load("res://scenes/results.tscn"),
			"map": load("res://scenes/map.tscn"),
			"journal": load("res://scenes/journal.tscn"),
		},
		"first": "home",
		"bg": Pal.SHADE,
		"pause_modal": _pause_modal,
		"how_to_play": _replay_tutorial,
		"extra_toggles": [{"label": "Auto-run", "key": "auto_run", "icon": "forward"}],
		"version": "Shade Chaser %s" % str(ProjectSettings.get_setting("application/config/version", "1.0.0")),
		"credits": "Shade Chaser\nGame design, code, art and sound are original to this project.\n\nFont: Outfit, used under the SIL Open Font License 1.1.",
	})


func _replay_tutorial() -> void:
	Save.data["tutorial_complete"] = false
	Save.commit()
	App.go("game", {})


## Pause menu. Leaving keeps the run resumable; starting over ends it (water
## already collected stays banked), so that one asks for confirmation.
func _pause_modal() -> KitModal:
	var m := KitModal.new("Paused", true, 340.0)
	m.add_button("Resume", "primary", "resume", Callable(), "play")
	m.add_action("New run", "secondary", func() -> void:
		var sure: bool = await App.confirm("Start a new run?", "This run ends here. Water you already collected is kept.", "New run", "Keep playing")
		if sure and App.current != null and App.current.has_method("restart"):
			App.current.call("restart"), "retry", "PauseNewRun")
	m.add_action("Settings", "secondary", func() -> void: Panels.open_settings(), "gear")
	m.add_action("Save & go home", "ghost", func() -> void:
		if App.current != null and App.current.has_method("leave_to_home"):
			App.current.call("leave_to_home"), "home", "PauseHome")
	return m
