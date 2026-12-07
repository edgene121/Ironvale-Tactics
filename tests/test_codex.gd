extends "res://tests/case.gd"
## The codex: what counts as come across, keeping it in the profile across
## campaigns, and the achievements for filling it.

const AchievementDef := preload("res://scripts/data/achievement_def.gd")
const Campaign := preload("res://scripts/campaign/campaign.gd")
const Codex := preload("res://scripts/campaign/codex.gd")
const Describe := preload("res://scripts/ui/describe.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const HallTests := preload("res://tests/test_hall.gd")
const Profile := preload("res://scripts/campaign/profile.gd")
const Session := preload("res://scripts/campaign/session.gd")
const Unit := preload("res://scripts/unit.gd")

const DIRECTORY := "user://test_codex"

var data := Fixtures.data(HallTests.hall_tables())


func clean_up() -> void:
	for folder in [DIRECTORY.path_join("maps"), DIRECTORY]:
		if DirAccess.dir_exists_absolute(folder):
			for file in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file))
			DirAccess.remove_absolute(folder)


func test_entries_are_noted_once() -> void:
	var codex := Codex.new()
	check(codex.note("classes", "fighter"), "a first meeting")
	check(not codex.note("classes", "fighter"), "not twice")
	check(not codex.note("dragons", "red"), "no such category")
	check(not codex.note("items", ""), "no id")
	check(codex.has("classes", "fighter") and not codex.has("classes", "hound"), "only what was noted")
	equal(codex.count("classes"), 1, "one class")
	equal(codex.count(), 1, "one in all")
	var names := Codex.entries(data, "terrain").map(func(entry: Variant) -> String: return entry.name)
	equal(names, ["Forest", "Plain", "Wall"], "entries by name")
	equal(Codex.id_of("terrain", data.terrain["f"]), "f", "ground goes by its symbol")
	equal(Codex.size_of(data), data.missions.size() + data.classes.size() + data.skills.size() + data.statuses.size()
		+ data.items.size() + data.terrain.size() + data.weather.size(), "everything there is")
	for category in Codex.CATEGORIES:
		check(Codex.CATEGORY_NAMES.has(category), "%s has a name" % category)


func test_a_battle_shows_its_units_ground_and_conditions() -> void:
	var battle := Fixtures.battle(PackedStringArray(["..f", "..."]), [
		["fighter", Unit.Team.PLAYER, Vector2i.ZERO], ["hound", Unit.Team.ENEMY, Vector2i(2, 1)],
	], data)
	battle.units[1].add_condition(data.statuses["slow"], 2, false)
	var codex := Codex.new()
	var found := codex.note_battle(battle)
	check(codex.has("classes", "fighter") and codex.has("classes", "hound"), "both sides' classes")
	check(not codex.has("classes", "caster"), "not those who stayed away")
	check(codex.has("skills", "venom") and codex.has("skills", "blast"), "every skill a class learns")
	check(codex.has("statuses", "poison") and codex.has("statuses", "stun") and codex.has("statuses", "guard"),
		"conditions those skills cause")
	check(codex.has("statuses", "slow"), "conditions someone carries")
	check(codex.has("terrain", ".") and codex.has("terrain", "f") and not codex.has("terrain", "#"), "the ground of the map")
	equal(found, codex.count(), "everything was new")
	equal(codex.note_battle(battle), 0, "nothing is new the second time")


func test_the_company_shows_its_classes_and_kit() -> void:
	var campaign := Campaign.new(data)
	var codex := Codex.new()
	check(codex.note_company(campaign) > 0, "something found")
	check(codex.has("classes", "caster"), "Bo's class")
	check(codex.has("skills", "mend"), "and its skills")
	check(codex.has("items", "blade"), "what they carry")
	check(not codex.has("items", "bow"), "not what nobody has")
	campaign.inventory.add(data.items["bow"])
	codex.note_company(campaign)
	check(codex.has("items", "bow"), "the stores count too")


func test_the_codex_is_kept_in_the_profile() -> void:
	var path := DIRECTORY.path_join("profile.json")
	var profile := Profile.new(path)
	profile.codex.note("classes", "fighter")
	profile.codex.note("terrain", "f")
	equal(profile.save(), OK, "written")
	var again := Profile.new(path)
	check(again.codex.has("classes", "fighter") and again.codex.has("terrain", "f"), "read back")
	equal(again.codex.count(), 2, "nothing else")
	var codex := Codex.new()
	codex.apply_dict({"classes": ["hound", 4, null], "dragons": ["red"], "items": "blade"})
	equal(codex.to_dict(), {"missions": [], "classes": ["hound"], "skills": [], "statuses": [], "items": [], "terrain": [], "weather": [], "felled": {}},
		"only lists of ids in known categories are taken")
	codex.apply_dict("nonsense")
	equal(codex.count(), 0, "a damaged codex starts empty")


func test_finishing_a_battle_fills_the_codex_and_earns_achievements() -> void:
	var source := HallTests.hall_tables()
	source["achievements"]["reader"] = {"name": "Reader", "description": "", "kind": "codex", "total": 5}
	var definitions := Fixtures.data(source)
	var session := Session.new(definitions, DIRECTORY)
	session.new_campaign()
	var reader: AchievementDef = definitions.achievements["reader"]
	equal(reader.progress(session.profile.context(null)), Vector2i(0, 5), "nothing found yet")
	var battle := session.campaign.create_battle()
	for foe in battle.living(Unit.Team.ENEMY):
		foe.hp = 0
	var report := session.finish_mission(battle)
	check(session.profile.codex.has("classes", "fighter"), "the foes were noted")
	check(session.profile.codex.has("missions", "field"), "and the mission")
	check(report.achievements.has(reader), "the codex achievement is announced")
	var reread := Profile.new(DIRECTORY.path_join("profile.json"))
	equal(reread.codex.count(), session.profile.codex.count(), "and saved")
	equal(session.update_codex(), 0, "nothing new without another battle")


func test_codex_pages_describe_the_shipped_data() -> void:
	var shipped := GameData.new()
	check(shipped.load_directory(), "\n".join(shipped.errors))
	var paladin: Variant = shipped.classes["paladin"]
	var sheet := "\n".join(Describe.class_sheet(paladin))
	check(sheet.contains("Advanced class of the knight"), "where an advanced class comes from")
	check(sheet.contains("rides a destrier"), "its mount")
	var knight := "\n".join(Describe.class_sheet(shipped.classes["knight"]))
	check(knight.contains("At level 1: HP") and knight.contains("Advances to Paladin or Sentinel"), "a base class")
	var keep := "\n".join(Describe.mission_sheet(shipped.missions["keep"]))
	check(keep.contains("Objective:") and keep.contains("Warlord x1"), "a mission")
	check(keep.contains("room for"), "with its size")
	var poison := "\n".join(Describe.status_sheet(shipped.statuses["poison"]))
	check(poison.contains("An ailment") and poison.contains("damage at the start"), "an ailment")
	var stun := "\n".join(Describe.status_sheet(shipped.statuses["stunned"]))
	check(stun.contains("cannot act"), "a blocking condition")
	var palisade: Variant = null
	for entry: Variant in shipped.terrain.values():
		if entry.durability > 0:
			palisade = entry
	var ground := "\n".join(Describe.terrain_sheet(palisade, shipped.terrain))
	check(ground.contains("Breaks after"), "a structure")
	var plain := "\n".join(Describe.terrain_sheet(shipped.terrain["."], shipped.terrain))
	check(plain.contains("foot 1") and plain.contains("flying 1"), "movement costs")
	for skill: Variant in shipped.skills.values():
		check(Describe.action(skill, null).begins_with(skill.name), "%s reads without a user" % skill.id)


func test_the_codex_counts_foes_struck_down() -> void:
	var battle := Fixtures.battle(PackedStringArray(["....."]), [
		["fighter", Unit.Team.PLAYER, Vector2i.ZERO], ["hound", Unit.Team.ENEMY, Vector2i(3, 0)],
		["hound", Unit.Team.ENEMY, Vector2i(4, 0)], ["fighter", Unit.Team.PLAYER, Vector2i(1, 0)],
	], data)
	battle.units[1].hp = 0
	battle.units[3].hp = 0
	var codex := Codex.new()
	codex.note_battle(battle)
	equal(codex.felled, {"hound": 1}, "one hound down; fallen heroes are no foes")
	codex.note_battle(battle)
	equal(codex.felled["hound"], 2, "counted battle after battle")
	var again := Codex.new()
	again.apply_dict(codex.to_dict())
	equal(again.felled, {"hound": 2}, "kept")
	again.apply_dict({"felled": {"hound": -1, "fighter": "many", "caster": 3}})
	equal(again.felled, {"caster": 3}, "only sensible counts are taken")
