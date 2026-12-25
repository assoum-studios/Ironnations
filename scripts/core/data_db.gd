extends Node
## Loads every JSON file under res://data/ once and gives typed lookups.
## All game rules come from here (brief rule 7: data-driven design).

const DATA_DIR := "res://data/"
const FILES := ["ages", "resources", "balance", "researches", "buildings", "units",
	"nations", "monuments", "maps", "ui", "ai", "monetization"]

var raw: Dictionary = {}
var load_errors: PackedStringArray = []

var _ages_by_id: Dictionary = {}
var _nations_by_id: Dictionary = {}
var _buildings_by_id: Dictionary = {}
var _lines_by_id: Dictionary = {}
var _support_by_id: Dictionary = {}
var _research_by_id: Dictionary = {}
var _monuments_by_id: Dictionary = {}
var _map_types_by_id: Dictionary = {}
var _map_sizes_by_id: Dictionary = {}
var _resources_by_id: Dictionary = {}


func _init() -> void:
	reload()


func reload() -> void:
	raw.clear()
	load_errors.clear()
	for f in FILES:
		var path: String = DATA_DIR + f + ".json"
		var d: Variant = load_json(path)
		if d is Dictionary:
			raw[f] = d
		else:
			load_errors.append("Could not parse " + path)
			raw[f] = {}
	_index()


static func load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		push_error("JSON error in %s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


func _index() -> void:
	_ages_by_id = _by_id(raw.ages.get("ages", []))
	_nations_by_id = _by_id(raw.nations.get("nations", []))
	_buildings_by_id = _by_id(raw.buildings.get("buildings", []))
	_lines_by_id = _by_id(raw.units.get("lines", []))
	_support_by_id = _by_id(raw.units.get("support", []))
	var res: Array = raw.researches.get("researches", []).duplicate()
	if raw.researches.has("capstone"):
		res.append(raw.researches.capstone)
	_research_by_id = _by_id(res)
	_monuments_by_id = _by_id(raw.monuments.get("monuments", []))
	_map_types_by_id = _by_id(raw.maps.get("types", []))
	_map_sizes_by_id = _by_id(raw.maps.get("sizes", []))
	_resources_by_id = _by_id(raw.resources.get("resources", []))


static func _by_id(arr: Array) -> Dictionary:
	var out := {}
	for e in arr:
		if e is Dictionary and e.has("id"):
			out[e.id] = e
	return out


# --- Lookups -----------------------------------------------------------------

func ages() -> Array: return raw.ages.ages
func age(id_or_index: Variant) -> Dictionary:
	if id_or_index is int:
		return raw.ages.ages[id_or_index]
	return _ages_by_id.get(id_or_index, {})
func age_count() -> int: return raw.ages.ages.size()

func nations() -> Array: return raw.nations.nations
func nation(id: String) -> Dictionary: return _nations_by_id.get(id, {})

func buildings() -> Array: return raw.buildings.buildings
func building(id: String) -> Dictionary: return _buildings_by_id.get("wall" if id == "gate" else id, {})

func unit_lines() -> Array: return raw.units.lines
func unit_line(id: String) -> Dictionary: return _lines_by_id.get(id, {})
func support_unit(id: String) -> Dictionary: return _support_by_id.get(id, {})

func researches() -> Array: return raw.researches.researches
func research(id: String) -> Dictionary: return _research_by_id.get(id, {})
func researches_for_age(age_index: int) -> Array:
	return researches().filter(func(r): return int(r.age) == age_index)

func monuments() -> Array: return raw.monuments.monuments
func monument(id: String) -> Dictionary: return _monuments_by_id.get(id, {})

func map_types() -> Array: return raw.maps.types
func map_type(id: String) -> Dictionary: return _map_types_by_id.get(id, {})
func map_sizes() -> Array: return raw.maps.sizes
func map_size(id: String) -> Dictionary: return _map_sizes_by_id.get(id, {})

func resources() -> Array: return raw.resources.resources
func resource(id: String) -> Dictionary: return _resources_by_id.get(id, {})

func balance() -> Dictionary: return raw.balance
func ui() -> Dictionary: return raw.ui

func color(role: String) -> Color:
	return Color(raw.ui.colors.get(role, "#FF00FF"))

func player_colors() -> Array: return raw.ui.player_colors


# --- Derived rules -------------------------------------------------------------

## Population cap after `civics_done` Civic researches (brief 5.3).
func pop_cap(civics_done: int) -> int:
	var p: Dictionary = raw.balance.population
	return mini(int(p.start_cap) + int(p.per_civic_research) * civics_done, int(p.max_cap))


## Settlement limit from research and Monuments (captures may exceed it, brief 6.1).
func settlement_limit(civics_done: int, has_hall_of_laws: bool) -> int:
	var s: Dictionary = raw.balance.settlements
	var lim := mini(int(s.start_limit) + int(s.per_civic_research) * civics_done, int(s.max_limit_from_research))
	if has_hall_of_laws:
		lim += int(s.hall_of_laws_bonus)
	return lim


## Seconds the attacker must hold a Capital, by the victim's Settlement count (brief 6.2).
func capital_hold_seconds(victim_settlements: int) -> float:
	for b in raw.balance.capital_hold.brackets:
		if victim_settlements >= int(b.min_settlements) and victim_settlements <= int(b.max_settlements):
			return float(b.hold_s)
	return float(raw.balance.capital_hold.brackets[0].hold_s)


## Resources visible in the HUD at a given age (locked ones are hidden, brief 3.3).
func unlocked_resources(age_index: int) -> Array:
	var out := []
	for r in resources():
		if int(r.unlock_age) <= age_index:
			out.append(r.id)
	return out


## Cost of a unit line at an age, before nation modifiers (+15% per age, brief 9.3).
func unit_cost(line_id: String, age_index: int) -> Dictionary:
	var line := unit_line(line_id)
	if line.is_empty():
		line = support_unit(line_id)
	var base: Dictionary = line.get("cost", {})
	if age_index == 0 and line.has("cost_dawn"):
		base = line.cost_dawn
	var first_age := 0
	if line.has("names"):
		for i in line.names.size():
			if line.names[i] != null:
				first_age = i
				break
	elif line.has("age"):
		first_age = int(line.age)
	var steps := maxi(0, age_index - first_age)
	var mult := pow(1.0 + float(raw.ages.unit_cost_growth_per_age), steps)
	var out := {}
	for k in base:
		out[k] = int(round(float(base[k]) * mult))
	return out


## Border radius in metres for an age, with nation multiplier (brief 6.4).
func border_radius(age_index: int, nation_id: String = "") -> float:
	var b: Dictionary = raw.balance.borders
	var r := float(b.settlement_radius_m) * pow(1.0 + float(b.growth_per_age), age_index)
	var n := nation(nation_id)
	for m in n.get("modifiers", []):
		if m.type == "border_radius_mult":
			r *= float(m.value)
	return r


## Starting stock for a match (brief 5.4 / 7.5).
func starting_resources(level: String, starting_age: int) -> Dictionary:
	var sr: Dictionary = raw.resources.starting_resources
	var f := 1.0
	if level == "low":
		f = float(sr.low_factor)
	elif level == "high":
		f = float(sr.high_factor)
	var out := {}
	for k in sr.standard:
		out[k] = int(round(float(sr.standard[k]) * f))
	var age_id: String = age(starting_age).id
	var extra: Dictionary = raw.balance.starting_age_bonus_resources.get(age_id, {})
	for k in extra:
		out[k] = int(out.get(k, 0)) + int(round(float(extra[k]) * f))
	return out
