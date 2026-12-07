extends RefCounted
## Medals for mission victories, judged by how quickly the battle was won
## against the mission's par and how many heroes fell. A campaign keeps the
## best medal of each mission, which a fight from the war table can improve.

const NONE := 0
const BRONZE := 1
const SILVER := 2
const GOLD := 3
const NAMES: Array[String] = ["", "Bronze", "Silver", "Gold"]
## Turns past par a silver medal allows, and heroes it allows to fall.
const SILVER_SPARE_TURNS := 2
const SILVER_FALLS := 1


## The medal a battle earns against `par` turns: none for a defeat, gold for a
## victory within par with nobody fallen, silver for one a little slower or
## with one fallen, bronze otherwise.
static func rank(battle: RefCounted, par: int) -> int:
	if battle.winner() != 0:
		return NONE
	var falls := 0
	for tally: RefCounted in battle.record.standings(0):
		falls += tally.falls
	if battle.turn <= par and falls == 0:
		return GOLD
	if battle.turn <= par + SILVER_SPARE_TURNS and falls <= SILVER_FALLS:
		return SILVER
	return BRONZE


## "Gold medal: won on turn 5 against a par of 6".
static func describe(medal: int, battle: RefCounted, par: int) -> String:
	if medal == NONE:
		return ""
	return "%s medal: won on turn %d against a par of %d" % [NAMES[medal], battle.turn, par]


## How many medals of at least `at_least` in `medals` (mission id -> rank).
static func count(medals: Dictionary, at_least := GOLD) -> int:
	return medals.values().filter(func(medal: int) -> bool: return medal >= at_least).size()
