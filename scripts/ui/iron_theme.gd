class_name IronTheme
extends RefCounted
## Builds the game's UI theme (brief 4.2: "modern clean with classic accents").
## Saved to res://assets/ui/iron_theme.tres by tools/build_theme.gd and set as
## the project's custom theme.

const SLATE := Color("#1B1F27")
const GOLD := Color("#C9A24A")
const BRONZE := Color("#A86B32")
const MOLTEN := Color("#F28C28")
const PARCHMENT := Color("#F3E9D2")
const NAVY := Color("#0E1220")
const PANEL_ALPHA := 0.88


static func font(file: String, weight: int) -> FontVariation:
	var base: FontFile = load(file)
	var fv := FontVariation.new()
	fv.base_font = base
	var ts := TextServerManager.get_primary_interface()
	fv.variation_opentype = {ts.name_to_tag("wght"): weight}
	return fv


static func title_font() -> FontVariation:
	return font("res://assets/fonts/Cinzel-Variable.ttf", 900)


static func body_font() -> FontVariation:
	return font("res://assets/fonts/Oswald-Variable.ttf", 700)


static func semibold_font() -> FontVariation:
	return font("res://assets/fonts/Oswald-Variable.ttf", 600)


static func box(bg: Color, border: Color, border_w: int, radius: int, margin_h: float = 24.0, margin_v: float = 12.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	return sb


static func build() -> Theme:
	var t := Theme.new()
	var body := body_font()
	var title := title_font()
	t.default_font = body
	t.default_font_size = 34

	# Labels
	t.set_color("font_color", "Label", PARCHMENT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.75))
	t.set_constant("outline_size", "Label", 4)

	# Title label variation (Cinzel Black).
	t.add_type("TitleLabel")
	t.set_type_variation("TitleLabel", "Label")
	t.set_font("font", "TitleLabel", title)
	t.set_font_size("font_size", "TitleLabel", 76)
	t.set_color("font_color", "TitleLabel", Color("#F6E7C1"))
	t.set_color("font_outline_color", "TitleLabel", Color("#2a1a0c"))
	t.set_constant("outline_size", "TitleLabel", 10)

	# Secondary buttons: dark slate with gold trim.
	var normal := box(Color(SLATE, 0.92), GOLD, 3, 10, 32, 14)
	var hover := box(Color(SLATE.lightened(0.08), 0.95), GOLD.lightened(0.2), 3, 10, 32, 14)
	var pressed := box(Color(SLATE.darkened(0.25), 0.95), BRONZE, 3, 10, 32, 14)
	var disabled := box(Color(SLATE, 0.6), Color(GOLD, 0.4), 3, 10, 32, 14)
	for style in [["normal", normal], ["hover", hover], ["pressed", pressed], ["disabled", disabled], ["focus", StyleBoxEmpty.new()]]:
		t.set_stylebox(style[0], "Button", style[1])
	t.set_color("font_color", "Button", PARCHMENT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", GOLD.lightened(0.3))
	t.set_color("font_disabled_color", "Button", Color(PARCHMENT, 0.45))
	t.set_color("font_outline_color", "Button", Color(0, 0, 0, 0.7))
	t.set_constant("outline_size", "Button", 4)
	t.set_font_size("font_size", "Button", 38)

	# Primary buttons: molten orange / gold.
	t.add_type("PrimaryButton")
	t.set_type_variation("PrimaryButton", "Button")
	var p_normal := box(Color("#C9651C"), Color("#F5C26B"), 3, 10, 32, 14)
	p_normal.bg_color = MOLTEN.darkened(0.12)
	var p_hover := box(MOLTEN, Color("#FFD98A"), 3, 10, 32, 14)
	var p_pressed := box(MOLTEN.darkened(0.3), GOLD, 3, 10, 32, 14)
	t.set_stylebox("normal", "PrimaryButton", p_normal)
	t.set_stylebox("hover", "PrimaryButton", p_hover)
	t.set_stylebox("pressed", "PrimaryButton", p_pressed)
	t.set_color("font_color", "PrimaryButton", Color("#FFF6E2"))
	t.set_color("font_outline_color", "PrimaryButton", Color("#4a2005"))

	# Panels.
	var panel := box(Color(SLATE, PANEL_ALPHA), GOLD, 2, 12, 24, 20)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("panel", "PanelContainer", panel)

	# Small gold badge (e.g. "Unlock" on the main menu).
	t.add_type("BadgeButton")
	t.set_type_variation("BadgeButton", "Button")
	var badge := box(Color("#3a2a10", 0.92), Color("#E8C45A"), 3, 20, 20, 6)
	t.set_stylebox("normal", "BadgeButton", badge)
	t.set_stylebox("hover", "BadgeButton", box(Color("#4a3614", 0.95), Color("#FFE08A"), 3, 20, 20, 6))
	t.set_stylebox("pressed", "BadgeButton", box(Color("#2a1e0a", 0.95), GOLD, 3, 20, 20, 6))
	t.set_color("font_color", "BadgeButton", Color("#F5D57A"))
	t.set_font_size("font_size", "BadgeButton", 28)
	return t
