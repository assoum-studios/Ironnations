class_name TestTools
extends RefCounted
## TEST BUILDS ONLY: the cheat button, Sandbox matches and the FPS counter.
## To remove them all from a build, set ENABLED to false (one line). To
## remove them from the code, delete this file and every line that names
## TestTools (grep "TestTools").

const ENABLED := true
const CHEAT_AMOUNT := 100000.0


## +100,000 of every resource. Also lifts the population and Settlement
## limits for this player, so nothing blocks exploring.
static func cheat(state: GameState, pid: int) -> void:
	if not ENABLED:
		return
	var p := state.player(pid)
	for k in p.stock:
		p.stock[k] = float(p.stock[k]) + CHEAT_AMOUNT
	p.no_limits = true
	state.notice.emit(pid, "Cheat: +100,000 of every resource, no population or Settlement limit")


static func sandbox_allowed() -> bool:
	return ENABLED
