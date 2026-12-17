extends Node
## Player settings (brief 16.6), stored in user://settings.cfg.

signal changed(key: String)

const PATH := "user://settings.cfg"
const QUALITY_LOW := 0
const QUALITY_MEDIUM := 1
const QUALITY_HIGH := 2

var values := {
	"graphics_quality": -1,  # -1 = not chosen yet: auto-detect on first launch
	"music_volume": 0.8,
	"sound_volume": 0.9,
	"hints": true,
	"camera_speed": 1.0,
	"haptics": true,
	"dev_options": false,
	"show_fps": false,
	"first_launch_done": false,
	"tutorial_requested": false,
}


func _ready() -> void:
	load_settings()
	if int(values.graphics_quality) < 0:
		values.graphics_quality = detect_quality()
		save_settings()
	apply_audio()


func get_value(key: String) -> Variant:
	return values.get(key)


func set_value(key: String, v: Variant) -> void:
	values[key] = v
	save_settings()
	if key.ends_with("_volume"):
		apply_audio()
	changed.emit(key)


func quality() -> int:
	return int(values.graphics_quality)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in values.keys():
		values[k] = cfg.get_value("settings", k, values[k])


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in values.keys():
		cfg.set_value("settings", k, values[k])
	cfg.save(PATH)


## Picks Low on weak phones (brief 16.6): few CPU cores or a known low-end GPU family.
static func detect_quality() -> int:
	if DisplayServer.get_name() == "headless":
		return QUALITY_MEDIUM
	var cores := OS.get_processor_count()
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	var weak_gpu := false
	for tag in ["mali-g52", "mali-g51", "mali-g31", "mali-t", "adreno (tm) 5", "adreno (tm) 4", "adreno (tm) 610", "adreno (tm) 506", "powervr ge8"]:
		if adapter.contains(tag):
			weak_gpu = true
	if cores <= 4 or weak_gpu:
		return QUALITY_LOW
	if OS.has_feature("mobile"):
		return QUALITY_MEDIUM
	return QUALITY_HIGH


func apply_audio() -> void:
	_set_bus_volume("Music", float(values.music_volume))
	_set_bus_volume("SFX", float(values.sound_volume))


static func _set_bus_volume(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(idx, linear <= 0.001)


## Light vibration (brief 18): building placed, age advanced, captured, attacked.
func haptic(strength_ms: int = 40) -> void:
	if bool(values.haptics) and OS.has_feature("mobile"):
		Input.vibrate_handheld(strength_ms)
