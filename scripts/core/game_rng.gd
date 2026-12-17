class_name GameRNG
extends RefCounted
## Deterministic random source (brief 23: seeded generation so saves and bug
## reports rebuild the exact same match). Never use the global randf()/randi()
## in game logic; always go through a GameRNG.

var _rng := RandomNumberGenerator.new()
var seed_value: int = 0


func _init(p_seed: int = 0) -> void:
	set_seed(p_seed)


func set_seed(p_seed: int) -> void:
	seed_value = p_seed
	_rng.seed = hash(p_seed)


## Derive an independent stream (e.g. "trees", "rivers") so adding a feature
## does not shift every other random draw.
func fork(label: String) -> GameRNG:
	return GameRNG.new(hash(str(seed_value) + ":" + label))


func next_float() -> float:
	return _rng.randf()


func range_f(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


func range_i(a: int, b: int) -> int:
	return _rng.randi_range(a, b)


func chance(p: float) -> bool:
	return _rng.randf() < p


func pick(arr: Array) -> Variant:
	if arr.is_empty():
		return null
	return arr[_rng.randi_range(0, arr.size() - 1)]


func get_state() -> int:
	return _rng.state


func set_state(s: int) -> void:
	_rng.state = s
