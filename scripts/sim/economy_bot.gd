class_name EconomyBot
extends RefCounted
## A simple scripted economy player: trains workers, builds the economy,
## researches and advances ages. Used by the scripted economy test (brief 22,
## milestone 2) and to keep rival Capitals alive until the real AI (milestone 5).

var gs: GameState
var pid: int
var think_interval := 1.0
var target_workers := 34
var max_age := 2
var _t := 0.0
var _rng_i := 0


func _init(state: GameState, player_id: int) -> void:
	gs = state
	pid = player_id


func update(dt: float) -> void:
	_t += dt
	if _t < think_interval:
		return
	_t = 0.0
	think()


func think() -> void:
	var p := gs.player(pid)
	if p.defeated:
		return
	_research_and_advance(p)
	_trade(p)
	_train_workers(p)
	_use_idle_workers(p)
	_carts_and_monuments(p)


## Milestone 4: a trade cart per extra Settlement, and a Monument when rich.
func _carts_and_monuments(p: PlayerState) -> void:
	var ex := gs.expansion
	if ex.cart_count(pid) < ex.cart_limit(pid):
		for b in gs.buildings_of(pid, "bazaar"):
			if gs.train_error(b.id, "trade_cart") == "":
				gs.train(b.id, "trade_cart")
				break
	if p.age < 1 or not gs.idle_workers(pid).size() > 0:
		return
	for b in gs.buildings_of(pid, "monument"):
		if not b.complete:
			return
	for m in DataDB.monuments():
		if int(m.age) > p.age or ex.monument_error(pid, m.id) != "":
			continue
		var cost := ex.monument_cost(pid, m.id)
		var rich := true
		for k in cost:
			if float(p.stock.get(k, 0.0)) < float(cost[k]) * 1.6:
				rich = false
		if not rich:
			continue
		var spot := find_spot("monument")
		if spot == Vector2.INF:
			return
		var ids: Array = []
		for u in gs.idle_workers(pid).slice(0, 3):
			ids.append(u.id)
		gs.place_monument(pid, m.id, spot, ids)
		return


func _research_and_advance(p: PlayerState) -> void:
	# Grow the economy first: research once the workforce is half built.
	if gs.units_of(pid, "worker").size() < 7 + 5 * p.age and not gs.idle_workers(pid).is_empty():
		return
	for b in gs.buildings_of(pid, "archive"):
		if not b.complete or b.busy_research():
			continue
		if gs.age_researches_done(pid):
			if p.age < max_age and gs.advance_error(b.id) == "":
				gs.start_advance(b.id)
			continue
		for r in DataDB.researches_for_age(p.age):
			if gs.research_error(b.id, r.id) == "":
				gs.start_research(b.id, r.id)
				break


func _goal_cost() -> Dictionary:
	# What the bot is saving for: the next research or the age advance.
	var p := gs.player(pid)
	if gs.age_researches_done(pid):
		return gs.advance_cost(pid)
	for r in DataDB.researches_for_age(p.age):
		if gs.research_state(pid, r.id) == "available":
			return gs.research_cost(pid, r.id)
	return {}


func _trade(p: PlayerState) -> void:
	if not gs.has_bazaar(pid):
		return
	var goal := _goal_cost()
	var lot := gs.market.lot()
	var need_coin := float(goal.get("coin", 0)) - float(p.stock.coin)
	if need_coin > 0.0:
		var best := ""
		var best_surplus := 0.0
		for good in Market.GOODS:
			if int(DataDB.resource(good).unlock_age) > p.age:
				continue
			var surplus := float(p.stock[good]) - float(goal.get(good, 0)) - 30.0
			# A resource flowing near its cap refills fast: sell into the goal.
			if float(p.income.get(good, 0.0)) >= gs.cap(pid, good) * 0.6:
				surplus = float(p.stock[good]) - 30.0
			if surplus >= lot and surplus > best_surplus:
				best = good
				best_surplus = surplus
		if best != "":
			gs.trade(pid, best, false)
		return
	for good in Market.GOODS:
		if int(DataDB.resource(good).unlock_age) > p.age:
			continue
		if float(p.stock[good]) < float(goal.get(good, 0)) and float(p.stock.coin) - gs.market.price(good, true) >= float(goal.get("coin", 0)):
			gs.trade(pid, good, true)
			return


func _train_workers(p: PlayerState) -> void:
	var workers := gs.units_of(pid, "worker").size()
	if gs.idle_workers(pid).size() >= 2:
		return
	for s in gs.settlements_of(pid):
		if not s.complete or s.queue.size() >= 2:
			continue
		if workers + s.queue.size() >= mini(target_workers, 14 + 12 * p.age):
			continue
		gs.train(s.id, "worker")
	for h in gs.buildings_of(pid, "scholar_hall"):
		if h.complete and h.queue.is_empty() and float(p.stock.coin) > 160:
			gs.train(h.id, "scholar")


func _use_idle_workers(p: PlayerState) -> void:
	var idle := gs.idle_workers(pid)
	if idle.is_empty():
		return
	# Help unfinished buildings first.
	for b in gs.buildings_of(pid):
		if not b.complete and _builders(b) < 2 and not idle.is_empty():
			gs.order_work(idle.pop_back().id, b.id)
	# Fill free gathering slots where income is under the cap.
	for res in ["lumber", "harvest", "ore"]:
		if idle.is_empty():
			return
		if float(p.raw_income.get(res, 0.0)) >= gs.cap(pid, res):
			continue
		for b in gs.buildings_of(pid):
			if b.complete and GameState.GATHER_TYPES.get(b.type, "") == res:
				while gs.free_slots(b) > 0 and not idle.is_empty():
					gs.order_work(idle.pop_back().id, b.id)
	if idle.is_empty():
		return
	var wanted := _wanted_buildings(p)
	for i in wanted.size():
		var next: String = wanted[i]
		if not gs.can_afford(pid, gs.building_cost(pid, next)):
			if next == "archive":
				return  # save up for the Archive
			continue
		if next != "bazaar" and gs.units_of(pid, "worker").size() >= 10 + 6 * p.age and not _keeps_goal(next):
			continue
		var spot := find_spot(next)
		if spot != Vector2.INF:
			var crew := [idle.pop_back().id]
			if not idle.is_empty():
				crew.append(idle.pop_back().id)
			gs.place_building(pid, next, spot, crew)
			return


## True if building `type` still leaves enough stock for the age advance.
func _keeps_goal(type: String) -> bool:
	var goal := _goal_cost()
	var cost := gs.building_cost(pid, type)
	var p := gs.player(pid)
	for k in cost:
		if float(p.stock[k]) - float(cost[k]) < float(goal.get(k, 0)):
			return false
	return true


func _builders(b: SimBuilding) -> int:
	var n := 0
	for u in gs.units:
		if u.task_id == b.id:
			n += 1
	return n


func _count(type: String) -> int:
	return gs.buildings_of(pid, type).size()


func _slots(res: String) -> int:
	var n := 0
	for b in gs.buildings_of(pid):
		if GameState.GATHER_TYPES.get(b.type, "") == res:
			n += b.slots
	return n


## Buildings the bot wants next, most important first.
func _wanted_buildings(p: PlayerState) -> Array[String]:
	var rate: Dictionary = DataDB.raw.resources.worker_rate_per_min
	var out: Array[String] = []
	if _count("archive") == 0:
		out.append("archive")
	if _slots("lumber") < 3:
		out.append("sawpit")
	if _count("field") < 3:
		out.append("field")
	if _count("bazaar") == 0 and _count("field") >= 3:
		out.append("bazaar")
	# Then the gathering building whose resource is furthest below its cap.
	var gather := {"harvest": "field", "lumber": "sawpit", "ore": "mineshaft"}
	var order := []
	for res in gather:
		var c := gs.cap(pid, res)
		if c <= 0.0:
			continue
		var fill := float(_slots(res)) * float(rate[res]) / c
		if fill < 1.0:
			order.append([fill, gather[res]])
	order.sort_custom(func(x, y): return x[0] < y[0])
	for o in order:
		out.append(o[1])
	if p.age >= 2 and _count("scholar_hall") == 0:
		out.insert(0, "scholar_hall")
	if p.age >= 1 and gs.settlements_of(pid).size() < mini(gs.settlement_limit(pid), 2):
		out.insert(0, "settlement")
	if gs.settlements_of(pid).size() >= 2 and _count("bazaar") == 0:
		out.append("bazaar")
	if _count("timber_yard") == 0:
		out.append("timber_yard")
	if _count("mill") == 0:
		out.append("mill")
	if p.age >= 1 and _count("forge") == 0:
		out.append("forge")
	return out


## A valid spot for a building near the Capital (or next to a free resource node).
func find_spot(type: String) -> Vector2:
	var cap := gs.capital_of(pid)
	if cap == null:
		return Vector2.INF
	var lim: Dictionary = DataDB.building(type).limit
	if type == "settlement":
		var r0 := gs.border_radius(pid) + 6.0
		var best_s := Vector2.INF
		var best_v := -INF
		for k in 24:
			var a := TAU * float(k) / 24.0
			for dr: float in [0.0, 4.0, 8.0]:
				var sp: Vector2 = cap.pos + Vector2(cos(a), sin(a)) * (r0 + dr)
				if gs.placement_error(pid, type, sp) != "":
					continue
				# Prefer spots toward the map centre (more land, rich spots).
				var v: float = -sp.length()
				if v > best_v:
					best_v = v
					best_s = sp
		return best_s
	if lim.type == "near_resource":
		var best := Vector2.INF
		var best_d := INF
		for n in gs.map.nodes:
			if n.kind != lim.resource_node or gs.territory_owner(n.pos + (cap.pos - n.pos).normalized() * float(n.radius)) != pid:
				continue
			var fp := float(DataDB.building(type).footprint_m)
			for k in 16:
				var a := TAU * float(k) / 16.0
				var p: Vector2 = n.pos + Vector2(cos(a), sin(a)) * (float(n.radius) * 0.8 + fp * 0.5 + 1.0)
				var d := p.distance_to(cap.pos)
				if d < best_d and gs.placement_error(pid, type, p) == "":
					best = p
					best_d = d
		return best
	for s in gs.settlements_of(pid):
		if not s.complete:
			continue
		var r := 9.0
		while r < gs.border_radius(pid):
			var steps := int(r * 0.9)
			for k in steps:
				var a := TAU * float(k) / float(steps) + r * 0.37
				var p := s.pos + Vector2(cos(a), sin(a)) * r
				if gs.placement_error(pid, type, p) == "":
					return p
			r += 2.5
	return Vector2.INF
