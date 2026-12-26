extends TestCase
## Milestone 4 screens in a real match scene: Monument menu and placement, Bazaar cart card,
## cart selection text, Capital hold countdown, end screen.


func _world(sandbox: bool) -> Node:
	MatchConfig.current = MatchConfig.new()
	MatchConfig.current.sandbox = sandbox
	var w: Node = load("res://scenes/world/world.tscn").instantiate()
	runner.add_child(w)
	return w


func test_monument_menu_and_placement() -> void:
	var w := _world(true)
	var gs: GameState = w.state
	TestTools.cheat(gs, 0)
	gs.player(0).age = 2
	var workers := gs.units_of(0, "worker")
	var ids: Array[int] = [workers[0].id, workers[1].id]
	w.select_units(ids)
	w.hud._mode = "build"
	w.hud._update_selection(true)
	check(w.hud._cards.get_child_count() > 0, "build menu has cards")
	w.hud._mode = "build_mon"
	w.hud._update_selection(true)
	var n := 0
	for c in w.hud._cards.get_children():
		if not c.is_queued_for_deletion():
			n += 1
	check(n >= 7, "monument cards shown (%d)" % n)
	w.hud._on_monument_card("royal_library")
	check(w.is_placing(), "placing the Monument")
	var cap := gs.capital_of(0)
	var placed := false
	for i in 24:
		var a := TAU * float(i) / 24.0
		var p := cap.pos + Vector2(cos(a), sin(a)) * 22.0
		if gs.placement_error(0, "monument", p, false) == "":
			w._place_pos = p
			w.confirm_placement()
			placed = true
			break
	check(placed, "found a Monument spot")
	eq(gs.expansion.monument_state(0, "royal_library"), "building", "Monument site placed")
	check(not w.is_placing(), "placement closed")
	w.queue_free()


func test_bazaar_cart_card_and_text() -> void:
	var w := _world(true)
	var gs: GameState = w.state
	TestTools.cheat(gs, 0)
	var cap := gs.capital_of(0)
	var bz := gs._add_building(0, "bazaar", cap.pos + Vector2(14, 6), true)
	w.select_building(bz.id)
	w.hud._update_selection(true)
	check(w.hud._sel_info.text.contains("Trade carts 0/0"), "bazaar shows cart count: " + w.hud._sel_info.text)
	w.hud.open_market()
	check(w.hud._market_rows.get_child_count() >= 5, "market rows with cart summary")
	var cart: SimUnit = gs._spawn_unit(0, "trade_cart", cap.pos + Vector2(4, 4))
	var ids: Array[int] = [cart.id]
	w.select_units(ids)
	w.hud._update_selection(true)
	eq(w.hud._sel_name.text, "Trade cart", "cart title")
	check(w.hud._sel_info.text.begins_with("No route"), "cart route text: " + w.hud._sel_info.text)
	w.queue_free()


func test_hold_label_and_end_screen() -> void:
	var w := _world(false)
	var gs: GameState = w.state
	var sb := gs.capital_of(1)
	gs._add_building(1, "settlement", sb.pos + Vector2(40, 0), true)
	gs.capture_settlement(sb, 0)
	w.hud._update_hold_label()
	check(w.hud._hold_label.visible, "countdown shown to the captor")
	check(w.hud._hold_label.text.begins_with("Hold"), w.hud._hold_label.text)
	w.hud._on_match_over(0)
	check(w.hud._end_box != null and w.hud._end_box.visible, "end screen shown")
	w.queue_free()


## Later ages reached with the cheat: every building and soldier shows in the real view.
func test_late_ages_render_everything() -> void:
	var w := _world(true)
	var gs: GameState = w.state
	TestTools.cheat(gs, 0)
	var cap := gs.capital_of(0)
	for age in [3, 4]:
		gs.player(0).age = age
		var i := 0
		for b: Dictionary in DataDB.buildings():
			if b.id in ["settlement", "monument"]:
				continue
			var p := cap.pos + Vector2(cos(i * 0.7), sin(i * 0.7)) * (26.0 + i * 3.0)
			var nb := gs._add_building(0, b.id, p, true)
			check(nb != null, "%s placed in age %d" % [b.id, age])
			i += 1
		for l: Dictionary in DataDB.unit_lines():
			gs._spawn_unit(0, l.id, cap.pos + Vector2(10, 4))
		for t in 30:
			gs.tick()
			w.view._process(0.1)
		for b in gs.buildings:
			var v: Dictionary = w.view._bviews.get(b.id, {})
			check(not v.is_empty() and (v.model as MeshInstance3D).mesh != null, "view for %s" % b.type)
		w.hud._update_selection(true)
	check(not gs.over, "sandbox keeps running")
