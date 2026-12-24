extends Node3D
## Preview of every building model for each age (tools/shoot.sh tools/building_gallery.tscn ...).

const TYPES := ["settlement", "archive", "field", "sawpit", "mineshaft", "mill", "timber_yard", "forge", "bazaar", "scholar_hall"]


func _ready() -> void:
	WorldLook.apply(self, 2)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	ground.material_override = BuildingModels.color_material(Color("#6f8f45"))
	add_child(ground)
	for age in 3:
		for i in TYPES.size():
			var m := BuildingModels.model(TYPES[i], age, Color("#2f6fd6"), TYPES[i] == "settlement" and age == 2)
			var mi := MeshInstance3D.new()
			mi.mesh = m.mesh
			mi.position = Vector3((i - 4.5) * 11.0, 0, (age - 1) * 14.0)
			add_child(mi)
	var cam := Camera3D.new()
	cam.fov = 38
	cam.position = Vector3(0, 70, 78)
	cam.rotation_degrees = Vector3(-42, 0, 0)
	add_child(cam)
	cam.current = true
