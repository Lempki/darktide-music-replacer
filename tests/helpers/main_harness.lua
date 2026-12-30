-- Loads MusicReplacer.lua, the main file, with its real context, suppression, and resume logic.
-- The library, audio client, loudness, debug overlay, on-screen message, log, and Windows modules underneath are stand-ins.
-- removed_songs.lua and playlist.lua run as they are, with playlist.lua always drawing the first song left.
-- So a folder plays in order, and the specs know which file comes next.
-- It borrows context_harness.lua's sequences, so the specs set the music states in the game's real order.
-- Time only passes through wait() and tick(), which call the mod's own update.

local BOSS_BREEDS = require("tests.helpers.boss_breeds")
local FakeEngine = require("tests.helpers.fake_engine")
local Harness = require("tests.helpers.context_harness")

local MainHarness = setmetatable({}, { __index = Harness })
MainHarness.__index = MainHarness

-- Where library.lua keeps the songs and the mod's own files.
local AUDIO_FOLDER = "./../mods/MusicReplacer/audio"

-- A stand-in for library.lua over `files`, which maps a folder key to a list of { name, duration }.
-- A folder key is a context, or an override folder inside it, such as "boss/chaos_spawn".
local function new_library(files)
	-- `gone` marks a folder whose files the listing still has but which are gone from disk, so nothing can be picked.
	local library = { files = files, rescan_requested = false, listed_listeners = {}, gone = {}, removed_files = {}, left_out = {} }
	local is_removed = function() return false end

	function library.init(_, _, options)
		if options and options.is_removed then
			is_removed = options.is_removed
		end
	end

	-- The folder's entries that are neither removed from rotation nor left out after they failed to play, the way the real picks skip them.
	local function listed(folder_key)
		local kept = {}
		for _, entry in ipairs(library.files[folder_key] or {}) do
			if not is_removed(folder_key .. "/" .. entry.name) and not library.left_out[folder_key .. "/" .. entry.name] then
				kept[#kept + 1] = entry
			end
		end
		return kept
	end

	function library.remove_file(file_path) library.removed_files[#library.removed_files + 1] = file_path end
	-- Making a folder adds it to the files with none in it, so override_folder_names finds it as the real listing does.
	function library.make_folder(folder_key)
		if library.files[folder_key] then
			return "exists"
		end
		library.files[folder_key] = {}
		return "made"
	end
	function library.remove_empty_folder(folder_key)
		if #(library.files[folder_key] or {}) == 0 then
			library.files[folder_key] = nil
		end
	end
	function library.request_listing() library.rescan_requested = true end
	function library.shutdown() end
	function library.on_listed(listener) library.listed_listeners[#library.listed_listeners + 1] = listener end
	function library.on_checked(listener) library.checked_listener = listener end
	function library.request_rescan() library.rescan_requested = true end
	function library.leave_out(file_path) library.left_out[file_path] = true end
	function library.has_files(folder_key) return #listed(folder_key) > 0 end
	function library.has_skipped_files(folder_key) return next(library.left_out) ~= nil and #listed(folder_key) < #(library.files[folder_key] or {}) end
	function library.has_songs(folder_key)
		for _, entry in ipairs(listed(folder_key)) do
			if not library.marker(entry.name) then
				return true
			end
		end
		return false
	end
	function library.has_vanilla_marker(folder_key)
		for _, entry in ipairs(listed(folder_key)) do
			if library.marker(entry.name) == "vanilla" then
				return true
			end
		end
		return false
	end
	-- Every key with a slash under the folder is an override folder, as the real listing finds them.
	function library.override_folder_names(context_name)
		local names = {}
		for key in pairs(library.files) do
			local name = key:match("^" .. context_name .. "/(.+)$")
			if name then
				names[#names + 1] = name:lower()
			end
		end
		table.sort(names)
		return names
	end
	function library.disk_path(file_path) return file_path end
	-- An entry named vanilla stands in for a Vanilla marker, and one named silence for a Silence marker.
	function library.marker(file_path)
		local name = file_path:match("[^/]+$")
		return (name == "vanilla" or name == "silence") and name or nil
	end
	function library.folder() return AUDIO_FOLDER end

	-- An entry's `size` stands for its stamp too. Like the real listing, it leaves the markers out.
	function library.report_listing()
		local entries = {}
		for folder_key in pairs(library.files) do
			for _, entry in ipairs(listed(folder_key)) do
				if not library.marker(entry.name) then
					entries[#entries + 1] = { file_path = folder_key .. "/" .. entry.name, stamp = tostring(entry.size or 1) }
				end
			end
		end
		for _, listener in ipairs(library.listed_listeners) do
			listener(entries)
		end
	end

	function library.update()
		local rescanned = library.rescan_requested
		library.rescan_requested = false
		if rescanned then
			library.left_out = {}
			library.report_listing()
		end
		return rescanned
	end

	function library.usable_entries(folder_key)
		local list = listed(folder_key)
		if #list == 0 or library.gone[folder_key] then
			return nil
		end

		local entries = {}
		for index, entry in ipairs(list) do
			entries[index] = { file_path = folder_key .. "/" .. entry.name, duration = entry.duration }
		end
		return entries
	end

	-- Copies of one song share a name and a size, which an entry's `size` stands in for, 1 by default.
	function library.same_song(file_path, other_path)
		local function entry_of(path)
			local folder, name = path:match("^(.*)/([^/]+)$")
			for _, entry in ipairs(library.files[folder] or {}) do
				if entry.name == name then
					return entry
				end
			end
		end
		local entry, other = entry_of(file_path), entry_of(other_path)
		return entry ~= nil and other ~= nil and entry.name == other.name and (entry.size or 1) == (other.size or 1)
	end

	function library.find_file(context_name, file_path)
		local list = listed(context_name)
		for _, entry in ipairs(list) do
			if context_name .. "/" .. entry.name == file_path then
				return file_path, entry.duration, #list == 1
			end
		end
		return nil
	end

	return library
end

-- The real playlist.lua, in a fresh copy for each harness, which always draws the first song left.
local function new_playlist()
	local playlist = dofile(package.searchpath("scripts/mods/MusicReplacer/modules/songs/playlist", package.path))
	local init = playlist.init

	function playlist.init(options)
		options.random = function(first) return first end
		init(options)
	end

	return playlist
end

-- A stand-in for audio_client.lua that records every play and stop, and the volume levels it was given.
-- `available` turns playback off and on, and `position` is what AudioClient.position() reports.
-- `song_measured` is what AudioClient.levels() reports about the song's level.
local function new_audio_client()
	local client = { plays = {}, stops = 0, available = true, position = 0, elapsed = 0, current = nil, shut_down = false, volume = nil, lowered_target = nil }

	-- `options` keeps what the mod gave it, so a spec can ask which songs can still resume.
	function client.init(_, options) client.options = options end
	function client.error() return "no audio output" end
	function client.can_retry() return false end
	function client.update() end
	function client.shutdown() client.shut_down = true end
	function client.set_volume(scale) client.volume = scale end
	function client.set_fade_seconds(seconds) client.fade_seconds = seconds end
	function client.set_lowered_target(target) client.lowered_target = target end
	function client.refresh_levels() client.levels_refreshed = (client.levels_refreshed or 0) + 1 end
	function client.try_again() client.tries_again = (client.tries_again or 0) + 1 end

	-- The mod calls these as functions, while the specs set their values as fields on `client`, so the module wraps them.
	local module = setmetatable({}, { __index = client })

	function module.available() return client.available end
	function module.error() return client.error_text end
	function module.is_playing() return client.current ~= nil end
	function module.elapsed() return client.elapsed end
	function module.position() return client.position end
	-- `open_seconds_left` stands for a song still open, as what is left of it, or false when that is not known.
	function module.seconds_left_on_resume(_, position, duration)
		if client.open_seconds_left ~= nil then
			return client.open_seconds_left or nil
		end
		return duration and duration - position
	end
	function module.fades() return client.fading_in, client.fading_out end

	-- `engine_gone` stands for an engine that turns out to be gone as a song starts, with no audio output to make it again.
	function module.play(file_path, opts)
		if client.engine_gone then
			client.available, client.current = false, nil
		end
		if not client.available then
			return false
		end
		-- The real client leaves a listed song's open copy alone, so a song that resumes has to be off the list by then.
		for _, song in ipairs(opts.start_position and client.options.resumable_songs() or {}) do
			local parked_path = opts.parked_path or file_path
			assert(song.file_path ~= parked_path or song.position ~= opts.start_position, parked_path .. " is still listed as it resumes")
		end
		client.current = { file_path = file_path, opts = opts }
		client.plays[#client.plays + 1] = client.current
		client.elapsed = 0
		return true
	end

	function module.retarget(file_path, opts)
		if not client.current then
			return false
		end
		client.current.file_path = file_path
		client.current.opts.on_finished = opts.on_finished
		client.retargets = (client.retargets or 0) + 1
		return true
	end

	-- `refuse_loop` stands for a song too close to its end to loop.
	function module.set_share(share) client.share = share end
	-- `effects` is the last effects the song playing now was given, and `reverb`, `eq`, and `echo` the last of each set, by profile.
	-- `effects_seconds` is how long the last change of effects was to crossfade, or nil for at once.
	function module.set_effects(setup, seconds)
		if client.current then
			client.current.opts.effects = setup
		end
		client.effects = setup
		client.effects_seconds = seconds
	end
	-- `speed` is the last speed the song playing now was given, and `speed_seconds` how long it was to glide there, or nil.
	function module.set_speed(speed, seconds)
		if client.current then
			client.current.opts.speed = speed
		end
		client.speed = speed
		client.speed_seconds = seconds
	end
	client.reverb, client.eq, client.echo = {}, {}, {}
	function module.set_reverb(profile, parameters) client.reverb[profile] = parameters end
	function module.set_eq(profile, parameters) client.eq[profile] = parameters end
	function module.set_echo(profile, parameters) client.echo[profile] = parameters end

	function module.set_end_fade_seconds(seconds)
		if client.current then
			client.current.opts.end_fade_seconds = seconds
		end
	end

	function module.set_loop(on, duration_seconds)
		if not client.current or (on and client.refuse_loop) then
			return false
		end
		client.current.opts.loop = on
		client.current.opts.duration_seconds = duration_seconds
		return true
	end

	-- `stop_seconds` keeps the last stop's own fade length, or nil for the default.
	function module.stop(seconds)
		client.current = nil
		client.stops = client.stops + 1
		client.stop_seconds = seconds
	end

	-- `song_length` is the length the song playing now is found to have, in place of the one the library gave.
	-- `length_is_estimate` is set while that length is only an estimate.
	function module.duration()
		if not client.current then
			return client.finished_duration
		end
		return client.song_length or client.current.opts.duration_seconds, not client.length_is_estimate
	end

	function module.levels()
		return client.volume or 1, client.lowered_target or 1, 1, client.song_measured
	end

	function module.meter()
		return client.meter or 0
	end

	client.module = module
	return client
end

-- A stand-in for loudness.lua. `levels` maps a file path to the level it plays at once measured.
-- `updates` keeps what each update was told to measure first.
local function new_loudness()
	local loudness = { enabled = false, levels = {}, updates = {}, shut_down = false, failures_forgotten = 0, forgotten = {} }

	function loudness.init() end
	function loudness.set_enabled(on) loudness.enabled = on == true end
	function loudness.forget_failures() loudness.failures_forgotten = loudness.failures_forgotten + 1 end
	function loudness.forget(file_path) loudness.forgotten[#loudness.forgotten + 1] = file_path end
	function loudness.set_files() end
	function loudness.on_measured(listener) loudness.measured_listener = listener end
	function loudness.update(playing_file_path, playing_folder, playing_context)
		loudness.updates[#loudness.updates + 1] = { file_path = playing_file_path, folder = playing_folder, context = playing_context }
	end
	function loudness.shutdown() loudness.shut_down = true end

	function loudness.level(file_path)
		return loudness.enabled and loudness.levels[file_path] or 1
	end

	function loudness.describe(file_path)
		if not loudness.enabled then
			return nil
		end
		return loudness.levels[file_path] and string.format("level %.2f", loudness.levels[file_path]) or "loudness not measured yet"
	end

	function loudness.is_measured(file_path)
		return loudness.levels[file_path] ~= nil
	end

	-- A spec sets progress_done and progress_total to show measuring in progress.
	function loudness.progress()
		return loudness.progress_done, loudness.progress_total
	end

	return loudness
end

-- A stand-in for debug_overlay.lua that keeps what the main file gives it, so a spec can read the overlay's snapshot.
local function new_overlay()
	local overlay = { enabled = false, options = nil }

	function overlay.init(_, options) overlay.options = options end
	function overlay.set_enabled(on, scale, opacity) overlay.enabled, overlay.scale, overlay.opacity = on, scale, opacity end
	function overlay.set_sections(sections) overlay.sections = sections end
	function overlay.update() end
	function overlay.shutdown() end

	return overlay
end

-- A stand-in for on_screen_message.lua that keeps whether it is on, how it looks, its timing, and every text it was asked to show.
local function new_on_screen_message()
	local on_screen_message = { enabled = false, look = nil, timing = nil, shown = {}, kinds = {} }

	function on_screen_message.init(_, options) on_screen_message.options = options end
	-- `names` keeps where each shown message's song name sits, or false for a message with none.
	on_screen_message.names = {}
	function on_screen_message.show(text, kind, name)
		on_screen_message.shown[#on_screen_message.shown + 1] = text
		on_screen_message.kinds[#on_screen_message.kinds + 1] = kind or "message"
		on_screen_message.names[#on_screen_message.names + 1] = name or false
	end
	-- The real module's 0.4 s fade in, then the hold and the fade out its timing sets.
	function on_screen_message.seconds_shown() return 0.4 + on_screen_message.timing[1] + on_screen_message.timing[2] end
	function on_screen_message.set_timing(hold_seconds, fade_out_seconds) on_screen_message.timing = { hold_seconds, fade_out_seconds } end
	function on_screen_message.set_enabled(on, look) on_screen_message.enabled, on_screen_message.look = on, look end
	function on_screen_message.set_shown_kinds(kinds) on_screen_message.shown_kinds = { notice = kinds.notice, error = kinds.error } end
	function on_screen_message.update() end
	function on_screen_message.shutdown() end

	return on_screen_message
end

-- A stand-in for Mods.lua.io over `texts`, which maps a file's name in the audio folder to its whole text.
-- A file whose name is true in `read_only` cannot be written, and no file can while `folder_exists()` is false.
local function new_audio_folder_io(texts, read_only, folder_exists)
	local function name_of(path)
		return path:sub(1, #AUDIO_FOLDER + 1) == AUDIO_FOLDER .. "/" and path:sub(#AUDIO_FOLDER + 2) or nil
	end

	return {
		open = function(path, mode)
			local name = name_of(path)
			if mode == "r" then
				if not name or texts[name] == nil then
					return nil, "no such file"
				end
				return {
					read = function() return texts[name] end,
					close = function() end,
				}
			end

			if not name or read_only[name] then
				return nil, "access denied"
			end
			if not folder_exists() then
				return nil, "no such file or directory"
			end
			texts[name] = ""
			return {
				write = function(_, ...) texts[name] = texts[name] .. table.concat({ ... }) end,
				close = function() end,
			}
		end,
	}
end

-- Options:
-- * `files`: each context's files for the library stand-in, as { name, duration } lists.
-- * `audio_files`: the mod's own files in the audio folder, such as settings.txt, by name, as their whole text.
--   Without it the mod reaches no file, as Mods.lua.io is left out.
-- * `read_only_files`: the names of those files that cannot be written, each true, which a spec can also change later.
-- * `without_audio_folder`: the audio folder does not exist until the mod creates it, as after an install through Vortex.
-- * `settings`: overrides of the mod's default settings, which every other setting reads as, as in the game.
-- * `turned_off`: the mod starts turned off in the mod options, as DMF reports with on_disabled(true).
-- * `audio_error`: Windows audio playback cannot start, for this reason.
-- * `log_open_error`: diagnostic.log could not be opened, for this reason.
-- * `tooltip_color_error`: the localization file could not color the tooltips, for this reason.
-- * `missing` and `refused_event`: what the game does not have, and the event it refuses, as FakeEngine.new() takes them.
-- * `real_dialogue`: the real dialogue.lua reads the game's managers, in place of its stand-in.
function MainHarness.new(options)
	options = options or {}

	local settings = {}
	for key, value in pairs(options.settings or {}) do
		settings[key] = value
	end

	local library = new_library(options.files or {})
	local client = new_audio_client()
	if options.audio_error then
		client.available = false
		client.error_text = options.audio_error
	end
	local loudness = new_loudness()
	local overlay = new_overlay()
	local on_screen_message = new_on_screen_message()
	local lines = {}
	local detail_lines = {} -- Those of `lines` that only Detailed Logging writes.
	local decoder = {} -- `log` is the logger the decoder got.
	local noop = function() end
	-- The next read the bosses stand-in returns, which bosses() sets.
	local boss_read = {}
	-- Whether a line plays that the music lowers for, which dialogue() sets.
	local dialogue_read = { is_playing = false }
	local read_only_files = options.read_only_files or {}
	local has_audio_folder = not options.without_audio_folder
	local function audio_folder_exists()
		return has_audio_folder
	end
	-- The next read the enemies stand-in returns, which fight() sets.
	local enemy_read = {}

	local engine = FakeEngine.new({
		settings = settings,
		metadata = { version = "0.0.0" },
		missing = options.missing,
		refused_event = options.refused_event,
		lua = options.audio_files and { io = new_audio_folder_io(options.audio_files, read_only_files, audio_folder_exists) },
		modules = {
			library = library,
			playlist = new_playlist(),
			audio_client = client.module,
			loudness = loudness,
			debug_overlay = overlay,
			on_screen_message = on_screen_message,
			loudness_meter = {},
			bosses = {
				init = noop,
				update = function()
					local bosses = boss_read.bosses
					boss_read.bosses = nil
					if bosses then
						return bosses, 0.25
					end
				end,
			},
			dialogue = {
				init = noop,
				update = function() return dialogue_read.is_playing end,
			},
			enemies = {
				init = noop,
				update = function()
					local enemies = enemy_read.enemies
					enemy_read.enemies = nil
					return enemies
				end,
			},
			diagnostic_log = {
				init = noop,
				close = noop,
				write = function(line) lines[#lines + 1] = line end,
				detail = function(line)
					lines[#lines + 1] = line
					detail_lines[#detail_lines + 1] = line
				end,
				folder = function() return "C:/AppData/Fatshark/Darktide/MusicReplacer" end,
				open_error = function() return options.log_open_error end,
			},
			native_ffi = {},
			song_file = { init = noop },
			media_decoder = { init = function(_, _, logger) decoder.log = logger end, shutdown = noop },
			audio_folders = {
				init = noop,
				available = function() return true end,
				create = function(folder) has_audio_folder = has_audio_folder or folder == AUDIO_FOLDER end,
			},
			xaudio = { init = noop },
			player = { init = noop },
		},
	})

	local harness = setmetatable({ engine = engine, mod = engine.mod, library = library, client = client, loudness = loudness, overlay = overlay,
		on_screen_message = on_screen_message, lines = lines, settings = settings, audio_files = options.audio_files, boss_read = boss_read,
		dialogue_read = dialogue_read, enemy_read = enemy_read, read_only_files = read_only_files,
		boss_kinds = engine:load("modules/situations/boss_kinds"), detail_lines = detail_lines, decoder = decoder }, MainHarness)

	if options.real_dialogue then
		engine.modules.dialogue = nil
	end
	engine.mod.tooltip_color_error = options.tooltip_color_error
	engine:load("MusicReplacer")
	if options.turned_off then
		harness.mod.on_disabled(true)
	else
		harness.mod.on_enabled(true)
	end
	harness.mod.on_all_mods_loaded()
	harness:tick(0)

	return harness
end

function MainHarness:tick(dt)
	self.mod.update(dt)
end

-- Hands the mod one read of the bosses alive, through its update, as bosses.lua does a few times a second.
-- Each boss is { unit, breed, distance }, and weakened when given. Its kind comes from its breed's real tags.
function MainHarness:bosses(bosses)
	for _, boss in ipairs(bosses) do
		boss.weakened = boss.weakened == true
		boss.kind = self.boss_kinds.of({ tags = BOSS_BREEDS[boss.breed] })
	end
	self.boss_read.bosses = bosses
	self:tick(0)
end

-- Starts or ends a line of dialogue that the music lowers for, as dialogue.lua reports it, and ticks once.
-- `seconds` is the tick's length, 0 when not given.
function MainHarness:dialogue(is_playing, seconds)
	self.dialogue_read.is_playing = is_playing
	self:tick(seconds or 0)
end

-- Hands the mod one read of the enemies after the team, through its update, as enemies.lua does twice a second.
-- A fight is three enemies 5 m away, which the default Combat Enemies and Combat Distance count, and no fight is none.
function MainHarness:fight(is_fighting)
	local enemy = { distance = 5, targets_you = false }
	self.enemy_read.enemies = is_fighting and { enemy, enemy, enemy } or {}
	self:tick(0)
end

-- Changes a setting the way DMF does, which calls the mod's on_setting_changed.
function MainHarness:set_setting(setting_id, value)
	self.settings[setting_id] = value
	self.mod.on_setting_changed(setting_id)
end

-- The last play the mod asked for, or nil.
function MainHarness:last_play()
	return self.client.plays[#self.client.plays]
end

-- The file the mod is playing, or nil.
function MainHarness:playing()
	return self.client.current and self.client.current.file_path
end

-- Ends the current song the way audio_client.lua does, after `seconds` of playing, as a file that could not play when `failed`.
-- `length`, if given, is the length the decoder found, which AudioClient.duration() reports once the song has ended.
function MainHarness:finish_song(seconds, failed, length)
	local current = self.client.current
	self.client.current = nil
	self.client.elapsed = seconds
	self.client.finished_duration = length
	current.opts.on_finished(failed == true)
end

-- Waits until the context settles, since situation_playback.lua's debounce needs 0.6 seconds of quiet.
function MainHarness:settle()
	self:wait(0.7)
end

-- The text of the last on-screen message the mod showed, or nil.
function MainHarness:last_on_screen_message()
	return self.on_screen_message.shown[#self.on_screen_message.shown]
end

-- True when a logged line contains `text`.
function MainHarness:logged(text)
	for _, line in ipairs(self.lines) do
		if line:find(text, 1, true) then
			return true
		end
	end
	return false
end

return MainHarness
