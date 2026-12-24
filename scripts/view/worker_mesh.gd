class_name WorkerMesh
extends RefCounted
## Low-poly worker figure (tunic in the owner's colour), the tool they swing,
## and windmill sails. Quaternius animated characters replace the worker in
## milestone 3 together with the soldiers.

static var _cache: Dictionary = {}


static func body(team: Color) -> ArrayMesh:
	var key := "body" + team.to_html()
	if _cache.has(key):
		return _cache[key]
	var parts := _Parts.new()
	var skin := Color("#e0b48a")
	var trousers := Color("#5a4632")
	var boots := Color("#3a2a1c")
	var tunic := team.lerp(Color("#d8cbb0"), 0.15)
	parts.box(Vector3(-0.17, 0.0, 0), Vector3(0.22, 0.16, 0.3), boots)
	parts.box(Vector3(0.17, 0.0, 0), Vector3(0.22, 0.16, 0.3), boots)
	parts.box(Vector3(-0.15, 0.16, 0), Vector3(0.2, 0.56, 0.22), trousers)
	parts.box(Vector3(0.15, 0.16, 0), Vector3(0.2, 0.56, 0.22), trousers)
	parts.box(Vector3(0, 0.66, 0), Vector3(0.62, 0.66, 0.36), tunic)          # torso
	parts.box(Vector3(0, 0.66, 0), Vector3(0.66, 0.1, 0.4), Color("#4a3322"))  # belt
	parts.box(Vector3(-0.39, 0.78, 0), Vector3(0.16, 0.5, 0.18), tunic)       # arms
	parts.box(Vector3(0.39, 0.78, 0), Vector3(0.16, 0.5, 0.18), tunic)
	parts.box(Vector3(-0.39, 0.66, 0), Vector3(0.14, 0.14, 0.15), skin)
	parts.box(Vector3(0.39, 0.66, 0), Vector3(0.14, 0.14, 0.15), skin)
	parts.sphere(Vector3(0, 1.52, 0), 0.23, skin)                             # head
	parts.cone(Vector3(0, 1.66, 0), 0.34, 0.26, Color("#c9a66b"))             # straw hat
	_cache[key] = parts.commit()
	return _cache[key]


static func tool_mesh() -> ArrayMesh:
	if _cache.has("tool"):
		return _cache["tool"]
	var parts := _Parts.new()
	parts.box(Vector3(0, -0.05, 0), Vector3(0.06, 0.06, 0.9), Color("#7a5232"))     # handle forward
	parts.box(Vector3(0, -0.12, 0.85), Vector3(0.1, 0.26, 0.14), Color("#9aa3ad"))  # head
	_cache["tool"] = parts.commit()
	return _cache["tool"]


static func sails() -> ArrayMesh:
	if _cache.has("sails"):
		return _cache["sails"]
	var parts := _Parts.new()
	for k in 4:
		var b := Basis(Vector3.BACK, k * PI * 0.5)
		parts.box_xf(Transform3D(b, b * Vector3(0, 1.6, 0)), Vector3(0.14, 3.2, 0.1), Color("#6b4a2f"))
		parts.box_xf(Transform3D(b, b * Vector3(0.38, 1.9, 0.02)), Vector3(0.62, 2.4, 0.04), Color("#e8dcc0"))
	parts.sphere(Vector3(0, -0.2, 0), 0.25, Color("#4a3322"))
	_cache["sails"] = parts.commit()
	return _cache["sails"]


class _Parts:
	var _groups: Dictionary = {}

	func _st(c: Color) -> SurfaceTool:
		var key := c.to_html()
		if not _groups.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(BuildingModels.color_material(c))
			_groups[key] = st
		return _groups[key]

	func box(bottom: Vector3, size: Vector3, c: Color) -> void:
		box_xf(Transform3D(Basis(), bottom + Vector3(0, size.y * 0.5, 0)), size, c)

	func box_xf(xf: Transform3D, size: Vector3, c: Color) -> void:
		var m := BoxMesh.new()
		m.size = size
		_st(c).append_from(m, 0, xf)

	func sphere(p: Vector3, r: float, c: Color) -> void:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = 8
		m.rings = 4
		_st(c).append_from(m, 0, Transform3D(Basis(), p))

	func cone(bottom: Vector3, r: float, h: float, c: Color) -> void:
		var m := CylinderMesh.new()
		m.top_radius = 0.02
		m.bottom_radius = r
		m.height = h
		m.radial_segments = 8
		m.rings = 1
		_st(c).append_from(m, 0, Transform3D(Basis(), bottom + Vector3(0, h * 0.5, 0)))

	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for k: String in _groups:
			mesh = (_groups[k] as SurfaceTool).commit(mesh)
		return mesh
