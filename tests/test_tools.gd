extends TestCase
## Test-only tools: cheat and Sandbox (TestTools).


func _state(sandbox := false) -> GameState:
	var cfg := MatchConfig.default_config()
	cfg.players = 3
	cfg.sandbox = sandbox
	var m := MapGenerator.generate("continent", "small", 3, 4242)
	return GameState.create(m, cfg)


func test_cheat_adds_resources_and_lifts_limits() -> void:
	var gs := _state()
	var before := float(gs.player(0).stock.coin)
	TestTools.cheat(gs, 0)
	near(float(gs.player(0).stock.coin), before + 100000.0, 0.01, "coin")
	near(float(gs.player(0).stock.ore), 100000.0, 0.01, "ore even before Bronze")
	TestTools.cheat(gs, 0)
	check(float(gs.player(0).stock.harvest) >= 200000.0, "each tap adds 100k")
	check(gs.pop_cap(0) >= 9999, "no population limit")
	check(gs.settlement_limit(0) >= 99, "no Settlement limit")
	eq(gs.pop_cap(1), DataDB.pop_cap(0), "other players unchanged")


func test_cheat_reaches_every_age() -> void:
	var gs := _state(true)
	TestTools.cheat(gs, 0)
	var arch := gs._add_building(0, "archive", gs.capital_of(0).pos + Vector2(12, 0), true)
	for age in range(1, DataDB.age_count()):
		for r in DataDB.researches_for_age(age - 1):
			if gs.research_state(0, r.id) == "available":
				gs.start_research(arch.id, r.id)
				for i in 2000:
					gs.tick()
					if arch.research.is_empty():
						break
		var res := gs.start_advance(arch.id)
		check(res.get("ok", false), "advance to age %d: %s" % [age, res.get("reason", "")])
		for i in 1200:
			gs.tick()
			if gs.player(0).age >= age:
				break
		eq(gs.player(0).age, age, "reached age %d" % age)


func test_sandbox_has_no_enemies_and_no_end() -> void:
	var gs := _state(true)
	eq(gs.players.size(), 1, "only the human player")
	check(gs.sandbox, "sandbox flag")
	for i in 600:
		gs.tick()
	check(not gs.over, "no win screen")
	gs.defeat(0)
	check(not gs.over, "no lose screen")
