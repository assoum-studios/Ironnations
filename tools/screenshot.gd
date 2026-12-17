extends Node
## Captures screenshots of a scene for comparison with the reference images
## (brief 21.1). Run with a real renderer (e.g. under xvfb + lavapipe):
##   godot --path . --fixed-fps 30 tools/screenshot.tscn -- \
##     --scene=res://scenes/world/world.tscn --times=2.0 --out=/tmp/shot
## Writes <out>_<time>.png for each time (seconds of game time).
## Optional: --quality=0|1|2  --zoom=<metres>  --reset-settings

var _scene := "res://scenes/world/world.tscn"
var _times: Array[float] = [2.0]
var _out := "user://shot"
var _elapsed := 0.0
var _idx := 0


func _ready() -> void:
	var zoom := -1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			_scene = a.substr(8)
		elif a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--times="):
			_times.clear()
			for t in a.substr(8).split(","):
				_times.append(float(t))
		elif a.begins_with("--quality="):
			Settings.values.graphics_quality = int(a.substr(10))
		elif a.begins_with("--zoom="):
			zoom = float(a.substr(7))
		elif a == "--reset-settings":
			Settings.values.first_launch_done = false
	var inst: Node = (load(_scene) as PackedScene).instantiate()
	add_child(inst)
	if zoom > 0.0:
		await get_tree().process_frame
		var cam := inst.find_child("RTSCamera", true, false) as RTSCamera
		if cam != null:
			cam.set_distance(zoom)


func _process(delta: float) -> void:
	_elapsed += delta
	if _idx < _times.size() and _elapsed >= _times[_idx]:
		var img := get_viewport().get_texture().get_image()
		var path := "%s_%.1f.png" % [_out, _times[_idx]]
		img.save_png(path)
		print("Saved ", path, " ", img.get_size())
		_idx += 1
		if _idx >= _times.size():
			get_tree().quit()
