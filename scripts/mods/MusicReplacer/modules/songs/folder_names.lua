-- Lists every name an override folder can have in folder-names.txt in the audio folder, for players to look the names up.
-- The names are read from the game's own files, so a game update's names are listed without a new version.
-- Each line has the folder name first and the name a player sees second, since folder names line up in every language.
-- A name that the game shows no text for has the mod's own words beside it, from folder_words.lua.
-- Each group of names reads its own files, so a file that a game update has changed leaves out only those names.

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")
local Circumstances = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/circumstances")
local FolderWords = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/folder_words")

local FolderNames = {}

local _io = Mods and Mods.lua and Mods.lua.io

local FILE_NAME = "folder-names.txt"
local HEADER = [[
# Music Replacer's list of every name an override folder can have, as the game has them now. Most have what they stand for beside them.
# The mod brings this file up to date at every launch, so changes made here are lost.
# You can delete this file at any time. The next launch writes it again.
#
# To use a name, make a folder with it inside a folder that can hold it, such as boss\chaos_spawn.
# Join names with + to combine them, such as boss\chaos_spawn+havoc.
# This page explains the names: https://github.com/Lempki/darktide-music-replacer/blob/main/docs/override-folders.md]]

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
local ANY_MISSION = "(any mission)"
-- What an objective's name starts with, before the code of its mission.
local OBJECTIVE_PREFIX = "objective_"

-- The situations whose names come from both the mod and the game's files.
local EVENT_SITUATION = "event"
local MORTIS_TRIALS_SITUATION = "mortis_trials_wave"

-- What the cutscenes of a first visit to a vendor start with.
-- The game plays a video there instead, which has no name, so a folder named after one of them never plays.
local FIRST_VISIT_PREFIX = "hub_location_intro_"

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

-- A section's rows, each { folder, words }, by the heading they stand under. The heading "" stands for none.
-- `words` is what stands beside the folder's name, such as the name a player sees, and is empty when there is nothing to say.
local function add_row(groups, heading, folder, words)
	groups[heading] = groups[heading] or {}
	local rows = groups[heading]
	rows[#rows + 1] = { folder = folder, words = words or "" }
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
	return first.words < second.words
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
		add_row(groups, "", mode, FolderWords.modes[mode])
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
	local missions = { [SHARED_OBJECTIVES] = { [SHARED_OBJECTIVES] = ANY_MISSION } }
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

-- Each kind of event with the missions whose objectives have it. Mortis Trials' kinds are its waves, which wave_groups() lists.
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
		-- A mission with an objective of its own is one of any, so its name beside the mark would only raise questions.
		local missions_text = titles[ANY_MISSION] and ANY_MISSION or table.concat(sorted_keys(titles), ", ")
		add_row(groups, "", kind, missions_text)
	end
	return groups
end

-- The names the mod knows for the moments of `situation`, as a source of a section.
local function moment_source(situation)
	return {
		label = situation,
		groups = function()
			local groups = {}
			for name in pairs(known.moments[situation]) do
				add_row(groups, "", name, FolderWords[situation] and FolderWords[situation][name])
			end
			return groups
		end,
	}
end

-- The kinds of Mortis Trials' waves.
local function wave_groups()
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
		add_row(groups, "", kind, FolderWords[MORTIS_TRIALS_SITUATION][kind])
	end
	return groups
end

-- The game keeps cutscenes that no mission uses, so only those a mission lists count.
local function cutscene_groups()
	local cutscenes = require(CUTSCENES)
	local names = {}
	for _, mission in pairs(require(MISSIONS)) do
		for name in pairs(mission.cinematics or {}) do
			local is_first_visit = name:sub(1, #FIRST_VISIT_PREFIX) == FIRST_VISIT_PREFIX
			if cutscenes[name] and known.cutscene_states[cutscenes[name].music] and not is_first_visit then
				names[name] = true
			end
		end
	end

	local groups = {}
	for name in pairs(names) do
		add_row(groups, "", name, FolderWords.cutscene[name])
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
			add_row(groups, kind, view_name, FolderWords.menu[view_name])
		end
	end
	return groups
end

-- The sections with the names that the mod knows for the moments of each situation but event, in the order of contexts.lua.
local function moment_sections()
	local moment_folders = {}
	for _, context in ipairs(Contexts.list) do
		if known.moments[context.id] and context.id ~= EVENT_SITUATION then
			local sources = { moment_source(context.id) }
			if context.id == MORTIS_TRIALS_SITUATION then
				sources[#sources + 1] = { label = "Mortis Trials", groups = wave_groups }
			end
			moment_folders[#moment_folders + 1] = { title = context.id .. "\\", sources = sources }
		end
	end
	return moment_folders
end

-- The names that only one folder can hold, in a section for each folder.
local function one_folder_sections()
	local folders = {
		{
			title = "boss\\ and boss_near\\",
			notes = { "Captains, the Karnak Twins, and Daemonhosts count only with their settings in Boss Music on." },
			sources = { { label = "Bosses", groups = boss_groups } },
		},
		{
			title = EVENT_SITUATION .. "\\",
			notes = { "Beside a kind of event are the missions that have one." },
			sources = { moment_source(EVENT_SITUATION), { label = "Event kinds", groups = event_groups } },
		},
	}
	for _, section in ipairs(moment_sections()) do
		folders[#folders + 1] = section
	end
	folders[#folders + 1] = { title = "cutscene\\", sources = { { label = "Cutscenes", groups = cutscene_groups } } }
	folders[#folders + 1] = {
		title = "menu\\",
		notes = {
			"The menus of one kind stand below its name. The name of a situation that a menu opens over, such as hub, works too.",
			"The menus that your other mods add are listed too.",
		},
		heading_words = FolderWords.menu,
		sources = { { label = "Menus", groups = menu_groups } },
	}
	return folders
end

-- The names that every folder playing in a mission can hold, with the longest section last, since few players need its names.
local function mission_sections()
	return {
		{ title = "Game modes", sources = { { label = "Game modes", groups = mode_groups } } },
		{ title = "Missions", sources = { { label = "Missions", groups = mission_groups } } },
		{
			title = "Circumstances",
			notes = {
				"The circumstance is the condition that the Mission Terminal or Dukane's Havoc Terminal shows for a mission.",
				"The page above explains which circumstances share a folder.",
			},
			sources = { { label = "Circumstances", groups = circumstance_groups } },
		},
		{
			title = "Live events",
			notes = { "Each folder plays in every mission of its event, whatever the circumstance." },
			sources = { { label = "Live events", groups = live_event_groups } },
		},
		{
			title = "Havoc conditions",
			notes = { "A Havoc run has several of these at once. When more than one has a folder, the one that the game lists first plays." },
			sources = { { label = "Havoc conditions", groups = havoc_groups } },
		},
		{
			title = "Other circumstances",
			notes = { "Each folder plays only with that one circumstance." },
			sources = { { label = "Other circumstances", groups = other_circumstance_groups } },
		},
	}
end

-- The parts of the list in order, each with its sections.
-- A section's names come from one or more sources, so a source that a game update has changed leaves out only its own names.
-- Each source's `groups` gets the names that the sources before it list, as a set.
local function parts()
	return {
		{
			title = "NAMES FOR ONE FOLDER",
			note = "Each heading is a folder, with the names it can hold below it.",
			sections = one_folder_sections(),
		},
		{
			title = "NAMES FOR ANY FOLDER THAT PLAYS IN A MISSION",
			note = "These work inside every situation's folder but " .. folders_without_missions() .. ".",
			sections = mission_sections(),
		},
	}
end

-- ###########################################################################
-- The list as text
-- ###########################################################################

-- The lines of `groups`, each { text, words }: the folder's name with its indent, and what stands beside it.
-- `heading_words` has the words for the headings that are folder names too, by heading.
local function group_lines(groups, heading_words)
	local lines = {}
	for _, heading in ipairs(sorted_keys(groups)) do
		local indent = "  "
		if heading ~= "" then
			lines[#lines + 1] = { text = indent .. heading, words = heading_words[heading] or "" }
			indent = "    "
		end

		local rows = groups[heading]
		table.sort(rows, sort_by_folder)
		for _, row in ipairs(rows) do
			lines[#lines + 1] = { text = indent .. row.folder, words = row.words }
		end
	end
	return lines
end

-- The lines from all of `section`'s sources, and adds their names to the set `listed`.
-- A source whose files the game no longer has, or has changed, is left out and logged.
local function section_lines(section, listed)
	local lines = {}
	for _, source in ipairs(section.sources) do
		local ok, groups, source_lines = pcall(function()
			local groups = source.groups(listed)
			return groups, group_lines(groups, section.heading_words or {})
		end)
		if ok then
			for _, line in ipairs(source_lines) do
				lines[#lines + 1] = line
			end
			for _, rows in pairs(groups) do
				for _, row in ipairs(rows) do
					listed[row.folder] = true
				end
			end
		else
			log(string.format("[folder names] left out %s: %s", source.label, tostring(groups)))
		end
	end
	return lines
end

-- The length of the longest name with words beside it in `lines`.
local function name_width(lines)
	local width = 0
	for _, line in ipairs(lines) do
		if line.words ~= "" then
			width = math.max(width, #line.text)
		end
	end
	return width
end

-- A section as text: its title, its notes, and its lines, with the words beside the names set out for names of `width`.
-- The notes are set in and marked, so they stand out from the titles above them and the names below.
local function section_text(section, lines, width)
	local texts = { "", section.title }
	for _, note in ipairs(section.notes or {}) do
		texts[#texts + 1] = "  # " .. note
	end
	for _, line in ipairs(lines) do
		local padding = line.words ~= "" and string.rep(" ", width - #line.text + 2) or ""
		texts[#texts + 1] = line.text .. padding .. line.words
	end
	return table.concat(texts, "\n")
end

-- The whole list, with the words beside the names in one column. A section without any names is left out.
local function list_text()
	local list_parts = parts()
	local listed = {}
	local lines_by_section = {}
	local width = 0
	for _, part in ipairs(list_parts) do
		for _, section in ipairs(part.sections) do
			local lines = section_lines(section, listed)
			lines_by_section[section] = lines
			width = math.max(width, name_width(lines))
		end
	end

	local blocks = { HEADER }
	for _, part in ipairs(list_parts) do
		blocks[#blocks + 1] = table.concat({ "", part.title, string.rep("=", #part.title), part.note }, "\n")
		for _, section in ipairs(part.sections) do
			local lines = lines_by_section[section]
			if #lines > 0 then
				blocks[#blocks + 1] = section_text(section, lines, width)
			end
		end
	end
	return table.concat(blocks, "\n") .. "\n"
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
