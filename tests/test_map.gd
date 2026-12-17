extends TestCase
## Map generator: determinism, fair starts, walkable rivers (brief 14, 23).


func test_determinism() -> void:
	var a := MapGenerator.generate("continent", "small", 3, 4242)
	var b := MapGenerator.generate("continent", "small", 3, 4242)
	var c := MapGenerator.generate("continent", "small", 3, 4243)
	eq(a.checksum(), b.checksum(), "same seed -> same map")
	check(a.checksum() != c.checksum(), "different seed -> different map")
	eq(a.decorations.size(), b.decorations.size(), "same decorations")
	eq(a.nodes.size(), b.nodes.size(), "same resource nodes")


func test_fair_starts() -> void:
	for players in [2, 3, 4]:
		for size in ["small", "medium", "large"]:
			var m := MapGenerator.generate("continent", size, players, 1000 + players)
			eq(m.starts.size(), players, "start count")
			# Equal distance between neighbours and from the centre.
			var r0 := m.starts[0].length()
			var d0 := m.starts[0].distance_to(m.starts[1])
			for i in players:
				near(m.starts[i].length(), r0, 0.01, "%s %dp start radius" % [size, players])
				near(m.starts[i].distance_to(m.starts[(i + 1) % players]), d0, 0.01, "%s %dp neighbour distance" % [size, players])
			# Identical nearby resources per player.
			var per_player := {}
			for n in m.nodes:
				if int(n.owner_hint) >= 0:
					var key := "%s:%d" % [n.kind, n.slots]
					if not per_player.has(n.owner_hint):
						per_player[n.owner_hint] = []
					per_player[n.owner_hint].append(key)
			eq(per_player.size(), players, "%s %dp every player has resources" % [size, players])
			var ref: Array = per_player[0]
			ref.sort()
			for p in per_player:
				var list: Array = per_player[p]
				list.sort()
				eq(list, ref, "%s %dp player %d has the same resources" % [size, players, p])
			# A forest and an ore deposit close to each start, at equal distance.
			var cfg: Dictionary = DataDB.raw.maps
			for kind in ["forest", "ore_deposit"]:
				var dists := []
				for i in players:
					var best := INF
					for n in m.nodes:
						if n.kind == kind and int(n.owner_hint) == i:
							best = minf(best, m.starts[i].distance_to(n.pos))
					dists.append(best)
				var limit: float = float(cfg.start_forest_distance_m[1] if kind == "forest" else cfg.start_deposit_distance_m[1]) * 1.6
				for i in players:
					check(dists[i] <= limit, "%s %dp nearby %s (%.1f m)" % [size, players, kind, dists[i]])
					near(dists[i], dists[0], 0.05, "%s %dp equal %s distance" % [size, players, kind])


func test_rivers_walkable_and_clear_of_starts() -> void:
	for t in ["continent", "riverlands"]:
		for players in [2, 3, 4]:
			var m := MapGenerator.generate(t, "medium", players, 77 + players)
			check(m.rivers.size() > 0, t + " has rivers")
			var clear: float = float(DataDB.raw.maps.start_clear_radius_m)
			for line in m.rivers:
				for p in line:
					if m.in_bounds(p):
						check(m.is_walkable(p), "river point walkable")
				for s in m.starts:
					check(m.distance_to_river(s) > clear, "%s %dp river clear of start" % [t, players])
			# Shallow: the river bed is never deep.
			var min_h := INF
			for i in m.heights.size():
				if m.water[i] > 0.5:
					min_h = minf(min_h, m.heights[i])
			check(min_h > -8.0, "river bed is shallow (%.2f)" % min_h)


func test_start_area_buildable() -> void:
	var m := MapGenerator.generate("continent", "medium", 4, 9)
	var clear: float = float(DataDB.raw.maps.start_clear_radius_m)
	for s in m.starts:
		var h0 := m.height_at(s)
		var worst := 0.0
		for a in 16:
			for r in [4.0, 8.0, 12.0]:
				var p: Vector2 = s + Vector2(cos(a * TAU / 16.0), sin(a * TAU / 16.0)) * r
				worst = maxf(worst, absf(m.height_at(p) - h0))
		check(worst < 1.5, "start area is flat (%.2f m)" % worst)
		for n in m.nodes:
			check(s.distance_to(n.pos) > clear * 0.6, "no resource node on a start")


func test_all_types_generate() -> void:
	for t in ["continent", "riverlands", "highlands", "desert_oasis"]:
		for size in ["small", "large"]:
			var t0 := Time.get_ticks_msec()
			var m := MapGenerator.generate(t, size, 4, 5)
			var ms := Time.get_ticks_msec() - t0
			eq(m.heights.size(), m.res * m.res, t + " heights")
			check(m.nodes_of("forest").size() >= 4, t + " forests")
			check(m.nodes_of("ore_deposit").size() >= 4, t + " deposits")
			check(m.decorations.size() > 100, t + " decorations")
			check(ms < 20000, "%s %s generated in %d ms" % [t, size, ms])
			print("    map %-13s %-6s 4p: %5d ms, %d nodes, %d decorations" % [t, size, ms, m.nodes.size(), m.decorations.size()])


func test_rich_spots_in_middle() -> void:
	var m := MapGenerator.generate("continent", "large", 4, 31)
	check(m.rich_spots.size() >= 1, "rich spots exist")
	for n in m.nodes:
		if n.rich:
			check((n.pos as Vector2).length() < m.size_m * 0.2, "rich spot in contested middle")
			check(int(n.slots) > 5, "rich spot has more worker slots")
