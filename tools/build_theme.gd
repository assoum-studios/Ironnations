extends SceneTree
## Regenerates res://assets/ui/iron_theme.tres from scripts/ui/iron_theme.gd.
## Run: godot --headless --path . -s tools/build_theme.gd

func _init() -> void:
	var t: Theme = IronTheme.build()
	DirAccess.make_dir_recursive_absolute("res://assets/ui")
	var err := ResourceSaver.save(t, "res://assets/ui/iron_theme.tres")
	print("Theme saved: ", error_string(err))
	quit(0 if err == OK else 1)
