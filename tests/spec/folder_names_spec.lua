-- Pins folder_names.lua: which names folder-names.txt lists, read from the game's own files, and when the file is written.
-- The game's files are stand-ins with the fields the module reads, and so is the file system.

local FakeEngine = require("tests.helpers.fake_engine")

local FOLDER = "./../mods/MusicReplacer/audio"
local FILE = FOLDER .. "/folder-names.txt"

local MISSIONS = "scripts/settings/mission/mission_templates"
local ZONES = "scripts/settings/zones/zones"
local CIRCUMSTANCES = "scripts/settings/circumstance/circumstance_templates"
local HAVOC_CIRCUMSTANCES = "scripts/settings/circumstance/templates/havoc_circumstance_template"
local HAVOC_SETTINGS = "scripts/settings/havoc_settings"
local LIVE_EVENTS = "scripts/settings/live_event/live_events"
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
			more_hordes_01 = { wwise_state = "None", ui = { display_name = "loc_circumstance_more_hordes_title" } },
			rotten_armor = { wwise_state = "None", ui = { display_name = "loc_rotten" } },
			rotten_armor_gas = { wwise_state = "ventilation_purge_01", ui = { display_name = "loc_rotten_gas" } },
			mutator_havoc_enraged = { wwise_state = "None", ui = { display_name = "loc_enraged" } },
		},
		[HAVOC_CIRCUMSTANCES] = { mutator_havoc_enraged = {} },
		[HAVOC_SETTINGS] = { circumstances_per_theme = { toxic_gas = { "toxic_gas_01" } } },
		[LIVE_EVENTS] = {
			rotten_armor = { name = "loc_rotten_event" },
			stolen_rations = { name = "loc_rations_event" },
		},
		[BREEDS] = {
			chaos_spawn = { is_boss = true, display_name = "loc_spawn", tags = { monster = true } },
			renegade_wizard = { is_boss = true, display_name = "loc_wizard", tags = { monster = true, lord = true } },
			chaos_poxwalker = { display_name = "loc_poxwalker", tags = { horde = true } },
		},
		[OBJECTIVES] = {
			common = { objectives = {
				ambush = { music_wwise_state = "twins_event" }, captain = { music_wwise_state = "kill_mission" }, default = { music_wwise_state = "None" },
			} },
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
	loc_flash = "Shock Troop Gauntlet", loc_purge = "{#color(128,128,128)}Ventilation Purge{#reset()}", loc_gas = "Pox\nGas ",
	loc_circumstance_more_hordes_title = "Cirumstance More Hordes header",
	loc_rotten = "Rotten Armour", loc_rotten_gas = "Rotten Armour (Pox Gas)", loc_rotten_event = "The Rot", loc_rations_event = "Stolen Rations",
	loc_enraged = "Enraging Elites",
	loc_spawn = "Chaos Spawn", loc_wizard = "Rodin Karnak", loc_poxwalker = "Poxwalker", loc_crafting = "Shrine",
}

-- A file system that keeps whole files in `files`, by path, counts the writes, and refuses them while `read_only` is set.
local function new_file_system()
	local fs = { files = {}, writes = 0, read_only = false }

	fs.io = {
		open = function(path, mode)
			if mode == "r" then
				if fs.files[path] == nil then
					return nil, "no such file"
				end
				return {
					read = function() return fs.files[path] end,
					close = function() end,
				}
			end

			if fs.read_only then
				return nil, "access denied"
			end
			fs.files[path] = ""
			fs.writes = fs.writes + 1
			return {
				write = function(_, ...) fs.files[path] = fs.files[path] .. table.concat({ ... }) end,
				close = function() end,
			}
		end,
	}

	return fs
end

-- Launches the game once with the audio folder in `fs`, and returns the logged lines.
-- `change(files)`, if given, changes the game's files first, as a game update does.
local function launch(fs, change)
	local engine = FakeEngine.new({ lua = { io = fs.io } })
	rawset(Managers, "localization", {
		exists = function(_, text_id) return TEXTS[text_id] ~= nil end,
		localize = function(_, text_id) return TEXTS[text_id] end,
	})

	local files = game_files()
	if change then
		change(files)
	end
	local paths = {
		MISSIONS, ZONES, CIRCUMSTANCES, HAVOC_CIRCUMSTANCES, HAVOC_SETTINGS, LIVE_EVENTS, BREEDS, OBJECTIVES, CUTSCENES, VIEWS,
	}
	local loaded_before = {}
	for _, path in ipairs(paths) do
		loaded_before[path] = package.loaded[path]
		package.loaded[path] = files[path]
	end

	local lines = {}
	local FolderNames = engine:load("modules/songs/folder_names")
	local Context = engine:load("modules/situations/context")
	local function logger(line) lines[#lines + 1] = line end
	FolderNames.init(logger, FOLDER, { known = Context.folder_names(), meat_grinder_name = "Meat Grinder" })
	FolderNames.write()

	for _, path in ipairs(paths) do
		package.loaded[path] = loaded_before[path]
	end
	return lines
end

-- Returns the list that a first launch writes, and the logged lines, with the game's files changed by `change(files)` first.
local function list(change)
	local fs = new_file_system()
	local lines = launch(fs, change)
	return fs.files[FILE], lines
end

-- The rows of the section called `title`, below its heading and its notes, or nil when the list has no such section.
-- Two spaces stand between a name and its words here, however wide the list's column is.
local function section(text, title)
	local _, title_end = text:find("\n\n" .. title .. "\n", 1, true)
	if not title_end then
		return nil
	end
	local section_end = text:find("\n\n", title_end, true)
	local rows = {}
	for line in text:sub(title_end + 1, section_end):gmatch("[^\n]+") do
		if line:find("^ +[^ #]") then
			rows[#rows + 1] = line:gsub("([^ ])  +", "%1  ")
		end
	end
	return table.concat(rows, "\n")
end

describe("folder_names.lua", function()
	it("lists each mission under its area, with its folder name first", function()
		assert_equal(section(list(), "Missions"), table.concat({
			"  Chasm Terminus",
			"    cm_habs  Hab Dreyko",
			"  Psykhanium",
			"    psykhanium  Mortis Trials",
			"  The Torrent",
			"    spillway  Spillway",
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

	it("lists a circumstance's folder once, with only its main name, as plain text", function()
		assert_equal(section(list(), "Circumstances"), "  dawn_01\n  ventilation_purge_01  Ventilation Purge")
	end)

	it("lists the live events that a circumstance's code names, by the event's own name", function()
		assert_equal(section(list(), "Live events"), "  rotten_armor  The Rot")
	end)

	it("lists Havoc's own conditions and those of its themes", function()
		assert_equal(section(list(), "Havoc conditions"), "  mutator_havoc_enraged  Enraging Elites\n  toxic_gas_01  Pox Gas")
	end)

	it("lists at the end every other circumstance's code, without the Mourningstar's or an unfinished name", function()
		local text = list()

		assert_equal(section(text, "Other circumstances"), table.concat({
			"  exps_dawn",
			"  flash_mission_01  Shock Troop Gauntlet",
			"  live_event_gas  Pox Gas",
			"  more_hordes_01",
			"  rotten_armor_gas  Rotten Armour (Pox Gas)",
		}, "\n"))
		assert_equal(text:sub(-#"Rotten Armour (Pox Gas)\n"), "Rotten Armour (Pox Gas)\n")
	end)

	it("lists Havoc's conditions among the other circumstances when the game no longer has their file", function()
		local text = list(function(files) files[HAVOC_CIRCUMSTANCES] = nil end)

		assert_equal(section(text, "Havoc conditions"), nil)
		assert_equal(section(text, "Other circumstances"):find("  mutator_havoc_enraged  Enraging Elites\n", 1, true) ~= nil, true)
	end)

	it("lists the bosses, without a lord, whose fight is an event", function()
		assert_equal(section(list(), "boss\\ and boss_near\\"), "  chaos_spawn  Chaos Spawn")
	end)

	it("lists each kind of event with its missions, or (any mission) when the game gives it to every mission, without Mortis Trials' waves", function()
		local text = list()

		assert_equal(section(text, "event\\"), table.concat({
			"  high_intensity  While the event is intense",
			"  low_intensity  While the event is calmer",
			"  escape_event  Hab Dreyko, Spillway",
			"  hacking_event  Hab Dreyko",
			"  kill_mission  (any mission)",
			"  twins_event  (any mission)",
		}, "\n"))
	end)

	it("names only the mission an objective is named after, where two missions share their objectives", function()
		local fs = new_file_system()
		launch(fs, function(files)
			files[MISSIONS].km_enforcer = { mission_name = "loc_habs", zone_id = "transit", objectives = "km_enforcer" }
			files[MISSIONS].km_enforcer_twins = { mission_name = "loc_spillway", zone_id = "transit", objectives = "km_enforcer" }
			files[OBJECTIVES].km_enforcer = { objectives = {
				objective_km_enforcer_eliminate_target = { music_wwise_state = "kill_event" },
				objective_km_enforcer_twins_eliminate_twins = { music_wwise_state = "kill_event_2" },
				objective_shared = { music_wwise_state = "fortification_event" },
			} }
		end)
		local text = fs.files[FILE]

		assert_equal(text:match("\n  kill_event +([^\n]+)"), "Hab Dreyko")
		assert_equal(text:match("\n  kill_event_2 +([^\n]+)"), "Spillway")
		assert_equal(text:match("\n  fortification_event +([^\n]+)"), "Hab Dreyko, Spillway")
	end)

	it("lists the names inside Mortis Trials' and Expeditions' own situations", function()
		local text = list()

		assert_equal(section(text, "mortis_trials_wave\\"), table.concat({
			"  high_intensity  While the wave is intense",
			"  low_intensity  While the wave is calmer",
			"  horde_mode_wave  A wave",
		}, "\n"))
		assert_equal(section(text, "expedition_combat\\"), table.concat({
			"  high_combat  The highest fight level",
			"  low_combat  The lowest fight level",
			"  med_combat  The middle fight level",
		}, "\n"))
	end)

	it("keeps a long list of missions on one line", function()
		local text = list(function(files)
			for index = 1, 9 do
				files[MISSIONS]["mission_with_a_code_" .. index] = { zone_id = "transit", objectives = "spillway" }
			end
		end)

		assert_equal(section(text, "event\\"):match("  escape_event[^\n]+"), "  escape_event  Hab Dreyko, Spillway, mission_with_a_code_1, "
			.. "mission_with_a_code_2, mission_with_a_code_3, mission_with_a_code_4, mission_with_a_code_5, mission_with_a_code_6, "
			.. "mission_with_a_code_7, mission_with_a_code_8, mission_with_a_code_9")
	end)

	it("lists only the cutscenes that a mission uses and that play as cutscenes", function()
		assert_equal(section(list(), "cutscene\\"), table.concat({
			"  path_of_trust_01  The Path of Trust",
			"  traitor_captain_intro  Before the final fight with the Twins",
		}, "\n"))
	end)

	it("leaves out the cutscenes of a first visit to a vendor, which the game plays as videos", function()
		local text = list(function(files)
			files[MISSIONS].hub_ship.cinematics.hub_location_intro_barber = {}
			files[CUTSCENES].hub_location_intro_barber = { music = "cinematic" }
		end)

		assert_equal(text:find("hub_location_intro_barber", 1, true), nil)
	end)

	it("lists the menus by their kind, each with the mod's words instead of the game's label", function()
		assert_equal(section(list(), "menu\\"), table.concat({
			"  ingame_menu  Any menu below",
			"    system_view  The Esc Menu",
			"  vendor_menu  Any vendor below",
			"    crafting_view  The Shrine of the Omnissiah",
		}, "\n"))
	end)

	it("lists a menu and a cutscene without words when the mod has none for them", function()
		local text = list(function(files)
			files[VIEWS].a_view_that_another_mod_adds = { wwise_states = { options = "ingame_menu" } }
			files[MISSIONS].cm_habs.cinematics.new_cutscene = {}
			files[CUTSCENES].new_cutscene = { music = "cinematic" }
		end)

		assert_equal(text:find("\n    a_view_that_another_mod_adds\n    system_view +The Esc Menu\n") ~= nil, true)
		assert_equal(text:find("\n  new_cutscene\n", 1, true) ~= nil, true)
	end)

	it("lists the names the mod knows by itself, with words for each", function()
		local text = list()

		assert_equal(section(text, "Game modes"), "  expeditions  Expeditions\n  havoc  Havoc\n  mortis_trials  Mortis Trials")
		assert_equal(section(text, "horde\\"), "  high_intensity  While the horde is intense\n  low_intensity  While the horde is calmer")
		assert_equal(section(text, "character_select\\"), "  character_creation  While you create a character")
		assert_equal(section(text, "hub\\"), "  mission_ready  While your party is matchmaking")
		assert_equal(section(text, "victory\\"), "  game_score_win  The score screen after a win")
		assert_equal(section(text, "defeat\\"), "  game_score_lose  The score screen after a loss")
	end)

	it("puts the names for one folder first, and then those for every folder that plays in a mission", function()
		local titles = {}
		local previous_line = nil
		for line in list():gmatch("([^\n]*)\n") do
			if previous_line == "" and line:find("^[^%s#]") then
				titles[#titles + 1] = line
			end
			previous_line = line
		end

		assert_deep_equal(titles, {
			"NAMES FOR ONE FOLDER",
			"boss\\ and boss_near\\", "event\\", "character_select\\", "hub\\", "horde\\", "victory\\", "defeat\\",
			"mortis_trials_wave\\", "expedition_combat\\", "cutscene\\", "menu\\",
			"NAMES FOR ANY FOLDER THAT PLAYS IN A MISSION",
			"Game modes", "Missions", "Circumstances", "Live events", "Havoc conditions", "Other circumstances",
		})
	end)

	it("starts the words in one column all through the list, set by its longest name", function()
		local text = list(function(files)
			files[CIRCUMSTANCES].a_circumstance_with_a_very_long_code = { ui = { display_name = "loc_gas" } }
		end)

		local column = #"  a_circumstance_with_a_very_long_code" + 3
		for line in text:gmatch("[^\n]+") do
			local start = line:match("^ +[%w_]+  +()[^ ]")
			if start then
				assert_equal(start, column, line)
			end
		end
		assert_equal(text:find("\n  a_circumstance_with_a_very_long_code  Pox Gas\n", 1, true) ~= nil, true)
	end)

	it("sets a section's notes in under its heading, marked so that none looks like a folder", function()
		assert_equal(list():find("\n\nevent\\\n  # Beside a kind of event are the missions that have one.\n  high_intensity ", 1, true) ~= nil, true)
	end)

	it("names the situations that hold no mission's names", function()
		local title = "NAMES FOR ANY FOLDER THAT PLAYS IN A MISSION"
		local note = "These work inside every situation's folder but menu, title_screen, character_select, hub, loading, and cutscene."

		assert_equal(list():find("\n" .. title .. "\n" .. string.rep("=", #title) .. "\n" .. note .. "\n\n", 1, true) ~= nil, true)
	end)

	it("leaves out a section whose file is gone, logs it, and keeps the others", function()
		local text, lines = list(function(files) files[BREEDS] = nil end)

		assert_equal(section(text, "boss\\ and boss_near\\"), nil)
		assert_equal(section(text, "cutscene\\") ~= nil, true)
		assert_equal(#lines, 2)
		assert_equal(lines[1]:find("[folder names] left out Bosses: ", 1, true), 1)
	end)

	it("leaves out only the names whose file has changed its shape, and keeps the others for the same folder", function()
		local text, lines = list(function(files) files[OBJECTIVES].cm_habs = {} end)

		assert_equal(section(text, "event\\"), "  high_intensity  While the event is intense\n  low_intensity  While the event is calmer")
		assert_equal(section(text, "Missions") ~= nil, true)
		assert_equal(lines[1]:find("[folder names] left out Event kinds: ", 1, true), 1)
	end)

	it("leaves out a section whose names are no longer text", function()
		local text, lines = list(function(files) files[MISSIONS].spillway.zone_id = 7 end)

		assert_equal(section(text, "Missions"), nil)
		assert_equal(section(text, "event\\") ~= nil, true)
		assert_equal(lines[1]:find("[folder names] left out Missions: ", 1, true), 1)
	end)

	it("writes the file at the first launch, and not again while the list stays the same", function()
		local fs = new_file_system()

		assert_deep_equal(launch(fs), { "[folder names] wrote folder-names.txt" })
		assert_deep_equal(launch(fs), {})
		assert_equal(fs.writes, 1)
	end)

	it("writes the file again after a game update adds a name", function()
		local fs = new_file_system()
		launch(fs)
		launch(fs, function(files) files[BREEDS].new_boss = { is_boss = true, tags = {} } end)

		assert_equal(fs.writes, 2)
		assert_equal(section(fs.files[FILE], "boss\\ and boss_near\\"), "  chaos_spawn  Chaos Spawn\n  new_boss")
	end)

	it("writes the file again after a player changed or deleted it", function()
		local fs = new_file_system()
		launch(fs)
		local text = fs.files[FILE]

		fs.files[FILE] = text .. "my own line\n"
		launch(fs)
		assert_equal(fs.files[FILE], text)

		fs.files[FILE] = nil
		launch(fs)
		assert_equal(fs.files[FILE], text)
	end)

	it("logs why the file could not be written, and leaves it as it is", function()
		local fs = new_file_system()
		fs.files[FILE] = "an older list"
		fs.read_only = true

		assert_deep_equal(launch(fs), { "[folder names] could not write folder-names.txt: access denied" })
		assert_equal(fs.files[FILE], "an older list")
	end)
end)
