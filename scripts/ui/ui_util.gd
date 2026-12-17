class_name UIUtil
extends RefCounted
## Small helpers shared by screens built in code.


static func full_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func cover_image(path: String) -> TextureRect:
	# Background art fills the screen, cropped to the ratio, never stretched (brief 3.2).
	var tr := TextureRect.new()
	tr.texture = load(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	full_rect(tr)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func color_rect(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	full_rect(r)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func button(text: String, primary: bool = false, min_w: float = 520.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 104)
	if primary:
		b.theme_type_variation = &"PrimaryButton"
	b.focus_mode = Control.FOCUS_NONE
	return b


## Margins that keep UI away from notches and rounded corners (brief 2, 20.2).
static func safe_margins(ctrl: Control) -> Vector4:
	var vp := ctrl.get_viewport()
	if vp == null:
		return Vector4.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var screen := DisplayServer.screen_get_size()
	if safe.size.x <= 0 or screen.x <= 0:
		return Vector4.ZERO
	var vis := vp.get_visible_rect().size
	var sx := vis.x / float(screen.x)
	var sy := vis.y / float(screen.y)
	return Vector4(safe.position.x * sx, safe.position.y * sy,
		(screen.x - safe.end.x) * sx, (screen.y - safe.end.y) * sy)


static func apply_safe_area(mc: MarginContainer, base: float = 36.0) -> void:
	var m := safe_margins(mc)
	mc.add_theme_constant_override("margin_left", int(base + m.x))
	mc.add_theme_constant_override("margin_top", int(base + m.y))
	mc.add_theme_constant_override("margin_right", int(base + m.z))
	mc.add_theme_constant_override("margin_bottom", int(base + m.w))


static func is_tap(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		return event.pressed
	if event is InputEventMouseButton:
		return event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	return false


## Headless runs (tests, CI) use a dummy audio driver that never releases
## playbacks; skip playing there so leak checks stay meaningful.
static func play_sound(p: AudioStreamPlayer) -> void:
	if p != null and DisplayServer.get_name() != "headless":
		p.play()
