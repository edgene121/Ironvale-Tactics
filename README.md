# Ironvale Tactics

A turn-based tactics RPG built with Godot 4.

## Run

Open the folder in Godot 4.3 or newer and press F5.

## Controls

| Input | Action |
|---|---|
| Left click | Select a unit, move it, attack an enemy |
| W | Make the selected unit wait |
| Space | End your turn |
| R | Restart the battle |

## Tests

```
godot --headless --path . --script tests/run_tests.gd
```

## Status

Stage 1: one map, movement with terrain costs, melee and ranged attacks, and a simple enemy AI.

The game and its tests have not been run in Godot yet.
