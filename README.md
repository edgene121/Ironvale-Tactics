# Ironvale Tactics

A turn-based tactics RPG built with Godot 4.

## Run

Open the folder in Godot and press F5. Developed and verified with Godot 4.7.2; other versions have not been tried.

## The game

A five-mission campaign to win back Ironvale Keep.

- **Classes.** Knight, archer, rogue, cleric and mage for the company; raider, marksman, shaman, warg, brute and warlord against it. Each has its own stats, growth, weapons, movement and skills.
- **Combat.** No dice: hovering over a target shows exactly what will happen. Physical damage is reduced by defense and terrain, magical damage by resistance.
- **Skills** cost SP (one point returns each turn). They include area attacks, healing, pushes and buffs, and unlock as heroes level.
- **Status effects.** Poison, burning, stun, root, slow, weakness, silence, guard and inspiration.
- **Enemies** weigh every cell they can reach against every action they can take there. They focus on fragile and wounded heroes, avoid hitting each other, heal and buff when it pays, and cautious ones mind where they end their turn. Some stand guard until approached, some never leave their post.
- **Missions** ask you to rout the enemy, hold out against reinforcements, reach a cell before a turn limit (defeating everyone also wins) or kill the leader.
- **Equipment and supplies.** Weapons set attack range; armour and accessories change stats. Win gold and items, then buy, sell and equip between missions. Potions and other consumables are shared by the company and cost an action to use.
- **Levelling.** Harming foes and helping allies earns experience, up to level 12. Heroes who fall return after a victory. A lost mission is replayed with the company as it was.
- **Saving.** Three manual slots and an autosave, including mid-battle. The autosave is written at the start of each of your turns, when a battle is decided and after changes in camp. Saves live in `user://saves`.

## Controls

| Input | Action |
|---|---|
| Left click | Select a hero, move, attack, choose a target |
| Right click | Cancel aiming, take back a move, deselect |
| Hover | Inspect a unit, preview an action, see an enemy's threatened cells (red boxes) |
| A | Aim a basic attack |
| 1-9 | Aim a skill or item (press again to use one centred on the hero) |
| W | Wait |
| U | Undo the selected hero's move |
| Tab | Select the next hero |
| Space | End your turn |
| R | Restart the mission (asks first) |
| Esc | Back out, or open the pause menu |
| Enter | Continue after a battle |

## Project layout

| Path | Contents |
|---|---|
| `data/` | Terrain, statuses, skills, items, classes, campaign and one file per mission |
| `scripts/data/` | Loading and validation of `data/` |
| `scripts/*.gd` | Battle rules (no scene nodes) and the enemy AI entry point |
| `scripts/ai/` | Action scoring and threat estimation |
| `scripts/campaign/` | Campaign progress, saving and the current session |
| `scripts/ui/` | Screens, dialogs and the battle board, all built in code |
| `tests/` | Headless tests |

## Changing the content

Classes, skills, statuses, items and missions are plain JSON, keyed by id. A new entry needs no code as long as it uses the existing effect types (`damage`, `heal`, `restore_sp`, `push`, `status`, `cleanse`) and objective types (`rout`, `survive`, `reach`, `defeat_leader`). A new mission is a file in `data/missions/` plus its id in `data/campaign.json`.

Everything is checked when the game starts: unknown or misspelled fields, missing references, equipment a class cannot use and units placed off the map are all reported with their location. Copy an existing entry as a starting point.

## Tests

```
godot --headless --path . --script tests/run_tests.gd
```

On a fresh checkout, run `godot --headless --path . --import` first. The test runner needs Godot 4.5 or newer (it uses the `Logger` class to fail a test on any engine error).

The tests cover movement, combat, skills, statuses, AI decisions, objectives and reinforcements, items, levelling, save round-trips and damaged saves, and the interface (screens are driven through button presses and simulated mouse and key events). One test has the computer play both sides of every mission. Save tests use their own folders under `user://` and remove them.

## Status

Stage 2: data-defined classes, skills, status effects, a utility-based enemy AI, five missions, items and equipment, levelling, save/load and menus.

Verified in Godot 4.7.2 on Windows: the project imports, all tests pass, and the game starts headlessly. Main screens were also rendered in a window by a script and the screenshots checked.

Not verified:

- Nobody has played it by hand, so usability and game feel are untested.
- Balance is a first pass. In a one-off simulation with the computer playing both sides (without buying or using items) it won all five missions, which shows they can be won but not that the difficulty is right.
- Exported builds. The JSON files under `data/` may need to be added to the export filter.

There is no sound, and units jump between cells without movement animation.
