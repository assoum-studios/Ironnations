extends TestCase
## Gesture recognizer and fixed camera (brief 15.1, 15.2).

var _log: Array = []


func _make() -> GestureRecognizer:
	var g := GestureRecognizer.new()
	g.auto_process = false
	runner.add_child(g)
	_log.clear()
	g.tapped.connect(func(p): _log.append(["tap", p]))
	g.double_tapped.connect(func(p): _log.append(["double", p]))
	g.long_pressed.connect(func(p): _log.append(["long", p]))
	g.long_press_dragged.connect(func(_a, b): _log.append(["long_drag", b]))
	g.long_press_released.connect(func(_a, b): _log.append(["long_end", b]))
	g.drag_started.connect(func(p): _log.append(["drag_start", p]))
	g.dragged.connect(func(_a, b): _log.append(["drag", b]))
	g.drag_ended.connect(func(p): _log.append(["drag_end", p]))
	g.pinched.connect(func(f, _c): _log.append(["pinch", f]))
	return g


static func touch(i: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = pos
	e.pressed = pressed
	return e


static func drag(i: int, pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = pos
	return e


func _kinds() -> Array:
	return _log.map(func(x): return x[0])


func test_tap_and_double_tap() -> void:
	var g := _make()
	g.feed(touch(0, Vector2(100, 100), true), 1.0)
	g.feed(touch(0, Vector2(104, 102), false), 1.1)
	eq(_kinds(), ["tap"], "single tap")
	g.feed(touch(0, Vector2(110, 100), true), 1.25)
	g.feed(touch(0, Vector2(110, 100), false), 1.3)
	eq(_kinds(), ["tap", "double"], "double tap")
	# A third tap much later is a plain tap again.
	g.feed(touch(0, Vector2(110, 100), true), 3.0)
	g.feed(touch(0, Vector2(110, 100), false), 3.05)
	eq(_kinds(), ["tap", "double", "tap"], "later tap")
	g.queue_free()


func test_slow_release_is_not_tap() -> void:
	var g := _make()
	g.feed(touch(0, Vector2(50, 50), true), 0.0)
	g.update(0.4)
	g.feed(touch(0, Vector2(50, 50), false), 0.42)
	eq(_kinds(), [], "0.42 s hold is neither tap nor long-press")
	g.queue_free()


func test_long_press_box() -> void:
	var g := _make()
	g.feed(touch(0, Vector2(200, 200), true), 0.0)
	g.update(0.3)
	eq(_kinds(), [], "no long-press yet")
	g.update(0.55)
	eq(_kinds(), ["long"], "long-press fires once")
	g.update(0.9)
	eq(_kinds(), ["long"], "long-press not repeated")
	g.feed(drag(0, Vector2(400, 350)), 1.0)
	g.feed(touch(0, Vector2(400, 350), false), 1.1)
	eq(_kinds(), ["long", "long_drag", "long_end"], "box selection drag")
	g.queue_free()


func test_drag_pan() -> void:
	var g := _make()
	g.feed(touch(0, Vector2(500, 500), true), 0.0)
	g.feed(drag(0, Vector2(505, 500)), 0.02)
	eq(_kinds(), [], "tiny move is not a drag")
	g.feed(drag(0, Vector2(560, 500)), 0.05)
	g.feed(drag(0, Vector2(600, 520)), 0.08)
	g.feed(touch(0, Vector2(600, 520), false), 0.1)
	eq(_kinds(), ["drag_start", "drag", "drag", "drag_end"], "drag sequence")
	g.queue_free()


func test_pinch() -> void:
	var g := _make()
	g.feed(touch(0, Vector2(400, 500), true), 0.0)
	g.feed(touch(1, Vector2(600, 500), true), 0.01)
	g.feed(drag(1, Vector2(700, 500)), 0.05)
	g.feed(drag(0, Vector2(300, 500)), 0.06)
	g.feed(touch(0, Vector2(300, 500), false), 0.2)
	g.feed(touch(1, Vector2(700, 500), false), 0.21)
	var pinches := _log.filter(func(x): return x[0] == "pinch")
	eq(pinches.size(), 2, "two pinch updates")
	check(float(pinches[0][1]) > 1.0 and float(pinches[1][1]) > 1.0, "fingers apart = zoom in")
	check(not ("tap" in _kinds()), "pinch never taps")
	g.queue_free()


func test_camera_fixed_angle_and_bounds() -> void:
	var cam := RTSCamera.new()
	runner.add_child(cam)
	cam.set_bounds(Rect2(-100, -100, 200, 200))
	var rot0 := cam.camera.rotation
	cam.focus_on(Vector2(500, -500))
	near(cam.position.x, 100.0, 0.001, "clamped x")
	near(cam.position.z, -100.0, 0.001, "clamped z")
	cam.set_distance(1.0)
	near(cam.distance, cam.zoom_min, 0.001, "zoom min")
	cam.set_distance(9999.0)
	near(cam.distance, cam.zoom_max, 0.001, "zoom max")
	cam.zoom_by(2.0)
	near(cam.distance, cam.zoom_max / 2.0, 0.001, "pinch zoom in halves distance")
	check(cam.camera.rotation.is_equal_approx(rot0), "camera never rotates")
	near(rad_to_deg(-cam.camera.rotation.x), 48.0, 0.01, "about 45 degrees down")
	near(cam.camera.rotation.y, 0.0, 0.0001, "no yaw")
	cam.queue_free()
