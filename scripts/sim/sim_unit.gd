class_name SimUnit
extends RefCounted
## One unit in the simulation: workers, soldiers of the 6 lines, the General.
## Scholars live inside a Scholar Hall and have no body on the map.

enum State { IDLE, MOVING, BUILDING, WORKING, ATTACKING, GARRISONED }

var id: int = 0
var type: String = "worker"      # support id ("worker", "general") or line id ("spear", ...)
var owner: int = 0
var pos := Vector2.ZERO
var target := Vector2.ZERO
var detour := Vector2.INF        # temporary corner waypoint around a building
var path := PackedVector2Array() # shared group path (waypoints, already offset)
var path_i: int = 0
var state: int = State.IDLE
var task_id: int = -1            # building being built or worked
var hp: float = 50.0
var max_hp: float = 50.0
var speed: float = 3.0
var group_speed: float = 0.0     # >0 while marching in formation (slowest member)
var heading: float = 0.0         # radians, for the view
var slot_index: int = 0

# Combat (brief 9)
var cls: String = "civilian"     # infantry / ranged / cavalry / siege / civilian / general
var role: String = "worker"      # spear / line_infantry / ranged / cavalry / siege / worker / general
var attack: float = 0.0
var attack_interval: float = 1.5
var attack_range: float = 1.0
var bonus_vs := {}
var can_capture := false
var cooldown: float = 0.0
var stance: String = "defensive"
var home := Vector2.INF          # where a Defensive unit returns after a chase
var target_uid: int = -1         # enemy unit being fought
var target_bid: int = -1         # enemy building being fought
var attack_move := false         # engage anything met on the way
var ordered_target := false      # explicit attack order (chases beyond stance limits)
var last_hit_s: float = -999.0
var attrition_t: float = 0.0
var garrison_id: int = -1        # Settlement the worker hides in
var flee_from: int = -1          # workplace the worker fled from
var stuck_goal := Vector2.INF  # progress check: give up a move that makes no headway
var stuck_best := INF
var stuck_t := 0.0
var stat_age: int = -1           # age whose stats the unit currently has
var route_sid: int = -1          # trade cart: the Settlement at the far end of its route
var to_capital := true           # trade cart: heading to the Capital
var cart_wait: float = 0.0       # trade cart: pause left at a route end


func at_target() -> bool:
	return pos.distance_squared_to(target) < 0.04


func is_military() -> bool:
	return cls != "civilian"


func radius() -> float:
	match cls:
		"cavalry", "general":
			return 0.8
		"siege":
			return 1.1
	return 0.45
