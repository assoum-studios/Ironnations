extends Control
## Main menu (brief 16.2, reference 01). Milestone 1 version: the layout,
## art and buttons are in place; Continue / New Game, Settings and the More
## screens are completed in milestone 6. Play opens the test world.

const WORLD := "res://scenes/world/world.tscn"

var _version_taps := 0
var _toast: Label


func _ready() -> void:
	UIUtil.full_rect(self)
	add_child(UIUtil.cover_image("res://assets/art/backgrounds/bg_main_menu.png"))
	# Soft dark gradient on the calm left side so buttons read clearly.
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.03, 0.04, 0.07, 0.62))
	grad.set_color(1, Color(0.03, 0.04, 0.07, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.42
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var margin := MarginContainer.new()
	UIUtil.full_rect(margin)
	add_child(margin)
	UIUtil.apply_safe_area(margin, 48.0)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 26)
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin.add_child(col)

	var logo_row := HBoxContainer.new()
	logo_row.add_theme_constant_override("separation", 18)
	col.add_child(logo_row)
	var word := TextureRect.new()
	word.texture = load("res://assets/brand/generated/wordmark_trimmed.png")
	word.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	word.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	word.custom_minimum_size = Vector2(560, 300)
	logo_row.add_child(word)
	var shield := TextureRect.new()
	shield.texture = load("res://assets/brand/generated/shield_512.png")
	shield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shield.custom_minimum_size = Vector2(250, 300)
	logo_row.add_child(shield)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 30)
	col.add_child(spacer)

	var play := UIUtil.button("Play", true, 600)
	play.pressed.connect(_on_play)
	col.add_child(play)
	if TestTools.sandbox_allowed():
		var sandbox := UIUtil.button("Sandbox (test)", false, 600)
		sandbox.tooltip_text = "No enemies, nothing attacks, no win or lose screen"
		sandbox.pressed.connect(_on_sandbox)
		col.add_child(sandbox)
	var settings := UIUtil.button("Settings", false, 600)
	settings.pressed.connect(func() -> void: _show_toast("Settings arrive in milestone 6."))
	col.add_child(settings)
	var more := UIUtil.button("More", false, 600)
	more.pressed.connect(func() -> void: _show_toast("Load Game, Tutorial, Records & Achievements and Credits arrive in milestones 6-7."))
	col.add_child(more)

	# Small gold Unlock badge in a corner (free version only, brief 16.2).
	var badge := Button.new()
	badge.theme_type_variation = &"BadgeButton"
	badge.text = "Unlock"
	badge.focus_mode = Control.FOCUS_NONE
	badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	badge.position = Vector2(-60 - 200, 48)
	badge.custom_minimum_size = Vector2(200, 64)
	badge.pressed.connect(func() -> void: _show_toast("The unlock screen arrives in milestone 7."))
	add_child(badge)

	var version := Label.new()
	version.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	version.add_theme_font_size_override("font_size", 24)
	version.modulate = Color(1, 1, 1, 0.7)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.position += Vector2(-130, -60)
	version.mouse_filter = Control.MOUSE_FILTER_STOP
	version.gui_input.connect(_on_version_input)
	add_child(version)

	_toast = Label.new()
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.position.y -= 160
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	add_child(_toast)


func _on_play() -> void:
	MatchConfig.current = MatchConfig.default_config()
	get_tree().change_scene_to_file(WORLD)


func _on_sandbox() -> void:
	MatchConfig.current = MatchConfig.default_config()
	MatchConfig.current.sandbox = true
	get_tree().change_scene_to_file(WORLD)


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.reset_size()
	_toast.position.x = (size.x - _toast.size.x) * 0.5
	_toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.5)


## Hidden developer options: tap the version number 5 times (brief 16.6).
func _on_version_input(event: InputEvent) -> void:
	if UIUtil.is_tap(event):
		_version_taps += 1
		if _version_taps >= 5:
			_version_taps = 0
			var on := not bool(Settings.get_value("dev_options"))
			Settings.set_value("dev_options", on)
			Settings.set_value("show_fps", on)
			_show_toast("Developer options " + ("on: FPS counter enabled" if on else "off"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# On the main menu, Back does nothing rather than exiting by accident.
		pass
