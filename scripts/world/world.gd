extends Node3D
## Milestone 1 world: generates the map from the match seed, builds terrain,
## golden-hour lighting and the fixed camera, and wires touch gestures.

signal world_ready(gen_ms: int, build_ms: int)

var map: MapData
var cam: RTSCamera
var gestures: GestureRecognizer
var _fps_label: Label
var _markers := Node3D.new()


func _ready() -> void:
	var cfg := MatchConfig.current if MatchConfig.current != null else MatchConfig.default_config()
	var quality := Settings.quality()
	var t0 := Time.get_ticks_msec()
	map = MapGenerator.generate(cfg.map_type, cfg.map_size, cfg.players, cfg.seed_value)
	var t1 := Time.get_ticks_msec()
	TerrainBuilder.build(map, self, quality)
	WorldLook.apply(self, quality)
	_place_start_markers()
	var t2 := Time.get_ticks_msec()
	GameLog.info("Map %s/%s seed %d: generated in %d ms, built in %d ms, %d decorations" % [cfg.map_type, cfg.map_size, cfg.seed_value, t1 - t0, t2 - t1, map.decorations.size()])

	cam = RTSCamera.new()
	cam.name = "RTSCamera"
	add_child(cam)
	var margin: float = float(DataDB.balance().camera.edge_margin_m)
	var h := map.half() - margin
	cam.set_bounds(Rect2(-h, -h, h * 2.0, h * 2.0))
	cam.set_height_source(func(p: Vector2) -> float: return maxf(map.height_at(p), 0.0))
	cam.focus_on(map.starts[0] + (-map.starts[0]).normalized() * 6.0)

	gestures = GestureRecognizer.new()
	gestures.name = "Gestures"
	add_child(gestures)
	gestures.dragged.connect(func(a: Vector2, b: Vector2) -> void: cam.pan_screen(a, b))
	gestures.pinched.connect(func(f: float, _c: Vector2) -> void: cam.zoom_by(f))
	gestures.tapped.connect(_on_tap)

	_make_overlay()
	world_ready.emit(t1 - t0, t2 - t1)


func _place_start_markers() -> void:
	# Temporary Capital-site flags (Settlements arrive in milestone 2).
	_markers.name = "StartMarkers"
	add_child(_markers)
	var colors: Array = DataDB.player_colors()
	for i in map.starts.size():
		var s := map.starts[i]
		var y := map.height_at(s)
		var pole := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.12
		cyl.bottom_radius = 0.15
		cyl.height = 6.0
		pole.mesh = cyl
		pole.position = Vector3(s.x, y + 3.0, s.y)
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color("#6b4a2f")
		pole.material_override = pm
		_markers.add_child(pole)
		var flag := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(2.2, 1.4, 0.06)
		flag.mesh = box
		flag.position = Vector3(s.x + 1.15, y + 5.2, s.y)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(colors[i % colors.size()].hex)
		flag.material_override = fm
		_markers.add_child(flag)


func _on_tap(screen_pos: Vector2) -> void:
	var p: Variant = cam.screen_to_ground(screen_pos)
	if p == null:
		return
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.2
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = DataDB.color("molten_orange")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = mat
	var g: Vector3 = p
	ring.position = Vector3(g.x, map.height_at(Vector2(g.x, g.z)) + 0.15, g.z)
	add_child(ring)
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.6)
	tw.tween_callback(ring.queue_free)


func _make_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Overlay"
	add_child(layer)
	_fps_label = Label.new()
	_fps_label.position = Vector2(24, 24)
	_fps_label.add_theme_font_size_override("font_size", 28)
	_fps_label.visible = bool(Settings.get_value("show_fps"))
	layer.add_child(_fps_label)


func _process(_delta: float) -> void:
	if _fps_label.visible:
		_fps_label.text = "FPS %d" % Engine.get_frames_per_second()


func _notification(what: int) -> void:
	# Android back: never exits by accident (brief 20.2). Until the pause
	# menu exists (milestone 6) it returns to the main menu.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
