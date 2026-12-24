extends TestCase
## Every number and name the brief fixes must be present in data/ exactly.


func test_files_load() -> void:
	eq(DataDB.load_errors.size(), 0, "data load errors: " + str(DataDB.load_errors))
	for f in DataDB.FILES:
		check(not DataDB.raw[f].is_empty(), "data file empty: " + f)


func test_population() -> void:
	# Brief 5.3: 50, +15 per Civic, max 125.
	var expected := [50, 65, 80, 95, 110, 125, 125]
	for i in expected.size():
		eq(DataDB.pop_cap(i), expected[i], "pop cap after %d civics" % i)
	eq(int(DataDB.balance().population.unit_cost_siege), 2, "siege pop cost")
	eq(int(DataDB.balance().population.unit_cost_default), 1, "unit pop cost")


func test_settlement_limits() -> void:
	var expected := [1, 2, 3, 4, 5, 6, 6]
	for i in expected.size():
		eq(DataDB.settlement_limit(i, false), expected[i], "settlement limit after %d civics" % i)
	eq(DataDB.settlement_limit(5, true), 7, "Hall of Laws adds +1")
	check(bool(DataDB.balance().settlements.captured_count_above_limit), "captures count above the limit")
	check(not bool(DataDB.balance().settlements.can_be_destroyed_by_attack), "Settlements only captured")


func test_capital_hold() -> void:
	# Brief 6.2: 1-2 Settlements: 1 min, 3-4: 2 min, 5+: 3 min.
	var cases := {1: 60.0, 2: 60.0, 3: 120.0, 4: 120.0, 5: 180.0, 7: 180.0, 12: 180.0}
	for n in cases:
		eq(DataDB.capital_hold_seconds(n), cases[n], "hold time for %d settlements" % n)


func test_ages() -> void:
	var names := ["Age of Dawn", "Age of Bronze", "Age of Crowns", "Age of Powder", "Age of Steam"]
	var targets := [0, 6, 13, 21, 30]
	eq(DataDB.age_count(), 5, "five ages")
	for i in 5:
		eq(DataDB.age(i).name, names[i], "age name")
		eq(int(DataDB.age(i).target_arrival_min), targets[i], "pacing target")
		check(ResourceLoader.exists(DataDB.age(i).loading_background), "loading bg for " + names[i])
	eq(int(DataDB.raw.ages.advance_time_s), 60, "advance takes 60 s")
	eq(int(DataDB.age(0).research_time_s), 30, "Dawn research ~30 s")
	eq(int(DataDB.age(4).research_time_s), 60, "Steam research ~60 s")
	near(float(DataDB.raw.ages.unit_cost_growth_per_age), 0.15, 0.0001, "unit costs +15%/age")
	near(float(DataDB.raw.ages.border_growth_per_age), 0.10, 0.0001, "borders +10%/age")
	eq(DataDB.age(1).new_resources, ["ore"], "Ore in Bronze")
	eq(DataDB.age(2).new_resources, ["insight"], "Insight in Crowns")


func test_resources_unlock() -> void:
	eq(DataDB.unlocked_resources(0), ["harvest", "lumber", "coin"], "Dawn resources")
	eq(DataDB.unlocked_resources(1), ["harvest", "lumber", "coin", "ore"], "Bronze resources")
	eq(DataDB.unlocked_resources(2), ["harvest", "lumber", "coin", "ore", "insight"], "Crowns resources")


func test_researches() -> void:
	var table := {
		0: ["Tribal Council", "Stone Tools", "Hunting Spears"],
		1: ["City Law", "Coinage", "Bronze Armor"],
		2: ["Feudal Charter", "Scholarship", "Chivalry"],
		3: ["Royal Bureaucracy", "Banking", "Gunpowder Drill"],
		4: ["Industrial Cities", "Steam Engines", "Logistics"],
	}
	eq(DataDB.researches().size(), 15, "15 researches")
	for a in table:
		var rs: Array = DataDB.researches_for_age(a)
		eq(rs.size(), 3, "3 researches in age %d" % a)
		var cats := ["civic", "economy", "military"]
		for i in 3:
			eq(rs[i].name, table[a][i], "research name")
			eq(rs[i].category, cats[i], "research category")
		# Civic: +15 pop and +1 Settlement.
		var civic: Dictionary = rs[0]
		var pop := 0
		var sett := 0
		for e in civic.effects:
			if e.type == "pop_cap_add": pop = int(e.value)
			if e.type == "settlement_limit_add": sett = int(e.value)
		eq(pop, 15, civic.name + " pop")
		eq(sett, 1, civic.name + " settlement")
		# From Crowns onward researches also cost Insight.
		for r in rs:
			check((a >= 2) == r.cost.has("insight"), "%s insight cost rule" % r.name)
	var iw := DataDB.research("iron_will")
	eq(iw.name, "Iron Will", "capstone")
	check(bool(iw.requires_all), "Iron Will needs all 15")
	eq(float(iw.effects[0].value), 1.0, "Iron Will 1 s training")
	for res in ["harvest", "lumber", "coin", "ore", "insight"]:
		check(iw.cost.has(res), "Iron Will costs " + res)


func test_buildings() -> void:
	var ids := ["settlement", "archive", "field", "sawpit", "mineshaft", "mill", "timber_yard", "forge",
		"bazaar", "scholar_hall", "garrison", "paddock", "engine_works", "lookout", "wall", "bastion", "shrine", "monument"]
	for id in ids:
		check(not DataDB.building(id).is_empty(), "building " + id)
	var ages := {"settlement": 0, "archive": 0, "field": 0, "sawpit": 0, "mineshaft": 1, "mill": 0, "timber_yard": 0,
		"forge": 1, "bazaar": 0, "scholar_hall": 2, "garrison": 0, "paddock": 1, "engine_works": 1, "lookout": 0,
		"wall": 1, "bastion": 2, "shrine": 1, "monument": 1}
	for id in ages:
		eq(int(DataDB.building(id).age), ages[id], id + " age")
	eq(int(DataDB.building("field").limit.max), 5, "5 Fields per Settlement")
	eq(int(DataDB.building("field").worker_slots), 1, "Field 1 worker")
	for id in ["archive", "mill", "timber_yard", "forge", "scholar_hall", "bastion", "shrine", "monument"]:
		eq(int(DataDB.building(id).limit.max), 1, id + " 1 per Settlement")
	for id in ["garrison", "paddock", "engine_works"]:
		eq(int(DataDB.building(id).queue_max), 5, id + " queue 5")
		eq(DataDB.building(id).capture_rule, "destroy", id + " destroyed on capture")
	eq(int(DataDB.building("scholar_hall").scholar_slots), 4, "4 scholars")
	near(float(DataDB.balance().construction.demolish_refund), 0.5, 0.001, "demolish 50%")
	near(float(DataDB.balance().construction.cancel_refund), 1.0, 0.001, "cancel 100%")
	near(float(DataDB.balance().construction.builder_speed_mult["2"]), 1.7, 0.001, "2 builders 1.7x")
	near(float(DataDB.balance().construction.builder_speed_mult["4"]), 2.8, 0.001, "4 builders 2.8x")
	var transfer := ["settlement", "field", "sawpit", "mineshaft", "mill", "timber_yard", "forge", "archive", "bazaar", "scholar_hall", "shrine", "monument"]
	for id in transfer:
		check(id in DataDB.raw.buildings.capture_transfer, id + " transfers on capture")
	for id in ["lookout", "bastion"]:
		check(id in DataDB.raw.buildings.capture_destroy, id + " destroyed on capture")
	eq(DataDB.building("wall").capture_rule, "keep", "walls stay")
	check(bool(DataDB.building("lookout").fires_over_walls), "lookouts fire over walls")


func test_units() -> void:
	var lines := {
		"spear": ["Spearman", "Heavy Spearman", "Pikeman", "Pike Guard", "Bayonet Infantry"],
		"line_infantry": ["Clubman", "Swordsman", "Man-at-Arms", "Musketeer", "Rifleman"],
		"ranged": ["Slinger", "Archer", "Crossbowman", "Skirmisher", "Sharpshooter"],
		"light_cavalry": [null, "Horse Raider", "Light Cavalry", "Hussar", "Lancer"],
		"heavy_cavalry": [null, "Chariot", "Knight", "Cuirassier", "Dragoon"],
		"siege": [null, "Battering Ram", "Catapult", "Cannon", "Field Artillery"],
	}
	var buildings := {"spear": "garrison", "line_infantry": "garrison", "ranged": "garrison",
		"light_cavalry": "paddock", "heavy_cavalry": "paddock", "siege": "engine_works"}
	var times := {"spear": 10, "line_infantry": 10, "ranged": 10, "light_cavalry": 15, "heavy_cavalry": 15, "siege": 25}
	eq(DataDB.unit_lines().size(), 6, "6 unit lines")
	for id in lines:
		var l := DataDB.unit_line(id)
		eq(l.names, lines[id], id + " names")
		eq(l.building, buildings[id], id + " building")
		eq(int(l.train_time_s), times[id], id + " train time")
	eq(int(DataDB.unit_line("siege").pop), 2, "siege pop 2")
	check(not bool(DataDB.unit_line("siege").can_capture), "siege cannot capture")
	eq(int(DataDB.support_unit("worker").train_time_s), 8, "worker 8 s")
	eq(int(DataDB.support_unit("general").train_time_s), 20, "general 20 s")
	eq(int(DataDB.support_unit("general").age), 2, "general from Crowns")
	check(not bool(DataDB.support_unit("general").can_capture), "general cannot capture")
	eq(DataDB.unit_line("line_infantry").cost_dawn.keys(), ["harvest", "coin"], "Dawn line infantry costs Harvest + Coin")
	eq(DataDB.unit_line("line_infantry").cost.keys(), ["harvest", "ore"], "line infantry costs Harvest + Ore")
	eq(DataDB.unit_line("ranged").cost.keys(), ["lumber", "coin"], "ranged costs Lumber + Coin")
	eq(DataDB.unit_line("siege").cost.keys(), ["lumber", "ore"], "siege costs Lumber + Ore")
	# +15% per age.
	var c0 := DataDB.unit_cost("spear", 0)
	var c1 := DataDB.unit_cost("spear", 1)
	eq(c1.harvest, int(round(c0.harvest * 1.15)), "spear cost +15% in Bronze")
	eq(DataDB.unit_cost("line_infantry", 0).keys(), ["harvest", "coin"], "Dawn line infantry cost resources")
	eq(DataDB.unit_cost("light_cavalry", 1).harvest, 45, "cavalry base cost in its first age")
	eq(DataDB.raw.units.default_stance, "defensive", "default stance")


func test_nations() -> void:
	var expected := {
		"romans": ["Legionary", "line_infantry", 1, true],
		"greeks": ["Hoplite", "spear", 1, false],
		"persians": ["Immortal", "ranged", 1, false],
		"arabs": ["Camel Rider", "light_cavalry", 2, true],
		"turks": ["Janissary", "line_infantry", 3, false],
		"chinese": ["Fire Lancer", "ranged", 3, true],
		"japanese": ["Samurai", "line_infantry", 2, false],
		"norse": ["Berserker", "line_infantry", 2, false],
		"british": ["Redcoat", "line_infantry", 3, false],
		"americans": ["Frontier Rifleman", "line_infantry", 4, false],
	}
	eq(DataDB.nations().size(), 10, "10 nations")
	for id in expected:
		var n := DataDB.nation(id)
		var e: Array = expected[id]
		eq(n.unique_unit.name, e[0], id + " unique unit")
		eq(n.unique_unit.replaces[0], e[1], id + " replaces line")
		eq(int(n.unique_unit.replaces[1]), e[2], id + " unique unit age")
		eq(bool(n.free), e[3], id + " free flag")
		check(ResourceLoader.exists(n.emblem), id + " emblem file")
		check(ResourceLoader.exists(n.card), id + " card file")
		check(n.cities.size() >= 10, id + " has city names")
		# The unique unit must replace a unit that exists in that age.
		var line := DataDB.unit_line(e[1])
		check(line.names[e[2]] != null, id + " unique unit replaces an existing unit")
	eq(DataDB.nation("romans").cities.slice(0, 3), ["Roma", "Capua", "Ravenna"], "Roman cities")
	eq(DataDB.nation("arabs").cities.slice(0, 3), ["Dimashq", "Baghdad", "Qurtuba"], "Arab cities")
	near(DataDB.border_radius(0, "romans") / DataDB.border_radius(0, "greeks"), 1.2, 0.0001, "Romans borders +20%")
	near(DataDB.border_radius(1, "greeks") / DataDB.border_radius(0, "greeks"), 1.1, 0.0001, "borders +10% per age")


func test_monuments() -> void:
	var names := ["Great Granary", "Sun Colossus", "Hall of Laws", "Royal Library", "High Citadel", "Kings' Road",
		"Grand Arsenal", "Merchant Exchange", "War Academy", "Iron Foundry", "Great Railway", "Assembly of Nations"]
	eq(DataDB.monuments().size(), 12, "12 Monuments")
	for i in 12:
		eq(DataDB.monuments()[i].name, names[i], "monument name")
		eq(int(DataDB.monuments()[i].age), 1 + i / 3, "monument age")


func test_maps() -> void:
	var types: Array = DataDB.map_types().map(func(t): return t.name)
	eq(types, ["Continent", "Riverlands", "Highlands", "Desert Oasis"], "map types")
	var sizes: Array = DataDB.map_sizes().map(func(s): return s.name)
	eq(sizes, ["Small", "Medium", "Large"], "map sizes")
	eq(int(DataDB.raw.maps.max_players), 4, "max 4 players")


func test_ui_colors() -> void:
	var c := {"panel_slate": "#1B1F27", "gold_trim": "#C9A24A", "bronze": "#A86B32", "molten_orange": "#F28C28",
		"text_parchment": "#F3E9D2", "deep_navy": "#0E1220"}
	for k in c:
		eq(DataDB.ui().colors[k], c[k], k)
	var pc := ["#2F6FDE", "#D23B32", "#3BA552", "#E8C02F", "#8A4FD1", "#E8792B", "#22A6A0", "#E9E9E9"]
	eq(DataDB.player_colors().map(func(x): return x.hex), pc, "8 player colours")


func test_starting_resources() -> void:
	var std := DataDB.starting_resources("standard", 0)
	var low := DataDB.starting_resources("low", 0)
	var high := DataDB.starting_resources("high", 0)
	eq(low.lumber * 2, std.lumber, "low = half")
	eq(high.lumber, std.lumber * 2, "high = double")
	# Standard covers 1 Field + 1 Sawpit + 2 workers + the Archive.
	var need_l: int = int(DataDB.building("field").cost.lumber) + int(DataDB.building("sawpit").cost.lumber) + int(DataDB.building("archive").cost.lumber)
	var need_h: int = 2 * int(DataDB.support_unit("worker").cost.harvest)
	var need_c: int = int(DataDB.building("archive").cost.get("coin", 0))
	check(std.lumber >= need_l, "standard lumber covers Field+Sawpit+Archive")
	check(std.harvest >= need_h, "standard harvest covers 2 workers")
	check(std.coin >= need_c, "standard coin covers Archive")


func test_monetization() -> void:
	var m: Dictionary = DataDB.raw.monetization
	eq(m.product_id, "full_game_unlock", "product id")
	near(float(m.price_usd), 3.99, 0.001, "price")
	eq(m.free.nations, ["romans", "arabs", "chinese"], "free nations")
	eq(m.free.ages, ["dawn", "bronze"], "free ages")
	eq(int(m.free.max_ai), 1, "free 1 AI")
	eq(m.free.map_types, ["continent", "riverlands"], "free maps")
	eq(int(m.free.manual_save_slots), 1, "free 1 manual slot")
	eq(m.unlock_screen.headline, "Become an Iron Nation", "unlock headline")


func test_owner_assets_present() -> void:
	# Brief 3: 4 brand files + 41 art images.
	var dirs := {"res://assets/brand/": 4, "res://assets/art/backgrounds/": 8, "res://assets/art/portraits/": 13,
		"res://assets/art/emblems/": 10, "res://assets/art/cards/": 10}
	for d in dirs:
		var n := 0
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".png"):
				n += 1
		eq(n, dirs[d], "png count in " + d)
