class_name MapGenerator
extends RefCounted
## Seeded random map generator (brief 14). Continent is complete in milestone 1;
## Riverlands reuses the same pipeline with more rivers; Highlands and Desert
## Oasis parameters exist in data/maps.json and are finished in milestone 9.
##
## Fairness: every player's nearby resources are generated ONCE in a local
## frame (relative to the start, facing the map centre) and then rotated to
## each start, so all players get the same forest, ore and Field space.

const TAU_F := TAU


static func generate(type_id: String, size_id: String, players: int, p_seed: int) -> MapData:
	var mt: Dictionary = DataDB.map_type(type_id)
	var ms: Dictionary = DataDB.map_size(size_id)
	var cfg: Dictionary = DataDB.raw.maps
	assert(not mt.is_empty() and not ms.is_empty(), "Unknown map type/size")
	players = clampi(players, int(cfg.min_players), int(cfg.max_players))

	var m := MapData.new()
	m.seed_value = p_seed
	m.type_id = type_id
	m.size_id = size_id
	m.player_count = players
	m.size_m = float(ms.size_m)
	m.cell_m = float(cfg.grid_cell_m)
	m.res = int(m.size_m / m.cell_m) + 1
	m.river_width_m = float(mt.river_width_m)

	var rng := GameRNG.new(p_seed)
	_place_starts(m, rng.fork("starts"), float(cfg.start_ring_fraction))
	_make_rivers(m, rng.fork("rivers"), int(mt.rivers))
	_make_oases(m, rng.fork("oases"), int(mt.get("oases", 0)))
	_place_player_resources(m, rng.fork("player_res"), ms, cfg)
	_place_rich_spots(m, rng.fork("rich"), int(ms.rich_spots), cfg)
	_place_neutral_forests(m, rng.fork("neutral"), mt, cfg)
	_build_heights(m, rng.fork("heights"), mt, cfg)
	_paint_ground(m, rng.fork("ground"), mt)
	_scatter_decorations(m, rng.fork("decor"), mt, cfg)
	return m


# --- Starts ------------------------------------------------------------------

static func _place_starts(m: MapData, rng: GameRNG, ring_fraction: float) -> void:
	var r := m.size_m * ring_fraction
	var a0 := rng.range_f(0.0, TAU_F)
	if m.player_count == 2:
		# Diagonals use the square map best for 1v1.
		a0 = PI * 0.25 + (PI * 0.5) * rng.range_i(0, 3)
	for i in m.player_count:
		var a := a0 + TAU_F * i / m.player_count
		m.starts.append(Vector2(cos(a), sin(a)) * r)


static func _start_angle(m: MapData, i: int) -> float:
	return m.starts[i].angle()


# --- Rivers ------------------------------------------------------------------

static func _make_rivers(m: MapData, rng: GameRNG, count: int) -> void:
	if count <= 0:
		return
	var n := m.player_count
	var base := _start_angle(m, 0)
	var half_size := m.half()
	for k in count:
		# Rivers run along bisectors between players so they never cross a start.
		var b1 := base + TAU_F * (k + 0.5) / n
		var b2 := b1 + PI if n % 2 == 0 else base + TAU_F * (k + 0.5 + floorf(n / 2.0)) / n
		if count > 1 and k > 0:
			# Extra rivers (Riverlands) bend through an off-centre point.
			b2 = b1 + PI + rng.range_f(-0.5, 0.5)
		var p_start := Vector2(cos(b1), sin(b1)) * half_size * 1.15
		var p_end := Vector2(cos(b2), sin(b2)) * half_size * 1.15
		var mid := Vector2.ZERO
		if count > 1:
			mid = Vector2(cos(b1 + PI * 0.5), sin(b1 + PI * 0.5)) * half_size * 0.35 * (k - (count - 1) * 0.5)
		var pts := PackedVector2Array()
		var steps := 48
		var phase := rng.range_f(0.0, TAU_F)
		var amp := rng.range_f(4.0, 8.0)
		for s in steps + 1:
			var t := float(s) / steps
			var p := _bezier2(p_start, mid, p_end, t)
			var tangent := (_bezier2(p_start, mid, p_end, minf(t + 0.01, 1.0)) - _bezier2(p_start, mid, p_end, maxf(t - 0.01, 0.0))).normalized()
			var normal := Vector2(-tangent.y, tangent.x)
			var wobble := sin(t * 9.0 + phase) * amp + sin(t * 23.0 + phase * 1.7) * amp * 0.3
			p += normal * wobble
			pts.append(p)
		m.rivers.append(_keep_away_from_starts(m, pts))


static func _bezier2(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


## Push river points out of every start's clear zone.
static func _keep_away_from_starts(m: MapData, pts: PackedVector2Array) -> PackedVector2Array:
	var clear: float = float(DataDB.raw.maps.start_clear_radius_m) + m.river_width_m + 16.0
	for i in pts.size():
		for s in m.starts:
			var d := pts[i].distance_to(s)
			if d < clear:
				pts[i] = s + (pts[i] - s).normalized() * clear
	return pts


static func _make_oases(m: MapData, rng: GameRNG, count: int) -> void:
	for i in count:
		var a := rng.range_f(0.0, TAU_F)
		m.oases.append(Vector2(cos(a), sin(a)) * m.size_m * rng.range_f(0.05, 0.2))


# --- Resources ---------------------------------------------------------------

## Is `p` a valid spot for a resource node of `radius`?
static func _node_ok(m: MapData, p: Vector2, radius: float, clear_starts: bool) -> bool:
	if not m.in_bounds(p, radius + 6.0):
		return false
	if m.rivers.size() > 0 and m.distance_to_river(p) < radius + m.river_width_m * 0.5 + 3.0:
		return false
	if clear_starts:
		var clear: float = float(DataDB.raw.maps.start_clear_radius_m)
		for s in m.starts:
			if p.distance_to(s) < clear + radius * 0.6:
				return false
	for n in m.nodes:
		if p.distance_to(n.pos) < radius + float(n.radius) + 4.0:
			return false
	for o in m.oases:
		if p.distance_to(o) < radius + 10.0:
			return false
	return true


## Converts a point in a player's local frame (x = toward map centre,
## y = to the left) into world space for player `i`.
static func _local_to_world(m: MapData, i: int, local: Vector2) -> Vector2:
	var s := m.starts[i]
	var fwd := (-s).normalized()
	var left := Vector2(-fwd.y, fwd.x)
	return s + fwd * local.x + left * local.y


## Places a node at the same local position for every player, or fails.
static func _place_mirrored(m: MapData, rng: GameRNG, kind: String, dist_range: Array, radius: float, slots: int) -> bool:
	for attempt in 80:
		var ang := rng.range_f(-PI * 0.9, PI * 0.9)
		var dist := rng.range_f(float(dist_range[0]), float(dist_range[1]))
		var local := Vector2(cos(ang), sin(ang)) * dist
		var ok := true
		var spots: Array[Vector2] = []
		for i in m.player_count:
			var w := _local_to_world(m, i, local)
			if not _node_ok(m, w, radius, false):
				ok = false
				break
			for prev in spots:
				if prev.distance_to(w) < radius * 2.0 + 4.0:
					ok = false
			spots.append(w)
		if ok:
			for i in m.player_count:
				m.nodes.append({"kind": kind, "pos": spots[i], "radius": radius, "slots": slots, "rich": false, "owner_hint": i})
			return true
		# Gradually allow farther positions when crowded.
		if attempt % 20 == 19:
			dist_range = [float(dist_range[0]) * 1.1, float(dist_range[1]) * 1.15]
	return false


static func _place_player_resources(m: MapData, rng: GameRNG, ms: Dictionary, cfg: Dictionary) -> void:
	var sizes: Dictionary = cfg.node_slot_sizes
	var forest_sizes: Array = sizes.forest
	var ore_sizes: Array = sizes.ore_deposit
	# Guaranteed close forest and ore deposit (fair starts).
	_place_mirrored(m, rng, "forest", cfg.start_forest_distance_m, 9.0, int(forest_sizes[2]))
	_place_mirrored(m, rng, "ore_deposit", cfg.start_deposit_distance_m, 6.0, int(ore_sizes[1]))
	# The rest of each player's share, farther out but still mirrored.
	var ring := m.size_m * float(cfg.start_ring_fraction)
	for _f in int(ms.forests_per_player) - 1:
		var slots := int(forest_sizes[rng.range_i(0, forest_sizes.size() - 1)])
		_place_mirrored(m, rng, "forest", [36.0, ring * 0.9], 7.0 + slots, slots)
	for _d in int(ms.deposits_per_player) - 1:
		var slots := int(ore_sizes[rng.range_i(0, ore_sizes.size() - 1)])
		_place_mirrored(m, rng, "ore_deposit", [40.0, ring * 0.95], 5.0 + slots * 0.6, slots)


static func _place_rich_spots(m: MapData, rng: GameRNG, count: int, cfg: Dictionary) -> void:
	var bonus := int(cfg.node_slot_sizes.rich_bonus)
	for i in count:
		for _attempt in 60:
			var a := rng.range_f(0.0, TAU_F)
			var r := rng.range_f(0.0, m.size_m * 0.14)
			var c := Vector2(cos(a), sin(a)) * r
			if m.type_id == "desert_oasis" and m.oases.size() > 0:
				c = m.oases[i % m.oases.size()] + Vector2(cos(a), sin(a)) * 16.0
			var kind := "ore_deposit" if i % 2 == 0 else "forest"
			var radius := 8.0 if kind == "ore_deposit" else 11.0
			if _node_ok(m, c, radius, true):
				var base_slots := 4 if kind == "ore_deposit" else 6
				m.nodes.append({"kind": kind, "pos": c, "radius": radius, "slots": base_slots + bonus, "rich": true, "owner_hint": -1})
				m.rich_spots.append(c)
				break


static func _place_neutral_forests(m: MapData, rng: GameRNG, mt: Dictionary, cfg: Dictionary) -> void:
	var sizes: Array = cfg.node_slot_sizes.forest
	var target := int(round(m.size_m * m.size_m / 5200.0 * float(mt.tree_density)))
	var placed := 0
	for _attempt in target * 12:
		if placed >= target:
			break
		var p := Vector2(rng.range_f(-m.half(), m.half()), rng.range_f(-m.half(), m.half()))
		var slots := int(sizes[rng.range_i(0, sizes.size() - 1)])
		var radius := 6.0 + slots
		if _node_ok(m, p, radius, true):
			m.nodes.append({"kind": "forest", "pos": p, "radius": radius, "slots": slots, "rich": false, "owner_hint": -1})
			placed += 1


# --- Terrain -----------------------------------------------------------------

static func _build_heights(m: MapData, rng: GameRNG, mt: Dictionary, _cfg: Dictionary) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = rng.range_i(0, 1 << 30)
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = float(mt.noise_frequency)
	noise.fractal_octaves = 4
	var detail := FastNoiseLite.new()
	detail.seed = rng.range_i(0, 1 << 30)
	detail.frequency = 0.08
	var hill := float(mt.hill_height_m)
	var clear: float = float(DataDB.raw.maps.start_clear_radius_m)
	var n_total := m.res * m.res
	m.heights.resize(n_total)
	m.water.resize(n_total)
	m.tint.resize(n_total)
	var half_w := m.river_width_m * 0.5
	for iz in m.res:
		for ix in m.res:
			var p := m.vertex_pos(ix, iz)
			var h := noise.get_noise_2d(p.x, p.y) * hill + detail.get_noise_2d(p.x, p.y) * 0.25
			# Raised rim near the map edge: a natural, hilly boundary.
			var edge := maxf(absf(p.x), absf(p.y)) / m.half()
			var rim := smoothstep(1.0 - float(mt.edge_falloff), 1.0, edge)
			h += rim * rim * hill * 2.5
			# Flatten building ground around starts and rich spots.
			for s in m.starts:
				var f := 1.0 - smoothstep(clear * 0.8, clear * 1.8, p.distance_to(s))
				h = lerpf(h, noise.get_noise_2d(s.x, s.y) * hill * 0.6, f)
			# Ore deposits are rocky mounds.
			for nd in m.nodes:
				if nd.kind == "ore_deposit":
					var d := p.distance_to(nd.pos)
					var rad: float = nd.radius
					if d < rad * 1.6:
						h += (1.0 - smoothstep(0.0, rad * 1.6, d)) * (2.5 + rad * 0.25)
			# Shallow river bed.
			var w := 0.0
			if m.rivers.size() > 0:
				var dr := m.distance_to_river(p)
				if dr < half_w + 4.0:
					w = 1.0 - smoothstep(half_w * 0.5, half_w + 1.0, dr)
					var bank := 1.0 - smoothstep(half_w, half_w + 4.0, dr)
					h = lerpf(h, minf(h, 0.0) - 0.9, bank * 0.85)
			for o in m.oases:
				var dor := p.distance_to(o)
				if dor < 14.0:
					w = maxf(w, 1.0 - smoothstep(6.0, 9.0, dor))
					h = lerpf(h, -0.9, 1.0 - smoothstep(6.0, 14.0, dor))
			var i := m.index(ix, iz)
			m.heights[i] = h
			m.water[i] = w
			m.tint[i] = detail.get_noise_2d(p.x * 1.7 + 100.0, p.y * 1.7) * 0.5 + 0.5


static func _paint_ground(m: MapData, rng: GameRNG, mt: Dictionary) -> void:
	var patches := FastNoiseLite.new()
	patches.seed = rng.range_i(0, 1 << 30)
	patches.frequency = 0.035
	m.ground.resize(m.res * m.res)
	var base := MapData.Ground.SAND if mt.ground == "sand" else MapData.Ground.GRASS
	for iz in m.res:
		for ix in m.res:
			var i := m.index(ix, iz)
			var p := m.vertex_pos(ix, iz)
			var g := base
			var slope := 0.0
			if ix > 0 and iz > 0:
				slope = maxf(absf(m.heights[i] - m.heights[i - 1]), absf(m.heights[i] - m.heights[i - m.res])) / m.cell_m
			if m.water[i] > 0.05:
				g = MapData.Ground.RIVERBED
			elif m.rivers.size() > 0 and m.distance_to_river(p) < m.river_width_m * 0.5 + 2.5:
				g = MapData.Ground.SAND
			elif slope > 0.7 or (mt.ground == "grass_rocky" and patches.get_noise_2d(p.x, p.y) > 0.45):
				g = MapData.Ground.ROCK
			elif patches.get_noise_2d(p.x, p.y) > 0.52 and base == MapData.Ground.GRASS:
				g = MapData.Ground.DIRT
			for nd in m.nodes:
				var dn := p.distance_to(nd.pos)
				if nd.kind == "ore_deposit" and dn < float(nd.radius) * 1.1:
					g = MapData.Ground.ROCK
				elif nd.kind == "forest" and dn < float(nd.radius) * 0.95 and g == MapData.Ground.GRASS:
					g = MapData.Ground.FOREST_FLOOR
			for o in m.oases:
				var d := p.distance_to(o)
				if d >= 9.0 and d < 20.0:
					g = MapData.Ground.GRASS
			m.ground[i] = g


static func _scatter_decorations(m: MapData, rng: GameRNG, mt: Dictionary, _cfg: Dictionary) -> void:
	var desert: bool = mt.ground == "sand"
	# Trees inside forest nodes; tree count scales with worker slots.
	for nd in m.nodes:
		var c: Vector2 = nd.pos
		var rad: float = nd.radius
		if nd.kind == "forest":
			var count := int(rad * rad * 0.32)
			for _t in count:
				var a := rng.range_f(0.0, TAU_F)
				var r := sqrt(rng.next_float()) * rad
				var p := c + Vector2(cos(a), sin(a)) * r
				if m.water_at(p) > 0.05 or not m.in_bounds(p, 1.0):
					continue
				var kind := "palm" if desert else ("pine" if rng.chance(0.55) else "broadleaf")
				m.decorations.append({"kind": kind, "pos": p, "rot": rng.range_f(0.0, TAU_F), "scale": rng.range_f(0.8, 1.3)})
		else:
			for _t in int(rad * 1.6):
				var a := rng.range_f(0.0, TAU_F)
				var r := sqrt(rng.next_float()) * rad * 0.9
				m.decorations.append({"kind": "ore_rock", "pos": c + Vector2(cos(a), sin(a)) * r, "rot": rng.range_f(0.0, TAU_F), "scale": rng.range_f(0.9, 1.8)})
	# Edge forest belt: frames the playable area.
	var step := 5.0
	var x := -m.half()
	while x <= m.half():
		for side in 4:
			for row in 3:
				var inset := 2.0 + row * 4.0 + rng.range_f(-1.5, 1.5)
				var p := Vector2.ZERO
				match side:
					0: p = Vector2(x, -m.half() + inset)
					1: p = Vector2(x, m.half() - inset)
					2: p = Vector2(-m.half() + inset, x)
					3: p = Vector2(m.half() - inset, x)
				if rng.chance(0.75) and m.water_at(p) < 0.05:
					var kind := "palm" if desert else ("pine" if rng.chance(0.6) else "broadleaf")
					m.decorations.append({"kind": kind, "pos": p + Vector2(rng.range_f(-2, 2), rng.range_f(-2, 2)), "rot": rng.range_f(0.0, TAU_F), "scale": rng.range_f(0.9, 1.4)})
		x += step
	# Scattered props: lone trees, rocks, bushes, flowers, grass tufts.
	var area := m.size_m * m.size_m
	var specs := [
		["broadleaf", 0.0009 * float(mt.tree_density), 6.0],
		["pine", 0.0006 * float(mt.tree_density), 6.0],
		["rock", 0.0016 * float(mt.rock_density), 3.0],
		["bush", 0.0045, 2.0],
		["flowers", 0.0080, 1.0],
		["grass", 0.0220, 0.0],
	]
	if desert:
		specs = [["palm", 0.0004, 6.0], ["rock", 0.0016 * float(mt.rock_density), 3.0], ["bush", 0.0012, 2.0], ["grass", 0.004, 0.0]]
	var clear: float = float(DataDB.raw.maps.start_clear_radius_m)
	for spec in specs:
		var count := int(area * float(spec[1]))
		var keep_clear: float = spec[2]
		for _t in count:
			var p := Vector2(rng.range_f(-m.half(), m.half()), rng.range_f(-m.half(), m.half()))
			if not m.in_bounds(p, 3.0) or m.water_at(p) > 0.05:
				continue
			var blocked := false
			if keep_clear > 0.0:
				for s in m.starts:
					if p.distance_to(s) < clear * 0.7:
						blocked = true
				for nd in m.nodes:
					if nd.kind == "ore_deposit" and p.distance_to(nd.pos) < float(nd.radius) + keep_clear:
						blocked = true
			if blocked:
				continue
			m.decorations.append({"kind": spec[0], "pos": p, "rot": rng.range_f(0.0, TAU_F), "scale": rng.range_f(0.7, 1.3)})
	# Reeds along river banks.
	for line in m.rivers:
		for i in line.size() - 1:
			for _k in 3:
				var t := rng.next_float()
				var p := line[i].lerp(line[i + 1], t)
				var dirv := (line[i + 1] - line[i]).normalized()
				var nrm := Vector2(-dirv.y, dirv.x) * (1.0 if rng.chance(0.5) else -1.0)
				p += nrm * (m.river_width_m * 0.5 + rng.range_f(0.0, 1.5))
				if m.in_bounds(p, 2.0):
					m.decorations.append({"kind": "reeds", "pos": p, "rot": rng.range_f(0.0, TAU_F), "scale": rng.range_f(0.8, 1.2)})
