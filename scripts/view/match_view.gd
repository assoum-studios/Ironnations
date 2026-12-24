class_name MatchView
extends Node3D
## Draws a GameState: buildings (rising out of the ground with scaffolding
## while built), workers (animated, instanced per player), glowing borders,
## city names, selection rings, rally flags and the placement ghost.
## Purely visual: it never changes the simulation.

const WORKER_H := 1.9

var state: GameState
var local_pid := 0
var selected_units: Array[int] = []
var selected_building := -1

var _bviews: Dictionary = {}      # building id -> Dictionary
var _udisp: Dictionary = {}       # unit id -> {pos: Vector2, yaw: float, phase: float}
var _worker_mm: Array[MultiMeshInstance3D] = []
var _tool_mm: MultiMeshInstance3D
var _ring_mm: MultiMeshInstance3D
var _border_node := MeshInstance3D.new()
var _border_dirty := true
var _ghost: Node3D
var _ghost_mesh: MeshInstance3D
var _ghost_grid: MeshInstance3D
var _ghost_mat_ok: StandardMaterial3D
var _ghost_mat_bad: StandardMaterial3D
var _rally_flag: Node3D
var _time := 0.0


func setup(s: GameState, pid: int) -> void:
	state = s
	local_pid = pid
	name = "MatchView"
	for p in state.players:
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = WorkerMesh.body(p.color)
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_worker_mm.append(mmi)
	_tool_mm = _make_mm(WorkerMesh.tool_mesh())
	_ring_mm = _make_mm(_ring_mesh())
	_border_node.name = "Borders"
	_border_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_border_node)
	_make_ghost()
	_rally_flag = _make_rally_flag()
	for b in state.buildings:
		_on_building_added(b)
	state.building_added.connect(_on_building_added)
	state.building_removed.connect(_on_building_removed)
	state.building_completed.connect(func(b: SimBuilding) -> void: _refresh_building(b, true))
	state.borders_changed.connect(func() -> void: _border_dirty = true)
	state.age_advanced.connect(_on_age_advanced)
	state.unit_removed.connect(func(u: SimUnit) -> void: _udisp.erase(u.id); selected_units.erase(u.id))


func _make_mm(mesh: Mesh) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


# --- Buildings -----------------------------------------------------------------

func _on_building_added(b: SimBuilding) -> void:
	var root := Node3D.new()
	root.name = "B%d" % b.id
	add_child(root)
	# Sit on the highest corner; a plinth fills the slope underneath.
	var h := b.footprint * 0.45
	var lo := INF
	var hi := -INF
	for o: Vector2 in [Vector2.ZERO, Vector2(h, h), Vector2(-h, h), Vector2(h, -h), Vector2(-h, -h)]:
		var y := state.map.height_at(b.pos + o)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	var base := hi if b.type != "field" else (lo + hi) * 0.5
	root.position = Vector3(b.pos.x, base, b.pos.y)
	if b.type != "field" and hi - lo > 0.05:
		var plinth := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(b.footprint * 0.95, hi - lo + 0.6, b.footprint * 0.95)
		plinth.mesh = bm
		plinth.position.y = -(hi - lo + 0.6) * 0.5 + 0.08
		plinth.material_override = BuildingModels.color_material(Color("#8a7d6a"))
		root.add_child(plinth)
	var mi := MeshInstance3D.new()
	mi.name = "Model"
	root.add_child(mi)
	var scaffold := MeshInstance3D.new()
	scaffold.mesh = _scaffold_mesh(b.footprint)
	root.add_child(scaffold)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font = IronTheme.title_font()
	label.font_size = 40
	label.outline_size = 12
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.no_depth_test = true
	label.render_priority = 2
	root.add_child(label)
	_bviews[b.id] = {"root": root, "model": mi, "scaffold": scaffold, "label": label, "age": -1, "extras": [], "height": 4.0, "done": false}
	_refresh_building(b, false)
	if b.type == "settlement":
		_border_dirty = true


func _refresh_building(b: SimBuilding, completed_now: bool) -> void:
	var v: Dictionary = _bviews.get(b.id, {})
	if v.is_empty():
		return
	var p := state.player(b.owner)
	var m := BuildingModels.model(b.type, p.age, p.color, b.is_capital)
	(v.model as MeshInstance3D).mesh = m.mesh
	v.height = m.height
	v.age = p.age
	for e: Node in v.extras:
		e.queue_free()
	var extras: Array[Node] = []
	for x: Dictionary in m.extras:
		var n := _make_extra(x)
		(v.root as Node3D).add_child(n)
		extras.append(n)
	v.extras = extras
	if completed_now:
		_pop(v.root)
		if b.type == "settlement":
			_border_dirty = true


func _on_building_removed(b: SimBuilding, _reason: String) -> void:
	var v: Dictionary = _bviews.get(b.id, {})
	if not v.is_empty():
		var root: Node3D = v.root
		var tw := create_tween()
		tw.tween_property(root, "position:y", root.position.y - float(v.height), 0.6).set_ease(Tween.EASE_IN)
		tw.tween_callback(root.queue_free)
		_dust(root.position, b.footprint)
	_bviews.erase(b.id)
	if selected_building == b.id:
		selected_building = -1
	if b.type == "settlement":
		_border_dirty = true


func _on_age_advanced(pid: int, _age: int) -> void:
	for b in state.buildings_of(pid):
		_refresh_building(b, false)
	_border_dirty = true


func _pop(n: Node3D) -> void:
	var tw := create_tween()
	n.scale = Vector3(1, 1, 1)
	tw.tween_property(n, "scale", Vector3(1.06, 1.1, 1.06), 0.12)
	tw.tween_property(n, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK)


func _dust(at: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 24
	p.lifetime = 1.2
	p.explosiveness = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(size * 0.5, 0.3, size * 0.5)
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, -1.0, 0)
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.4
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	p.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.62, 0.48, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.material_override = mat
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


func _make_extra(x: Dictionary) -> Node3D:
	var n := Node3D.new()
	n.position = x.pos
	match String(x.kind):
		"sails":
			var sails := MeshInstance3D.new()
			sails.mesh = WorkerMesh.sails()
			sails.name = "Spin"
			n.add_child(sails)
		"smoke":
			var p := CPUParticles3D.new()
			p.amount = 10
			p.lifetime = 3.0
			p.direction = Vector3(0.3, 1, 0)
			p.spread = 12.0
			p.initial_velocity_min = 0.8
			p.initial_velocity_max = 1.3
			p.gravity = Vector3.ZERO
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.6
			var sm := SphereMesh.new()
			sm.radius = 0.4
			sm.height = 0.8
			sm.radial_segments = 6
			sm.rings = 3
			p.mesh = sm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.35, 0.33, 0.32, 0.45)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			p.material_override = mat
			n.add_child(p)
		"glow":
			var g := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(1.0, 1.2)
			g.mesh = q
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color(1.0, 0.55, 0.15)
			gm.emission_enabled = true
			gm.emission = Color(1.0, 0.45, 0.1)
			gm.emission_energy_multiplier = 3.0
			gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			g.material_override = gm
			g.name = "Glow"
			n.add_child(g)
	return n


func _scaffold_mesh(fp: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := fp * 0.5
	var pole := BoxMesh.new()
	pole.size = Vector3(0.16, 4.2, 0.16)
	var plank := BoxMesh.new()
	plank.size = Vector3(fp, 0.12, 0.3)
	for c: Vector2 in [Vector2(h, h), Vector2(-h, h), Vector2(h, -h), Vector2(-h, -h), Vector2(0, h), Vector2(0, -h)]:
		st.append_from(pole, 0, Transform3D(Basis(), Vector3(c.x, 2.1, c.y)))
	for y: float in [1.4, 2.8]:
		for z: float in [h, -h]:
			st.append_from(plank, 0, Transform3D(Basis(), Vector3(0, y, z)))
		st.append_from(plank, 0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(h, y, 0)))
		st.append_from(plank, 0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-h, y, 0)))
	st.set_material(BuildingModels.color_material(Color("#b08a5a")))
	return st.commit()


func _update_buildings() -> void:
	for b in state.buildings:
		var v: Dictionary = _bviews.get(b.id, {})
		if v.is_empty():
			continue
		var p := state.player(b.owner)
		if int(v.age) != p.age:
			_refresh_building(b, false)
		var model: MeshInstance3D = v.model
		var scaffold: MeshInstance3D = v.scaffold
		var label: Label3D = v.label
		var hgt: float = v.height
		if b.complete:
			model.position.y = 0.0
			scaffold.visible = false
		else:
			# Rises out of the ground as it is built.
			var target := -(1.0 - b.progress) * hgt * 0.92 - 0.15
			model.position.y = lerpf(model.position.y, target, 0.2)
			scaffold.visible = b.type != "field"
		for e: Node3D in v.extras:
			e.visible = b.complete
			var spin := e.get_node_or_null("Spin") as Node3D
			if spin != null:
				spin.rotation.z = _time * 1.2
			var glow := e.get_node_or_null("Glow") as MeshInstance3D
			if glow != null:
				glow.scale = Vector3.ONE * (0.9 + 0.12 * sin(_time * 7.0 + b.id))
		label.position.y = hgt + 1.6
		if b.type == "settlement" and b.complete:
			label.text = ("♛ " if b.is_capital else "") + b.name
			label.modulate = Color(1, 0.96, 0.85) if b.owner == local_pid else p.color.lightened(0.35)
		elif not b.complete:
			label.text = "%d%%" % int(b.progress * 100.0)
			label.modulate = Color(1, 0.86, 0.5)
		elif not b.research.is_empty() and b.research.get("advance", false):
			label.text = "▲ %ds" % int(ceil(float(b.research.t_left)))
			label.modulate = IronTheme.GOLD
		else:
			label.text = ""


# --- Workers -------------------------------------------------------------------

func _update_units(dt: float) -> void:
	var per_player: Array = []
	for p in state.players:
		per_player.append([])
	var tools: Array[Transform3D] = []
	var rings: Array[Transform3D] = []
	var k := 1.0 - exp(-dt * 14.0)
	for u in state.units:
		if u.type != "worker":
			continue
		var d: Dictionary = _udisp.get(u.id, {})
		if d.is_empty():
			d = {"pos": u.pos, "yaw": u.heading, "phase": randf() * TAU}
			_udisp[u.id] = d
		var prev: Vector2 = d.pos
		var np: Vector2 = prev.lerp(u.pos, k)
		var moved := np.distance_to(prev)
		d.pos = np
		var face := u.heading
		if u.state == SimUnit.State.BUILDING or u.state == SimUnit.State.WORKING:
			var tb := state.get_building(u.task_id)
			var look: Vector2 = tb.pos if tb != null else np
			if tb != null and tb.node_index >= 0:
				look = state.map.nodes[tb.node_index].pos
			if look.distance_to(np) > 0.3:
				face = atan2(look.x - np.x, look.y - np.y)
		d.yaw = lerp_angle(float(d.yaw), face, 0.25)
		var walking := moved > 0.002
		d.phase = float(d.phase) + dt * (9.0 if walking else 5.0)
		var ph: float = d.phase
		var bob := absf(sin(ph)) * 0.12 if walking else 0.0
		var lean := 0.0
		var busy := u.state == SimUnit.State.BUILDING or u.state == SimUnit.State.WORKING
		if busy:
			bob = absf(sin(ph)) * 0.05
			lean = 0.18 + 0.12 * sin(ph)
		var y := state.map.height_at(np)
		var basis := Basis(Vector3.UP, float(d.yaw)) * Basis(Vector3.RIGHT, lean)
		var xf := Transform3D(basis, Vector3(np.x, y + bob, np.y))
		(per_player[u.owner] as Array).append(xf)
		# tool: swings while working, rests on the shoulder while walking
		var swing := (-0.4 + 1.3 * maxf(0.0, sin(ph))) if busy else (0.25 + 0.1 * sin(ph))
		var tool_xf := xf * Transform3D(Basis(Vector3.RIGHT, -swing), Vector3(0.36, 1.15, 0.05))
		tools.append(tool_xf)
		if selected_units.has(u.id):
			rings.append(Transform3D(Basis().scaled(Vector3(0.75, 1, 0.75)), Vector3(np.x, y + 0.08, np.y)))
	for i in per_player.size():
		_fill(_worker_mm[i].multimesh, per_player[i])
	_fill(_tool_mm.multimesh, tools)
	var sb := state.get_building(selected_building) if selected_building >= 0 else null
	if sb != null:
		var v: Dictionary = _bviews.get(sb.id, {})
		var y: float = (v.root as Node3D).position.y if not v.is_empty() else state.map.height_at(sb.pos)
		var s := sb.footprint * 0.62
		rings.append(Transform3D(Basis().scaled(Vector3(s, 1, s)), Vector3(sb.pos.x, y + 0.12, sb.pos.y)))
	_fill(_ring_mm.multimesh, rings)
	# rally flag of the selected building
	_rally_flag.visible = sb != null and sb.owner == local_pid and sb.rally != Vector2.INF
	if _rally_flag.visible:
		_rally_flag.position = Vector3(sb.rally.x, state.map.height_at(sb.rally), sb.rally.y)
		_rally_flag.rotation.y = sin(_time * 2.0) * 0.08


func _fill(mm: MultiMesh, xfs: Array) -> void:
	if mm.instance_count != xfs.size():
		mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])


func display_pos(uid: int) -> Vector2:
	var d: Dictionary = _udisp.get(uid, {})
	if d.is_empty():
		var u := state.get_unit(uid)
		return u.pos if u != null else Vector2.ZERO
	return d.pos


func _ring_mesh() -> Mesh:
	var t := TorusMesh.new()
	t.inner_radius = 0.82
	t.outer_radius = 1.0
	t.rings = 24
	t.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 1.0, 0.55, 0.95)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t.material = mat
	return t


func _make_rally_flag() -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.08
	pole.height = 3.2
	pole.radial_segments = 6
	pole.rings = 1
	st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, 1.6, 0)))
	st.set_material(BuildingModels.color_material(Color("#5a3d26")))
	var mesh := st.commit()
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flag := PrismMesh.new()
	flag.size = Vector3(1.2, 0.9, 0.05)
	st2.append_from(flag, 0, Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0.45, 2.75, 0)))
	st2.set_material(BuildingModels.color_material(IronTheme.GOLD))
	mi.mesh = st2.commit(mesh)
	root.add_child(mi)
	root.visible = false
	add_child(root)
	return root


# --- Borders -------------------------------------------------------------------

## Glowing ground line + low light curtain along each player's border: the
## zero line of (own influence - strongest other influence), traced with
## marching squares so the line is smooth (brief 6.3 / reference look).
func _rebuild_borders() -> void:
	_border_dirty = false
	var cell := 2.0
	var half := state.map.half()
	var n := int(half * 2.0 / cell) + 1
	var np := state.players.size()
	var fields: Array[PackedFloat32Array] = []
	for i in np:
		var f := PackedFloat32Array()
		f.resize(n * n)
		f.fill(-50.0)
		fields.append(f)
	var any := false
	for b in state.buildings:
		if b.type != "settlement" or not b.complete:
			continue
		any = true
		var r := state.border_radius(b.owner)
		var f := fields[b.owner]
		var i0 := clampi(int((b.pos.x - r - 4.0 + half) / cell), 0, n - 1)
		var i1 := clampi(int((b.pos.x + r + 4.0 + half) / cell) + 1, 0, n - 1)
		var j0 := clampi(int((b.pos.y - r - 4.0 + half) / cell), 0, n - 1)
		var j1 := clampi(int((b.pos.y + r + 4.0 + half) / cell) + 1, 0, n - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var p := Vector2(-half + i * cell, -half + j * cell)
				var inf := r - p.distance_to(b.pos)
				if inf > f[j * n + i]:
					f[j * n + i] = inf
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var drew := false
	if any:
		for pid in np:
			var col: Color = state.players[pid].color
			var strength := 1.0 if pid == local_pid else 0.7
			var h := PackedFloat32Array()
			h.resize(n * n)
			var own := fields[pid]
			var has := false
			for idx in n * n:
				if own[idx] <= -49.0:
					h[idx] = -1.0
					continue
				var other := 0.0
				for q in np:
					if q != pid:
						other = maxf(other, fields[q][idx])
				h[idx] = own[idx] - other
				if h[idx] > 0.0:
					has = true
			if not has:
				continue
			drew = true
			for j in n - 1:
				for i in n - 1:
					var a := h[j * n + i]
					var b2 := h[j * n + i + 1]
					var c := h[(j + 1) * n + i + 1]
					var d := h[(j + 1) * n + i]
					var code := (1 if a > 0 else 0) | (2 if b2 > 0 else 0) | (4 if c > 0 else 0) | (8 if d > 0 else 0)
					if code == 0 or code == 15:
						continue
					var x0 := -half + i * cell
					var z0 := -half + j * cell
					var pts: Array[Vector2] = []
					if (a > 0) != (b2 > 0):
						pts.append(Vector2(x0 + cell * a / (a - b2), z0))
					if (b2 > 0) != (c > 0):
						pts.append(Vector2(x0 + cell, z0 + cell * b2 / (b2 - c)))
					if (c > 0) != (d > 0):
						pts.append(Vector2(x0 + cell * d / (d - c), z0 + cell))
					if (d > 0) != (a > 0):
						pts.append(Vector2(x0, z0 + cell * a / (a - d)))
					if pts.size() >= 2:
						_border_seg(st, pts[0], pts[1], col, strength)
					if pts.size() == 4:
						_border_seg(st, pts[2], pts[3], col, strength)
	if drew:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.disable_receive_shadows = true
		st.set_material(mat)
		_border_node.mesh = st.commit()
	else:
		_border_node.mesh = null


func _border_seg(st: SurfaceTool, a: Vector2, b: Vector2, col: Color, strength: float) -> void:
	var ya := state.map.height_at(a) + 0.12
	var yb := state.map.height_at(b) + 0.12
	var dir := (b - a)
	if dir.length() < 0.001:
		return
	# extend a little so segments overlap at the joints
	dir = dir.normalized()
	a -= dir * 0.15
	b += dir * 0.15
	var nrm := Vector2(-dir.y, dir.x) * 0.28
	var c_line := Color(col.lightened(0.35), 0.95 * strength)
	var c_edge := Color(col, 0.0)
	# flat glowing line on the ground (bright centre, soft edges)
	_quad(st, Vector3(a.x + nrm.x, ya, a.y + nrm.y), Vector3(b.x + nrm.x, yb, b.y + nrm.y), Vector3(b.x, yb, b.y), Vector3(a.x, ya, a.y), c_edge, c_edge, c_line, c_line)
	_quad(st, Vector3(a.x, ya, a.y), Vector3(b.x, yb, b.y), Vector3(b.x - nrm.x, yb, b.y - nrm.y), Vector3(a.x - nrm.x, ya, a.y - nrm.y), c_line, c_line, c_edge, c_edge)
	# low curtain of light fading upward
	var c_low := Color(col, 0.45 * strength)
	var c_top := Color(col, 0.0)
	_quad(st, Vector3(a.x, ya, a.y), Vector3(b.x, yb, b.y), Vector3(b.x, yb + 1.3, b.y), Vector3(a.x, ya + 1.3, a.y), c_low, c_low, c_top, c_top)


func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, c0: Color, c1: Color, c2: Color, c3: Color) -> void:
	for t: Array in [[p0, c0], [p1, c1], [p2, c2], [p0, c0], [p2, c2], [p3, c3]]:
		st.set_color(t[1])
		st.add_vertex(t[0])


# --- Placement ghost -----------------------------------------------------------

func _make_ghost() -> void:
	_ghost = Node3D.new()
	_ghost.name = "Ghost"
	_ghost.visible = false
	add_child(_ghost)
	_ghost_mesh = MeshInstance3D.new()
	_ghost_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.add_child(_ghost_mesh)
	_ghost_grid = MeshInstance3D.new()
	_ghost.add_child(_ghost_grid)
	_ghost_mat_ok = _ghost_material(Color(0.45, 1.0, 0.5, 0.45))
	_ghost_mat_bad = _ghost_material(Color(1.0, 0.35, 0.3, 0.45))


func _ghost_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func show_ghost(type: String, p: Vector2, ok: bool) -> void:
	var pl := state.player(local_pid)
	var key := type + str(pl.age)
	if _ghost.get_meta("key", "") != key:
		_ghost.set_meta("key", key)
		_ghost_mesh.mesh = BuildingModels.model(type, pl.age, pl.color).mesh
		_ghost_grid.mesh = _grid_mesh(float(DataDB.building(type).get("footprint_m", 5)))
	_ghost.visible = true
	_ghost.position = Vector3(p.x, state.map.height_at(p) + 0.05, p.y)
	_ghost_mesh.material_override = _ghost_mat_ok if ok else _ghost_mat_bad
	_ghost_grid.material_override = _ghost_mat_ok if ok else _ghost_mat_bad


func hide_ghost() -> void:
	_ghost.visible = false


func _grid_mesh(fp: float) -> ArrayMesh:
	# a footprint square of small tiles, like the reference placement grid
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(ceil(fp))
	var step := fp / n
	for j in n:
		for i in n:
			var x := -fp * 0.5 + i * step + 0.06
			var z := -fp * 0.5 + j * step + 0.06
			var s := step - 0.12
			var c := Color.WHITE
			_quad(st, Vector3(x, 0.1, z), Vector3(x + s, 0.1, z), Vector3(x + s, 0.1, z + s), Vector3(x, 0.1, z + s), c, c, c, c)
	return st.commit()


# --- Frame ---------------------------------------------------------------------

func _process(dt: float) -> void:
	if state == null:
		return
	_time += dt
	if _border_dirty:
		_rebuild_borders()
	_update_buildings()
	_update_units(dt)
