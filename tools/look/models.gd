extends Node3D
## Shows look-kit models: --only=a,b --dist= --yaw= --pitch= --gap=
func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="): return a.substr(k.length() + 3)
	return d
func _ready() -> void:
	WorldLook.apply(self, 2)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(200, 200); g.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#6d7a3c"); g.material_override = gm; add_child(g)
	var names := _arg("only", "settlement_cap").split(","); var gap := float(_arg("gap", "9")); var cols := int(_arg("cols", "6"))
	for i in names.size():
		var m := MultiMesh.new(); m.transform_format = MultiMesh.TRANSFORM_3D; m.use_custom_data = true; m.mesh = LookKit.model(names[i]); m.instance_count = 1
		var c := i % cols; var r := i / cols; var n: int = mini(cols, names.size())
		m.set_instance_transform(0, Transform3D(Basis(), Vector3((c - (n - 1) * 0.5) * gap, 0, -r * gap))); m.set_instance_custom_data(0, Color(1, 1, 1, 0))
		var mi := MultiMeshInstance3D.new(); mi.multimesh = m; add_child(mi); mi.set_instance_shader_parameter("team_color", [Color("#2F6FDE"), Color("#D23B32")][int(_arg("team", "0"))])
	var cam := Camera3D.new(); cam.fov = 34; var d := float(_arg("dist", "26")); var yaw := deg_to_rad(float(_arg("yaw", "25"))); var p := deg_to_rad(float(_arg("pitch", "38")))
	cam.position = Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p)) * d + Vector3(0, 2, 0); add_child(cam); cam.look_at(Vector3(0, 2.0, 0)); cam.current = true
