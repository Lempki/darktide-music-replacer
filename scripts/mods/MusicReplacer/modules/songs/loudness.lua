-- Measures every song's loudness in the background, so each can play at the level that brings it to TARGET_LUFS.
-- Measuring decodes a whole file, so it runs a little at a time, for at most MEASURE_MS per update, and frames stay smooth.
-- The results are kept in loudness.txt in the audio folder, so a song is measured once and the music files are never changed.
-- A copy of the audio folder brings its measurements along, also as a ZIP file.
-- A song is measured again once its file changes, which its size and write time show.
-- A song with no result is first compared byte for byte with the measured songs of its exact size, and a copy takes the original's result.
-- Reading two files costs far less than decoding one, and only identical files ever share a result.
-- A song keeps the level it started with, so one measured while it plays changes level only at its next start.

local Loudness = {}

-- The level most streaming services play music at. Most released music is mastered at or above it.
local TARGET_LUFS = -14

-- Raising a very quiet recording further mostly raises its hiss, so it plays a little below the others instead.
local MAX_BOOST_DB = 12

-- What a measured song can read: the meter's absolute gate leaves out anything below, and full-scale audio stays below the top.
local MIN_LUFS = -70
local MAX_LUFS = 10

-- One millisecond is the smallest step os.clock() takes on Windows, whose C runtime counts clock() in milliseconds.
-- It is also a small share of a frame, about 6 percent of one at 60 frames per second.
local MEASURE_MS = 1

-- Decoded per read. The time is checked only between reads, so a short chunk keeps an update from running far past MEASURE_MS.
local CHUNK_SECONDS = 0.05

local CACHE_FILE_NAME = "loudness.txt"

-- How the cache starts. The format number goes up whenever measuring changes, which discards older results.
-- Only this part is compared, so the rest of the header can be reworded without discarding any.
local CACHE_FORMAT = "# Music Replacer's loudness measurements, format 2:"
local CACHE_HEADER = CACHE_FORMAT .. " one per line as file size and write time, LUFS, peak, and song.\n"
	.. "# There is nothing to edit here. The mod writes the whole file again once it measures another song.\n"
	.. "# You can delete this file at any time. To measure every song again, delete it while the game is closed.\n"

-- How a ZIP file changes a song's write time, so the results of a shared audio folder still count on another PC.
-- It rounds the time to 2 seconds, up or down by the program that made it, and holds it in local time without the time zone.
-- Time zones lie a whole number of quarter hours apart, and at most 26 hours.
local ZIP_ROUNDING_SECONDS = 2
local TIME_ZONE_STEP_SECONDS = 15 * 60
local MAX_TIME_ZONE_GAP_SECONDS = 26 * 60 * 60

-- Windows counts write times in steps of 100 nanoseconds.
local WRITE_TIME_STEPS_PER_SECOND = 10000000

local _io = Mods and Mods.lua and Mods.lua.io
local _os = Mods and Mods.lua and Mods.lua.os

local log = function() end
local log_detail = function() end
local MediaDecoder = nil
local NativeFfi = nil
local LoudnessMeter = nil
local disk_path = function(file_path) return file_path end
local compare_files = function() return nil end -- path, other_path -> a comparison from AudioFolders.compare, or nil.
local is_removed = function() return false end -- file_path -> true for a song removed from rotation.
local cache_path = nil

local enabled = false
-- file_path -> { stamp, loudness, peak, is_from_file }. loudness is false for a song with no measurable loudness.
-- is_from_file is true for a result that loudness.txt had at launch.
local results = {}
local stamps = {} -- file_path -> its stamp at the last listing.
local failed = {} -- file_path -> the stamp it could not be measured at, so it is tried again only once the file changes.
-- File name and stamp -> the file_path whose result they came with.
-- A song copied into several folders keeps its name, size, and write time, so it is measured once.
local same_songs = {}
local pending = {} -- Files still to measure, in listing order.
-- The song being compared or measured: file_path, stamp, and ms.
-- While it is compared: candidates, the songs left to compare it with, and comparison, source, and source_stamp for the one compared now.
-- While it is measured: decoder, meter, buffer, samples, capacity, and block_align.
local active = nil
-- Songs of this batch that left the queue for good: measured, or taken over from a copy of a measured song.
-- A song also leaves for good when opening it, allocating its buffer, or reading it to its end fails.
local batch_done = 0
local measured_count = 0 -- Songs measured since the last summary line.
local measured_listeners = {}
local unsaved_count = 0 -- Songs measured since loudness.txt was last written.

-- Writing loudness.txt rewrites the whole file on the game's thread, so a first measuring of a large library writes it in batches.
-- It is also written once measuring is done, and on unload, so little is measured twice after a crash.
local SAVE_EVERY_SONGS = 10
local measured_ms = 0

-- Wall time in seconds, since the Windows C runtime's clock() counts elapsed time rather than CPU time.
-- It is nil where there is no clock, which measures one chunk per update.
local function clock()
	return _os and _os.clock and _os.clock() or nil
end

-- A file listed without a stamp could be any file, so it matches no other.
local function same_song_key(file_path, stamp)
	if not stamp or stamp == "" then
		return nil
	end
	return file_path:match("[^/]+$") .. "|" .. stamp
end

local function remember_song(file_path)
	local key = same_song_key(file_path, results[file_path].stamp)
	if key then
		same_songs[key] = file_path
	end
end

local function load_cache()
	if not (_io and cache_path) then
		return
	end

	local file = _io.open(cache_path, "r")
	if not file then
		return
	end

	local text = file:read("*a") or ""
	file:close()

	if text:sub(1, #CACHE_FORMAT) ~= CACHE_FORMAT then
		return
	end

	for line in text:gmatch("[^\r\n]+") do
		-- Columns are padded with spaces, and older files separate them with tabs.
		-- The file name is taken after exactly one separator, so a name that starts with a space keeps it.
		local stamp, loudness_text, peak_text, rest = line:match("^(%S*)%s+(%S+)%s+(%S+)(.*)$")
		local file_path = rest and (rest:match("^\t(.+)$") or rest:match("^  (.+)$"))
		local loudness = loudness_text ~= "silent" and tonumber(loudness_text) or false
		local peak = tonumber(peak_text)

		-- A line that a crash cut short or a hand edit broke is left out, so its song is measured again.
		-- The comparisons also reject NaN, and an out-of-range value would otherwise play the song at an absurd level.
		local usable = peak and peak >= 0 and peak <= 1
			and (loudness_text == "silent" or (loudness and loudness >= MIN_LUFS and loudness <= MAX_LUFS and peak > 0))
		if file_path and usable then
			results[file_path] = { stamp = stamp, loudness = loudness, peak = peak, is_from_file = true }
			remember_song(file_path)
		end
	end
end

-- Writes the results of the files listed now, which also drops deleted and changed files from the cache.
-- A song removed from rotation is not listed, but keeps its result, so it needs no measuring once it is restored.
local function save_cache()
	if not (_io and cache_path) then
		return
	end

	local file = _io.open(cache_path, "w")
	if not file then
		return
	end

	local file_paths = {}
	for file_path, result in pairs(results) do
		if stamps[file_path] == result.stamp or (stamps[file_path] == nil and is_removed(file_path)) then
			file_paths[#file_paths + 1] = file_path
		end
	end
	table.sort(file_paths)

	-- Every column but the last has a fixed width, so the file reads as a table.
	-- The file name comes last, since its length varies the most.
	local stamp_width = 0
	for _, file_path in ipairs(file_paths) do
		stamp_width = math.max(stamp_width, #results[file_path].stamp)
	end
	local line_format = "%-" .. stamp_width .. "s  %6s  %.5f  %s\n"

	file:write(CACHE_HEADER)
	for _, file_path in ipairs(file_paths) do
		local result = results[file_path]
		local loudness = result.loudness and string.format("%.2f", result.loudness) or "silent"
		file:write(string.format(line_format, result.stamp, loudness, result.peak, file_path))
	end
	file:close()
end

-- Songs still to measure, the one being measured included.
local function remaining_count()
	return #pending + (active and 1 or 0)
end

-- `file_path`'s result for its stamp at the last listing, or nil while it is not measured yet.
local function current_result(file_path)
	local result = results[file_path]
	if not result or result.stamp ~= stamps[file_path] then
		return nil
	end
	return result
end

-- Gives `file_path`, at its current stamp, the result of `source`, a song with the same audio.
local function take_result(file_path, source)
	local result = results[source]
	results[file_path] = { stamp = stamps[file_path], loudness = result.loudness, peak = result.peak }
	unsaved_count = unsaved_count + 1
	log_detail(string.format("[loudness] %s: the same file as %s", file_path, source))
end

-- Takes over the result of the same file in another folder, and tells whether there was one.
local function reuse_same_song(file_path)
	local stamp = stamps[file_path]
	local key = same_song_key(file_path, stamp)
	local source = key and same_songs[key]
	local result = source and results[source]
	if not result or result.stamp ~= stamp then
		return false
	end

	take_result(file_path, source)
	return true
end

local function file_size(stamp)
	return stamp and stamp:match("^(%d+):")
end

-- The write time in `stamp`, in seconds, or nil for a stamp without one.
local function write_seconds(stamp)
	local high, low = stamp:match("^%d+:(%d+):(%d+)$")
	return high and (tonumber(high) * 4294967296 + tonumber(low)) / WRITE_TIME_STEPS_PER_SECOND
end

-- True when a file with `stamp` can be the one with `other_stamp` after a ZIP file brought it here.
local function is_unzipped_copy(stamp, other_stamp)
	local seconds, other_seconds = write_seconds(stamp), write_seconds(other_stamp)
	if not seconds or not other_seconds or file_size(stamp) ~= file_size(other_stamp) then
		return false
	end

	local gap = math.abs(seconds - other_seconds)
	local past_step = gap % TIME_ZONE_STEP_SECONDS
	local off_step = math.min(past_step, TIME_ZONE_STEP_SECONDS - past_step)
	return gap <= MAX_TIME_ZONE_GAP_SECONDS + ZIP_ROUNDING_SECONDS and off_step <= ZIP_ROUNDING_SECONDS
end

-- Moves the result that loudness.txt had for `file_path` to `stamp`, when only a ZIP file changed the song's write time.
-- A result measured since the launch stays as it is, since a file that changed after that is another one.
local function keep_unzipped_result(file_path, stamp)
	local result = results[file_path]
	if not result or not result.is_from_file or result.stamp == stamp or not is_unzipped_copy(stamp, result.stamp) then
		return
	end

	result.stamp = stamp
	remember_song(file_path)
	unsaved_count = unsaved_count + 1
	log_detail(string.format("[loudness] %s: the same file with the write time of a ZIP file", file_path))
end

-- The listed songs with a result for their current file and exactly the size of `file_path`, in path order.
-- Only these can be byte-for-byte copies of it.
local function same_size_songs(file_path)
	local candidates = {}
	local size = file_size(stamps[file_path])
	if not size then
		return candidates
	end

	for other_path, stamp in pairs(stamps) do
		if other_path ~= file_path and file_size(stamp) == size and current_result(other_path) then
			candidates[#candidates + 1] = other_path
		end
	end
	table.sort(candidates)
	return candidates
end

local function decibels(scale)
	return scale > 0 and 20 * math.log10(scale) or -math.huge
end

local function stop_active()
	if active then
		if active.comparison then
			active.comparison:close()
		end
		if active.decoder then
			active.decoder:close()
			NativeFfi.free(active.buffer)
		end
		active = nil
	end
end

-- Writes loudness.txt every SAVE_EVERY_SONGS songs, and once nothing is left to measure, also the summary line.
local function check_batch_end()
	local is_batch_over = remaining_count() == 0
	if unsaved_count > 0 and (unsaved_count >= SAVE_EVERY_SONGS or is_batch_over) then
		unsaved_count = 0
		save_cache()
	end

	if is_batch_over and measured_count > 0 then
		log(string.format("[loudness] measured %d song(s), %.1f s of measuring spread over the updates", measured_count, measured_ms / 1000))
		local count = measured_count
		measured_count = 0
		measured_ms = 0
		for _, listener in ipairs(measured_listeners) do
			listener(count)
		end
	end
end

-- Counts a song that left the queue for good, whether measured, taken over from the same file, or given up on.
-- The last one of a batch writes loudness.txt and the summary line, however it ended.
local function song_done()
	batch_done = batch_done + 1
	check_batch_end()
end

local function finish_active()
	local meter = active.meter
	local loudness = meter:loudness()
	local peak = meter:peak()
	results[active.file_path] = { stamp = active.stamp, loudness = loudness or false, peak = peak }
	remember_song(active.file_path)

	log_detail(string.format("[loudness] %s: %s, peak %.1f dBFS, %.0f ms",
		active.file_path, loudness and string.format("%.1f LUFS", loudness) or "no measurable loudness", decibels(peak), active.ms))

	measured_count = measured_count + 1
	measured_ms = measured_ms + active.ms
	unsaved_count = unsaved_count + 1
	stop_active()
	song_done()
end

-- A song whose reading stopped partway would keep the loudness of only its first part, so it keeps no result.
-- It is tried again once its file changes, or on Rescan Audio Folders, like a song that could not be opened.
local function give_up_active(reason)
	log_detail(string.format("[loudness] %s could not be measured: %s", active.file_path, reason))
	failed[active.file_path] = active.stamp
	stop_active()
	song_done()
end

-- Takes the first file of `folder` out of `pending`, or returns nil.
-- A context's folder includes its override folders, since their paths start with the context's.
local function take_from_folder(folder)
	if not folder then
		return nil
	end
	local prefix = folder .. "/"
	for index, file_path in ipairs(pending) do
		if file_path:sub(1, #prefix) == prefix then
			return table.remove(pending, index)
		end
	end
	return nil
end

-- Takes the next file to measure out of `pending`.
-- The song playing now comes first, then the rest of the folder it plays from, then the rest of its context's folder.
local function take_next(playing_file_path, playing_folder, playing_context)
	for index, file_path in ipairs(pending) do
		if file_path == playing_file_path then
			return table.remove(pending, index)
		end
	end
	return take_from_folder(playing_folder) or take_from_folder(playing_context) or table.remove(pending, 1)
end

-- Opens the active song's decoder and read buffer, so measuring can start.
local function open_active()
	local decoder, err = MediaDecoder.open(disk_path(active.file_path))
	if not decoder then
		give_up_active(tostring(err))
		return
	end

	local format = decoder.format
	local capacity = math.floor(format.nSamplesPerSec * CHUNK_SECONDS) * format.nBlockAlign
	local buffer = NativeFfi.alloc(capacity)
	if not buffer then
		decoder:close()
		log(string.format("[loudness] Windows gave no memory to measure %s, so the song plays at its own level", active.file_path))
		give_up_active("no memory for its read buffer")
		return
	end

	active.decoder = decoder
	active.meter = LoudnessMeter.new(format.nSamplesPerSec, format.nChannels)
	active.buffer = buffer
	active.samples = NativeFfi.ffi.cast("int16_t *", buffer)
	active.capacity = capacity
	active.block_align = format.nBlockAlign
end

-- A song with measured songs of its exact size is compared with them first, from the next update on.
-- Any other song is opened for measuring at once.
local function start(file_path)
	-- The same file in another folder can have been measured since this one was queued.
	if reuse_same_song(file_path) then
		song_done()
		return
	end

	active = { file_path = file_path, stamp = stamps[file_path], ms = 0 }
	local candidates = same_size_songs(file_path)
	if #candidates > 0 then
		active.candidates = candidates
	else
		open_active()
	end
end

-- Compares the active song with the songs of its size, for at most MEASURE_MS, and returns once the time is up.
-- An identical one gives it its result. A song that cannot be opened, or that changed since it was picked, counts as different.
-- Once none is left, the active song is opened for measuring in an update of its own, since opening alone can take a few milliseconds.
local function compare_active(started)
	repeat
		if not active.comparison then
			local source = table.remove(active.candidates, 1)
			if not source then
				active.candidates = nil
				return
			end

			active.comparison = compare_files(disk_path(active.file_path), disk_path(source))
			active.source = source
			active.source_stamp = stamps[source]
		end

		local same = false
		if active.comparison then
			same = active.comparison:step()
		end

		if same ~= nil then
			if active.comparison then
				active.comparison:close()
				active.comparison = nil
			end

			local source = active.source
			if same and stamps[source] == active.source_stamp and current_result(source) then
				take_result(active.file_path, source)
				stop_active()
				song_done()
				return
			end
		end
	until not started or (clock() - started) * 1000 >= MEASURE_MS
end

-- options: log, detail, media_decoder, native_ffi, and loudness_meter, which are loaded and initialized modules.
-- options.disk_path(file_path) turns a library path into a path on disk, and options.folder is where loudness.txt goes.
-- options.compare_files(path, other_path), if given, is AudioFolders.compare, which finds copies of measured songs.
-- options.is_removed(file_path), if given, is true for a song removed from rotation, whose result loudness.txt keeps.
function Loudness.init(options)
	log = options.log or log
	log_detail = options.detail or log_detail
	MediaDecoder = options.media_decoder
	NativeFfi = options.native_ffi
	LoudnessMeter = options.loudness_meter
	disk_path = options.disk_path or disk_path
	compare_files = options.compare_files or compare_files
	is_removed = options.is_removed or is_removed
	cache_path = options.folder and (options.folder .. "/" .. CACHE_FILE_NAME)
	load_cache()
end

-- Registers a function to call with how many songs were measured, once measuring has nothing left to do.
-- Songs taken over from a copy of a measured song, and songs that could not be measured, are not counted.
-- Nothing calls it when no song needed measuring.
function Loudness.on_measured(listener)
	measured_listeners[#measured_listeners + 1] = listener
end

-- Turns evening out on or off. Measuring only runs while it is on.
function Loudness.set_enabled(on)
	enabled = on == true
	if not enabled and active then
		table.insert(pending, 1, active.file_path)
		stop_active()
	end
end

-- Stops measuring `file_path` and takes it out of the queue, as for a song just removed from rotation.
-- The next listing leaves it out anyway, but measuring it until then would be wasted, and it would count in the progress.
function Loudness.forget(file_path)
	for index = #pending, 1, -1 do
		if pending[index] == file_path then
			table.remove(pending, index)
		end
	end

	if active and active.file_path == file_path then
		stop_active()
	end

	-- The forgotten song can be the batch's last, so the batch ends here as it would after a measured one.
	-- It does not count as done, since it left the progress altogether.
	check_batch_end()
end

-- Forgets every song that could not be measured, so the next listing queues them again even though their files are unchanged.
-- Rescan Audio Folders is how a player asks to retry a song, which can have failed for a passing reason, such as a locked file.
function Loudness.forget_failures()
	failed = {}
end

-- Takes a listing from Library.on_listed: every file as { file_path, stamp }.
-- Files with no result for their current stamp are measured, and a file that changed while it was measured starts over.
-- A listing that brings songs to measure once nothing is left starts a new batch, whose progress counts from 0.
function Loudness.set_files(entries)
	if remaining_count() == 0 then
		batch_done = 0
	end

	stamps = {}
	pending = {}

	for _, entry in ipairs(entries) do
		stamps[entry.file_path] = entry.stamp
		keep_unzipped_result(entry.file_path, entry.stamp)
		local result = results[entry.file_path]
		local measuring = active and active.file_path == entry.file_path and active.stamp == entry.stamp
		local is_new = not measuring and not (result and result.stamp == entry.stamp) and failed[entry.file_path] ~= entry.stamp
		if is_new and not reuse_same_song(entry.file_path) then
			pending[#pending + 1] = entry.file_path
		end
	end

	if active and stamps[active.file_path] ~= active.stamp then
		stop_active()
	end

	-- A listing can leave nothing to measure, such as when the song being measured was the last and its file is gone.
	-- The batch then ends here, and results taken over from copies are written too.
	check_batch_end()
end

-- Call every update. Measures for at most MEASURE_MS, starting with the song playing now, then its folder's and its context's songs.
-- Each argument can be nil, as while the game's music plays.
-- Opening a file takes an update of its own, since opening alone can take a few milliseconds.
function Loudness.update(playing_file_path, playing_folder, playing_context)
	if not enabled or not (MediaDecoder and MediaDecoder.available()) then
		return
	end

	local started = clock()

	if not active then
		if #pending > 0 then
			start(take_next(playing_file_path, playing_folder, playing_context))
			if active and started then
				active.ms = (clock() - started) * 1000
			end
		end
		return
	end

	if active.candidates or not active.decoder then
		if active.candidates then
			compare_active(started)
		else
			open_active()
		end
		if active and started then
			active.ms = active.ms + (clock() - started) * 1000
		end
		return
	end

	repeat
		local bytes = active.decoder:read_into(active.buffer, active.capacity)
		if bytes > 0 then
			active.meter:add(active.samples, math.floor(bytes / active.block_align))
		end

		-- The decoder writes less than asked only once reading stopped, at the end of the file or before it.
		if bytes < active.capacity then
			if started then
				active.ms = active.ms + (clock() - started) * 1000
			end
			local failure = active.decoder:read_failure()
			if failure then
				give_up_active(failure)
			else
				finish_active()
			end
			return
		end
	until not started or (clock() - started) * 1000 >= MEASURE_MS

	if started then
		active.ms = active.ms + (clock() - started) * 1000
	end
end

-- The volume scale `file_path` plays at: 1 while evening out is off or the song is not measured yet.
function Loudness.level(file_path)
	if not enabled then
		return 1
	end

	local result = current_result(file_path)
	if not result then
		return 1
	end

	return LoudnessMeter.level(result.loudness or nil, result.peak, TARGET_LUFS, MAX_BOOST_DB)
end

-- How `file_path`'s level was set, for the log, or nil while evening out is off.
function Loudness.describe(file_path)
	if not enabled then
		return nil
	end

	local result = current_result(file_path)
	if not result then
		return "loudness not measured yet"
	end
	if not result.loudness then
		return "no measurable loudness"
	end

	return string.format("%.1f LUFS, %+.1f dB", result.loudness, decibels(Loudness.level(file_path)))
end

-- Whether `file_path` has a result for its current file, which a song with no measurable loudness also has.
function Loudness.is_measured(file_path)
	return current_result(file_path) ~= nil
end

-- The current batch's progress as done, total: songs measured or given up on, and those plus the songs still to measure.
-- Songs measured before the batch began are not counted, and a listing during a batch keeps the done count.
-- It is nil while evening out is off or the decoder is unavailable, since the count cannot move then.
-- It is also nil once nothing is left to measure.
function Loudness.progress()
	if not enabled or not (MediaDecoder and MediaDecoder.available()) then
		return nil
	end

	local remaining = remaining_count()
	if remaining == 0 then
		return nil
	end

	return batch_done, batch_done + remaining
end

-- Call from the main mod file's mod.on_unload.
function Loudness.shutdown()
	stop_active()

	if unsaved_count > 0 then
		unsaved_count = 0
		save_cache()
	end
end

return Loudness
