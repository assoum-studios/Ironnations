extends TestCase
## Milestone 3: combat rules, counters, stances, garrison, attrition, walls, capture and a stress test.


func _state(players: int = 2, seed_value: int = 777) -> GameState:
	var cfg := MatchConfig.default_config()
	cfg.players = players
	cfg.seed_value = seed_value
	var m := MapGenerator.generate("continent", "small", players, seed_value)
	return GameState.create(m, cfg)


## A walkable point in no one's land, far from every building.
func _neutral(gs: GameState) -> Vector2:
	var best := Vector2.ZERO
	var best_d := -1.0
	var h := gs.nav.half - 20.0
	for x in range(-int(h), int(h), 6):
		for y in range(-int(h), int(h), 6):
			var p := Vector2(x, y)
			if gs.territory_owner(p) != -1 or not gs.nav.walkable_at(p, 0):
				continue
			var d := 1e9
			for b in gs.buildings:
				d = minf(d, b.pos.distance_to(p))
			if d > best_d:
				best_d = d
				best = p
	return best


func _spawn(gs: GameState, pid: int, type: String, n: int, at: Vector2, stance := "aggressive") -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for i in n:
		var u := gs._spawn_unit(pid, type, at + Vector2((i % 4) * 1.5, (i / 4) * 1.5))
		u.stance = stance
		out.append(u)
	return out


func _alive(us: Array[SimUnit]) -> int:
	var n := 0
	for u in us:
		if u.hp > 0.0:
			n += 1
	return n


func _run(gs: GameState, seconds: float) -> void:
	for i in int(seconds * 10.0):
		gs.tick()
		if gs.over:
			return


## Fights A vs B on open neutral ground; returns [alive A, alive B].
func _battle(a_type: String, b_type: String, n_a: int, n_b: int, seconds := 90.0) -> Array:
	var gs := _state()
	for p in gs.players:
		p.age = 1
		gs._refresh_units(p.id)
	var c := _neutral(gs)
	var a := _spawn(gs, 0, a_type, n_a, c + Vector2(-9, 0))
	var b := _spawn(gs, 1, b_type, n_b, c + Vector2(9, 0))
	_run(gs, seconds)
	return [_alive(a), _alive(b)]


func test_counter_spear_beats_cavalry() -> void:
	var r := _battle("spear", "light_cavalry", 8, 8)
	check(r[0] > 0 and r[1] == 0, "8 spears beat 8 light cavalry (%d vs %d left)" % r)


func test_counter_cavalry_beats_ranged() -> void:
	var r := _battle("light_cavalry", "ranged", 8, 8)
	check(r[0] > 0 and r[1] == 0, "8 light cavalry beat 8 ranged (%d vs %d left)" % r)


func test_counter_ranged_beats_spear() -> void:
	var r := _battle("ranged", "spear", 8, 8)
	check(r[0] > 0 and r[1] == 0, "8 ranged beat 8 spears (%d vs %d left)" % r)


func test_line_infantry_beats_spear() -> void:
	var r := _battle("line_infantry", "spear", 8, 8)
	check(r[0] > 0 and r[1] == 0, "8 line infantry beat 8 spears (%d vs %d left)" % r)


func test_siege_vs_buildings() -> void:
	var gs := _state()
	for p in gs.players:
		p.age = 1
		gs._refresh_units(p.id)
	var ram := _spawn(gs, 0, "siege", 1, Vector2.ZERO)[0]
	var spear := _spawn(gs, 0, "spear", 1, Vector2.ZERO)[0]
	var cap := gs.capital_of(1)
	var per_s_ram := gs.combat.damage_vs_building(ram, cap) / ram.attack_interval
	var per_s_spear := gs.combat.damage_vs_building(spear, cap) / spear.attack_interval
	check(per_s_ram > per_s_spear * 5.0, "siege hits buildings over 5x harder (%.1f vs %.1f /s)" % [per_s_ram, per_s_spear])
	var weak := gs.combat.damage_vs_unit(ram, spear)
	check(weak < ram.attack * 0.5, "siege is weak against units")
	# A ram next to an enemy barracks-type building knocks it down.
	var g := gs._add_building(1, "garrison", _neutral(gs), true)
	ram.pos = g.pos + Vector2(g.footprint * 0.5 + 1.0, 0)
	gs.order_attack([ram.id], -1, g.id)
	_run(gs, 120.0)
	check(gs.get_building(g.id) == null, "the ram destroys a Garrison")


func test_stances() -> void:
	var gs := _state()
	var c := _neutral(gs)
	var hold := _spawn(gs, 0, "spear", 1, c, "hold")[0]
	var agg := _spawn(gs, 0, "spear", 1, c + Vector2(0, 30), "aggressive")[0]
	_spawn(gs, 1, "worker", 1, c + Vector2(10, 0), "hold")
	var w := _spawn(gs, 1, "worker", 1, c + Vector2(10, 30), "hold")[0]
	var start := hold.pos
	_run(gs, 3.0)
	check(hold.pos.distance_to(start) < 1.0, "Hold stance does not chase")
	check(w.hp < w.max_hp, "Aggressive stance engages an enemy within 16 m")
	gs.set_stance([hold.id], "defensive")
	eq(hold.stance, "defensive", "stance changes")


func test_age_upgrade_and_general() -> void:
	var gs := _state()
	var u := _spawn(gs, 0, "spear", 1, gs.capital_of(0).pos + Vector2(12, 0))[0]
	var hp0 := u.max_hp
	gs.players[0].age = 1
	gs._refresh_units(0)
	near(u.max_hp, hp0 * float(DataDB.raw.units.age_stat_mult), 0.01, "units upgrade for free on age advance")
	eq(gs.combat.display_name(u), "Heavy Spearman", "Bronze spear name")
	gs.players[0].age = 2
	var cap := gs.capital_of(0)
	gs.players[0].stock.coin = 2000.0
	eq(gs.train_error(cap.id, "general"), "", "General trainable in Crowns")
	gs.train(cap.id, "general")
	check(gs.train_error(cap.id, "general") != "", "only one General")


func test_workers_flee_and_garrison_arrows() -> void:
	var gs := _state()
	var cap := gs.capital_of(0)
	var w := gs.units_of(0, "worker")[0]
	gs.combat.hit_unit(w, 5.0, 1)
	_run(gs, 15.0)
	check(w.state == SimUnit.State.GARRISONED or w.pos.distance_to(cap.pos) < cap.footprint + 4.0, "a hit worker flees to the Settlement")
	var before := gs.garrisoned_in(cap.id).size()
	for x in gs.units_of(0, "worker"):
		gs.garrison(x.id, cap.id)
	check(gs.garrisoned_in(cap.id).size() > before, "workers garrison")
	# Enemy spear next to the Capital is shot by arrows.
	var e := _spawn(gs, 1, "spear", 1, cap.pos + Vector2(cap.footprint * 0.5 + 6.0, 0), "hold")[0]
	var shots := [0]
	gs.shot.connect(func(_a, _b, _k, _p): shots[0] += 1)
	_run(gs, 20.0)
	check(shots[0] > 0, "the Settlement shoots arrows")
	check(e.hp < e.max_hp, "arrows hurt the enemy")
	gs.ungarrison(cap.id)
	eq(gs.garrisoned_in(cap.id).size(), 0, "ungarrison all")


func test_attrition_and_healing() -> void:
	var gs := _state()
	var enemy_land := gs.capital_of(1).pos + Vector2(gs.capital_of(1).footprint + 6.0, 0)
	var u := _spawn(gs, 0, "line_infantry", 1, enemy_land, "hold")[0]
	gs.combat._tower_cd[gs.capital_of(1).id] = 1e9   # silence the tower for this check
	_run(gs, 20.0)
	check(u.hp < u.max_hp, "attrition in enemy land")
	var home := gs.capital_of(0).pos + Vector2(gs.capital_of(0).footprint + 6.0, 0)
	u.pos = home
	u.target = home
	var hp := u.hp
	_run(gs, 30.0)
	check(u.hp > hp, "idle units heal in own land")


func test_walls_and_gates() -> void:
	var gs := _state()
	var c := _neutral(gs)
	var a := c + Vector2(-15, 0)
	var b := c + Vector2(15, 0)
	var pts := gs.wall_points(a, b)
	check(pts.size() >= 4, "wall has segments")
	# Build a finished wall line directly.
	var gate_seen := false
	for i in pts.size():
		var t := "gate" if i == pts.size() / 2 else "wall"
		gate_seen = gate_seen or t == "gate"
		gs._add_building(0, t, pts[i], true)
	check(gate_seen, "middle segment is a gate")
	var gate_p := pts[pts.size() / 2]
	check(gs.nav.walkable_at(gate_p, 0), "own gate passable")
	check(not gs.nav.walkable_at(gate_p, 1), "enemy gate blocked")
	check(not gs.nav.walkable_at(pts[0], 0), "wall blocks")
	var path := gs.nav.find_path(c + Vector2(-3, -8), c + Vector2(-3, 8), 1)
	check(path.size() > 0, "enemy path goes around the wall")


func test_capture_and_defeat() -> void:
	var gs := _state()
	var cap := gs.capital_of(1)
	for w in gs.units_of(1):
		gs.kill_unit(w)
	cap.hp = cap.max_hp * 0.2
	var ended := [-2]
	gs.match_over.connect(func(w): ended[0] = w)
	_spawn(gs, 0, "line_infantry", 6, cap.pos + Vector2(cap.footprint * 0.5 + 2.0, 0), "hold")
	gs.combat._tower_cd[cap.id] = 1e9
	_run(gs, 20.0)
	check(gs.over, "match ends when the last Settlement falls")
	eq(gs.winner, 0, "player 0 wins")
	eq(ended[0], 0, "match_over signal")
	eq(gs.buildings_of(1).size(), 0, "loser keeps no buildings")


func test_stress_500_units() -> void:
	var gs := _state()
	for p in gs.players:
		p.age = 1
		gs._refresh_units(p.id)
	var c := _neutral(gs)
	var types := ["spear", "ranged", "line_infantry", "light_cavalry", "heavy_cavalry"]
	for i in 250:
		var t: String = types[i % types.size()]
		var off := Vector2((i % 25) * 1.6, (i / 25) * 1.6)
		gs._spawn_unit(0, t, c + Vector2(-50, -8) + off).stance = "aggressive"
		gs._spawn_unit(1, t, c + Vector2(10, -8) + off).stance = "aggressive"
	var ids0: Array = []
	for u in gs.units_of(0):
		if u.is_military():
			ids0.append(u.id)
	gs.order_move(ids0, c + Vector2(20, 0), true)
	var t0 := Time.get_ticks_usec()
	var ticks := 300
	for i in ticks:
		gs.tick()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / ticks
	print("    500-unit stress: %.2f ms per tick, %d units left" % [ms, gs.units.size()])
	check(ms < 40.0, "500 units tick under 40 ms (%.2f ms)" % ms)
	check(gs.units.size() < 512, "units died in the fight")
