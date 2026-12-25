class_name GameState
extends RefCounted
## The match simulation for the economy (brief 5–8): players, Settlements,
## borders, buildings, construction, workers, no-carry gathering with rate
## caps, training queues, research, age advances, population and Settlement
## limits, and the shared Bazaar market.
## Pure data: it never touches nodes, so tests can run it headless and fast.
## Driven at a fixed 10 Hz (balance.match.simulation_hz) for determinism.

signal building_added(b: SimBuilding)
signal building_removed(b: SimBuilding, reason: String)
signal building_completed(b: SimBuilding)
signal unit_added(u: SimUnit)
signal unit_removed(u: SimUnit)
signal research_finished(pid: int, rid: String, bid: int)
signal age_advanced(pid: int, age: int)
signal borders_changed
signal notice(pid: int, text: String)
signal unit_died(u: SimUnit)
signal shot(from: Vector2, to: Vector2, kind: String, pid: int)
signal strike(uid: int)
signal building_captured(b: SimBuilding, old_owner: int)
signal player_defeated(pid: int)
signal match_over(winner: int)

const GATHER_TYPES := {"field": "harvest", "sawpit": "lumber", "mineshaft": "ore"}
const BOOST_TYPES := {"mill": "harvest", "timber_yard": "lumber", "forge": "ore"}
const SETTLEMENT_EDGE_BAND_M := 14.0
const MAX_SLOPE_M := 3.2

var map: MapData
var players: Array[PlayerState] = []
var buildings: Array[SimBuilding] = []
var units: Array[SimUnit] = []
var market := Market.new()
var time_s: float = 0.0
var tick_dt: float = 0.1
var _next_id: int = 1
var _by_id := {}
var _accum: float = 0.0
var combat: CombatSystem
var expansion: Expansion
var winners: Array[int] = []     # every winner (allies win together)
var nav := NavGrid.new()
var winner: int = -1             # winning player, or -1
var over := false                # match finished (victory or the human's defeat)
var sandbox := false             # TestTools Sandbox: only the human player, no win or lose
var _work_count := {}            # building id -> working units (rebuilt each tick)


# --- Setup -------------------------------------------------------------------

static func create(m: MapData, cfg: MatchConfig) -> GameState:
	var gs := GameState.new()
	gs.map = m
	gs.tick_dt = 1.0 / float(DataDB.balance().match.simulation_hz)
	gs.combat = CombatSystem.new(gs)
	gs.expansion = Expansion.new(gs)
	gs.nav.setup(m.half())
	var colors: Array = DataDB.player_colors()
	var nations := ["romans", "arabs", "chinese"]
	nations.erase(cfg.player_nation)
	nations.push_front(cfg.player_nation)
	var color_ids: Array = [cfg.player_color]
	for c in colors:
		if not color_ids.has(c.id):
			color_ids.append(c.id)
	var start_stock := DataDB.starting_resources(cfg.starting_resources, cfg.starting_age)
	gs.sandbox = cfg.sandbox and TestTools.sandbox_allowed()
	for i in (1 if gs.sandbox else m.starts.size()):
		var p := PlayerState.new()
		p.id = i
		p.human = i == 0
		p.nation = nations[i % nations.size()]
		for c in colors:
			if c.id == color_ids[i % color_ids.size()]:
				p.color = Color(c.hex)
		for k in start_stock:
			p.stock[k] = float(start_stock[k])
		gs.players.append(p)
		for a in cfg.starting_age:
			for r in DataDB.researches_for_age(a):
				gs._apply_research(p, r)
			p.age = a + 1
			p.age_reached_s.append(0.0)
		var cap := gs._add_building(i, "settlement", m.starts[i], true)
		cap.is_capital = true
		cap.capital_of = i
		cap.max_hp *= float(DataDB.balance().settlements.capital_health_mult)
		cap.hp = cap.max_hp
		for w in 6:
			var a := TAU * float(w) / 6.0 + 0.4
			gs._spawn_unit(i, "worker", m.starts[i] + Vector2(cos(a), sin(a)) * (cap.footprint * 0.5 + 3.0))
	gs._update_income()
	return gs


# --- Lookups -----------------------------------------------------------------

func get_building(id: int) -> SimBuilding:
	var o: Variant = _by_id.get(id)
	return o if o is SimBuilding else null


func get_unit(id: int) -> SimUnit:
	var o: Variant = _by_id.get(id)
	return o if o is SimUnit else null


func player(pid: int) -> PlayerState:
	return players[pid]


func buildings_of(pid: int, type: String = "") -> Array[SimBuilding]:
	var out: Array[SimBuilding] = []
	for b in buildings:
		if b.owner == pid and (type == "" or b.type == type):
			out.append(b)
	return out


func units_of(pid: int, type: String = "") -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u in units:
		if u.owner == pid and (type == "" or u.type == type):
			out.append(u)
	return out


func settlements_of(pid: int) -> Array[SimBuilding]:
	return buildings_of(pid, "settlement")


func capital_of(pid: int) -> SimBuilding:
	for b in buildings_of(pid, "settlement"):
		if b.is_capital:
			return b
	return null


func idle_workers(pid: int) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u in units:
		if u.owner == pid and u.type == "worker" and u.state == SimUnit.State.IDLE:
			out.append(u)
	return out


func building_at(p: Vector2, margin: float = 0.6) -> SimBuilding:
	var best: SimBuilding = null
	var best_d := INF
	for b in buildings:
		var h := b.footprint * 0.5 + margin
		var d := b.pos - p
		if absf(d.x) <= h and absf(d.y) <= h and d.length() < best_d:
			best = b
			best_d = d.length()
	return best


func unit_near(p: Vector2, radius: float, pid: int = -1) -> SimUnit:
	var best: SimUnit = null
	var best_d := radius
	for u in units:
		if pid >= 0 and u.owner != pid:
			continue
		var d := u.pos.distance_to(p)
		if d < best_d:
			best = u
			best_d = d
	return best


# --- Rules: population, limits, caps -------------------------------------------

func pop_cap(pid: int) -> int:
	if players[pid].no_limits:
		return 9999
	return DataDB.pop_cap(players[pid].civics_done)


func pop_used(pid: int) -> int:
	var n := 0
	for u in units:
		if u.owner == pid:
			n += _unit_pop(u.type)
	for b in buildings:
		if b.owner == pid:
			n += b.scholars
			for q in b.queue:
				n += _unit_pop(q.unit)
	return n


func _unit_pop(unit_id: String) -> int:
	var d := DataDB.support_unit(unit_id)
	if d.is_empty():
		d = DataDB.unit_line(unit_id)
	return int(d.get("pop", 1))


func settlement_limit(pid: int) -> int:
	if players[pid].no_limits:
		return 99
	return DataDB.settlement_limit(players[pid].civics_done, expansion.has_hall_of_laws(pid))


func border_radius(pid: int) -> float:
	return DataDB.border_radius(players[pid].age, players[pid].nation)


## Gathering cap (income per minute) for a resource (brief 7.2).
func cap(pid: int, res: String) -> float:
	var p := players[pid]
	var r := DataDB.resource(res)
	if int(r.unlock_age) > p.age:
		return 0.0
	var base := float(r.base_cap_per_age[p.age])
	var mult := 1.0 + float(p.cap_research_mult.get(res, 0.0))
	mult *= p.nation_mod("cap_mult", "resource", res)
	mult += expansion.gather_bonus(pid, res)
	var raise := float(DataDB.raw.resources.gather_building_bonus.cap_raise)
	for b in buildings:
		if b.owner == pid and b.complete and BOOST_TYPES.get(b.type, "") == res:
			mult += raise
	return base * mult


## Rate bonus of a Mill / Timber Yard / Forge (+15% rising to +25% by Steam).
func boost_bonus(pid: int) -> float:
	var g: Dictionary = DataDB.raw.resources.gather_building_bonus
	var t := float(players[pid].age) / float(maxi(1, DataDB.age_count() - 1))
	return lerpf(float(g.start), float(g.steam), t)


func building_cost(pid: int, type: String) -> Dictionary:
	var d := DataDB.building(type)
	var out := {}
	var c: Variant = d.get("cost", {})
	if not (c is Dictionary):
		return out
	var m := players[pid].nation_mod("building_cost_mult", "building", type)
	for k in c:
		out[k] = int(round(float(c[k]) * m))
	return out


func unit_cost(pid: int, unit_id: String) -> Dictionary:
	var c := DataDB.unit_cost(unit_id, players[pid].age)
	var m := expansion.effect(pid, "unit_cost:gunpowder_and_siege", 1.0)
	if m != 1.0 and String(DataDB.unit_line(unit_id).get("class", "")) in ["siege", "gunpowder"]:
		for k in c:
			c[k] = int(round(float(c[k]) * m))
	return c


func research_cost(pid: int, rid: String) -> Dictionary:
	var r := DataDB.research(rid)
	var out := {}
	var m := players[pid].nation_mod("research_cost_mult", "age", int(r.age))
	for k in r.cost:
		out[k] = int(round(float(r.cost[k]) * m))
	return out


func advance_cost(pid: int) -> Dictionary:
	var a := players[pid].age + 1
	if a >= DataDB.age_count():
		return {}
	return DataDB.age(a).advance_cost


func can_afford(pid: int, cost: Dictionary) -> bool:
	for k in cost:
		if float(players[pid].stock.get(k, 0.0)) + 0.0001 < float(cost[k]):
			return false
	return true


func missing_text(pid: int, cost: Dictionary) -> String:
	for k in cost:
		if float(players[pid].stock.get(k, 0.0)) + 0.0001 < float(cost[k]):
			return "Not enough %s" % DataDB.resource(k).name
	return ""


func _pay(pid: int, cost: Dictionary) -> void:
	for k in cost:
		players[pid].stock[k] = float(players[pid].stock[k]) - float(cost[k])


func _refund(pid: int, cost: Dictionary, fraction: float) -> void:
	for k in cost:
		players[pid].stock[k] = float(players[pid].stock.get(k, 0.0)) + float(cost[k]) * fraction


# --- Borders -------------------------------------------------------------------

var _push := {}                  # settlement id -> border push from Shrine / Bastion


func _update_push() -> void:
	_push.clear()
	var bd: Dictionary = DataDB.balance().borders
	for b in buildings:
		if b.complete and (b.type == "shrine" or b.type == "bastion"):
			var add := float(bd.shrine_push_m if b.type == "shrine" else bd.bastion_push_m)
			_push[b.settlement_id] = maxf(float(_push.get(b.settlement_id, 0.0)), add)


## Border radius of one Settlement (age, nation, Shrine / Bastion push).
func settlement_radius(s: SimBuilding) -> float:
	return border_radius(s.owner) + float(_push.get(s.id, 0.0))


## The Settlement holding a point (strongest influence wins), or null.
func territory_settlement(p: Vector2) -> SimBuilding:
	var best: SimBuilding = null
	var best_inf := 0.0
	for b in buildings:
		if b.type != "settlement" or not b.complete:
			continue
		var inf := border_radius(b.owner) + float(_push.get(b.id, 0.0)) - b.pos.distance_to(p)
		if inf > best_inf:
			best_inf = inf
			best = b
	return best


func territory_owner(p: Vector2) -> int:
	var s := territory_settlement(p)
	return s.owner if s != null else -1


# --- Placement -----------------------------------------------------------------

## "" when the building can be placed there, else a short player-facing reason.
func placement_error(pid: int, type: String, p: Vector2, check_cost: bool = true) -> String:
	var d := DataDB.building(type)
	if d.is_empty():
		return "Unknown building"
	var pl := players[pid]
	if int(d.age) > pl.age:
		return "Requires %s" % DataDB.age(int(d.age)).name
	if check_cost:
		var miss := missing_text(pid, building_cost(pid, type))
		if miss != "":
			return miss
	var fp := float(d.get("footprint_m", 5))
	var h := fp * 0.5
	if not map.in_bounds(p, h + 2.0):
		return "Too close to the map edge"
	var corners := [p, p + Vector2(h, h), p + Vector2(-h, h), p + Vector2(h, -h), p + Vector2(-h, -h)]
	var lo := INF
	var hi := -INF
	for c in corners:
		if map.water_at(c) > 0.15:
			return "Cannot build in the river"
		var y := map.height_at(c)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	if hi - lo > MAX_SLOPE_M:
		return "Ground too steep"
	for b in buildings:
		var g := (b.footprint + fp) * 0.5 + 1.0
		if absf(b.pos.x - p.x) < g and absf(b.pos.y - p.y) < g:
			return "Too close to another building"
	for n in map.nodes:
		if p.distance_to(n.pos) < float(n.radius) * 0.8 + h * 0.8:
			return "Blocked by a forest" if n.kind == "forest" else "Blocked by rocks"
	if type == "settlement":
		return _settlement_error(pid, p)
	for c in corners:
		if territory_owner(c) != pid:
			return "Must be inside your borders"
	var lim: Dictionary = d.limit
	var sett := territory_settlement(p)
	match String(lim.type):
		"per_settlement":
			var n := 0
			for b in buildings:
				if b.type == type and b.settlement_id == sett.id:
					n += 1
			if n >= int(lim.max):
				return "Limit: %d %s per Settlement" % [int(lim.max), _plural(d.name, int(lim.max))]
		"near_resource":
			if _resource_node_for(type, p) < 0:
				return "Must be next to a %s" % ("forest" if lim.resource_node == "forest" else "rock deposit")
	return ""


func _plural(name: String, n: int) -> String:
	if n == 1:
		return name
	return name + "s"


func _settlement_error(pid: int, p: Vector2) -> String:
	var own := settlements_of(pid)
	if own.size() >= settlement_limit(pid):
		return "Settlement limit reached (%d). Research Civic to raise it." % settlement_limit(pid)
	var owner := territory_owner(p)
	if owner >= 0 and owner != pid:
		return "Cannot build in foreign land"
	var min_d := float(DataDB.balance().settlements.min_distance_m)
	var touching := false
	for b in buildings:
		if b.type == "settlement":
			var dist := b.pos.distance_to(p)
			if dist < min_d:
				return "Too close to another Settlement"
			if b.owner == pid and b.complete and dist <= border_radius(pid) + SETTLEMENT_EDGE_BAND_M:
				touching = true
	if not touching:
		return "Must touch the edge of your borders"
	return ""


## Index of the free resource node a Sawpit / Mineshaft at p would use, or -1.
func _resource_node_for(type: String, p: Vector2) -> int:
	var kind: String = DataDB.building(type).limit.resource_node
	var fp := float(DataDB.building(type).footprint_m)
	var best := -1
	var best_d := INF
	for i in map.nodes.size():
		var n: Dictionary = map.nodes[i]
		if n.kind != kind:
			continue
		var gap := p.distance_to(n.pos) - float(n.radius)
		if gap > fp * 0.5 + 5.0 or gap >= best_d:
			continue
		var taken := false
		for b in buildings:
			if b.node_index == i:
				taken = true
				break
		if not taken:
			best = i
			best_d = gap
	return best


## Builds immediately-paid construction and sends the builders.
## Returns {ok: bool, reason: String, id: int}.
func place_building(pid: int, type: String, p: Vector2, builder_ids: Array = []) -> Dictionary:
	if type == "monument":
		return {"ok": false, "reason": "Choose a Monument"}
	var err := placement_error(pid, type, p)
	if err != "":
		return {"ok": false, "reason": err, "id": -1}
	var cost := building_cost(pid, type)
	_pay(pid, cost)
	var b := _add_building(pid, type, p, false)
	b.paid = cost
	for uid in builder_ids:
		var u := get_unit(uid)
		if u != null and u.owner == pid and u.type == "worker":
			_send_to_build(u, b)
	return {"ok": true, "reason": "", "id": b.id}


## Places a Monument site (brief 11): unique on the map, 1 per Settlement.
func place_monument(pid: int, mid: String, p: Vector2, builder_ids: Array = []) -> Dictionary:
	var err := expansion.monument_error(pid, mid)
	if err == "":
		err = placement_error(pid, "monument", p, false)
	if err != "":
		return {"ok": false, "reason": err}
	var cost := expansion.monument_cost(pid, mid)
	_pay(pid, cost)
	var b := _add_building(pid, "monument", p, false, mid)
	b.paid = cost
	for uid in builder_ids:
		var u := get_unit(uid)
		if u != null and u.owner == pid and u.type == "worker":
			_send_to_build(u, b)
	return {"ok": true, "reason": "", "id": b.id}


func _add_building(pid: int, type: String, p: Vector2, complete: bool, variant := "") -> SimBuilding:
	var d := DataDB.building(type)
	var b := SimBuilding.new()
	b.id = _new_id()
	b.type = type
	b.owner = pid
	b.pos = p
	b.footprint = float(d.get("footprint_m", WALL_SEG if type == "wall" or type == "gate" else 5))
	if type == "gate":
		d = DataDB.building("wall")
	b.max_hp = float(d.hp) * players[pid].nation_mod("building_hp_mult", "building", type)
	b.variant = variant
	b.complete = complete
	b.progress = 1.0 if complete else 0.0
	b.hp = b.max_hp if complete else b.max_hp * 0.1
	expansion.apply_building_hp(b)
	if type == "settlement":
		b.settlement_id = b.id
		var cities: Array = DataDB.nation(players[pid].nation).get("cities", [])
		if cities.size() > 0:
			b.name = cities[players[pid].city_index % cities.size()]
			players[pid].city_index += 1
	else:
		var s := territory_settlement(p)
		b.settlement_id = s.id if s != null else -1
	if GATHER_TYPES.has(type):
		if type == "field":
			b.slots = int(d.worker_slots)
		else:
			b.node_index = _resource_node_for(type, p)
			b.slots = int(map.nodes[b.node_index].slots) if b.node_index >= 0 else 1
	buildings.append(b)
	_by_id[b.id] = b
	nav.mark(b, true)
	building_added.emit(b)
	if complete:
		_on_completed(b, false)
	return b


func _new_id() -> int:
	_next_id += 1
	return _next_id - 1


# --- Cancel / demolish -----------------------------------------------------------

## Cancels construction (100% refund) or demolishes (50% refund, brief 8).
func demolish(bid: int) -> Dictionary:
	var b := get_building(bid)
	if b == null:
		return {"ok": false, "reason": "Gone"}
	if b.is_capital:
		return {"ok": false, "reason": "The Capital can never be destroyed"}
	if b.type == "settlement":
		for o in buildings:
			if o != b and o.settlement_id == b.id and o.owner == b.owner and String(DataDB.building(o.type).get("category", "")) in ["economy", "special"]:
				return {"ok": false, "reason": "First demolish its economy buildings, Shrine and Monument"}
	var fraction := float(DataDB.balance().construction.demolish_refund if b.complete else DataDB.balance().construction.cancel_refund)
	_refund(b.owner, b.paid, fraction)
	for q in b.queue:
		_refund(b.owner, q.cost, 1.0)
	b.queue.clear()
	if not b.research.is_empty():
		cancel_research(b.id)
	_remove_building(b, "cancelled" if not b.complete else "demolished")
	return {"ok": true, "reason": ""}


func _remove_building(b: SimBuilding, reason: String) -> void:
	for u in units:
		if u.task_id == b.id:
			_set_idle(u)
	for u in garrisoned_in(b.id):
		ungarrison_unit(u)
	buildings.erase(b)
	_by_id.erase(b.id)
	nav.rebuild(buildings)
	building_removed.emit(b, reason)
	if b.type == "monument" and b.complete:
		expansion.refresh()
		if reason == "destroyed":
			notice.emit(b.owner, "%s was destroyed: its bonus is lost" % DataDB.monument(b.variant).get("name", "Monument"))
	if (b.type == "settlement" or b.type == "shrine" or b.type == "bastion") and b.complete:
		_update_push()
		borders_changed.emit()


## Damage from combat (milestone 3). Pauses auto-repair for a while.
func damage_building(bid: int, amount: float) -> void:
	var b := get_building(bid)
	if b == null:
		return
	b.hp = maxf(1.0 if b.type == "settlement" else 0.0, b.hp - amount)
	b.last_damage_s = time_s
	if b.hp <= 0.0:
		_remove_building(b, "destroyed")


# --- Capture and defeat (brief 5.4, 6.2, 6.3) ----------------------------------------

## A Settlement changes hands with every economy and special building of its
## land; military and defensive buildings are destroyed; walls change owner.
## silent = part of a mass capture (Capital hold): no notices.
func capture_settlement(sb: SimBuilding, pid: int, silent := false) -> void:
	var old := sb.owner
	var count_before := settlements_of(old).size()
	for u in garrisoned_in(sb.id):
		ungarrison_unit(u)
	sb.owner = pid
	sb.is_capital = false
	sb.hp = sb.max_hp * 0.5
	sb.queue.clear()
	sb.research = {}
	sb.rally = Vector2.INF
	for b in buildings.duplicate():
		if b == sb or b.settlement_id != sb.id or b.owner != old:
			continue
		match String(DataDB.building("wall" if b.type == "gate" else b.type).get("capture_rule", "transfer")):
			"destroy":
				_remove_building(b, "destroyed")
			_:
				for u in units:
					if u.task_id == b.id:
						_set_idle(u)
				if not b.research.is_empty() and b.research.advance:
					players[old].advancing = false
				b.owner = pid
				b.queue.clear()
				b.research = {}
				b.rally = Vector2.INF
	nav.rebuild(buildings)
	_update_push()
	expansion.on_settlement_captured(sb, old, pid, count_before)
	expansion.refresh()
	building_captured.emit(sb, old)
	if not silent:
		notice.emit(pid, "%s captured!" % sb.name)
		notice.emit(old, "%s has fallen" % sb.name)
	borders_changed.emit()
	if settlements_of(old).is_empty():
		defeat(old)


## True when a and b are allies (same team, diplomacy arrives in milestone 5).
func allied(a: int, b: int) -> bool:
	return a == b or (players[a].team >= 0 and players[a].team == players[b].team)


## A nation with no Settlement left (or whose Capital was held) is out.
## Its leftover units stay where they are, idle: they cannot capture and only
## fight back if attacked (brief 6.3). Its other buildings are destroyed.
func defeat(pid: int) -> void:
	var p := players[pid]
	if p.defeated:
		return
	p.defeated = true
	expansion.holds.erase(pid)
	for u in units.duplicate():
		if u.owner != pid:
			continue
		if u.state == SimUnit.State.GARRISONED:
			ungarrison_unit(u)
		_set_idle(u)
		u.flee_from = -1
		u.route_sid = -1
		u.can_capture = false
		u.stance = "defensive"
	for b in buildings.duplicate():
		if b.owner == pid:
			_remove_building(b, "destroyed")
	player_defeated.emit(pid)
	if sandbox:
		return
	_check_victory()


## Win: every non-allied nation is defeated; allies left together all win.
func _check_victory() -> void:
	var alive: Array[int] = []
	for o in players:
		if not o.defeated:
			alive.append(o.id)
	var together := not alive.is_empty()
	for a in alive:
		if not allied(a, alive[0]):
			together = false
	var human_out := false
	for o in players:
		if o.human and o.defeated:
			human_out = true
	if together:
		winners = alive
		winner = alive[0]
		for a in alive:
			if players[a].human:
				winner = a
		over = true
		match_over.emit(winner)
	elif human_out and not over:
		over = true
		match_over.emit(-1)


# --- Walls & Gates (brief 8: drag to place) ----------------------------------------

const WALL_SEG := 3.0

## Segment centres of a wall dragged from a to b.
func wall_points(a: Vector2, b: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var n := maxi(1, int(round(a.distance_to(b) / WALL_SEG)))
	for i in n:
		out.append(a.lerp(b, (float(i) + 0.5) / float(n)))
	return out


func wall_cost(pid: int, n: int) -> Dictionary:
	var c: Dictionary = DataDB.building("wall").cost_per_segment
	var out := {}
	for k in c:
		out[k] = int(c[k]) * n
	return out


## Places a wall line; the middle segment of walls of 4+ segments is a Gate
## that only lets its owner through. Returns {ok, reason, ids}.
func place_wall(pid: int, a: Vector2, b: Vector2, builder_ids: Array = []) -> Dictionary:
	var d := DataDB.building("wall")
	if int(d.age) > players[pid].age:
		return {"ok": false, "reason": "Requires %s" % DataDB.age(int(d.age)).name, "ids": []}
	var ok_pts: Array[Vector2] = []
	for p in wall_points(a, b):
		if territory_owner(p) != pid or map.water_at(p) >= 0.15:
			continue
		var blocked := false
		for o in buildings:
			var g := (o.footprint + WALL_SEG) * 0.5 - 0.2
			if absf(o.pos.x - p.x) < g and absf(o.pos.y - p.y) < g:
				blocked = true
				break
		if not blocked:
			ok_pts.append(p)
	if ok_pts.is_empty():
		return {"ok": false, "reason": "Walls must be inside your borders", "ids": []}
	var cost := wall_cost(pid, ok_pts.size())
	var miss := missing_text(pid, cost)
	if miss != "":
		return {"ok": false, "reason": miss, "ids": []}
	_pay(pid, cost)
	var ids := []
	for i in ok_pts.size():
		var type := "gate" if ok_pts.size() >= 4 and i == ok_pts.size() / 2 else "wall"
		var w := _add_building(pid, type, ok_pts[i], false)
		w.paid = wall_cost(pid, 1)
		ids.append(w.id)
	var k := 0
	for uid in builder_ids:
		var u := get_unit(uid)
		if u != null and u.type == "worker":
			_send_to_build(u, get_building(ids[k % ids.size()]))
			k += 1
	return {"ok": true, "reason": "", "ids": ids}


# --- Workers -------------------------------------------------------------------

func _spawn_unit(pid: int, type: String, p: Vector2) -> SimUnit:
	var u := SimUnit.new()
	u.id = _new_id()
	u.type = type
	u.owner = pid
	u.pos = nav.nearest_free(p, pid)
	u.target = u.pos
	u.stance = String(DataDB.raw.units.default_stance)
	combat.refresh_unit(u)
	units.append(u)
	_by_id[u.id] = u
	unit_added.emit(u)
	return u


func _set_idle(u: SimUnit) -> void:
	u.detour = Vector2.INF
	u.path = PackedVector2Array()
	u.group_speed = 0.0
	u.state = SimUnit.State.IDLE
	u.task_id = -1
	u.target = u.pos
	u.target_uid = -1
	u.target_bid = -1
	u.attack_move = false
	u.ordered_target = false


## Idle after a fight, remembering where a Defensive unit stands guard.
func set_idle_keep_home(u: SimUnit) -> void:
	var h := u.home
	_set_idle(u)
	if h != Vector2.INF and u.stance == "defensive" and h.distance_to(u.pos) > 2.0:
		order_move([u.id], h)
	u.home = Vector2.INF


## Removes a unit that died (corpse handled by the view).
func kill_unit(u: SimUnit) -> void:
	if not units.has(u):
		return
	u.hp = 0.0
	units.erase(u)
	_by_id.erase(u.id)
	unit_died.emit(u)
	unit_removed.emit(u)


func _send_to_build(u: SimUnit, b: SimBuilding) -> void:
	_set_idle(u)
	u.task_id = b.id
	u.detour = Vector2.INF
	u.state = SimUnit.State.MOVING
	var n := 0
	for o in units:
		if o.task_id == b.id and o != u:
			n += 1
	u.slot_index = n
	var a := TAU * float(n) / 6.0 + float(b.id % 7)
	u.target = b.pos + Vector2(cos(a), sin(a)) * (b.footprint * 0.5 + 0.8)


func free_slots(b: SimBuilding) -> int:
	if not GATHER_TYPES.has(b.type):
		return 0
	var n := 0
	for o in units:
		if o.task_id == b.id and b.complete:
			n += 1
	return b.slots - n


## Work spot of slot i in a gathering building (fields: in the rows; sawpits
## and mineshafts: along the forest / deposit edge).
func work_spot(b: SimBuilding, i: int) -> Vector2:
	if b.type == "field":
		var off := [Vector2(-1.2, -1.0), Vector2(1.2, 1.0), Vector2(0, 0)]
		return b.pos + off[i % off.size()]
	if b.node_index >= 0:
		var n: Dictionary = map.nodes[b.node_index]
		var dir: Vector2 = (b.pos - n.pos).normalized()
		var spread := 0.32 * (float(i) - float(b.slots - 1) * 0.5)
		var a := dir.angle() + spread
		var r := float(n.radius) * 0.78
		return n.pos + Vector2(cos(a), sin(a)) * r
	return b.pos


func _send_to_work(u: SimUnit, b: SimBuilding) -> bool:
	if free_slots(b) <= 0:
		return false
	var used := {}
	for o in units:
		if o.task_id == b.id and o != u:
			used[o.slot_index] = true
	var slot := 0
	while used.has(slot):
		slot += 1
	_set_idle(u)
	u.task_id = b.id
	u.detour = Vector2.INF
	u.slot_index = slot
	u.state = SimUnit.State.MOVING
	u.target = work_spot(b, slot)
	return true


## Smart order for a group of units on a ground point (brief 15.2).
func order_at(uids: Array, p: Vector2) -> String:
	var b := building_at(p)
	var mine: Array[SimUnit] = []
	for uid in uids:
		var u := get_unit(uid)
		if u != null:
			mine.append(u)
	if mine.is_empty():
		return ""
	var pid := mine[0].owner
	var enemy := combat.nearest_enemy_unit(pid, p, 1.6, false) if combat != null else null
	if enemy != null:
		order_attack(uids, enemy.id, -1)
		return "attack"
	if b != null and combat.hostile(pid, b.owner):
		order_attack(uids, -1, b.id)
		return "attack"
	if b != null and b.owner == pid and b.type == "settlement" and b.complete:
		var all_workers := true
		for u in mine:
			if u.type != "worker":
				all_workers = false
		if all_workers:
			var n := 0
			for u in mine:
				if garrison(u.id, b.id):
					n += 1
			if n < mine.size():
				notice.emit(pid, "Settlement garrison is full")
			return "garrison"
	if b != null and b.owner == mine[0].owner:
		if not b.complete:
			for u in mine:
				if u.type == "worker":
					_send_to_build(u, b)
				else:
					_move(u, p, 0, 1)
			return "build"
		if GATHER_TYPES.has(b.type):
			var sent := 0
			for u in mine:
				if u.task_id == b.id or _send_to_work(u, b):
					sent += 1
				else:
					_move(u, p, 0, 1)
			if sent < mine.size():
				notice.emit(mine[0].owner, "%s is full" % DataDB.building(b.type).name)
			return "work"
	order_move(uids, p)
	return "move"


const RANK := {"infantry": 0, "cavalry": 0, "general": 1, "civilian": 1, "ranged": 2, "siege": 3}


## Group move with auto-formation (brief 9.5): melee in front, ranged behind,
## siege at the back, all on one shared path at the pace of the slowest.
func order_move(uids: Array, p: Vector2, attack_move := false) -> void:
	var group: Array[SimUnit] = []
	for uid in uids:
		var u := get_unit(uid)
		if u != null and u.state != SimUnit.State.GARRISONED:
			group.append(u)
	if group.is_empty():
		return
	p = map_clamp(p)
	var centre := Vector2.ZERO
	var slowest := INF
	for u in group:
		centre += u.pos
		slowest = minf(slowest, u.speed)
	centre /= float(group.size())
	var fwd := (p - centre).normalized()
	if fwd == Vector2.ZERO:
		fwd = Vector2(0, -1)
	var right := Vector2(-fwd.y, fwd.x)
	group.sort_custom(func(a: SimUnit, b: SimUnit) -> bool:
		var ra: int = RANK.get(a.cls, 1)
		var rb: int = RANK.get(b.cls, 1)
		if ra != rb:
			return ra < rb
		return a.id < b.id)
	var n := group.size()
	var cols := maxi(1, ceili(sqrt(float(n) * 2.0)))
	var spacing := 1.6
	var shared := PackedVector2Array()
	if n > 1 or centre.distance_to(p) > 10.0:
		shared = nav.find_path(group[0].pos if n == 1 else centre, p, group[0].owner)
	for i in n:
		var u := group[i]
		var row := i / cols
		var in_row := mini(cols, n - row * cols)
		var col := i % cols
		var off := right * (float(col) - float(in_row - 1) * 0.5) * spacing - fwd * float(row) * spacing * (1.4 if u.cls in ["cavalry", "siege"] else 1.0)
		if n == 1:
			off = Vector2.ZERO
		u.task_id = -1
		u.detour = Vector2.INF
		u.state = SimUnit.State.MOVING
		u.target_uid = -1
		u.target_bid = -1
		u.ordered_target = false
		u.attack_move = attack_move
		u.home = Vector2.INF
		u.target = nav.nearest_free(map_clamp(p + off), u.owner)
		u.group_speed = slowest if n > 1 else 0.0
		u.path = PackedVector2Array()
		u.path_i = 0
		for w in shared:
			var wp: Vector2 = w + off * 0.5
			u.path.append(wp if nav.walkable_at(wp, u.owner) else w)
		if u.path.size() > 0:
			u.path[u.path.size() - 1] = u.target


func order_attack(uids: Array, target_uid: int, target_bid: int) -> void:
	var goal := Vector2.ZERO
	var tu := get_unit(target_uid)
	var tb := get_building(target_bid)
	if tu == null and tb == null:
		return
	goal = tu.pos if tu != null else tb.pos
	for uid in uids:
		var u := get_unit(uid)
		if u == null or u.attack <= 0.0 or u.state == SimUnit.State.GARRISONED:
			continue
		_set_idle(u)
		u.target_uid = target_uid
		u.target_bid = target_bid
		u.ordered_target = true
		u.state = SimUnit.State.ATTACKING
		u.target = goal
		if u.pos.distance_to(goal) > 14.0:
			u.path = nav.find_path(u.pos, goal, u.owner)


func set_stance(uids: Array, stance: String) -> void:
	for uid in uids:
		var u := get_unit(uid)
		if u != null and u.is_military():
			u.stance = stance
			if stance == "hold":
				_set_idle(u)


# --- Garrison (brief 9.5: workers hide in Settlements and add arrows) -------------

func garrisoned_in(bid: int) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u in units:
		if u.garrison_id == bid and u.state == SimUnit.State.GARRISONED:
			out.append(u)
	return out


func garrison(uid: int, bid: int) -> bool:
	var u := get_unit(uid)
	var b := get_building(bid)
	if u == null or b == null or u.type != "worker" or b.type != "settlement" or not b.complete or b.owner != u.owner:
		return false
	if u.garrison_id == bid:
		return true
	if garrisoned_in(bid).size() >= int(DataDB.balance().settlements.max_garrison):
		return false
	_set_idle(u)
	u.garrison_id = bid
	u.state = SimUnit.State.GARRISONED
	u.pos = b.pos
	u.target = b.pos
	return true


func ungarrison_unit(u: SimUnit) -> void:
	var b := get_building(u.garrison_id)
	u.garrison_id = -1
	u.state = SimUnit.State.IDLE
	var a := float(u.id % 12) / 12.0 * TAU
	if b != null:
		u.pos = nav.nearest_free(b.pos + Vector2(cos(a), sin(a)) * (b.footprint * 0.5 + 1.5), u.owner)
	u.target = u.pos


func ungarrison(bid: int) -> void:
	for u in garrisoned_in(bid):
		u.flee_from = -1
		ungarrison_unit(u)


func order_stop(uids: Array) -> void:
	for uid in uids:
		var u := get_unit(uid)
		if u != null:
			_set_idle(u)


func order_work(uid: int, bid: int) -> bool:
	var u := get_unit(uid)
	var b := get_building(bid)
	if u == null or b == null:
		return false
	if not b.complete:
		_send_to_build(u, b)
		return true
	return _send_to_work(u, b)


func _move(u: SimUnit, p: Vector2, i: int, n: int) -> void:
	var cols := ceili(sqrt(float(n)))
	var off := Vector2(float(i % cols) - float(cols - 1) * 0.5, float(i / cols) - float(cols - 1) * 0.5) * 1.4
	u.task_id = -1
	u.detour = Vector2.INF
	u.state = SimUnit.State.MOVING
	u.target = map_clamp(p + off)


func map_clamp(p: Vector2) -> Vector2:
	var h := map.half() - 2.0
	return Vector2(clampf(p.x, -h, h), clampf(p.y, -h, h))


# --- Training ------------------------------------------------------------------

func train_error(bid: int, unit_id: String) -> String:
	var b := get_building(bid)
	if b == null or not b.complete:
		return "Not built yet"
	var d := DataDB.building(b.type)
	if not d.get("trains", []).has(unit_id):
		return "Cannot train that here"
	var ud := DataDB.support_unit(unit_id)
	var line := DataDB.unit_line(unit_id)
	if ud.is_empty() and line.is_empty():
		return "Arrives in a later update"
	if not line.is_empty():
		var nm: Variant = line.names[mini(players[b.owner].age, line.names.size() - 1)]
		if nm == null:
			for i in line.names.size():
				if line.names[i] != null:
					return "Requires %s" % DataDB.age(i).name
	elif int(ud.get("age", 0)) > players[b.owner].age:
		return "Requires %s" % DataDB.age(int(ud.age)).name
	if unit_id == "trade_cart":
		var lim := expansion.cart_limit(b.owner)
		if lim == 0:
			return "Carts need a Settlement besides the Capital"
		if expansion.cart_count(b.owner) >= lim:
			return "Limit: 1 cart per Settlement besides the Capital (%d)" % lim
	if unit_id == "general":
		var n := units_of(b.owner, "general").size()
		for o in buildings:
			if o.owner == b.owner:
				for q in o.queue:
					if q.unit == "general":
						n += 1
		if n >= int(DataDB.balance().general.max_per_player):
			return "Only one General at a time"
	var qmax := int(DataDB.balance().training.queue_max)
	if b.queue.size() >= qmax:
		return "Queue full"
	if unit_id == "scholar" and b.scholars + b.queue.size() >= int(d.get("scholar_slots", 4)):
		return "Scholar Hall is full"
	if pop_used(b.owner) + _unit_pop(unit_id) > pop_cap(b.owner):
		return "Population limit reached"
	return missing_text(b.owner, unit_cost(b.owner, unit_id))


func train(bid: int, unit_id: String) -> Dictionary:
	var err := train_error(bid, unit_id)
	if err != "":
		return {"ok": false, "reason": err}
	var b := get_building(bid)
	var cost := unit_cost(b.owner, unit_id)
	_pay(b.owner, cost)
	var t := train_time(b.owner, unit_id)
	b.queue.append({"unit": unit_id, "t_left": t, "total": t, "cost": cost})
	return {"ok": true, "reason": ""}


func train_time(pid: int, unit_id: String) -> float:
	var d := DataDB.unit_line(unit_id)
	if d.is_empty():
		d = DataDB.support_unit(unit_id)
	if not players[pid].mods.get("train_time_fixed_s", []).is_empty():
		return float(DataDB.balance().training.iron_will_train_time_s)
	return float(d.train_time_s) * players[pid].nation_mod("train_time_mult", "unit", unit_id)


func cancel_train(bid: int, index: int) -> void:
	var b := get_building(bid)
	if b == null or index < 0 or index >= b.queue.size():
		return
	_refund(b.owner, b.queue[index].cost, float(DataDB.balance().construction.cancel_refund))
	b.queue.remove_at(index)


func set_rally(bid: int, p: Vector2) -> void:
	var b := get_building(bid)
	if b != null:
		b.rally = map_clamp(p)


# --- Research --------------------------------------------------------------------

func research_state(pid: int, rid: String) -> String:
	## "done", "running", "locked", "available"
	var p := players[pid]
	if p.has_research(rid):
		return "done"
	for b in buildings:
		if b.owner == pid and b.research.get("id", "") == rid:
			return "running"
	if int(DataDB.research(rid).age) > p.age:
		return "locked"
	return "available"


func research_error(bid: int, rid: String) -> String:
	var b := get_building(bid)
	if b == null or b.type != "archive" or not b.complete:
		return "Needs a finished Archive"
	if b.busy_research():
		return "This Archive is busy"
	var st := research_state(b.owner, rid)
	if st == "done":
		return "Already researched"
	if st == "running":
		return "Already being researched"
	if st == "locked":
		return "Requires %s" % DataDB.age(int(DataDB.research(rid).age)).name
	return missing_text(b.owner, research_cost(b.owner, rid))


func start_research(bid: int, rid: String) -> Dictionary:
	var err := research_error(bid, rid)
	if err != "":
		return {"ok": false, "reason": err}
	var b := get_building(bid)
	var cost := research_cost(b.owner, rid)
	_pay(b.owner, cost)
	var t := float(DataDB.age(int(DataDB.research(rid).age)).research_time_s) * expansion.effect(b.owner, "research_time_mult", 1.0)
	b.research = {"id": rid, "t_left": t, "total": t, "cost": cost, "advance": false}
	return {"ok": true, "reason": ""}


func cancel_research(bid: int) -> void:
	var b := get_building(bid)
	if b == null or b.research.is_empty():
		return
	_refund(b.owner, b.research.cost, float(DataDB.balance().construction.cancel_refund))
	if b.research.advance:
		players[b.owner].advancing = false
	b.research = {}


func age_researches_done(pid: int) -> bool:
	for r in DataDB.researches_for_age(players[pid].age):
		if not players[pid].has_research(r.id):
			return false
	return true


func advance_error(bid: int) -> String:
	var b := get_building(bid)
	if b == null or b.type != "archive" or not b.complete:
		return "Needs a finished Archive"
	var p := players[b.owner]
	if p.age >= DataDB.age_count() - 1:
		return "Final age reached"
	if p.advancing:
		return "Already advancing"
	if b.busy_research():
		return "This Archive is busy"
	if not age_researches_done(b.owner):
		return "Finish all 3 researches of this age first"
	return missing_text(b.owner, advance_cost(b.owner))


func start_advance(bid: int) -> Dictionary:
	var err := advance_error(bid)
	if err != "":
		return {"ok": false, "reason": err}
	var b := get_building(bid)
	var cost := advance_cost(b.owner)
	_pay(b.owner, cost)
	var t := float(DataDB.raw.ages.advance_time_s)
	b.research = {"id": "advance", "t_left": t, "total": t, "cost": cost, "advance": true}
	players[b.owner].advancing = true
	return {"ok": true, "reason": ""}


func _apply_research(p: PlayerState, r: Dictionary) -> void:
	if not p.researches_done.has(r.id):
		p.researches_done.append(r.id)
	if r.category == "civic":
		p.civics_done += 1
	for e in r.effects:
		match String(e.type):
			"cap_mult":
				for res in e.resources:
					p.cap_research_mult[res] = float(p.cap_research_mult.get(res, 0.0)) + float(e.value)
			"pop_cap_add", "settlement_limit_add":
				pass  # derived from civics_done (DataDB.pop_cap / settlement_limit)
			_:
				p.mods[e.type] = p.mods.get(e.type, []) + [e]


# --- Simulation ------------------------------------------------------------------

## Advances real time; runs whole fixed ticks. Returns the number of ticks run.
func advance(dt: float) -> int:
	_accum += dt
	var n := 0
	while _accum >= tick_dt:
		_accum -= tick_dt
		tick()
		n += 1
	return n


## Fraction of the next tick already elapsed (for smooth view interpolation).
func alpha() -> float:
	return _accum / tick_dt


func tick() -> void:
	var dt := tick_dt
	time_s += dt
	if over:
		return
	_tick_units(dt)
	combat.tick(dt)
	expansion.tick(dt)
	_tick_buildings(dt)
	market.tick(dt)
	_update_income()
	for p in players:
		for k in p.income:
			p.stock[k] = float(p.stock[k]) + float(p.income[k]) * dt / 60.0


func _tick_units(dt: float) -> void:
	for u in units:
		if u.state != SimUnit.State.MOVING:
			continue
		var goal := u.target
		if u.path_i < u.path.size():
			goal = u.path[u.path_i]
		if step_unit(u, dt, goal, false):
			if u.path_i < u.path.size():
				u.path_i += 1
			else:
				u.group_speed = 0.0
				_arrive(u)
			continue
		# A unit that stops getting closer (blocked goal, crowding) arrives where it is.
		var tgt := goal if u.path_i < u.path.size() else u.target
		if tgt != u.stuck_goal:
			u.stuck_goal = tgt
			u.stuck_best = INF
			u.stuck_t = 0.0
		var d := u.pos.distance_to(tgt)
		if d < u.stuck_best - 0.5:
			u.stuck_best = d
			u.stuck_t = 0.0
		else:
			u.stuck_t += dt
			if u.stuck_t > 4.0:
				u.stuck_t = 0.0
				if u.path_i < u.path.size():
					u.path_i += 1
				else:
					u.group_speed = 0.0
					_arrive(u)


## Moves a unit one tick toward goal with local building avoidance.
## Returns true on arrival. chase = following a moving enemy.
func step_unit(u: SimUnit, dt: float, goal: Vector2, chase: bool) -> bool:
	if chase and u.path_i < u.path.size():
		if u.pos.distance_to(u.path[u.path_i]) < 1.0:
			u.path_i += 1
		if u.path_i < u.path.size():
			goal = u.path[u.path_i]
	var final_goal := goal
	if u.detour != Vector2.INF:
		goal = u.detour
	else:
		var d := _detour_for(u, final_goal)
		if d != Vector2.INF:
			u.detour = d
			goal = d
	var to := goal - u.pos
	var spd := u.group_speed if u.group_speed > 0.0 else u.speed
	var road := expansion.effect(u.owner, "speed_mult_own_land", 1.0)
	if road > 1.0 and territory_owner(u.pos) == u.owner:
		spd *= road
	var step := spd * dt
	if to.length() <= step:
		u.pos = goal
		if u.detour != Vector2.INF:
			u.detour = Vector2.INF
			return false
		return true
	var dir := to.normalized()
	u.heading = atan2(dir.x, dir.y)
	u.pos += dir * step
	return false


## Simple building avoidance: if the straight line to the target crosses a
## building, walk to the best corner of its (padded) footprint first.
## Full group pathfinding arrives with milestone 3.
func _detour_for(u: SimUnit, goal: Vector2) -> Vector2:
	var hit: SimBuilding = null
	var hit_t := INF
	for b in buildings:
		if b.id == u.task_id or b.id == u.target_bid or (b.type == "gate" and b.owner == u.owner):
			continue
		if absf(b.pos.x - u.pos.x) > 40.0 or absf(b.pos.y - u.pos.y) > 40.0:
			continue
		var t := _seg_box_t(u.pos, goal, b.pos, b.footprint * 0.5 + 0.3)
		if t < hit_t:
			hit_t = t
			hit = b
	if hit == null:
		return Vector2.INF
	var h := hit.footprint * 0.5 + 0.9
	var best := Vector2.INF
	var best_cost := INF
	for c in [Vector2(h, h), Vector2(-h, h), Vector2(h, -h), Vector2(-h, -h)]:
		var corner: Vector2 = hit.pos + c
		if corner.distance_squared_to(u.pos) < 0.05:
			continue
		if _seg_box_t(u.pos, corner, hit.pos, hit.footprint * 0.5 + 0.3) < INF:
			continue
		var cost := u.pos.distance_to(corner) + corner.distance_to(goal)
		if cost < best_cost:
			best_cost = cost
			best = corner
	if best == Vector2.INF:
		# Inside or wedged: step straight out of the box.
		var d := u.pos - hit.pos
		if absf(d.x) > absf(d.y):
			best = Vector2(hit.pos.x + signf(d.x) * h, u.pos.y)
		else:
			best = Vector2(u.pos.x, hit.pos.y + signf(d.y if d.y != 0.0 else 1.0) * h)
	return best


## Entry parameter (0..1) of segment a→b into the axis-aligned box, or INF.
static func _seg_box_t(a: Vector2, b: Vector2, c: Vector2, h: float) -> float:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 2:
		var p0 := a[axis] - c[axis]
		var dd := d[axis]
		if absf(dd) < 1e-6:
			if absf(p0) > h:
				return INF
			continue
		var ta := (-h - p0) / dd
		var tb := (h - p0) / dd
		if ta > tb:
			var tmp := ta
			ta = tb
			tb = tmp
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return INF
	if t0 <= 0.0 and t1 >= 1.0 and absf(a.x - c.x) < h and absf(a.y - c.y) < h and absf(b.x - c.x) < h and absf(b.y - c.y) < h:
		return INF  # both ends inside (e.g. a worker on its own field)
	return t0


func _arrive(u: SimUnit) -> void:
	var b := get_building(u.task_id)
	if b == null:
		_set_idle(u)
		return
	if not b.complete:
		u.state = SimUnit.State.BUILDING
		u.heading = atan2(b.pos.x - u.pos.x, b.pos.y - u.pos.y)
	elif GATHER_TYPES.has(b.type):
		u.state = SimUnit.State.WORKING
		var look: Vector2 = b.pos
		if b.node_index >= 0:
			look = map.nodes[b.node_index].pos
		u.heading = atan2(look.x - u.pos.x, look.y - u.pos.y)
	else:
		_set_idle(u)


func _tick_buildings(dt: float) -> void:
	var speeds: Dictionary = DataDB.balance().construction.builder_speed_mult
	var c: Dictionary = DataDB.balance().construction
	for b in buildings.duplicate():
		if not b.complete:
			var n := 0
			for u in units:
				if u.task_id == b.id and u.state == SimUnit.State.BUILDING:
					n += 1
			if n > 0:
				var mult := float(speeds.get(str(mini(n, 4)), 1.0)) + maxf(0.0, n - 4) * float(c.extra_builder_step)
				var bd := DataDB.building("wall" if b.type == "gate" else b.type)
				var t := float(bd.get("build_time_s", bd.get("build_time_s_per_segment", 3))) * players[b.owner].nation_mod("build_time_mult", "building", b.type)
				var dp := dt / t * mult
				b.progress = minf(1.0, b.progress + dp)
				b.hp = minf(b.max_hp, b.hp + b.max_hp * 0.9 * dp)
				if b.progress >= 1.0:
					b.complete = true
					_on_completed(b, true)
			continue
		if b.hp < b.max_hp and time_s - b.last_damage_s >= float(c.auto_repair_delay_s):
			b.hp = minf(b.max_hp, b.hp + float(c.auto_repair_hp_per_s) * dt)
		if not b.queue.is_empty():
			var q: Dictionary = b.queue[0]
			q.t_left = float(q.t_left) - dt
			if q.t_left <= 0.0:
				b.queue.pop_front()
				_finish_training(b, q.unit)
		if not b.research.is_empty():
			b.research.t_left = float(b.research.t_left) - dt
			if b.research.t_left <= 0.0:
				var r: Dictionary = b.research
				b.research = {}
				_finish_research(b, r)


func _finish_training(b: SimBuilding, unit_id: String) -> void:
	if unit_id == "scholar":
		b.scholars += 1
		return
	var exit_dir := Vector2(0, 1)
	if b.rally != Vector2.INF:
		exit_dir = (b.rally - b.pos).normalized()
	var u := _spawn_unit(b.owner, unit_id, b.pos + exit_dir * (b.footprint * 0.5 + 1.2))
	if unit_id == "trade_cart":
		expansion.on_cart_spawned(u)
		return
	if b.rally != Vector2.INF:
		var rb := building_at(b.rally)
		if rb != null and rb.owner == b.owner and u.type == "worker" and (not rb.complete or GATHER_TYPES.has(rb.type)):
			order_work(u.id, rb.id)
		else:
			_move(u, b.rally, u.id % 5, 5)
			if u.is_military() and u.pos.distance_to(b.rally) > 10.0:
				u.path = nav.find_path(u.pos, u.target, u.owner)


func _finish_research(b: SimBuilding, r: Dictionary) -> void:
	var p := players[b.owner]
	if r.advance:
		p.advancing = false
		p.age += 1
		p.age_reached_s.append(time_s)
		_refresh_units(p.id)
		age_advanced.emit(p.id, p.age)
		borders_changed.emit()
		return
	_apply_research(p, DataDB.research(r.id))
	_refresh_units(p.id)
	research_finished.emit(p.id, r.id, b.id)


## Every unit on the field upgrades instantly and for free (brief 9.1).
func _refresh_units(pid: int) -> void:
	for u in units:
		if u.owner == pid:
			combat.refresh_unit(u)


func _on_completed(b: SimBuilding, emit_done: bool) -> void:
	b.hp = maxf(b.hp, b.max_hp if not emit_done else b.hp)
	if emit_done:
		b.hp = b.max_hp
	# Builders start working in the gathering building they built (brief 8).
	var builders: Array[SimUnit] = []
	for u in units:
		if u.task_id == b.id:
			builders.append(u)
	for u in builders:
		_set_idle(u)
		if GATHER_TYPES.has(b.type):
			_send_to_work(u, b)
	if b.type == "monument" and b.variant != "":
		expansion.on_monument_completed(b)
		expansion.refresh()
	if emit_done:
		building_completed.emit(b)
	if b.type == "settlement" or b.type == "shrine" or b.type == "bastion":
		_update_push()
		borders_changed.emit()


func _update_income() -> void:
	var r: Dictionary = DataDB.raw.resources
	_work_count.clear()
	for u in units:
		if u.state == SimUnit.State.WORKING:
			_work_count[u.task_id] = int(_work_count.get(u.task_id, 0)) + 1
	for p in players:
		var raw := {"harvest": 0.0, "lumber": 0.0, "coin": 0.0, "ore": 0.0, "insight": 0.0}
		var count := {"harvest": 0, "lumber": 0, "coin": 0, "ore": 0, "insight": 0}
		var boosted := {}
		for b in buildings:
			if b.owner == p.id and b.complete and BOOST_TYPES.has(b.type):
				boosted["%d:%s" % [b.settlement_id, BOOST_TYPES[b.type]]] = true
		var bonus := boost_bonus(p.id)
		for b in buildings:
			if b.owner != p.id or not b.complete:
				continue
			if GATHER_TYPES.has(b.type):
				var res: String = GATHER_TYPES[b.type]
				var n := int(_work_count.get(b.id, 0))
				var mult := 1.0 + (bonus if boosted.has("%d:%s" % [b.settlement_id, res]) else 0.0)
				raw[res] += float(n) * float(r.worker_rate_per_min[res]) * mult
				count[res] += n
			elif b.type == "settlement":
				raw.coin += float(r.capital_tax_coin_per_min if b.is_capital else r.settlement_tax_coin_per_min)
			elif b.type == "scholar_hall":
				raw.insight += float(b.scholars) * float(r.scholar_rate_per_min)
				count.insight += b.scholars
		for k in raw:
			raw[k] *= 1.0 + expansion.gather_bonus(p.id, k)
		raw.coin += expansion.trade_income(p.id)
		count.coin += expansion.cart_count(p.id) if raw.coin > 0.0 else 0
		p.raw_income = raw
		p.gatherers = count
		var inc := {}
		for k in raw:
			inc[k] = minf(float(raw[k]), cap(p.id, k))
		p.income = inc


# --- Bazaar -----------------------------------------------------------------------

func spread_mult(pid: int) -> float:
	var m := players[pid].nation_mod("bazaar_spread_mult")
	m *= expansion.effect(pid, "bazaar_spread_mult", 1.0)
	for e in players[pid].mods.get("bazaar_spread_mult", []):
		m *= float(e.value)
	return m


func has_bazaar(pid: int) -> bool:
	for b in buildings_of(pid, "bazaar"):
		if b.complete:
			return true
	return false


func trade(pid: int, good: String, buy: bool) -> Dictionary:
	if not has_bazaar(pid):
		return {"ok": false, "reason": "Needs a finished Bazaar"}
	if int(DataDB.resource(good).unlock_age) > players[pid].age:
		return {"ok": false, "reason": "%s is not unlocked yet" % DataDB.resource(good).name}
	var price := market.price(good, buy, spread_mult(pid))
	var lot := market.lot()
	var p := players[pid]
	if buy:
		if float(p.stock.coin) < price:
			return {"ok": false, "reason": "Not enough Coin"}
		p.stock.coin = float(p.stock.coin) - price
		p.stock[good] = float(p.stock[good]) + lot
	else:
		if float(p.stock[good]) < lot:
			return {"ok": false, "reason": "Not enough %s" % DataDB.resource(good).name}
		p.stock[good] = float(p.stock[good]) - lot
		p.stock.coin = float(p.stock.coin) + price
	market.apply_trade(good, buy)
	return {"ok": true, "reason": "", "price": price}


# --- Determinism -------------------------------------------------------------------

func checksum() -> int:
	var parts := [snappedf(time_s, 0.001)]
	for p in players:
		parts.append([p.age, p.researches_done, snappedf(p.stock.harvest, 0.01), snappedf(p.stock.lumber, 0.01), snappedf(p.stock.coin, 0.01)])
	for b in buildings:
		parts.append([b.id, b.type, b.owner, b.pos, snappedf(b.progress, 0.0001)])
	for u in units:
		parts.append([u.id, snappedf(u.pos.x, 0.01), snappedf(u.pos.y, 0.01), u.state])
	return hash(str(parts))
