extends Node3D
## Close look at the look kit's units: tools/shoot.sh res://tools/look/gallery.tscn <out> 0.5 [--clip=run] [--only=a,b] [--yaw=30] [--dist=9]
var _items := []
var _t := 0.0

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.substr(k.length() + 3)
	return d

func _ready() -> void:
	WorldLook.apply(self, 2)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#7d8a48")
	g.material_override = gm
	add_child(g)
	UnitModels.set_team_colors([Color("#2F6FDE"), Color("#D23B32"), Color("#3BA552"), Color("#E8C02F")])
	var keys: Array = UnitModels.MODELS if _arg("only", "") == "" else Array(_arg("only", "").split(","))
	var clips := _arg("clip", "idle").split(",")
	var row := 0
	for c in clips:
		var x := 0.0
		for i in keys.size():
			var w := 2.6 if String(keys[i]).begins_with("cav") or keys[i] in ["general", "catapult"] else 1.5
			x += w * 0.5
			var clip := c
			if clip == "attack" and not UnitModels.has_clip(keys[i], "attack"): clip = "shoot"
			_items.append([keys[i], clip, Vector3(x, 0, row * -3.4), row % 2])
			x += w * 0.5
		for it in _items:
			if (it[2] as Vector3).z == row * -3.4: it[2].x -= x * 0.5
		row += 1
	for it in _items:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = UnitModels.mesh(it[0], _arg("far", "0") == "1")
		mm.instance_count = 1
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		add_child(mi)
		it.append(mm)
	var cam := Camera3D.new()
	cam.fov = 34
	var d := float(_arg("dist", "14"))
	var yaw := deg_to_rad(float(_arg("yaw", "20")))
	var p := deg_to_rad(float(_arg("pitch", "28")))
	cam.position = Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p)) * d + Vector3(0, 1.1, 0)
	add_child(cam)
	cam.look_at(Vector3(0, 1.0, 0))
	cam.current = true
	_process(0.0)

func _process(dt: float) -> void:
	_t += dt
	for it in _items:
		var t := _t + float(_arg("t", "0"))
		(it[4] as MultiMesh).set_instance_transform(0, Transform3D(Basis(), it[2]))
		(it[4] as MultiMesh).set_instance_custom_data(0, UnitModels.custom(it[0], it[1], t, it[3]))
