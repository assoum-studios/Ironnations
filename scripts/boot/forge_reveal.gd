class_name ForgeReveal
extends Control
## "Forged Iron Nations" reveal, about 3 s (brief 16.1): dark screen, sparks
## fly, the letters glow molten orange as if hammered, then cool into iron,
## with a deep clang and a low drum. Tap to skip.

signal finished

const DURATION := 3.1
const STRIKES := [0.12, 0.38, 0.62, 0.88]   # x positions (0..1) of hammer blows
const STRIKE_START := 0.25
const STRIKE_SPAN := 1.2

var _t := 0.0
var _done := false
var _next_strike := 0
var _word: TextureRect
var _glow: TextureRect
var _mat: ShaderMaterial
var _sparks: Array[CPUParticles2D] = []
var _clang: AudioStreamPlayer
var _drum: AudioStreamPlayer
var _spark_sfx: AudioStreamPlayer
var _shake := 0.0
var _word_home := Vector2.INF
var _drum2_played := false
var _emitted := false


func _ready() -> void:
	UIUtil.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(UIUtil.color_rect(Color("#07090f")))
	var vignette := TextureRect.new()
	vignette.texture = load("res://assets/brand/app_icon_background.png")
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	UIUtil.full_rect(vignette)
	vignette.modulate = Color(1, 1, 1, 0.0)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)
	create_tween().tween_property(vignette, "modulate:a", 0.55, 1.4)

	var tex: Texture2D = load("res://assets/brand/generated/wordmark_trimmed.png")
	var h := 520.0
	var w := h * tex.get_width() / tex.get_height()
	_glow = TextureRect.new()
	_glow.texture = tex
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.set_anchors_preset(Control.PRESET_CENTER)
	_glow.size = Vector2(w, h) * 1.05
	_glow.position = -_glow.size * 0.5
	_glow.modulate = Color(1.0, 0.45, 0.08, 0.0)
	add_child(_glow)

	_word = TextureRect.new()
	_word.texture = tex
	_word.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_word.set_anchors_preset(Control.PRESET_CENTER)
	_word.size = Vector2(w, h)
	_word.position = -_word.size * 0.5
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/forge_reveal.gdshader")
	_mat.set_shader_parameter("strike_start", STRIKE_START)
	_mat.set_shader_parameter("strike_span", STRIKE_SPAN)
	_word.material = _mat
	_glow.material = _mat  # the halo only appears where letters are struck
	add_child(_word)

	for _x in STRIKES:
		var p := _make_sparks()
		add_child(p)
		_sparks.append(p)

	_clang = _player("res://assets/audio/sfx/forge_clang.wav", 0.0)
	_drum = _player("res://assets/audio/sfx/drum_low.wav", 2.0)
	_spark_sfx = _player("res://assets/audio/sfx/sparks.wav", -6.0)
	UIUtil.play_sound(_drum)


func _player(path: String, db: float) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = load(path)
	a.volume_db = db
	a.bus = &"SFX"
	add_child(a)
	return a


func _make_sparks() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 46
	p.lifetime = 0.9
	p.direction = Vector2(0, -1)
	p.spread = 80.0
	p.initial_velocity_min = 380.0
	p.initial_velocity_max = 980.0
	p.gravity = Vector2(0, 1500)
	p.scale_amount_min = 5.0
	p.scale_amount_max = 10.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 30.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.97, 0.8, 1.0))
	ramp.set_color(1, Color(1.0, 0.35, 0.05, 0.0))
	ramp.add_point(0.35, Color(1.0, 0.7, 0.2, 1.0))
	p.color_ramp = ramp
	return p


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_mat.set_shader_parameter("t", _t)
	while _next_strike < STRIKES.size() and _t >= STRIKE_START + STRIKES[_next_strike] * STRIKE_SPAN:
		_strike(_next_strike)
		_next_strike += 1
	if not _drum2_played and _t >= 1.75:
		_drum2_played = true
		UIUtil.play_sound(_drum)
	# Overall heat drives the soft glow behind the letters.
	var heat := clampf(1.0 - (_t - 1.6) / 1.2, 0.0, 1.0) * clampf(_t / 0.5, 0.0, 1.0)
	_glow.modulate.a = 0.45 * heat
	if _word_home == Vector2.INF:
		_word_home = _word.position  # captured after layout has centred it
	_shake = maxf(0.0, _shake - delta * 60.0)
	_word.position = _word_home + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	if _t >= DURATION:
		var tw := create_tween()
		tw.tween_property(self, "modulate:a", 0.0, 0.3)
		tw.tween_callback(_finish)
		_done = true


func _strike(i: int) -> void:
	_sparks[i].position = _word_home + Vector2(STRIKES[i] * _word.size.x, _word.size.y * 0.5)
	_sparks[i].restart()
	_clang.pitch_scale = 0.9 + 0.07 * i
	UIUtil.play_sound(_clang)
	UIUtil.play_sound(_spark_sfx)
	_shake = 10.0


func _gui_input(event: InputEvent) -> void:
	if UIUtil.is_tap(event):
		accept_event()
		_done = true
		_finish()


func _finish() -> void:
	if _emitted:
		return
	_emitted = true
	set_process(false)
	finished.emit()


func _exit_tree() -> void:
	for a in [_clang, _drum, _spark_sfx]:
		if a != null:
			a.stop()
			a.stream = null
