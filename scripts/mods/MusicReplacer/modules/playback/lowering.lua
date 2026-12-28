-- Decides when a menu, dialogue, or voice chat lowers the music, and how far.
-- audio_client.lua does the fading.

local Lowering = {}

local mod = nil
local Context = nil
local Dialogue = nil
local VoiceChat = nil

-- Moving from one menu to another, such as from a vendor back to the Esc menu, reports no menu for a moment.
-- So the music stays lowered until no menu has been open for this long.
local MENU_CLOSED_SECONDS = 0.5

local menu_closed_elapsed = MENU_CLOSED_SECONDS

-- The lines of one conversation follow each other with short pauses, so the music stays lowered for this long after a line.
local DIALOGUE_PAUSE_SECONDS = 2

local dialogue_quiet_elapsed = DIALOGUE_PAUSE_SECONDS

-- Menu's own songs are chosen for the menu, so only the situation underneath plays lowered.
-- While Menu waits to take over, the song underneath keeps its level, so it neither swells nor dips before it fades out.
local function is_lowered_for_menu(dt, current_context)
	local is_menu_waiting = Context.current() == "menu" and current_context ~= "menu"
	if mod:get("lower_for_menus") and Context.menu_open() and current_context ~= "menu" and not is_menu_waiting then
		menu_closed_elapsed = 0
	elseif not is_menu_waiting then
		menu_closed_elapsed = menu_closed_elapsed + dt
	end
	return menu_closed_elapsed < MENU_CLOSED_SECONDS
end

-- Dialogue lowers whichever song plays, Menu's own included, since the line is what the player listens to then.
-- Dialogue.update runs whatever the setting, so the detailed log names every line.
local function is_lowered_for_dialogue(dt)
	local is_dialogue_playing = Dialogue.update(dt)
	if is_dialogue_playing and mod:get("lower_for_dialogue") then
		dialogue_quiet_elapsed = 0
	else
		dialogue_quiet_elapsed = dialogue_quiet_elapsed + dt
	end
	return dialogue_quiet_elapsed < DIALOGUE_PAUSE_SECONDS
end

-- The seconds since another player last spoke while Lower for Voice Chat was on, or math.huge once that hold is over.
local voice_chat_quiet_elapsed = math.huge

-- Voice chat lowers whichever song plays, as dialogue does, and stays lowered for Voice Chat Hold after the last speech.
-- VoiceChat.update runs whatever the setting, so the detailed log has every start and stop.
local function is_lowered_for_voice_chat(dt)
	local is_player_speaking = VoiceChat.update(dt)
	if is_player_speaking and mod:get("lower_for_voice_chat") then
		voice_chat_quiet_elapsed = 0
		return true
	end

	voice_chat_quiet_elapsed = voice_chat_quiet_elapsed + dt
	if voice_chat_quiet_elapsed < mod:get("voice_chat_hold_seconds") then
		return true
	end
	-- A hold that is over stays over, so a longer hold set later does not lower the music again.
	voice_chat_quiet_elapsed = math.huge
	return false
end

-- Why the music is lowered, "menu", "dialogue", or "voice_chat", for the overlay's marker.
-- A menu wins, since the player is looking at it, and dialogue comes before voice chat.
-- The lowering is the same for all three.
-- It keeps the last reason after they all end, so the marker still names it while the music fades back up.
local lowered_reason = nil

-- `options` holds context.lua, dialogue.lua, and voice_chat.lua, which the caller starts.
function Lowering.init(dmf_mod, options)
	mod = dmf_mod
	Context = options.context
	Dialogue = options.dialogue
	VoiceChat = options.voice_chat
end

-- Call every update with the seconds since the last one and the situation whose music plays, or nil.
-- Returns the share of the music's volume to play at, 1 while nothing lowers it.
function Lowering.update(dt, current_context)
	local is_lowered_for_menu_now = is_lowered_for_menu(dt, current_context)
	local is_lowered_for_dialogue_now = is_lowered_for_dialogue(dt)
	local is_lowered_for_voice_chat_now = is_lowered_for_voice_chat(dt)
	if is_lowered_for_menu_now then
		lowered_reason = "menu"
	elseif is_lowered_for_dialogue_now then
		lowered_reason = "dialogue"
	elseif is_lowered_for_voice_chat_now then
		lowered_reason = "voice_chat"
	else
		return 1
	end
	return mod:get("lowered_volume") / 100
end

-- What lowered the music last, as "menu", "dialogue", or "voice_chat", or nil when nothing has yet.
function Lowering.reason()
	return lowered_reason
end

return Lowering
