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
	mat.shader = load("res://assets/look/shaders/terrain.gdshader")
	mat.set_shader_parameter("albedo_arr", LookKit.albedo_array())
	mat.set_shader_parameter("normal_arr", LookKit.normal_array())
	mat.set_shader_parameter("noise_tex", noise_texture())
	LookKit.ground_material = mat
	LookKit.set_wear(null, m.half())
	var weights := _weights(m)
	var cells := m.res - 1
	var cz := 0
	while cz < cells:
		var cx := 0
		while cx < cells:
			var mi := MeshInstance3D.new()
			mi.mesh = _chunk_mesh(m, weights, cx, cz, mini(cx + CHUNK_CELLS, cells), mini(cz + CHUNK_CELLS, cells))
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


static func _chunk_mesh(m: MapData, weights: PackedColorArray, x0: int, z0: int, x1: int, z1: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv2 := PackedVector2Array()
	var indices := PackedInt32Array()
	var w := x1 - x0 + 1
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var i := m.index(ix, iz)
			var p := m.vertex_pos(ix, iz)
			verts.append(Vector3(p.x, m.heights[i], p.y))
			normals.append(_normal_at(m, ix, iz))
			colors.append(weights[i])
			uv2.append(Vector2(m.tint[i], 0))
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
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Ground type per vertex as soft blend weights: r dirt, g rock, b river bed or sand, a forest floor.
static func _weights(m: MapData) -> PackedColorArray:
	var hard := PackedColorArray()
	hard.resize(m.ground.size())
	for i in m.ground.size():
		match int(m.ground[i]):
			MapData.Ground.DIRT: hard[i] = Color(0.75, 0, 0, 0)
			MapData.Ground.SAND: hard[i] = Color(0.9, 0, 0.3, 0)
			MapData.Ground.ROCK: hard[i] = Color(0.45, 0.8, 0, 0)
			MapData.Ground.RIVERBED: hard[i] = Color(0.6, 0, 1, 0)
			MapData.Ground.FOREST_FLOOR: hard[i] = Color(0.15, 0, 0, 1)
			_: hard[i] = Color(0, 0, 0, 0)
	var out := PackedColorArray()
	out.resize(hard.size())
	for z in m.res:
		for x in m.res:
			var c := Color(0, 0, 0, 0)
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					c += hard[m.index(clampi(x + dx, 0, m.res - 1), clampi(z + dz, 0, m.res - 1))]
			out[m.index(x, z)] = c / 9.0
	return out


static func _water_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/look/shaders/water.gdshader")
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


## Map decorations drawn with the look kit, in 64 m chunks so off-screen ones cost nothing.
static func _build_decorations(m: MapData, parent: Node3D, quality: int) -> void:
	var decor := Node3D.new()
	decor.name = "Decorations"
	parent.add_child(decor)
	var groups := {}
	var k := 0
	for d in m.decorations:
		k += 1
		var kind: String = d.kind
		var s: float = d.scale
		var name := ""
		var tint := Color(1, 1, 1, 1)
		var r := fposmod(float(d.rot) * 7.31 + float(k) * 0.618, 1.0)
		match kind:
			"pine":
				name = "pine_%d" % (k % 2)
				tint = Color(0.78 + 0.25 * r, 0.88 + 0.12 * r, 0.80)
				s *= 1.05
			"broadleaf", "palm":
				name = "tree_%d" % (k % 3)
				tint = Color(0.70, 0.86, 0.62).lerp(Color(1.12, 0.92, 0.55), r * r)
				s *= 1.02
			"bush":
				name = "bush_%d" % (k % 2)
				tint = Color(0.72, 0.86, 0.60).lerp(Color(1.1, 0.95, 0.6), r)
			"rock":
				name = "pile_%d" % (k % 3) if r > 0.45 else "rock_%d" % (k % 3)
				s *= 0.85
			"ore_rock":
				name = "pile_%d" % (k % 3) if r > 0.6 else "rock_%d" % (k % 3)
				s *= 0.95
			"flowers":
				name = "flowers"
				tint = Color(0.92, 0.96, 0.88).lerp(Color(1.06, 1.0, 0.86), r)
			"reeds":
				name = "reeds"
			_:
				name = "tuft_tall"
		_put(groups, m, name, d.pos, d.rot, s, tint)
	# Boulders and pebbles along the river banks (looks only).
	var rng := RandomNumberGenerator.new()
	rng.seed = m.seed_value + 5
	for line in m.rivers:
		for i in line.size() - 1:
			var dirv := (line[i + 1] - line[i]).normalized()
			var nrm := Vector2(-dirv.y, dirv.x)
			for side: float in [-1.0, 1.0]:
				for q in 3:
					if rng.randf() < 0.45:
						continue
					var p := line[i].lerp(line[i + 1], rng.randf()) + nrm * side * (m.river_width_m * 0.5 + rng.randf_range(-0.4, 1.3))
					if m.in_bounds(p, 2.0):
						_put(groups, m, "rock_%d" % rng.randi_range(0, 2), p, rng.randf() * TAU, rng.randf_range(0.28, 0.85), Color.WHITE)
	# Grass and flowers over the whole map; the shader hides them on paths and far away.
	if quality >= 1:
		var step := 1.25 if quality >= 2 else 1.9
		var patch := FastNoiseLite.new()          # flowers grow in patches, not one by one
		patch.seed = m.seed_value + 9
		patch.frequency = 0.055
		var z := -m.half() + 1.0
		while z < m.half() - 1.0:
			var x := -m.half() + 1.0
			while x < m.half() - 1.0:
				var p := Vector2(x, z) + Vector2(rng.randf(), rng.randf()) * step
				var idx := m.index(clampi(int((p.x + m.half()) / m.cell_m), 0, m.res - 1), clampi(int((p.y + m.half()) / m.cell_m), 0, m.res - 1))
				var g := int(m.ground[idx])
				if g in [MapData.Ground.GRASS, MapData.Ground.FIELD_GRASS, MapData.Ground.FOREST_FLOOR] and m.water[idx] < 0.02:
					var t := Color(0.72, 0.86, 0.62).lerp(Color(1.12, 0.98, 0.62), rng.randf() * 0.6 + m.tint[idx] * 0.4)
					var roll := rng.randf()
					var bloom := 0.42 if patch.get_noise_2d(p.x, p.y) > 0.34 else 0.012
					if roll < bloom:
						_put(groups, m, "flowers", p, rng.randf() * TAU, rng.randf_range(0.7, 1.0), Color(0.92, 0.96, 0.88).lerp(Color(1.06, 1.0, 0.86), rng.randf()))
					elif roll < bloom + 0.07:
						_put(groups, m, "tuft_tall", p, rng.randf() * TAU, rng.randf_range(0.6, 0.95), t)
					elif roll < 0.75:
						_put(groups, m, "tuft", p, rng.randf() * TAU, rng.randf_range(0.65, 1.15), t)
				x += step
			z += step
	for key: String in groups:
		var name := key.get_slice("|", 0)
		var list: Array = groups[key]
		var tree := name.begins_with("tree") or name.begins_with("pine")
		_chunk(decor, name, list, quality, 0.0, 95.0 if tree else 0.0)
		if tree:
			_chunk(decor, name + "_far", list, quality, 95.0, 0.0)


static func _put(groups: Dictionary, m: MapData, name: String, p: Vector2, rot: float, s: float, tint: Color) -> void:
	var key := "%s|%d|%d" % [name, int(floor(p.x / 96.0)), int(floor(p.y / 96.0))]   # big chunks: fewer draw calls on phones
	if not groups.has(key):
		groups[key] = []
	(groups[key] as Array).append([Transform3D(Basis(Vector3.UP, rot).scaled(Vector3(s, s, s)), Vector3(p.x, m.height_at(p) - 0.04, p.y)), tint])


static func _chunk(decor: Node3D, name: String, list: Array, quality: int, from: float, to: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = LookKit.model(name)
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i][0])
		mm.set_instance_custom_data(i, list[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.name = "D_" + name
	mmi.visibility_range_begin = from
	mmi.visibility_range_end = to
	# Only near trees cast shadows; rocks, bushes, piles and far trees would double their draw calls.
	var shadow := quality >= 1 and (name.begins_with("tree_") or name.begins_with("pine_")) and not name.ends_with("_far")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decor.add_child(mmi)
