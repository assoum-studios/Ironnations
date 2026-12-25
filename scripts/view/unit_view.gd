class_name UnitView
extends Node3D
## Draws every unit with the baked, GPU-animated models (one MultiMesh per model),
## plus siege engines, falling corpses, arrows and stones in flight, and health bars.
## Purely visual: it reads the GameState and never changes it.

const ARROW_SPEED := 32.0
const UNIT_SCALE := 1.25        # drawn a bit larger than life so armies read on a phone
const RUN_REF := {"monk": 3.0, "warrior": 3.2, "rogue": 3.2, "ranger": 3.1, "cleric": 3.4, "horse": 5.0}

var state: GameState
var disp: Dictionary            # unit id -> display state (shared with MatchView)
var local_pid := 0
var far := false                # camera far away: low-detail meshes

var _mm: Dictionary = {}        # model key -> MultiMeshInstance3D
var _mm_lod := false
var _siege_mm: Array[MultiMeshInstance3D] = []
var _arrow_mm: MultiMeshInstance3D
var _stone_mm: MultiMeshInstance3D
var _bar_bg: MultiMeshInstance3D
var _bar_fg: MultiMeshInstance3D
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
	var colors: Array = []
	for p in state.players:
		colors.append(p.color)
	UnitModels.set_team_colors(colors)
	for key in UnitModels.MODELS:
		_mm[key] = _make_mm(UnitModels.mesh(key, false), true, false)
	for p in state.players:
		_siege_mm.append(_make_mm(_siege_mesh(p.color), false, false))
	_arrow_mm = _make_mm(_arrow_mesh(), false, false)
	_stone_mm = _make_mm(_stone_mesh(), false, false)
	_bar_bg = _make_mm(_bar_mesh(Color(0.05, 0.05, 0.05, 0.85), 0.92, 0.16), false, true)
	_bar_fg = _make_mm(_bar_mesh(Color.WHITE, 0.86, 0.1), false, true)
	_bar_fg.sorting_offset = 1.0
	state.unit_died.connect(_on_unit_died)
	state.shot.connect(_on_shot)


func _make_mm(mesh: Mesh, custom: bool, colors: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.use_colors = colors
	mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


## Which character draws a unit (cavalry: the rider).
static func body_of(u: SimUnit) -> String:
	return UnitModels.BODY.get(u.type, "warrior")


static func mounted(u: SimUnit) -> bool:
	return u.cls == "cavalry" or u.cls == "general"


func _on_unit_died(u: SimUnit) -> void:
	var d: Dictionary = disp.get(u.id, {})
	var p: Vector2 = d.get("pos", u.pos)
	_corpses.append({"pos": p, "yaw": float(d.get("yaw", u.heading)), "t": 0.0, "team": u.owner,
		"body": body_of(u), "mounted": mounted(u), "siege": u.type == "siege"})


func _on_shot(from: Vector2, to: Vector2, kind: String, _pid: int) -> void:
	var a := Vector3(from.x, state.map.height_at(from) + 1.4, from.y)
	var b := Vector3(to.x, state.map.height_at(to) + 1.0, to.y)
	var dur := maxf(0.15, a.distance_to(b) / ARROW_SPEED)
	_shots.append({"a": a, "b": b, "t": 0.0, "dur": dur, "stone": kind == "siege"})


## Updates every instance. Returns selection-ring transforms for the selected units.
func update(dt: float, selected: Array[int]) -> Array[Transform3D]:
	_time += dt
	if far != _mm_lod:
		_mm_lod = far
		for key in UnitModels.MODELS:
			(_mm[key] as MultiMeshInstance3D).multimesh.instance_count = 0
			(_mm[key] as MultiMeshInstance3D).multimesh.mesh = UnitModels.mesh(key, far)
	var xf := {}
	var cd := {}
	for key in UnitModels.MODELS:
		xf[key] = []
		cd[key] = []
	var siege: Array = []
	for p in state.players:
		siege.append([])
	var rings: Array[Transform3D] = []
	var bars_bg: Array[Transform3D] = []
	var bars_fg: Array[Transform3D] = []
	var bar_col: Array[Color] = []
	var bg_col: Array[Color] = []
	var k := 1.0 - exp(-dt * 14.0)
	for u in state.units:
		if u.state == SimUnit.State.GARRISONED:
			continue
		var d: Dictionary = disp.get(u.id, {})
		if d.is_empty():
			d = {"pos": u.pos, "yaw": u.heading, "t": randf() * 3.0, "ph": randf() * 2.0, "cd": 0.0, "strike": 99.0, "spd": 0.0}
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
		if u.cooldown > float(d.cd) + 0.05:
			d.strike = 0.0
		d.cd = u.cooldown
		d.strike = float(d.strike) + dt
		d.t = float(d.t) + dt
		var moving := float(d.spd) > 0.35
		var y := state.map.height_at(np)
		var base := Transform3D(Basis(Vector3.UP, float(d.yaw)).scaled(Vector3.ONE * UNIT_SCALE), Vector3(np.x, y, np.y))
		var height := 2.0
		if u.type == "siege":
			(siege[u.owner] as Array).append(base)
			height = 2.2
		else:
			var body := body_of(u)
			var ride := mounted(u)
			d.ph = float(d.ph) + dt * float(d.spd) / float(RUN_REF.get("horse" if ride else body, 3.0))
			var clip := "idle"
			var t: float = d.t
			var att := "ride_attack" if ride else ("shoot" if UnitModels.has_clip(body, "shoot") and u.attack_range >= 3.0 else "attack")
			if u.state == SimUnit.State.ATTACKING and float(d.strike) < UnitModels.clip_length(body, att):
				clip = att
				t = d.strike
			elif ride:
				clip = "ride"
			elif moving:
				clip = "run" if float(d.spd) > 1.6 or not UnitModels.has_clip(body, "walk") else "walk"
				t = float(d.ph) * UnitModels.clip_length(body, clip)
			elif u.state == SimUnit.State.WORKING:
				clip = "work"
			elif u.state == SimUnit.State.BUILDING:
				clip = "build"
			if ride:
				var hclip := "idle"
				var ht: float = d.t
				if moving:
					hclip = "run" if float(d.spd) > 2.5 else "walk"
					ht = float(d.ph) * UnitModels.clip_length("horse", hclip)
				(xf.horse as Array).append(base)
				(cd.horse as Array).append(UnitModels.custom("horse", hclip, ht, u.owner))
				var seat := UnitModels.anchor("horse", "saddle").y - UnitModels.anchor(body, "seat").y
				(xf[body] as Array).append(base.translated_local(Vector3(0, seat, 0.05)))
				height = 3.2
			else:
				(xf[body] as Array).append(base)
			(cd[body] as Array).append(UnitModels.custom(body, clip, t, u.owner))
		var sel := selected.has(u.id)
		if sel:
			var r := 1.5 if mounted(u) or u.type == "siege" else 0.75
			rings.append(Transform3D(Basis().scaled(Vector3(r, 1, r)), Vector3(np.x, y + 0.08, np.y)))
		if sel or (u.hp < u.max_hp and u.is_military()) or u.hp < u.max_hp * 0.999 and state.time_s - u.last_hit_s < 4.0:
			var top := Vector3(np.x, y + height + 0.35, np.y)
			var f := clampf(u.hp / maxf(u.max_hp, 1.0), 0.0, 1.0)
			bars_bg.append(Transform3D(Basis(), top))
			bg_col.append(Color.WHITE)
			bars_fg.append(Transform3D(Basis().scaled(Vector3(f, 1, 1)), top))
			var team: Color = state.player(u.owner).color
			bar_col.append(team.lerp(Color(0.85, 0.15, 0.1), 0.0 if f > 0.35 else 0.6))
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
		if c.siege:
			(siege[int(c.team)] as Array).append(base.translated(Vector3(0, -sink * 1.6, 0)))
			continue
		var body: String = c.body
		if c.mounted:
			(xf.horse as Array).append(base)
			(cd.horse as Array).append(UnitModels.custom("horse", "death", tt, int(c.team), sink))
			base = base.translated_local(Vector3(0.9, 0, 0.3))
		(xf[body] as Array).append(base)
		(cd[body] as Array).append(UnitModels.custom(body, "death", tt, int(c.team), sink))
	_corpses = keep
	for key in UnitModels.MODELS:
		_fill((_mm[key] as MultiMeshInstance3D).multimesh, xf[key], cd[key])
	for i in _siege_mm.size():
		_fill(_siege_mm[i].multimesh, siege[i], [])
	_update_shots(dt)
	_fill(_bar_bg.multimesh, bars_bg, [], bg_col)
	_fill(_bar_fg.multimesh, bars_fg, [], bar_col)
	return rings


func _update_shots(dt: float) -> void:
	var arrows: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	var keep: Array = []
	for s in _shots:
		s.t = float(s.t) + dt
		var f: float = float(s.t) / float(s.dur)
		if f >= 1.0:
			continue
		keep.append(s)
		var a: Vector3 = s.a
		var b: Vector3 = s.b
		var h := a.distance_to(b) * (0.22 if s.stone else 0.12)
		var p := a.lerp(b, f) + Vector3.UP * 4.0 * h * f * (1.0 - f)
		var p2 := a.lerp(b, minf(f + 0.02, 1.0)) + Vector3.UP * 4.0 * h * minf(f + 0.02, 1.0) * (1.0 - minf(f + 0.02, 1.0))
		var dir := (p2 - p).normalized()
		if s.stone:
			stones.append(Transform3D(Basis(), p))
		elif dir.length() > 0.5:
			var basis := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
			arrows.append(Transform3D(basis, p))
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


static func _mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	return m


## Battering ram on wheels with a team-coloured roof.
static func _siege_mesh(team: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color("#7a5532")
	var dark := Color("#4a3320")
	_box(st, Vector3(0, 0.75, 0), Vector3(1.5, 0.25, 3.0), wood)
	for x in [-0.8, 0.8]:
		for z in [-1.0, 1.0]:
			_box(st, Vector3(x, 0.45, z), Vector3(0.18, 0.9, 0.9), dark)
	for x in [-0.6, 0.6]:
		_box(st, Vector3(x, 1.35, 0), Vector3(0.12, 1.1, 2.6), wood)
	_box(st, Vector3(-0.42, 2.0, 0), Vector3(0.9, 0.1, 3.0), team, Basis(Vector3(0, 0, 1), 0.55))
	_box(st, Vector3(0.42, 2.0, 0), Vector3(0.9, 0.1, 3.0), team, Basis(Vector3(0, 0, 1), -0.55))
	_box(st, Vector3(0, 1.15, 0.6), Vector3(0.32, 0.32, 3.4), dark)
	_box(st, Vector3(0, 1.15, 2.35), Vector3(0.45, 0.45, 0.25), Color("#8a8f96"))
	st.index()
	var m := st.commit()
	m.surface_set_material(0, _mat())
	return m


static func _arrow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, 0, 0), Vector3(0.05, 0.05, 0.9), Color("#5a4028"))
	_box(st, Vector3(0, 0, -0.45), Vector3(0.09, 0.09, 0.14), Color("#c8c0b0"))
	var m := st.commit()
	m.surface_set_material(0, _mat())
	return m


static func _stone_mesh() -> Mesh:
	var s := SphereMesh.new()
	s.radius = 0.28
	s.height = 0.56
	s.radial_segments = 8
	s.rings = 4
	s.material = BuildingModels.color_material(Color("#6d6a66"))
	return s


static func _bar_mesh(col: Color, w: float, h: float) -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.no_depth_test = true
	m.render_priority = 3
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if col.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	q.material = m
	return q
