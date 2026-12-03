extends Node

const MAIN_SCENE := "res://scenes/main.tscn"
const TUTORIAL_SCENE := "res://scenes/tutorial.tscn"
const DEFAULT_ARENA := "res://scenes/arena.tscn"

const STAGES := {
	1: {
		"title": "STAGE 1",
		"subtitle": "TUTORIAL + LEVELS 1-7",
		"arena": "res://scenes/arena.tscn",
		"auto_advance": false,
	},
	2: {
		"title": "STAGE 2",
		"subtitle": "LEVELS 8-14",
		"arena": "res://scenes/arena2.tscn",
		"auto_advance": false,
	},
	3: {
		"title": "STAGE 3",
		"subtitle": "LEVELS 15-21",
		"arena": "res://scenes/arena3.tscn",
		"auto_advance": false,
	},
	4: {
		"title": "STAGE 4",
		"subtitle": "LEVELS 22-28",
		"arena": "res://scenes/arena4.tscn",
		"auto_advance": false,
	},
	5: {
		"title": "STAGE 5",
		"subtitle": "LEVELS 29-35",
		"arena": "res://scenes/arena5.tscn",
		"auto_advance": false,
	},
	6: {
		"title": "STAGE 6",
		"subtitle": "LEVELS 36-42",
		"arena": "res://scenes/arena5.tscn",
		"auto_advance": false,
	}
}

const LEVELS := [
	{
		"title": "TUTORIAL",
		"enemies": "Learn the ropes",
		"number": "00",
		"tag": "PLAY",
		"stage": 1,
		"scene": TUTORIAL_SCENE,
		"punchers": 0,
		"shooters": 0,
		"kills": 0,
	},
	{
		"title": "LEVEL 1",
		"enemies": "1 Punch Clown",
		"number": "01",
		"stage": 1,
		"scene": MAIN_SCENE,
		"punchers": 1,
		"shooters": 0,
		"kills": 3,
	},
	{
		"title": "LEVEL 2",
		"enemies": "1 Punch + 1 Shooter",
		"number": "02",
		"stage": 1,
		"scene": MAIN_SCENE,
		"punchers": 1,
		"shooters": 1,
		"kills": 5,
	},
	{
		"title": "LEVEL 3",
		"enemies": "2 Punch + 2 Shooters",
		"number": "03",
		"stage": 1,
		"scene": MAIN_SCENE,
		"punchers": 2,
		"shooters": 2,
		"kills": 10,
	},
	{
		"title": "LEVEL 4",
		"enemies": "3 Punch + 3 Shooters",
		"number": "04",
		"stage": 1,
		"scene": MAIN_SCENE,
		"punchers": 3,
		"shooters": 3,
		"kills": 10,
	},
	{
		"title": "LEVEL 5",
		"enemies": "2 Punch + 2 Shooters + 1 Mime",
		"number": "05",
		"stage": 1,
		"scene": MAIN_SCENE,
		"punchers": 2,
		"shooters": 2,
		"mimes": 1,
		"kills": 10,
	},
	{
		"title": "LEVEL 6",
		"enemies": "3 Punch + 3 Shooters + 1 Mime",
		"number": "06",
		"stage": 1,
		"scene": MAIN_SCENE,
		"punchers": 3,
		"shooters": 3,
		"mimes": 1,
		"kills": 12,
	},
	{
		"title": "LEVEL 7",
		"enemies": "Mime Boss + 2 Punch",
		"number": "07",
		"tag": "BOSS",
		"stage": 1,
		"scene": MAIN_SCENE,
		"boss": "mime",
		"sides": {"punchers": 2, "shooters": 0},
		"punchers": 0,
		"shooters": 0,
		"mimes": 0,
		"kills": 1,
	},
	{
		"title": "LEVEL 8",
		"enemies": "3 Punch + 3 Shooters + 2 Mimes",
		"number": "08",
		"stage": 2,
		"scene": MAIN_SCENE,
		"punchers": 3,
		"shooters": 3,
		"mimes": 2,
		"kills": 12,
	},
	{
		"title": "LEVEL 9",
		"enemies": "4 Punch + 4 Shooters + 2 Mimes",
		"number": "09",
		"stage": 2,
		"scene": MAIN_SCENE,
		"punchers": 4,
		"shooters": 4,
		"mimes": 2,
		"kills": 15,
	},
	{
		"title": "LEVEL 10",
		"enemies": "4 Punch + 4 Shooters + 3 Mimes",
		"number": "10",
		"stage": 2,
		"scene": MAIN_SCENE,
		"punchers": 4,
		"shooters": 4,
		"mimes": 3,
		"kills": 16,
	},
	{
		"title": "LEVEL 11",
		"enemies": "5 Punch + 4 Shooters + 3 Mimes",
		"number": "11",
		"stage": 2,
		"scene": MAIN_SCENE,
		"punchers": 5,
		"shooters": 4,
		"mimes": 3,
		"kills": 18,
	},
	{
		"title": "LEVEL 12",
		"enemies": "5 Punch + 5 Shooters + 3 Mimes",
		"number": "12",
		"stage": 2,
		"scene": MAIN_SCENE,
		"punchers": 5,
		"shooters": 5,
		"mimes": 3,
		"kills": 20,
	},
	{
		"title": "LEVEL 13",
		"enemies": "6 Punch + 5 Shooters + 4 Mimes",
		"number": "13",
		"stage": 2,
		"scene": MAIN_SCENE,
		"punchers": 6,
		"shooters": 5,
		"mimes": 4,
		"kills": 22,
	},
	{
		"title": "LEVEL 14",
		"enemies": "Strongman Boss + 2 Punch + 1 Shooter",
		"number": "14",
		"tag": "BOSS",
		"stage": 2,
		"scene": MAIN_SCENE,
		"boss": "strongman",
		"sides": {"punchers": 2, "shooters": 1},
		"punchers": 0,
		"shooters": 0,
		"mimes": 0,
		"kills": 1,
	},
	{
		"title": "LEVEL 15",
		"enemies": "5 Punch + 5 Shooters + 4 Mimes",
		"number": "15",
		"stage": 3,
		"scene": MAIN_SCENE,
		"punchers": 5,
		"shooters": 5,
		"mimes": 4,
		"kills": 22,
	},
	{
		"title": "LEVEL 16",
		"enemies": "6 Punch + 5 Shooters + 4 Mimes",
		"number": "16",
		"stage": 3,
		"scene": MAIN_SCENE,
		"punchers": 6,
		"shooters": 5,
		"mimes": 4,
		"kills": 24,
	},
	{
		"title": "LEVEL 17",
		"enemies": "6 Punch + 6 Shooters + 5 Mimes",
		"number": "17",
		"stage": 3,
		"scene": MAIN_SCENE,
		"punchers": 6,
		"shooters": 6,
		"mimes": 5,
		"kills": 26,
	},
	{
		"title": "LEVEL 18",
		"enemies": "7 Punch + 6 Shooters + 5 Mimes",
		"number": "18",
		"stage": 3,
		"scene": MAIN_SCENE,
		"punchers": 7,
		"shooters": 6,
		"mimes": 5,
		"kills": 28,
	},
	{
		"title": "LEVEL 19",
		"enemies": "7 Punch + 7 Shooters + 5 Mimes",
		"number": "19",
		"stage": 3,
		"scene": MAIN_SCENE,
		"punchers": 7,
		"shooters": 7,
		"mimes": 5,
		"kills": 30,
	},
	{
		"title": "LEVEL 20",
		"enemies": "8 Punch + 7 Shooters + 6 Mimes",
		"number": "20",
		"stage": 3,
		"scene": MAIN_SCENE,
		"punchers": 8,
		"shooters": 7,
		"mimes": 6,
		"kills": 32,
	},
	{
		"title": "LEVEL 21",
		"enemies": "Ringmaster Boss + 2 Punch + 2 Shooters",
		"number": "21",
		"tag": "BOSS",
		"stage": 3,
		"scene": MAIN_SCENE,
		"boss": "ringmaster",
		"sides": {"punchers": 2, "shooters": 2},
		"punchers": 0,
		"shooters": 0,
		"mimes": 0,
		"kills": 1,
	},
	{
		"title": "LEVEL 22",
		"enemies": "6 Punch + 6 Shooters + 5 Mimes",
		"number": "22",
		"stage": 4,
		"scene": MAIN_SCENE,
		"punchers": 6,
		"shooters": 6,
		"mimes": 5,
		"kills": 26,
	},
	{
		"title": "LEVEL 23",
		"enemies": "7 Punch + 6 Shooters + 5 Mimes",
		"number": "23",
		"stage": 4,
		"scene": MAIN_SCENE,
		"punchers": 7,
		"shooters": 6,
		"mimes": 5,
		"kills": 28,
	},
	{
		"title": "LEVEL 24",
		"enemies": "7 Punch + 7 Shooters + 6 Mimes",
		"number": "24",
		"stage": 4,
		"scene": MAIN_SCENE,
		"punchers": 7,
		"shooters": 7,
		"mimes": 6,
		"kills": 30,
	},
	{
		"title": "LEVEL 25",
		"enemies": "8 Punch + 7 Shooters + 6 Mimes",
		"number": "25",
		"stage": 4,
		"scene": MAIN_SCENE,
		"punchers": 8,
		"shooters": 7,
		"mimes": 6,
		"kills": 32,
	},
	{
		"title": "LEVEL 26",
		"enemies": "8 Punch + 8 Shooters + 6 Mimes",
		"number": "26",
		"stage": 4,
		"scene": MAIN_SCENE,
		"punchers": 8,
		"shooters": 8,
		"mimes": 6,
		"kills": 34,
	},
	{
		"title": "LEVEL 27",
		"enemies": "9 Punch + 8 Shooters + 7 Mimes",
		"number": "27",
		"stage": 4,
		"scene": MAIN_SCENE,
		"punchers": 9,
		"shooters": 8,
		"mimes": 7,
		"kills": 36,
	},
	{
		"title": "LEVEL 28",
		"enemies": "Punch Clown Boss + 2 Shooters",
		"number": "28",
		"tag": "BOSS",
		"stage": 4,
		"scene": MAIN_SCENE,
		"boss": "puncher",
		"sides": {"punchers": 0, "shooters": 2},
		"punchers": 0,
		"shooters": 0,
		"mimes": 0,
		"kills": 1,
	},
	{
		"title": "LEVEL 29",
		"enemies": "5 Punch + 5 Shooters + 4 Mimes",
		"number": "29",
		"stage": 5,
		"scene": MAIN_SCENE,
		"punchers": 5,
		"shooters": 5,
		"mimes": 4,
		"kills": 26,
	},
	{
		"title": "LEVEL 30",
		"enemies": "6 Punch + 5 Shooters + 4 Mimes",
		"number": "30",
		"stage": 5,
		"scene": MAIN_SCENE,
		"punchers": 6,
		"shooters": 5,
		"mimes": 4,
		"kills": 28,
	},
	{
		"title": "LEVEL 31",
		"enemies": "6 Punch + 6 Shooters + 5 Mimes",
		"number": "31",
		"stage": 5,
		"scene": MAIN_SCENE,
		"punchers": 6,
		"shooters": 6,
		"mimes": 5,
		"kills": 30,
	},
	{
		"title": "LEVEL 32",
		"enemies": "7 Punch + 6 Shooters + 5 Mimes",
		"number": "32",
		"stage": 5,
		"scene": MAIN_SCENE,
		"punchers": 7,
		"shooters": 6,
		"mimes": 5,
		"kills": 32,
	},
	{
		"title": "LEVEL 33",
		"enemies": "7 Punch + 7 Shooters + 6 Mimes",
		"number": "33",
		"stage": 5,
		"scene": MAIN_SCENE,
		"punchers": 7,
		"shooters": 7,
		"mimes": 6,
		"kills": 34,
	},
	{
		"title": "LEVEL 34",
		"enemies": "8 Punch + 7 Shooters + 6 Mimes",
		"number": "34",
		"stage": 5,
		"scene": MAIN_SCENE,
		"punchers": 8,
		"shooters": 7,
		"mimes": 6,
		"kills": 36,
	},
	{
		"title": "LEVEL 35",
		"enemies": "Shooter Clown Boss + 2 Punch",
		"number": "35",
		"tag": "BOSS",
		"stage": 5,
		"scene": MAIN_SCENE,
		"boss": "shooter",
		"sides": {"punchers": 2, "shooters": 0},
		"punchers": 0,
		"shooters": 0,
		"mimes": 0,
		"kills": 1,
	},
	{
		"title": "LEVEL 36",
		"enemies": "7 Punch + 7 Shooters + 6 Mimes",
		"number": "36",
		"stage": 6,
		"scene": MAIN_SCENE,
		"punchers": 7,
		"shooters": 7,
		"mimes": 6,
		"kills": 30,
	},
	{
		"title": "LEVEL 37",
		"enemies": "8 Punch + 7 Shooters + 6 Mimes",
		"number": "37",
		"stage": 6,
		"scene": MAIN_SCENE,
		"punchers": 8,
		"shooters": 7,
		"mimes": 6,
		"kills": 32,
	},
	{
		"title": "LEVEL 38",
		"enemies": "8 Punch + 8 Shooters + 7 Mimes",
		"number": "38",
		"stage": 6,
		"scene": MAIN_SCENE,
		"punchers": 8,
		"shooters": 8,
		"mimes": 7,
		"kills": 34,
	},
	{
		"title": "LEVEL 39",
		"enemies": "9 Punch + 8 Shooters + 7 Mimes",
		"number": "39",
		"stage": 6,
		"scene": MAIN_SCENE,
		"punchers": 9,
		"shooters": 8,
		"mimes": 7,
		"kills": 36,
	},
	{
		"title": "LEVEL 40",
		"enemies": "9 Punch + 9 Shooters + 8 Mimes",
		"number": "40",
		"stage": 6,
		"scene": MAIN_SCENE,
		"punchers": 9,
		"shooters": 9,
		"mimes": 8,
		"kills": 38,
	},
	{
		"title": "LEVEL 41",
		"enemies": "10 Punch + 9 Shooters + 8 Mimes",
		"number": "41",
		"stage": 6,
		"scene": MAIN_SCENE,
		"punchers": 10,
		"shooters": 9,
		"mimes": 8,
		"kills": 40,
	},
	{
		"title": "LEVEL 42",
		"enemies": "Balloon Boss + 3 Punch + 2 Shooters",
		"number": "42",
		"tag": "BOSS",
		"stage": 6,
		"scene": MAIN_SCENE,
		"boss": "balloon",
		"sides": {"punchers": 3, "shooters": 2},
		"punchers": 0,
		"shooters": 0,
		"mimes": 0,
		"kills": 1,
	},
]

var index := 0

# Bosses beaten this session. Once a boss falls, its normal (unpromoted) version
# can be mixed into regular levels by game.gd.
var defeated_bosses: Array[String] = []

func record_boss_defeat(id: String) -> void:
	if id.is_empty() or defeated_bosses.has(id):
		return
	defeated_bosses.append(id)

func boss_defeated(id: String) -> bool:
	return defeated_bosses.has(id)

func defeated_bosses_copy() -> Array[String]:
	return defeated_bosses.duplicate()

func count() -> int:
	return LEVELS.size()

func has_level(level: int) -> bool:
	return level >= 0 and level < LEVELS.size()

func select(level: int) -> void:
	if LEVELS.is_empty():
		index = 0
		return
	index = clampi(level, 0, LEVELS.size() - 1)

func level_data(level: int) -> Dictionary:
	if LEVELS.is_empty():
		return {}
	return LEVELS[clampi(level, 0, LEVELS.size() - 1)]

func config() -> Dictionary:
	return level_data(index)

func combat_config() -> Dictionary:
	if int(config().get("kills", 0)) > 0:
		return config()
	var stage := stage_id(index)
	for i in LEVELS.size():
		var level: Dictionary = LEVELS[i]
		if int(level.get("kills", 0)) > 0 and int(level.get("stage", 1)) == stage:
			return level
	for level in LEVELS:
		if int(level.get("kills", 0)) > 0:
			return level
	return level_data(0)

func stage_id(level: int) -> int:
	return int(level_data(level).get("stage", 1))

func stage_ids() -> Array[int]:
	var ids: Array[int] = []
	for stage in STAGES:
		ids.append(int(stage))
	ids.sort()
	return ids

func stage_info(stage: int) -> Dictionary:
	return STAGES.get(stage, {})

func stage_title(stage: int) -> String:
	return String(stage_info(stage).get("title", "STAGE %d" % stage))

func stage_header(stage: int) -> String:
	var info := stage_info(stage)
	return "%s  •  %s" % [stage_title(stage), String(info.get("subtitle", ""))]

func stage_arena(stage: int) -> String:
	return String(stage_info(stage).get("arena", DEFAULT_ARENA))

func stage_levels(stage: int) -> Array[int]:
	var rows: Array[int] = []
	for i in LEVELS.size():
		if int(LEVELS[i].get("stage", 1)) == stage:
			rows.append(i)
	return rows

func stage_start(stage: int) -> int:
	var rows := stage_levels(stage)
	if rows.is_empty():
		return 0
	return rows[0]

func stage_end(stage: int) -> int:
	var rows := stage_levels(stage)
	if rows.is_empty():
		return LEVELS.size() - 1
	return rows[rows.size() - 1]

func is_stage_last(level: int) -> bool:
	return level >= stage_end(stage_id(level))

func stage_auto_advance(stage: int) -> bool:
	return bool(stage_info(stage).get("auto_advance", true))

func begin(stage: int) -> void:
	select(stage_start(stage))

func scene_path(level: int) -> String:
	return String(level_data(level).get("scene", MAIN_SCENE))

func arena_path(level: int) -> String:
	var override := String(level_data(level).get("arena", ""))
	if not override.is_empty():
		return override
	return stage_arena(stage_id(level))
