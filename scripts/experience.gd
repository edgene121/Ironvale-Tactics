extends RefCounted
## How much a hero learns from one action.

const Actions := preload("res://scripts/actions.gd")
const Unit := preload("res://scripts/unit.gd")

const HIT := 12
const HIT_PER_LEVEL := 3
const KILL := 30
const KILL_PER_LEVEL := 6
const MINIMUM_KILL := 5
const SUPPORT := 14
## Each further unit affected by the same action.
const EXTRA_TARGET := 4
const MOST_PER_ACTION := 100


## Foes harmed and allies helped both count; stronger foes teach more. An action
## that achieves nothing teaches nothing.
static func award_for(actor: Unit, outcomes: Array[Actions.Outcome]) -> int:
	var best := 0
	var useful := 0
	var kills := 0
	for outcome in outcomes:
		var gap := outcome.unit.character.level - actor.character.level
		var base := 0
		if outcome.unit.team != actor.team:
			if outcome.damage > 0 or not outcome.inflicted.is_empty():
				base = clampi(HIT + HIT_PER_LEVEL * gap, 1, HIT * 2)
			if outcome.kills:
				kills += clampi(KILL + KILL_PER_LEVEL * gap, MINIMUM_KILL, KILL * 2)
		elif outcome.unit != actor or outcome.heal > 0:
			if _helped(outcome):
				base = SUPPORT
		if base > 0:
			useful += 1
			best = maxi(best, base)
	if useful == 0:
		return 0
	return mini(best + EXTRA_TARGET * (useful - 1) + kills, MOST_PER_ACTION)


static func _helped(outcome: Actions.Outcome) -> bool:
	return (
		outcome.heal > 0
		or outcome.sp > 0
		or not outcome.cleansed.is_empty()
		or outcome.inflicted.any(func(effect: Variant) -> bool: return not effect.status.harmful)
	)
