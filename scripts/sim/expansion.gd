class_name Expansion
extends RefCounted
## Milestone 4 rules (brief 6, 7.4, 11): the Capital hold countdown, allied
## victory helpers, trade carts and Monuments. Owned by GameState
## (gs.expansion); pure data like the rest of the simulation.

const CART_DWELL_S := 2.0        # a cart pauses this long at each end of its route

var gs: GameState
var built := {}                  # monument id -> true once anyone finished it (forever)
var holds := {}                  # victim pid -> {captor, sid, t_left, total}
var _fx: Array = []              # per player: effect type -> combined value


func _init(state: GameState) -> void:
	gs = state


# --- Capital hold (brief 6.2) ------------------------------------------------------

## Seconds the captor must hold a Capital, by the victim's Settlement count.
func hold_time(settlement_count: int) -> float:
	for br in DataDB.balance().capital_hold.brackets:
		if settlement_count >= int(br.min_settlements) and settlement_count <= int(br.max_settlements):
			return float(br.hold_s)
	return 60.0


## Called by GameState.capture_settlement after a Settlement changed hands.
## count_before = the old owner's Settlements before the capture.
func on_settlement_captured(sb: SimBuilding, old: int, captor: int, count_before: int) -> void:
	if sb.capital_of < 0:
		return
	if sb.capital_of == captor:
		# The owner retook its Capital: the countdown stops.
		sb.is_capital = true
		if holds.has(captor):
			holds.erase(captor)
			gs.notice.emit(captor, "%s retaken! The countdown stopped" % sb.name)
		return
	var victim := sb.capital_of
	if gs.player(victim).defeated:
		return
	if old == victim:
		var t := hold_time(count_before)
		holds[victim] = {"captor": captor, "sid": sb.id, "t_left": t, "total": t}
		gs.notice.emit(victim, "Your Capital %s is lost! Retake it in %d s or your nation falls" % [sb.name, int(t)])
		gs.notice.emit(captor, "Hold %s for %d s to conquer its nation" % [sb.name, int(t)])
	elif holds.has(victim):
		# A third nation took it from the captor: the hold restarts for them.
		var h: Dictionary = holds[victim]
		h.captor = captor
		h.t_left = h.total


func _tick_holds(dt: float) -> void:
	for victim: int in holds.keys():
		var h: Dictionary = holds[victim]
		var sb := gs.get_building(int(h.sid))
		if sb == null or gs.player(victim).defeated or sb.owner != int(h.captor):
			holds.erase(victim)
			continue
		h.t_left = float(h.t_left) - dt
		if h.t_left > 0.0:
			continue
		holds.erase(victim)
		var captor := int(h.captor)
		for s in gs.settlements_of(victim):
			gs.capture_settlement(s, captor, true)
		sb.capital_of = -1
		gs.notice.emit(captor, "%s's nation is conquered" % DataDB.nation(gs.player(victim).nation).get("name", "A rival"))
		gs.defeat(victim)


## Countdown shown on the HUD: {victim, captor, t_left, total, name} or {}.
func hold_for(pid: int) -> Dictionary:
	for victim: int in holds:
		var h: Dictionary = holds[victim]
		if victim == pid or int(h.captor) == pid:
			var sb := gs.get_building(int(h.sid))
			return {"victim": victim, "captor": int(h.captor), "t_left": float(h.t_left), "total": float(h.total),
				"name": sb.name if sb != null else ""}
	return {}


# --- Trade carts (brief 7.4) --------------------------------------------------------

## 1 cart per non-capital Settlement (Capital only = 0 carts).
func cart_limit(pid: int) -> int:
	var n := 0
	for s in gs.settlements_of(pid):
		if s.complete and not s.is_capital:
			n += 1
	return n * int(DataDB.balance().trade_carts.per_non_capital_settlement)


func cart_count(pid: int) -> int:
	var n := gs.units_of(pid, "trade_cart").size()
	for b in gs.buildings:
		if b.owner == pid:
			for q in b.queue:
				if q.unit == "trade_cart":
					n += 1
	return n


## Coin per one-way trip of a route of length d (grows with distance).
func trip_coin(pid: int, d: float) -> float:
	var k := float(DataDB.balance().trade_carts.coin_per_trip_at_100m)
	return k * pow(d / 100.0, 2.0) * effect(pid, "trade_cart_coin_mult", 1.0)


## Expected Coin per minute of one cart on a route of length d.
func route_rate(pid: int, d: float, speed: float) -> float:
	if d < 1.0 or speed <= 0.0:
		return 0.0
	var lap := 2.0 * d / speed + 2.0 * CART_DWELL_S
	return 2.0 * trip_coin(pid, d) * 60.0 / lap


## Auto-route: the own non-capital Settlement without a cart, farthest from the Capital.
func best_route(pid: int, skip_uid := -1) -> int:
	var cap := gs.capital_of(pid)
	if cap == null:
		return -1
	var served := {}
	for u in gs.units_of(pid, "trade_cart"):
		if u.id != skip_uid and u.route_sid >= 0:
			served[u.route_sid] = true
	var best := -1
	var best_d := -1.0
	for s in gs.settlements_of(pid):
		if s.is_capital or not s.complete or served.has(s.id):
			continue
		var d := s.pos.distance_to(cap.pos)
		if d > best_d:
			best_d = d
			best = s.id
	return best


func on_cart_spawned(u: SimUnit) -> void:
	u.route_sid = best_route(u.owner, u.id)
	u.to_capital = true
	if u.route_sid >= 0:
		_send_cart(u)


func _route_valid(u: SimUnit) -> bool:
	var s := gs.get_building(u.route_sid)
	return s != null and s.owner == u.owner and not s.is_capital and gs.capital_of(u.owner) != null


func _cart_stop(u: SimUnit) -> Vector2:
	var b: SimBuilding = gs.capital_of(u.owner) if u.to_capital else gs.get_building(u.route_sid)
	var dir := (u.pos - b.pos).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(0, 1)
	return gs.nav.nearest_free(b.pos + dir * (b.footprint * 0.5 + 1.5), u.owner)


func _send_cart(u: SimUnit) -> void:
	u.cart_wait = CART_DWELL_S
	gs.order_move([u.id], _cart_stop(u))
	u.state = SimUnit.State.MOVING


func _tick_carts(dt: float) -> void:
	for u in gs.units:
		if u.type != "trade_cart" or u.state == SimUnit.State.GARRISONED:
			continue
		if u.route_sid < 0 or not _route_valid(u):
			var r := best_route(u.owner, u.id) if gs.capital_of(u.owner) != null else -1
			if r != u.route_sid:
				u.route_sid = r
				if r >= 0:
					u.to_capital = true
					_send_cart(u)
			continue
		if u.state == SimUnit.State.IDLE:
			u.cart_wait -= dt
			if u.cart_wait <= 0.0:
				u.to_capital = not u.to_capital
				_send_cart(u)


## Coin per minute from every cart on a valid route (counts toward the Coin cap).
func trade_income(pid: int) -> float:
	var total := 0.0
	var cap := gs.capital_of(pid)
	if cap == null:
		return 0.0
	for u in gs.units:
		if u.owner != pid or u.type != "trade_cart" or u.route_sid < 0:
			continue
		if u.state == SimUnit.State.GARRISONED or not _route_valid(u):
			continue
		var s := gs.get_building(u.route_sid)
		total += route_rate(pid, s.pos.distance_to(cap.pos), u.speed)
	return total


func cart_route_text(u: SimUnit) -> String:
	if u.route_sid < 0 or not _route_valid(u):
		return "No route: build a Settlement away from your Capital"
	var s := gs.get_building(u.route_sid)
	var d := s.pos.distance_to(gs.capital_of(u.owner).pos)
	return "%s ⇄ Capital · %d m · +%d Coin per trip" % [s.name, int(d), int(round(trip_coin(u.owner, d)))]


# --- Monuments (brief 11) -----------------------------------------------------------

func monument_cost(pid: int, mid: String) -> Dictionary:
	var d := DataDB.monument(mid)
	var m := gs.player(pid).nation_mod("building_cost_mult", "building", "monument")
	m *= gs.player(pid).nation_mod("monument_cost_mult")
	var out := {}
	for k in d.get("cost", {}):
		out[k] = int(round(float(d.cost[k]) * m))
	return out


func monument_state(pid: int, mid: String) -> String:
	if built.has(mid):
		return "taken"
	for b in gs.buildings:
		if b.type == "monument" and b.variant == mid and b.owner == pid:
			return "building"
	if int(DataDB.monument(mid).age) > gs.player(pid).age:
		return "locked"
	return "available"


func monument_error(pid: int, mid: String) -> String:
	var d := DataDB.monument(mid)
	if d.is_empty():
		return "Unknown Monument"
	match monument_state(pid, mid):
		"taken":
			return "Already built: each Monument is unique"
		"building":
			return "You are already building it"
		"locked":
			return "Requires %s" % DataDB.age(int(d.age)).name
	return gs.missing_text(pid, monument_cost(pid, mid))


## Who finished a Monument (owner of the standing one), or -1.
func monument_owner(mid: String) -> int:
	for b in gs.buildings:
		if b.type == "monument" and b.variant == mid and b.complete:
			return b.owner
	return -1


## A Monument finished: it is unique forever; rivals' sites are cancelled with a partial refund.
func on_monument_completed(b: SimBuilding) -> void:
	built[b.variant] = true
	var refund := float(DataDB.raw.monuments.losing_race_refund)
	var name := String(DataDB.monument(b.variant).name)
	for o in gs.buildings.duplicate():
		if o.type == "monument" and o.variant == b.variant and o != b and not o.complete:
			gs._refund(o.owner, o.paid, refund)
			gs.notice.emit(o.owner, "%s was finished by a rival: your site is cancelled (%d%% back)" % [name, int(refund * 100)])
			gs._remove_building(o, "cancelled")
	gs.notice.emit(b.owner, "%s complete: %s" % [name, DataDB.monument(b.variant).get("bonus_text", "")])


# --- Monument effects ---------------------------------------------------------------

## Recomputes every player's Monument effects (after a Monument is finished,
## captured or destroyed) and applies building health and unit stats.
func refresh() -> void:
	_fx.clear()
	for p in gs.players:
		_fx.append({})
	for b in gs.buildings:
		if b.type != "monument" or not b.complete or b.variant == "":
			continue
		var fx: Dictionary = _fx[b.owner]
		for e in DataDB.monument(b.variant).get("effects", []):
			var t := String(e.type)
			match t:
				"gather_mult":
					for r in e.resources:
						fx["gather:" + r] = float(fx.get("gather:" + r, 0.0)) + float(e.value)
				"settlement_limit_add":
					fx[t] = float(fx.get(t, 0.0)) + float(e.value)
				"unit_cost_mult":
					fx["unit_cost:" + String(e["class"])] = float(e.value)
				"building_hp_mult", "range_mult":
					fx[t + ":" + String(e.building)] = float(e.value)
				"speed_mult":
					fx["speed_all"] = float(e.value)
				_:
					fx[t] = float(e.value)
	for b in gs.buildings:
		apply_building_hp(b)
	for p in gs.players:
		gs._refresh_units(p.id)


func effect(pid: int, key: String, default := 1.0) -> float:
	if pid < 0 or pid >= _fx.size():
		return default
	return float(_fx[pid].get(key, default))


func gather_bonus(pid: int, res: String) -> float:
	return effect(pid, "gather:" + res, 0.0)


func has_hall_of_laws(pid: int) -> bool:
	return effect(pid, "settlement_limit_add", 0.0) > 0.0


func apply_building_hp(b: SimBuilding) -> void:
	var m := effect(b.owner, "building_hp_mult:all", 1.0)
	if is_equal_approx(m, b.hp_mult):
		return
	var k := m / b.hp_mult
	b.max_hp *= k
	b.hp *= k
	b.hp_mult = m


func tick(dt: float) -> void:
	if _fx.size() != gs.players.size():
		refresh()
	_tick_holds(dt)
	_tick_carts(dt)
