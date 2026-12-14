-- Tells whether a line of dialogue plays that the music lowers for, from the game's own list of the lines playing now.
-- It knows nothing about music, and only reads the list, which a player in someone else's game receives from the server too.
-- A screen that plays its lines in a dialogue system of its own, such as the mission briefing or a vendor's, is read in place of the level.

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
local read_lines -- Reads the game, as set below, or stands in for it in the specs.

-- Each line's seconds left when last seen, so a line that plays for many updates is logged once.
-- The game reuses one table for every line a speaker says, so a new line shows as its seconds left going up again.
local seconds_left_seen = setmetatable({}, { __mode = "k" })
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
-- An open screen's own system comes first, since the game stops the level's lines while such a screen is open.
-- Many screens have none, and some return the level's, so those are passed over.
local function active_dialogue_system()
	local level_system = level_dialogue_system()
	local ui = Managers.ui
	for _, view_name in ipairs(ui and ui:active_views() or {}) do
		local view = ui:view_instance(view_name)
		local view_system = view and view:dialogue_system()
		if view_system and view_system ~= level_system then
			return view_system
		end
	end
	return level_system
end

-- The game's list of the lines playing now, or nil where there is no dialogue system, as on a loading screen without the briefing.
local function read_lines_from_game()
	local dialogue_system = active_dialogue_system()
	return dialogue_system and dialogue_system:playing_dialogues_array()
end

read_lines = read_lines_from_game

-- A line counts while the game says it can be heard.
-- The game only measures that for the voice routes it cuts off by distance, and counts every other line as heard.
-- A line the level's own script or a screen starts comes with no category, and counts too.
-- The level's are an NPC greeting you as you walk past, and the voices in a cutscene, which play on the game's cutscene voice route.
-- A screen's are the mission briefing, and what a vendor says.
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
	log(text)
end

-- Call once from the main mod file's top level, with the logger for the detailed log.
-- `options.read()`, if given, stands in for the game in the specs.
function Dialogue.init(logger, options)
	log = logger or log
	options = options or {}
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
		return false
	end

	local is_lowering = false
	for _, line in ipairs(lines) do
		local seconds_left = line.dialogue_timer or 0
		local seen = seconds_left_seen[line]
		if seen == nil or seconds_left > seen then
			log_line(line)
		end
		seconds_left_seen[line] = seconds_left
		if lowers_for(line) then
			is_lowering = true
		end
	end

	if is_lowering then
		quiet_seconds = 0
	elseif quiet_seconds then
		quiet_seconds = quiet_seconds + (dt or 0)
	end
	was_lowering = is_lowering
	return is_lowering
end

return Dialogue
