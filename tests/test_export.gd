extends TestCase
## Android export preset (brief 2, 22 milestone 1). Signing comes from the
## GODOT_ANDROID_KEYSTORE_* environment variables in CI, never from this file.

var _cfg := ConfigFile.new()


func _opt(key: String) -> Variant:
	return _cfg.get_value("preset.0.options", key, null)


func test_android_preset() -> void:
	eq(_cfg.load("res://export_presets.cfg"), OK, "export_presets.cfg parses")
	eq(_cfg.get_value("preset.0", "platform", ""), "Android", "platform")
	eq(_opt("package/unique_name"), "com.assoumstudios.ironnations", "package name")
	eq(_opt("gradle_build/use_gradle_build"), true, "gradle build")
	eq(_opt("gradle_build/min_sdk"), "26", "min SDK")
	eq(_opt("gradle_build/target_sdk"), "36", "target SDK")
	eq(_opt("architectures/arm64-v8a"), true, "arm64")
	eq(_opt("architectures/armeabi-v7a"), true, "armv7")
	eq(_opt("permissions/vibrate"), true, "vibrate permission")
	eq(_opt("permissions/internet"), false, "no internet permission")
	eq(_opt("user_data_backup/allow"), true, "auto-backup")
	eq(_opt("version/name"), ProjectSettings.get_setting("application/config/version"), "version name matches project")
	for k in ["keystore/release", "keystore/release_user", "keystore/release_password",
			"keystore/debug_password"]:
		eq(_opt(k), "", k + " empty (secrets only via CI env)")
	for k in ["launcher_icons/main_192x192", "launcher_icons/adaptive_foreground_432x432",
			"launcher_icons/adaptive_background_432x432", "launcher_icons/adaptive_monochrome_432x432"]:
		check(ResourceLoader.exists(_opt(k)), k + " exists")
	check(String(_cfg.get_value("preset.0", "include_filter", "")).contains("data/*.json"), "data JSON exported")
