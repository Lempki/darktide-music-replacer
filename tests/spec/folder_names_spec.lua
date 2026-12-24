-- Pins folder_names.lua: which names the list holds, read from the game's own files, and what happens when one of those files is gone.
-- The game's files are stand-ins with the fields the module reads.

local FakeEngine = require("tests.helpers.fake_engine")

local MISSIONS = "scripts/settings/mission/mission_templates"
local ZONES = "scripts/settings/zones/zones"
local CIRCUMSTANCES = "scripts/settings/circumstance/circumstance_templates"
local BREEDS = "scripts/settings/breed/breeds"
local OBJECTIVES = "scripts/settings/mission_objective/mission_objective_templates"
local CUTSCENES = "scripts/settings/cinematic_scene/cinematic_scene_templates"
local VIEWS = "scripts/ui/views/views"

local function game_files()
	return {
		[MISSIONS] = {
			cm_habs = {
				mission_name = "loc_habs", zone_id = "transit", objectives = "cm_habs",
				cinematics = { intro_abc = {}, traitor_captain_intro = {} },
			},
			spillway = { mission_name = "loc_spillway", zone_id = "depths", objectives = "spillway" },
			psykhanium = { mission_name = "loc_mortis", zone_id = "horde", objectives = "psykhanium", game_mode_name = "survival" },
			tg_shooting_range = { mission_name = "loc_training", zone_id = "training", objectives = "training" },
			hub_ship = { mission_name = "loc_hub", zone_id = "hub", is_hub = true, cinematics = { path_of_trust_01 = {} } },
			om_hub_01 = { mission_name = "loc_hub", zone_id = "hub", wwise_state = "hub" },
		},
		[ZONES] = {
			transit = { name = "loc_transit" },
			depths = { name = "loc_depths" },
			horde = { name = "loc_horde" },
			training = { name = "loc_no_such_text" },
		},
		[CIRCUMSTANCES] = {
			default = { wwise_state = "None" },
			hub_skulls = { wwise_state = "none" },
			flash_mission_01 = { ui = { display_name = "loc_flash" } },
			ventilation_purge_01 = { wwise_state = "ventilation_purge_01", ui = { display_name = "loc_purge" } },
			toxic_gas_01 = { wwise_state = "ventilation_purge_01", ui = { display_name = "loc_gas" } },
			live_event_gas = { wwise_state = "ventilation_purge_01", ui = { display_name = "loc_gas" } },
			exps_dawn = { wwise_state = "dawn_01" },
		},
		[BREEDS] = {
			chaos_spawn = { is_boss = true, display_name = "loc_spawn", tags = { monster = true } },
			renegade_wizard = { is_boss = true, display_name = "loc_wizard", tags = { monster = true, lord = true } },
			chaos_poxwalker = { display_name = "loc_poxwalker", tags = { horde = true } },
		},
		[OBJECTIVES] = {
			common = { objectives = { ambush = { music_wwise_state = "twins_event" }, default = { music_wwise_state = "None" } } },
			cm_habs = { objectives = {
				hack = { music_wwise_state = "hacking_event" },
				leave = { music_wwise_state = "escape_event" },
				twins = { music_wwise_state = "twins_event" },
			} },
			spillway = { objectives = { leave = { music_wwise_state = "escape_event" }, walk = {} } },
			psykhanium = { objectives = { wave = { music_wwise_state = "horde_mode_wave" } } },
		},
		[CUTSCENES] = {
			intro_abc = { music = "mission_intro" },
			traitor_captain_intro = { music = "cinematic" },
			path_of_trust_01 = { music = "cinematic_pot" },
			cutscene_6 = { music = "cinematic" },
		},
		[VIEWS] = {
			crafting_view = { display_name = "loc_crafting", wwise_states = { options = "vendor_menu" } },
			system_view = { wwise_states = { options = "ingame_menu" } },
			title_view = { wwise_states = { music_game_state = "title" } },
			lobby_view = {},
		},
	}
end

local TEXTS = {
	loc_habs = "Hab Dreyko", loc_spillway = "Spillway", loc_mortis = "Mortis Trials", loc_training = "Basic Training", loc_hub = "The Mourningstar",
	loc_transit = "Chasm Terminus", loc_depths = "The Torrent", loc_horde = "Psykhanium",
	loc_flash = "Shock Troop Gauntlet", loc_purge = "Ventilation Purge", loc_gas = "Pox\nGas",
	loc_spawn = "Chaos Spawn", loc_wizard = "Rodin Karnak", loc_poxwalker = "Poxwalker", loc_crafting = "Shrine",
}

-- Returns the list's text and the logged lines, with the game's files changed by `change(files)` first.
local function list(change)
	local engine = FakeEngine.new()
	rawset(Managers, "localization", {
		exists = function(_, text_id) return TEXTS[text_id] ~= nil end,
		localize = function(_, text_id) return TEXTS[text_id] end,
	})

	local files = game_files()
	if change then
		change(files)
	end
	local paths = { MISSIONS, ZONES, CIRCUMSTANCES, BREEDS, OBJECTIVES, CUTSCENES, VIEWS }
	local loaded_before = {}
	for _, path in ipairs(paths) do
		loaded_before[path] = package.loaded[path]
		package.loaded[path] = files[path]
	end

	local lines = {}
	local FolderNames = engine:load("modules/songs/folder_names")
	local Context = engine:load("modules/situations/context")
	FolderNames.init(function(line) lines[#lines + 1] = line end, { known = Context.folder_names(), meat_grinder_name = "Meat Grinder" })
	local text = FolderNames.text()

	for _, path in ipairs(paths) do
		package.loaded[path] = loaded_before[path]
	end
	return text, lines
end

-- The rows of the section called `title`, below its note, or nil when the list has no such section.
local function section(text, title)
	local _, title_end = text:find("\n\n" .. title .. "\n", 1, true)
	if not title_end then
		return nil
	end
	local _, note_end = text:find("\n\n", title_end, true)
	local section_end = text:find("\n\n", note_end + 1, true)
	return (text:sub(note_end + 1, section_end and section_end - 1):gsub("\n$", ""))
end

describe("folder_names.lua", function()
	it("lists each mission under its area, with its folder name first", function()
		assert_equal(section(list(), "Missions"), table.concat({
			"  Chasm Terminus",
			"    cm_habs            Hab Dreyko",
			"  Psykhanium",
			"    psykhanium         Mortis Trials",
			"  The Torrent",
			"    spillway           Spillway",
			"  training",
			"    tg_shooting_range  Meat Grinder",
		}, "\n"))
	end)

	it("lists a mission that a game update adds", function()
		local text = list(function(files)
			files[MISSIONS].new_mission = { mission_name = "loc_no_such_text", zone_id = "new_zone" }
		end)

		assert_equal(section(text, "Missions"):find("  new_zone\n    new_mission\n", 1, true) ~= nil, true)
	end)

	it("lists every in-game name of a circumstance's folder once, and a folder with none alone", function()
		assert_equal(section(list(), "Circumstances"), table.concat({
			"  dawn_01",
			"  ventilation_purge_01  Pox Gas",
			"  ventilation_purge_01  Ventilation Purge",
		}, "\n"))
	end)

	it("lists the bosses, without a lord, whose fight is an event", function()
		assert_equal(section(list(), "Bosses"), "  chaos_spawn  Chaos Spawn")
	end)

	it("lists each kind of event with its missions, and Mortis Trials' waves on their own", function()
		local text = list()

		assert_equal(section(text, "Event kinds"), table.concat({
			"  escape_event   Hab Dreyko, Spillway",
			"  hacking_event  Hab Dreyko",
			"  twins_event    any mission",
		}, "\n"))
		assert_equal(section(text, "Mortis Trials waves"), "  horde_mode_wave")
	end)

	it("lists only the cutscenes that a mission uses and that play as cutscenes", function()
		assert_equal(section(list(), "Cutscenes"), "  path_of_trust_01\n  traitor_captain_intro")
	end)

	it("lists the menus by their kind, without the game's labels for them", function()
		assert_equal(section(list(), "Menus"), "  ingame_menu\n    system_view\n  vendor_menu\n    crafting_view")
	end)

	it("lists the names the mod knows by itself", function()
		local text = list()

		assert_equal(section(text, "Game modes"), "  expeditions\n  havoc\n  mortis_trials")
		assert_equal(section(text, "Other moments"), table.concat({
			"  Inside character_select",
			"    character_creation",
			"  Inside defeat",
			"    game_score_lose",
			"  Inside event",
			"    high_intensity",
			"    low_intensity",
			"  Inside expedition_combat",
			"    high_combat",
			"    low_combat",
			"    med_combat",
			"  Inside horde",
			"    high_intensity",
			"    low_intensity",
			"  Inside hub",
			"    mission_ready",
			"  Inside mortis_trials_wave",
			"    high_intensity",
			"    low_intensity",
			"  Inside victory",
			"    game_score_win",
		}, "\n"))
	end)

	it("names the situations that hold no mission's names", function()
		local note = "Inside any situation's folder but menu, title_screen, character_select, hub, loading, and cutscene."

		assert_equal(list():find("\n\nMissions\n" .. note .. "\n\n", 1, true) ~= nil, true)
	end)

	it("leaves out a section whose file is gone, logs it, and keeps the others", function()
		local text, lines = list(function(files) files[BREEDS] = nil end)

		assert_equal(section(text, "Bosses"), nil)
		assert_equal(section(text, "Cutscenes") ~= nil, true)
		assert_equal(#lines, 1)
		assert_equal(lines[1]:find("[folder names] left out Bosses: ", 1, true), 1)
	end)

	it("leaves out a section whose file has changed its shape", function()
		local text, lines = list(function(files) files[OBJECTIVES].cm_habs = {} end)

		assert_equal(section(text, "Event kinds"), nil)
		assert_equal(section(text, "Missions") ~= nil, true)
		assert_equal(#lines, 1)
	end)

	it("reads the same every time, so an unchanged list is never written again", function()
		assert_equal(list(), (list()))
	end)
end)
