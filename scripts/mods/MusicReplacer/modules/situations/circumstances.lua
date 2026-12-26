-- Tells which override folder names a mission's circumstances give it.
-- The game's name for a circumstance is its code, such as "rotten_armor_darkness".
-- A Havoc run has several circumstances of its own, which the game keeps apart from the mission's.
-- The game's files are loaded under pcall, so a change in them costs only these names, never the mod's start.

local Circumstances = {}

local TEMPLATES = "scripts/settings/circumstance/circumstance_templates"
local LIVE_EVENTS = "scripts/settings/live_event/live_events"
local HAVOC = "scripts/utilities/havoc"

-- The circumstance of a mission without one.
local NO_CIRCUMSTANCE = "default"

-- The table the game's file at `path` returns, or an empty one when the file is gone or returns something else.
local function read_game_table(path)
	local ok, contents = pcall(require, path)
	return ok and type(contents) == "table" and contents or {}
end

-- The name `template`'s circumstance has in the game's music, such as "darkness_01", or nil when it has none there.
-- Many circumstances share one, such as every one with Power Supply Interruption.
-- The game writes a missing name both as "None" and as "none".
function Circumstances.music_name(template)
	local state = template.wwise_state
	if type(state) ~= "string" or state:lower() == "none" then
		return nil
	end
	return state
end

-- True when `code` belongs to the live event `event_id`, whose circumstances' codes are its ID or start with it.
local function is_of_event(code, event_id)
	return code == event_id or code:sub(1, #event_id + 1) == event_id .. "_"
end

-- True when an ordinary circumstance's code starts with `event_id` too, so the code does not tell the event apart.
-- The event "darkness" is one, since Power Supply Interruption is "darkness_01".
-- An ordinary circumstance is told by its code, which is also its name in the game's music.
local function is_ambiguous(event_id, templates)
	for code, template in pairs(templates) do
		if type(template) == "table" and template.wwise_state == code and is_of_event(code, event_id) then
			return true
		end
	end
	return false
end

-- The ID of the live event that the circumstance `code` belongs to, or nil when it belongs to none.
-- The longest ID wins, since "saints_grudge_core" starts with the ID of the event "saints" too.
-- `templates` are the game's circumstances by their codes.
function Circumstances.live_event_of(code, templates)
	local longest_id = nil
	for event_id in pairs(read_game_table(LIVE_EVENTS)) do
		if is_of_event(code, event_id) and (not longest_id or #event_id > #longest_id) then
			longest_id = event_id
		end
	end

	if not longest_id or is_ambiguous(longest_id, templates) then
		return nil
	end
	return longest_id
end

-- The codes of a Havoc run's own circumstances, in the game's order, from the text the mechanism data holds for the run.
local function havoc_codes(havoc_data)
	local parse_data = read_game_table(HAVOC).parse_data
	if not havoc_data or havoc_data == "" or not parse_data then
		return {}
	end

	local ok, run = pcall(parse_data, havoc_data)
	return ok and type(run) == "table" and type(run.circumstances) == "table" and run.circumstances or {}
end

-- The names of the override folders that a mission's circumstances give it, most specific first, each once.
-- They are the circumstances' codes, then their live events' IDs, then their names in the game's music.
-- `mechanism_data` is the game's data on the mission.
function Circumstances.folder_names(mechanism_data)
	local templates = read_game_table(TEMPLATES)
	local codes, events, music_names = {}, {}, {}
	local function add(code)
		local template = templates[code]
		if code == NO_CIRCUMSTANCE or type(template) ~= "table" then
			return
		end
		codes[#codes + 1] = code
		events[#events + 1] = Circumstances.live_event_of(code, templates)
		music_names[#music_names + 1] = Circumstances.music_name(template)
	end

	if mechanism_data.circumstance_name then
		add(mechanism_data.circumstance_name)
	end
	for _, code in ipairs(havoc_codes(mechanism_data.havoc_data)) do
		add(code)
	end

	local names = {}
	local seen = {}
	for _, group in ipairs({ codes, events, music_names }) do
		for _, name in ipairs(group) do
			if not seen[name] then
				seen[name] = true
				names[#names + 1] = name
			end
		end
	end
	return names
end

return Circumstances
