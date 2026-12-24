class_name BuildingModels
extends RefCounted
## Builds one merged mesh per building type, age and owner colour from the
## Quaternius Medieval Village kit (assets/models/kit, CC0) plus a few simple
## shapes (logs, crops, awnings, banners). Every building is a single
## MeshInstance3D with a handful of surfaces, so a full city stays cheap on
## phones. Dawn = timber huts with straw roofs, Bronze = plaster and red tiles,
## Crowns = stone and brick with slate roofs and chimneys.

const KIT := "res://assets/models/kit/"
const STRAW := Color("#d9b56a")   # tint keys: swap the roof texture
const SLATE := Color("#7d8ea3")

static var _pieces: Dictionary = {}
static var _models: Dictionary = {}
static var _mats: Dictionary = {}


## Returns {"mesh": ArrayMesh, "height": float, "extras": Array[Dictionary]}.
## extras: animated parts the view adds itself ({"kind": "sails"|"smoke"|"glow", "pos": Vector3}).
static func model(type: String, age: int, color: Color, capital: bool = false) -> Dictionary:
	var key := "%s|%d|%s|%s" % [type, age, color.to_html(false), capital]
	if _models.has(key):
		return _models[key]
	var b := _Builder.new(age, color)
	match type:
		"settlement": _settlement(b, age, capital)
		"archive": _archive(b, age)
		"field": _field(b)
		"sawpit": _sawpit(b, age)
		"mineshaft": _mineshaft(b)
		"mill": _mill(b, age)
		"timber_yard": _timber_yard(b, age)
		"forge": _forge(b, age)
		"bazaar": _bazaar(b, age)
		"scholar_hall": _scholar_hall(b, age)
		_: _house(b, Vector3.ZERO, 4, 4, 1, age, true)
	# keep roofs inside the footprint so neighbours do not overlap
	var fit := {"settlement": 0.86, "sawpit": 0.88, "mill": 0.88, "timber_yard": 0.85, "forge": 0.85, "scholar_hall": 0.78, "archive": 0.95}
	if fit.has(type):
		b.scale_all(float(fit[type]))
	var out := {"mesh": b.commit(), "height": b.height, "extras": b.extras}
	_models[key] = out
	return out


# --- Building recipes ----------------------------------------------------------

static func _settlement(b: _Builder, age: int, capital: bool) -> void:
	var floors := 2 if age >= 2 else 1
	_house(b, Vector3(0, 0, 0.6), 6, 6 if age == 0 else 8, floors, age, true)
	b.piece("Prop_Chimney", Transform3D(Basis(), Vector3(-1.8, 3.0 * floors - 0.4, -1.0)))
	if capital:
		_house(b, Vector3(2.9, 0, -2.4), 4, 4, floors + 1, age, false, "Roof_Tower_RoundTiles")
	_banner(b, Vector3(-3.6, 0, 4.0), 5.5 + floors)
	b.piece("Prop_Crate", Transform3D(Basis(), Vector3(3.6, 0, 4.0)))


static func _archive(b: _Builder, age: int) -> void:
	_house(b, Vector3(0, 0, 0.3), 4, 4, 2, age, true, "Roof_Tower_RoundTiles")
	b.box(Vector3(-2.6, 0, 2.6), Vector3(0.9, 1.0, 0.9), Color("#8b6a45"))   # scroll chests
	b.box(Vector3(-2.6, 1.0, 2.6), Vector3(0.7, 0.25, 0.7), Color("#c9a24a"))


static func _scholar_hall(b: _Builder, age: int) -> void:
	_house(b, Vector3.ZERO, 6, 6, 2 if age >= 2 else 1, age, true)
	b.piece("Prop_Chimney", Transform3D(Basis(), Vector3(1.8, 5.6, -1.6)))
	_banner(b, Vector3(-3.4, 0, 3.4), 6.5)


static func _mill(b: _Builder, age: int) -> void:
	_house(b, Vector3(0, 0, 0), 4, 4, 2, age, true, "Roof_Tower_RoundTiles")
	b.extras.append({"kind": "sails", "pos": Vector3(0, 6.2, 2.3)})
	b.sack_pile(Vector3(2.4, 0, 2.2))


static func _timber_yard(b: _Builder, age: int) -> void:
	_house(b, Vector3(-0.6, 0, -0.6), 4, 4, 1, age, true)
	b.log_pile(Vector3(1.6, 0, 2.2), 2.6, 5)
	b.log_pile(Vector3(2.4, 0, -0.6), 2.2, 3, true)
	b.piece("Prop_Crate", Transform3D(Basis(), Vector3(-2.2, 0, 2.3)))


static func _forge(b: _Builder, age: int) -> void:
	_house(b, Vector3(-0.4, 0, -0.4), 4, 4, 1, maxi(age, 1), true)
	b.piece("Prop_Chimney", Transform3D(Basis(), Vector3(1.2, 2.6, -1.4)))
	b.extras.append({"kind": "smoke", "pos": Vector3(1.2, 6.0, -1.4)})
	b.extras.append({"kind": "glow", "pos": Vector3(-0.4, 1.1, 1.75)})
	# anvil on a stump
	b.cyl(Vector3(1.9, 0, 2.3), 0.35, 0.7, Color("#6b4a2f"))
	b.box(Vector3(1.9, 0.7, 2.3), Vector3(0.8, 0.3, 0.35), Color("#3a3d42"))
	b.ore_pile(Vector3(-2.2, 0, 2.3))


static func _sawpit(b: _Builder, age: int) -> void:
	# open shed: four posts carrying a kit roof
	var wood := Color("#6b4a2f")
	for x: float in [-1.8, 1.8]:
		for z: float in [-1.8, 1.8]:
			b.box(Vector3(x, 0, z), Vector3(0.28, 2.6, 0.28), wood)
	b.roof("Roof_RoundTiles_4x4", Vector3(0, 2.5, 0), STRAW if age == 0 else Color.WHITE)
	# saw trestle with a log
	b.box(Vector3(-0.8, 0, 0), Vector3(0.25, 0.9, 1.6), wood)
	b.box(Vector3(0.8, 0, 0), Vector3(0.25, 0.9, 1.6), wood)
	b.add_log(Vector3(0, 1.05, 0), 3.2, 0.32, false)
	b.log_pile(Vector3(0, 0, 2.6), 3.0, 4)


static func _mineshaft(b: _Builder) -> void:
	b.decor("rock", Transform3D(Basis().scaled(Vector3(2.6, 3.4, 2.2)), Vector3(0, -0.4, -1.2)))
	b.piece("Wall_Arch", Transform3D(Basis(), Vector3(0, 0, 0.1)))
	var wood := Color("#5a3d26")
	b.box(Vector3(-1.05, 0, 0.3), Vector3(0.3, 3.0, 0.3), wood)
	b.box(Vector3(1.05, 0, 0.3), Vector3(0.3, 3.0, 0.3), wood)
	b.box(Vector3(0, 3.0, 0.3), Vector3(2.6, 0.32, 0.4), wood)
	b.box(Vector3(0, 0.02, 1.6), Vector3(1.2, 0.08, 3.0), Color("#4b4038"))   # rail bed
	b.piece("Prop_Wagon", Transform3D(Basis().scaled(Vector3(0.6, 0.6, 0.6)).rotated(Vector3.UP, 0.25), Vector3(1.9, 0, 2.6)))
	b.ore_pile(Vector3(-1.9, 0, 2.2))


static func _field(b: _Builder) -> void:
	b.box(Vector3(0, -0.15, 0), Vector3(5.8, 0.25, 5.8), Color("#6e4f33"))
	var wheat := Color("#d8b04c")
	var stalk := Color("#9aa548")
	for i in 6:
		var z := -2.3 + i * 0.92
		b.box(Vector3(0, 0.1, z), Vector3(5.2, 0.12, 0.45), Color("#5b3f28"))
		for j in 7:
			var x := -2.3 + j * 0.77 + (0.18 if i % 2 == 1 else 0.0)
			b.box(Vector3(x, 0.15, z), Vector3(0.34, 0.55, 0.34), stalk)
			b.box(Vector3(x, 0.7, z), Vector3(0.4, 0.28, 0.4), wheat)
	for x: float in [-2.9, 2.9]:
		for z: float in [-2.9, 2.9]:
			b.box(Vector3(x, 0, z), Vector3(0.16, 0.9, 0.16), Color("#6b4a2f"))
	b.height = 1.2


static func _bazaar(b: _Builder, age: int) -> void:
	b.box(Vector3(0, -0.15, 0), Vector3(6.0, 0.22, 6.0), Color("#b59a74") if age == 0 else Color("#9c958a"))
	var stalls := [[Vector3(-1.6, 0, -1.4), b.color], [Vector3(1.7, 0, -1.2), Color("#e8dcc0")], [Vector3(0.0, 0, 1.8), Color("#c0392b")]]
	for s: Array in stalls:
		_stall(b, s[0], s[1])
	b.piece("Prop_Crate", Transform3D(Basis(), Vector3(2.4, 0, 2.2)))
	b.piece("Prop_Crate", Transform3D(Basis().scaled(Vector3(0.7, 0.7, 0.7)), Vector3(2.4, 1.05, 2.2)))
	b.sack_pile(Vector3(-2.5, 0, 2.3))
	b.height = 3.6


static func _stall(b: _Builder, p: Vector3, awning: Color) -> void:
	var wood := Color("#6b4a2f")
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.7, 0.7]:
			b.box(p + Vector3(x, 0, z), Vector3(0.16, 2.3, 0.16), wood)
	b.box(p + Vector3(0, 0.8, 0.2), Vector3(2.0, 0.18, 1.1), Color("#8b6a45"))
	var goods := [Color("#d8b04c"), Color("#7aa04a"), Color("#c0612b")]
	for k in 3:
		b.box(p + Vector3(-0.6 + k * 0.6, 0.98, 0.25), Vector3(0.42, 0.28, 0.5), goods[k])
	b.prism(p + Vector3(0, 2.3, 0), Vector3(2.4, 0.7, 1.8), awning)


## Rectangular house of kit walls: w and d in metres (multiples of 2).
static func _house(b: _Builder, at: Vector3, w: int, d: int, floors: int, age: int, door: bool, roof_override: String = "") -> void:
	var walls := _wall_set(age)
	for f in floors:
		var y := 3.0 * f
		var sides := [[Vector3(0, 0, 1), w], [Vector3(0, 0, -1), w], [Vector3(1, 0, 0), d], [Vector3(-1, 0, 0), d]]
		for si in sides.size():
			var n: Vector3 = sides[si][0]
			var len_m: int = sides[si][1]
			var segs := len_m >> 1
			var half_other := (d if n.x == 0.0 else w) * 0.5
			var basis := Basis(Vector3.UP, atan2(n.x, n.z))
			for k in segs:
				var along := -len_m * 0.5 + 1.0 + 2.0 * k
				var piece: String = walls.plain
				if f == 0 and walls.has("base"):
					piece = walls.base
				if si == 0 and f == 0 and door and k == (segs >> 1):
					piece = walls.door
				elif (k + f + si) % 2 == 1 and walls.window != "":
					piece = walls.window
				var off := basis * Vector3(along, 0, 0) + n * half_other
				b.piece(piece, Transform3D(basis, at + off + Vector3(0, y, 0)))
		for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var cb := Basis(Vector3.UP, atan2(c.x, c.y) - PI * 0.25)
			b.piece(walls.corner, Transform3D(cb, at + Vector3(c.x * w * 0.5, y, c.y * d * 0.5)))
	var roof := roof_override
	if roof == "":
		roof = "Roof_RoundTiles_%dx%d" % [mini(w, d), maxi(w, d)]
		if not ResourceLoader.exists(KIT + roof + ".gltf"):
			roof = "Roof_RoundTiles_4x4"
	var rb := Basis() if d >= w else Basis(Vector3.UP, PI * 0.5)
	var tint := STRAW if age == 0 else (SLATE if age >= 2 else Color.WHITE)
	b.roof(roof, at + Vector3(0, 3.0 * floors, 0), tint, rb)
	b.height = maxf(b.height, 3.0 * floors + 3.5)


static func _wall_set(age: int) -> Dictionary:
	match age:
		0:
			return {"plain": "Wall_Plaster_WoodGrid", "door": "Wall_Plaster_Door_Round", "window": "", "corner": "Corner_Exterior_Wood"}
		1:
			return {"plain": "Wall_Plaster_Straight", "door": "Wall_Plaster_Door_Round", "window": "Wall_Plaster_Window_Wide_Round", "corner": "Corner_Exterior_Wood", "base": "Wall_Plaster_Straight_Base"}
		_:
			return {"plain": "Wall_UnevenBrick_Straight", "door": "Wall_UnevenBrick_Door_Round", "window": "Wall_UnevenBrick_Window_Wide_Round", "corner": "Corner_Exterior_Brick"}


static func _banner(b: _Builder, p: Vector3, h: float) -> void:
	b.cyl(p, 0.09, h, Color("#5a3d26"))
	b.box(p + Vector3(0.62, h - 1.6, 0), Vector3(1.1, 1.4, 0.06), b.color)
	b.box(p + Vector3(0.62, h - 0.2, 0), Vector3(1.2, 0.1, 0.1), Color("#c9a24a"))


# --- Kit loading ---------------------------------------------------------------

## Meshes and their transforms inside one kit piece.
static func piece_meshes(piece_name: String) -> Array:
	if _pieces.has(piece_name):
		return _pieces[piece_name]
	var out: Array = []
	var scene: PackedScene = load(KIT + piece_name + ".gltf")
	if scene != null:
		var root := scene.instantiate()
		_collect(root, Transform3D(), out)
		root.free()
	_pieces[piece_name] = out
	return out


static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append([(n as MeshInstance3D).mesh, t])
	for c in n.get_children():
		_collect(c, t, out)


static func color_material(c: Color) -> StandardMaterial3D:
	var key := "c" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		_mats[key] = m
	return _mats[key]


## Kit pieces each carry their own copy of a material: share one per name.
static func canonical(mat: Material) -> Material:
	if mat.resource_name == "":
		return mat
	var key := "k" + mat.resource_name
	if not _mats.has(key):
		_mats[key] = mat
	return _mats[key]


static func tinted(mat: Material, tint: Color) -> Material:
	if tint == Color.WHITE or not (mat is BaseMaterial3D):
		return mat
	var key := "t%d_%s" % [mat.get_instance_id(), tint.to_html()]
	if not _mats.has(key):
		var m: BaseMaterial3D = mat.duplicate()
		if tint == STRAW or tint == SLATE:
			m.albedo_texture = load(KIT + ("T_RoundTiles_Straw.png" if tint == STRAW else "T_RoundTiles_Slate.png"))
		else:
			m.albedo_color = m.albedo_color * tint
		_mats[key] = m
	return _mats[key]


## Collects geometry grouped by material, then commits one ArrayMesh.
class _Builder:
	var age: int
	var color: Color
	var height := 4.0
	var extras: Array[Dictionary] = []
	var _groups: Dictionary = {}   # Material -> SurfaceTool

	func _init(a: int, c: Color) -> void:
		age = a
		color = c

	func _tool(mat: Material) -> SurfaceTool:
		if not _groups.has(mat):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_groups[mat] = st
		return _groups[mat]

	func piece(piece_name: String, xf: Transform3D, tint_tiles: Color = Color.WHITE) -> void:
		for entry: Array in BuildingModels.piece_meshes(piece_name):
			var mesh: Mesh = entry[0]
			var t: Transform3D = xf * (entry[1] as Transform3D)
			for s in mesh.get_surface_count():
				var mat := mesh.surface_get_material(s)
				if mat == null:
					mat = BuildingModels.color_material(Color("#9a8a74"))
				else:
					mat = BuildingModels.canonical(mat)
				if tint_tiles != Color.WHITE and mat.resource_name.contains("RoundTiles"):
					mat = BuildingModels.tinted(mat, tint_tiles)
				_tool(mat).append_from(mesh, s, t)

	func roof(piece_name: String, at: Vector3, tint: Color, basis: Basis = Basis()) -> void:
		piece(piece_name, Transform3D(basis, at), tint)

	func _prim(mesh: PrimitiveMesh, xf: Transform3D, c: Color) -> void:
		_tool(BuildingModels.color_material(c)).append_from(mesh, 0, xf)

	## Box resting on p (p is the bottom centre).
	func box(p: Vector3, size: Vector3, c: Color) -> void:
		var m := BoxMesh.new()
		m.size = size
		_prim(m, Transform3D(Basis(), p + Vector3(0, size.y * 0.5, 0)), c)

	func cyl(p: Vector3, r: float, h: float, c: Color) -> void:
		var m := CylinderMesh.new()
		m.top_radius = r
		m.bottom_radius = r
		m.height = h
		m.radial_segments = 8
		m.rings = 1
		_prim(m, Transform3D(Basis(), p + Vector3(0, h * 0.5, 0)), c)

	func prism(p: Vector3, size: Vector3, c: Color) -> void:
		var m := PrismMesh.new()
		m.size = size
		_prim(m, Transform3D(Basis(), p + Vector3(0, size.y * 0.5, 0)), c)

	func add_log(p: Vector3, length: float, r: float, along_z: bool) -> void:
		var m := CylinderMesh.new()
		m.top_radius = r
		m.bottom_radius = r
		m.height = length
		m.radial_segments = 7
		m.rings = 1
		var basis := Basis(Vector3.RIGHT, PI * 0.5) if along_z else Basis(Vector3.BACK, PI * 0.5)
		_prim(m, Transform3D(basis, p), Color("#7a5232"))

	func log_pile(p: Vector3, length: float, n: int, along_z: bool = false) -> void:
		var r := 0.26
		var row := 0
		var left := n
		while left > 0:
			var count := mini(left, maxi(1, 3 - row))
			for k in count:
				var off := (k - (count - 1) * 0.5) * r * 2.05
				var lp := p + (Vector3(0, 0, off) if not along_z else Vector3(off, 0, 0)) + Vector3(0, r + row * r * 1.75, 0)
				add_log(lp, length, r, along_z)
			left -= count
			row += 1

	func sack_pile(p: Vector3) -> void:
		var sack := Color("#cdb88f")
		for k in 3:
			var m := SphereMesh.new()
			m.radius = 0.38
			m.height = 0.6
			m.radial_segments = 8
			m.rings = 4
			_prim(m, Transform3D(Basis(), p + Vector3((k - 1) * 0.55, 0.3, 0)), sack)
		var top := SphereMesh.new()
		top.radius = 0.36
		top.height = 0.55
		top.radial_segments = 8
		top.rings = 4
		_prim(top, Transform3D(Basis(), p + Vector3(0, 0.78, 0)), sack)

	func ore_pile(p: Vector3) -> void:
		decor("ore_rock", Transform3D(Basis().scaled(Vector3(0.7, 0.6, 0.7)), p))

	func decor(kind: String, xf: Transform3D) -> void:
		var mesh := DecorMeshes.get_mesh(kind)
		for s in mesh.get_surface_count():
			_tool(DecorMeshes.material()).append_from(mesh, s, xf)

	var _scale := 1.0

	func scale_all(f: float) -> void:
		_scale = f
		height *= f
		for e: Dictionary in extras:
			e.pos = (e.pos as Vector3) * f

	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		if _scale != 1.0:
			for mat: Material in _groups:
				var st: SurfaceTool = _groups[mat]
				var tmp := st.commit()
				var st2 := SurfaceTool.new()
				st2.begin(Mesh.PRIMITIVE_TRIANGLES)
				st2.append_from(tmp, 0, Transform3D(Basis().scaled(Vector3.ONE * _scale), Vector3.ZERO))
				_groups[mat] = st2
		for mat: Material in _groups:
			var st: SurfaceTool = _groups[mat]
			st.set_material(mat)
			mesh = st.commit(mesh)
		return mesh
