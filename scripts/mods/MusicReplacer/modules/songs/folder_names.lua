-- Lists every name an override folder can have in folder-names.txt in the audio folder, for players to look the names up.
-- The names are read from the game's own files, so a game update's names are listed without a new version.
-- Each line has the folder name first and the name a player sees second, since folder names line up in every language.
-- Each section reads its own files, so one that a game update has changed leaves out only that section.

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")
local Circumstances = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/circumstances")

local FolderNames = {}

local _io = Mods and Mods.lua and Mods.lua.io

local FILE_NAME = "folder-names.txt"
local HEADER = [[
# Every name an override folder can have, as the game has them now. Where the game shows a name for it, that name is beside it.
# This page explains the names: https://github.com/Lempki/darktide-music-replacer/blob/main/docs/override-folders.md
#
# Make a folder with one of these names inside a situation's folder, such as explore\spillway.
# Join names with + to combine them, such as boss\chaos_spawn+havoc.
# Music Replacer brings this file up to date at every launch, so changes made here are lost.
# You can delete it at any time, and the next launch writes it again.]]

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

-- The game adds this group's objectives to every mission's own.
local SHARED_OBJECTIVES = "common"
-- What stands for that group beside an event kind, in brackets so it does not look like a mission's name.
local SHARED_MARK = "(shared)"
-- What an objective's name starts with, before the code of its mission.
local OBJECTIVE_PREFIX = "objective_"

-- The situations of one game mode, whose names stand in that mode's section and not among the other moments.
local MORTIS_TRIALS_SITUATION = "mortis_trials_wave"
local EXPEDITIONS_SITUATION = "expedition_combat"

-- The game's texts for these are unfinished, such as "Cirumstance More Hordes header", so they count as missing.
local UNFINISHED_TEXTS = {
	loc_circumstance_more_hordes_title = true,
	loc_circumstance_more_monsters_title = true,
	loc_circumstance_more_specials_title = true,
	loc_circumstance_more_witches_title = true,
}

-- The circumstance of a mission without one, and what the codes of the Mourningstar's own start with, where no circumstance's folder plays.
local NO_CIRCUMSTANCE = "default"
local HUB_CODE_PREFIX = "hub_"

local log = function() end -- It does nothing unless FolderNames.init is given a real logger.
local file_path_on_disk = nil
local known = nil -- The names and rules context.lua gives, as Context.folder_names() returns them.
local meat_grinder_name = nil

-- ###########################################################################
-- Reading the game
-- ###########################################################################

-- The game's text for `text_id` in the player's language, as one plain line, or nil when the game has none.
-- Some texts hold codes for how the game shows them, such as {#color(128,128,128)} and {#reset()}.
local function game_text(text_id)
	local localization = Managers.localization
	if not text_id or UNFINISHED_TEXTS[text_id] or not localization:exists(text_id) then
		return nil
	end
	local text = localization:localize(text_id):gsub("{#.-}", ""):gsub("%s+", " ")
	return text:match("^ ?(.-) ?$")
end

local function is_none(state)
	return state == nil or state:lower() == "none"
end

-- The hub's missions play the hub's situation, where no mission name applies.
local function is_hub(mission)
	return mission.is_hub or mission.wwise_state == "hub"
end

-- The game gives the Meat Grinder the name of Basic Training, so it goes by the mod's own name for it.
local function mission_title(code, mission)
	if code == known.meat_grinder_mission then
		return meat_grinder_name
	end
	return game_text(mission.mission_name)
end

-- ###########################################################################
-- Groups of rows
-- ###########################################################################

-- A section's rows, each { folder, name }, by the heading they stand under. The heading "" stands for none.
local function add_row(groups, heading, folder, name)
	groups[heading] = groups[heading] or {}
	local rows = groups[heading]
	rows[#rows + 1] = { folder = folder, name = name or "" }
end

local function sorted_keys(set)
	local keys = {}
	for key in pairs(set) do
		keys[#keys + 1] = key
	end
	table.sort(keys)
	return keys
end

local function sort_by_folder(first, second)
	if first.folder ~= second.folder then
		return first.folder < second.folder
	end
	return first.name < second.name
end

-- The folders of the situations that no mission name applies in, as a readable list.
local function folders_without_missions()
	local ids = {}
	for _, context in ipairs(Contexts.list) do
		if context.mission_overrides == false then
			ids[#ids + 1] = context.id
		end
	end
	return table.concat(ids, ", ", 1, #ids - 1) .. ", and " .. ids[#ids]
end

-- ###########################################################################
-- The sections
-- ###########################################################################

local function mode_groups()
	local groups = {}
	for _, mode in ipairs(known.modes) do
		add_row(groups, "", mode)
	end
	return groups
end

local function mission_groups()
	local zones = require(ZONES)
	local groups = {}
	for code, mission in pairs(require(MISSIONS)) do
		if not is_hub(mission) then
			local zone = zones[mission.zone_id]
			add_row(groups, zone and game_text(zone.name) or mission.zone_id, code, mission_title(code, mission))
		end
	end
	return groups
end

-- The name a player sees for `circumstance`, one of the game's templates, or nil when it has none.
local function circumstance_title(circumstance)
	return circumstance and circumstance.ui and game_text(circumstance.ui.display_name)
end

-- Many circumstances share one name in the game's music, which is a folder's name for all of them.
-- That name is also the code of one of them, whose title stands for them all, since most others only add a condition to it.
local function circumstance_groups()
	local circumstances = require(CIRCUMSTANCES)
	local states = {}
	for _, circumstance in pairs(circumstances) do
		local state = Circumstances.music_name(circumstance)
		if state then
			states[state] = true
		end
	end

	local groups = {}
	for state in pairs(states) do
		add_row(groups, "", state, circumstance_title(circumstances[state]))
	end
	return groups
end

-- Only the live events that some circumstance's code tells apart have a folder.
local function live_event_groups()
	local circumstances = require(CIRCUMSTANCES)
	local event_ids = {}
	for code in pairs(circumstances) do
		local event_id = Circumstances.live_event_of(code, circumstances)
		if event_id then
			event_ids[event_id] = true
		end
	end

	local live_events = require(LIVE_EVENTS)
	local groups = {}
	for event_id in pairs(event_ids) do
		add_row(groups, "", event_id, game_text(live_events[event_id].name))
	end
	return groups
end

-- The game keeps most of Havoc's conditions in a file of their own, and adds an ordinary circumstance to the runs with a theme.
local function havoc_groups()
	local circumstances = require(CIRCUMSTANCES)
	local codes = {}
	for code in pairs(require(HAVOC_CIRCUMSTANCES)) do
		codes[code] = true
	end
	for _, theme_codes in pairs(require(HAVOC_SETTINGS).circumstances_per_theme) do
		for _, code in ipairs(theme_codes) do
			codes[code] = true
		end
	end

	local groups = {}
	for code in pairs(codes) do
		add_row(groups, "", code, circumstance_title(circumstances[code]))
	end
	return groups
end

-- The circumstances' codes that no other section has, of which `listed` is the set.
local function other_circumstance_groups(listed)
	local groups = {}
	for code, circumstance in pairs(require(CIRCUMSTANCES)) do
		local is_hub_code = code:sub(1, #HUB_CODE_PREFIX) == HUB_CODE_PREFIX
		if code ~= NO_CIRCUMSTANCE and not is_hub_code and not listed[code] then
			add_row(groups, "", code, circumstance_title(circumstance))
		end
	end
	return groups
end

-- A boss the game tags as a lord counts for neither boss situation, so no folder is named after it.
local function boss_groups()
	local groups = {}
	for code, breed in pairs(require(BREEDS)) do
		if breed.is_boss and not breed.tags.lord then
			add_row(groups, "", code, game_text(breed.display_name))
		end
	end
	return groups
end

-- The missions by the group of objectives they use, each group with its missions' titles by their codes.
local function missions_by_objectives()
	local missions = { [SHARED_OBJECTIVES] = { [SHARED_OBJECTIVES] = SHARED_MARK } }
	for code, mission in pairs(require(MISSIONS)) do
		if mission.objectives and not is_hub(mission) then
			missions[mission.objectives] = missions[mission.objectives] or {}
			missions[mission.objectives][code] = mission_title(code, mission) or code
		end
	end
	return missions
end

-- Those of `titles`, the titles by code of the missions that share a group, that have the event of the objective `objective_name`.
-- Two missions can share a group, as The Orthus Offensive and Magistrati Oubliette do.
-- An objective with an event kind then holds the code of the mission its event is in.
-- This holds only for events, since The Orthus Offensive also uses ordinary objectives named after the Oubliette.
-- The longest code counts, since one mission's code can start with another's.
-- An objective named after none of the missions counts for all of them.
local function titles_with_event(titles, objective_name)
	local owner = nil
	for code in pairs(titles) do
		local start = OBJECTIVE_PREFIX .. code .. "_"
		if objective_name:sub(1, #start) == start and (not owner or #code > #owner) then
			owner = code
		end
	end
	return owner and { [owner] = titles[owner] } or titles
end

-- The groups of objectives that Mortis Trials uses, as a set.
local function wave_objectives()
	local names = {}
	for _, mission in pairs(require(MISSIONS)) do
		if known.template_modes[mission.game_mode_name] == "mortis_trials" then
			names[mission.objectives] = true
		end
	end
	return names
end

-- Each kind of event with the missions whose objectives have it. Mortis Trials' kinds are its waves, which mortis_trials_groups() lists.
local function event_groups()
	local missions = missions_by_objectives()
	local is_wave = wave_objectives()
	local titles_by_kind = {}
	for group_name, group in pairs(require(OBJECTIVES)) do
		for objective_name, objective in pairs(group.objectives) do
			local kind = objective.music_wwise_state
			if not is_none(kind) and not is_wave[group_name] then
				titles_by_kind[kind] = titles_by_kind[kind] or {}
				for _, title in pairs(titles_with_event(missions[group_name] or {}, objective_name)) do
					titles_by_kind[kind][title] = true
				end
			end
		end
	end

	local groups = {}
	for kind, titles in pairs(titles_by_kind) do
		-- The mark goes last, after the missions that have an objective of their own.
		local is_shared = titles[SHARED_MARK]
		titles[SHARED_MARK] = nil
		local names = sorted_keys(titles)
		if is_shared then
			names[#names + 1] = SHARED_MARK
		end
		add_row(groups, "", kind, table.concat(names, ", "))
	end
	return groups
end

-- Adds the names the mod knows for the moments of `situation`.
local function add_moments(groups, heading, situation)
	for name in pairs(known.moments[situation]) do
		add_row(groups, heading, name)
	end
end

local function mortis_trials_groups()
	local objectives = require(OBJECTIVES)
	local kinds = {}
	for group_name in pairs(wave_objectives()) do
		for _, objective in pairs(objectives[group_name].objectives) do
			if not is_none(objective.music_wwise_state) then
				kinds[objective.music_wwise_state] = true
			end
		end
	end

	local groups = {}
	for kind in pairs(kinds) do
		add_row(groups, "", kind)
	end
	add_moments(groups, "", MORTIS_TRIALS_SITUATION)
	return groups
end

local function expeditions_groups()
	local groups = {}
	add_moments(groups, "", EXPEDITIONS_SITUATION)
	return groups
end

local function moment_groups()
	local groups = {}
	for situation in pairs(known.moments) do
		if situation ~= MORTIS_TRIALS_SITUATION and situation ~= EXPEDITIONS_SITUATION then
			add_moments(groups, "Inside " .. situation, situation)
		end
	end
	return groups
end

-- The game keeps cutscenes that no mission uses, so only those a mission lists count.
local function cutscene_groups()
	local cutscenes = require(CUTSCENES)
	local names = {}
	for _, mission in pairs(require(MISSIONS)) do
		for name in pairs(mission.cinematics or {}) do
			if cutscenes[name] and known.cutscene_states[cutscenes[name].music] then
				names[name] = true
			end
		end
	end

	local groups = {}
	for name in pairs(names) do
		add_row(groups, "", name)
	end
	return groups
end

-- The game's own labels for its views are left out, since some are missing and some are another view's.
-- DMF adds other mods' views to the game's own list, and context.lua finds an open one there too, so they are listed as well.
local function menu_groups()
	local groups = {}
	for view_name, view in pairs(require(VIEWS)) do
		local kind = view.wwise_states and view.wwise_states.options
		if not is_none(kind) then
			add_row(groups, kind, view_name)
		end
	end
	return groups
end

-- The sections in order. Each one's `groups` gets the names that the sections before it list, as a set.
local function sections()
	local in_missions = "Inside any situation's folder but " .. folders_without_missions() .. "."
	return {
		{ title = "Game modes", note = in_missions, groups = mode_groups },
		{ title = "Missions", note = in_missions, groups = mission_groups },
		{
			title = "Circumstances",
			note = "The circumstance is the condition that the Mission Terminal or Dukane's Havoc Terminal shows for a mission.\n"
				.. "The page above explains which circumstances share a folder.\n"
				.. in_missions,
			groups = circumstance_groups,
		},
		{
			title = "Live events",
			note = "Each folder plays in every mission of its event, whatever the circumstance.\n" .. in_missions,
			groups = live_event_groups,
		},
		{
			title = "Havoc conditions",
			note = "A Havoc run has several of these at once. When more than one has a folder, the one that the game lists first plays.\n" .. in_missions,
			groups = havoc_groups,
		},
		{
			title = "Bosses",
			note = "Inside boss and boss_near. Captains, the Karnak Twins, and Daemonhosts count only with their settings in Boss Music on.",
			groups = boss_groups,
		},
		{
			title = "Event kinds",
			note = "Inside event, with the missions that have an objective of each kind.\n"
				.. SHARED_MARK .. " means that the game gives such an objective to every mission, whether or not the mission uses it.",
			groups = event_groups,
		},
		{
			title = "Mortis Trials",
			note = "Inside mortis_trials_wave, which plays during a wave or an objective round, through to the final win.\n"
				.. "Between waves, mortis_trials_break plays.",
			groups = mortis_trials_groups,
		},
		{
			title = "Expeditions",
			note = "Inside expedition_combat, which plays during a fight.\n"
				.. "The safe room and the extraction have folders of their own, expedition_safe_room and expedition_extraction.",
			groups = expeditions_groups,
		},
		{ title = "Other moments", note = "Inside the folder each heading names.", groups = moment_groups },
		{ title = "Cutscenes", note = "Inside cutscene.", groups = cutscene_groups },
		{
			title = "Menus",
			note = "Inside menu. Each heading is a kind of menu, and a folder name too. So is the name of any situation a menu opens over, such as hub.\n"
				.. "The menus that your other mods add are listed too.",
			groups = menu_groups,
		},
		{
			title = "Other circumstances",
			note = "Each folder plays only with that one circumstance.\n" .. in_missions,
			groups = other_circumstance_groups,
		},
	}
end

-- ###########################################################################
-- The list as text
-- ###########################################################################

-- The lines of `groups`, with the names in one column all through the section.
local function section_lines(groups)
	local width = 0
	for _, rows in pairs(groups) do
		for _, row in ipairs(rows) do
			width = math.max(width, #row.folder)
		end
	end

	local lines = {}
	for _, heading in ipairs(sorted_keys(groups)) do
		local indent = "  "
		if heading ~= "" then
			lines[#lines + 1] = indent .. heading
			indent = "    "
		end

		local rows = groups[heading]
		table.sort(rows, sort_by_folder)
		for _, row in ipairs(rows) do
			local padding = row.name ~= "" and string.rep(" ", width - #row.folder + 2) or ""
			lines[#lines + 1] = indent .. row.folder .. padding .. row.name
		end
	end
	return lines
end

-- The whole list. A section whose files the game no longer has, or has changed, is left out and logged.
local function list_text()
	local lines = { HEADER }
	local listed = {}
	for _, section in ipairs(sections()) do
		local ok, groups, section_text = pcall(function()
			local groups = section.groups(listed)
			return groups, table.concat(section_lines(groups), "\n")
		end)
		if ok then
			local underline = string.rep("=", #section.title)
			lines[#lines + 1] = table.concat({ "", section.title, underline, section.note, "", section_text }, "\n")
			for _, rows in pairs(groups) do
				for _, row in ipairs(rows) do
					listed[row.folder] = true
				end
			end
		else
			log(string.format("[folder names] left out %s: %s", section.title, tostring(groups)))
		end
	end
	return table.concat(lines, "\n") .. "\n"
end

-- What the file holds now, or nil when there is none.
local function written_text()
	local file = _io.open(file_path_on_disk, "r")
	if not file then
		return nil
	end
	local text = file:read("*a")
	file:close()
	return text
end

-- ###########################################################################
-- Public API
-- ###########################################################################

-- `folder` is where the file goes, the audio folder.
-- `options.known` is what Context.folder_names() returns, and `options.meat_grinder_name` the mod's name for the Meat Grinder.
function FolderNames.init(logger, folder, options)
	log = logger or log
	file_path_on_disk = folder and (folder .. "/" .. FILE_NAME)
	known = options.known
	meat_grinder_name = options.meat_grinder_name
end

-- Writes the list to the file when it differs from what the file holds, such as after a game update or in another language.
-- The game's texts have to be loaded, as they are once every mod has loaded.
function FolderNames.write()
	if not (_io and file_path_on_disk) then
		return
	end

	local text = list_text()
	if text == written_text() then
		return
	end

	local file, err = _io.open(file_path_on_disk, "w")
	if not file then
		log(string.format("[folder names] could not write %s: %s", FILE_NAME, tostring(err)))
		return
	end
	file:write(text)
	file:close()
	log(string.format("[folder names] wrote %s", FILE_NAME))
end

return FolderNames
