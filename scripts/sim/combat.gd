class_name CombatSystem
extends RefCounted
## Combat rules (brief 9, 8): unit stats per age and nation, target finding,
## counters, damage vs buildings, stances, towers and Settlement arrows,
## healing, attrition, worker flee, and Settlement capture.
## Pure data like GameState; runs inside GameState.tick() at 10 Hz.

const GRID := 8.0                # spatial hash cell (m)
const SIGHT := {"aggressive": 16.0, "defensive": 12.0, "hold": 0.0}
const DEFENSIVE_LEASH_M := 14.0
const RETARGET_S := 0.5
const TOWER_TYPES := ["lookout", "bastion", "settlement"]
const MELEE_REACH := 0.6

var gs: GameState
var _grid := {}                  # cell key -> Array[SimUnit]
var _retarget_t := {}            # unit id -> seconds until next search
var _tower_cd := {}              # building id -> cooldown
var _capture := {}               # settlement id -> {pid, t}
var _threat_s := {}              # building id -> last time an enemy hit it


func _init(state: GameState) -> void:
	gs = state


# --- Stats ---------------------------------------------------------------------

## The full stat block of a unit type for a player in their current age.
func unit_stats(pid: int, type: String) -> Dictionary:
	var p := gs.player(pid)
	var line := DataDB.unit_line(type)
	var d := line if not line.is_empty() else DataDB.support_unit(type)
	var st: Dictionary = d.get("stats", {})
	var out := {
		"hp": float(st.get("hp", 50)), "attack": float(st.get("attack", 0)),
		"interval": float(st.get("attack_interval_s", 1.5)), "range": float(st.get("range_m", 1.0)),
		"speed": float(st.get("speed_m_s", 3.0)), "cls": String(d.get("class", "civilian")),
		"role": String(d.get("role", type)), "bonus_vs": Dictionary(d.get("bonus_vs", {})).duplicate(),
		"name": String(d.get("name", type)), "can_capture": bool(d.get("can_capture", false)),
	}
	if not line.is_empty():
		var first := 0
		for i in line.names.size():
			if line.names[i] != null:
				first = i
				break
		var age := maxi(p.age, first)
		var m := pow(float(DataDB.raw.units.age_stat_mult), float(age - first))
		out.hp *= m
		out.attack *= m
		out.name = String(line.names[mini(age, line.names.size() - 1)])
		if line.has("ranged_from_age") and age >= int(line.ranged_from_age):
			out.range = float(line.ranged_range_m)
		var uu: Dictionary = DataDB.nation(p.nation).get("unique_unit", {})
		if not uu.is_empty() and uu.replaces[0] == type and age >= int(uu.replaces[1]):
			out.name = uu.name
			out.unique = uu.id
			for k in uu.get("stat_mult", {}):
				out[k] = float(out[k]) * float(uu.stat_mult[k])
			for k in uu.get("bonus_vs_add", {}):
				out.bonus_vs[k] = float(uu.bonus_vs_add[k])
	# Research effects (brief 5.3) and nation speed bonuses.
	for e in p.mods.get("attack_mult", []):
		if e.classes.has(out.cls) or e.classes.has("all"):
			out.attack *= 1.0 + float(e.value)
	for e in p.mods.get("health_mult", []):
		if e.classes.has(out.cls) or e.classes.has("all"):
			out.hp *= 1.0 + float(e.value)
	for e in p.mods.get("speed_mult", []):
		if e.classes.has(out.cls) or e.classes.has("all"):
			out.speed *= 1.0 + float(e.value)
	out.speed *= p.nation_mod("speed_mult", "class", out.cls)
	# Monuments (brief 11)
	var ex: Expansion = gs.expansion
	out.speed *= ex.effect(pid, "speed_all", 1.0)
	if type == "trade_cart":
		out.speed *= ex.effect(pid, "trade_cart_speed_mult", 1.0)
	if out.cls != "civilian":
		out.attack *= ex.effect(pid, "new_unit_attack_mult", 1.0)
		out.hp *= ex.effect(pid, "new_unit_hp_mult", 1.0)
	if p.defeated:
		out.can_capture = false
	return out


## Applies current-age stats (instant free upgrade, brief 9.1), keeping the
## unit's health fraction.
func refresh_unit(u: SimUnit) -> void:
	var s := unit_stats(u.owner, u.type)
	var frac := u.hp / u.max_hp if u.max_hp > 0.0 else 1.0
	u.max_hp = s.hp
	u.hp = maxf(1.0, s.hp * frac) if u.stat_age >= 0 else s.hp
	u.attack = s.attack
	u.attack_interval = s.interval
	u.attack_range = s.range
	u.speed = s.speed
	u.cls = s.cls
	u.role = s.role
	u.bonus_vs = s.bonus_vs
	u.can_capture = s.can_capture
	u.stat_age = gs.player(u.owner).age


func display_name(u: SimUnit) -> String:
	return String(unit_stats(u.owner, u.type).name)


# --- Relations -------------------------------------------------------------------

## Everyone is at war until diplomacy arrives (milestone 5).
func hostile(a: int, b: int) -> bool:
	return a != b and a >= 0 and b >= 0 and not gs.allied(a, b)


# --- Damage ----------------------------------------------------------------------

func damage_vs_unit(att: SimUnit, tgt: SimUnit) -> float:
	var dmg := att.attack
	var b := att.bonus_vs
	for key in [tgt.type, tgt.role, tgt.cls]:
		if b.has(key):
			dmg *= float(b[key])
			break
	if b.has("units") and not b.has(tgt.cls):
		dmg *= float(b.units)
	return dmg * _aura_mult(att)


func damage_vs_building(att: SimUnit, b: SimBuilding) -> float:
	var t: Dictionary = DataDB.raw.buildings.damage_vs_buildings_mult
	var mult := float(t.get(att.role, t.get(att.cls, 0.2)))
	if att.cls == "infantry" and att.role != "ranged":
		mult *= gs.player(att.owner).nation_mod("infantry_building_mult")
	return att.attack * mult * _aura_mult(att)


func _aura_mult(u: SimUnit) -> float:
	if u.type == "general":
		return 1.0
	var g: Dictionary = DataDB.balance().general
	for o in gs.units_of(u.owner, "general"):
		if o.pos.distance_to(u.pos) <= float(g.aura_radius_m):
			return 1.0 + float(g.aura_attack_bonus)
	return 1.0


func hit_unit(tgt: SimUnit, amount: float, from_pid: int) -> void:
	if tgt.state == SimUnit.State.GARRISONED:
		return
	tgt.hp -= amount
	tgt.last_hit_s = gs.time_s
	if tgt.type == "worker" and tgt.task_id >= 0:
		_threat_s[tgt.task_id] = gs.time_s
	if tgt.hp <= 0.0:
		gs.kill_unit(tgt)
		return
	# Hit while idle: fight back (soldiers) or run (workers).
	if tgt.is_military() and tgt.target_uid < 0 and tgt.target_bid < 0 and tgt.stance != "hold":
		_retarget_t[tgt.id] = 0.0
	elif tgt.type == "worker" and tgt.flee_from < 0 and from_pid >= 0:
		_flee(tgt)


func hit_building(b: SimBuilding, amount: float, from_pid: int) -> void:
	_threat_s[b.id] = gs.time_s
	gs.damage_building(b.id, amount)
	# Workers flee when their workplace is attacked (brief 9.5).
	if gs.get_building(b.id) != null and GameState.GATHER_TYPES.has(b.type):
		for u in gs.units:
			if u.task_id == b.id and u.type == "worker":
				_flee(u)


func _flee(u: SimUnit) -> void:
	var s := _nearest_settlement(u.owner, u.pos)
	if s == null:
		return
	u.flee_from = u.task_id if u.task_id >= 0 else -2
	if not gs.garrison(u.id, s.id):
		gs.order_move([u.id], s.pos + (u.pos - s.pos).normalized() * (s.footprint * 0.5 + 2.0))
		u.flee_from = -1


func _nearest_settlement(pid: int, p: Vector2) -> SimBuilding:
	var best: SimBuilding = null
	var bd := INF
	for s in gs.settlements_of(pid):
		if s.complete and s.pos.distance_to(p) < bd:
			bd = s.pos.distance_to(p)
			best = s
	return best


# --- Tick ------------------------------------------------------------------------

func tick(dt: float) -> void:
	_build_grid()
	for u in gs.units.duplicate():
		if u.hp <= 0.0 or not gs.units.has(u):
			continue
		if u.state == SimUnit.State.GARRISONED:
			continue
		u.cooldown = maxf(0.0, u.cooldown - dt)
		if u.attack > 0.0 and (u.is_military() or u.target_uid >= 0 or u.target_bid >= 0):
			_tick_fighter(u, dt)
	_tick_towers(dt)
	_tick_health(dt)
	_tick_capture(dt)
	_tick_return_from_flee()
	_separate()


func _key(p: Vector2) -> int:
	return int(floor(p.x / GRID)) * 4096 + int(floor(p.y / GRID))


func _build_grid() -> void:
	_grid.clear()
	for u in gs.units:
		if u.state == SimUnit.State.GARRISONED:
			continue
		var k := _key(u.pos)
		if not _grid.has(k):
			_grid[k] = []
		_grid[k].append(u)


## Units within r of p (any owner), from the spatial hash.
func units_in(p: Vector2, r: float) -> Array:
	var out := []
	var c0 := int(floor((p.x - r) / GRID))
	var c1 := int(floor((p.x + r) / GRID))
	var z0 := int(floor((p.y - r) / GRID))
	var z1 := int(floor((p.y + r) / GRID))
	var r2 := r * r
	for cx in range(c0, c1 + 1):
		for cz in range(z0, z1 + 1):
			for u in _grid.get(cx * 4096 + cz, []):
				if u.pos.distance_squared_to(p) <= r2:
					out.append(u)
	return out


func nearest_enemy_unit(pid: int, p: Vector2, r: float, prefer_military := true) -> SimUnit:
	var best: SimUnit = null
	var bd := INF
	for o in units_in(p, r):
		if not hostile(pid, o.owner) or o.hp <= 0.0:
			continue
		var d: float = o.pos.distance_to(p)
		if prefer_military and not o.is_military():
			d += 6.0  # soldiers first, then civilians
		if d < bd:
			bd = d
			best = o
	return best


func nearest_enemy_building(pid: int, p: Vector2, r: float) -> SimBuilding:
	var best: SimBuilding = null
	var bd := INF
	for b in gs.buildings:
		if not hostile(pid, b.owner):
			continue
		var d := b.pos.distance_to(p) - b.footprint * 0.5
		if d < r and d < bd:
			bd = d
			best = b
	return best


func _tick_fighter(u: SimUnit, dt: float) -> void:
	var tu := gs.get_unit(u.target_uid) if u.target_uid >= 0 else null
	var tb := gs.get_building(u.target_bid) if u.target_bid >= 0 else null
	if tu != null and (tu.state == SimUnit.State.GARRISONED or not hostile(u.owner, tu.owner)):
		tu = null
	if tb != null and not hostile(u.owner, tb.owner):
		tb = null
	var lost := false
	if tu == null and tb == null:
		lost = u.target_uid >= 0 or u.target_bid >= 0
		u.target_uid = -1
		u.target_bid = -1
		if u.ordered_target:
			u.ordered_target = false
			gs.set_idle_keep_home(u)
	# Look for something to fight (staggered, a few times per second).
	var busy_with_order := u.state == SimUnit.State.MOVING and not u.attack_move
	var t := float(_retarget_t.get(u.id, float(u.id % 5) * 0.1)) - dt
	if lost:
		t = 0.0   # the target just died: look for the next one at once, a bit further out
	if t <= 0.0:
		t = RETARGET_S
		var leftover := gs.player(u.owner).defeated and gs.time_s - u.last_hit_s > 6.0
		if not leftover and not u.ordered_target and not busy_with_order and u.is_military() and u.state not in [SimUnit.State.BUILDING, SimUnit.State.WORKING]:
			var sight: float = SIGHT.get(u.stance, 12.0)
			sight = maxf(sight, u.attack_range + 1.0)
			if lost and u.stance != "hold":
				sight += 6.0
			if u.stance == "hold":
				sight = u.attack_range + 0.8
			var near := nearest_enemy_unit(u.owner, u.pos, sight)
			if u.role == "siege" or near == null:
				var nb := nearest_enemy_building(u.owner, u.pos, sight)
				if nb != null and (near == null or u.role == "siege"):
					tb = nb
					tu = null
			if near != null and tb == null:
				if tu == null or near.pos.distance_to(u.pos) + 1.5 < tu.pos.distance_to(u.pos):
					tu = near
			if tu != null or tb != null:
				if u.home == Vector2.INF:
					u.home = u.pos
				u.target_uid = tu.id if tu != null else -1
				u.target_bid = tb.id if tb != null else -1
	_retarget_t[u.id] = t
	if tu == null and tb == null:
		if u.state == SimUnit.State.ATTACKING:
			gs.set_idle_keep_home(u)
		return
	# Engage.
	var goal: Vector2 = tu.pos if tu != null else tb.pos
	var reach := u.attack_range + (tu.radius() if tu != null else tb.footprint * 0.5) + (MELEE_REACH if u.attack_range < 3.0 else 0.0)
	var dist := u.pos.distance_to(goal)
	if dist > reach:
		if u.stance == "hold" and not u.ordered_target:
			u.target_uid = -1
			u.target_bid = -1
			return
		if u.stance == "defensive" and not u.ordered_target and not u.attack_move and u.home != Vector2.INF and u.pos.distance_to(u.home) > DEFENSIVE_LEASH_M:
			u.target_uid = -1
			u.target_bid = -1
			gs.order_move([u.id], u.home)
			u.home = Vector2.INF
			return
		u.state = SimUnit.State.ATTACKING
		u.path = PackedVector2Array()
		u.target = goal
		var aim := goal
		if tu != null and u.attack_range < 3.0 and dist < reach + 6.0:
			# Melee: close in on a spot around the target, not its centre, so attackers
			# spread out around it.
			var jitter := (fmod(float(u.id) * 0.618034, 1.0) - 0.5) * 1.6
			var away := (u.pos - goal).normalized() if dist > 0.01 else Vector2.RIGHT
			aim = goal + away.rotated(jitter) * reach * 0.75
		gs.step_unit(u, dt, aim, true)
		return
	u.state = SimUnit.State.ATTACKING
	u.target = u.pos
	u.heading = atan2(goal.x - u.pos.x, goal.y - u.pos.y)
	if u.cooldown > 0.0:
		return
	u.cooldown = u.attack_interval
	if u.attack_range >= 3.0:
		gs.shot.emit(u.pos, goal, u.role, u.owner)
	else:
		gs.strike.emit(u.id)
	if tu != null:
		hit_unit(tu, damage_vs_unit(u, tu), u.owner)
	else:
		hit_building(tb, damage_vs_building(u, tb), u.owner)


func _tick_towers(dt: float) -> void:
	var sb: Dictionary = DataDB.balance().settlements
	for b in gs.buildings:
		if not b.complete or not TOWER_TYPES.has(b.type):
			continue
		var d := DataDB.building(b.type)
		var atk: Dictionary = d.get("attack", DataDB.building("lookout").attack)
		var cd := float(_tower_cd.get(b.id, 0.0)) - dt
		if cd > 0.0:
			_tower_cd[b.id] = cd
			continue
		var r := float(atk.range_m)
		if b.type == "lookout":
			r *= gs.expansion.effect(b.owner, "range_mult:lookout", 1.0)
		var tgt := nearest_enemy_unit(b.owner, b.pos, r + b.footprint * 0.5, true)
		if tgt == null:
			_tower_cd[b.id] = 0.3
			continue
		var arrows := 1
		if b.type == "settlement":
			arrows = int(sb.base_arrows) + (int(sb.capital_extra_arrows) if b.is_capital else 0) + gs.garrisoned_in(b.id).size() * int(sb.arrows_per_garrisoned_worker)
		_tower_cd[b.id] = float(atk.interval_s)
		for i in arrows:
			gs.shot.emit(b.pos + Vector2(0.4 * i, 0), tgt.pos, "arrow", b.owner)
		hit_unit(tgt, float(atk.damage) * arrows, b.owner)


func _tick_health(dt: float) -> void:
	var heal: Dictionary = DataDB.balance().healing
	var attr: Dictionary = DataDB.balance().attrition
	var g: Dictionary = DataDB.balance().general
	for u in gs.units.duplicate():
		if u.state == SimUnit.State.GARRISONED or not gs.units.has(u):
			continue
		var land := gs.territory_owner(u.pos)
		if land >= 0 and hostile(u.owner, land):
			u.attrition_t += dt
			if u.attrition_t >= float(attr.interval_s):
				u.attrition_t = 0.0
				var m := 1.0
				for b in gs.buildings:
					if b.type == "bastion" and b.complete and b.owner == land and b.pos.distance_to(u.pos) <= float(attr.bastion_radius_m):
						m *= float(attr.near_enemy_bastion_mult)
						break
				for o in gs.units_of(u.owner, "general"):
					if o.pos.distance_to(u.pos) <= float(g.aura_radius_m):
						m *= float(g.aura_attrition_mult)
						break
				for e in gs.player(u.owner).mods.get("attrition_mult", []):
					m *= float(e.value)
				u.hp -= u.max_hp * float(attr.fraction_of_max_hp) * m
				if u.hp <= 0.0:
					gs.kill_unit(u)
			continue
		if u.hp >= u.max_hp or gs.time_s - u.last_hit_s < 5.0:
			continue
		var rate := 0.0
		for b in gs.buildings:
			if b.type == "shrine" and b.complete and b.owner == u.owner and b.pos.distance_to(u.pos) <= float(heal.shrine_radius_m):
				rate = float(heal.near_shrine_hp_per_s) * gs.player(u.owner).nation_mod("shrine_heal_mult")
				break
		if rate == 0.0 and land == u.owner and u.state in [SimUnit.State.IDLE, SimUnit.State.WORKING, SimUnit.State.BUILDING]:
			rate = float(heal.idle_own_land_hp_per_s)
		u.hp = minf(u.max_hp, u.hp + rate * dt)


## Settlement capture (brief 6.3): eligible units in the ring of a weakened,
## undefended Settlement take it after capture_time_s.
func _tick_capture(dt: float) -> void:
	var sb: Dictionary = DataDB.balance().settlements
	for s in gs.buildings.duplicate():
		if s.type != "settlement":
			continue
		if not s.complete or s.hp > s.max_hp * float(sb.capture_health_fraction):
			_capture.erase(s.id)
			continue
		var ring: float = s.footprint * 0.5 + 6.0
		var attackers := {}
		var defended := false
		for o in units_in(s.pos, ring):
			if o.owner == s.owner and o.is_military():
				defended = true
			elif hostile(o.owner, s.owner) and o.can_capture:
				attackers[o.owner] = int(attackers.get(o.owner, 0)) + 1
		if defended or attackers.is_empty():
			_capture.erase(s.id)
			continue
		var pid: int = attackers.keys()[0]
		for k in attackers:
			if attackers[k] > attackers[pid]:
				pid = k
		var c: Dictionary = _capture.get(s.id, {"pid": pid, "t": 0.0})
		if c.pid != pid:
			c = {"pid": pid, "t": 0.0}
		var speed := float(sb.turks_capture_speed_mult) if gs.player(pid).nation == "turks" else 1.0
		c.t = float(c.t) + dt * speed
		_capture[s.id] = c
		if c.t >= float(sb.capture_time_s):
			_capture.erase(s.id)
			gs.capture_settlement(s, pid)


func capture_progress(sid: int) -> float:
	if not _capture.has(sid):
		return 0.0
	return float(_capture[sid].t) / float(DataDB.balance().settlements.capture_time_s)


func _tick_return_from_flee() -> void:
	if int(gs.time_s * 10.0) % 20 != 0:
		return
	for u in gs.units.duplicate():
		if u.flee_from == -1 or u.type != "worker":
			continue
		var b := gs.get_building(u.flee_from)
		var calm_since := float(_threat_s.get(u.flee_from, -999.0))
		if gs.time_s - calm_since < 15.0:
			continue
		var p: Vector2 = b.pos if b != null else u.pos
		if nearest_enemy_unit(u.owner, p, 16.0, false) != null:
			continue
		var from: int = u.flee_from
		u.flee_from = -1
		if u.state == SimUnit.State.GARRISONED:
			gs.ungarrison_unit(u)
		if b != null and from >= 0:
			gs.order_work(u.id, b.id)


## Keep units from standing inside each other (cheap pairwise push in the hash).
func _separate() -> void:
	# Pairs in the same and neighbouring cells; soldiers keep a little more room so a
	# melee reads as a line of fighters rather than a heap.
	for a in gs.units:
		var a_busy := a.state == SimUnit.State.WORKING or a.state == SimUnit.State.BUILDING
		if a_busy:
			continue
		var cx := int(floor(a.pos.x / GRID))
		var cy := int(floor(a.pos.y / GRID))
		var seen := 0
		var ra := a.radius()
		var am := a.is_military()
		# only the neighbour cells the unit is close to
		var fx := a.pos.x / GRID - float(cx)
		var fy := a.pos.y / GRID - float(cy)
		var x0 := -1 if fx < 0.25 else 0
		var x1 := 1 if fx > 0.75 else 0
		var y0 := -1 if fy < 0.25 else 0
		var y1 := 1 if fy > 0.75 else 0
		for ox in range(x0, x1 + 1):
			for oy in range(y0, y1 + 1):
				var arr: Variant = _grid.get((cx + ox) * 4096 + (cy + oy))
				if arr == null:
					continue
				for b: SimUnit in arr:
					if b == a or seen > 24:
						continue
					var b_busy := b.state == SimUnit.State.WORKING or b.state == SimUnit.State.BUILDING
					if b.id < a.id and not b_busy:
						continue   # handled from b's side
					var min_d := ra + b.radius()
					if am and b.is_military():
						min_d *= 1.25
					var d := a.pos - b.pos
					var l2 := d.length_squared()
					if l2 >= min_d * min_d:
						continue
					seen += 1
					if l2 < 0.0001:
						d = Vector2(float((a.id * 37) % 7 - 3), float((b.id * 17) % 7 - 3)).normalized() * 0.01
						l2 = d.length_squared()
					var l := sqrt(l2)
					var push := d / l * (min_d - l) * 0.3
					if not b_busy:
						a.pos += push
						b.pos -= push
					else:
						a.pos += push * 2.0
