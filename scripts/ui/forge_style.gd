class_name ForgeStyle
extends RefCounted
## The Iron Nations HUD skin: dark hammered iron with forged gold trim.
## Frames and icons live in assets/look/ui (made by tools/look/ui_frames.py and ui_render.py).

const DIR := "res://assets/look/ui/"
const ICON_MAP := {"cancel": "close", "hammer": "build", "idle": "worker", "advance": "age", "research": "insight", "market": "coin", "rally": "crown", "confirm": "crown", "demolish": "build", "release": "army"}


static func box(name: String, slice: float, h := 16.0, v := 12.0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(DIR + name + ".png")
	sb.set_texture_margin_all(slice)
	sb.content_margin_left = h
	sb.content_margin_right = h
	sb.content_margin_top = v
	sb.content_margin_bottom = v
	return sb


static func panel(h := 24.0, v := 20.0) -> StyleBoxTexture:
	return box("panel", 34, h, v)


static func icon(name: String) -> Texture2D:
	var n: String = ICON_MAP.get(name, name)
	if ResourceLoader.exists(DIR + "ic_" + n + ".png"):
		return load(DIR + "ic_" + n + ".png")
	return load("res://assets/ui/icons/" + name + ".png")


## The project theme with forged buttons and panels.
static func theme() -> Theme:
	var t: Theme = (load("res://assets/ui/iron_theme.tres") as Theme).duplicate(true)
	for pair: Array in [["Button", "button"], ["PrimaryButton", "button_on"], ["BadgeButton", "button_on"]]:
		t.set_stylebox("normal", pair[0], box(pair[1], 20, 18, 10))
		t.set_stylebox("hover", pair[0], box(pair[1], 20, 18, 10))
		t.set_stylebox("pressed", pair[0], box("button_down", 20, 18, 10))
		t.set_stylebox("disabled", pair[0], box("button_off", 20, 18, 10))
	t.set_stylebox("panel", "PanelContainer", panel())
	t.set_stylebox("panel", "Panel", panel())
	return t
