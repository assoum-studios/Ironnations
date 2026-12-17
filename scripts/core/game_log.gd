extends Node
## Ring buffer of recent log lines, used by Report Bug (brief 21.4).

const MAX_LINES := 400

var lines: PackedStringArray = []


func info(msg: String) -> void:
	_add("INFO", msg)


func warn(msg: String) -> void:
	_add("WARN", msg)
	push_warning(msg)


func _add(level: String, msg: String) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var line := "[%8.2f] %s %s" % [t, level, msg]
	lines.append(line)
	if lines.size() > MAX_LINES:
		lines = lines.slice(lines.size() - MAX_LINES)
	if OS.is_debug_build():
		print(line)


func recent_text() -> String:
	return "\n".join(lines)
