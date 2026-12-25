class_name FxLayer
extends Node3D
## Smoke, dust, sparks and fire: every puff in the match is one MultiMesh (one draw call).

const MAX := 700
var _p: Array = []
var _mm: MultiMesh


func _init() -> void:
	name = "Fx"
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/look/shaders/puff.gdshader")
	m.set_shader_parameter("puff_tex", load("res://assets/look/tex/puff.png"))
	m.render_priority = 1
	q.material = m
	_mm.mesh = q
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-400, -50, -400), Vector3(800, 200, 800))
	add_child(mi)


## One puff: position, velocity, start and end size, seconds, colour (a = peak opacity).
func puff(pos: Vector3, vel: Vector3, s0: float, s1: float, life: float, col: Color, fire := false, drag := 1.2) -> void:
	if _p.size() >= MAX:
		_p.pop_front()
	_p.append([pos, vel, s0, s1, 0.0, life, col, randi() % 4, randf() * TAU, 1.0 if fire else 0.0, drag, randf_range(-0.5, 0.5)])


func dust(pos: Vector3, size := 1.0, strength := 0.4) -> void:
	puff(pos + Vector3(randf_range(-0.3, 0.3), 0.15, randf_range(-0.3, 0.3)) * size, Vector3(randf_range(-0.5, 0.5), randf_range(0.3, 0.8), randf_range(-0.5, 0.5)),
		0.35 * size, 1.25 * size, randf_range(0.9, 1.5), Color(0.62, 0.49, 0.33, strength))


func burst(pos: Vector3, n: int, size := 1.0) -> void:
	for i in n:
		var a := randf() * TAU
		puff(pos + Vector3(0, 0.2, 0), Vector3(cos(a) * randf_range(0.6, 2.2), randf_range(0.6, 2.4), sin(a) * randf_range(0.6, 2.2)) * size, 0.3 * size, 1.1 * size, randf_range(0.7, 1.4), Color(0.58, 0.47, 0.33, 0.6))


func spark(pos: Vector3) -> void:
	for i in 3:
		puff(pos, Vector3(randf_range(-2, 2), randf_range(0.5, 2.5), randf_range(-2, 2)), 0.10, 0.02, 0.22, Color(1.0, 0.9, 0.6, 1.0), true, 0.2)


func smoke(pos: Vector3, size := 1.0, dark := 0.5, alpha := 0.42) -> void:
	puff(pos, Vector3(0.45 + randf_range(-0.1, 0.1), randf_range(1.0, 1.5), 0.2), 0.32 * size, 1.5 * size, randf_range(2.6, 3.8), Color(dark, dark * 0.96, dark * 0.92, alpha), false, 0.15)


func flame(pos: Vector3, size := 1.0) -> void:
	puff(pos + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3)) * size, Vector3(0.1, randf_range(1.1, 1.9), 0.0) * size, 0.42 * size, 0.10 * size, randf_range(0.4, 0.7), Color(1, 1, 1, 0.9), true, 0.1)


func _process(dt: float) -> void:
	var keep: Array = []
	for p in _p:
		p[4] += dt
		if p[4] >= p[5]:
			continue
		p[1] *= exp(-float(p[10]) * dt)
		p[0] += p[1] * dt
		p[8] += float(p[11]) * dt
		keep.append(p)
	_p = keep
	if _mm.instance_count != MAX:
		_mm.instance_count = MAX
	_mm.visible_instance_count = _p.size()
	# far ones first so near smoke covers them
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var o := cam.global_position
		_p.sort_custom(func(a: Array, b: Array) -> bool: return o.distance_squared_to(a[0]) > o.distance_squared_to(b[0]))
	for i in _p.size():
		var p: Array = _p[i]
		var f := float(p[4]) / float(p[5])
		var s := lerpf(p[2], p[3], 1.0 - (1.0 - f) * (1.0 - f))
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), p[0]))
		var c: Color = p[6]
		c.a *= smoothstep(0.0, 0.12, f) * (1.0 - smoothstep(0.35, 1.0, f))
		_mm.set_instance_color(i, c)
		_mm.set_instance_custom_data(i, Color(p[7], p[8], p[9], 0))
