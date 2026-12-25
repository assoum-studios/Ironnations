extends Node3D
## Match world (milestone 2): generates the map, builds terrain and lighting,
## starts the economy simulation (GameState) with rival economy bots, draws
## it (MatchView) and runs the HUD. Also the match controller: selection,
## orders, placement and camera, all driven by touch gestures.

signal world_ready(gen_ms: int, build_ms: int)

const SPEEDS := [1, 2, 3]

var map: MapData
var cam: RTSCamera
var gestures: GestureRecognizer
var state: GameState
var view: MatchView
var hud: MatchHUD
var bots: Array[EconomyBot] = []
var pid := 0
var speed := 1
var paused := false

var _fps_label: Label
var _sel_units: Array[int] = []
var _sel_building := -1
var _armed := ""                  # "", "move", "rally", "attack", "wall_a", "wall_b"
var _wall_start := Vector2.INF
var _placing := ""
var _place_variant := ""   # Monument id while placing a Monument
var _place_pos := Vector2.ZERO
var _drag_ghost := false
var _box: Panel
var _idle_cycle := 0
var select_mode := false          # the next one-finger drag draws a selection box
var _sel_drag := Vector2.INF
var _groups: Array = [[], [], []] # army groups 1-3 (unit ids)


func _ready() -> void:
	var cfg := MatchConfig.current if MatchConfig.current != null else MatchConfig.default_config()
	var sample := OS.get_cmdline_user_args().has("--sample")
	if sample:
		cfg = BattleSample.config()
	if OS.get_cmdline_user_args().has("--sandbox"):
		cfg.sandbox = true
	var quality := Settings.quality()
	var t0 := Time.get_ticks_msec()
	map = MapGenerator.generate(cfg.map_type, cfg.map_size, cfg.players, cfg.seed_value)
	var t1 := Time.get_ticks_msec()
	if sample:
		BattleSample.clear_ground(map, 0)
	TerrainBuilder.build(map, self, quality)
	WorldLook.apply(self, quality)
	state = GameState.create(map, cfg)
	for i in range(1, state.players.size()):
		if not sample:
			bots.append(ArmyBot.new(state, i))
	if sample:
		BattleSample.setup(state, pid)
	# Screenshot/demo runs only: the local player is played by a bot too.
	if OS.get_cmdline_user_args().has("--autoplay"):
		bots.append(ArmyBot.new(state, pid))
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--warp="):
				for k in int(float(a.substr(7)) / state.tick_dt):
					state.advance(state.tick_dt)
					for b in bots:
						b.update(state.tick_dt)
	# Screenshot/demo runs only: a battle in front of the Capital.
	if OS.get_cmdline_user_args().has("--battle"):
		_demo_battle()
	view = MatchView.new()
	add_child(view)
	view.setup(state, pid)
	if sample:
		BattleSample.dress(view, state, pid)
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
	_setup_sfx()

	gestures = GestureRecognizer.new()
	gestures.name = "Gestures"
	add_child(gestures)
	gestures.drag_started.connect(_on_drag_started)
	gestures.dragged.connect(_on_dragged)
	gestures.drag_ended.connect(_on_drag_ended)
	gestures.pinched.connect(func(f: float, _c: Vector2) -> void: cam.zoom_by(f))
	gestures.twisted.connect(func(a: float, _c: Vector2) -> void: cam.rotate_by(a))
	gestures.tapped.connect(_on_tap)
	gestures.double_tapped.connect(_on_double_tap)
	gestures.long_press_dragged.connect(_on_box_drag)
	gestures.long_press_released.connect(_on_box_release)

	_make_overlay()
	_apply_debug_args()
	if sample and OS.get_cmdline_user_args().has("--demo"):
		var demo := BattleSample.new()
		add_child(demo)
		demo.start(self)
	elif sample:
		cam.focus_on(state.capital_of(pid).pos + Vector2(5, 19))
		cam.set_distance(50.0)
	world_ready.emit(t1 - t0, t2 - t1)


## Battle sounds follow the sim's events, quieter away from the camera focus.
func _setup_sfx() -> void:
	var sfx := Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	sfx.focus_fn = func() -> Vector2: return Vector2(cam.position.x, cam.position.z)
	state.strike.connect(func(uid: int) -> void:
		var u := state.get_unit(uid)
		if u != null:
			Sfx.play_at("clash", u.pos, -4.0))
	state.shot.connect(func(from: Vector2, _to: Vector2, kind: String, _p: int) -> void:
		var snd := "bow"
		if kind == "siege":
			snd = "cannon"
		elif kind == "line_infantry":
			snd = "musket"
		Sfx.play_at(snd, from, -6.0 if snd == "bow" else -2.0))
	state.unit_died.connect(func(u: SimUnit) -> void: Sfx.play_at("fall", u.pos, -6.0))
	state.building_removed.connect(func(b: SimBuilding, reason: String) -> void:
		if reason != "demolished" and reason != "cancelled":
			Sfx.play_at("collapse", b.pos))
	state.building_completed.connect(func(b: SimBuilding) -> void:
		if b.owner == pid:
			Sfx.play("build_done", -6.0))
	state.age_advanced.connect(func(p: int, _a: int) -> void:
		if p == pid:
			Sfx.play("chime"))
	state.research_finished.connect(func(p: int, _r: String, _b: int) -> void:
		if p == pid:
			Sfx.play("chime", -8.0))
	state.building_captured.connect(func(b: SimBuilding, old: int) -> void:
		if b.owner == pid or old == pid:
			Sfx.play("bell", -3.0))
	state.match_over.connect(func(winner: int) -> void:
		if not state.sandbox:
			Sfx.play("fanfare" if winner == pid or state.winners.has(pid) else "defeat", 0.0, 0.0))


## Screenshot helpers: --select=<building type>|workers  --buildmenu
func _apply_debug_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--select=workers":
			var ids: Array[int] = []
			for u in state.units_of(pid, "worker"):
				ids.append(u.id)
			select_units(ids)
		elif a == "--select=army":
			var ids: Array[int] = []
			for u in state.units_of(pid):
				if u.type != "worker" and u.type != "scholar":
					ids.append(u.id)
			select_units(ids)
		elif a.begins_with("--select="):
			var list := state.buildings_of(pid, a.substr(9))
			if not list.is_empty():
				select_building(list[0].id)
				cam.focus_on(list[0].pos)
		elif a == "--buildmenu":
			hud.set("_mode", "build")
		elif a == "--buildmil":
			hud.set("_mode", "build_mil")
		elif a == "--market":
			hud.open_market()


func _make_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Overlay"
	add_child(layer)
	hud = MatchHUD.new()
	layer.add_child(hud)
	hud.setup(self, state, pid)
	_box = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.82, 0.42, 0.13)
	sb.border_color = Color(1.0, 0.84, 0.45, 0.95)
	sb.set_border_width_all(3)
	_box.add_theme_stylebox_override("panel", sb)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.visible = false
	layer.add_child(_box)
	_fps_label = Label.new()
	_fps_label.position = Vector2(30, 124)
	_fps_label.add_theme_font_size_override("font_size", 28)
	_fps_label.visible = bool(Settings.get_value("show_fps")) or TestTools.ENABLED
	_fps_label.add_theme_constant_override("outline_size", 8)
	_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	layer.add_child(_fps_label)
	if TestTools.ENABLED:
		var cheat := Button.new()
		cheat.name = "CheatButton"
		cheat.text = "+100k (test)"
		cheat.focus_mode = Control.FOCUS_NONE
		cheat.add_theme_font_size_override("font_size", 28)
		cheat.position = Vector2(30, 172)
		cheat.custom_minimum_size = Vector2(210, 72)
		cheat.pressed.connect(func() -> void: TestTools.cheat(state, pid))
		layer.add_child(cheat)


# --- Controller API used by the HUD ------------------------------------------------

func selected_units() -> Array[int]:
	return _sel_units


func selected_building() -> int:
	return _sel_building


func is_placing() -> bool:
	return _placing != ""


func cycle_speed() -> void:
	speed = SPEEDS[(SPEEDS.find(speed) + 1) % SPEEDS.size()]


func toggle_pause() -> void:
	paused = not paused
	hud.toast("Paused" if paused else "Resumed")


func focus_camera(p: Vector2) -> void:
	cam.focus_on(p)


func view_corners() -> Array:
	var vs := get_viewport().get_visible_rect().size
	var out: Array = []
	for s: Vector2 in [Vector2(0, 0), Vector2(vs.x, 0), vs, Vector2(0, vs.y)]:
		var g := ground_at_screen(s)
		if g == Vector2.INF:
			return []
		out.append(g)
	return out


func select_units(ids: Array[int]) -> void:
	_sel_units = ids
	_sel_building = -1
	_armed = ""
	_sync_view()


func select_building(bid: int) -> void:
	_sel_units = []
	_sel_building = bid
	_armed = ""
	_sync_view()


func clear_selection() -> void:
	_sel_units = []
	_sel_building = -1
	_armed = ""
	_sync_view()


func _sync_view() -> void:
	view.selected_units = _sel_units
	view.selected_building = _sel_building


## Every own soldier on the map (HUD button).
func select_all_soldiers() -> void:
	var ids: Array[int] = []
	for u in state.units_of(pid):
		if u.is_military() and u.state != SimUnit.State.GARRISONED:
			ids.append(u.id)
	if ids.is_empty():
		hud.toast("You have no soldiers yet")
		return
	select_units(ids)


func toggle_select_mode() -> void:
	select_mode = not select_mode
	if select_mode:
		hud.toast("Drag a box around your soldiers")


## Tap an empty group to store the selection, a filled one to call it; hold to replace it.
func group_ids(i: int) -> Array[int]:
	var ids: Array[int] = []
	for id: int in _groups[i]:
		if state.get_unit(id) != null:
			ids.append(id)
	_groups[i] = ids
	return ids


func use_group(i: int, store := false) -> void:
	var ids := group_ids(i)
	if store or ids.is_empty():
		if _sel_units.is_empty():
			hud.toast("Select soldiers first, then tap %d to keep them as a group" % (i + 1))
			return
		_groups[i] = _sel_units.duplicate()
		hud.toast("Group %d: %d units" % [i + 1, _sel_units.size()], IronTheme.GOLD)
		return
	select_units(ids)


## Sends the selection home to the Capital.
func retreat_selected() -> void:
	var c := state.capital_of(pid)
	if c == null or _sel_units.is_empty():
		return
	state.order_move(_sel_units, c.pos + Vector2(0, c.footprint * 0.5 + 5.0))
	_ring(c.pos + Vector2(0, c.footprint * 0.5 + 5.0), Color("#7ee08a"), 2.0)


func select_next_idle() -> void:
	var idle := state.idle_workers(pid)
	if idle.is_empty():
		hud.toast("No idle workers")
		return
	_idle_cycle = (_idle_cycle + 1) % idle.size()
	var u := idle[_idle_cycle]
	select_units([u.id] as Array[int])
	cam.focus_on(u.pos)


func gather_selected() -> void:
	var sent := 0
	for uid in _sel_units:
		var u := state.get_unit(uid)
		if u == null:
			continue
		var best: SimBuilding = null
		var best_d := INF
		for b in state.buildings_of(pid):
			if b.complete and GameState.GATHER_TYPES.has(b.type) and (state.free_slots(b) > 0 or b.id == u.task_id):
				var d := b.pos.distance_to(u.pos)
				if d < best_d:
					best_d = d
					best = b
		if best != null and (u.task_id == best.id or state.order_work(uid, best.id)):
			sent += 1
	if sent == 0:
		hud.toast("No free work spots: build a Field, Sawpit or Mineshaft", Color("#ff9c84"))
	else:
		_order_fx_at_units(Color("#ffb347"))


func arm_move() -> void:
	_armed = "move"


func arm_rally() -> void:
	_armed = "rally"


func arm_attack() -> void:
	_armed = "attack"


func arm_wall() -> void:
	_armed = "wall_a"


func add_worker_to(bid: int) -> void:
	var b := state.get_building(bid)
	if b == null:
		return
	var best: SimUnit = null
	var best_d := INF
	for u in state.units_of(pid, "worker"):
		var score := u.pos.distance_to(b.pos) + (0.0 if u.state == SimUnit.State.IDLE else 1000.0)
		if u.task_id != bid and score < best_d:
			best_d = score
			best = u
	if best == null or not state.order_work(best.id, bid):
		hud.toast("No worker available", Color("#ff9c84"))


func begin_placement(type: String, variant := "") -> void:
	_placing = type
	_place_variant = variant
	var spot := EconomyBot.new(state, pid).find_spot(type)
	if spot == Vector2.INF:
		spot = ground_at_screen(get_viewport().get_visible_rect().size * 0.5)
	if spot == Vector2.INF:
		spot = state.capital_of(pid).pos + Vector2(12, 8)
	_place_pos = spot
	cam.focus_on(spot)


func cancel_placement() -> void:
	_placing = ""
	_place_variant = ""
	view.hide_ghost()
	hud.hide_placement()


func confirm_placement() -> void:
	var builders: Array = []
	for uid in _sel_units:
		builders.append(uid)
	if builders.is_empty():
		var near: Array[SimUnit] = state.idle_workers(pid)
		if near.is_empty():
			near = state.units_of(pid, "worker")
		near.sort_custom(func(a: SimUnit, b: SimUnit) -> bool: return a.pos.distance_squared_to(_place_pos) < b.pos.distance_squared_to(_place_pos))
		for i in mini(2, near.size()):
			builders.append(near[i].id)
	var r := state.place_monument(pid, _place_variant, _place_pos, builders) if _place_variant != "" else state.place_building(pid, _placing, _place_pos, builders)
	if not r.ok:
		hud.toast(r.reason, Color("#ff9c84"))
		return
	_ring(_place_pos, Color("#ffb347"), 1.6)
	cancel_placement()


# --- Input -------------------------------------------------------------------------

## Ground point under a screen position, following the terrain height.
func ground_at_screen(screen: Vector2) -> Vector2:
	if cam == null or cam.camera == null:
		return Vector2.INF
	var origin := cam.camera.project_ray_origin(screen)
	var dir := cam.camera.project_ray_normal(screen)
	var h := cam.position.y
	var hit: Variant = null
	for i in 4:
		hit = Plane(Vector3.UP, h).intersects_ray(origin, dir)
		if hit == null:
			return Vector2.INF
		var g: Vector3 = hit
		h = maxf(map.height_at(Vector2(g.x, g.z)), 0.0)
	var gp: Vector3 = hit
	return Vector2(gp.x, gp.z)


func _screen_of(p: Vector2, y_off := 0.0) -> Vector2:
	return cam.camera.unproject_position(Vector3(p.x, map.height_at(p) + y_off, p.y))


func _unit_at_screen(s: Vector2) -> SimUnit:
	var best: SimUnit = null
	var best_d := 70.0
	for u in state.units:
		if u.type == "scholar" or u.state == SimUnit.State.GARRISONED:
			continue
		var d := _screen_of(view.display_pos(u.id), 1.0).distance_to(s)
		if d < best_d:
			best_d = d
			best = u
	return best


func _building_at_screen(s: Vector2, g: Vector2) -> SimBuilding:
	var b := state.building_at(g) if g != Vector2.INF else null
	if b != null:
		return b
	var best_d := INF
	for c in state.buildings:
		var centre := _screen_of(c.pos, 2.5)
		var edge := _screen_of(c.pos + Vector2(c.footprint * 0.5, 0), 2.5)
		var r := maxf(centre.distance_to(edge), 40.0)
		var d := centre.distance_to(s)
		if d < r and d < best_d:
			best_d = d
			b = c
	return b


func _on_tap(s: Vector2) -> void:
	var g := ground_at_screen(s)
	if _placing != "":
		if g != Vector2.INF:
			_place_pos = g
		return
	if _armed == "move" and g != Vector2.INF:
		state.order_move(_sel_units, g)
		_ring(g, Color("#7ee08a"))
		_armed = ""
		return
	if _armed == "attack" and g != Vector2.INF:
		var kind := state.order_at(_sel_units, g)
		if kind == "move":
			state.order_move(_sel_units, g, true)
		_ring(g, Color("#ff6b4a"))
		_armed = ""
		return
	if _armed == "wall_a" and g != Vector2.INF:
		_wall_start = g
		_ring(g, Color("#ffb347"))
		hud.toast("Now tap where the wall ends")
		_armed = "wall_b"
		return
	if _armed == "wall_b" and g != Vector2.INF:
		_armed = ""
		var builders: Array = []
		for uid in _sel_units:
			var wu := state.get_unit(uid)
			if wu != null and wu.type == "worker":
				builders.append(uid)
		if builders.is_empty():
			var near: Array[SimUnit] = state.idle_workers(pid)
			if near.is_empty():
				near = state.units_of(pid, "worker")
			near.sort_custom(func(a: SimUnit, b: SimUnit) -> bool: return a.pos.distance_squared_to(g) < b.pos.distance_squared_to(g))
			for i in mini(3, near.size()):
				builders.append(near[i].id)
		var r := state.place_wall(pid, _wall_start, g, builders)
		if not r.ok:
			hud.toast(r.reason, Color("#ff9c84"))
		else:
			_ring(g, Color("#ffb347"))
		return
	if _armed == "rally" and g != Vector2.INF:
		state.set_rally(_sel_building, g)
		_ring(g, IronTheme.GOLD)
		hud.toast("Rally point set")
		_armed = ""
		return
	var u := _unit_at_screen(s)
	if u != null and u.owner == pid:
		select_units([u.id] as Array[int])
		return
	if u != null and not _sel_units.is_empty():
		state.order_attack(_sel_units, u.id, -1)
		_ring(u.pos, Color("#ff6b4a"))
		return
	var b := _building_at_screen(s, g)
	if b != null and b.owner != pid and not _sel_units.is_empty():
		state.order_attack(_sel_units, -1, b.id)
		_ring(b.pos, Color("#ff6b4a"), b.footprint * 0.6)
		return
	if not _sel_units.is_empty():
		var orderable := b != null and b.owner == pid and (not b.complete or GameState.GATHER_TYPES.has(b.type))
		if b == null or orderable:
			if g == Vector2.INF:
				return
			var kind := state.order_at(_sel_units, b.pos if b != null else g)
			_ring(b.pos if b != null else g, Color("#7ee08a") if kind == "move" else Color("#ffb347"), b.footprint * 0.6 if b != null else 1.0)
			return
	if b != null:
		select_building(b.id)
		return
	clear_selection()


func _on_double_tap(s: Vector2) -> void:
	if _placing != "":
		return
	var u := _unit_at_screen(s)
	if u == null or u.owner != pid:
		_on_tap(s)
		return
	# every own unit of the same kind on screen
	var vs := get_viewport().get_visible_rect()
	var ids: Array[int] = []
	for w in state.units_of(pid, u.type):
		if vs.has_point(_screen_of(view.display_pos(w.id), 1.0)):
			ids.append(w.id)
	select_units(ids)


func _on_box_drag(a: Vector2, b: Vector2) -> void:
	if _placing != "":
		return
	var r := Rect2(a, Vector2.ZERO).expand(b)
	_box.position = r.position
	_box.size = r.size
	_box.visible = true


func _on_box_release(a: Vector2, b: Vector2) -> void:
	_box.visible = false
	if _placing != "":
		return
	var r := Rect2(a, Vector2.ZERO).expand(b).grow(20)
	var ids: Array[int] = []
	var soldiers: Array[int] = []
	for w in state.units:
		if w.owner != pid or w.type == "scholar" or w.state == SimUnit.State.GARRISONED:
			continue
		if r.has_point(_screen_of(view.display_pos(w.id), 1.0)):
			ids.append(w.id)
			if w.type != "worker":
				soldiers.append(w.id)
	if not soldiers.is_empty():
		ids = soldiers   # a box over a mixed crowd takes the army
	if not ids.is_empty():
		select_units(ids)


func _on_drag_ended(p: Vector2) -> void:
	_drag_ghost = false
	if select_mode and _placing == "" and _sel_drag != Vector2.INF:
		_on_box_release(_sel_drag, p)
		_sel_drag = Vector2.INF
		select_mode = false


func _on_drag_started(s: Vector2) -> void:
	_sel_drag = s
	_drag_ghost = _placing != "" and _screen_of(_place_pos, 1.0).distance_to(s) < 190.0


func _on_dragged(a: Vector2, b: Vector2) -> void:
	if _drag_ghost:
		var g := ground_at_screen(b + Vector2(0, -40))
		if g != Vector2.INF:
			_place_pos = state.map_clamp(g)
		return
	if select_mode and _placing == "":
		_on_box_drag(_sel_drag, b)
		return
	cam.pan_screen(a, b)


func _order_fx_at_units(c: Color) -> void:
	for uid in _sel_units:
		var u := state.get_unit(uid)
		if u != null and u.task_id >= 0:
			var b := state.get_building(u.task_id)
			if b != null:
				_ring(b.pos, c, b.footprint * 0.6)
				return


## Order marker: a ring that closes in on the target point plus small arrows.
func _ring(p: Vector2, c: Color, size := 1.0) -> void:
	var ring := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(3.2, 3.2) * size
	ring.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/look/shaders/marker.gdshader")
	mat.set_shader_parameter("color", c)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(p.x, map.height_at(p) + 0.18, p.y)
	add_child(ring)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void: mat.set_shader_parameter("t", f), 0.0, 1.0, 1.1)
	tw.tween_callback(ring.queue_free)


# --- Frame -------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not paused and state != null:
		var dt := minf(delta, 0.1) * speed
		state.advance(dt)
		for b in bots:
			b.update(dt)
	# drop selections of things that no longer exist
	if _sel_building >= 0 and state.get_building(_sel_building) == null:
		clear_selection()
	if _placing != "":
		var err := state.placement_error(pid, _placing, _place_pos, _place_variant == "")
		if err == "" and _place_variant != "":
			err = state.expansion.monument_error(pid, _place_variant)
		view.show_ghost(_placing, _place_pos, err == "")
		hud.show_placement(_screen_of(_place_pos), err == "", err, _placing)
	if _fps_label.visible:
		_fps_label.text = "FPS %d%s" % [Engine.get_frames_per_second(), "  SANDBOX" if state.sandbox else ""]


func _notification(what: int) -> void:
	# Android back: never exits by accident (brief 20.2). It first backs out
	# of placement or the selection; the pause menu arrives in milestone 6.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _placing != "":
			cancel_placement()
		elif not _sel_units.is_empty() or _sel_building >= 0:
			clear_selection()
		else:
			get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")


func _demo_battle() -> void:
	var cap := state.capital_of(pid)
	var fwd := Vector2(0, 1)
	var c := state.nav.nearest_free(cap.pos + Vector2(16, -2), pid)
	var side := Vector2(-fwd.y, fwd.x)
	for p in state.players:
		p.age = 2
		state._refresh_units(p.id)
	var mix := ["spear", "line_infantry", "ranged", "light_cavalry", "heavy_cavalry", "ranged", "spear", "line_infantry"]
	for i in 24:
		var t: String = mix[i % mix.size()]
		var off := side * (float(i % 8) - 3.5) * 1.5
		var row := float(i / 8) * 1.8
		state._spawn_unit(pid, t, c - fwd * (5.0 + row) + off).stance = "aggressive"
		state._spawn_unit(1, t, c + fwd * (5.0 + row) + off).stance = "aggressive"
	state._spawn_unit(pid, "siege", c - fwd * 13.0)
	state._spawn_unit(pid, "general", c - fwd * 12.0 + side * 4.0)
	# one of each military building and a wall with a gate, for screenshots
	var spot := cap.pos + Vector2(-16, 4)
	for t: String in ["garrison", "paddock", "engine_works", "lookout", "shrine"]:
		state._add_building(pid, t, state.nav.nearest_free(spot, pid), true)
		spot += Vector2(0, 8)
	var w := state.place_wall(pid, cap.pos + Vector2(-8, 14), cap.pos + Vector2(8, 14))
	for id: int in w.get("ids", []):
		var wb := state.get_building(id)
		wb.complete = true
		wb.progress = 1.0
		wb.hp = wb.max_hp
