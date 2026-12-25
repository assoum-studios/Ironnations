extends SceneTree
## Turns the look kit's output (tools/look/build/*.json, made by units.py and
## world_models.py) into Godot resources in assets/look/.
##   godot --headless --path . -s tools/look/import_look.gd

const BUILD := "res://tools/look/build/"
const OUT := "res://assets/look/"


func _init() -> void:
	var only := OS.get_cmdline_user_args()
	if only.is_empty() or only.has("units"):
		_units()
	if only.is_empty() or only.has("models"):
		_models()
	quit()


func _read(file: String) -> Dictionary:
	if not FileAccess.file_exists(BUILD + file):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(BUILD + file))


func _floats(s: String) -> PackedFloat32Array:
	return Marshalls.base64_to_raw(s).to_float32_array()


func _mesh(d: Dictionary, skinned: bool, box: AABB) -> ArrayMesh:
	var n := int(d.n)
	var p := _floats(d.P)
	var nn := _floats(d.N)
	var c := _floats(d.C)
	var u := _floats(d.U)
	var m := _floats(d.M)      # metal, rough, ao, layer, wind
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c0 := PackedByteArray()
	for i in n:
		verts.append(Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]))
		norms.append(Vector3(nn[i * 3], nn[i * 3 + 1], nn[i * 3 + 2]).normalized())
		cols.append(Color(c[i * 4], c[i * 4 + 1], c[i * 4 + 2], c[i * 4 + 3]))
		if skinned:
			uv.append(Vector2(m[i * 5], m[i * 5 + 1]))
			uv2.append(Vector2(m[i * 5 + 2], 0))
		else:
			uv.append(Vector2(u[i * 2], u[i * 2 + 1]))
			uv2.append(Vector2(m[i * 5 + 3], m[i * 5 + 2]))
			for v: float in [m[i * 5], m[i * 5 + 1], clampf(m[i * 5 + 4], 0, 1), 0.0]:
				c0.append(int(clampf(v, 0.0, 1.0) * 255.0))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = Marshalls.base64_to_raw(d.I).to_int32_array()
	var flags := 0
	if skinned:
		a[Mesh.ARRAY_CUSTOM0] = _floats(d.B)
		a[Mesh.ARRAY_CUSTOM1] = _floats(d.W)
		flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	else:
		a[Mesh.ARRAY_CUSTOM0] = c0
		flags = Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	if box.size != Vector3.ZERO:
		mesh.custom_aabb = box
	return mesh


func _units() -> void:
	var src := _read("units.json")
	if src.is_empty():
		return
	var meta := {}
	for key: String in src:
		var d: Dictionary = src[key]
		var b: Array = d.box
		var box := AABB(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))
		ResourceSaver.save(_mesh(d.hi, true, box), OUT + "units/%s.res" % key, ResourceSaver.FLAG_COMPRESS)
		ResourceSaver.save(_mesh(d.lo, true, box), OUT + "units/%s_lod.res" % key, ResourceSaver.FLAG_COMPRESS)
		var img := Image.create_from_data(int(d.w), int(d.h), false, Image.FORMAT_RGBAF, Marshalls.base64_to_raw(d.anim))
		ResourceSaver.save(img, OUT + "units/%s_anim.res" % key, ResourceSaver.FLAG_COMPRESS)
		meta[key] = {"clips": d.clips, "height": d.height, "ref": d.ref, "tris": int(Marshalls.base64_to_raw(d.hi.I).size() / 12.0), "tris_far": int(Marshalls.base64_to_raw(d.lo.I).size() / 12.0)}
	var f := FileAccess.open(OUT + "units/units_meta.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "\t", false))
	print("units: ", meta.keys())


func _models() -> void:
	for file: String in DirAccess.get_files_at(BUILD):
		if not file.begins_with("m_") or not file.ends_with(".json"):
			continue
		var src := _read(file)
		for key: String in src:
			ResourceSaver.save(_mesh(src[key], false, AABB()), OUT + "models/%s.res" % key, ResourceSaver.FLAG_COMPRESS)
		print(file, ": ", src.keys())
