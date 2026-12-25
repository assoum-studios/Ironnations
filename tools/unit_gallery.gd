extends Node3D
## Preview of the baked unit models and their clips (tools/shoot.sh tools/unit_gallery.tscn ...).

const CLIPS := ["idle", "walk", "run", "attack", "work", "build", "shoot", "ride", "ride_attack", "death"]
const TEAMS := [Color("#2f6fd6"), Color("#d23a2a"), Color("#3aa845"), Color("#e0b020")]

var _mms: Array = []   # [mmi, key, [ [clip, team, pos] ]]
var _t := 0.0


func _ready() -> void:
	WorldLook.apply(self, 2)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	ground.material_override = BuildingModels.color_material(Color("#6f8f45"))
	add_child(ground)
	UnitModels.set_team_colors(TEAMS)
	var row := 0
	for key in UnitModels.MODELS:
		var items := []
		var col := 0
		for clip in CLIPS:
			if UnitModels.has_clip(key, clip):
				items.append([clip, col % TEAMS.size(), Vector3((col - 4) * 2.6, 0, (row - 2.5) * 3.2)])
				col += 1
		_add(key, items, false)
		row += 1
	# Mounted: horse + riders.
	var riders := [["rogue", 0], ["warrior", 1], ["cleric", 2]]
	var horses := []
	for i in riders.size():
		var p := Vector3(14 + i * 3.2, 0, -6)
		horses.append(["run" if i == 0 else "idle", riders[i][1], p])
		_add(riders[i][0], [["ride_attack" if i == 1 else "ride", riders[i][1], p + Vector3(0, UnitModels.anchor("horse", "saddle").y - UnitModels.anchor(riders[i][0], "seat").y, 0)]], false)
	_add("horse", horses, false)
	var cam := Camera3D.new()
	cam.fov = 40
	cam.position = Vector3(3, 14, 22)
	cam.rotation_degrees = Vector3(-30, 0, 0)
	add_child(cam)
	cam.current = true


func _add(key: String, items: Array, lod: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = UnitModels.mesh(key, lod)
	mm.instance_count = items.size()
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	_mms.append([mmi, key, items])


func _process(dt: float) -> void:
	_t += dt
	for e in _mms:
		var mm: MultiMesh = (e[0] as MultiMeshInstance3D).multimesh
		var key: String = e[1]
		for i in e[2].size():
			var it: Array = e[2][i]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 0.5), it[2]))
			var t := _t if it[0] != "death" else fmod(_t, 3.0)
			mm.set_instance_custom_data(i, UnitModels.custom(key, it[0], t, it[1]))
