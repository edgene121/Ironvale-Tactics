# Ironvale Tactics

A turn-based tactics RPG built with Godot 4.

## Run

Open the folder in Godot and press F5. Developed and verified with Godot 4.7.2; other versions have not been tried.

## The game

A campaign in three acts. Act I (five missions) wins back Ironvale Keep; act II (six steps, two of them a choice between two missions) takes the company north against the cult of the Hollow King; act III (four steps out of seven missions) hunts down the Herald who took the Hollow Crown, and ends in one of three ways.

- **Classes.** Knight, archer, rogue, cleric and mage for the company; raider, marksman, shaman, warg, brute, warlord, cultist, necromancer, skeleton, dark knight, crossbowman, lancer and harpy against it, and a final boss in two forms. Each has its own stats, growth, weapons, movement and skills.
- **Combat.** No dice: hovering over a target shows exactly what will happen. Physical damage is reduced by defense and terrain, magical damage by resistance.
- **Skills** cost SP (one point returns each turn). They include area attacks, healing, pushes and buffs, and unlock as heroes level.
- **Status effects.** Poison, burning, stun, root, slow, weakness, silence, guard and inspiration.
- **Enemies** weigh every cell they can reach against every action they can take there. They focus on fragile and wounded heroes, avoid hitting each other, heal and buff when it pays, and cautious ones mind where they end their turn. Some stand guard until approached, some never leave their post.
- **Missions** ask you to rout the enemy, hold out against reinforcements, reach a cell before a turn limit (defeating everyone also wins) or kill the leader.
- **Branching road.** At a choice the camp shows both missions side by side; the one taken is final and saved at once. Missions can set campaign flags that keep foes away later: sealing the mines removes the skeletons from the finale, holding the bridge removes its reinforcements. One road gains a new hero, the other a cache of equipment.
- **Act III and the endings.** Which act III missions appear depends on the road so far. The Barrow Downs are only open if the mines were sealed; the Ashford mission is a defence beside the people freed in act II, or, if the company went to the Wolfwood instead, a race to the pyres; the Sealed Vault is only open to a company with two pairs of heroes at bond rank B. A closed road says in the camp what would have opened it. Foes in the final battle stay away for each earlier victory that dealt with them. The ending is settled when the last mission is won: A New Dawn (took the vault and has two pairs at bond rank A), The Long Watch (the company swore to guard the crown) or Ashes and Iron, followed by a line for each hero naming the friend they stayed closest to.
- **Act II foes.** Cultists drain life with their bolts (the forecast shows how much). Necromancers raise skeletons on empty cells, up to a limit, and the skeletons crumble when their master falls; the AI weighs a summoning by the summoned unit's strength and how close to the fight it appears. The Hollow King rises as the Hollow Wraith when first struck down, at full health and free of ailments; the forecast says "rises again" instead of "falls".
- **Mission scripting.** Missions can hold scripted events: on a given turn of either side, when a unit finishes an action inside an area, when a named foe falls, when enough of a side have fallen, or when an earlier event sets a flag. An event can have people speak (the battle waits while the lines are shown, and they go into the turn log), bring reinforcements, change the objective, change the ground (gates swing open, a ford floods, a rockfall clears a path, doors shut behind the company) or give foes new orders. Each event happens once; which ones have happened is saved and replayed. Eight of the campaign's missions use them, and Ironvale Keep's gates are now shut until Gorrak sallies out or they are broken down.
- **Map objects.** Missions and skirmishes can hold things to work. A lever, pulled from beside it, changes ground elsewhere (Ironvale Keep's opens the gates) and can be pulled back. A chest gives its items to the stores and its gold with the victory; a foe who opens one carries it off and drops it when struck down. Traps are hidden from the side they are laid against until one of its units stands beside them; a unit that stops on one takes damage, is rooted, and cannot take the move back. Anyone on foot standing on a ballista can loose its bolts (few, long-ranged and hard on flyers) instead of acting. A siege ladder makes a wall climbable for the side that set it, until the other side pushes it down from beside it while nobody is on it. The enemy plunders chests, pushes ladders down, walks to a ballista when someone is in its reach, steps around traps it knows of and, when walled off, pulls a lever that opens the way. Skirmishes place a chest, traps, a ballista and a ladder from the seed. Ironvale Keep, the Pass, the Wolfwood and the Bridge have objects.
- **Ground and weather.** Striking down from a hill adds damage. Fire skills set long grass and palisades alight: fire spreads to the next flammable cell each round, burns for two rounds, hurts anyone who starts a turn in it and leaves bare ground or rubble. Palisades can be attacked like a unit until they break; an enemy walled off from the company breaks through the nearest one. Missions can have weather: rain takes 2 damage off ranged physical attacks and stops fire, snow takes a step off everyone's movement, a dry spell spreads fire twice as fast, and fog limits sight to three cells for both sides. In fog, hidden enemies are not drawn and cannot be targeted, and the enemy only plans around heroes it can see (it still marches towards the fighting). Skirmishes draw weather and long grass from the seed.
- **Riders and flyers.** Paladins ride a destrier and cult lancers a warhorse: two more cells of movement and a heavier blow, but woods, hills and rubble cost three and marsh is closed to them. A rider can get down, or back up, at the cost of its action; the enemy dismounts when the way on foot is quicker and remounts for a long ride. Harpies fly: any cell costs one, water and walls included, they take no cover from the ground and pass over fire. Lances and the lancer's charge hit riders for half again, bows hit flyers for half again.
- **Equipment and supplies.** Weapons set attack range; armour and accessories change stats. Win gold and items, then buy, sell and equip between missions. Potions and other consumables are shared by the company and cost an action to use.
- **Base camp.** Fallen foes leave materials (iron ore, hardwood, beast hide, grave dust, cult silver) according to their class; summoned ones leave nothing. The forge turns materials and gold into equipment, or reworks an item into a better one, in the stores or on a hero's back; it learns more recipes as the campaign goes on. The training ground sells a hero experience once between missions, up to one level below the company's best, so heroes left behind can catch up. Mercenaries (a sellsword, two cavaliers and a skyrider) turn up in camp as the campaign goes on and join at the company's average level; the company holds up to ten heroes, and the first ones in its line take the field while the rest wait in reserve.
- **Levelling.** Harming foes and helping allies earns experience, up to level 12. Heroes who fall return after a victory (except in Ironman). A lost mission is replayed with the company as it was.
- **Promotion.** From level 6 each hero chooses between two advanced classes: paladin or sentinel, ranger or sniper, assassin or duelist, priest or templar, sorcerer or spellblade. The choice is shown on the company screen with each class's stat gains, growth, new skill and equipment. Advanced classes keep everything learned so far, grow differently from then on, can use new weapon or armour families and bring a piece of kit of their own; anything the new class cannot use goes to the stores.
- **Camp talk.** Conversations in camp are played beat by beat beside the speaker's portrait, drawn from shapes (heroes and foes without one get a face made up from their name). Some bond talks are written for a particular pair and offer choices; a warm answer adds bond points. Interludes become available at certain steps of the campaign (after the keep, on the Herald's trail, and on the eve of the last battle) from the Camp talk button, and their choices set campaign flags: burying Gorrak's men keeps a skeleton out of the barrows, sending scouts ahead removes a crossbowman from the harbour, and swearing to guard the crown leads to The Long Watch. Words spoken in battle show portraits too. Choices are saved.
- **Talents.** Every advanced class has a tree of seven talents in three tiers: stat gains and a skill the class does not otherwise learn. A promoted hero earns a talent point for each battle won in the field and one for each level gained, and spends them on the company screen; a talent needs the ones below it first. The talent master at camp unlearns all of a hero's talents for 100 gold and gives the points back.
- **Support bonds.** Heroes who act usefully beside each other, or heal and strengthen one another, earn bond points. Ranks C, B and A give a little extra damage and protection while the pair stand side by side (shown in the forecast and on the unit card, and as a link on the board), and unlock a short talk in camp. The enemy values pushing bonded heroes apart; heroes under the computer's control prefer cells beside their partners.
- **Skirmish.** From the main menu or the camp: a one-off battle on a map generated from a seed. Noise fields lay out hills, marsh and water, a cellular automaton grows woods, ruined walls are scattered, and both deployment zones are cleared and joined so every unit and goal can be reached. The same seed always gives the same ground and objective (any of the four mission types); the enemy squad is drawn from the seed, the difficulty and the company's level. The company keeps the experience, bonds and gold it wins, but the campaign does not move on; with no campaign open, the starting company fights and nothing is kept. Skirmish battles are not saved.
- **Turn log, report and replay.** Every battle keeps what was said turn by turn (in the pause menu), a tally per unit (damage dealt and taken, healing, kills, falls, statuses), and every order given on both sides with the state the first one was given in. The results screen shows the most valuable hero and the fiercest foe, with a table for each hero, and can replay the battle step by step, a turn at a time or by itself; the replay shows the whole map, fog or not. Since there are no dice, the same orders reproduce the battle exactly. A battle loaded from a save is recorded from the load onwards, and the record itself is not saved.
- **Difficulty.** A new campaign is Story (foes a level weaker, more gold and experience), Normal, Hard (foes a level stronger, less gold) or Ironman. In Ironman a hero who falls is gone for good, whether the battle is won or lost: their bonds end and their equipment returns to the stores. Only the autosave is kept, so saving, loading and restarting by hand are shut; when the whole company is lost the campaign is over and its autosave is erased. The autosave follows an ironman battle order by order, on both sides' turns, so leaving mid-battle and continuing picks the battle up exactly where it was, losses included. The mode is shown in camp and kept in saves.
- **Enemy commanders.** Each mission's enemy has a temperament, named in the briefing. Aggressive commanders hit harder with less thought for cover; defensive ones hold behind cover until a hero comes within a few cells or they are hurt; opportunists go for the wounded and the kill, and pull a badly hurt unit back unless it can finish someone. Skirmishes draw one from the seed.
- **Saving.** Three manual slots and an autosave, including mid-battle (on either side's turn). The autosave is written at the start of each of your turns, when a battle is decided and after changes in camp. Saves live in `user://saves`.

## Controls

| Input | Action |
|---|---|
| Left click | Select a hero, move, attack, choose a target |
| Right click | Cancel aiming, take back a move, deselect |
| Hover | Inspect a unit, preview an action, see an enemy's threatened cells (red boxes) |
| A | Aim a basic attack |
| 1-9 | Aim a skill or item (press again to use one centred on the hero) |
| E | Work the object beside or under the hero (lever, chest, ladder) |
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
| `scripts/skirmish/` | Map generation and skirmish set-up |
| `scripts/ui/` | Screens, dialogs and the battle board, all built in code |
| `tests/` | Headless tests |

## Changing the content

Classes, skills, statuses, items and missions are plain JSON, keyed by id. An advanced class names the class it is promoted from with `advances_from` and lists stat `bonus`es instead of base stats. `bonds.json` holds bond ranks, how points are earned and the talk lines of each starting class; A campaign step in `campaign.json` is a mission id, `{"choice": prompt, "options": [..]}` or `{"branch": [..]}`; an option is a mission id or `{"mission": id, "if": condition}`. A choice offers the options whose conditions hold and a branch takes the first of them, so the last option of a branch has no condition. A condition can name `flags` that must be set, flags it is reached `unless`, missions it `took`, a number of bond `pairs` at a `rank` (`"bonds"`), a `bond` of a `rank` `between` two heroes, and a least number of `heroes`. `endings` each have an `id`, `name`, `text` and an `if` condition; the first that holds is reached and the last has none. `acts` say at which step each act starts. A mission can `set` flags; an enemy can appear only `if` a flag is set or `unless` it is, and can have `phases` (later forms). New effect types: `summon` (a class, with a `limit`) and a `drain` percentage on damage. A class can have a `mount` (name, `move_type` and stat `modifiers`) and the move type `flying`; terrain costs can name the `mounted` move type; a damage effect or weapon can have `versus` percentages by move type. `camp.json` holds the forge's recipes (`makes`, optionally `from`, `materials`, `gold`, `unlocks_at`), the training price, the mercenaries and the spoils each enemy class leaves; materials are items in the `material` slot. `difficulty.json` holds the campaign modes (`enemy_level`, `gold` and `experience` percentages, `permadeath`, `ironman`; `normal` must exist) and `commanders.json` the enemy temperaments (percentages for `damage`, `kills`, `wounded`, `caution` and `cover`, `holds` for a defender's reach and `retreat_below` for an opportunist's); a mission names one with `commander`. `weather.json` lists the weathers a mission can name with `weather`. Terrain can have a `height`, burn into another terrain (`burns_into`), or be a structure with `durability` that `breaks_into` another; the `ignite` effect sets flammable ground in an action's area alight. `skirmish.json` holds the skirmish difficulties, enemy squad costs, objective weights, weather weights and which terrain plays which part on a generated map. A new entry needs no code as long as it uses the existing effect types (`damage`, `heal`, `restore_sp`, `push`, `status`, `cleanse`) and objective types (`rout`, `survive`, `reach`, `defeat_leader`). A new mission is a file in `data/missions/` plus its id in `data/campaign.json`. A mission's `events` each have an `id`, a trigger in `when` (`turn` with an optional `team`, `enters` with an `area` of two corners and optional `team` and `unit`, `falls` with a `unit`, `fallen` with a `count` and `team`, or `flag`) and consequences in `then` (`say` with `lines` of [speaker, text], `reinforce` with `enemies`, `objective`, `terrain` with `cells` and `to`, `orders` with optional `units` and a `behavior`, and `set` with a `flag`).

`dialogue.json` holds `portraits` by speaker name (`skin`, `hair`, a `style` of short, long, bald, hood, helm or braid, `eyes`, `clothes`, `scar`) and `conversations`. Each conversation has a `title`, either a `bond` (`between` two heroes, at a `rank`) or a `step` from which it is an interlude (with an optional `if` condition), and numbered `beats`: a `speaker`, `text`, and the `next` beat (-1 ends) or `choices`, each with `text`, `next`, and an optional flag to `set` and `bond` points. Every beat must be reachable and no path may loop.

`talents.json` holds the points earned per victory and per level, the price of unlearning, and a list of 6 to 8 talents for every advanced class, each with an `id`, `name`, `cost`, the talents it `requires` (earlier in the list), and stat `modifiers` and/or a `skill`.

`objects.json` holds the ballista's shot and bolts, the trap's damage and status, and the terrain a ladder turns a wall into. A mission's `objects` each have a `type` and an `at` cell: a `lever` has `cells` and the terrain they change `to`, a `chest` has `items` and/or `gold`, a `trap` and a `ladder` have a `team` (traps are the enemy's and ladders the company's by default), a `ballista` may set its `shots`. Ladders must stand against a wall that cannot be broken, everything else on walkable ground.

Everything is checked when the game starts: unknown or misspelled fields, missing references, equipment a class cannot use and units placed off the map are all reported with their location. Copy an existing entry as a starting point.

## Tests

```
godot --headless --path . --script tests/run_tests.gd
```

On a fresh checkout, run `godot --headless --path . --import` first. The test runner needs Godot 4.5 or newer (it uses the `Logger` class to fail a test on any engine error).

The tests cover movement, combat, skills, statuses, AI decisions, objectives and reinforcements, map objects and how the enemy uses them, conditional roads and endings, talents, conversations, weather, fire and structures, riders and flyers, the base camp, replays and battle reports, difficulty modes and permadeath, enemy commanders, items, levelling, save round-trips and damaged saves, and the interface (screens are driven through button presses and simulated mouse and key events). One test has the computer play both sides of every mission. Save tests use their own folders under `user://` and remove them.

## Status

Stage 3 (in progress): class promotion, support bonds, generated skirmishes, a branching second act, weather, fire, breakable palisades and high ground, riders and flyers, a base camp with a forge, training ground and mercenaries, a turn log, battle report and replay, and difficulty modes with Ironman and enemy commander temperaments, mission scripting, interactive map objects and a third act with branching endings, talent trees and branching camp conversations with portraits, on top of stage 2 (data-defined classes, skills, status effects, a utility-based enemy AI, five missions, items and equipment, levelling, save/load and menus).

Stage 2 was verified in Godot 4.7.2 on Windows: the project imports, all tests pass, and the game starts headlessly; its main screens were rendered in a window and the screenshots checked. For stage 3, the project imports and the whole test suite passes headlessly in Godot 4.7.2 (including tests that drive the new screens through button presses); a few generated maps were also printed and looked over. The new screens have not been looked at in a window.

Not verified:

- Nobody has played it by hand, so usability and game feel are untested.
- Balance is a first pass. Bond bonuses, promotion stats and skirmish squad sizes have not been tuned by play. In a one-off simulation with the computer playing both sides (without buying or using items) it won all five missions, which shows they can be won but not that the difficulty is right.
- Exported builds. The JSON files under `data/` may need to be added to the export filter.

There is no sound, and units jump between cells without movement animation.
