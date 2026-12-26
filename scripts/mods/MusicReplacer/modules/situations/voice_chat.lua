-- Tells whether another player speaks in the game's voice chat, from the game's own list of the players in it.
-- It knows nothing about music, only reads the list, and never logs who speaks.

local VoiceChat = {}

local log = function() end -- It does nothing unless VoiceChat.init is given a real logger.
local log_detail = function() end -- Lines only Detailed Logging writes, given as options.detail.
local reported_failures = {} -- Error text -> true, so a failure that repeats every update is logged once.

local was_speaking = false
-- The seconds since someone last started or stopped speaking, or nil before anyone has spoken.
-- The log gives it with each change, which shows how long players speak and how long they pause.
local seconds_since_change = nil

-- Your own voice does not count, and neither does a player you have muted, whom you do not hear.
local function counts(participant)
	return participant.is_speaking == true and not participant.is_muted_for_me and not participant.is_current_user
end

-- The list is read every update rather than followed through the game's chat_manager_participant_update event.
-- The game sends no such event when a channel closes while someone speaks in it, so a listener would go on counting that player.
-- The game lists only the channels that carry voice here, which leaves out the Mourningstar's text chat.
local function read_is_speaking()
	local chat = Managers.chat
	if not chat then
		return false
	end

	for _, channel in pairs(chat:connected_voip_channels()) do
		for _, participant in pairs(channel.participants) do
			if counts(participant) then
				return true
			end
		end
	end
	return false
end

-- Call once from the main mod file's top level.
-- `options.detail`, if given, receives the lines only Detailed Logging writes.
function VoiceChat.init(logger, options)
	log = logger or log
	log_detail = options and options.detail or log_detail
end

-- Call every update with the seconds since the last one. Returns true while another player speaks.
-- A failure to read the game is logged once for each kind, and counts as no one speaking.
function VoiceChat.update(dt)
	local ok, is_speaking = pcall(read_is_speaking)
	if not ok then
		local text = tostring(is_speaking)
		if not reported_failures[text] then
			reported_failures[text] = true
			log("[voice] could not read the voice chat: " .. text)
		end
		is_speaking = false
	end

	if seconds_since_change then
		seconds_since_change = seconds_since_change + dt
	end
	if is_speaking == was_speaking then
		return is_speaking
	end

	if not is_speaking then
		log_detail(string.format("[voice] no other player speaks now, after %.1fs of speech", seconds_since_change))
	elseif seconds_since_change then
		log_detail(string.format("[voice] another player speaks, %.1fs after the last speech", seconds_since_change))
	else
		log_detail("[voice] another player speaks")
	end
	was_speaking = is_speaking
	seconds_since_change = 0
	return is_speaking
end

return VoiceChat
