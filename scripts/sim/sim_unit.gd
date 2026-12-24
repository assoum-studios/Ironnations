class_name SimUnit
extends RefCounted
## One unit in the simulation. Milestone 2 only has workers (and scholars,
## which live inside a Scholar Hall and have no body on the map).

enum State { IDLE, MOVING, BUILDING, WORKING }

var id: int = 0
var type: String = "worker"
var owner: int = 0
var pos := Vector2.ZERO
var target := Vector2.ZERO
var detour := Vector2.INF        # temporary corner waypoint around a building
var state: int = State.IDLE
var task_id: int = -1            # building being built or worked
var hp: float = 50.0
var max_hp: float = 50.0
var speed: float = 3.0
var heading: float = 0.0         # radians, for the view
var slot_index: int = 0


func at_target() -> bool:
	return pos.distance_squared_to(target) < 0.04
