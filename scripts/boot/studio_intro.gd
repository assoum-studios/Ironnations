class_name StudioIntro
extends Control
## Animated Assoum Studios logo (brief 2, 16.1). Tap to skip.

signal finished

const DURATION := 2.6

var _done := false
var _logo: TextureRect
var _shine: ShaderMaterial


func _ready() -> void:
	UIUtil.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(UIUtil.color_rect(Color("#0b0e17")))
	_logo = TextureRect.new()
	_logo.texture = load("res://assets/brand/generated/studio_logo_trimmed.png")
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.set_anchors_preset(Control.PRESET_CENTER)
	var h := 440.0
	var w := h * _logo.texture.get_width() / _logo.texture.get_height()
	_logo.size = Vector2(w, h)
	_logo.position = -_logo.size * 0.5
	_logo.pivot_offset = _logo.size * 0.5
	_shine = ShaderMaterial.new()
	_shine.shader = load("res://shaders/logo_shine.gdshader")
	_logo.material = _shine
	_logo.modulate.a = 0.0
	_logo.scale = Vector2(0.9, 0.9)
	add_child(_logo)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_logo, "modulate:a", 1.0, 0.6)
	tw.tween_property(_logo, "scale", Vector2.ONE, 1.6).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: _shine.set_shader_parameter("sweep", v), -0.5, 1.8, 1.2).set_delay(0.7)
	tw.tween_property(_logo, "modulate:a", 0.0, 0.45).set_delay(DURATION - 0.45)
	tw.chain().tween_callback(_finish)


func _gui_input(event: InputEvent) -> void:
	if UIUtil.is_tap(event):
		accept_event()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
