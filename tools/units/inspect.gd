extends SceneTree
func _init() -> void:
	for f in ["res://assets/thirdparty/_src/rpg/Warrior.fbx", "res://assets/thirdparty/_src/rpg/Monk.fbx", "res://assets/thirdparty/_src/rpg/Ranger.fbx", "res://assets/thirdparty/_src/rpg/Cleric.fbx", "res://assets/thirdparty/_src/rpg/Rogue.fbx", "res://assets/thirdparty/_src/farm/Horse.fbx"]:
		var ps: PackedScene = load(f)
		if ps == null:
			print("LOAD FAIL ", f); continue
		var n := ps.instantiate()
		print("== ", f)
		_walk(n, 0)
	quit()

func _walk(n: Node, d: int) -> void:
	var s := "  ".repeat(d) + n.name + " (" + n.get_class() + ")"
	if n is MeshInstance3D and n.mesh:
		var m: Mesh = n.mesh
		s += " surf=%d verts=%d aabb=%s" % [m.get_surface_count(), m.surface_get_array_len(0) if m.get_surface_count() > 0 else 0, str(m.get_aabb())]
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i)
			if mat is StandardMaterial3D:
				s += " [%s %s tex=%s]" % [mat.resource_name, mat.albedo_color.to_html(false), mat.albedo_texture != null]
	if n is Skeleton3D:
		s += " bones=%d" % n.get_bone_count()
		var names := []
		for i in n.get_bone_count(): names.append(n.get_bone_name(i))
		s += " " + str(names)
	if n is AnimationPlayer:
		s += " anims=" + str(n.get_animation_list())
	if n is Node3D:
		s += " xf=" + str(n.transform.origin) + " sc=" + str(n.scale)
	print(s)
	for c in n.get_children():
		_walk(c, d + 1)
