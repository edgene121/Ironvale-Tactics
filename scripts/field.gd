extends RefCounted
## The state of the ground and sky in one battle: the weather, and fires that
## catch on grass, spread each round and leave scorched earth behind.
##
## Fire is deterministic: every burning cell sets light to each flammable
## neighbour, as many steps a round as the weather allows, and burns for a
## fixed number of rounds.

const Defs := preload("res://scripts/data/defs.gd")
const Grid := preload("res://scripts/battle_grid.gd")

## Rounds a cell burns before it is spent.
const BURN_ROUNDS := 2
## Damage taken by a unit that starts its turn in flames.
const FIRE_DAMAGE := 5

var grid: Grid
## Null for battles with no weather in particular.
var weather: Defs.WeatherDef
## Burning cell -> rounds it has left.
var fires := {}


func _init(battle_grid: Grid, sky: Defs.WeatherDef = null) -> void:
	grid = battle_grid
	weather = sky


## How far units see, or 0 when everything is in view.
func sight() -> int:
	return weather.sight if weather != null else 0


func movement_change() -> int:
	return weather.movement if weather != null else 0


func ranged_damage() -> int:
	return weather.ranged_damage if weather != null else 0


func fire_spread() -> int:
	return weather.fire_spread if weather != null else 1


func is_burning(cell: Vector2i) -> bool:
	return fires.has(cell)


func can_burn(cell: Vector2i) -> bool:
	return fire_spread() > 0 and grid.contains(cell) and grid.terrain_at(cell).flammable and not fires.has(cell)


## Sets light to the flammable cells among `cells`. Returns those that caught.
func ignite(cells: Array[Vector2i]) -> Array[Vector2i]:
	var caught: Array[Vector2i] = []
	for cell in cells:
		if can_burn(cell):
			fires[cell] = BURN_ROUNDS
			caught.append(cell)
	return caught


## A round passes: fires spread, then those that have burnt long enough go
## out and leave their ground changed. Returns the cells that went out.
func pass_round() -> Array[Vector2i]:
	for _step in fire_spread():
		var spreading: Array[Vector2i] = []
		for cell: Vector2i in fires:
			for direction in Grid.DIRECTIONS:
				var next: Vector2i = cell + direction
				if can_burn(next) and not spreading.has(next):
					spreading.append(next)
		for cell in spreading:
			fires[cell] = BURN_ROUNDS + 1
	var spent: Array[Vector2i] = []
	for cell: Vector2i in fires.keys():
		fires[cell] -= 1
		if fires[cell] <= 0:
			fires.erase(cell)
			grid.set_terrain(cell, grid.terrain_at(cell).burns_into)
			spent.append(cell)
	return spent


## SP a unit regains as its turn begins: `usual`, or what the weather allows.
func sp_recovery(usual: int) -> int:
	return weather.sp_recovery if weather != null and weather.sp_recovery >= 0 else usual


func lightning_damage() -> int:
	return weather.lightning if weather != null else 0


## Whether lightning finds a unit at `cell`: on high ground, or in the air.
func is_exposed(cell: Vector2i, flying: bool) -> bool:
	return lightning_damage() > 0 and (flying or grid.height_at(cell) > 0)
