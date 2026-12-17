class_name TerrainBuilder
extends RefCounted
## Turns a MapData into renderable nodes: chunked terrain meshes, shallow water
## ribbons and instanced decorations (MultiMesh, one draw call per kind).

const CHUNK_CELLS := 32
const GROUND_COLORS := {
	MapData.Ground.GRASS: [Color("#467627"), Color("#6f9a38")],
	MapData.Ground.DIRT: [Color("#86704c"), Color("#9c8560")],
	MapData.Ground.SAND: [Color("#c9a874"), Color("#dcc08c")],
	MapData.Ground.ROCK: [Color("#7d776d"), Color("#958e82")],
	MapData.Ground.RIVERBED: [Color("#6c6a4e"), Color("#7f7a58")],
	MapData.Ground.FIELD_GRASS: [Color("#6d9a3a"), Color("#86a845")],
	MapData.Ground.FOREST_FLOOR: [Color("#3b6324"), Color("#56782c")],
}
const TREE_KINDS := ["pine", "broadleaf", "palm"]

static var _noise_tex: Texture2D


static func noise_texture() -> Texture2D:
	if _noise_tex == null:
		var n := FastNoiseLite.new()
		n.seed = 1337
		n.frequency = 0.02
		n.fractal_octaves = 3
		var img := n.get_seamless_image(256, 256)
		img.generate_mipmaps()
		_noise_tex = ImageTexture.create_from_image(img)
	return _noise_tex


static func build(m: MapData, parent: Node3D, quality: int) -> void:
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	parent.add_child(terrain)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("detail_tex", noise_texture())
	var cells := m.res - 1
	var cz := 0
	while cz < cells:
		var cx := 0
		while cx < cells:
			var mi := MeshInstance3D.new()
			mi.mesh = _chunk_mesh(m, cx, cz, mini(cx + CHUNK_CELLS, cells), mini(cz + CHUNK_CELLS, cells))
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.name = "Chunk_%d_%d" % [cx, cz]
			terrain.add_child(mi)
			cx += CHUNK_CELLS
		cz += CHUNK_CELLS
	_build_water(m, parent)
	_build_decorations(m, parent, quality)


static func _ground_color(m: MapData, i: int) -> Color:
	var pair: Array = GROUND_COLORS[m.ground[i]]
	var c: Color = (pair[0] as Color).lerp(pair[1], m.tint[i])
	return c


static func _normal_at(m: MapData, ix: int, iz: int) -> Vector3:
	var l := m.heights[m.index(maxi(ix - 1, 0), iz)]
	var r := m.heights[m.index(mini(ix + 1, m.res - 1), iz)]
	var d := m.heights[m.index(ix, maxi(iz - 1, 0))]
	var u := m.heights[m.index(ix, mini(iz + 1, m.res - 1))]
	return Vector3(l - r, 2.0 * m.cell_m, d - u).normalized()


static func _chunk_mesh(m: MapData, x0: int, z0: int, x1: int, z1: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var w := x1 - x0 + 1
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var i := m.index(ix, iz)
			var p := m.vertex_pos(ix, iz)
			verts.append(Vector3(p.x, m.heights[i], p.y))
			normals.append(_normal_at(m, ix, iz))
			colors.append(_ground_color(m, i))
	for z in z1 - z0:
		for x in x1 - x0:
			var a := z * w + x
			var b := a + 1
			var c := a + w
			var d := c + 1
			# Clockwise when seen from above (Godot front faces).
			indices.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _water_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	mat.set_shader_parameter("noise_tex", noise_texture())
	return mat


static func _build_water(m: MapData, parent: Node3D) -> void:
	var mat := _water_material()
	var half_w := m.river_width_m * 0.5 + 0.6
	var ri := 0
	for line in m.rivers:
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()
		var along := 0.0
		for i in line.size():
			var prev := line[maxi(i - 1, 0)]
			var nxt := line[mini(i + 1, line.size() - 1)]
			var dirv := (nxt - prev).normalized()
			var nrm := Vector2(-dirv.y, dirv.x)
			if i > 0:
				along += line[i].distance_to(line[i - 1])
			var y := m.height_at(line[i]) + 0.55
			var lp := line[i] + nrm * half_w
			var rp := line[i] - nrm * half_w
			verts.append(Vector3(lp.x, y, lp.y))
			verts.append(Vector3(rp.x, y, rp.y))
			uvs.append(Vector2(along / 10.0, 0.0))
			uvs.append(Vector2(along / 10.0, 1.0))
			if i > 0:
				var a := (i - 1) * 2
				indices.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var normals := PackedVector3Array()
		normals.resize(verts.size())
		normals.fill(Vector3.UP)
		arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = "River_%d" % ri
		parent.add_child(mi)
		ri += 1
	for o in m.oases:
		var disc := CylinderMesh.new()
		disc.top_radius = 9.0
		disc.bottom_radius = 9.0
		disc.height = 0.05
		var mi := MeshInstance3D.new()
		mi.mesh = disc
		mi.material_override = mat
		mi.position = Vector3(o.x, m.height_at(o) + 0.55, o.y)
		parent.add_child(mi)


static func _build_decorations(m: MapData, parent: Node3D, quality: int) -> void:
	var by_kind := {}
	for d in m.decorations:
		if not by_kind.has(d.kind):
			by_kind[d.kind] = []
		by_kind[d.kind].append(d)
	# Low quality drops the smallest props to save fill-rate.
	if quality == 0:
		by_kind.erase("grass")
		by_kind.erase("flowers")
	var decor := Node3D.new()
	decor.name = "Decorations"
	parent.add_child(decor)
	var shadows: Array = []
	for kind in by_kind:
		var list: Array = by_kind[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = DecorMeshes.get_mesh(kind)
		mm.instance_count = list.size()
		for i in list.size():
			var d: Dictionary = list[i]
			var p: Vector2 = d.pos
			var s: float = d.scale
			var xb := Basis(Vector3.UP, d.rot).scaled(Vector3(s, s, s))
			mm.set_instance_transform(i, Transform3D(xb, Vector3(p.x, m.height_at(p) - 0.05, p.y)))
			if kind in TREE_KINDS or kind == "ore_rock":
				shadows.append(Transform3D(Basis(Vector3.UP, d.rot).scaled(Vector3(s * 1.5, 1.0, s * 1.1)), Vector3(p.x + 1.8 * s, m.height_at(p + Vector2(1.8 * s, -0.3 * s)), p.y - 0.3 * s)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = "Decor_" + kind
		var big: bool = kind in TREE_KINDS or kind == "ore_rock" or kind == "rock"
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (big and quality >= 2) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		decor.add_child(mmi)
	# Fake blob shadows when real shadows are off (Low/Medium).
	if quality < 2 and shadows.size() > 0:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = DecorMeshes.get_mesh("blob_shadow")
		mm.instance_count = shadows.size()
		for i in shadows.size():
			mm.set_instance_transform(i, shadows[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.name = "Decor_blob_shadows"
		decor.add_child(mmi)
