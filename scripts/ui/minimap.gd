class_name Minimap
extends Control
## Bottom-left minimap: terrain picture, forests and deposits, territory
## tints, buildings and workers as dots, and the camera's view outline.
## Tap or drag on it to move the camera.

const SIZE := 300.0

var ctl: Node
var state: GameState
var pid := 0
var _tex: ImageTexture


func setup(controller: Node, s: GameState, local_pid: int) -> void:
	ctl = controller
	state = s
	pid = local_pid
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var m := state.map
	var img := Image.create(m.res, m.res, false, Image.FORMAT_RGB8)
	for iz in m.res:
		for ix in m.res:
			var i := m.index(ix, iz)
			var c: Color = TerrainBuilder._ground_color(m, i)
			c = c.lerp(Color("#5d6b2b"), 0.55) * (0.82 + 0.3 * m.tint[i])
			if m.water[i] > 0.05:
				c = Color("#2f7fae")
			img.set_pixel(ix, iz, c)
	for n: Dictionary in m.nodes:
		var col := Color("#26401a") if n.kind == "forest" else Color("#8d8a80")
		var cp: Vector2 = (n.pos + Vector2(m.half(), m.half())) / m.cell_m
		var r := int(float(n.radius) / m.cell_m)
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dz * dz <= r * r:
					var px := int(cp.x) + dx
					var pz := int(cp.y) + dz
					if px >= 0 and pz >= 0 and px < m.res and pz < m.res:
						img.set_pixel(px, pz, col)
	_tex = ImageTexture.create_from_image(img)


func _to_mini(p: Vector2) -> Vector2:
	var h := state.map.half()
	return (p + Vector2(h, h)) / (h * 2.0) * SIZE


func _to_world(local: Vector2) -> Vector2:
	var h := state.map.half()
	return local / SIZE * (h * 2.0) - Vector2(h, h)


func _gui_input(event: InputEvent) -> void:
	var pos := Vector2.INF
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
	elif event is InputEventScreenDrag:
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		pos = event.position
	if pos != Vector2.INF:
		ctl.focus_camera(_to_world(pos))
		accept_event()


func _draw() -> void:
	if state == null:
		return
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), false)
	var scale_m := SIZE / (state.map.half() * 2.0)
	for b in state.buildings:
		if b.type == "settlement" and b.complete:
			var c: Color = state.player(b.owner).color
			draw_circle(_to_mini(b.pos), state.border_radius(b.owner) * scale_m, Color(c, 0.18))
	for b in state.buildings:
		var c: Color = state.player(b.owner).color
		var s := maxf(4.0, b.footprint * scale_m * 1.4)
		draw_rect(Rect2(_to_mini(b.pos) - Vector2(s, s) * 0.5 - Vector2.ONE, Vector2(s, s) + Vector2(2, 2)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(_to_mini(b.pos) - Vector2(s, s) * 0.5, Vector2(s, s)), c.lightened(0.15) if b.complete else Color(c, 0.5))
	for u in state.units:
		var c: Color = state.player(u.owner).color
		if u.type == "worker":
			draw_rect(Rect2(_to_mini(u.pos) - Vector2(1.5, 1.5), Vector2(3, 3)), c.lightened(0.5))
		elif u.is_military():
			draw_circle(_to_mini(u.pos), 3.4, Color(0, 0, 0, 0.8))
			draw_circle(_to_mini(u.pos), 2.4, c.lightened(0.1))
	var corners: Array = ctl.view_corners()
	if corners.size() == 4:
		var pts := PackedVector2Array()
		for c: Vector2 in corners:
			pts.append(_to_mini(c).clamp(Vector2.ZERO, Vector2(SIZE, SIZE)))
		pts.append(pts[0])
		draw_polyline(pts, Color(1, 1, 1, 0.9), 2.0)
