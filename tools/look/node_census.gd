extends Node
## Counts the geometry nodes of a match by name prefix (what draw calls are made of).
##   godot --headless --path . tools/look/node_census.tscn -- [--sample]
var _n := 0


func _ready() -> void:
	add_child((load("res://scenes/world/world.tscn") as PackedScene).instantiate())


func _process(_dt: float) -> void:
	_n += 1
	if _n < 5:
		return
	var tally := {}
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		if g is MultiMeshInstance3D and ((g as MultiMeshInstance3D).multimesh == null or (g as MultiMeshInstance3D).multimesh.visible_instance_count == 0 or (g as MultiMeshInstance3D).multimesh.instance_count == 0):
			continue
		var nm := String(g.name).get_slice("@", 0) if not String(g.name).begins_with("@") else "(%s)" % String(g.get_parent().name)
		var key := "%s %s%s" % [g.get_class(), nm.left(18), " +shadow" if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else ""]
		tally[key] = int(tally.get(key, 0)) + 1
	var keys := tally.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return tally[a] > tally[b])
	for k: String in keys.slice(0, 25):
		print("CENSUS %4d  %s" % [tally[k], k])
	get_tree().quit()
