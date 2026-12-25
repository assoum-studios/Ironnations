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
const CARD := Vector2(158, 176)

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


func setup(controller: Node, s: GameState, local_pid: int) -> void:
	ctl = controller
	state = s
	pid = local_pid
	name = "HUD"
	UIUtil.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = load("res://assets/ui/iron_theme.tres")
	_thumb_root = Node.new()
	_thumb_root.name = "Thumbs"
	add_child(_thumb_root)
	_build_top_bar()
	_build_selection_panel()
	_build_minimap()
	_build_idle_button()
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
			toast("%s complete" % DataDB.building(b.type).name, Color("#b8f0a0")))


# --- Helpers -------------------------------------------------------------------

static func icon(icon_name: String) -> Texture2D:
	return load(ICONS + icon_name + ".png")


func _label(text: String, size: int, color: Color = IronTheme.PARCHMENT, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if title:
		l.add_theme_font_override("font", IronTheme.title_font())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel_box(alpha := 0.9) -> StyleBoxFlat:
	var sb := IronTheme.box(Color(IronTheme.SLATE, alpha), IronTheme.GOLD.darkened(0.15), 3, 14, 18, 12)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	return sb


func _icon_button(icon_name: String, size: float = 96.0) -> Button:
	var b := Button.new()
	b.icon = icon(icon_name)
	b.expand_icon = true
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_constant_override("icon_max_width", int(size * 0.7))
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for st: String in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = (get_theme_stylebox(st, "Button") as StyleBoxFlat).duplicate()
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
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _panel_box(0.86))
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.offset_left = 24 + UIUtil.safe_margins(self).x
	bar.offset_right = -24 - UIUtil.safe_margins(self).z
	bar.offset_top = 14
	bar.offset_bottom = 112
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 34)
	bar.add_child(row)
	for res: String in ["harvest", "lumber", "coin", "ore", "insight"]:
		row.add_child(_make_chip(res))
	row.add_child(_vsep())
	var pop := HBoxContainer.new()
	pop.add_theme_constant_override("separation", 8)
	var pi := TextureRect.new()
	pi.texture = icon("pop")
	pi.custom_minimum_size = Vector2(64, 64)
	pi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pop.add_child(pi)
	_pop_label = _label("0/0", 38)
	pop.add_child(_pop_label)
	row.add_child(pop)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	var age_box := VBoxContainer.new()
	age_box.alignment = BoxContainer.ALIGNMENT_CENTER
	age_box.add_theme_constant_override("separation", 2)
	_age_label = _label("Age of Dawn", 36, Color("#F6E7C1"), true)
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
	row.add_child(age_box)
	row.add_child(_vsep())
	_speed_btn = Button.new()
	_speed_btn.text = "1×"
	_speed_btn.custom_minimum_size = Vector2(110, 74)
	_speed_btn.focus_mode = Control.FOCUS_NONE
	_speed_btn.pressed.connect(func() -> void: ctl.cycle_speed())
	row.add_child(_speed_btn)
	_pause_btn = _icon_button("pause", 74)
	_pause_btn.pressed.connect(func() -> void: ctl.toggle_pause())
	row.add_child(_pause_btn)
	# tooltip under a chip
	_tooltip = PanelContainer.new()
	_tooltip.add_theme_stylebox_override("panel", _panel_box(0.95))
	_tooltip.visible = false
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_label = _label("", 30)
	_tooltip.add_child(_tooltip_label)
	add_child(_tooltip)


func _vsep() -> Control:
	var s := ColorRect.new()
	s.color = Color(IronTheme.GOLD, 0.35)
	s.custom_minimum_size = Vector2(2, 60)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


func _make_chip(res: String) -> Control:
	var root := Button.new()
	root.flat = true
	root.focus_mode = Control.FOCUS_NONE
	root.custom_minimum_size = Vector2(250, 76)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(hb)
	var ic := TextureRect.new()
	ic.texture = icon(res)
	ic.custom_minimum_size = Vector2(68, 68)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var l := _label("0", 38)
	vb.add_child(l)
	var track := ColorRect.new()
	track.color = Color(0, 0, 0, 0.55)
	track.custom_minimum_size = Vector2(160, 10)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := ColorRect.new()
	fill.color = Color("#7fc35a")
	fill.size = Vector2(0, 10)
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
		fill.size = Vector2(160.0 * f, 10)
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
	frame.add_theme_stylebox_override("panel", _panel_box(0.9))
	frame.anchor_top = 1.0
	frame.anchor_bottom = 1.0
	frame.offset_left = 24 + UIUtil.safe_margins(self).x
	frame.offset_top = -364
	frame.offset_right = frame.offset_left + 340
	frame.offset_bottom = -20
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(frame)
	_minimap = Minimap.new()
	_minimap.setup(ctl, state, pid)
	frame.add_child(_minimap)


func _build_idle_button() -> void:
	_idle_btn = _icon_button("idle", 116)
	_idle_btn.anchor_top = 1.0
	_idle_btn.anchor_bottom = 1.0
	_idle_btn.offset_left = 24 + UIUtil.safe_margins(self).x
	_idle_btn.offset_top = -500
	_idle_btn.offset_right = _idle_btn.offset_left + 116
	_idle_btn.offset_bottom = -384
	_idle_btn.pressed.connect(func() -> void: ctl.select_next_idle())
	add_child(_idle_btn)
	_idle_label = _label("0", 32, Color.WHITE)
	_idle_label.position = Vector2(76, 70)
	_idle_btn.add_child(_idle_label)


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
	_panel.offset_bottom = -20
	_panel.offset_left = -560
	_panel.offset_right = 560
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	_panel.add_child(row)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(190, 190)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_portrait)
	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(330, 0)
	info.add_theme_constant_override("separation", 6)
	row.add_child(info)
	_sel_name = _label("", 40, Color("#F6E7C1"), true)
	info.add_child(_sel_name)
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(300, 16)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bg.set_corner_radius_all(6)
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
	_queue_row = HBoxContainer.new()
	_queue_row.add_theme_constant_override("separation", 6)
	info.add_child(_queue_row)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 12)
	_cards.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(_cards)
	_panel.visible = false


func _card(title: String, tex: Texture2D, sub: String, enabled: bool, on_press: Callable, highlight := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = CARD if not _mode.begins_with("build") else Vector2(140, CARD.y)
	b.focus_mode = Control.FOCUS_NONE
	if highlight:
		b.theme_type_variation = &"PrimaryButton"
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_top = 8
	vb.offset_bottom = -6
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(vb)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = Vector2(0, 96)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(tr)
	var t := _label(title, 24, Color.WHITE)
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
	var age_id: String = AGE_IDS[clampi(state.player(pid).age, 0, AGE_IDS.size() - 1)]
	match unit_id:
		"worker", "scholar":
			return load("res://assets/art/portraits/portrait_%s.png" % unit_id)
		"trade_cart":
			return load("res://assets/art/portraits/portrait_trader.png")
		"general":
			return load("res://assets/art/portraits/portrait_general_%s.png" % age_id)
	var p := "res://assets/art/portraits/portrait_army_%s.png" % age_id
	if not ResourceLoader.exists(p):
		p = "res://assets/art/portraits/portrait_army_bronze.png"
	return load(p)


func _update_selection_text(units: Array[int], b: SimBuilding) -> void:
	if b != null:
		var d := DataDB.building(b.type)
		var owner := state.player(b.owner)
		var bname := "Gate" if b.type == "gate" else ("Wall" if b.type == "wall" else String(d.name))
		_sel_name.text = (b.name if b.type == "settlement" else bname) + (" (Capital)" if b.is_capital else "")
		_hp_bar.max_value = b.max_hp
		_hp_bar.value = b.hp
		_portrait.texture = thumb(b.type)
		var lines: PackedStringArray = []
		if b.owner != pid:
			lines.append("Rival: %s" % String(DataDB.nation(owner.nation).get("name", owner.nation)))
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
				"bazaar":
					lines.append("Trade goods for Coin and back")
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
		for id in units:
			var mu := state.get_unit(id)
			if mu != null and mu.type != "worker":
				mil.append(mu)
		if not mil.is_empty():
			_army_text(units, mil)
			return
		_sel_name.text = "Worker" if units.size() == 1 else "Workers ×%d" % units.size()
		_portrait.texture = load("res://assets/art/portraits/portrait_worker.png")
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
	var parts: PackedStringArray = []
	for t: String in counts:
		parts.append("%d %s" % [counts[t], unit_title(t)])
	if units.size() > mil.size():
		parts.append("%d Worker%s" % [units.size() - mil.size(), "" if units.size() - mil.size() == 1 else "s"])
	var st := _army_sig(units).get_slice(":", 1)
	var line := DataDB.unit_line(mil[0].type)
	var tail := "Stance: %s" % st.capitalize()
	if units.size() == 1 and not line.is_empty():
		tail = "Strong vs %s · weak vs %s" % [line.get("strong_vs", "-"), line.get("weak_vs", "-")]
	_sel_info.text = ", ".join(parts) + "\n" + tail
	var hp := 0.0
	var mhp := 0.0
	for u in mil:
		hp += u.hp
		mhp += u.max_hp
	_hp_bar.max_value = maxf(mhp, 1.0)
	_hp_bar.value = hp
	_hp_bar.visible = true


func _army_cards(units: Array[int]) -> void:
	_portrait.visible = true
	_sel_info.get_parent().visible = true
	_panel.offset_left = -760
	_panel.offset_right = 760
	_cards.add_child(_card("Attack", icon("attack"), "Fight on the way", true, func() -> void:
		ctl.arm_attack()
		toast("Tap where to attack")))
	_cards.add_child(_card("Move", icon("move"), "", true, func() -> void:
		ctl.arm_move()
		toast("Tap where to go")))
	_cards.add_child(_card("Stop", icon("stop"), "", true, func() -> void: state.order_stop(units)))
	var cur := _army_sig(units).get_slice(":", 1)
	for st: Array in STANCES:
		var id: String = st[0]
		_cards.add_child(_card(String(st[1]), icon(id), "Active" if cur == id else "", true, func() -> void:
			state.set_stance(units, id)
			_update_selection(true), cur == id))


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
		_panel.offset_left = -560
		_panel.offset_right = 760
		_portrait.visible = false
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
		_cards.add_child(_card("Back", icon("cancel"), "", true, func() -> void:
			_mode = ""
			_update_selection(true)))
		_panel.offset_left = -870
		_panel.offset_right = 1070
		_portrait.visible = false
		_sel_info.get_parent().visible = false
		return
	_portrait.visible = true
	_sel_info.get_parent().visible = true
	_panel.offset_left = -560
	_panel.offset_right = 560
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


func _lock_long(t: String) -> String:
	var d := DataDB.building(t)
	if int(d.get("age", 0)) > state.player(pid).age:
		return "%s requires %s" % [d.name, DataDB.age(int(d.age)).name]
	return "Settlement limit reached: research a Civic technology to raise it"


func _building_cards(b: SimBuilding) -> void:
	_portrait.visible = true
	_sel_info.get_parent().visible = true
	_panel.offset_left = -560
	_panel.offset_right = 560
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
			_train_card(b, "worker", load("res://assets/art/portraits/portrait_worker.png"))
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
			_train_card(b, "scholar", load("res://assets/art/portraits/portrait_scholar.png"))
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
		"field", "sawpit", "mineshaft":
			_cards.add_child(_card("Add Worker", load("res://assets/art/portraits/portrait_worker.png"), "%d/%d" % [b.workers.size(), b.slots], state.free_slots(b) > 0, func() -> void: ctl.add_worker_to(b.id)))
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
	_refresh_market()


func _refresh_market() -> void:
	for c in _market_rows.get_children():
		c.queue_free()
	var lot := state.market.lot()
	var p := state.player(pid)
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
		var nl := _label("%s ×%d" % [DataDB.resource(good).name, lot], 34)
		nl.custom_minimum_size = Vector2(260, 0)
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
	var cam := Camera3D.new()
	var fp := float(DataDB.building(type).get("footprint_m", 6))
	var h: float = m.height
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(fp * 1.45, h * 1.25)
	cam.position = Vector3(fp * 1.6, h * 0.5 + fp * 1.3, fp * 1.9)
	cam.look_at_from_position(cam.position, Vector3(0, h * 0.36, 0))
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 1.3
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.72, 0.68)
	env.environment.ambient_light_energy = 0.8
	vp.add_child(env)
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
	_idle_btn.modulate = Color(1, 1, 1, 1.0 if idle > 0 else 0.45)
	if _market.visible and _refresh_t <= 0.0:
		_refresh_t = 0.5
		_refresh_market()
	_minimap.queue_redraw()
