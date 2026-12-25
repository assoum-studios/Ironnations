class_name GestureRecognizer
extends Node
## Turns raw touch events into game gestures (brief 15.2):
## tap, double-tap, long-press (+ box drag), one-finger drag (pan) and pinch.
## Time is passed in explicitly so tests can drive it deterministically.

signal tapped(pos: Vector2)
signal double_tapped(pos: Vector2)
signal long_pressed(pos: Vector2)
signal long_press_dragged(start: Vector2, current: Vector2)
signal long_press_released(start: Vector2, end: Vector2)
signal drag_started(pos: Vector2)
signal dragged(from: Vector2, to: Vector2)
signal drag_ended(pos: Vector2)
signal pinched(factor: float, center: Vector2)
signal twisted(angle: float, center: Vector2)   # two fingers turning, radians (screen, clockwise > 0)

var tap_max_move := 22.0
var tap_max_time := 0.35
var double_tap_interval := 0.32
var double_tap_distance := 60.0
var long_press_time := 0.5

var _touches := {}         # index -> {start, pos, t0}
var _mode := ""            # "", "pending", "drag", "long", "pinch"
var _last_tap_time := -10.0
var _last_tap_pos := Vector2.INF
var _pinch_dist := 0.0
var _twist_ang := 0.0
var _twist_sum := 0.0
var _twisting := false
var twist_start := deg_to_rad(7.0)   # ignore small turns so a plain pinch never rotates
var _now := 0.0
var auto_process := true
var manual_clock := -1.0             # >= 0: recorded demos drive time themselves


func _ready() -> void:
	var c: Dictionary = DataDB.balance().input
	tap_max_move = float(c.tap_max_move_px)
	tap_max_time = float(c.tap_max_time_s)
	double_tap_interval = float(c.double_tap_max_interval_s)
	double_tap_distance = float(c.double_tap_max_distance_px)
	long_press_time = float(c.long_press_time_s)


func _process(_delta: float) -> void:
	if auto_process:
		update(_clock())


func _clock() -> float:
	return manual_clock if manual_clock >= 0.0 else Time.get_ticks_msec() / 1000.0


func _unhandled_input(event: InputEvent) -> void:
	if not auto_process:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		feed(event, _clock())
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		# Desktop testing: wheel zoom.
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			pinched.emit(1.1, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			pinched.emit(1.0 / 1.1, event.position)


## Advance time: fires long-press once the finger has been still long enough.
func update(now: float) -> void:
	_now = now
	if _mode == "pending" and _touches.size() == 1:
		var t: Dictionary = _touches.values()[0]
		if now - float(t.t0) >= long_press_time:
			_mode = "long"
			long_pressed.emit(t.start)


func feed(event: InputEvent, now: float) -> void:
	update(now)
	if event is InputEventScreenTouch:
		_on_touch(event as InputEventScreenTouch, now)
	elif event is InputEventScreenDrag:
		_on_drag(event as InputEventScreenDrag)


func _on_touch(e: InputEventScreenTouch, now: float) -> void:
	if e.pressed:
		_touches[e.index] = {"start": e.position, "pos": e.position, "t0": now}
		if _touches.size() == 1:
			_mode = "pending"
		elif _touches.size() == 2:
			if _mode == "drag":
				drag_ended.emit(_first_pos())
			_mode = "pinch"
			_pinch_dist = _two_finger_distance()
			_twist_ang = _two_finger_angle()
			_twist_sum = 0.0
			_twisting = false
		return
	# Release.
	if not _touches.has(e.index):
		return
	var t: Dictionary = _touches[e.index]
	_touches.erase(e.index)
	match _mode:
		"pending":
			var moved: float = (e.position - (t.start as Vector2)).length()
			if moved <= tap_max_move and now - float(t.t0) <= tap_max_time:
				_emit_tap(e.position, now)
			_mode = ""
		"drag":
			drag_ended.emit(e.position)
			_mode = ""
		"long":
			long_press_released.emit(t.start, e.position)
			_mode = ""
		"pinch":
			if _touches.is_empty():
				_mode = ""
			# One finger left after a pinch: ignore it until released.


func _on_drag(e: InputEventScreenDrag) -> void:
	if not _touches.has(e.index):
		return
	var t: Dictionary = _touches[e.index]
	var prev: Vector2 = t.pos
	t.pos = e.position
	match _mode:
		"pending":
			if (e.position - (t.start as Vector2)).length() > tap_max_move:
				_mode = "drag"
				drag_started.emit(t.start)
				dragged.emit(t.start, e.position)
		"drag":
			dragged.emit(prev, e.position)
		"long":
			long_press_dragged.emit(t.start, e.position)
		"pinch":
			if _touches.size() >= 2:
				var d := _two_finger_distance()
				if _pinch_dist > 1.0 and d > 1.0:
					pinched.emit(d / _pinch_dist, _center())
				_pinch_dist = d
				var a := _two_finger_angle()
				var da := wrapf(a - _twist_ang, -PI, PI)
				_twist_ang = a
				_twist_sum += da
				if not _twisting and absf(_twist_sum) > twist_start:
					_twisting = true
				elif _twisting:
					twisted.emit(da, _center())


func _emit_tap(pos: Vector2, now: float) -> void:
	if now - _last_tap_time <= double_tap_interval and pos.distance_to(_last_tap_pos) <= double_tap_distance:
		double_tapped.emit(pos)
		_last_tap_time = -10.0
		_last_tap_pos = Vector2.INF
	else:
		tapped.emit(pos)
		_last_tap_time = now
		_last_tap_pos = pos


func _first_pos() -> Vector2:
	for k in _touches:
		return _touches[k].pos
	return Vector2.ZERO


func _two_finger_distance() -> float:
	var keys := _touches.keys()
	if keys.size() < 2:
		return 0.0
	return (_touches[keys[0]].pos as Vector2).distance_to(_touches[keys[1]].pos)


func _two_finger_angle() -> float:
	var keys := _touches.keys()
	if keys.size() < 2:
		return 0.0
	return ((_touches[keys[1]].pos as Vector2) - (_touches[keys[0]].pos as Vector2)).angle()


func _center() -> Vector2:
	var keys := _touches.keys()
	return ((_touches[keys[0]].pos as Vector2) + (_touches[keys[1]].pos as Vector2)) * 0.5


func is_busy() -> bool:
	return _mode != ""
