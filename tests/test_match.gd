extends TestCase
## Milestone 3: a scripted AI-vs-AI match with fights and an ending.


func test_ai_match_has_fight_and_ending() -> void:
	var cfg := MatchConfig.default_config()
	cfg.players = 2
	cfg.seed_value = 4242
	cfg.early_peace_min = 0
	MatchConfig.current = cfg
	var m := MapGenerator.generate("continent", "small", 2, cfg.seed_value)
	var gs := GameState.create(m, cfg)
	var bots: Array[ArmyBot] = [ArmyBot.new(gs, 0, "hard"), ArmyBot.new(gs, 1, "normal")]
	var deaths := [0, 0]
	var first_fight := [-1.0]
	var on_died := func(u: SimUnit):
		deaths[u.owner] += 1
		if u.is_military() and first_fight[0] < 0.0:
			first_fight[0] = gs.time_s
	gs.unit_died.connect(on_died)
	var limit := int(45.0 * 60.0 / gs.tick_dt)
	var last_print := 0.0
	for i in limit:
		for b in bots:
			b.update(gs.tick_dt)
		gs.tick()
		if gs.time_s - last_print >= 300.0:
			last_print = gs.time_s
			print("    t=%d min  army %d/%d  workers %d/%d  age %d/%d  modes %d/%d" % [int(gs.time_s / 60.0),
				bots[0].army().size(), bots[1].army().size(), gs.units_of(0, "worker").size(), gs.units_of(1, "worker").size(),
				gs.players[0].age, gs.players[1].age, bots[0].mode, bots[1].mode])
		if gs.over:
			break
	print("    match: first military death %.1f min, deaths %d/%d, winner %d at %.1f min" % [first_fight[0] / 60.0, deaths[0], deaths[1], gs.winner, gs.time_s / 60.0])
	MatchConfig.current = null
	gs.unit_died.disconnect(on_died)
	check(first_fight[0] > 0.0, "armies fought")
	check(deaths[0] + deaths[1] >= 10, "at least 10 units died")
	check(gs.over, "the match ended")
	check(gs.winner in [0, 1], "one player won")
