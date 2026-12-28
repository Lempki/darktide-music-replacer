-- Tells whether a line of dialogue plays that the music lowers for, from the game's own lists of the lines playing now.
-- It knows nothing about music, and only reads the lists.
-- A player in someone else's game receives the level's lines from the server too.
-- A screen that plays its lines in a dialogue system of its own is read in place of the level.
-- Such screens are the mission briefing, a vendor's, and a cutscene video.

local Dialogue = {}

-- The game's dialogue categories whose lines the music lowers for: story and vox lines, NPCs, boss story lines, and cutscenes.
-- The operatives' reactive lines, such as for an ability, a tag, or an enemy seen, and the enemies' own shouts play too often to lower for.
-- So does the operatives' banter between themselves, which is by far the largest category.
local LOWERING_CATEGORIES = {
	vox_prio_0 = true,
	vox_prio_1 = true,
	conversations_prio_0 = true,
	chorus_vo_prio_1 = true,
	npc_prio_0 = true,
	enemy_story_vo = true,
	cutscene = true,
	cutscene_prio_high = true,
}

local log = function() end -- It does nothing unless Dialogue.init is given a real logger.
local log_detail = function() end -- Lines only Detailed Logging writes, given as options.detail.
local read_lines -- Reads the game, as set below, or stands in for it in the specs.

-- Each line's seconds left when last seen, so a line that plays for many updates is logged once.
-- The game reuses one table for every line a speaker says, so a new line shows as its seconds left going up again.
local seconds_left_seen = setmetatable({}, { __mode = "k" })
-- Line -> true for the lines read at the last update.
-- A cutscene video's line has no seconds left, and a video that plays again uses the same table.
-- So a line that enters the list again is a new line.
local listed_last = {}
local reported_failures = {} -- Error text -> true, so a failure that repeats every update is logged once.

-- The seconds since a line the music lowers for last played, or nil before the first one and after a loading screen.
-- The log gives it with the next such line, which shows how long the pauses in a conversation are.
local quiet_seconds = nil
local was_lowering = false

-- The level's own dialogue system, or nil where there is no level, as on a loading screen.
local function level_dialogue_system()
	local extension_manager = Managers.state and Managers.state.extension
	if not (extension_manager and extension_manager:has_system("dialogue_system")) then
		return nil
	end
	return extension_manager:system("dialogue_system")
end

-- The dialogue system whose lines the player hears, found as the game's subtitles find theirs, or nil where there is none.
-- The second value is true when it is an open screen's own system, which comes before the level's.
-- The third is true when it is the level's, but an open screen keeps its lines from being heard.
-- The game's subtitles stop the level's lines on every update while a screen is open that does not return the level's system.
-- Most menus have no system at all, so a line that starts behind one is on the list for an instant, unheard.
local function active_dialogue_system()
	local level_system = level_dialogue_system()
	local is_level_stopped = false
	local ui = Managers.ui
	for _, view_name in ipairs(ui and ui:active_views() or {}) do
		local view = ui:view_instance(view_name)
		local view_system = view and view:dialogue_system()
		if view_system and view_system ~= level_system then
			return view_system, true, false
		elseif not view_system then
			is_level_stopped = true
		end
	end
	return level_system, false, is_level_stopped
end

-- A screen's lines: those its dialogue system plays, and those in its subtitle list, each once.
-- A cutscene video puts its lines only into the subtitle list, at the times its template gives.
-- A line that plays and has a subtitle is the same table in both lists.
local function screen_lines(dialogue_system)
	local subtitles = dialogue_system:dialogue_system_subtitle():playing_audible_localized_dialogues_array()
	local lines = {}
	local is_listed = {}
	for _, list in ipairs({ dialogue_system:playing_dialogues_array(), subtitles }) do
		for _, line in ipairs(list) do
			if not is_listed[line] then
				is_listed[line] = true
				lines[#lines + 1] = line
			end
		end
	end
	return lines
end

-- The lines playing now, or nil where there is no dialogue system, as on a loading screen without the briefing.
-- Only a screen's subtitle list is read, so the level's lines are only those its dialogue system plays.
local function read_lines_from_game()
	local dialogue_system, is_screens_own, is_stopped = active_dialogue_system()
	if not dialogue_system then
		return nil
	end
	if is_screens_own then
		return screen_lines(dialogue_system)
	end
	if is_stopped then
		return {}
	end
	return dialogue_system:playing_dialogues_array()
end

read_lines = read_lines_from_game

-- A line counts while the game says it can be heard.
-- The game only measures that for the voice routes it cuts off by distance, and counts every other line as heard.
-- A line the level's own script or a screen starts comes with no category, and counts too.
-- The level's are an NPC greeting you as you walk past, and the voices in a cutscene, which play on the game's cutscene voice route.
-- A screen's are the mission briefing, what a vendor says, and the voices in a cutscene video.
local function lowers_for(line)
	local is_lowering_category = line.category == nil or LOWERING_CATEGORIES[line.category] == true
	return is_lowering_category and line.is_audible ~= false
end

local function log_line(line)
	local text = string.format("[dialogue] %s says %s, category %s, route %s, %s, %s",
		tostring(line.speaker_name), tostring(line.currently_playing_subtitle), tostring(line.category), tostring(line.wwise_route),
		line.is_audible == false and "out of earshot" or "heard", lowers_for(line) and "lowers the music" or "leaves the music")
	if lowers_for(line) and not was_lowering and quiet_seconds then
		text = text .. string.format(", %.1fs after the last such line", quiet_seconds)
	end
	log_detail(text)
end

-- Call once from the main mod file's top level.
-- `options.detail`, if given, receives the lines only Detailed Logging writes.
-- `options.read()`, if given, stands in for the game in the specs.
function Dialogue.init(logger, options)
	log = logger or log
	options = options or {}
	log_detail = options.detail or log_detail
	read_lines = options.read or read_lines_from_game
end

-- Call every update with the seconds since the last one. Returns true while a line plays that the music lowers for.
-- A failure to read the game is logged once for each kind, and counts as no line playing.
function Dialogue.update(dt)
	local ok, lines = pcall(read_lines)
	if not ok then
		local text = tostring(lines)
		if not reported_failures[text] then
			reported_failures[text] = true
			log("[dialogue] could not read the dialogue playing: " .. text)
		end
		return false
	end

	-- A pause across a loading screen says nothing about a conversation, so it starts over after one.
	if not lines then
		quiet_seconds = nil
		was_lowering = false
		listed_last = {}
		return false
	end

	local is_lowering = false
	local listed_now = {}
	for _, line in ipairs(lines) do
		local seconds_left = line.dialogue_timer or 0
		local seen = seconds_left_seen[line]
		if seen == nil or seconds_left > seen or not listed_last[line] then
			log_line(line)
		end
		seconds_left_seen[line] = seconds_left
		listed_now[line] = true
		if lowers_for(line) then
			is_lowering = true
		end
	end
	listed_last = listed_now

	if is_lowering then
		quiet_seconds = 0
	elseif quiet_seconds then
		quiet_seconds = quiet_seconds + (dt or 0)
	end
	was_lowering = is_lowering
	return is_lowering
end

return Dialogue
