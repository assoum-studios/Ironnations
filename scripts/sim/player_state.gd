class_name PlayerState
extends RefCounted
## One nation's economy state.

var id: int = 0
var nation: String = "romans"
var color: Color = Color.WHITE
var human := false
var stock := {"harvest": 0.0, "lumber": 0.0, "coin": 0.0, "ore": 0.0, "insight": 0.0}
var age: int = 0
var researches_done: Array[String] = []
var civics_done: int = 0
var mods := {}                   # research effects for later milestones (attack_mult etc.)
var cap_research_mult := {}      # resource -> summed bonus from Economy researches
var income := {}                 # resource -> current income per minute (after cap)
var raw_income := {}             # resource -> uncapped income per minute
var gatherers := {}              # resource -> number of workers/scholars producing it
var advancing := false
var city_index: int = 0
var defeated := false
var no_limits := false            # TestTools cheat: no population or Settlement limit
var team: int = -1                # allies share a team (diplomacy in M5); -1 = alone
var age_reached_s: Array[float] = [0.0]


func has_research(rid: String) -> bool:
	return researches_done.has(rid)


func nation_mod(type: String, key: String = "", key_value: Variant = null) -> float:
	var v := 1.0
	for m in DataDB.nation(nation).get("modifiers", []):
		if m.type != type:
			continue
		if key != "" and m.get(key, "all") != key_value and m.get(key, "all") != "all":
			continue
		v *= float(m.value)
	return v
