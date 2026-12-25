class_name UnitModels
## Loads the baked unit models (tools/units/bake_units.gd) and works out animation
## frames for the instanced unit shader. Purely visual.

const DIR := "res://assets/models/units/"
const SHADER := preload("res://assets/shaders/unit_vat.gdshader")
## Which baked character draws each unit type; cavalry also gets a horse.
const BODY := {
	"worker": "monk", "scholar": "monk", "trade_cart": "monk",
	"spear": "rogue", "line_infantry": "warrior", "ranged": "ranger",
	"light_cavalry": "rogue", "heavy_cavalry": "warrior", "general": "cleric",
}
const MOUNTED := ["light_cavalry", "heavy_cavalry", "general"]
const MODELS := ["monk", "warrior", "rogue", "ranger", "cleric", "horse"]

static var _meta: Dictionary = {}
static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}


static func meta(key: String) -> Dictionary:
	if _meta.is_empty():
		var f := FileAccess.open(DIR + "units_meta.json", FileAccess.READ)
		if f != null:
			_meta = JSON.parse_string(f.get_as_text())
	return _meta.get(key, {})


static func material(key: String) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var img: Image = load(DIR + key + "_anim.res")
	m.set_shader_parameter("anim_tex", ImageTexture.create_from_image(img))
	if ResourceLoader.exists(DIR + key + "_tex.png"):
		m.set_shader_parameter("albedo_tex", load(DIR + key + "_tex.png"))
	m.set_shader_parameter("roughness", 0.7 if key == "horse" else 0.85)
	_mats[key] = m
	return m


static func mesh(key: String, lod := false) -> Mesh:
	var id := key + ("_lod" if lod else "")
	if not _meshes.has(id):
		var m: ArrayMesh = load(DIR + id + ".res")
		m.surface_set_material(0, material(key))
		_meshes[id] = m
	return _meshes[id]


static func set_team_colors(colors: Array) -> void:
	var arr := PackedVector3Array()
	for i in 8:
		var c: Color = colors[i] if i < colors.size() else Color.GRAY
		arr.append(Vector3(c.r, c.g, c.b))
	for k in MODELS:
		material(k).set_shader_parameter("team_colors", arr)


static func has_clip(key: String, clip: String) -> bool:
	return meta(key).get("clips", {}).has(clip)


static func clip_length(key: String, clip: String) -> float:
	var c: Dictionary = meta(key).get("clips", {}).get(clip, {})
	if c.is_empty():
		return 1.0
	return float(c.frames) / float(c.fps) if c.loop else float(c.frames - 1) / float(c.fps)


## Custom data for one instance: frames A and B, blend, team + sink.
static func custom(key: String, clip: String, t: float, team: int, sink := 0.0) -> Color:
	var c: Dictionary = meta(key).get("clips", {}).get(clip, {})
	if c.is_empty():
		c = meta(key).get("clips", {}).get("idle", {"start": 0, "frames": 1, "fps": 1.0, "loop": true})
	var n := int(c.frames)
	var x := t * float(c.fps)
	var a := 0
	var b := 0
	var bl := 0.0
	if c.loop:
		x = fposmod(x, float(n))
		a = int(x)
		b = (a + 1) % n
		bl = x - float(a)
	else:
		x = clampf(x, 0.0, float(n - 1))
		a = int(x)
		b = mini(a + 1, n - 1)
		bl = x - float(a)
	var s := int(c.start)
	return Color(float(s + a), float(s + b), bl, float(team) + clampf(sink, 0.0, 0.95))


static func anchor(key: String, name: String) -> Vector3:
	var a: Array = meta(key).get("anchors", {}).get(name, [0, 0, 0])
	return Vector3(a[0], a[1], a[2])
