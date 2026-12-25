class_name BattleSample
extends Node
## Look sample: one battle beside a Crowns-age town, on a normal generated map, in the
## normal match scene. Start the world scene with  -- --sample  to play it, or
## -- --sample --demo  to let the script below press the real buttons (used for the video).
## Only the starting set-up is staged; movement, fighting, damage and HUD are the game's own.

const SEED := 14

var w: Node                     # world.gd
var _t := 0.0
var _steps: Array = []
var _touch := {}                # finger -> position (drawn as a soft dot)
var _dots: Control
var _own: Array[int] = []


static func config() -> MatchConfig:
	var c := MatchConfig.default_config()
	c.seed_value = SEED
	return c


## Looks only: no trees or boulders where the town and the armies stand.
static func clear_ground(map: MapData, pid: int) -> void:
	var c := map.starts[pid]
	var keep: Array[Dictionary] = []
	for d in map.decorations:
		var p: Vector2 = d.pos - c
		var big: bool = d.kind in ["pine", "broadleaf", "rock", "bush"]
		var town := Rect2(-39, -15, 67, 34).has_point(p)
		var field := Rect2(-24, 14, 72, 34).has_point(p) and p.distance_to(Vector2(1.5, 46)) > 9.0
		if big and (town or field):
			continue
		keep.append(d)
	# small bushes, stones and flowers in the open field, in little groups
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in 26:
		var g := Vector2(rng.randf_range(-30.0, 46.0), rng.randf_range(17.5, 47.0))
		if Rect2(-24, 16, 14, 16).has_point(g):
			continue
		for j in rng.randi_range(2, 5):
			var kind: String = ["bush", "rock", "flowers", "flowers", "bush"][rng.randi_range(0, 4)]
			keep.append({"kind": kind, "pos": c + g + Vector2(rng.randf_range(-1.7, 1.7), rng.randf_range(-1.7, 1.7)),
				"scale": rng.randf_range(0.28, 0.5) if kind == "rock" else rng.randf_range(0.4, 0.72) if kind == "bush" else rng.randf_range(0.9, 1.3), "rot": rng.randf() * TAU})
	map.decorations = keep


## Town, walls and three armies. Called before the view is built.
static func setup(state: GameState, pid: int) -> void:
	var c := state.capital_of(pid).pos
	for p in state.players:
		p.age = 2
		state._refresh_units(p.id)
	var stock := {"harvest": 1240.0, "lumber": 860.0, "coin": 1530.0, "ore": 470.0, "insight": 210.0}
	for k: String in stock:
		state.player(pid).stock[k] = stock[k]
	for b: Array in [["garrison", -11.5, -1.0], ["archive", 11.0, -1.5], ["paddock", -12.0, -9.5], ["forge", 10.5, 5.6], ["scholar_hall", 19.0, -3.0], ["shrine", -4.5, -10.0],
			["mill", -26.5, 8.5], ["field", -27.0, 15.0], ["field", -33.6, 14.6], ["field", -33.6, 7.6], ["bazaar", -10.4, 6.6], ["engine_works", 19.5, 4.6], ["timber_yard", 4.0, -10.0], ["mineshaft", -17.0, -17.0]]:
		state._add_building(pid, b[0], c + Vector2(b[1], b[2]), true)
	state.player(pid).civics_done = 2
	# wall with a gate in front, two side walls, towers on the corners (3 m segments)
	for i in range(-6, 8):
		state._add_building(pid, "gate" if i == 0 else "wall", c + Vector2(0.4 + i * 3.0, 12.5), true)
	for i in 7:
		state._add_building(pid, "wall", c + Vector2(-20.3, 9.6 - i * 3.0), true)
		state._add_building(pid, "wall", c + Vector2(24.2, 9.6 - i * 3.0), true)
	for t: Vector2 in [Vector2(-20.3, 12.6), Vector2(24.2, 12.6), Vector2(-20.3, -11.6), Vector2(24.2, -11.6)]:
		state._add_building(pid, "lookout", c + t, true)
	# own army in lines in front of the gate
	var line := func(owner: int, type: String, n: int, at: Vector2, step: Vector2, face: Vector2) -> void:
		for i in n:
			var u := state._spawn_unit(owner, type, c + at + step * (float(i) - float(n - 1) * 0.5))
			u.heading = atan2(face.x, face.y)
			u.stance = "defensive" if owner == pid else "aggressive"
	var e := Vector2(1, 0.15).normalized()
	var s := Vector2(-0.15, 1).normalized()
	line.call(pid, "spear", 9, Vector2(-3.0, 23.0), s * 1.5, e)
	line.call(pid, "line_infantry", 9, Vector2(-5.6, 23.0), s * 1.5, e)
	line.call(pid, "ranged", 9, Vector2(-8.6, 23.0), s * 1.5, e)
	line.call(pid, "heavy_cavalry", 4, Vector2(-7.4, 33.2), s * 2.2, e)
	line.call(pid, "light_cavalry", 4, Vector2(-11.4, 32.4), s * 2.2, e)
	line.call(pid, "general", 1, Vector2(-12.4, 19.5), s, e)
	line.call(pid, "siege", 2, Vector2(-14.6, 25.5), s * 5.4, e)
	# red army from the east
	line.call(1, "heavy_cavalry", 6, Vector2(19.0, 24.5), s * 2.3, -e)
	line.call(1, "light_cavalry", 5, Vector2(22.6, 24.5), s * 2.3, -e)
	line.call(1, "spear", 9, Vector2(27.0, 25.0), s * 1.5, -e)
	line.call(1, "line_infantry", 10, Vector2(29.6, 25.0), s * 1.5, -e)
	line.call(1, "ranged", 8, Vector2(32.4, 25.0), s * 1.5, -e)
	line.call(1, "general", 1, Vector2(33.0, 34.0), s, -e)
	# both armies have already marched and skirmished: nobody is at full health
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for u in state.units:
		if u.is_military() and u.type != "general":
			u.hp = u.max_hp * rng.randf_range(0.45, 0.95)
	# a small green raid that arrives later from the west
	line.call(2, "light_cavalry", 6, Vector2(-62.0, 26.0), s * 2.3, e)
	# workers in the fields and the mine
	var jobs := []
	for b in state.buildings_of(pid):
		if GameState.GATHER_TYPES.has(b.type):
			jobs.append(b)
	for i in 5:
		state._spawn_unit(pid, "worker", c + Vector2(-25.0 - i * 2.0, 19.0))
	var k := 0
	for u in state.units_of(pid, "worker"):
		if not jobs.is_empty() and k < 9:
			state.order_work(u.id, jobs[k % jobs.size()].id)
		k += 1
	# red goes straight for the army in the field (each picks the nearest line opposite)
	for u in state.units_of(1):
		if u.is_military():
			var best: SimUnit = null
			for o in state.units_of(pid):
				if o.is_military() and o.type != "siege" and (best == null or absf(o.pos.y - u.pos.y) * 3.0 - o.pos.x < absf(best.pos.y - u.pos.y) * 3.0 - best.pos.x):
					best = o
			state.order_attack([u.id], best.id, -1)
	for u in state.units_of(2):
		if u.is_military():
			state.order_move([u.id], c + Vector2(-26.0, 20.0), true)


## Props that only dress the scene. They block nobody.
static func dress(view: MatchView, state: GameState, pid: int) -> void:
	var c := state.capital_of(pid).pos
	for d: Array in [["fountain", 0.4, 8.6, 0.0], ["cart", -5.0, 9.6, 0.7], ["pile", 5.2, 8.9, 0.3], ["pile", -6.4, -4.2, 1.2], ["well", 6.6, 9.6, 0.4], ["stall", 14.8, 9.6, 0.0], ["pile", 14.9, 1.5, 2.0], ["cart", 21.6, 9.0, 2.4],
			["house_0", -6.6, -5.6, 0.2], ["house_1", 15.2, -8.2, -0.2], ["house_2", -17.0, -4.6, 1.57], ["house_1", 9.8, -8.6, 0.5], ["house_0", 22.0, -8.8, -0.4],
			["brazier", -2.3, 14.6, 0.0], ["brazier", 3.1, 14.6, 0.0], ["bannerpole", -4.6, 14.9, 0.0], ["bannerpole", 5.4, 14.9, 0.0],
			["tent", -17.0, 21.0, 0.6], ["tent", -18.6, 26.4, 1.0], ["pile", -14.4, 19.0, 0.2], ["bannerpole", -14.0, 22.6, 0.4], ["stakes", 1.6, 18.2, 1.4], ["stakes", 2.2, 29.6, 1.75], ["cart", -20.6, 30.4, 0.4]]:
		view.add_dressing(d[0], c + Vector2(d[1], d[2]), d[3], pid)


# --- The scripted player (video only) ----------------------------------------------

func start(world: Node) -> void:
	w = world
	name = "BattleSample"
	w.gestures.manual_clock = 0.0
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_dots = Control.new()
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dots.draw.connect(_draw_dots)
	layer.add_child(_dots)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--skip="):
			_t = float(a.substr(7))
	_script()


func _at(t: float, f: Callable) -> void:
	_steps.append([t, f])


func _press(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = _to_window(p)
	e.pressed = down
	if down:
		_touch[i] = p
	else:
		_touch.erase(i)
	Input.parse_input_event(e)


func _drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = _to_window(p)
	e.relative = _to_window(p) - _to_window(_touch.get(i, p))
	_touch[i] = p
	Input.parse_input_event(e)


func _to_window(p: Vector2) -> Vector2:
	return get_viewport().get_screen_transform() * p


func _tap(t: float, where: Callable) -> void:
	_at(t, func() -> void: _press(0, where.call(), true))
	_at(t + 0.16, func() -> void: _press(0, _touch[0], false))


## One finger from a to b (screen points worked out when it starts).
func _swipe(t: float, dur: float, a: Callable, b: Callable) -> void:
	var st := {}
	_at(t, func() -> void:
		st.a = a.call()
		st.b = b.call()
		_press(0, st.a, true))
	var n := int(dur * 30.0)
	for i in range(1, n + 1):
		var f := smoothstep(0.0, 1.0, float(i) / n)
		_at(t + 0.08 + dur * float(i) / n, func() -> void: _drag(0, (st.a as Vector2).lerp(st.b, f)))
	_at(t + 0.22 + dur, func() -> void: _press(0, _touch[0], false))


## Two fingers turning by `ang` and spreading by `zoom` around the middle of the screen.
func _twist(t: float, dur: float, ang: float, zoom: float, r := 250.0, mid := Vector2(1080, 540), a0 := 0.5) -> void:
	var pos := func(f: float, s: float) -> Vector2: return mid + Vector2(cos(a0 + ang * f), sin(a0 + ang * f) * 0.9) * s * r * lerpf(1.0, zoom, f)
	_at(t, func() -> void: _press(0, pos.call(0.0, 1.0), true))
	_at(t + 0.03, func() -> void: _press(1, pos.call(0.0, -1.0), true))
	var n := int(dur * 30.0)
	for i in range(1, n + 1):
		var f := smoothstep(0.0, 1.0, float(i) / n)
		_at(t + 0.06 + dur * float(i) / n, func() -> void:
			_drag(0, pos.call(f, 1.0))
			_drag(1, pos.call(f, -1.0)))
	_at(t + 0.12 + dur, func() -> void: _press(1, _touch[1], false))
	_at(t + 0.16 + dur, func() -> void: _press(0, _touch[0], false))


func _ground(off: Vector2) -> Callable:
	return func() -> Vector2: return w._screen_of(w.state.capital_of(w.pid).pos + off, 0.0)


func _button(get_btn: Callable) -> Callable:
	return func() -> Vector2:
		var b: Control = get_btn.call()
		return b.get_global_rect().get_center()


func _card(i: int) -> Callable:
	return _button(func() -> Control: return w.hud._cards.get_child(i))


func _script() -> void:
	var c: Vector2 = w.state.capital_of(w.pid).pos
	w.cam.focus_on(c + Vector2(5.0, 18.6))
	w.cam.set_distance(45.0)
	_tap(2.0, _button(func() -> Control: return w.hud._army_btn))                  # All soldiers
	_tap(3.3, _card(0))                                                             # Attack
	_tap(4.2, _ground(Vector2(9.0, 23.0)))                                          # ... there
	_tap(5.6, _button(func() -> Control: return w.hud._close_btn))                   # close the menu
	_swipe(6.2, 0.7, _fight, func() -> Vector2: return Vector2(1090, 560))           # bring the fight to the middle
	_twist(7.6, 4.0, -1.9, 1.42)                                                     # turn round it, closer
	_twist(12.3, 3.6, -1.4, 1.0)
	_tap(16.6, _button(func() -> Control: return w.hud._compass))                    # face north again
	_twist(17.7, 0.7, 0.02, 1.0 / 0.94)
	_tap(18.8, _button(func() -> Control: return w.hud._select_btn))                 # box select
	_swipe(19.4, 1.0, _box_corner.bind(-1), _box_corner.bind(1))
	_tap(21.1, _card(1))                                                            # Move
	_tap(21.9, _ground(Vector2(13.0, 21.5)))                                          # send them forward along the wall
	_tap(23.1, _button(func() -> Control: return w.hud._close_btn))
	_twist(24.0, 1.8, -0.55, 1.1)
	_steps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## Where the fight is on the screen: the middle of the own soldiers that are in it.
func _fight() -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for u in w.state.units_of(w.pid):
		if u.is_military() and not u.type in ["ranged", "siege", "general"]:
			sum += w._screen_of(w.view.display_pos(u.id), 1.0)
			n += 1
	return (sum / maxi(n, 1)).clamp(Vector2(500, 260), Vector2(1900, 900))


## Screen corner of a box around the own soldiers that are in view.
func _box_corner(side: int) -> Vector2:
	var r := Rect2()
	var first := true
	for u in w.state.units_of(w.pid):
		if u.is_military():
			var p: Vector2 = w._screen_of(w.view.display_pos(u.id), 1.0)
			if Rect2(560, 190, 1500, 760).has_point(p):
				r = Rect2(p, Vector2.ZERO) if first else r.expand(p)
				first = false
	r = r.grow(46)
	return r.position if side < 0 else r.end


func _process(dt: float) -> void:
	if w == null:
		return
	_t += dt
	w.gestures.manual_clock = _t
	while not _steps.is_empty() and float(_steps[0][0]) <= _t:
		var s: Array = _steps.pop_front()
		(s[1] as Callable).call()
	_dots.queue_redraw()


func _draw_dots() -> void:
	for i: int in _touch:
		_dots.draw_circle(_touch[i], 44, Color(1, 1, 1, 0.22))
		_dots.draw_circle(_touch[i], 26, Color(1, 1, 1, 0.55))
		_dots.draw_arc(_touch[i], 44, 0, TAU, 40, Color(1, 1, 1, 0.85), 3.0, true)
