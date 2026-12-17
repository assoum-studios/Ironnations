class_name DecorMeshes
extends RefCounted
## Low-poly, flat-shaded decoration meshes built in code with vertex colours.
## If a CC0 model pack has been fetched (see tools/fetch_assets.sh and
## CREDITS.md), a model at res://assets/models/decor/<kind>.glb replaces the
## procedural mesh automatically.

const MODEL_DIR := "res://assets/models/decor/"

static var _cache: Dictionary = {}


static func get_mesh(kind: String) -> Mesh:
	if _cache.has(kind):
		return _cache[kind]
	var mesh: Mesh = _load_model(kind)
	if mesh == null:
		match kind:
			"pine": mesh = _pine()
			"broadleaf": mesh = _broadleaf()
			"palm": mesh = _palm()
			"rock": mesh = _rock(Color("#8a8378"), 1.0, 7)
			"ore_rock": mesh = _ore_rock()
			"bush": mesh = _bush()
			"flowers": mesh = _flowers()
			"grass": mesh = _grass()
			"reeds": mesh = _reeds()
			"blob_shadow": mesh = _blob_shadow()
			_: mesh = _rock(Color.MAGENTA, 1.0, 1)
	_cache[kind] = mesh
	return mesh


static func material() -> StandardMaterial3D:
	if _cache.has("__mat"):
		return _cache["__mat"]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mat.metallic_specular = 0.2
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache["__mat"] = mat
	return mat


static func _load_model(kind: String) -> Mesh:
	var path := MODEL_DIR + kind + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path)
	if scene == null:
		return null
	var inst := scene.instantiate()
	var found: Mesh = null
	for c in inst.find_children("*", "MeshInstance3D", true, false):
		found = (c as MeshInstance3D).mesh
		break
	inst.free()
	return found


# --- Builders ------------------------------------------------------------------

static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)  # flat shading: the low-poly look
	return st


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, material())
	return m


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


## Cone/cylinder frustum with `sides`, from y0 (radius r0) to y1 (radius r1).
static func _frustum(st: SurfaceTool, y0: float, r0: float, y1: float, r1: float, sides: int, col: Color, jitter: float = 0.0, off: Vector3 = Vector3.ZERO) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var j0 := 1.0 + sin(a0 * 3.0 + y1) * jitter
		var j1 := 1.0 + sin(a1 * 3.0 + y1) * jitter
		var b0 := off + Vector3(cos(a0) * r0 * j0, y0, sin(a0) * r0 * j0)
		var b1 := off + Vector3(cos(a1) * r0 * j1, y0, sin(a1) * r0 * j1)
		var t0 := off + Vector3(cos(a0) * r1 * j0, y1, sin(a0) * r1 * j0)
		var t1 := off + Vector3(cos(a1) * r1 * j1, y1, sin(a1) * r1 * j1)
		var shade := col.darkened(0.08 * float(i % 2))
		if r1 > 0.001:
			_tri(st, b0, t0, b1, shade)
			_tri(st, b1, t0, t1, shade)
		else:
			_tri(st, b0, t0, b1, shade)
		if r0 > 0.001 and y0 > off.y + 0.01:
			_tri(st, off + Vector3(0, y0, 0), b0, b1, shade.darkened(0.25))


static func _blob(st: SurfaceTool, center: Vector3, radius: Vector3, col: Color, seed_f: float) -> void:
	# Low-poly icosphere-ish blob (2 rings + caps), slightly irregular.
	var rings := [-0.55, 0.0, 0.6]
	var sides := 7
	var pts: Array = []
	for ri in rings.size():
		var yf: float = rings[ri]
		var rr := sqrt(maxf(0.0, 1.0 - yf * yf))
		var row: Array[Vector3] = []
		for i in sides:
			var a := TAU * (i + 0.5 * ri) / sides
			var j := 1.0 + 0.14 * sin(a * 2.0 + seed_f + ri)
			row.append(center + Vector3(cos(a) * rr * radius.x * j, yf * radius.y, sin(a) * rr * radius.z * j))
		pts.append(row)
	var top := center + Vector3(0, radius.y, 0)
	var bottom := center - Vector3(0, radius.y * 0.8, 0)
	for i in sides:
		var n := (i + 1) % sides
		_tri(st, bottom, pts[0][n], pts[0][i], col.darkened(0.25))
		for ri in rings.size() - 1:
			var lo: Array = pts[ri]
			var hi: Array = pts[ri + 1]
			var shade := col.lightened(0.06 * ri).darkened(0.05 * float(i % 2))
			_tri(st, lo[i], lo[n], hi[i], shade)
			_tri(st, lo[n], hi[n], hi[i], shade)
		_tri(st, top, pts[rings.size() - 1][i], pts[rings.size() - 1][n], col.lightened(0.15))


static func _pine() -> ArrayMesh:
	var st := _st()
	var trunk := Color("#6b4a2f")
	var green := Color("#2f6b3a")
	_frustum(st, 0.0, 0.28, 1.4, 0.2, 5, trunk)
	_frustum(st, 1.0, 1.9, 3.4, 0.0, 7, green, 0.08)
	_frustum(st, 2.4, 1.5, 4.6, 0.0, 7, green.lightened(0.08), 0.08)
	_frustum(st, 3.7, 1.0, 5.6, 0.0, 6, green.lightened(0.16), 0.06)
	return _finish(st)


static func _broadleaf() -> ArrayMesh:
	var st := _st()
	_frustum(st, 0.0, 0.32, 2.2, 0.22, 6, Color("#6e4b2e"))
	var leaf := Color("#5f8f2e")
	_blob(st, Vector3(0, 3.2, 0), Vector3(1.9, 1.5, 1.9), leaf, 0.3)
	_blob(st, Vector3(0.9, 2.8, 0.5), Vector3(1.2, 1.0, 1.2), leaf.lightened(0.1), 1.7)
	_blob(st, Vector3(-0.8, 3.0, -0.6), Vector3(1.1, 1.0, 1.1), Color("#7a9e33"), 2.9)
	return _finish(st)


static func _palm() -> ArrayMesh:
	var st := _st()
	var trunk := Color("#8a6a42")
	var off := Vector3.ZERO
	for k in 5:
		var nxt := off + Vector3(0.12, 0.9, 0.0)
		_frustum(st, off.y, 0.22 - k * 0.02, nxt.y, 0.2 - k * 0.02, 5, trunk.darkened(0.06 * (k % 2)), 0.0, Vector3(off.x, 0, off.z))
		off = nxt
	var top := off
	var leaf := Color("#4f8a2a")
	for i in 7:
		var a := TAU * i / 7.0
		var dirv := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dirv.z, 0, dirv.x) * 0.35
		var tip := top + dirv * 2.4 + Vector3(0, -0.9, 0)
		var midp := top + dirv * 1.2 + Vector3(0, 0.35, 0)
		_tri(st, top, midp + side, tip, leaf)
		_tri(st, top, tip, midp - side, leaf.darkened(0.1))
	return _finish(st)


static func _rock(col: Color, size: float, seed_i: int) -> ArrayMesh:
	var st := _st()
	_blob(st, Vector3(0, 0.35 * size, 0), Vector3(1.1, 0.7, 0.9) * size, col, float(seed_i))
	return _finish(st)


static func _ore_rock() -> ArrayMesh:
	var st := _st()
	_blob(st, Vector3(0, 0.6, 0), Vector3(1.3, 1.0, 1.1), Color("#6f6a66"), 1.0)
	_blob(st, Vector3(0.7, 0.4, 0.5), Vector3(0.6, 0.5, 0.6), Color("#7c7671"), 4.0)
	# Ore veins: warm metallic crystals.
	var ore := Color("#c07a3a")
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var base := Vector3(cos(a) * 0.7, 0.7, sin(a) * 0.6)
		_frustum(st, 0.0, 0.18, 0.55, 0.0, 4, ore.lightened(0.1 * i), 0.0, base)
	return _finish(st)


static func _bush() -> ArrayMesh:
	var st := _st()
	_blob(st, Vector3(0, 0.45, 0), Vector3(0.8, 0.55, 0.8), Color("#4e7f2c"), 0.5)
	_blob(st, Vector3(0.5, 0.35, 0.2), Vector3(0.5, 0.4, 0.5), Color("#5c8f33"), 2.5)
	return _finish(st)


static func _flowers() -> ArrayMesh:
	var st := _st()
	var cols := [Color("#f2d24b"), Color("#e8e3d8"), Color("#d9603b"), Color("#b77ad6")]
	for i in 6:
		var a := TAU * i / 6.0 + i
		var p := Vector3(cos(a) * 0.5 * (0.4 + 0.1 * i), 0.0, sin(a) * 0.5 * (0.4 + 0.1 * i))
		var c: Color = cols[i % cols.size()]
		_tri(st, p + Vector3(-0.03, 0, 0), p + Vector3(0.0, 0.35, 0), p + Vector3(0.03, 0, 0), Color("#4f7a2a"))
		_frustum(st, 0.3, 0.12, 0.38, 0.0, 4, c, 0.0, p)
	return _finish(st)


static func _grass() -> ArrayMesh:
	var st := _st()
	var c := Color("#7ea33c")
	for i in 5:
		var a := TAU * i / 5.0
		var base := Vector3(cos(a) * 0.15, 0, sin(a) * 0.15)
		var tip := base * 2.4 + Vector3(0, 0.55 + 0.1 * (i % 2), 0)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.07
		_tri(st, base - side, tip, base + side, c.lightened(0.05 * i))
	return _finish(st)


static func _reeds() -> ArrayMesh:
	var st := _st()
	var c := Color("#8a9a45")
	for i in 7:
		var a := TAU * i / 7.0
		var base := Vector3(cos(a) * 0.3, 0, sin(a) * 0.3)
		var tip := base * 1.3 + Vector3(0, 1.1 + 0.2 * (i % 3), 0)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.05
		_tri(st, base - side, tip, base + side, c.darkened(0.05 * (i % 2)))
	return _finish(st)


## Soft dark disc used as a cheap fake shadow under trees on Low/Medium.
static func _blob_shadow() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 10
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		st.set_color(Color(0.05, 0.04, 0.02, 0.55))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(0, 0.12, 0))
		st.set_color(Color(0, 0, 0, 0.0))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(cos(a1) * 1.8, 0.12, sin(a1) * 1.8))
		st.set_color(Color(0, 0, 0, 0.0))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(cos(a0) * 1.8, 0.12, sin(a0) * 1.8))
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_is_srgb = true
	mat.albedo_color = Color.WHITE
	m.surface_set_material(0, mat)
	return m
