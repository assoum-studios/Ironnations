class_name SimBuilding
extends RefCounted
## One building in the simulation (pure data, no nodes). See GameState.

var id: int = 0
var type: String = ""
var owner: int = 0
var pos := Vector2.ZERO
var footprint: float = 5.0
var settlement_id: int = -1      # the Settlement whose land it stands on (itself for Settlements)
var hp: float = 1.0
var max_hp: float = 1.0
var progress: float = 0.0        # 0..1 construction
var complete := false
var paid := {}                   # what was paid to place it (refunds)
var workers: Array[int] = []     # unit ids working here (gatherers / scholars)
var slots: int = 0
var node_index: int = -1         # resource node for Sawpit / Mineshaft
var queue: Array[Dictionary] = []   # {unit, t_left, total, cost}
var research := {}               # {id, t_left, total, cost, advance: bool}
var last_damage_s: float = -999.0
var name: String = ""            # Settlement city name
var is_capital := false
var rally := Vector2.INF
var scholars: int = 0


func is_settlement() -> bool:
	return type == "settlement"


func busy_research() -> bool:
	return not research.is_empty()


func to_dict() -> Dictionary:
	return {"id": id, "type": type, "owner": owner, "pos": [pos.x, pos.y], "settlement_id": settlement_id,
		"hp": hp, "progress": progress, "complete": complete, "workers": workers.duplicate(),
		"queue": queue.duplicate(true), "research": research.duplicate(true), "name": name,
		"is_capital": is_capital, "scholars": scholars, "node_index": node_index}
