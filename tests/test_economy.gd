extends TestCase
## Milestone 2: economy rules and a scripted economy run reaching Crowns.


func _new_state(players: int = 2, seed_value: int = 777) -> GameState:
	var cfg := MatchConfig.default_config()
	cfg.players = players
	cfg.seed_value = seed_value
	var m := MapGenerator.generate("continent", "small", players, seed_value)
	return GameState.create(m, cfg)


func _spot(gs: GameState, pid: int, type: String) -> Vector2:
	return EconomyBot.new(gs, pid).find_spot(type)


func test_match_start() -> void:
	var gs := _new_state()
	eq(gs.players.size(), 2, "players")
	for p in gs.players:
		eq(gs.settlements_of(p.id).size(), 1, "one Settlement")
		check(gs.capital_of(p.id) != null and gs.capital_of(p.id).complete, "Capital built")
		eq(gs.units_of(p.id, "worker").size(), 6, "6 workers")
		eq(gs.pop_cap(p.id), 50, "pop cap 50")
		eq(gs.pop_used(p.id), 6, "pop used")
		eq(gs.settlement_limit(p.id), 1, "settlement limit")
		near(float(p.stock.lumber), 200.0, 0.01, "start lumber")
	eq(gs.capital_of(0).name, "Roma", "Romans' Capital name")
	check(gs.capital_of(0).max_hp > float(DataDB.building("settlement").hp), "Capital +50% health")


func test_borders_and_placement() -> void:
	var gs := _new_state()
	var cap := gs.capital_of(0)
	var r := gs.border_radius(0)
	near(r, 26.0 * 1.2, 0.01, "Roman border +20%")
	eq(gs.territory_owner(cap.pos + Vector2(r * 0.5, 0)), 0, "inside own land")
	eq(gs.territory_owner(cap.pos + Vector2(r + 3.0, 0)), -1, "outside land")
	eq(gs.placement_error(0, "field", cap.pos), "Too close to another building", "overlap")
	eq(gs.placement_error(0, "field", cap.pos + (cap.pos * -1.0).normalized() * (r + 6.0)), "Must be inside your borders", "outside borders")
	eq(gs.placement_error(0, "mineshaft", cap.pos + Vector2(12, 0)), "Requires Age of Bronze", "age lock")
	var far := cap.pos + Vector2(14, 0)
	var err := gs.placement_error(0, "sawpit", far)
	check(err != "", "sawpit needs a forest (%s)" % err)
	var spot := _spot(gs, 0, "sawpit")
	check(spot != Vector2.INF, "found a sawpit spot by the start forest")
	eq(gs.placement_error(0, "sawpit", spot), "", "sawpit spot valid")


func test_construction_and_refunds() -> void:
	var gs := _new_state()
	var p := gs.player(0)
	var spot := _spot(gs, 0, "field")
	var w := gs.units_of(0, "worker")
	var before := float(p.stock.lumber)
	var res := gs.place_building(0, "field", spot, [w[0].id])
	check(res.ok, "field placed: %s" % res.reason)
	near(float(p.stock.lumber), before - 50.0, 0.01, "paid 50 Lumber")
	var cancel := gs.demolish(res.id)
	check(cancel.ok, "cancel construction")
	near(float(p.stock.lumber), before, 0.01, "100% refund on cancel")
	eq(w[0].state, SimUnit.State.IDLE, "builder idle after cancel")
	res = gs.place_building(0, "field", spot, [w[0].id, w[1].id])
	for i in 600:
		gs.tick()
		if gs.get_building(res.id).complete:
			break
	var b := gs.get_building(res.id)
	check(b.complete, "field finished")
	# 15 s alone; 2 builders at 1.7x ≈ 8.8 s plus walking.
	check(gs.time_s < 15.0, "two builders faster than one (%.1f s)" % gs.time_s)
	var working := 0
	for u in gs.units:
		if u.task_id == b.id:
			working += 1
	eq(working, 1, "only 1 builder stays to work the 1-slot Field")
	var lumber := float(p.stock.lumber)
	var d := gs.demolish(b.id)
	check(d.ok, "demolish")
	near(float(p.stock.lumber), lumber + 25.0, 0.01, "50% refund on demolish")
	check(not gs.demolish(gs.capital_of(0).id).ok, "Capital cannot be demolished")


func test_gathering_caps() -> void:
	var gs := _new_state()
	var p := gs.player(0)
	p.stock.lumber = 5000.0
	var ws := gs.units_of(0, "worker")
	var spot := _spot(gs, 0, "field")
	var f := gs.place_building(0, "field", spot, [ws[0].id])
	for i in 400:
		gs.tick()
	check(gs.get_building(f.id).complete, "field done")
	gs._update_income()
	near(float(p.income.harvest), 24.0, 0.01, "1 farmer = 24 Harvest/min")
	near(float(p.income.coin), 18.0, 0.01, "Capital tax")
	# Saturate lumber: caps stop extra workers from adding income.
	near(gs.cap(0, "lumber"), 120.0, 0.01, "Dawn lumber cap")
	p.raw_income.lumber = 0.0
	var sp := _spot(gs, 0, "sawpit")
	var s := gs.place_building(0, "sawpit", sp, [ws[1].id, ws[2].id, ws[3].id])
	for i in 600:
		gs.tick()
	var sb := gs.get_building(s.id)
	check(sb.complete and sb.slots >= 3, "sawpit with slots")
	check(float(p.income.lumber) > 0.0 and float(p.income.lumber) <= gs.cap(0, "lumber"), "lumber income under cap")
	# Fake a big crew to check the cap clamp.
	p.raw_income.lumber = 999.0
	gs._update_income()
	check(float(p.income.lumber) <= 120.0 + 0.01, "income clamped to cap")
	# Timber Yard: rate bonus and small cap raise.
	var ty := gs.place_building(0, "timber_yard", _spot(gs, 0, "timber_yard"), [ws[4].id, ws[5].id])
	check(ty.ok, "timber yard placed: %s" % ty.reason)
	for i in 800:
		gs.tick()
	near(gs.cap(0, "lumber"), 120.0 * 1.05, 0.01, "cap raise +5%")


func test_research_and_advance() -> void:
	var gs := _new_state()
	var p := gs.player(0)
	for k in p.stock:
		p.stock[k] = 9000.0
	var ws := gs.units_of(0, "worker")
	var a := gs.place_building(0, "archive", _spot(gs, 0, "archive"), [ws[0].id, ws[1].id, ws[2].id])
	check(a.ok, "archive placed")
	eq(gs.research_error(a.id, "tribal_council"), "Needs a finished Archive", "needs finished archive")
	for i in 600:
		gs.tick()
	check(gs.get_building(a.id).complete, "archive done")
	eq(gs.advance_error(a.id), "Finish all 3 researches of this age first", "advance locked")
	check(gs.start_research(a.id, "tribal_council").ok, "start civic")
	eq(gs.research_error(a.id, "stone_tools"), "This Archive is busy", "one research per archive")
	var coin := float(p.stock.coin)
	gs.cancel_research(a.id)
	check(float(p.stock.coin) >= coin, "cancel refunds")
	gs.start_research(a.id, "tribal_council")
	for i in 310:
		gs.tick()
	check(p.has_research("tribal_council"), "civic done after ~30 s")
	eq(gs.pop_cap(0), 65, "+15 pop")
	eq(gs.settlement_limit(0), 2, "+1 Settlement")
	gs.start_research(a.id, "stone_tools")
	for i in 310:
		gs.tick()
	near(gs.cap(0, "harvest"), 120.0 * 1.3, 0.01, "Stone Tools +30%")
	gs.start_research(a.id, "hunting_spears")
	for i in 310:
		gs.tick()
	check(gs.start_advance(a.id).ok, "advance started")
	check(p.advancing, "advancing flag (rivals see it)")
	eq(gs.research_error(a.id, "city_law"), "This Archive is busy", "archive busy while advancing")
	for i in 590:
		gs.tick()
	eq(p.age, 0, "still Dawn before 60 s")
	for i in 15:
		gs.tick()
	eq(p.age, 1, "Bronze after 60 s")
	check(DataDB.unlocked_resources(p.age).has("ore"), "Ore unlocked")
	check(gs.cap(0, "ore") > 0.0, "ore cap")
	near(gs.border_radius(0), 26.0 * 1.2 * 1.1, 0.01, "borders +10%")


func test_settlement_limit() -> void:
	var gs := _new_state()
	var p := gs.player(0)
	p.stock.lumber = 5000
	p.stock.coin = 5000
	var cap := gs.capital_of(0)
	var out := cap.pos + (cap.pos * -1.0).normalized() * (gs.border_radius(0) + 8.0)
	check(gs.placement_error(0, "settlement", out).begins_with("Settlement limit"), "limit 1 at start")
	gs._apply_research(p, DataDB.research("tribal_council"))
	var e := gs.placement_error(0, "settlement", out)
	check(e == "" or e == "Blocked by a forest" or e == "Blocked by rocks" or e == "Ground too steep", "edge placement allowed: %s" % e)
	eq(gs.placement_error(0, "settlement", cap.pos + Vector2(gs.border_radius(0) + 40.0, 0)) != "", true, "far away refused")


func test_training_and_pop() -> void:
	var gs := _new_state()
	var p := gs.player(0)
	p.stock.harvest = 9000
	var cap := gs.capital_of(0)
	for i in 5:
		check(gs.train(cap.id, "worker").ok, "queue %d" % i)
	eq(gs.train_error(cap.id, "worker"), "Queue full", "queue max 5")
	eq(gs.pop_used(0), 11, "queued units reserve population")
	var h := float(p.stock.harvest)
	gs.cancel_train(cap.id, 4)
	near(float(p.stock.harvest), h + 40.0, 0.01, "train cancel refund")
	for i in 90:
		gs.tick()
	eq(gs.units_of(0, "worker").size(), 7, "one worker trained in 8 s")
	# Population cap
	cap.queue.clear()
	while gs.pop_used(0) < 50:
		gs._spawn_unit(0, "worker", cap.pos)
	eq(gs.train_error(cap.id, "worker"), "Population limit reached", "pop cap blocks training")


func test_auto_repair() -> void:
	var gs := _new_state()
	var cap := gs.capital_of(0)
	gs.damage_building(cap.id, 500.0)
	var hp := cap.hp
	for i in 50:
		gs.tick()
	near(cap.hp, hp, 0.01, "no repair while recently attacked")
	for i in 100:
		gs.tick()
	check(cap.hp > hp, "repairs after the delay")
	gs.damage_building(cap.id, 99999.0)
	check(gs.get_building(cap.id) != null and cap.hp >= 1.0, "Settlements are never destroyed by attack")


func test_market() -> void:
	var gs := _new_state()
	var p := gs.player(0)
	eq(gs.trade(0, "lumber", false).reason, "Needs a finished Bazaar", "needs bazaar")
	p.stock.lumber = 5000
	var b := gs._add_building(0, "bazaar", gs.capital_of(0).pos + Vector2(12, 0), true)
	check(b.complete, "bazaar")
	var sell := gs.market.price("lumber", false, gs.spread_mult(0))
	var buy := gs.market.price("lumber", true, gs.spread_mult(0))
	check(buy > sell, "buy price above sell price")
	var c := float(p.stock.coin)
	check(gs.trade(0, "lumber", false).ok, "sell lumber")
	near(float(p.stock.coin), c + sell, 0.01, "got coin")
	check(gs.market.price("lumber", false) < sell, "selling lowers the price")
	for i in 6000:
		gs.market.tick(0.1)
	near(float(gs.market.mult.lumber), 1.0, 0.01, "price drifts back")
	eq(gs.trade(0, "ore", true).reason, "Ore is not unlocked yet", "ore locked in Dawn")
	var arab := gs.player(1)
	check(gs.spread_mult(1) < 1.0 and arab.nation == "arabs", "Arabs get better prices")


func test_determinism() -> void:
	var sums := []
	for run in 2:
		var gs := _new_state(3, 4242)
		var bots := []
		for p in gs.players:
			bots.append(EconomyBot.new(gs, p.id))
		for i in 1200:
			for bot in bots:
				bot.update(gs.tick_dt)
			gs.tick()
		sums.append(gs.checksum())
	eq(sums[0], sums[1], "same seed, same commands → same state")


func test_scripted_run_reaches_crowns() -> void:
	var gs := _new_state(2, 20261217)
	var bot := EconomyBot.new(gs, 0)
	var p := gs.player(0)
	var minutes_limit := 22.0
	while gs.time_s < minutes_limit * 60.0 and p.age < 2:
		bot.update(gs.tick_dt)
		gs.tick()
	var bronze := p.age_reached_s[1] / 60.0 if p.age_reached_s.size() > 1 else -1.0
	var crowns := p.age_reached_s[2] / 60.0 if p.age_reached_s.size() > 2 else -1.0
	print("    scripted run: Bronze at %.1f min, Crowns at %.1f min, %d workers, %d buildings" % [bronze, crowns, gs.units_of(0, "worker").size(), gs.buildings_of(0).size()])
	eq(p.age, 2, "reached Crowns within %d min" % int(minutes_limit))
	check(bronze > 3.0 and bronze < 12.0, "Bronze pacing (target 6 min, tuned in M9) (%.1f)" % bronze)
	check(crowns > 8.0 and crowns < 22.0, "Crowns pacing (target 13 min, tuned in M9) (%.1f)" % crowns)
	# Crowns researches need Insight: a Scholar Hall must work.
	var steps := 0
	while gs.time_s < 40.0 * 60.0 and p.researches_done.size() < 9:
		bot.update(gs.tick_dt)
		gs.tick()
		steps += 1
	print("    all 9 researches at %.1f min" % (gs.time_s / 60.0))
	eq(p.researches_done.size(), 9, "all 9 Dawn–Crowns researches done")
	eq(gs.pop_cap(0), 95, "pop cap after 3 civics")
	eq(gs.settlement_limit(0), 4, "settlement limit after 3 civics")
