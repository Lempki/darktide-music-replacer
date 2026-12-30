-- The Make Override Folder key: makes the override folder for what happens right now, such as boss/chaos_spawn.
-- An open menu comes before the situation, also while Menu has no songs and the situation plays on, so a menu gets its first folder too.
-- Several names can apply at once, so a press while the last one's message shows moves on to the next name.
-- It then takes back the folder the last press made, unless something is in it by now.

local FolderMaker = {}

local mod = nil
local log = nil
local notify_control = nil
local Context = nil
local Library = nil
local SituationFolders = nil
local SituationPlayback = nil
local OnScreenMessage = nil

-- The names of the first press, kept until the message is gone, so a moment that passes between two presses does not change them.
-- Its fields are main_folder, names, index, seconds_left, and made_folder, the folder the last press made, or nil when it made none.
local choice = nil

local MESSAGES = {
	made = "control_folder_made",
	exists = "control_folder_exists",
	failed = "control_folder_failed",
}

local SOURCE_TEXTS = { game = "source_game", silence = "source_silence" }

-- `options` holds the functions `log` and `notify_control`, and the modules it works with.
function FolderMaker.init(dmf_mod, options)
	mod = dmf_mod
	log = options.log
	notify_control = options.notify_control
	Context = options.context
	Library = options.library
	SituationFolders = options.situation_folders
	SituationPlayback = options.situation_playback
	OnScreenMessage = options.on_screen_message
end

local function situation_name(context_name)
	return mod:localize("source_" .. context_name)
end

-- The names to choose from for the moment, as a new `choice` before its first name, or nil after a message says why there are none.
local function new_choice()
	local context_name = Context.menu_open() and "menu" or SituationPlayback.current_context()
	if not context_name then
		log("[control] make override folder: no situation applies")
		notify_control("control_folder_no_situation")
		return nil
	end

	local main_folder = SituationFolders.main_folder(context_name)
	local source = SituationPlayback.source_of(context_name)
	if source ~= "custom" then
		-- A situation that borrows its fallback's folders also follows its choice, so the message names the one that is set.
		local set_context = mod:get("source_" .. context_name) == source and context_name or main_folder
		log(string.format("[control] make override folder: %s is set to %s", set_context, source))
		notify_control("control_folder_not_custom", situation_name(set_context), mod:localize(SOURCE_TEXTS[source]))
		return nil
	end

	local names = SituationFolders.names_now(context_name)
	if #names == 0 then
		log(string.format("[control] make override folder: no name applies in %s", context_name))
		notify_control("control_folder_no_name", situation_name(context_name))
		return nil
	end

	return { main_folder = main_folder, names = names, index = 0 }
end

-- The key's press: makes the folder for the first name, or for the next one while the last press's message shows.
function FolderMaker.make_folder()
	choice = choice or new_choice()
	if not choice then
		return
	end

	-- With one name, there is no other to move on to, so its folder stays.
	if choice.made_folder and #choice.names > 1 then
		Library.remove_empty_folder(choice.made_folder)
	end
	choice.index = choice.index % #choice.names + 1

	local folder = choice.main_folder .. "/" .. choice.names[choice.index]
	local outcome = Library.make_folder(folder)
	choice.made_folder = outcome == "made" and folder or nil
	choice.seconds_left = OnScreenMessage.seconds_shown()
	log(string.format("[control] make override folder: %s, name %d of %d, %s", folder, choice.index, #choice.names, outcome))

	local shown_folder = folder:gsub("/", "\\")
	if #choice.names > 1 then
		shown_folder = mod:localize("folder_of_several", shown_folder, choice.index, #choice.names)
	end
	notify_control(MESSAGES[outcome], shown_folder)
end

-- Forgets the names once the message is gone, so the next press starts from what happens then.
-- Call on every update.
function FolderMaker.update(dt)
	if not choice then
		return
	end

	choice.seconds_left = choice.seconds_left - dt
	if choice.seconds_left <= 0 then
		choice = nil
	end
end

return FolderMaker
