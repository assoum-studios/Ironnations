class_name ArmyBot
extends EconomyBot
## Milestone 3 opponent: the economy bot plus an army that defends its land and attacks.
## Brief sections 9 and 13 (diplomacy, personalities and difficulty polish come in M5).

enum Mode { BUILD, DEFEND, ATTACK, RETREAT }

var difficulty: Dictionary = {}
var mode := Mode.BUILD
var attack_target := -1        # enemy Settlement id
var _order_t := 0.0


func _init(state: GameState, player_id: int, difficulty_id := "normal") -> void:
	super(state, player_id)
	for d in DataDB.raw.ai.difficulties:
		if d.id == difficulty_id:
			difficulty = d
	think_interval = float(DataDB.raw.ai.think_interval_s) * 2.5


func think() -> void:
	super()
	var p := gs.player(pid)
	if gs.capital_of(pid) == null and gs.settlements_of(pid).is_empty():
		return
	_train_army(p)
	_command_army(p)


func army() -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u in gs.units_of(pid):
		if u.is_military() and u.state != SimUnit.State.GARRISONED:
			out.append(u)
	return out


func army_target_size(p: PlayerState) -> int:
	return int(round((8.0 + 6.0 * p.age) * float(difficulty.get("army_size_mult", 0.8))))


# --- Buildings --------------------------------------------------------------

func _wanted_buildings(p: PlayerState) -> Array[String]:
	var out := super(p)
	var workers := gs.units_of(pid, "worker").size()
	if workers < 12:
		return out
	var mil: Array[String] = []
	if _count("garrison") == 0:
		mil.append("garrison")
	if p.age >= 1:
		if _count("paddock") == 0:
			mil.append("paddock")
		if _count("lookout") < 2:
			mil.append("lookout")
		if _count("engine_works") == 0 and workers >= 20:
			mil.append("engine_works")
		if _count("shrine") == 0 and workers >= 22:
			mil.append("shrine")
	if p.age >= 2 and _count("garrison") < 2:
		mil.append("garrison")
	# Military goes right after the core economy (Archive, first fields).
	var at := 0
	for i in out.size():
		if out[i] in ["archive", "settlement", "scholar_hall"] or (out[i] == "field" and _count("field") < 3):
			at = i + 1
	for i in mil.size():
		out.insert(at + i, mil[i])
	return out


# --- Training ---------------------------------------------------------------

func _train_army(p: PlayerState) -> void:
	if gs.units_of(pid, "worker").size() < 12:
		return
	var size := army().size()
	var want := army_target_size(p) + 4
	if size >= want:
		return
	var goal := _goal_cost()
	for b in gs.buildings_of(pid):
		if not b.complete or b.queue.size() >= 2:
			continue
		var choice := ""
		match b.type:
			"garrison":
				var mix := ["spear", "ranged", "line_infantry", "ranged", "spear"]
				choice = mix[(size + b.queue.size() + _rng_i) % mix.size()]
			"paddock":
				choice = "light_cavalry" if (size + _rng_i) % 2 == 0 else "heavy_cavalry"
			"engine_works":
				if gs.units_of(pid, "siege").size() < 2:
					choice = "siege"
			"settlement":
				if b.is_capital and p.age >= 2 and gs.units_of(pid, "general").is_empty():
					choice = "general"
		if choice == "" or gs.train_error(b.id, choice) != "":
			continue
		# Keep saving for the next age once the army has a core.
		if size >= army_target_size(p) / 2 and not _affordable_with_goal(gs.unit_cost(pid, choice), goal):
			continue
		gs.train(b.id, choice)
		_rng_i += 1
		size += 1
		var cap := gs.capital_of(pid)
		if cap != null:
			gs.set_rally(b.id, cap.pos + (b.pos - cap.pos).normalized() * (cap.footprint + 6.0))


func _affordable_with_goal(cost: Dictionary, goal: Dictionary) -> bool:
	var p := gs.player(pid)
	for k in cost:
		if float(p.stock[k]) - float(cost[k]) < float(goal.get(k, 0)):
			return false
	return true


# --- Commands ---------------------------------------------------------------

func _command_army(p: PlayerState) -> void:
	var units := army()
	var threat := _threat()
	if threat != null:
		mode = Mode.DEFEND
		_send(units, threat.pos, true)
		return
	if mode == Mode.DEFEND:
		mode = Mode.BUILD
		_send(units, _home_spot(), false)
	var minutes := gs.time_s / 60.0
	var peace := float(MatchConfig.current.early_peace_min) if MatchConfig.current != null else 0.0
	var ready := units.size() >= army_target_size(p) and minutes >= maxf(float(difficulty.get("first_attack_min", 10)), peace)
	match mode:
		Mode.BUILD:
			if ready:
				var t := _pick_target()
				if t != null:
					attack_target = t.id
					mode = Mode.ATTACK
					_send(units, t.pos, true)
		Mode.ATTACK:
			var t := gs.get_building(attack_target)
			if t == null or t.owner == pid:
				t = _pick_target()
				attack_target = t.id if t != null else -1
			if t == null:
				mode = Mode.BUILD
				return
			if units.size() < maxi(3, army_target_size(p) / 3):
				mode = Mode.RETREAT
				_send(units, _home_spot(), false)
				return
			# Keep soldiers that are not fighting pushing to the target.
			_order_t -= think_interval
			var idle: Array[SimUnit] = []
			for u in units:
				if u.state == SimUnit.State.IDLE or (_order_t <= 0.0 and u.state == SimUnit.State.MOVING and not u.attack_move):
					idle.append(u)
			if _order_t <= 0.0:
				_order_t = 10.0
			if not idle.is_empty():
				_send(idle, t.pos, true)
		Mode.RETREAT:
			var home := _home_spot()
			var back := true
			for u in units:
				if u.pos.distance_to(home) > 25.0:
					back = false
			if back:
				mode = Mode.BUILD


## An enemy unit inside this player's land, closest to a Settlement.
func _threat() -> SimUnit:
	var best: SimUnit = null
	var best_d := INF
	for u in gs.units:
		if u.owner == pid or not gs.combat.hostile(pid, u.owner) or u.state == SimUnit.State.GARRISONED:
			continue
		if gs.territory_owner(u.pos) != pid:
			continue
		var s := gs.territory_settlement(u.pos)
		var d := u.pos.distance_to(s.pos) if s != null else 0.0
		if d < best_d:
			best_d = d
			best = u
	return best


func _pick_target() -> SimBuilding:
	var cap := gs.capital_of(pid)
	var from := cap.pos if cap != null else Vector2.ZERO
	var best: SimBuilding = null
	var best_d := INF
	for b in gs.buildings:
		if b.type != "settlement" or b.owner == pid or not gs.combat.hostile(pid, b.owner):
			continue
		var d := b.pos.distance_to(from)
		if d < best_d:
			best_d = d
			best = b
	return best


func _home_spot() -> Vector2:
	var cap := gs.capital_of(pid)
	if cap == null:
		var s := gs.settlements_of(pid)
		return s[0].pos if not s.is_empty() else Vector2.ZERO
	return cap.pos + (-cap.pos).normalized() * (cap.footprint + 8.0)


func _send(units: Array[SimUnit], p: Vector2, attack_move: bool) -> void:
	var ids: Array = []
	for u in units:
		ids.append(u.id)
	if not ids.is_empty():
		gs.order_move(ids, p, attack_move)
