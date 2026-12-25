class_name RTSCamera
extends Node3D
## Strategy camera (brief 15.1): fixed ~45° pitch. The player can turn it around
## the focus point (yaw) with a two-finger twist or the compass (owner's note, M4).
## The node's position is the ground focus point; the Camera3D child sits
## behind and above it at `distance` along the fixed pitch.

signal moved

@export var pitch_deg: float = 48.0
@export var fov_deg: float = 38.0
@export var zoom_min: float = 22.0
@export var zoom_max: float = 85.0
@export var distance: float = 46.0
@export var speed: float = 1.0

var bounds := Rect2(-128, -128, 256, 256)   # ground XZ rect the focus may move in
var camera: Camera3D
var _height_fn: Callable


func _ready() -> void:
	var b: Dictionary = DataDB.balance().camera
	pitch_deg = float(b.pitch_deg)
	fov_deg = float(b.fov_deg)
	zoom_min = float(b.zoom_min_m)
	zoom_max = float(b.zoom_max_m)
	distance = float(b.zoom_default_m)
	speed = float(Settings.get_value("camera_speed"))
	Settings.changed.connect(_on_setting)
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = fov_deg
	camera.near = 0.5
	camera.far = 600.0
	add_child(camera)
	camera.make_current()
	_update_camera()


func _on_setting(key: String) -> void:
	if key == "camera_speed":
		speed = float(Settings.get_value("camera_speed"))


## Optional ground-height callback so the focus follows hills.
func set_height_source(fn: Callable) -> void:
	_height_fn = fn
	_update_camera()


func set_bounds(rect: Rect2) -> void:
	bounds = rect
	focus_on(Vector2(position.x, position.z))


func focus_on(xz: Vector2) -> void:
	var c := clamp_focus(xz)
	position.x = c.x
	position.z = c.y
	_update_camera()


func clamp_focus(xz: Vector2) -> Vector2:
	return Vector2(clampf(xz.x, bounds.position.x, bounds.end.x), clampf(xz.y, bounds.position.y, bounds.end.y))


## Pan so the ground point under `from_screen` ends under `to_screen`.
func pan_screen(from_screen: Vector2, to_screen: Vector2) -> void:
	var a: Variant = screen_to_ground(from_screen)
	var b: Variant = screen_to_ground(to_screen)
	if a == null or b == null:
		return
	var delta: Vector3 = (a - b) * speed
	focus_on(Vector2(position.x + delta.x, position.z + delta.z))
	moved.emit()


func zoom_by(factor: float) -> void:
	set_distance(distance / maxf(factor, 0.01))


func set_distance(d: float) -> void:
	distance = clampf(d, zoom_min, zoom_max)
	_update_camera()
	moved.emit()


## Turns the view around the focus point (radians).
func rotate_by(angle: float) -> void:
	set_yaw(rotation.y + angle)


func set_yaw(yaw: float) -> void:
	rotation.y = wrapf(yaw, -PI, PI)
	moved.emit()


func _update_camera() -> void:
	if camera == null:
		return
	var ground_y := 0.0
	if _height_fn.is_valid():
		ground_y = float(_height_fn.call(Vector2(position.x, position.z)))
	position.y = ground_y
	var pitch := deg_to_rad(pitch_deg)
	camera.position = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	camera.rotation = Vector3(-pitch, 0.0, 0.0)


## Ray from the camera through a screen point, intersected with the ground
## plane at the focus height. Returns null if the ray misses.
func screen_to_ground(screen: Vector2) -> Variant:
	if camera == null:
		return null
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var plane := Plane(Vector3.UP, position.y)
	return plane.intersects_ray(origin, dir)
