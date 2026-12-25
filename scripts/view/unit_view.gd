class_name UnitView
extends Node3D
## Draws every unit with the baked, GPU-animated look-kit models (one MultiMesh per
## model), team rings, health bars, worker badges, falling corpses, bolts and stones
## in flight, dust and sparks. Purely visual: it reads the GameState and never changes it.

const ARROW_SPEED := 32.0
const UNIT_SCALE := 1.22        # drawn a bit larger than life so armies read on a phone

var state: GameState
var disp: Dictionary            # unit id -> display state (shared with MatchView)
var local_pid := 0
var far := false                # camera far away: low-detail meshes
var fx: FxLayer

var _mm: Dictionary = {}        # model key -> MultiMeshInstance3D
var _mm_lod := false
var _arrow_mm: MultiMeshInstance3D
var _stone_mm: MultiMeshInstance3D
var _bars: MultiMeshInstance3D
var _rings: MultiMeshInstance3D
var _tokens: MultiMeshInstance3D
var _bring: Array = []
var _corpses: Array = []
var _shots: Array = []
var _time := 0.0
var _fade_s := 5.0


func setup(s: GameState, display: Dictionary, pid: int) -> void:
	state = s
	disp = display
	local_pid = pid
	name = "Units"
	_fade_s = float(DataDB.raw.units.get("corpse_fade_s", 5.0))
	if fx == null:
		fx = FxLayer.new()
		add_child(fx)
	var colors: Array = []
	for p in state.players:
		colors.append(p.color)
	UnitModels.set_team_colors(colors)
	for key in UnitModels.MODELS:
		_mm[key] = _make_mm(UnitModels.mesh(key, false), true, false, true)
	_arrow_mm = _make_mm(_arrow_mesh(), false, false)
	_stone_mm = _make_mm(_stone_mesh(), false, false, true)
	_rings = _make_mm(_ground_quad(), true, true)
	_bars = _make_mm(_shader_quad("bar", Vector2(1.15, 0.17)), true, true)
	_tokens = _make_mm(_shader_quad("token", Vector2(0.62, 0.62)), false, false)
	(_tokens.multimesh.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("icon", load("res://assets/look/ui/ic_gather.png"))
	state.unit_died.connect(_on_unit_died)
	state.shot.connect(_on_shot)


func _make_mm(mesh: Mesh, custom: bool, colors: bool, shadow := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.use_colors = colors
	mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


static func _shader_quad(shader: String, size: Vector2) -> Mesh:
	var q := QuadMesh.new()
	q.size = size
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/look/shaders/%s.gdshader" % shader)
	m.render_priority = 4
	q.material = m
	return q


static func _ground_quad() -> Mesh:
	var q := PlaneMesh.new()
	q.size = Vector2(2, 2)
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/look/shaders/ring.gdshader")
	q.material = m
	return q


static func body_of(u: SimUnit) -> String:
	return UnitModels.BODY.get(u.type, "swordsman")


static func mounted(u: SimUnit) -> bool:
	return u.cls == "cavalry" or u.cls == "general"


func _on_unit_died(u: SimUnit) -> void:
	var d: Dictionary = disp.get(u.id, {})
	var p: Vector2 = d.get("pos", u.pos)
	_corpses.append({"pos": p, "yaw": float(d.get("yaw", u.heading)), "t": 0.0, "team": u.owner, "body": body_of(u)})
	fx.burst(Vector3(p.x, state.map.height_at(p), p.y), 5 if mounted(u) or u.type == "siege" else 2, 1.0)


func _on_shot(from: Vector2, to: Vector2, kind: String, _pid: int) -> void:
	var stone := kind == "siege"
	var a := Vector3(from.x, state.map.height_at(from) + (3.0 if stone else 1.7), from.y)
	var b := Vector3(to.x, state.map.height_at(to) + (0.3 if stone else 1.2), to.y)
	var dur := maxf(0.15, a.distance_to(b) / (ARROW_SPEED * (0.55 if stone else 1.0)))
	_shots.append({"a": a, "b": b, "t": 0.0, "dur": dur, "stone": stone, "tr": 0.0})


## Ring under the selected building (called by MatchView after update()).
func building_ring(at: Vector3, r: float, col: Color) -> void:
	_bring = [Transform3D(Basis().scaled(Vector3(r, 1, r)), at), col]


func update(dt: float, selected: Array[int]) -> void:
	_time += dt
	if far != _mm_lod:
		_mm_lod = far
		for key in UnitModels.MODELS:
			(_mm[key] as MultiMeshInstance3D).multimesh.instance_count = 0
			(_mm[key] as MultiMeshInstance3D).multimesh.mesh = UnitModels.mesh(key, far)
	var sel := {}
	for id in selected:
		sel[id] = true
	var xf := {}
	var cd := {}
	for key in UnitModels.MODELS:
		xf[key] = []
		cd[key] = []
	var rings: Array = []
	var ring_c: Array = []
	var ring_d: Array = []
	var bars: Array = []
	var bar_c: Array = []
	var bar_d: Array = []
	var tokens: Array = []
	var k := 1.0 - exp(-dt * 14.0)
	for u in state.units:
		if u.state == SimUnit.State.GARRISONED:
			continue
		var d: Dictionary = disp.get(u.id, {})
		if d.is_empty():
			d = {"pos": u.pos, "yaw": u.heading, "t": randf() * 3.0, "ph": randf() * 2.0, "cd": 0.0, "strike": 99.0, "spd": 0.0, "dust": randf()}
			disp[u.id] = d
		var prev: Vector2 = d.pos
		var np: Vector2 = prev.lerp(u.pos, k)
		d.pos = np
		var spd := np.distance_to(prev) / maxf(dt, 0.0001)
		d.spd = lerpf(float(d.spd), spd, 0.2)
		var face := u.heading
		if u.state == SimUnit.State.BUILDING or u.state == SimUnit.State.WORKING:
			var tb := state.get_building(u.task_id)
			var look: Vector2 = tb.pos if tb != null else np
			if tb != null and tb.node_index >= 0:
				look = state.map.nodes[tb.node_index].pos
			if look.distance_to(np) > 0.3:
				face = atan2(look.x - np.x, look.y - np.y)
		d.yaw = lerp_angle(float(d.yaw), face, 0.25)
		var body := body_of(u)
		var ride := mounted(u)
		if u.cooldown > float(d.cd) + 0.05:
			d.strike = 0.0
			if u.attack_range < 3.0 and not far:
				var fwd := Vector2(sin(float(d.yaw)), cos(float(d.yaw)))
				var hp := np + fwd * (1.5 if ride else 1.0)
				d.hit = Vector3(hp.x, state.map.height_at(np) + (2.0 if ride else 1.45), hp.y)
		d.cd = u.cooldown
		if d.get("hit") != null and float(d.strike) > 0.13:
			fx.spark(d.hit)
			d.hit = null
		d.strike = float(d.strike) + dt
		d.t = float(d.t) + dt
		var moving := float(d.spd) > 0.35
		var y := state.map.height_at(np)
		var base := Transform3D(Basis(Vector3.UP, float(d.yaw)).scaled(Vector3.ONE * UNIT_SCALE), Vector3(np.x, y, np.y))
		var clip := "idle"
		var t: float = d.t
		var att := "shoot" if UnitModels.has_clip(body, "shoot") else "attack"
		if moving:
			clip = "run" if float(d.spd) > (3.0 if ride else 1.9) and UnitModels.has_clip(body, "run") else "walk"
			d.ph = fposmod(float(d.ph) + dt * float(d.spd) / UnitModels.stride(body, clip) / UNIT_SCALE, 1.0)
			t = float(d.ph) * UnitModels.clip_length(body, clip)
		if u.state == SimUnit.State.ATTACKING and float(d.strike) < UnitModels.clip_length(body, att):
			clip = att
			t = d.strike
		elif not moving and u.state == SimUnit.State.WORKING and UnitModels.has_clip(body, "work"):
			clip = "work"
		elif not moving and u.state == SimUnit.State.BUILDING and UnitModels.has_clip(body, "build"):
			clip = "build"
		(xf[body] as Array).append(base)
		(cd[body] as Array).append(UnitModels.custom(body, clip, t, u.owner))
		# dust behind hooves, wheels and running feet
		if moving and not far and state.map.water_at(np) < 0.1:
			d.dust = float(d.get("dust", 0.0)) - dt * (float(d.spd) / 5.0)
			if float(d.dust) <= 0.0:
				d.dust = 0.10 if ride else (0.22 if u.type == "siege" else 0.55)
				var back := np - Vector2(sin(float(d.yaw)), cos(float(d.yaw))) * (1.2 if ride else 0.3)
				fx.dust(Vector3(back.x, y, back.y), 1.0 if ride or u.type == "siege" else 0.55, 0.42 if ride else 0.28)
		var team: Color = state.player(u.owner).color
		var s: bool = sel.has(u.id)
		var r := 1.6 if ride else (2.2 if u.type == "siege" else 0.85)
		rings.append(Transform3D(_ground_basis(np, y).scaled_local(Vector3(r, 1, r)), Vector3(np.x, y + 0.13, np.y)))
		ring_c.append(Color(team, 1.0 if s or u.type != "worker" else 0.55))
		ring_d.append(Color(1.0 if s else 0.0, 0, 0, 0))
		var height: float = float(UnitModels.meta(body).get("height", 2.0)) * UNIT_SCALE
		if s or (u.hp < u.max_hp * 0.98 and state.time_s - u.last_hit_s < 5.0):
			var bs := 1.35 if ride or u.type == "siege" else 1.0
			bars.append(Transform3D(Basis.from_scale(Vector3.ONE * bs), Vector3(np.x, y + height + 0.42, np.y)))
			bar_c.append(team)
			bar_d.append(Color(clampf(u.hp / maxf(u.max_hp, 1.0), 0.0, 1.0), 0, 0, 0))
		elif u.type == "worker" and u.owner == local_pid:
			tokens.append(Transform3D(Basis(), Vector3(np.x, y + height + 0.55, np.y)))
	if not _bring.is_empty():
		rings.append(_bring[0])
		ring_c.append(_bring[1])
		ring_d.append(Color(1, 0, 0, 0))
		_bring = []
	# Corpses: fall, rest, then sink into the ground.
	var keep: Array = []
	for c in _corpses:
		c.t = float(c.t) + dt
		var tt: float = c.t
		if tt > 2.5 + _fade_s:
			continue
		keep.append(c)
		var sink := maxf(0.0, (tt - 2.5) / _fade_s) * 0.95
		var p: Vector2 = c.pos
		var base := Transform3D(Basis(Vector3.UP, float(c.yaw)).scaled(Vector3.ONE * UNIT_SCALE), Vector3(p.x, state.map.height_at(p), p.y))
		(xf[c.body] as Array).append(base)
		(cd[c.body] as Array).append(UnitModels.custom(c.body, "death", tt, int(c.team), sink))
	_corpses = keep
	for key in UnitModels.MODELS:
		_fill((_mm[key] as MultiMeshInstance3D).multimesh, xf[key], cd[key])
	_update_shots(dt)
	_fill(_rings.multimesh, rings, ring_d, ring_c)
	_fill(_bars.multimesh, bars, bar_d, bar_c)
	_fill(_tokens.multimesh, tokens, [])


## Basis lying flat on the slope at p.
func _ground_basis(p: Vector2, y: float) -> Basis:
	var x := Vector3(0.8, state.map.height_at(p + Vector2(0.8, 0)) - y, 0)
	var z := Vector3(0, state.map.height_at(p + Vector2(0, 0.8)) - y, 0.8)
	var up := z.cross(x).normalized()
	x = x.normalized()
	return Basis(x, up, x.cross(up))


func _update_shots(dt: float) -> void:
	var arrows: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	var keep: Array = []
	for s in _shots:
		s.t = float(s.t) + dt
		var f: float = float(s.t) / float(s.dur)
		var a: Vector3 = s.a
		var b: Vector3 = s.b
		if f >= 1.0:
			if s.stone:
				fx.burst(b, 16, 1.5)
			continue
		keep.append(s)
		var h := a.distance_to(b) * (0.26 if s.stone else 0.09)
		var p := a.lerp(b, f) + Vector3.UP * 4.0 * h * f * (1.0 - f)
		var f2 := minf(f + 0.02, 1.0)
		var p2 := a.lerp(b, f2) + Vector3.UP * 4.0 * h * f2 * (1.0 - f2)
		var dir := (p2 - p).normalized()
		if s.stone:
			stones.append(Transform3D(Basis(Vector3.RIGHT, _time * 7.0), p))
			s.tr = float(s.tr) + dt
			if float(s.tr) > 0.05:
				s.tr = 0.0
				fx.puff(p, Vector3(0, 0.2, 0), 0.22, 0.6, 0.8, Color(0.75, 0.70, 0.62, 0.4))
		elif dir.length() > 0.5:
			arrows.append(Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT), p))
	_shots = keep
	_fill(_arrow_mm.multimesh, arrows, [])
	_fill(_stone_mm.multimesh, stones, [])


func _fill(mm: MultiMesh, xfs: Array, customs: Array, colors: Array = []) -> void:
	if mm.instance_count != xfs.size():
		mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if i < customs.size():
			mm.set_instance_custom_data(i, customs[i])
		if i < colors.size():
			mm.set_instance_color(i, colors[i])


# --- Simple meshes ------------------------------------------------------------------

static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, rot := Basis()) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)]]
	st.set_color(col)
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o := n * h
		var du := u * h
		var dv := v * h
		var q := [o - du - dv, o + du - dv, o + du + dv, o - du + dv]
		st.set_normal(rot * n)
		for i in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(c + rot * (q[i] as Vector3))


static func _arrow_mesh() -> ArrayMesh:
	# bolt with a pale streak behind it so volleys read from far away
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, 0, 0), Vector3(0.055, 0.055, 0.9), Color("#5a4028"))
	_box(st, Vector3(0, 0, -0.45), Vector3(0.10, 0.10, 0.16), Color("#e8e2d2"))
	_box(st, Vector3(0, 0, 0.42), Vector3(0.16, 0.03, 0.18), Color("#f4ead2"))
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	m.surface_set_material(0, mat)
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ax: Vector3 in [Vector3(0.03, 0, 0), Vector3(0, 0.03, 0)]:
		for v: Array in [[-ax + Vector3(0, 0, 0.4), 0.5], [ax + Vector3(0, 0, 0.4), 0.5], [Vector3(0, 0, 3.0), 0.0]]:
			st2.set_color(Color(1.0, 0.94, 0.80, v[1]))
			st2.add_vertex(v[0])
	st2.commit(m)
	var tm := StandardMaterial3D.new()
	tm.vertex_color_use_as_albedo = true
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(1, tm)
	return m


static func _stone_mesh() -> Mesh:
	var s := SphereMesh.new()
	s.radius = 0.32
	s.height = 0.60
	s.radial_segments = 8
	s.rings = 4
	s.material = BuildingModels.color_material(Color("#8a857b"))
	return s
