class_name Sfx
extends Node
## Match sound effects (code-made, tools/make_sfx.py). A small pool of players; battle
## sounds fade with distance from the camera focus and are rate-limited so a big fight
## stays a texture, not a wall of noise.

const DIR := "res://assets/audio/sfx/"
const POOL := 12
const MIN_GAP := {"clash": 0.07, "bow": 0.09, "musket": 0.06, "cannon": 0.2, "hit": 0.05, "fall": 0.12, "collapse": 0.5}
const HEAR_M := 70.0             # battle sounds are silent beyond this from the camera focus

static var _inst: Sfx

var focus_fn: Callable           # -> Vector2 camera focus on the ground
var _players: Array[AudioStreamPlayer] = []
var _streams := {}
var _last := {}
var _next := 0


func _ready() -> void:
	_inst = self
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		add_child(p)
		_players.append(p)


func _exit_tree() -> void:
	if _inst == self:
		_inst = null


static func play(name: String, volume_db := 0.0, pitch_var := 0.05) -> void:
	if _inst != null:
		_inst._play(name, volume_db, pitch_var)


## A sound at a map position: quieter with distance, skipped when far away.
static func play_at(name: String, pos: Vector2, volume_db := 0.0) -> void:
	if _inst == null or not _inst.focus_fn.is_valid():
		return
	var d: float = (_inst.focus_fn.call() as Vector2).distance_to(pos)
	if d > HEAR_M:
		return
	_inst._play(name, volume_db - 14.0 * (d / HEAR_M), 0.08)


func _play(name: String, volume_db: float, pitch_var: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var key := name.trim_suffix("_0").trim_suffix("_1")
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(key, -9.0)) < float(MIN_GAP.get(key, 0.03)):
		return
	_last[key] = now
	var file := name
	if name == "clash":
		file = "clash_%d" % (randi() % 2)
	if not _streams.has(file):
		var path := DIR + file + ".wav"
		_streams[file] = load(path) if ResourceLoader.exists(path) else null
	if _streams[file] == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = _streams[file]
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()
