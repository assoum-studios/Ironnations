class_name MatchConfig
extends RefCounted
## Settings for one match (filled by the New Game screen in milestone 6).

static var current: MatchConfig

var map_type: String = "continent"
var map_size: String = "medium"
var players: int = 3
var seed_value: int = 0
var starting_age: int = 0
var starting_resources: String = "standard"
var early_peace_min: int = 5
var player_nation: String = "romans"
var player_color: String = "blue"
var sandbox := false             # TestTools: no enemies, nothing attacks, no win or lose


static func default_config() -> MatchConfig:
	var c := MatchConfig.new()
	c.seed_value = 20261217
	return c


func to_dict() -> Dictionary:
	return {"map_type": map_type, "map_size": map_size, "players": players, "seed": seed_value,
		"starting_age": starting_age, "starting_resources": starting_resources,
		"early_peace_min": early_peace_min, "player_nation": player_nation, "player_color": player_color, "sandbox": sandbox}
