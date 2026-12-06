extends RefCounted
## How the things that can be placed on a map behave, parsed from
## data/objects.json: the ballista's shot, what a trap does and which terrain
## a siege ladder turns a wall into.

const Defs := preload("res://scripts/data/defs.gd")
const Reader := preload("res://scripts/data/data_reader.gd")

## The kinds of object a mission or a generated map can place.
const KINDS: Array[String] = ["lever", "chest", "trap", "ballista", "ladder"]

## The shot fired by whoever crews a ballista.
var ballista: Defs.ActionDef
## Shots a ballista holds unless a mission says otherwise.
var ballista_shots := 3
## Damage a sprung trap deals, and the status it leaves, if any.
var trap_damage := 0
var trap_status: Defs.StatusDef
## The terrain a wall with a ladder against it becomes.
var ladder_terrain := ""


func _init(reader: Reader, statuses: Dictionary, terrain: Dictionary) -> void:
	var shot := reader.child("ballista") as Reader
	ballista_shots = shot.integer("shots", 3)
	if ballista_shots < 1:
		shot.error("'shots' must be at least 1")
	ballista = Defs.ActionDef.new("ballista", shot.child("shot") as Reader, statuses)
	ballista.kind = "ballista"
	if ballista.target != "enemy":
		shot.error("a ballista shoots at enemies")
	shot.finish()
	var trap := reader.child("trap") as Reader
	trap_damage = trap.integer("damage")
	trap_status = statuses.get(trap.choice("status", [""] + statuses.keys(), ""))
	if trap_damage < 1:
		trap.error("'damage' must be at least 1")
	trap.finish()
	ladder_terrain = reader.choice("ladder", terrain.keys())
	var rungs: Defs.TerrainDef = terrain.get(ladder_terrain)
	if rungs != null and (rungs.cost_for("foot") == 0 or rungs.durability > 0):
		reader.error("a ladder must be ground a hero can climb, and not a structure")
	reader.finish()
