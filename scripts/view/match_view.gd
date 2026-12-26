class_name MatchView
extends Node3D
## Draws a GameState: buildings (rising out of the ground with scaffolding
## while built), workers (animated, instanced per player), glowing borders,
## city names, selection rings, rally flags and the placement ghost.
## Purely visual: it never changes the simulation.


var state: GameState
var local_pid := 0
var selected_units: Array[int] = []
var selected_building := -1

var _bviews: Dictionary = {}      # building id -> Dictionary
var _udisp: Dictionary = {}       # unit id -> {pos: Vector2, yaw: float, phase: float}
var units_view: UnitView
var fx: FxLayer
var _wear_dirty := true
var _wear_t := 0.0
var _emit_t := 0.0
var dressing: Array = []          # {"name", "pos", "rot", "owner", "scale"}: props with no rules, looks only
var _border_node := MeshInstance3D.new()
var _border_dirty := true
var _ghost: Node3D
var _ghost_mesh: MeshInstance3D
var _ghost_grid: MeshInstance3D
var _ghost_mat_ok: StandardMaterial3D
var _ghost_mat_bad: StandardMaterial3D
var _rally_flag: Node3D
var _time := 0.0
var _batches: Dictionary = {}   # owner colour|age|area -> {mi, items: key -> [Mesh, Transform3D], dirty}: merged meshes
var _carts: Dictionary = {}     # trade cart unit id -> MeshInstance3D of the cart it pulls


func setup(s: GameState, pid: int) -> void:
	state = s
	local_pid = pid
	name = "MatchView"
	fx = FxLayer.new()
	add_child(fx)
	units_view = UnitView.new()
	units_view.fx = fx
	add_child(units_view)
	units_view.setup(state, _udisp, local_pid)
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
	state.unit_removed.connect(func(u: SimUnit) -> void:
		_udisp.erase(u.id)
		selected_units.erase(u.id)
		if _carts.has(u.id):
			(_carts[u.id] as Node).queue_free()
			_carts.erase(u.id))
	state.building_captured.connect(_on_building_captured)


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
		plinth.mesh = _plinth_mesh(b.footprint * 0.95, hi - lo + 0.6)
		plinth.position.y = 0.06
		plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # at ground level: no visible shadow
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
	label.font_size = 32
	label.outline_size = 12
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.no_depth_test = true
	label.render_priority = 2
	root.add_child(label)
	_bviews[b.id] = {"root": root, "model": mi, "scaffold": scaffold, "label": label, "age": -1, "extras": [], "height": 4.0, "done": false}
	_refresh_building(b, false)
	_wear_dirty = true
	if b.type == "settlement":
		_border_dirty = true
	if b.type == "wall" or b.type == "gate":
		for o in state.buildings:
			if (o.type == "wall" or o.type == "gate") and o.pos.distance_to(b.pos) < 4.6:
				_orient_wall(o)


## Turns a wall segment along the line it belongs to (its nearest neighbour).
func _orient_wall(b: SimBuilding) -> void:
	var v: Dictionary = _bviews.get(b.id, {})
	if v.is_empty():
		return
	var best := Vector2.ZERO
	var best_d := 4.6
	for o in state.buildings:
		if o != b and (o.type == "wall" or o.type == "gate") and o.owner == b.owner:
			var d := o.pos.distance_to(b.pos)
			if d < best_d:
				best_d = d
				best = o.pos - b.pos
	if best != Vector2.ZERO:
		(v.model as Node3D).rotation.y = atan2(-best.y, best.x)


func _refresh_building(b: SimBuilding, completed_now: bool) -> void:
	var v: Dictionary = _bviews.get(b.id, {})
	if v.is_empty():
		return
	var p := state.player(b.owner)
	var m := BuildingModels.model(b.type, p.age, p.color, b.is_capital)
	(v.model as MeshInstance3D).mesh = m.mesh
	(v.model as MeshInstance3D).set_instance_shader_parameter("team_color", p.color)
	(v.model as MeshInstance3D).set_instance_shader_parameter("age_style", m.get("age_style", 2.0))
	v.age_style = float(m.get("age_style", 2.0))
	v.height = m.height
	v.age = p.age
	v.owner = b.owner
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
	_batch_drop("b%d" % b.id)
	if not v.is_empty():
		(v.model as Node3D).visible = true
		var root: Node3D = v.root
		var tw := create_tween()
		tw.tween_property(root, "position:y", root.position.y - float(v.height), 0.6).set_ease(Tween.EASE_IN)
		tw.tween_callback(root.queue_free)
		fx.burst(root.position, 34, b.footprint * 0.45)
		_wear_dirty = true
	_bviews.erase(b.id)
	if selected_building == b.id:
		selected_building = -1
	if b.type == "settlement":
		_border_dirty = true


## Flag swap: the captured building takes the new owner's colours with a burst.
func _on_building_captured(b: SimBuilding, _old: int) -> void:
	var v: Dictionary = _bviews.get(b.id, {})
	if v.is_empty():
		return
	_refresh_building(b, false)
	if b.type == "settlement":
		_pop(v.root)
		fx.burst((v.root as Node3D).position, 40, b.footprint * 0.5)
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


func _make_extra(x: Dictionary) -> Node3D:
	var n := Node3D.new()
	n.position = x.pos
	n.set_meta("kind", String(x.kind))
	match String(x.kind):
		"mill_sails":
			var ms := MeshInstance3D.new()
			ms.mesh = LookKit.model("sails")
			ms.name = "Spin"
			n.add_child(ms)
		"crops":
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = LookKit.model("wheat")
			mm.instance_count = 121
			for i in 121:
				var q := Vector3(-2.35 + (i % 11) * 0.47 + randf_range(-0.12, 0.12), 0.02, -2.35 + (i / 11) * 0.47 + randf_range(-0.1, 0.1))
				var k := randf_range(0.75, 1.05)
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(k, k, k)), q))
				mm.set_instance_custom_data(i, Color(1.25, 1.0, 0.62).lerp(Color(1.45, 1.12, 0.66), randf()))
			var wm := MultiMeshInstance3D.new()
			wm.multimesh = mm
			wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(wm)
		"fire", "fire_glow":
			var li := OmniLight3D.new()
			li.light_color = Color(1.0, 0.55, 0.2)
			li.light_energy = 1.6
			li.omni_range = 5.0
			li.shadow_enabled = false
			n.add_child(li)
		"sails":
			var sails := MeshInstance3D.new()
			sails.mesh = WorkerMesh.sails()
			sails.name = "Spin"
			n.add_child(sails)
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
		if int(v.age) != p.age or int(v.get("owner", b.owner)) != b.owner:
			_refresh_building(b, false)
		var model: MeshInstance3D = v.model
		var scaffold: MeshInstance3D = v.scaffold
		var label: Label3D = v.label
		var hgt: float = v.height
		if b.complete:
			model.position.y = 0.0
			scaffold.visible = false
			if b.type == "wall" or b.type == "gate":
				# finished wall pieces are drawn together, one draw call per piece shape
				model.visible = not _batch_put(model.mesh, "b%d" % b.id, (v.root as Node3D).transform * model.transform, p.color, float(v.get("age_style", 2.0)))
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
		var cap_t := state.combat.capture_progress(b.id) if b.type == "settlement" else 0.0
		if cap_t > 0.0:
			label.text = "⚑ %s %d%%" % [b.name, int(cap_t * 100.0)]
			label.modulate = Color(1, 0.45, 0.35).lerp(Color(1, 0.9, 0.6), 0.5 + 0.5 * sin(_time * 8.0))
		elif b.type == "settlement" and b.complete:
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
	_flush_batches()


## Finished wall pieces and props are merged into one mesh per owner, age look and
## 32 m area (plain meshes, so every renderer draws them the same). Rebuilt on change.
func _batch_put(mesh: Mesh, key: String, xf: Transform3D, team: Color, age: float) -> bool:
	if mesh == null or mesh.get_surface_count() != 1 or mesh.surface_get_material(0) != LookKit.world_material():
		return false
	var cell := Vector2i(floori(xf.origin.x / 32.0), floori(xf.origin.z / 32.0))
	var bkey := "%s|%.0f|%d|%d" % [team.to_html(false), age, cell.x, cell.y]
	var bt: Dictionary = _batches.get(bkey, {})
	if bt.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "Batch"
		add_child(mi)
		mi.set_instance_shader_parameter("team_color", team)
		mi.set_instance_shader_parameter("age_style", age)
		bt = {"mi": mi, "items": {}, "dirty": true}
		_batches[bkey] = bt
	var old: Variant = bt.items.get(key)
	if old == null or old[0] != mesh or not (old[1] as Transform3D).is_equal_approx(xf):
		_batch_drop(key)
		bt.items[key] = [mesh, xf]
		bt.dirty = true
	return true


func _batch_drop(key: String) -> void:
	for bt: Dictionary in _batches.values():
		if bt.items.has(key):
			bt.items.erase(key)
			bt.dirty = true


func _flush_batches() -> void:
	for bt: Dictionary in _batches.values():
		if not bt.dirty:
			continue
		bt.dirty = false
		(bt.mi as MeshInstance3D).mesh = _merge(bt.items.values())


static func _merge(items: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c0 := PackedByteArray()
	var idx := PackedInt32Array()
	for it: Array in items:
		var m: Mesh = it[0]
		var xf: Transform3D = it[1]
		for si in m.get_surface_count():
			var a := m.surface_get_arrays(si)
			var base := verts.size()
			verts.append_array(xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			norms.append_array(Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			cols.append_array(a[Mesh.ARRAY_COLOR])
			uv.append_array(a[Mesh.ARRAY_TEX_UV])
			uv2.append_array(a[Mesh.ARRAY_TEX_UV2])
			c0.append_array(a[Mesh.ARRAY_CUSTOM0])
			var ii: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var start := idx.size()
			idx.append_array(ii)
			for k in range(start, idx.size()):
				idx[k] += base
	var out := ArrayMesh.new()
	if verts.is_empty():
		return out
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_INDEX] = idx
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	out.surface_set_material(0, LookKit.world_material())
	return out


# --- Workers -------------------------------------------------------------------

func _update_units(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		units_view.far = cam.global_position.y > 70.0
	units_view.update(dt, selected_units)
	var sb := state.get_building(selected_building) if selected_building >= 0 else null
	if sb != null:
		var v: Dictionary = _bviews.get(sb.id, {})
		var y: float = (v.root as Node3D).position.y if not v.is_empty() else state.map.height_at(sb.pos)
		units_view.building_ring(Vector3(sb.pos.x, y + 0.14, sb.pos.y), sb.footprint * 0.72, state.player(sb.owner).color)
	_update_carts()
	# rally flag of the selected building
	_rally_flag.visible = sb != null and sb.owner == local_pid and sb.rally != Vector2.INF
	if _rally_flag.visible:
		_rally_flag.position = Vector3(sb.rally.x, state.map.height_at(sb.rally), sb.rally.y)
		_rally_flag.rotation.y = sin(_time * 2.0) * 0.08


## Trade carts: the unit model walks in front, pulling a cart prop.
func _update_carts() -> void:
	for u in state.units:
		if u.type != "trade_cart":
			continue
		var d: Dictionary = _udisp.get(u.id, {})
		if d.is_empty():
			continue
		var mi: MeshInstance3D = _carts.get(u.id)
		if mi == null:
			mi = MeshInstance3D.new()
			mi.mesh = LookKit.model("cart")
			add_child(mi)
			mi.set_instance_shader_parameter("team_color", state.player(u.owner).color)
			_carts[u.id] = mi
		var yaw := float(d.yaw)
		var p: Vector2 = d.pos - Vector2(sin(yaw), cos(yaw)) * 2.1
		mi.position = Vector3(p.x, state.map.height_at(p), p.y)
		mi.rotation.y = yaw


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
		mat.vertex_color_is_srgb = true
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
	var nrm := Vector2(-dir.y, dir.x) * 0.24
	var c_line := Color(col.lightened(0.18), 0.85 * strength)
	var c_edge := Color(col, 0.0)
	# flat glowing line on the ground (bright centre, soft edges)
	_quad(st, Vector3(a.x + nrm.x, ya, a.y + nrm.y), Vector3(b.x + nrm.x, yb, b.y + nrm.y), Vector3(b.x, yb, b.y), Vector3(a.x, ya, a.y), c_edge, c_edge, c_line, c_line)
	_quad(st, Vector3(a.x, ya, a.y), Vector3(b.x, yb, b.y), Vector3(b.x - nrm.x, yb, b.y - nrm.y), Vector3(a.x - nrm.x, ya, a.y - nrm.y), c_line, c_line, c_edge, c_edge)
	# low curtain of light fading upward
	var c_low := Color(col, 0.30 * strength)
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
	_wear_t -= dt
	if _wear_dirty and _wear_t <= 0.0:
		_wear_t = 1.0
		_rebuild_wear()
	_update_buildings()
	_emit(dt)
	_update_units(dt)


# --- Ground wear, dressing, smoke -------------------------------------------------

static func _plinth_mesh(size: float, depth: float) -> ArrayMesh:
	# stone foundation in the look kit's vertex format (top at y = 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA8_UNORM)
	var h := size * 0.5
	for k in 4:
		var b := Basis(Vector3.UP, k * PI * 0.5)
		var pts := [Vector3(-h, 0, h), Vector3(h, 0, h), Vector3(h, -depth, h), Vector3(-h, -depth, h)]
		var uvs := [Vector2(-h, 0), Vector2(h, 0), Vector2(h, depth), Vector2(-h, depth)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(b * Vector3(0, 0, 1))
			st.set_color(Color(0.9, 0.86, 0.78, 0.0))
			st.set_uv((uvs[i] as Vector2) * 0.345)
			st.set_uv2(Vector2(0, 1.0 if i in [0, 1, 0] else 0.55))
			st.set_custom(0, Color(0, 0.85, 0, 0))
			st.add_vertex(b * (pts[i] as Vector3))
	st.set_material(LookKit.world_material())
	return st.commit()


## Trodden earth around buildings and paths from each one to its Settlement.
func _rebuild_wear() -> void:
	_wear_dirty = false
	var n := 512
	var half := state.map.half()
	var k := float(n) / (half * 2.0)
	var w := PackedFloat32Array()
	var g := PackedFloat32Array()
	w.resize(n * n)
	g.resize(n * n)
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.09
	var stamp := func(c: Vector2, r: float, amount: float, arr: PackedFloat32Array) -> PackedFloat32Array:
		var x0 := clampi(int((c.x + half - r * 1.4) * k), 0, n - 1)
		var x1 := clampi(int((c.x + half + r * 1.4) * k), 0, n - 1)
		var z0 := clampi(int((c.y + half - r * 1.4) * k), 0, n - 1)
		var z1 := clampi(int((c.y + half + r * 1.4) * k), 0, n - 1)
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				var p := Vector2(x / k - half, z / k - half)
				var d := p.distance_to(c) / (r * (1.0 + 0.35 * noise.get_noise_2d(p.x * 3.0, p.y * 3.0)))
				var v := amount * (1.0 - smoothstep(0.55, 1.25, d))
				if v > arr[z * n + x]:
					arr[z * n + x] = v
		return arr
	for b in state.buildings:
		var r := b.footprint * 0.5
		if b.type == "wall" or b.type == "gate":
			w = stamp.call(b.pos, 2.6, 0.85 if b.type == "gate" else 0.55, w)
		else:
			w = stamp.call(b.pos, r + (2.8 if b.type == "settlement" else 1.7), 0.9, w)
		if b.type == "settlement":
			g = stamp.call(b.pos + Vector2(0, r + 1.0), r + 1.0, 0.95, g)
		var hub: SimBuilding = null
		for s in state.settlements_of(b.owner):
			if s != b and (hub == null or s.pos.distance_to(b.pos) < hub.pos.distance_to(b.pos)):
				hub = s
		if hub != null and b.type != "wall" and b.pos.distance_to(hub.pos) < 60.0:
			var a := b.pos + Vector2(0, r * 0.8)
			var e := hub.pos + Vector2(0, hub.footprint * 0.5 + 2.0)
			var steps := int(a.distance_to(e) / 0.9)
			var side := (e - a).normalized().orthogonal()
			for i in steps:
				var f := float(i) / float(maxi(steps, 1))
				var q := a.lerp(e, f) + side * (noise.get_noise_1d(float(b.id) * 40.0 + f * 60.0) * 3.2 * sin(f * PI))
				w = stamp.call(q, 1.25, 0.8, w)
	for d: Dictionary in dressing:
		w = stamp.call(d.pos, 1.8, 0.7, w)
	var data := PackedByteArray()
	data.resize(n * n * 2)
	for i in n * n:
		data[i * 2] = int(clampf(w[i], 0, 1) * 255.0)
		data[i * 2 + 1] = int(clampf(g[i], 0, 1) * 255.0)
	LookKit.set_wear(ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RG8, data)), half)


## Places looks-only props (barrels, carts, fires). They block nothing.
func add_dressing(name: String, p: Vector2, rot := 0.0, owner := 0, s := 1.0) -> void:
	# drawn in a batch per prop shape; the node only anchors lights and fire
	var mi := Node3D.new()
	mi.position = Vector3(p.x, state.map.height_at(p) - 0.03, p.y)
	mi.rotation.y = rot
	mi.scale = Vector3.ONE * s
	add_child(mi)
	if _batch_put(LookKit.model(name), "d%d" % dressing.size(), mi.transform, state.player(owner).color, 2.0):
		_flush_batches()
	else:
		var m := MeshInstance3D.new()
		m.mesh = LookKit.model(name)
		mi.add_child(m)
		m.set_instance_shader_parameter("team_color", state.player(owner).color)
	dressing.append({"name": name, "pos": p, "rot": rot, "owner": owner, "node": mi})
	if name == "brazier":
		var li := OmniLight3D.new()
		li.light_color = Color(1.0, 0.55, 0.2)
		li.light_energy = 1.4
		li.omni_range = 4.5
		li.position.y = 1.9
		mi.add_child(li)
	_wear_dirty = true


## Chimney smoke, fires, and buildings that burn when badly hurt.
func _emit(dt: float) -> void:
	_emit_t += dt
	if _emit_t < 0.09:
		return
	_emit_t = 0.0
	var cam := get_viewport().get_camera_3d()
	var focus := cam.global_position if cam != null else Vector3.ZERO
	for b in state.buildings:
		var v: Dictionary = _bviews.get(b.id, {})
		if v.is_empty() or not b.complete:
			continue
		var root: Node3D = v.root
		if root.global_position.distance_to(focus) > 130.0:
			continue
		for e: Node3D in v.extras:
			var kind := String(e.get_meta("kind", ""))
			if kind == "smoke" and randf() < 0.22:
				fx.smoke(e.global_position, 0.75, 0.62, 0.34)
			elif kind == "fire":
				fx.flame(e.global_position, 0.75)
		var f := b.hp / maxf(b.max_hp, 1.0)
		if f < 0.6:
			var h: float = float(v.height) * 0.55
			var n := 2 if f < 0.35 else 1
			for i in n:
				var a := float(b.id) * 2.4 + float(i) * 2.6
				var o := Vector3(cos(a), 0, sin(a)) * b.footprint * 0.24 + Vector3(0, h, 0)
				fx.flame(root.position + o, 1.7)
				fx.flame(root.position + o, 1.3)
				if randf() < 0.5:
					fx.smoke(root.position + o + Vector3(0, 1.0, 0), 1.9, 0.16, 0.55)
	for d: Dictionary in dressing:
		if d.name == "brazier":
			for i in 2:
				fx.flame((d.node as Node3D).position + Vector3(0, 1.85, 0), 0.85)
