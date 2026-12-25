class_name MatchHUD
extends Control
## In-match HUD (brief 15, reference shots 03/04): resource bar with income
## caps, population, age and speed; minimap; idle-worker button; selection
## panel with command cards (build menu, training queue, Archive researches,
## Bazaar trading, demolish); placement confirm buttons; toasts and the age-up
## banner. Talks to the match controller (world.gd) for selection and orders.

const ICONS := "res://assets/ui/icons/"
const BUILD_ORDER := ["settlement", "field", "sawpit", "mineshaft", "archive", "mill", "timber_yard", "forge", "bazaar", "scholar_hall"]
const MILITARY_ORDER := ["garrison", "paddock", "engine_works", "lookout", "wall", "bastion", "shrine"]
const AGE_IDS := ["dawn", "bronze", "crowns", "powder", "steam"]
const STANCES := [["aggressive", "Aggressive"], ["defensive", "Defensive"], ["hold", "Hold"]]
const CARD := Vector2(142, 168)

var ctl: Node            # world.gd (MatchController)
var state: GameState
var pid := 0

var _chips: Dictionary = {}           # res -> {root, label, bar, fill, glow}
var _pop_label: Label
var _age_label: Label
var _age_bar: ColorRect
var _speed_btn: Button
var _pause_btn: Button
var _panel: PanelContainer
var _portrait: TextureRect
var _portrait_frame: PanelContainer
var _sel_name: Label
var _sel_info: Label
var _hp_bar: ProgressBar
var _cards: HBoxContainer
var _queue_row: HBoxContainer
var _idle_btn: Button
var _idle_label: Label
var _toast: Label
var _toast_tw: Tween
var _banner: Label
var _tooltip: PanelContainer
var _tooltip_label: Label
var _place_ok: Button
var _place_no: Button
var _place_reason: Label
var _place_hint: Label
var _minimap: Minimap
var _market: PanelContainer
var _market_rows: VBoxContainer
var _confirm: PanelContainer
var _confirm_label: Label
var _confirm_action: Callable
var _mode := ""                       # "", "build"
var _sig := ""                        # last rebuilt panel signature
var _thumbs: Dictionary = {}          # type -> SubViewport
var _thumb_root: Node
var _refresh_t := 0.0
var _compass: Button
var _needle: TextureRect
var _compass_moved := 0.0
var _hold_t := [0, 0, 0]
var _group_btns: Array = []
var _army_btn: Button
var _army_label: Label
var _select_btn: Button
var _close_btn: Button
var _army_row: HBoxContainer
var _alert: PanelContainer
var _alert_flag: ColorRect
var _alert_who: Label
var _alert_what: Label
var _alert_pos := Vector2.ZERO
var _alert_t := 0.0
var _alert_seen := {}
var _watch_t := 0.0


func setup(controller: Node, s: GameState, local_pid: int) -> void:
	ctl = controller
	state = s
	pid = local_pid
	name = "HUD"
	UIUtil.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = ForgeStyle.theme()
	_thumb_root = Node.new()
	_thumb_root.name = "Thumbs"
	add_child(_thumb_root)
	_build_top_bar()
	_build_selection_panel()
	_build_minimap()
	_build_side_column()
	_build_alert()
	_build_placement_ui()
	_build_market()
	_build_confirm()
	_build_toast_and_banner()
	state.notice.connect(func(p: int, text: String) -> void:
		if p == pid:
			toast(text))
	state.age_advanced.connect(_on_age_advanced)
	state.research_finished.connect(func(p: int, rid: String, _bid: int) -> void:
		if p == pid and rid != "advance":
			toast("Research complete: %s" % DataDB.research(rid).get("name", rid), IronTheme.GOLD))
	state.building_completed.connect(func(b: SimBuilding) -> void:
		if b.owner == pid:
			toast("%s complete" % _bname(b), Color("#b8f0a0")))
	state.building_captured.connect(func(b: SimBuilding, old: int) -> void:
		if b.type != "settlement":
			return
		if b.owner == pid:
			toast("You captured %s!" % b.name, IronTheme.GOLD)
		elif old == pid:
			toast("%s was captured by %s!" % [b.name, _nation_name(b.owner)], Color("#ff9c84")))
	state.player_defeated.connect(func(p: int) -> void:
		if p != pid:
			toast("%s has been defeated" % _nation_name(p), state.player(p).color.lightened(0.3)))
	state.match_over.connect(_on_match_over)
	_build_hold_label()


# --- Helpers -------------------------------------------------------------------

static func icon(icon_name: String) -> Texture2D:
	return ForgeStyle.icon(icon_name)


func _nation_name(p: int) -> String:
	return String(DataDB.nation(state.player(p).nation).get("name", state.player(p).nation))


func _bname(b: SimBuilding) -> String:
	if b.type == "monument" and b.variant != "":
		return String(DataDB.monument(b.variant).get("name", "Monument"))
	return String(DataDB.building(b.type).name)


func _label(text: String, size: int, color: Color = IronTheme.PARCHMENT, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if title:
		l.add_theme_font_override("font", IronTheme.title_font())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel_box(_alpha := 0.9) -> StyleBox:
	return ForgeStyle.panel()


func _icon_button(icon_name: String, size: float = 96.0) -> Button:
	var b := Button.new()
	b.icon = icon(icon_name)
	b.expand_icon = true
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_constant_override("icon_max_width", int(size * 0.8))
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for st: String in ["normal", "hover", "pressed", "disabled"]:
		var sb := (theme.get_stylebox(st, "Button") as StyleBox).duplicate()
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		b.add_theme_stylebox_override(st, sb)
	return b


func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k: String in ["harvest", "lumber", "coin", "ore", "insight"]:
		if int(cost.get(k, 0)) > 0:
			parts.append("%d %s" % [int(cost[k]), _short(k)])
	return " ".join(parts) if not parts.is_empty() else "Free"


static func _short(res: String) -> String:
	return {"harvest": "H", "lumber": "L", "coin": "C", "ore": "O", "insight": "I"}.get(res, res)


# --- Top bar -------------------------------------------------------------------

func _build_top_bar() -> void:
	var m := UIUtil.safe_margins(self)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", ForgeStyle.box("bar", 26, 26, 6))
	bar.anchor_right = 1.0
	bar.offset_left = 22 + m.x
	bar.offset_right = -246 - m.z
	bar.offset_top = 12
	bar.offset_bottom = 100
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	bar.add_child(row)
	for res: String in ["harvest", "lumber", "coin", "ore", "insight"]:
		row.add_child(_make_chip(res))
		row.add_child(_vsep())
	var pop := HBoxContainer.new()
	pop.add_theme_constant_override("separation", 8)
	pop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pop.alignment = BoxContainer.ALIGNMENT_CENTER
	pop.add_child(_pic(icon("pop"), 66))
	_pop_label = _label("0/0", 36)
	pop.add_child(_pop_label)
	row.add_child(pop)
	row.add_child(_vsep())
	var age_row := HBoxContainer.new()
	age_row.add_theme_constant_override("separation", 10)
	age_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	age_row.alignment = BoxContainer.ALIGNMENT_CENTER
	age_row.add_child(_pic(icon("age"), 76))
	var age_box := VBoxContainer.new()
	age_box.alignment = BoxContainer.ALIGNMENT_CENTER
	age_box.add_theme_constant_override("separation", 2)
	_age_label = _label("Age of Dawn", 33, Color("#F6DFA6"), true)
	_age_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	age_box.add_child(_age_label)
	var age_track := ColorRect.new()
	age_track.color = Color(0, 0, 0, 0.5)
	age_track.custom_minimum_size = Vector2(300, 8)
	age_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_age_bar = ColorRect.new()
	_age_bar.color = IronTheme.GOLD
	_age_bar.size = Vector2(0, 8)
	_age_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	age_track.add_child(_age_bar)
	age_box.add_child(age_track)
	age_row.add_child(age_box)
	row.add_child(age_row)
	_pause_btn = _icon_button("pause", 98)
	_place_right(_pause_btn, 132 + m.z, 8)
	_pause_btn.pressed.connect(func() -> void: ctl.toggle_pause())
	_speed_btn = Button.new()
	_speed_btn.text = "1×"
	_speed_btn.custom_minimum_size = Vector2(98, 98)
	_speed_btn.focus_mode = Control.FOCUS_NONE
	_speed_btn.add_theme_font_size_override("font_size", 42)
	_place_right(_speed_btn, 24 + m.z, 8)
	_speed_btn.pressed.connect(func() -> void: ctl.cycle_speed())
	# tooltip under a chip
	_tooltip = PanelContainer.new()
	_tooltip.visible = false
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_label = _label("", 30)
	_tooltip.add_child(_tooltip_label)
	add_child(_tooltip)


func _pic(tex: Texture2D, size: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(size, size)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## Pins a control to the right screen edge.
func _place_right(c: Control, right: float, top: float) -> void:
	var w := c.custom_minimum_size
	c.anchor_left = 1.0
	c.anchor_right = 1.0
	c.offset_left = -right - w.x
	c.offset_right = -right
	c.offset_top = top
	c.offset_bottom = top + w.y
	add_child(c)


func _vsep() -> Control:
	var s := ColorRect.new()
	s.color = Color(IronTheme.GOLD, 0.55)
	s.custom_minimum_size = Vector2(2, 44)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


func _make_chip(res: String) -> Control:
	var root := Button.new()
	root.flat = true
	root.focus_mode = Control.FOCUS_NONE
	root.custom_minimum_size = Vector2(272, 74)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(hb)
	var ic := TextureRect.new()
	ic.texture = icon(res)
	ic.custom_minimum_size = Vector2(72, 72)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(line)
	var nm := _label(String(DataDB.resource(res).name), 30, Color("#e9dcc0"))
	nm.add_theme_font_override("font", IronTheme.semibold_font())
	line.add_child(nm)
	var l := _label("0", 36, Color("#fff6e0"))
	line.add_child(l)
	var track := ColorRect.new()
	track.color = Color(0, 0, 0, 0.55)
	track.custom_minimum_size = Vector2(160, 6)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := ColorRect.new()
	fill.color = Color("#7fc35a")
	fill.size = Vector2(0, 6)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(fill)
	vb.add_child(track)
	root.pressed.connect(_show_chip_tip.bind(res, root))
	_chips[res] = {"root": root, "label": l, "fill": fill, "track": track, "icon": ic}
	return root


func _show_chip_tip(res: String, at: Control) -> void:
	var p := state.player(pid)
	var unlock := int(DataDB.resource(res).unlock_age)
	var text := ""
	if unlock > p.age:
		text = "%s unlocks in %s" % [DataDB.resource(res).name, DataDB.age(unlock).name]
	else:
		var inc := float(p.income.get(res, 0.0))
		var cap := state.cap(pid, res)
		var who := ""
		match res:
			"harvest", "lumber", "ore":
				who = " · %d workers" % int(p.gatherers.get(res, 0))
			"coin":
				who = " · Settlement taxes and trade"
			"insight":
				who = " · from Scholars"
		text = "%s  +%d/min of %d cap%s" % [DataDB.resource(res).name, int(inc), int(cap), who]
		if cap > 0.0 and inc >= cap - 0.5:
			text += "\nAt cap: more workers will not help. Research or a boost building raises it."
	_tooltip_label.text = text
	_tooltip.visible = true
	_tooltip.reset_size()
	_tooltip.position = Vector2(at.global_position.x, 124)
	get_tree().create_timer(3.5).timeout.connect(func() -> void:
		if _tooltip_label.text == text:
			_tooltip.visible = false)


func _update_top_bar() -> void:
	var p := state.player(pid)
	for res: String in _chips:
		var c: Dictionary = _chips[res]
		var unlocked := int(DataDB.resource(res).unlock_age) <= p.age
		(c.root as Control).modulate = Color(1, 1, 1, 1.0 if unlocked else 0.38)
		(c.label as Label).text = str(int(float(p.stock.get(res, 0.0)))) if unlocked else "—"
		var cap := state.cap(pid, res)
		var inc := float(p.income.get(res, 0.0))
		var f := clampf(inc / cap, 0.0, 1.0) if cap > 0.0 else 0.0
		var fill: ColorRect = c.fill
		fill.size = Vector2(160.0 * f, 6)
		var at_cap := unlocked and cap > 0.0 and inc >= cap - 0.5
		fill.color = Color("#ff9a2e").lerp(Color("#ffd27a"), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)) if at_cap else Color("#7fc35a")
	var used := state.pop_used(pid)
	var capp := state.pop_cap(pid)
	_pop_label.text = "%d/%d" % [used, capp]
	_pop_label.add_theme_color_override("font_color", Color("#ff8a6a") if used >= capp else IronTheme.PARCHMENT)
	_age_label.text = DataDB.age(p.age).name
	var adv := 0.0
	if p.advancing:
		for b in state.buildings_of(pid, "archive"):
			if b.research.get("advance", false):
				adv = 1.0 - float(b.research.t_left) / float(b.research.total)
	_age_bar.size = Vector2(300.0 * adv, 8)
	_age_bar.get_parent().visible = p.advancing
	_speed_btn.text = "%d×" % int(ctl.speed)
	_pause_btn.icon = icon("play" if ctl.paused else "pause")


# --- Minimap & idle workers ------------------------------------------------------

func _build_minimap() -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", ForgeStyle.box("minimap", 28, 14, 14))
	frame.anchor_top = 1.0
	frame.anchor_bottom = 1.0
	frame.offset_left = 24 + UIUtil.safe_margins(self).x
	frame.offset_top = -346
	frame.offset_right = frame.offset_left + 328
	frame.offset_bottom = -18
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(frame)
	_minimap = Minimap.new()
	_minimap.setup(ctl, state, pid)
	frame.add_child(_minimap)


## Right edge: compass, army groups, all soldiers, idle worker, box select.
func _build_side_column() -> void:
	var m := UIUtil.safe_margins(self)
	var size := 98.0
	var y := 124.0
	_compass = _icon_button("compass", size)
	_compass.icon = null
	var needle := _pic(icon("compass"), size - 18)
	needle.position = Vector2(9, 9)
	needle.size = Vector2(size - 18, size - 18)
	needle.pivot_offset = needle.size * 0.5
	_compass.add_child(needle)
	_needle = needle
	_place_right(_compass, 24 + m.z, y)
	_compass.gui_input.connect(_on_compass_input)
	y += size + 10
	for i in 3:
		var g := Button.new()
		g.text = str(i + 1)
		g.focus_mode = Control.FOCUS_NONE
		g.custom_minimum_size = Vector2(size, size)
		g.add_theme_font_size_override("font_size", 46)
		_place_right(g, 24 + m.z, y)
		g.button_down.connect(func() -> void: _hold_t[i] = Time.get_ticks_msec())
		g.pressed.connect(func() -> void: ctl.use_group(i, Time.get_ticks_msec() - int(_hold_t[i]) > 600))
		var n := _label("", 24, Color("#f7cf6a"))
		n.position = Vector2(66, 60)
		g.add_child(n)
		_group_btns.append([g, n])
		y += size + 10
	_army_btn = _icon_button("army", size)
	_place_right(_army_btn, 24 + m.z, y)
	_army_btn.pressed.connect(func() -> void: ctl.select_all_soldiers())
	_army_label = _badge(_army_btn)
	_tag(_army_btn, "All soldiers")
	y += size + 10
	_idle_btn = _icon_button("worker", size)
	_place_right(_idle_btn, 24 + m.z, y)
	_idle_btn.pressed.connect(func() -> void: ctl.select_next_idle())
	_idle_label = _badge(_idle_btn)
	y += size + 10
	_select_btn = _icon_button("select", size)
	_place_right(_select_btn, 24 + m.z, y)
	_select_btn.pressed.connect(func() -> void: ctl.toggle_select_mode())


func _badge(b: Button) -> Label:
	var l := _label("0", 28, Color("#fff2cf"))
	l.position = Vector2(b.custom_minimum_size.x - 36, b.custom_minimum_size.y - 44)
	l.add_theme_constant_override("outline_size", 10)
	b.add_child(l)
	return l


## Small name plate to the left of a side button.
func _tag(b: Button, text: String) -> void:
	var l := _label(text, 25, Color("#f6dfa6"))
	l.add_theme_font_override("font", IronTheme.semibold_font())
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size = Vector2(180, 34)
	l.position = Vector2(-190, 32)
	b.add_child(l)


## Tap = face north again, drag = turn the view.
func _on_compass_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		if e.pressed:
			_compass_moved = 0.0
		elif _compass_moved < 12.0:
			var tw := create_tween()
			var from: float = ctl.cam.rotation.y
			tw.tween_method(func(f: float) -> void: ctl.cam.set_yaw(lerp_angle(from, 0.0, f)), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	elif e is InputEventScreenDrag or (e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_compass_moved += absf(e.relative.x) + absf(e.relative.y)
		ctl.cam.rotate_by((e.relative.x + e.relative.y) * 0.006)


# --- Attack alert ------------------------------------------------------------------

func _build_alert() -> void:
	_alert = PanelContainer.new()
	_alert.add_theme_stylebox_override("panel", ForgeStyle.box("alert", 28, 20, 10))
	_alert.position = Vector2(24 + UIUtil.safe_margins(self).x, 118)
	_alert.visible = false
	add_child(_alert)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_alert.add_child(row)
	row.add_child(_pic(icon("alert"), 66))
	_alert_flag = ColorRect.new()
	_alert_flag.custom_minimum_size = Vector2(16, 58)
	_alert_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_alert_flag)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -4)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(vb)
	_alert_who = _label("", 32, Color.WHITE)
	vb.add_child(_alert_who)
	_alert_what = _label("", 26, Color("#f3d9c4"))
	_alert_what.add_theme_font_override("font", IronTheme.semibold_font())
	vb.add_child(_alert_what)
	var show := Button.new()
	show.text = "Show"
	show.focus_mode = Control.FOCUS_NONE
	show.custom_minimum_size = Vector2(116, 66)
	show.add_theme_font_size_override("font_size", 30)
	show.pressed.connect(func() -> void:
		ctl.focus_camera(_alert_pos)
		_alert_t = minf(_alert_t, 1.0))
	row.add_child(show)


static func color_name(c: Color) -> String:
	for e: Dictionary in DataDB.raw.ui.player_colors:
		if Color(String(e.hex)).is_equal_approx(c):
			return String(e.name)
	return "Enemy"


## Looks for own units or buildings hit in the last second and names the attacker.
func _watch_attacks(dt: float) -> void:
	_alert_t -= dt
	_alert.visible = _alert_t > 0.0
	_alert.modulate.a = clampf(_alert_t * 2.0, 0.0, 1.0)
	_watch_t -= dt
	if _watch_t > 0.0:
		return
	_watch_t = 0.5
	for u in state.units_of(pid):
		if state.time_s - u.last_hit_s > 0.6:
			continue
		var foe := state.combat.nearest_enemy_unit(pid, u.pos, 18.0)
		if foe == null or state.time_s - float(_alert_seen.get(foe.owner, -99.0)) < 25.0:
			if foe != null:
				_alert_seen[foe.owner] = state.time_s
			continue
		_alert_seen[foe.owner] = state.time_s
		var p := state.player(foe.owner)
		var home := state.territory_settlement(u.pos)
		_alert_who.text = "%s · %s" % [color_name(p.color), String(DataDB.nation(p.nation).get("name", p.nation))]
		_alert_who.add_theme_color_override("font_color", p.color.lightened(0.45))
		_alert_what.text = "attacking %s" % (home.name if home != null and home.owner == pid else "your army")
		_alert_flag.color = p.color
		_alert_pos = u.pos
		_alert_t = 6.0
		_alert.reset_size()
		Sfx.play("horn", -3.0, 0.0)
		return


# --- Selection panel -------------------------------------------------------------

func _build_selection_panel() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _panel_box(0.9))
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -18
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	_panel.add_child(row)
	var pf := PanelContainer.new()
	pf.add_theme_stylebox_override("panel", ForgeStyle.box("portrait", 26, 12, 12))
	pf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pf)
	_portrait_frame = pf
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(146, 146)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pf.add_child(_portrait)
	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(330, 0)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 6)
	row.add_child(info)
	_sel_name = _label("", 40, Color("#F6E7C1"), true)
	info.add_child(_sel_name)
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(300, 20)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bg.set_corner_radius_all(4)
	bg.border_color = Color("#6b5023")
	bg.set_border_width_all(2)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color("#6cc24a")
	fg.set_corner_radius_all(6)
	_hp_bar.add_theme_stylebox_override("background", bg)
	_hp_bar.add_theme_stylebox_override("fill", fg)
	info.add_child(_hp_bar)
	_sel_info = _label("", 30)
	_sel_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_info.custom_minimum_size = Vector2(330, 0)
	info.add_child(_sel_info)
	_army_row = HBoxContainer.new()
	_army_row.add_theme_constant_override("separation", 10)
	info.add_child(_army_row)
	_queue_row = HBoxContainer.new()
	_queue_row.add_theme_constant_override("separation", 6)
	info.add_child(_queue_row)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 12)
	_cards.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(_vsep_tall())
	row.add_child(_cards)
	_panel.visible = false
	_close_btn = _icon_button("close", 72)
	_close_btn.visible = false
	_close_btn.pressed.connect(func() -> void: ctl.clear_selection())
	add_child(_close_btn)


func _vsep_tall() -> Control:
	var v := _vsep()
	v.custom_minimum_size = Vector2(2, 130)
	return v


func _card(title: String, tex: Texture2D, sub: String, enabled: bool, on_press: Callable, highlight := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = CARD if not _mode.begins_with("build") else Vector2(140, CARD.y)
	b.focus_mode = Control.FOCUS_NONE
	if highlight:
		b.theme_type_variation = &"PrimaryButton"
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_top = 10
	vb.offset_bottom = -6
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(vb)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = Vector2(0, 98)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(tr)
	var t := _label(title, 27, Color("#fbeecb"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", IronTheme.semibold_font())
	t.clip_text = true
	vb.add_child(t)
	if sub != "":
		var sc := Color("#ffd98a") if enabled else Color("#ff9c84")
		if sub.begins_with("Done"):
			sc = Color("#9be27a")
		var s := _label(sub, 20, sc)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.clip_text = true
		vb.add_child(s)
	if not enabled:
		tr.modulate = Color(0.55, 0.55, 0.55, 0.9)
	b.pressed.connect(func() -> void:
		_press_fx(b)
		Sfx.play("ui_click", -4.0)
		on_press.call())
	return b


func _press_fx(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := create_tween()
	tw.tween_property(c, "scale", Vector2(0.92, 0.92), 0.05)
	tw.tween_property(c, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK)


## Called every frame: rebuilds the cards only when the selection's state changes.
func _update_selection(force := false) -> void:
	var units: Array[int] = ctl.selected_units()
	var bid: int = ctl.selected_building()
	var b := state.get_building(bid) if bid >= 0 else null
	var p := state.player(pid)
	var sig := ""
	if b != null:
		sig = _join(["b", b.id, b.complete, _mode, p.age, b.queue.size(), b.research.get("id", ""), p.researches_done.size(), p.advancing, _afford_sig(b), b.workers.size(), state.free_slots(b), state.garrisoned_in(b.id).size()])
	elif not units.is_empty():
		sig = _join(["u", units.size(), _mode, p.age, _afford_sig(null), _army_sig(units)])
	_panel.visible = sig != ""
	if sig == "":
		_mode = ""
		_sig = ""
		return
	_army_row.visible = b == null
	_update_selection_text(units, b)
	if sig == _sig and not force:
		return
	_sig = sig
	for c in _cards.get_children():
		c.queue_free()
	for c in _queue_row.get_children():
		c.queue_free()
	if b != null:
		_building_cards(b)
	else:
		_worker_cards(units)


static func _join(parts: Array) -> String:
	var s := ""
	for x: Variant in parts:
		s += str(x) + "|"
	return s


func _afford_sig(b: SimBuilding) -> String:
	# which cards are affordable, so they re-colour as stock changes
	var s := ""
	if _mode == "build_mon":
		for m: Dictionary in DataDB.monuments():
			s += state.expansion.monument_state(pid, String(m.id)).left(1) + ("1" if state.expansion.monument_error(pid, String(m.id)) == "" else "0")
		return s
	if b == null or _mode.begins_with("build"):
		for t: String in (MILITARY_ORDER if _mode == "build_mil" else BUILD_ORDER):
			s += "1" if _build_lock(t) == "" else "0"
	elif b.type == "archive":
		for r in DataDB.researches_for_age(state.player(pid).age):
			s += "1" if state.research_error(b.id, r.id) == "" else "0"
		s += "1" if state.advance_error(b.id) == "" else "0"
	else:
		for u: String in DataDB.building(b.type).get("trains", []):
			s += "1" if state.train_error(b.id, u) == "" else "0"
		if b.type == "bazaar":
			s += "%d/%d%s" % [state.expansion.cart_count(pid), state.expansion.cart_limit(pid), state.train_error(b.id, "trade_cart")]
	return s


## Military part of a unit selection: count and shared stance.
func _army_sig(units: Array[int]) -> String:
	var mil := 0
	var st := ""
	for id in units:
		var u := state.get_unit(id)
		if u != null and u.type != "worker":
			mil += 1
			st = u.stance if st == "" or st == u.stance else "mixed"
	return "%d:%s" % [mil, st]


## Display name of a trainable unit at the player's age.
func unit_title(unit_id: String) -> String:
	var line := DataDB.unit_line(unit_id)
	if not line.is_empty() and state.combat != null and line.names[mini(state.player(pid).age, line.names.size() - 1)] != null:
		return String(state.combat.unit_stats(pid, unit_id).name)
	if not line.is_empty():
		var a := state.player(pid).age
		for i in range(mini(a, line.names.size() - 1), -1, -1):
			if line.names[i] != null:
				return String(line.names[i])
		for n: Variant in line.names:
			if n != null:
				return String(n)
		return String(line.name)
	return String(DataDB.support_unit(unit_id).get("name", unit_id.capitalize()))


## Portrait for any unit type.
func unit_portrait(unit_id: String) -> Texture2D:
	return unit_thumb(unit_id)


## Bust of the real 3D model in the player's colours (no painted portraits).
func unit_thumb(unit_id: String) -> Texture2D:
	var body: String = UnitModels.BODY.get(unit_id, "swordsman")
	var key := "u_" + body
	if _thumbs.has(key):
		return (_thumbs[key] as SubViewport).get_texture()
	var vp := SubViewport.new()
	vp.size = Vector2i(224, 224)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_thumb_root.add_child(vp)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = UnitModels.mesh(body, false)
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D())
	mm.set_instance_custom_data(0, UnitModels.custom(body, "idle", 0.0, pid))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	vp.add_child(mi)
	var big := body.begins_with("cav") or body == "general"
	var cat := body == "catapult"
	var look := Vector3(0, 2.10, 0.35) if big else (Vector3(0, 1.0, 0) if cat else Vector3(0, 1.50, 0))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.75 if big else (3.6 if cat else 1.02)
	cam.look_at_from_position(look + Vector3(1.5, 0.9, 4.0), look)
	vp.add_child(cam)
	_thumb_light(vp)
	_thumbs[key] = vp
	return vp.get_texture()


func _thumb_light(vp: SubViewport) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -40, 0)
	sun.light_color = Color(1.0, 0.90, 0.72)
	sun.light_energy = 1.7
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#a9b4cf")
	env.environment.ambient_light_energy = 0.75
	vp.add_child(env)


func _update_selection_text(units: Array[int], b: SimBuilding) -> void:
	if b != null:
		_sel_info.visible = true
		var d := DataDB.building(b.type)
		var owner := state.player(b.owner)
		var bname := "Gate" if b.type == "gate" else ("Wall" if b.type == "wall" else String(d.name))
		if b.type == "monument":
			bname = _bname(b)
		_sel_name.text = (b.name if b.type == "settlement" else bname) + (" (Capital)" if b.is_capital else "")
		_hp_bar.max_value = b.max_hp
		_hp_bar.value = b.hp
		_portrait.texture = thumb(b.type)
		var lines: PackedStringArray = []
		if b.type == "settlement" and state.combat.capture_progress(b.id) > 0.0:
			lines.append("Being captured: %d%%" % int(state.combat.capture_progress(b.id) * 100.0))
		if b.owner != pid:
			lines.append("Rival: %s" % String(DataDB.nation(owner.nation).get("name", owner.nation)))
			if b.type == "monument":
				lines.append(String(DataDB.monument(b.variant).get("bonus_text", "")))
		elif not b.complete:
			var builders := 0
			for u in state.units_of(pid, "worker"):
				if u.task_id == b.id and u.state == SimUnit.State.BUILDING:
					builders += 1
			lines.append("Building %d%% · %d builder%s" % [int(b.progress * 100.0), builders, "" if builders == 1 else "s"])
			if builders == 0:
				lines.append("Select workers and tap it to build")
		else:
			match b.type:
				"field", "sawpit", "mineshaft":
					var res: String = GameState.GATHER_TYPES[b.type]
					var rate := float(DataDB.raw.resources.worker_rate_per_min.get(res, 0))
					lines.append("Workers %d/%d · %d %s/min each" % [b.workers.size(), b.slots, int(rate), DataDB.resource(res).name])
				"mill", "timber_yard", "forge":
					lines.append("+%d%% %s, cap +5%%" % [int(round(state.boost_bonus(pid) * 100.0)), DataDB.resource(GameState.BOOST_TYPES[b.type]).name])
				"settlement":
					lines.append("Taxes +%d Coin/min" % int(DataDB.raw.resources.capital_tax_coin_per_min if b.is_capital else DataDB.raw.resources.settlement_tax_coin_per_min))
				"scholar_hall":
					lines.append("Scholars %d/%d · +%d Insight/min" % [b.scholars, int(d.get("scholar_slots", 4)), int(b.scholars * float(DataDB.raw.resources.scholar_rate_per_min))])
					lines.append("Insight pays for research at the Archive")
				"bazaar":
					lines.append("Trade goods for Coin and back")
					lines.append("Trade carts %d/%d · +%d Coin/min" % [state.expansion.cart_count(pid), state.expansion.cart_limit(pid), int(round(state.expansion.trade_income(pid)))])
					if state.expansion.cart_limit(pid) == 0:
						lines.append("Carts need a Settlement away from your Capital")
				"monument":
					lines.append(String(DataDB.monument(b.variant).get("bonus_text", "")))
					lines.append("Unique: no one else can build it")
				"garrison", "paddock", "engine_works":
					lines.append("Trains %s" % ", ".join(PackedStringArray(Array(d.get("trains", [])).map(func(x: String) -> String: return unit_title(x)))))
				"lookout", "bastion":
					lines.append("Shoots enemies within %d m" % int(d.get("attack", {}).get("range_m", 0)))
				"wall":
					lines.append("Blocks enemy units")
				"gate":
					lines.append("Lets your units through, blocks enemies")
				"shrine":
					lines.append("Heals your wounded units nearby")
				"archive":
					if not b.research.is_empty():
						var nm: String = "Advancing to " + DataDB.age(state.player(pid).age + 1).name if b.research.advance else String(DataDB.research(b.research.id).name)
						lines.append("%s · %ds" % [nm, int(ceil(float(b.research.t_left)))])
					else:
						lines.append("Researches and age advance")
			if not b.queue.is_empty():
				var q: Dictionary = b.queue[0]
				lines.append("Training %s · %ds" % [unit_title(String(q.unit)), int(ceil(float(q.t_left)))])
		_sel_info.text = "\n".join(lines)
		_hp_bar.visible = true
	else:
		var idle := 0
		var building := 0
		var working := 0
		for id in units:
			var u := state.get_unit(id)
			if u == null:
				continue
			match u.state:
				SimUnit.State.IDLE: idle += 1
				SimUnit.State.BUILDING: building += 1
				SimUnit.State.WORKING: working += 1
		var mil: Array[SimUnit] = []
		var civ: Array[SimUnit] = []
		for id in units:
			var mu := state.get_unit(id)
			if mu != null and mu.type != "worker":
				(civ if mu.type == "trade_cart" or mu.type == "scholar" else mil).append(mu)
		if not mil.is_empty():
			_army_text(units, mil)
			return
		if not civ.is_empty() and civ.size() == units.size():
			_army_row.visible = false
			_sel_info.visible = true
			var u0: SimUnit = civ[0]
			_sel_name.text = unit_title(u0.type) + ("" if civ.size() == 1 else " ×%d" % civ.size())
			_portrait.texture = unit_thumb(u0.type)
			_sel_info.text = state.expansion.cart_route_text(u0) if u0.type == "trade_cart" else "Works in a Scholar Hall: +Insight"
			_hp_bar.max_value = u0.max_hp
			_hp_bar.value = u0.hp
			_hp_bar.visible = true
			return
		_army_row.visible = false
		_sel_info.visible = true
		_sel_name.text = "Worker" if units.size() == 1 else "Workers ×%d" % units.size()
		_portrait.texture = unit_thumb("worker")
		var parts: PackedStringArray = []
		if working > 0: parts.append("%d gathering" % working)
		if building > 0: parts.append("%d building" % building)
		if idle > 0: parts.append("%d idle" % idle)
		var moving := units.size() - idle - building - working
		if moving > 0: parts.append("%d moving" % moving)
		_sel_info.text = ", ".join(parts) + "\nTap a site, field or deposit to work there"
		if units.size() == 1:
			var u := state.get_unit(units[0])
			if u != null:
				_hp_bar.max_value = u.max_hp
				_hp_bar.value = u.hp
		_hp_bar.visible = units.size() == 1


func _army_text(units: Array[int], mil: Array[SimUnit]) -> void:
	var counts := {}
	for u in mil:
		counts[u.type] = int(counts.get(u.type, 0)) + 1
	if units.size() == 1:
		_sel_name.text = unit_title(mil[0].type)
	else:
		_sel_name.text = "Army ×%d" % units.size()
	_portrait.texture = unit_portrait(mil[0].type)
	var workers := units.size() - mil.size()
	if workers > 0:
		counts["worker"] = workers
	var csig := str(counts)
	if _army_row.get_meta("sig", "") != csig:
		_army_row.set_meta("sig", csig)
		for c in _army_row.get_children():
			c.queue_free()
		for t: String in counts:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 0)
			cell.add_child(_pic(unit_thumb(t), 54))
			cell.add_child(_label(str(counts[t]), 28))
			_army_row.add_child(cell)
	var st := _army_sig(units).get_slice(":", 1)
	var line := DataDB.unit_line(mil[0].type)
	_sel_info.visible = units.size() == 1
	_sel_info.text = "Stance: %s" % st.capitalize()
	if units.size() == 1 and not line.is_empty():
		_sel_info.text = "Strong vs %s\nWeak vs %s" % [line.get("strong_vs", "-"), line.get("weak_vs", "-")]
	var hp := 0.0
	var mhp := 0.0
	for u in mil:
		hp += u.hp
		mhp += u.max_hp
	_hp_bar.max_value = maxf(mhp, 1.0)
	_hp_bar.value = hp
	_hp_bar.visible = true


func _army_cards(units: Array[int]) -> void:
	_portrait_frame.visible = true
	_sel_info.get_parent().visible = true
	_cards.add_child(_card("Attack", icon("attack"), "", true, func() -> void:
		ctl.arm_attack()
		toast("Tap where to attack")))
	_cards.add_child(_card("Move", icon("move"), "", true, func() -> void:
		ctl.arm_move()
		toast("Tap where to go")))
	_cards.add_child(_card("Stop", icon("stop"), "", true, func() -> void: state.order_stop(units)))
	# one stance card: tap to go to the next stance
	var cur := _army_sig(units).get_slice(":", 1)
	var si := 0
	for i in STANCES.size():
		if STANCES[i][0] == cur:
			si = i
	var shown: Array = STANCES[si]
	var nxt: Array = STANCES[(si + 1) % STANCES.size()]
	_cards.add_child(_card(String(shown[1]), icon(String(shown[0])), "", true, func() -> void:
		state.set_stance(units, String(nxt[0]))
		toast("Stance: %s" % String(nxt[1]), IronTheme.GOLD)
		_update_selection(true), true))
	_cards.add_child(_card("Retreat", icon("retreat"), "", true, func() -> void: ctl.retreat_selected()))


func _worker_cards(units: Array[int]) -> void:
	if _army_sig(units).get_slice(":", 0) != "0" and _mode == "":
		_army_cards(units)
		return
	if _mode == "build_mil":
		for t: String in MILITARY_ORDER:
			var lock := _build_lock(t)
			var cost := state.building_cost(pid, t) if t != "wall" else state.wall_cost(pid, 1)
			var sub := lock if lock != "" else (cost_text(cost) + ("/3m" if t == "wall" else ""))
			_cards.add_child(_card(String(DataDB.building(t).name).replace(" & Gates", ""), icon("wall") if t == "wall" else thumb(t), sub, lock == "", _on_build_card.bind(t)))
		_cards.add_child(_card("Back", icon("cancel"), "", true, func() -> void:
			_mode = "build"
			_update_selection(true)))
		_portrait_frame.visible = false
		_sel_info.get_parent().visible = false
		return
	if _mode == "build_mon":
		var ex := state.expansion
		for m: Dictionary in DataDB.monuments():
			var mid := String(m.id)
			if int(m.age) > state.player(pid).age + 1:
				continue
			var st := ex.monument_state(pid, mid)
			var err := ex.monument_error(pid, mid)
			var sub := String(m.bonus_text) + "\n"
			match st:
				"taken": sub += "Built by %s" % ("you" if ex.monument_owner(mid) == pid else _nation_name(ex.monument_owner(mid))) if ex.monument_owner(mid) >= 0 else "Already built"
				"building": sub += "Building…"
				"locked": sub += "Needs %s" % String(DataDB.age(int(m.age)).short)
				_: sub += cost_text(ex.monument_cost(pid, mid))
			_cards.add_child(_card(String(m.name), thumb("monument"), sub, err == "", _on_monument_card.bind(mid)))
		_cards.add_child(_card("Back", icon("cancel"), "", true, func() -> void:
			_mode = "build"
			_update_selection(true)))
		_portrait_frame.visible = false
		_sel_info.get_parent().visible = false
		return
	if _mode == "build":
		for t: String in BUILD_ORDER:
			var lock := _build_lock(t)
			var cost := state.building_cost(pid, t)
			_cards.add_child(_card(String(DataDB.building(t).name), thumb(t), lock if lock != "" else cost_text(cost), lock == "", _on_build_card.bind(t)))
		_cards.add_child(_card("Military", icon("attack"), "", true, func() -> void:
			_mode = "build_mil"
			_update_selection(true), true))
		if state.player(pid).age >= 1:
			_cards.add_child(_card("Monuments", thumb("monument"), "Unique wonders", true, func() -> void:
				_mode = "build_mon"
				_update_selection(true), true))
		_cards.add_child(_card("Back", icon("cancel"), "", true, func() -> void:
			_mode = ""
			_update_selection(true)))
		_portrait_frame.visible = false
		_sel_info.get_parent().visible = false
		return
	_portrait_frame.visible = true
	_sel_info.get_parent().visible = true
	_cards.add_child(_card("Build", icon("hammer"), "", true, func() -> void:
		_mode = "build"
		_update_selection(true)))
	_cards.add_child(_card("Gather", icon("gather"), "", true, func() -> void: ctl.gather_selected()))
	_cards.add_child(_card("Move", icon("move"), "", true, func() -> void:
		ctl.arm_move()
		toast("Tap where to go")))
	_cards.add_child(_card("Stop", icon("stop"), "", true, func() -> void: state.order_stop(units)))


func _build_lock(t: String) -> String:
	var d := DataDB.building(t)
	var p := state.player(pid)
	if int(d.get("age", 0)) > p.age:
		return "Needs %s" % String(DataDB.age(int(d.age)).short)
	if t == "settlement" and state.settlements_of(pid).size() >= state.settlement_limit(pid):
		return "Limit %d" % state.settlement_limit(pid)
	var cost := state.wall_cost(pid, 1) if t == "wall" else state.building_cost(pid, t)
	var miss := state.missing_text(pid, cost)
	if miss != "":
		return cost_text(cost)
	return ""


func _on_build_card(t: String) -> void:
	var lock := _build_lock(t)
	if lock != "":
		var miss := state.missing_text(pid, state.wall_cost(pid, 1) if t == "wall" else state.building_cost(pid, t))
		toast(miss if miss != "" and not lock.begins_with("Needs") and not lock.begins_with("Limit") else _lock_long(t), Color("#ff9c84"))
		return
	_mode = ""
	if t == "wall":
		ctl.arm_wall()
		toast("Tap where the wall starts, then where it ends")
		return
	ctl.begin_placement(t)


func _on_monument_card(mid: String) -> void:
	var err := state.expansion.monument_error(pid, mid)
	if err != "":
		toast(err, Color("#ff9c84"))
		return
	_mode = ""
	ctl.begin_placement("monument", mid)
	toast("Place the %s: one Monument per Settlement" % DataDB.monument(mid).name)


func _lock_long(t: String) -> String:
	var d := DataDB.building(t)
	if int(d.get("age", 0)) > state.player(pid).age:
		return "%s requires %s" % [d.name, DataDB.age(int(d.age)).name]
	return "Settlement limit reached: research a Civic technology to raise it"


func _building_cards(b: SimBuilding) -> void:
	_portrait_frame.visible = true
	_sel_info.get_parent().visible = true
	if b.owner != pid:
		return
	if not b.complete:
		_cards.add_child(_card("Cancel", icon("cancel"), "Full refund", true, func() -> void:
			var r := state.demolish(b.id)
			if not r.ok:
				toast(r.reason, Color("#ff9c84"))))
		return
	match b.type:
		"settlement":
			_train_card(b, "worker", unit_thumb("worker"))
			if state.player(pid).age >= int(DataDB.support_unit("general").get("age", 2)):
				_train_card(b, "general", unit_portrait("general"))
			_cards.add_child(_card("Set Rally", icon("rally"), "", true, func() -> void:
				ctl.arm_rally()
				toast("Tap where new units should go")))
			var hid := state.garrisoned_in(b.id).size()
			if hid > 0:
				_cards.add_child(_card("Release", icon("release"), "%d inside" % hid, true, func() -> void:
					state.ungarrison(b.id)
					_update_selection(true)))
		"garrison", "paddock", "engine_works", "bastion":
			for u: String in DataDB.building(b.type).get("trains", []):
				_train_card(b, u, unit_portrait(u))
			_cards.add_child(_card("Set Rally", icon("rally"), "", true, func() -> void:
				ctl.arm_rally()
				toast("Tap where new soldiers should go")))
		"scholar_hall":
			_train_card(b, "scholar", unit_thumb("scholar"))
		"archive":
			var p := state.player(pid)
			for r in DataDB.researches_for_age(p.age):
				var st := state.research_state(pid, r.id)
				var err := state.research_error(b.id, r.id)
				var sub := "Done ✓" if st == "done" else ("Researching" if st == "running" else cost_text(state.research_cost(pid, r.id)))
				_cards.add_child(_card(String(r.name), icon("research"), sub, st != "done" and err == "" or st == "running", _on_research.bind(b.id, String(r.id))))
			if p.age < DataDB.age_count() - 1:
				var aerr := state.advance_error(b.id)
				var asub := "Advancing" if p.advancing else cost_text(state.advance_cost(pid))
				_cards.add_child(_card("Advance", icon("advance"), asub, aerr == "", _on_advance.bind(b.id), aerr == ""))
			if not b.research.is_empty():
				_cards.add_child(_card("Stop", icon("cancel"), "Refund", true, func() -> void: state.cancel_research(b.id)))
		"bazaar":
			_cards.add_child(_card("Trade", icon("market"), "Buy & sell", true, open_market, true))
			_train_card(b, "trade_cart", unit_thumb("trade_cart"))
		"field", "sawpit", "mineshaft":
			_cards.add_child(_card("Add Worker", unit_thumb("worker"), "%d/%d" % [b.workers.size(), b.slots], state.free_slots(b) > 0, func() -> void: ctl.add_worker_to(b.id)))
	if not b.is_capital:
		_cards.add_child(_card("Demolish", icon("demolish"), "50% back", true, func() -> void:
			ask_confirm("Demolish this %s?\nYou get 50%% of its cost back." % (b.name if b.type == "settlement" else String(DataDB.building(b.type).name)), func() -> void:
				var r := state.demolish(b.id)
				if not r.ok:
					toast(r.reason, Color("#ff9c84")))))
	# training queue (tap an entry to cancel it with a full refund)
	for i in b.queue.size():
		var q: Dictionary = b.queue[i]
		var qb := Button.new()
		qb.custom_minimum_size = Vector2(64, 64)
		qb.focus_mode = Control.FOCUS_NONE
		qb.icon = unit_portrait(String(q.unit))
		qb.expand_icon = true
		qb.pressed.connect(func() -> void: state.cancel_train(b.id, i))
		_queue_row.add_child(qb)


func _train_card(b: SimBuilding, unit_id: String, tex: Texture2D) -> void:
	var err := state.train_error(b.id, unit_id)
	var cost := state.unit_cost(pid, unit_id)
	var nm := unit_title(unit_id)
	var sub := cost_text(cost) if err == "" or err.begins_with("Not enough") else err
	var on_train := func() -> void:
		var r := state.train(b.id, unit_id)
		if not r.ok:
			toast(r.reason, Color("#ff9c84"))
		_update_selection(true)
	_cards.add_child(_card(nm, tex, sub, err == "", on_train, err == ""))


func _on_research(bid: int, rid: String) -> void:
	var st := state.research_state(pid, rid)
	var r := DataDB.research(rid)
	if st == "done":
		toast("%s: %s" % [r.name, r.get("description", "")], IronTheme.GOLD)
		return
	var res := state.start_research(bid, rid)
	if not res.ok:
		toast("%s — %s" % [r.get("description", r.name), res.reason], Color("#ff9c84"))
	else:
		toast("Researching %s: %s" % [r.name, r.get("description", "")], IronTheme.GOLD)
	_update_selection(true)


func _on_advance(bid: int) -> void:
	var res := state.start_advance(bid)
	if not res.ok:
		toast(res.reason, Color("#ff9c84"))
	else:
		toast("Advancing to %s" % DataDB.age(state.player(pid).age + 1).name, IronTheme.GOLD)
	_update_selection(true)


# --- Bazaar ----------------------------------------------------------------------

func _build_market() -> void:
	_market = PanelContainer.new()
	_market.add_theme_stylebox_override("panel", _panel_box(0.96))
	_market.set_anchors_preset(Control.PRESET_CENTER)
	_market.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_market.grow_vertical = Control.GROW_DIRECTION_BOTH
	_market.visible = false
	_market.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_market)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	_market.add_child(vb)
	var title := _label("Bazaar", 52, Color("#F6E7C1"), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := _label("Trade in lots. Prices move with every trade and drift back over time.", 26, Color(IronTheme.PARCHMENT, 0.8))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	_market_rows = VBoxContainer.new()
	_market_rows.add_theme_constant_override("separation", 10)
	vb.add_child(_market_rows)
	var close := UIUtil.button("Close", false, 300)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func() -> void: _market.visible = false)
	vb.add_child(close)


func open_market() -> void:
	_market.visible = true
	Sfx.play("ui_open", -4.0)
	_refresh_market()


func _refresh_market() -> void:
	for c in _market_rows.get_children():
		c.queue_free()
	var lot := state.market.lot()
	var p := state.player(pid)
	var ex := state.expansion
	var carts := _label("Coin %d · Trade carts %d/%d bring +%d Coin/min" % [int(p.stock.get("coin", 0.0)), ex.cart_count(pid), ex.cart_limit(pid), int(round(ex.trade_income(pid)))], 28, IronTheme.GOLD)
	carts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_market_rows.add_child(carts)
	for good: String in Market.GOODS:
		var unlocked := int(DataDB.resource(good).unlock_age) <= p.age
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var ic := TextureRect.new()
		ic.texture = icon(good)
		ic.custom_minimum_size = Vector2(72, 72)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(ic)
		var m := float(state.market.mult.get(good, 1.0))
		var trend := "  ▲" if m > 1.03 else ("  ▼" if m < 0.97 else "")
		var nl := _label("%s ×%d%s\nYou have %d" % [DataDB.resource(good).name, lot, trend, int(p.stock.get(good, 0.0))] if unlocked else "%s\nNeeds %s" % [DataDB.resource(good).name, String(DataDB.age(int(DataDB.resource(good).unlock_age)).short)], 28)
		nl.custom_minimum_size = Vector2(300, 0)
		if trend != "":
			nl.add_theme_color_override("font_color", Color("#ffb08a") if m > 1.0 else Color("#b8f0a0"))
		row.add_child(nl)
		var sell := UIUtil.button("Sell  +%d C" % state.market.price(good, false, state.spread_mult(pid)), false, 300)
		sell.custom_minimum_size.y = 84
		sell.disabled = not unlocked
		sell.pressed.connect(_do_trade.bind(good, false))
		row.add_child(sell)
		var buy := UIUtil.button("Buy  −%d C" % state.market.price(good, true, state.spread_mult(pid)), true, 300)
		buy.custom_minimum_size.y = 84
		buy.disabled = not unlocked
		buy.pressed.connect(_do_trade.bind(good, true))
		row.add_child(buy)
		_market_rows.add_child(row)


func _do_trade(good: String, buy: bool) -> void:
	var r := state.trade(pid, good, buy)
	if not r.ok:
		toast(r.reason, Color("#ff9c84"))
	else:
		Sfx.play("coin", -5.0)
	_refresh_market()


# --- Confirm dialog ---------------------------------------------------------------

func _build_confirm() -> void:
	_confirm = PanelContainer.new()
	_confirm.add_theme_stylebox_override("panel", _panel_box(0.97))
	_confirm.set_anchors_preset(Control.PRESET_CENTER)
	_confirm.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_confirm.grow_vertical = Control.GROW_DIRECTION_BOTH
	_confirm.visible = false
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_confirm)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 24)
	_confirm.add_child(vb)
	_confirm_label = _label("", 38)
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_confirm_label)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 24)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	var no := UIUtil.button("Keep", false, 300)
	no.pressed.connect(func() -> void: _confirm.visible = false)
	hb.add_child(no)
	var yes := UIUtil.button("Demolish", true, 300)
	yes.pressed.connect(func() -> void:
		_confirm.visible = false
		if _confirm_action.is_valid():
			_confirm_action.call())
	hb.add_child(yes)


func ask_confirm(text: String, action: Callable) -> void:
	_confirm_label.text = text
	_confirm_action = action
	_confirm.visible = true


# --- Placement --------------------------------------------------------------------

func _build_placement_ui() -> void:
	_place_ok = _icon_button("confirm", 116)
	_place_ok.flat = true
	_place_ok.visible = false
	_place_ok.pressed.connect(func() -> void: ctl.confirm_placement())
	add_child(_place_ok)
	_place_no = _icon_button("cancel", 116)
	_place_no.flat = true
	_place_no.visible = false
	_place_no.pressed.connect(func() -> void: ctl.cancel_placement())
	add_child(_place_no)
	_place_reason = _label("", 32, Color("#ffb4a0"))
	_place_reason.visible = false
	add_child(_place_reason)
	_place_hint = _label("Drag to move · tap ✓ to build", 34, Color("#F6E7C1"))
	_place_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_place_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_place_hint.offset_top = 130
	_place_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place_hint.visible = false
	add_child(_place_hint)


func show_placement(screen: Vector2, ok: bool, reason: String, type: String) -> void:
	_place_ok.visible = true
	_place_no.visible = true
	_place_hint.visible = true
	_place_hint.text = "%s · %s · drag to move" % [DataDB.building(type).name, cost_text(state.building_cost(pid, type))]
	_place_ok.disabled = not ok
	_place_ok.modulate = Color(1, 1, 1, 1.0 if ok else 0.4)
	_place_ok.position = screen + Vector2(70, -150)
	_place_no.position = screen + Vector2(-186, -150)
	_place_reason.visible = reason != ""
	_place_reason.text = reason
	_place_reason.reset_size()
	_place_reason.position = screen + Vector2(-_place_reason.size.x * 0.5, 40)
	_panel.visible = false


func hide_placement() -> void:
	_place_ok.visible = false
	_place_no.visible = false
	_place_reason.visible = false
	_place_hint.visible = false


# --- Toasts & banner -----------------------------------------------------------------

var _hold_label: Label
var _end_box: PanelContainer


func _build_hold_label() -> void:
	_hold_label = _label("", 34, Color.WHITE)
	_hold_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hold_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hold_label.offset_top = 120
	_hold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hold_label.add_theme_constant_override("outline_size", 10)
	_hold_label.visible = false
	add_child(_hold_label)


func _update_hold_label() -> void:
	var h := state.expansion.hold_for(pid)
	_hold_label.visible = not h.is_empty()
	if h.is_empty():
		return
	var t := int(ceil(float(h.t_left)))
	var clock := "%d:%02d" % [t / 60, t % 60]
	if int(h.victim) == pid:
		_hold_label.text = "Your Capital has fallen! Retake %s within %s" % [h.name, clock]
		_hold_label.add_theme_color_override("font_color", Color("#ff8a70"))
	else:
		_hold_label.text = "Hold %s for %s and %s falls" % [h.name, clock, _nation_name(int(h.victim))]
		_hold_label.add_theme_color_override("font_color", IronTheme.GOLD)


func _on_match_over(winner: int) -> void:
	if _end_box != null or state.sandbox:
		return
	var won := winner == pid or state.winners.has(pid)
	_end_box = PanelContainer.new()
	_end_box.add_theme_stylebox_override("panel", _panel_box())
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 22)
	_end_box.add_child(v)
	var title := _label("VICTORY" if won else "DEFEAT", 96, IronTheme.GOLD if won else Color("#ff8a70"), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var mins := int(state.time_s / 60.0)
	var sub := _label(("Every rival nation has fallen." if won else "Your nation has fallen.") + "\nMatch time %d min" % mins, 34)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 30)
	v.add_child(row)
	var keep := Button.new()
	keep.text = "Keep watching"
	keep.custom_minimum_size = Vector2(300, 90)
	keep.pressed.connect(func() -> void: _end_box.visible = false)
	row.add_child(keep)
	var menu := Button.new()
	menu.text = "Main menu"
	menu.custom_minimum_size = Vector2(300, 90)
	menu.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn"))
	row.add_child(menu)
	add_child(_end_box)
	_end_box.set_anchors_preset(Control.PRESET_CENTER)
	_end_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_end_box.custom_minimum_size = Vector2(820, 420)


func _build_toast_and_banner() -> void:
	_toast = _label("", 36, Color.WHITE)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 190
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_constant_override("outline_size", 10)
	_toast.modulate.a = 0.0
	add_child(_toast)
	_banner = _label("", 110, Color("#F6E7C1"), true)
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_color_override("font_outline_color", Color("#2a1a0c"))
	_banner.add_theme_constant_override("outline_size", 18)
	_banner.modulate.a = 0.0
	add_child(_banner)


func toast(text: String, color: Color = Color.WHITE) -> void:
	if color == Color("#ff9c84"):
		Sfx.play("ui_error", -6.0, 0.0)
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	if _toast_tw != null:
		_toast_tw.kill()
	_toast.modulate.a = 1.0
	_toast_tw = create_tween()
	_toast_tw.tween_interval(2.2)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.5)


func _on_age_advanced(p: int, age: int) -> void:
	if p != pid:
		var rival := state.player(p)
		toast("A rival has reached the %s" % DataDB.age(age).name, rival.color.lightened(0.3))
		return
	_banner.text = DataDB.age(age).name.to_upper()
	_banner.pivot_offset = _banner.size * 0.5
	_banner.scale = Vector2(0.6, 0.6)
	_banner.modulate.a = 0.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_banner, "modulate:a", 1.0, 0.35)
	tw.tween_property(_banner, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(float(DataDB.raw.ages.get("age_up_celebration_s", 3.0)))
	tw.chain().tween_property(_banner, "modulate:a", 0.0, 0.8)
	_sig = ""


# --- Building thumbnails (rendered from the 3D models, brief 3.2) -----------------

func thumb(type: String) -> Texture2D:
	var p := state.player(pid)
	var key := "%s%d" % [type, p.age]
	if _thumbs.has(key):
		return (_thumbs[key] as SubViewport).get_texture()
	var vp := SubViewport.new()
	vp.size = Vector2i(192, 192)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_thumb_root.add_child(vp)
	var mi := MeshInstance3D.new()
	var m := BuildingModels.model(type, p.age, p.color, type == "settlement")
	mi.mesh = m.mesh
	vp.add_child(mi)
	mi.set_instance_shader_parameter("team_color", p.color)
	mi.set_instance_shader_parameter("age_style", m.get("age_style", 2.0))
	var cam := Camera3D.new()
	var fp := float(DataDB.building(type).get("footprint_m", 6))
	var h: float = m.height
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(fp * 1.45, h * 1.25)
	cam.position = Vector3(fp * 1.6, h * 0.5 + fp * 1.3, fp * 1.9)
	cam.look_at_from_position(cam.position, Vector3(0, h * 0.36, 0))
	vp.add_child(cam)
	_thumb_light(vp)
	_thumbs[key] = vp
	return vp.get_texture()


# --- Frame ------------------------------------------------------------------------

func _process(dt: float) -> void:
	if state == null:
		return
	_refresh_t -= dt
	_update_top_bar()
	if not ctl.is_placing():
		hide_placement()
		_update_selection()
	var idle := state.idle_workers(pid).size()
	_idle_label.text = str(idle)
	_idle_btn.modulate = Color(1, 1, 1, 1.0 if idle > 0 else 0.6)
	var mil := 0
	for u in state.units_of(pid):
		if u.is_military():
			mil += 1
	_army_label.text = str(mil)
	for i in 3:
		var n: int = ctl.group_ids(i).size()
		(_group_btns[i][1] as Label).text = str(n) if n > 0 else ""
	_select_btn.modulate = Color(1.35, 1.2, 0.8) if ctl.select_mode else Color.WHITE
	_needle.rotation = ctl.cam.rotation.y
	var ms := _panel.get_combined_minimum_size()
	_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel.size = ms
	_panel.position = Vector2(minf((size.x - ms.x) * 0.5 + 60.0, size.x - ms.x - 150.0), size.y - ms.y - 18.0)
	_close_btn.visible = _panel.visible
	_close_btn.position = _panel.position + Vector2(_panel.size.x - 40, -34)
	_close_btn.size = Vector2(72, 72)
	_watch_attacks(dt)
	_update_hold_label()
	if _market.visible and _refresh_t <= 0.0:
		_refresh_t = 0.5
		_refresh_market()
	_minimap.queue_redraw()
