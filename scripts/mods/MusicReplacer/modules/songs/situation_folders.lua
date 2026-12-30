-- Decides which folders a situation can play from, by its override folders, its fallback, and the folders that would not play.
-- override_folders.lua ranks the override folders, and library.lua knows the files.

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")
local OverrideFolders = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/songs/override_folders")

local SituationFolders = {}

local mod = nil
local Library = nil
local Context = nil

-- A folder stops retrying until the folders are listed again, once none of its songs would play.
-- It also does after MAX_QUICK_ENDS tracks in a row from it that ended too soon.
-- An override folder then gives way to the next folder, and a context's own folder to the game's music.
SituationFolders.MAX_QUICK_ENDS = 3

local quick_ends = {} -- folder -> consecutive tracks from it that ended right after starting.
local gave_up = {} -- folder -> true once that folder stopped retrying.

-- folder -> true for an override folder the library listed songs for, but that had none left to pick, as after files were deleted.
-- It is skipped until the folders are listed again, so the override check does not keep switching back to it.
local emptied = {}

-- True when `folder` has songs, and none of the reasons above leaves it out.
local function is_usable(folder)
	return not gave_up[folder] and not emptied[folder] and Library.has_files(folder)
end

-- The folders under `main_folder` that `context_name` can play from, in order.
-- They are the override folders that apply and have songs, best first, then the main one.
local function folders_under(context_name, main_folder)
	local folders = {}
	local names = OverrideFolders.matching(Library.override_folder_names(main_folder), Context.override_keys(mod, context_name))
	for _, name in ipairs(names) do
		local folder = main_folder .. "/" .. name
		if is_usable(folder) then
			folders[#folders + 1] = folder
		end
	end
	folders[#folders + 1] = main_folder
	return folders
end

-- True when `context_name` has songs to play in one of the folders under `main_folder`.
local function has_usable_folder(context_name, main_folder)
	for _, folder in ipairs(folders_under(context_name, main_folder)) do
		if is_usable(folder) then
			return true
		end
	end
	return false
end

-- `options` holds the modules it works with: `library` and `context`.
function SituationFolders.init(dmf_mod, options)
	mod = dmf_mod
	Library = options.library
	Context = options.context
end

-- True when `context_name` has a fallback, as contexts.lua names it, and none of its own folders has songs to play.
-- With songs that would not play, it borrows only while the fallback has some that do.
-- Otherwise it keeps its own folder, so the debug overlay says that the songs would not play, rather than that there are none.
function SituationFolders.borrows(context_name)
	local fallback = Contexts.fallback(context_name)
	if not fallback or has_usable_folder(context_name, context_name) then
		return false
	end
	return not gave_up[context_name] or has_usable_folder(context_name, fallback)
end

-- The folder that holds `context_name`'s override folders now, which is its fallback's while it borrows those.
function SituationFolders.main_folder(context_name)
	return SituationFolders.borrows(context_name) and Contexts.fallback(context_name) or context_name
end

-- The folders `context_name` can play from, in order: its override folders that have songs, then its own.
-- A context that borrows its fallback's folders plays those, looked up by its own override names.
function SituationFolders.folders_for(context_name)
	return folders_under(context_name, SituationFolders.main_folder(context_name))
end

-- The folder `context_name` would play from now, the first of its folders.
function SituationFolders.folder_for(context_name)
	return SituationFolders.folders_for(context_name)[1]
end

-- True when one of the folders `context_name` plays from has songs to play.
function SituationFolders.has_songs(context_name)
	for _, folder in ipairs(SituationFolders.folders_for(context_name)) do
		if is_usable(folder) then
			return true
		end
	end
	return false
end

-- True once `folder` stopped retrying, since its tracks would not play.
function SituationFolders.gave_up(folder)
	return gave_up[folder] == true
end

-- Counts a track from `folder` that ended too soon, and returns true when that makes the folder stop retrying.
function SituationFolders.count_quick_end(folder)
	quick_ends[folder] = (quick_ends[folder] or 0) + 1
	if quick_ends[folder] >= SituationFolders.MAX_QUICK_ENDS then
		gave_up[folder] = true
		return true
	end
	return false
end

-- Makes `folder` stop retrying at once, since none of its songs would play.
function SituationFolders.give_up(folder)
	gave_up[folder] = true
end

-- Starts the count of `folder` over, once a track from it played.
function SituationFolders.reset_quick_ends(folder)
	quick_ends[folder] = 0
end

-- Leaves out `folder`, an override folder with no songs left to pick.
function SituationFolders.leave_out_empty(folder)
	emptied[folder] = true
end

-- Gives every folder another try, once the folders are listed again.
function SituationFolders.retry_all()
	quick_ends = {}
	gave_up = {}
	emptied = {}
end

-- The names an override folder of `context_name` can have right now, in lowercase, best first and each once.
function SituationFolders.names_now(context_name)
	local names = {}
	local seen = {}
	for _, key in ipairs(Context.override_keys(mod, context_name)) do
		local name = key:lower()
		if not seen[name] then
			seen[name] = true
			names[#names + 1] = name
		end
	end
	return names
end

-- The names the situation's override folders are looked for by, best first, for the debug overlay, or nil with none.
-- Each says whether a folder playing now has it, another folder with songs has it, or no folder does, so a player sees what else to make.
-- A name is faulty when the only folders with files that have it hold none that plays, so a player sees what to repair.
-- `current_folder` is the folder the situation plays from, or nil for one set to Vanilla or Silence, which looks for no override either.
function SituationFolders.override_names(context_name, current_folder)
	if not current_folder then
		return nil
	end

	local main_folder = current_folder:match("^[^/]+")
	local playing = {}
	for name in (current_folder:match("^[^/]+/(.+)$") or ""):gmatch("[^+]+") do
		playing[name] = true
	end
	local with_folder = {}
	local with_faulty_folder = {}
	for _, folder_name in ipairs(Library.override_folder_names(main_folder)) do
		local folder = main_folder .. "/" .. folder_name
		for name in folder_name:gmatch("[^+]+") do
			if is_usable(folder) then
				with_folder[name] = true
			elseif gave_up[folder] or Library.has_skipped_files(folder) then
				with_faulty_folder[name] = true
			end
		end
	end

	local names = {}
	for _, name in ipairs(SituationFolders.names_now(context_name)) do
		local state = "none"
		if playing[name] then
			state = "playing"
		elseif with_folder[name] then
			state = "folder"
		elseif with_faulty_folder[name] then
			state = "faulty"
		end
		names[#names + 1] = { name = name, state = state }
	end
	return #names > 0 and names or nil
end

return SituationFolders
