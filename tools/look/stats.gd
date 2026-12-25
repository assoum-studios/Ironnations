extends Node
## Prints what one frame of a scene costs: draw calls, triangles, video memory.
## godot --path . tools/look/stats.tscn -- --sample --quality=1   (quality 0-2)
var _n := 0
var _w := Vector3.ZERO


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			Settings.values.graphics_quality = int(a.substr(10))
	add_child((load("res://scenes/world/world.tscn") as PackedScene).instantiate())


func _process(_dt: float) -> void:
	_n += 1
	if _n == 40:
		var i := func(k: int) -> int: return RenderingServer.get_rendering_info(k)
		print("STATS quality %d: %d draw calls, %d objects, %d triangles (all passes), %d MB textures, %d MB buffers" % [Settings.quality(),
			i.call(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), i.call(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME), i.call(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			i.call(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, i.call(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576])
		get_tree().quit()
