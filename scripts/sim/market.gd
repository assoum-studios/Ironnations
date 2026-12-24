class_name Market
extends RefCounted
## The shared Bazaar exchange (brief 7.3): one market for every player.
## Prices are Coin per lot of 100. Buying raises a price, selling lowers it,
## and prices drift back to normal over time.

const GOODS := ["harvest", "lumber", "ore", "insight"]

var mult := {"harvest": 1.0, "lumber": 1.0, "ore": 1.0, "insight": 1.0}


func _cfg() -> Dictionary:
	return DataDB.balance().bazaar


func lot() -> int:
	return int(_cfg().trade_lot)


## Price in Coin to buy one lot (buy = true) or received for selling one.
## spread_mult < 1 narrows the buy/sell gap (Arabs, Banking, Merchant Exchange).
func price(good: String, buy: bool, spread_mult: float = 1.0) -> int:
	var c := _cfg()
	var mid := float(c.base_price_coin_per_100[good]) * float(mult[good])
	var half := float(c.spread) * spread_mult * 0.5
	return int(round(mid * (1.0 + half if buy else 1.0 - half)))


func apply_trade(good: String, buy: bool) -> void:
	var c := _cfg()
	var step := float(c.price_step_per_lot)
	mult[good] = clampf(float(mult[good]) + (step if buy else -step), float(c.min_mult), float(c.max_mult))


func tick(dt: float) -> void:
	var k := clampf(float(_cfg().drift_back_per_min) * dt / 60.0, 0.0, 1.0)
	for g in GOODS:
		mult[g] = lerpf(float(mult[g]), 1.0, k)
