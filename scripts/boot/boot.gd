extends Control
## Launch sequence (brief 16.1): studio intro -> forged logo reveal ->
## first launch only: "Welcome, Commander. Play the tutorial?" -> main menu.

const MAIN_MENU := "res://scenes/menu/main_menu.tscn"

var _step := 0


func _ready() -> void:
	UIUtil.full_rect(self)
	add_child(UIUtil.color_rect(Color("#0b0e17")))
	_next()


func _next() -> void:
	_step += 1
	for c in get_children():
		if c is StudioIntro or c is ForgeReveal or c is WelcomeDialog:
			c.queue_free()
	match _step:
		1:
			var intro := StudioIntro.new()
			intro.finished.connect(_next, CONNECT_DEFERRED)
			add_child(intro)
		2:
			var reveal := ForgeReveal.new()
			reveal.finished.connect(_next, CONNECT_DEFERRED)
			add_child(reveal)
		3:
			if bool(Settings.get_value("first_launch_done")):
				_next()
				return
			var dlg := WelcomeDialog.new()
			dlg.chosen.connect(_on_welcome_choice, CONNECT_DEFERRED)
			add_child(dlg)
		_:
			get_tree().change_scene_to_file(MAIN_MENU)


func _on_welcome_choice(play_tutorial: bool) -> void:
	Settings.set_value("first_launch_done", true)
	# The tutorial itself arrives in milestone 7; the choice is remembered.
	Settings.set_value("tutorial_requested", play_tutorial)
	_next()
