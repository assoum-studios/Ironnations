class_name WelcomeDialog
extends Control
## First launch only (brief 16.1): "Welcome, Commander. Play the tutorial?"

signal chosen(play_tutorial: bool)


func _ready() -> void:
	UIUtil.full_rect(self)
	add_child(UIUtil.cover_image("res://assets/art/backgrounds/bg_loading_dawn.png"))
	add_child(UIUtil.color_rect(Color(0.03, 0.04, 0.07, 0.55)))
	var center := CenterContainer.new()
	UIUtil.full_rect(center)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1100, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 28)
	panel.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	box.add_child(row)
	var portrait := TextureRect.new()
	portrait.texture = load("res://assets/art/portraits/portrait_advisor.png")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.custom_minimum_size = Vector2(220, 220)
	row.add_child(portrait)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(texts)
	var title := Label.new()
	title.theme_type_variation = &"TitleLabel"
	title.text = "Welcome, Commander."
	title.add_theme_font_size_override("font_size", 64)
	texts.add_child(title)
	var q := Label.new()
	q.text = "Play the tutorial?"
	q.add_theme_font_size_override("font_size", 44)
	texts.add_child(q)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 24)
	box.add_child(buttons)
	var skip := UIUtil.button("Skip", false, 300)
	var yes := UIUtil.button("Yes", true, 300)
	buttons.add_child(skip)
	buttons.add_child(yes)
	skip.pressed.connect(func() -> void: chosen.emit(false))
	yes.pressed.connect(func() -> void: chosen.emit(true))
