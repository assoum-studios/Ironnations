extends TestCase
## Milestone 4: Settlement rules, capture, Capital hold, defeat and allied
## victory, trade carts, Bazaar, Scholar Hall and Insight, Monuments.


func _state(players := 2, seed_value := 9090) -> GameState:
	var cfg := MatchConfig.default_config()
	cfg.players = players
	cfg.seed_value = seed_value
	var m := MapGenerator.generate("continent", "small", players, seed_value)
	return GameState.create(m, cfg)


func _run(gs: GameState, seconds: float) -> void:
	for i in int(seconds * 10.0):
		gs.tick()


## A finished second Settlement for pid, toward the map centre.
func _second_settlement(gs: GameState, pid: int, dist := 40.0) -> SimBuilding:
	var cap := gs.capital_of(pid)
	var p := gs.nav.nearest_free(cap.pos + (-cap.pos).normalized() * dist, pid)
	var s := gs._add_building(pid, "settlement", p, true)
	gs._update_push()
	return s


func _near(gs: GameState, s: SimBuilding, type: String, pid: int, off: Vector2) -> SimBuilding:
	return gs._add_building(pid, type, gs.nav.nearest_free(s.pos + off, pid), true)


func _soldiers(gs: GameState, pid: int, type: String, n: int, at: Vector2) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for i in n:
		var u := gs._spawn_unit(pid, type, at + Vector2((i % 3) * 1.2, (i / 3) * 1.2))
		u.stance = "hold"
		out.append(u)
	return out


func _clear_defenders(gs: GameState, pid: int) -> void:
	for u in gs.units.duplicate():
		if u.owner == pid:
			gs.kill_unit(u)


func _weaken(s: SimBuilding) -> void:
	s.hp = s.max_hp * 0.1
	s.last_damage_s = 1e9


# --- Settlements -------------------------------------------------------------------

func test_settlement_limit_and_hall_of_laws() -> void:
	var gs := _state()
	eq(gs.settlement_limit(0), 1, "starts at 1")
	var cap := gs.capital_of(0)
	var far := gs.nav.nearest_free(cap.pos + (-cap.pos).normalized() * 40.0, 0)
	check(gs._settlement_error(0, far).begins_with("Settlement limit"), "limit blocks a 2nd")
	gs.player(0).civics_done = 1
	eq(gs.settlement_limit(0), 2, "+1 per Civic")
	gs.player(0).age = 1
	var m := gs.place_monument(0, "hall_of_laws", gs.nav.nearest_free(cap.pos + Vector2(14, 0), 0))
	gs.player(0).stock.lumber = 5000
	gs.player(0).stock.coin = 5000
	gs.player(0).stock.ore = 5000
	m = gs.place_monument(0, "hall_of_laws", gs.nav.nearest_free(cap.pos + Vector2(14, 0), 0))
	check(m.ok, "Hall of Laws placed: %s" % m.get("reason", ""))
	var b := gs.get_building(int(m.get("id", -1)))
	b.progress = 1.0
	b.complete = true
	gs._on_completed(b, true)
	eq(gs.settlement_limit(0), 3, "Hall of Laws +1")


func test_settlement_never_in_foreign_land_and_spacing() -> void:
	var gs := _state()
	gs.player(0).civics_done = 3
	var enemy := gs.capital_of(1)
	var err := gs.placement_error(0, "settlement", enemy.pos + Vector2(12, 0), false)
	check(err != "", "no Settlement in enemy land (%s)" % err)
	var cap := gs.capital_of(0)
	err = gs.placement_error(0, "settlement", cap.pos + Vector2(10, 0), false)
	check(err != "", "too close / not at the edge (%s)" % err)


func test_settlement_cannot_be_destroyed_and_demolish_rule() -> void:
	var gs := _state()
	var s := _second_settlement(gs, 0)
	gs.damage_building(s.id, 1e9)
	check(gs.get_building(s.id) != null and s.hp >= 1.0, "attack never destroys a Settlement")
	var f := _near(gs, s, "mill", 0, Vector2(9, 0))
	var g := _near(gs, s, "garrison", 0, Vector2(-10, 0))
	g.settlement_id = s.id
	check(not gs.demolish(s.id).ok, "economy building still standing")
	gs.demolish(f.id)
	check(gs.demolish(s.id).ok, "military buildings do not block demolishing")
	check(not gs.demolish(gs.capital_of(0).id).ok, "the Capital can never be demolished")


# --- Capture -----------------------------------------------------------------------

func test_capture_transfer_destroy_and_walls() -> void:
	var gs := _state()
	var s := _second_settlement(gs, 1)
	var mill := _near(gs, s, "mill", 1, Vector2(9, 0))
	var bazaar := _near(gs, s, "bazaar", 1, Vector2(0, 10))
	var lookout := _near(gs, s, "lookout", 1, Vector2(-8, 0))
	var wall := _near(gs, s, "wall", 1, Vector2(0, -10))
	for b in [mill, bazaar, lookout, wall]:
		b.settlement_id = s.id
	gs.capture_settlement(s, 0)
	eq(s.owner, 0, "Settlement changes owner")
	eq(mill.owner, 0, "Mill transfers")
	eq(bazaar.owner, 0, "Bazaar transfers")
	eq(wall.owner, 0, "walls stay and change owner")
	check(gs.get_building(lookout.id) == null, "Lookout destroyed")
	check(not s.is_capital, "a captured Settlement is not a Capital")


func test_capture_needs_eligible_units_and_low_health() -> void:
	var gs := _state()
	var s := _second_settlement(gs, 1)
	_clear_defenders(gs, 1)
	var ring := s.pos + Vector2(0, s.footprint * 0.5 + 2.0)
	for u in _soldiers(gs, 0, "siege", 2, ring):
		u.stance = "hold"
	gs._spawn_unit(0, "worker", ring)
	_weaken(s)
	_run(gs, 15.0)
	eq(s.owner, 1, "siege and workers cannot capture")
	_soldiers(gs, 0, "spear", 3, ring)
	s.hp = s.max_hp
	_run(gs, 12.0)
	eq(s.owner, 1, "no capture at full health")
	_weaken(s)
	_run(gs, 12.0)
	eq(s.owner, 0, "spears capture a weakened Settlement")


# --- Capital hold ------------------------------------------------------------------

func test_capital_hold_brackets() -> void:
	var gs := _state()
	near(gs.expansion.hold_time(1), 60.0, 0.01, "1-2 Settlements: 1 min")
	near(gs.expansion.hold_time(2), 60.0, 0.01, "")
	near(gs.expansion.hold_time(3), 120.0, 0.01, "3-4: 2 min")
	near(gs.expansion.hold_time(5), 180.0, 0.01, "5+: 3 min")


func test_capital_hold_conquers_the_nation() -> void:
	var gs := _state(3)
	var s2 := _second_settlement(gs, 1)
	var cap1 := gs.capital_of(1)
	gs.capture_settlement(cap1, 0)
	var h := gs.expansion.hold_for(1)
	check(not h.is_empty(), "countdown started")
	near(float(h.get("total", 0.0)), 60.0, 0.01, "2 Settlements: 60 s")
	eq(int(h.get("captor", -1)), 0, "captor")
	check(not gs.expansion.hold_for(0).is_empty(), "countdown shows for the captor too")
	check(gs.capital_of(1) == null, "victim has no Capital while it is held")
	check(not gs.player(1).defeated, "not defeated yet")
	_clear_defenders(gs, 1)
	_run(gs, 61.0)
	check(gs.player(1).defeated, "defeated after the hold")
	eq(s2.owner, 0, "all its Settlements go to the captor")
	check(not gs.over, "a third nation is still alive")


func test_capital_retaken_stops_countdown() -> void:
	var gs := _state(3)
	_second_settlement(gs, 1)
	var cap1 := gs.capital_of(1)
	gs.capture_settlement(cap1, 0)
	_run(gs, 20.0)
	gs.capture_settlement(cap1, 1)
	check(gs.expansion.hold_for(1).is_empty(), "countdown stopped")
	check(cap1.is_capital, "Capital again")
	_run(gs, 60.0)
	check(not gs.player(1).defeated, "nation survives")


func test_capital_only_settlement_falls_at_once() -> void:
	var gs := _state(3)
	gs.capture_settlement(gs.capital_of(1), 0)
	check(gs.player(1).defeated, "no Settlement left: defeated at once")


# --- Defeat leftovers and victory -----------------------------------------------------

func test_leftovers_idle_and_cannot_capture() -> void:
	var gs := _state(3)
	var left := _soldiers(gs, 1, "spear", 3, gs.capital_of(1).pos + Vector2(14, 0))
	gs.capture_settlement(gs.capital_of(1), 0)
	check(gs.player(1).defeated, "defeated")
	for u in left:
		check(gs.get_unit(u.id) != null, "leftover unit stays")
		check(not u.can_capture, "leftovers cannot capture")
		eq(u.state, SimUnit.State.IDLE, "leftovers idle")


func test_last_nation_wins() -> void:
	var gs := _state(2)
	var res := [-2]
	gs.match_over.connect(func(w: int) -> void: res[0] = w)
	gs.capture_settlement(gs.capital_of(1), 0)
	check(gs.over, "match over")
	eq(res[0], 0, "player 0 wins")
	eq(gs.winners, [0], "one winner")


func test_allied_victory() -> void:
	var gs := _state(3)
	gs.player(0).team = 1
	gs.player(2).team = 1
	check(not gs.combat.hostile(0, 2), "allies are not hostile")
	check(gs.combat.hostile(0, 1), "others are")
	gs.capture_settlement(gs.capital_of(1), 0)
	check(gs.over, "only allies left: match over")
	eq(gs.winners.size(), 2, "both allies win")
	eq(gs.winner, 0, "the human is reported as winner")


func test_human_defeat_ends_match() -> void:
	var gs := _state(3)
	var res := [-2]
	gs.match_over.connect(func(w: int) -> void: res[0] = w)
	gs.capture_settlement(gs.capital_of(0), 1)
	check(gs.over, "over when the human is out")
	eq(res[0], -1, "lose")


# --- Trade carts -------------------------------------------------------------------

func test_trade_cart_limit_route_and_income() -> void:
	var gs := _state()
	var cap := gs.capital_of(0)
	var bz := _near(gs, cap, "bazaar", 0, Vector2(12, 0))
	gs.player(0).stock.lumber = 1000
	gs.player(0).stock.coin = 1000
	check(gs.train_error(bz.id, "trade_cart") != "", "Capital only = 0 carts")
	var s := _second_settlement(gs, 0, 60.0)
	eq(gs.expansion.cart_limit(0), 1, "1 per non-capital Settlement")
	check(gs.train(bz.id, "trade_cart").ok, "train a cart")
	check(gs.train_error(bz.id, "trade_cart") != "", "limit counts the queue")
	_run(gs, 12.0)
	var carts := gs.units_of(0, "trade_cart")
	eq(carts.size(), 1, "cart trained")
	var c := carts[0]
	eq(c.route_sid, s.id, "auto-route to the far Settlement")
	var before := float(gs.player(0).raw_income.coin)
	check(gs.expansion.trade_income(0) > 0.0, "carts earn Coin")
	check(before > float(DataDB.raw.resources.capital_tax_coin_per_min) + 10.0, "income includes trade (%.1f)" % before)
	var start := c.pos
	_run(gs, 20.0)
	check(c.pos.distance_to(start) > 5.0, "cart travels")
	var far := gs.expansion.route_rate(0, 100.0, 3.5)
	var short := gs.expansion.route_rate(0, 50.0, 3.5)
	check(far > short, "longer routes pay more per minute")
	gs.kill_unit(c)
	_run(gs, 0.2)
	near(gs.expansion.trade_income(0), 0.0, 0.01, "a raided cart earns nothing")


func test_trade_counts_toward_coin_cap() -> void:
	var gs := _state()
	var cap := gs.capital_of(0)
	var bz := _near(gs, cap, "bazaar", 0, Vector2(12, 0))
	gs.player(0).stock.lumber = 1000
	gs.player(0).stock.coin = 1000
	_second_settlement(gs, 0, 80.0)
	gs.train(bz.id, "trade_cart")
	_run(gs, 12.0)
	check(float(gs.player(0).income.coin) <= gs.cap(0, "coin") + 0.01, "income never above the Coin cap")


# --- Bazaar ------------------------------------------------------------------------

func test_market_behaviour() -> void:
	var gs := _state()
	var cap := gs.capital_of(0)
	_near(gs, cap, "bazaar", 0, Vector2(12, 0))
	gs.player(0).stock.coin = 5000
	var p0 := gs.market.price("lumber", true)
	check(gs.trade(0, "lumber", true).ok, "buy works")
	check(gs.market.price("lumber", true) > p0, "buying raises the price")
	var s0 := gs.market.price("harvest", false)
	gs.player(0).stock.harvest = 1000
	gs.trade(0, "harvest", false)
	check(gs.market.price("harvest", false) < s0, "selling lowers the price")
	check(gs.market.price("ore", true) > gs.market.price("ore", false), "buy price above sell price")
	var high := gs.market.price("lumber", true)
	_run(gs, 240.0)
	check(gs.market.price("lumber", true) < high, "prices drift back")
	gs.trade(1, "lumber", true)  # player 1 has no Bazaar
	var m2 := _state()
	m2.player(1).stock.coin = 5000
	_near(m2, m2.capital_of(1), "bazaar", 1, Vector2(12, 0))
	var before := m2.market.price("lumber", true)
	m2.trade(1, "lumber", true)
	check(m2.market.price("lumber", true) > before, "the market is shared: anyone's trade moves it")


# --- Scholar Hall and Insight ------------------------------------------------------

func test_scholar_hall_insight() -> void:
	var gs := _state()
	gs.player(0).age = 2
	var hall := _near(gs, gs.capital_of(0), "scholar_hall", 0, Vector2(12, 0))
	gs.player(0).stock.coin = 2000
	for i in 4:
		check(gs.train(hall.id, "scholar").ok, "scholar %d" % i)
	check(gs.train_error(hall.id, "scholar") != "", "holds 4 scholars")
	_run(gs, 45.0)
	eq(hall.scholars, 4, "4 scholars inside")
	check(float(gs.player(0).income.insight) > 0.0, "Insight income")
	var ins := float(gs.player(0).stock.insight)
	check(ins > 0.0, "Insight stock grows (%.1f)" % ins)
	gs.capture_settlement(gs.get_building(gs.capital_of(0).id), 1)


# --- Monuments ---------------------------------------------------------------------

func _rich(gs: GameState, pid: int) -> void:
	for k in gs.player(pid).stock:
		gs.player(pid).stock[k] = 20000.0
	gs.player(pid).age = 2


func _finish(gs: GameState, b: SimBuilding) -> void:
	b.progress = 1.0
	b.complete = true
	gs._on_completed(b, true)


func test_monument_race_and_uniqueness() -> void:
	var gs := _state()
	_rich(gs, 0)
	_rich(gs, 1)
	var a := gs.place_monument(0, "great_granary", gs.nav.nearest_free(gs.capital_of(0).pos + Vector2(14, 0), 0))
	var b := gs.place_monument(1, "great_granary", gs.nav.nearest_free(gs.capital_of(1).pos + Vector2(14, 0), 1))
	check(a.ok and b.ok, "both may build the same Monument at once")
	var coin_before := float(gs.player(1).stock.coin)
	var cost := gs.expansion.monument_cost(1, "great_granary")
	_finish(gs, gs.get_building(a.id))
	check(gs.get_building(b.id) == null, "the loser's site is cancelled")
	near(float(gs.player(1).stock.coin), coin_before + float(cost.coin) * 0.5, 0.5, "partial refund")
	check(gs.expansion.monument_error(1, "great_granary") != "", "nobody else can build it")
	check(gs.expansion.monument_error(0, "great_granary") != "", "not even the owner again")
	gs.damage_building(a.id, 1e9)
	check(gs.get_building(a.id) == null, "a Monument can be destroyed")
	check(gs.expansion.monument_error(1, "great_granary") != "", "still unique after it is destroyed")


func test_monument_bonuses_and_capture() -> void:
	var gs := _state()
	_rich(gs, 0)
	var cap := gs.capital_of(0)
	var base_cap := gs.cap(0, "harvest")
	var r := gs.place_monument(0, "great_granary", gs.nav.nearest_free(cap.pos + Vector2(14, 0), 0))
	var mon := gs.get_building(r.id)
	_finish(gs, mon)
	near(gs.cap(0, "harvest"), base_cap + float(DataDB.resource("harvest").base_cap_per_age[2]) * 0.2, 0.5, "+20% Harvest cap")
	# Crowns: High Citadel raises building health
	var hp0 := cap.max_hp
	var s := _second_settlement(gs, 0, 45.0)
	var r2 := {}
	for k in 16:
		var sp := s.pos + Vector2.from_angle(TAU * k / 16.0) * 12.0
		if gs.placement_error(0, "monument", sp, false) == "":
			r2 = gs.place_monument(0, "high_citadel", sp)
			break
	check(r2.ok, "High Citadel placed: %s" % r2.get("reason", ""))
	var cit := gs.get_building(int(r2.get("id", -1)))
	if cit == null:
		return
	_finish(gs, cit)
	near(cap.max_hp, hp0 * 1.25, 1.0, "buildings +25% health")
	# Capture the Settlement holding the Citadel: the bonus changes hands.
	cit.settlement_id = s.id
	gs.capture_settlement(s, 1)
	eq(cit.owner, 1, "Monument captured with its Settlement")
	near(cap.max_hp, hp0, 1.0, "old owner loses the bonus")
	check(gs.expansion.effect(1, "building_hp_mult:all", 1.0) > 1.2, "captor gets it")


func test_one_monument_per_settlement() -> void:
	var gs := _state()
	_rich(gs, 0)
	var cap := gs.capital_of(0)
	var a := gs.place_monument(0, "great_granary", gs.nav.nearest_free(cap.pos + Vector2(14, 0), 0))
	check(a.ok, "first")
	var b := gs.place_monument(0, "sun_colossus", gs.nav.nearest_free(cap.pos + Vector2(-14, 0), 0))
	check(not b.ok, "second in the same Settlement refused (%s)" % b.get("reason", ""))
	check(not gs.place_building(0, "monument", cap.pos + Vector2(0, 14)).ok, "needs a Monument choice")


func test_royal_library_speeds_research() -> void:
	var gs := _state()
	_rich(gs, 0)
	var cap := gs.capital_of(0)
	var r := gs.place_monument(0, "royal_library", gs.nav.nearest_free(cap.pos + Vector2(14, 0), 0))
	_finish(gs, gs.get_building(r.id))
	var arch := _near(gs, cap, "archive", 0, Vector2(-12, 0))
	var rid := ""
	for x in DataDB.researches_for_age(2):
		rid = x.id
		break
	gs.start_research(arch.id, rid)
	near(float(arch.research.total), float(DataDB.age(2).research_time_s) * 0.8, 0.01, "research 20% faster")
