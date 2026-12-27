-- Pins media_decoder.lua's own logic with a fake Media Foundation source reader: where reading starts after a seek.
-- It also pins how a file Windows refuses plays from memory instead, which length a song has, and how its real length is counted.
-- The Windows calls underneath are checked outside the specs with tools/player_demo.lua.

local ffi = require("ffi")
local FakeEngine = require("tests.helpers.fake_engine")

local SAMPLE_RATE = 1000 -- Mono 16-bit, so a frame is 2 bytes and 1 ms.
local CHUNK_FRAMES = 100 -- Each sample the reader brings is 0.1 s.
local HUNDRED_NANOSECONDS = 10000000

-- The C declarations are made once per test run, since declaring a type twice is an error.
local declared = {}
local function declare(text)
	if not declared[text] then
		declared[text] = true
		ffi.cdef(text)
	end
end

-- The types media_decoder.lua expects native_ffi.lua to have declared.
local NATIVE_TYPES = [[
typedef struct { uint32_t Data1; uint16_t Data2; uint16_t Data3; uint8_t Data4[8]; } MusicReplacer_GUID;
#pragma pack(push, 1)
typedef struct {
	uint16_t wFormatTag;
	uint16_t nChannels;
	uint32_t nSamplesPerSec;
	uint32_t nAvgBytesPerSec;
	uint16_t nBlockAlign;
	uint16_t wBitsPerSample;
	uint16_t cbSize;
} MusicReplacer_WAVEFORMATEX;
#pragma pack(pop)
]]

-- Returns media_decoder.lua initialized with a fake reader over a file of `seconds`, whose every frame holds its own index.
-- A seek lands at the start of the chunk before the one the asked position is in, as Media Foundation lands at or before it.
-- A seek past the file's length is refused, as Media Foundation refuses one.
-- With `windows.refuses` set, no file opens by its path. `windows.calls` lists what the decoder tried.
-- `windows.sample_rate` is the rate of the file's audio, SAMPLE_RATE by default.
-- With `windows.no_memory` set, no memory can be allocated, and with `windows.sample_error`, no sample hands over its audio.
-- `windows.lines` lists what the decoder logged.
-- `windows.asked_positions` lists the positions the decoder asked for, in seconds.
-- `windows.gives_seconds` is the length Windows gives, the file's own by default.
-- With 0, a seek back to the start works but no audio comes after it, as in a FLAC file that Windows gives 0 seconds.
-- `windows.open_readers` counts the readers that are open, and `windows.reads` the pieces read from all of them.
-- `windows.open_samples` counts the pieces that were read and not released yet.
-- From `windows.changes_at` seconds on, the file's audio has the rate `windows.changed_rate`, as in an mp3 that mixes sample rates.
-- With `windows.read_error` set, reading fails with it from then on, and with `windows.no_times`, no piece tells how long it plays.
-- `windows.stated_seconds` is the length a FLAC file states, as song_file.lua reads it.
-- `windows.has_cover` lets the stand-in for song_file.lua hand over a song, and `windows.reason` is why it cannot.
local function load_decoder(seconds, windows)
	declare(NATIVE_TYPES)
	windows = windows or {}
	windows.calls = {}
	windows.lines = {}
	windows.asked_positions = {}
	windows.open_readers = 0
	windows.reads = 0
	windows.open_samples = 0
	local given_seconds = windows.gives_seconds or seconds
	local function note(call)
		windows.calls[#windows.calls + 1] = call
	end

	local anchors = {} -- Keeps the memory behind the fake objects alive.
	local objects = {} -- Each fake COM object's vtable slots, by its address.

	local function address(pointer)
		return tonumber(ffi.cast("uintptr_t", pointer))
	end
	local function new_object(slots)
		local memory = ffi.new("uint8_t[1]")
		anchors[#anchors + 1] = memory
		local pointer = ffi.cast("void *", memory)
		objects[address(pointer)] = slots
		return pointer
	end
	local function succeed()
		return 0
	end

	local total_frames = seconds * SAMPLE_RATE

	local format = ffi.new("MusicReplacer_WAVEFORMATEX")
	format.nChannels = 1
	format.nSamplesPerSec = SAMPLE_RATE

	local function new_sample(samples, frames)
		local buffer = new_object({
			[3] = function(data, _, length) -- IMFMediaBuffer::Lock
				data[0] = ffi.cast("uint8_t *", samples)
				length[0] = frames * 2
				return 0
			end,
			[4] = succeed,
		})
		windows.open_samples = windows.open_samples + 1
		return new_object({
			[2] = function() windows.open_samples = windows.open_samples - 1 return 0 end, -- IUnknown::Release
			[37] = function(duration) -- IMFSample::GetSampleDuration
				duration[0] = frames * HUNDRED_NANOSECONDS / SAMPLE_RATE
				return windows.no_times and -1 or 0
			end,
			[41] = function(out) out[0] = buffer return windows.sample_error or 0 end, -- IMFSample::ConvertToContiguousBuffer
		})
	end

	local next_frames = {} -- The frame each open reader reads next, by the reader's address.

	-- IMFSourceReader::ReadSample, which brings the reader's next chunk with its time stamp.
	local function read_sample(reader, _, _, _, flags, timestamp, sample_out)
		local next_frame = next_frames[address(reader)]
		windows.reads = windows.reads + 1
		flags[0] = 0
		sample_out[0] = nil
		if windows.read_error then
			return windows.read_error
		end
		if next_frame >= total_frames then
			flags[0] = 0x2
			return 0
		end
		if windows.changes_at and next_frame >= windows.changes_at * SAMPLE_RATE and windows.sample_rate ~= windows.changed_rate then
			windows.sample_rate = windows.changed_rate
			flags[0] = 0x20
		end

		local frames = math.min(CHUNK_FRAMES, total_frames - next_frame)
		local samples = ffi.new("int16_t[?]", frames)
		for index = 0, frames - 1 do
			samples[index] = next_frame + index
		end
		anchors[#anchors + 1] = samples

		timestamp[0] = next_frame * HUNDRED_NANOSECONDS / SAMPLE_RATE
		sample_out[0] = new_sample(samples, frames)
		next_frames[address(reader)] = next_frame + frames
		return 0
	end

	-- A new reader starts at the file's start.
	local function open_reader(out)
		local reader
		reader = new_object({
			[4] = succeed, -- SetStreamSelection
			[6] = function(_, format_out) format_out[0] = new_object({}) return 0 end, -- GetCurrentMediaType
			[7] = succeed, -- SetCurrentMediaType
			[8] = function(_, position) -- SetCurrentPosition
				windows.asked_positions[#windows.asked_positions + 1] = tonumber(position.value) / HUNDRED_NANOSECONDS
				if tonumber(position.value) > given_seconds * HUNDRED_NANOSECONDS then
					return -1
				end
				if given_seconds == 0 then
					next_frames[address(reader)] = total_frames
					return 0
				end
				local asked_chunk = math.floor(tonumber(position.value) * SAMPLE_RATE / HUNDRED_NANOSECONDS / CHUNK_FRAMES)
				next_frames[address(reader)] = math.max(0, asked_chunk - 1) * CHUNK_FRAMES
				return 0
			end,
			[12] = function(_, _, value) value.value = given_seconds * HUNDRED_NANOSECONDS return 0 end, -- GetPresentationAttribute
		})
		out[0] = reader
		next_frames[address(reader)] = 0
		windows.open_readers = windows.open_readers + 1
		return 0
	end

	local fake_ffi = setmetatable({
		load = function(name)
			if name == "mfplat" then
				return {
					MusicReplacer_MFStartup = succeed,
					MusicReplacer_MFShutdown = succeed,
					MusicReplacer_MFCreateMediaType = function(out)
						out[0] = new_object({ [21] = succeed, [24] = succeed })
						return 0
					end,
					MusicReplacer_MFCreateWaveFormatExFromMFMediaType = function(_, format_out)
						format.nSamplesPerSec = windows.sample_rate or SAMPLE_RATE
						format_out[0] = format
						return 0
					end,
					MusicReplacer_MFCreateMFByteStreamOnStream = function(_, out)
						local attributes = new_object({
							[25] = function(_, value) windows.content_type = value return 0 end, -- IMFAttributes::SetString
						})
						out[0] = new_object({ [0] = function(_, queried) queried[0] = attributes return 0 end }) -- QueryInterface
						return 0
					end,
				}
			end
			return {
				MusicReplacer_MFCreateSourceReaderFromURL = function(path, _, out)
					note("open " .. path)
					if windows.refuses then
						return -1
					end
					return open_reader(out)
				end,
				MusicReplacer_MFCreateSourceReaderFromByteStream = function(_, _, out)
					note("open from memory as " .. windows.content_type)
					if windows.refuses_memory then
						return -2
					end
					return open_reader(out)
				end,
			}
		end,
	}, { __index = ffi })

	local native_ffi = {
		ffi = fake_ffi,
		load = function() return true end,
		define = declare,
		ensure_com = function() end,
		succeeded = function(hresult) return hresult >= 0 end,
		hex = tostring,
		guid = function() return ffi.new("MusicReplacer_GUID") end,
		wide = function(text) return text end,
		wide_full_path = function(path) return path end,
		ole32 = function() return { MusicReplacer_CoTaskMemFree = function() end } end,
		call = function(object, index, _, ...)
			if index == 2 then -- IUnknown::Release
				if next_frames[address(object)] then
					windows.open_readers = windows.open_readers - 1
				end
				local release = objects[address(object)] and objects[address(object)][2]
				return release and release() or 0
			end
			return objects[address(object)][index](...)
		end,
		method = function() return read_sample end,
		alloc = function(bytes)
			if windows.no_memory then
				return nil
			end
			local memory = ffi.new("uint8_t[?]", bytes)
			anchors[#anchors + 1] = memory
			return memory
		end,
		free = function(memory)
			if memory ~= nil and memory == windows.memory then
				note("free")
			end
		end,
		shlwapi = function()
			return { MusicReplacer_SHCreateMemStream = function() return new_object({}) end }
		end,
	}
	native_ffi.release = function(object) native_ffi.call(object, 2) end

	local MediaDecoder = FakeEngine.new():load("modules/windows/media_decoder")
	MediaDecoder.init(native_ffi, {
		load = function(path, max_flac_bytes)
			note(string.format("load %s of %s", max_flac_bytes and "the start" or "all", path))
			if windows.has_cover then
				windows.memory = {}
				return windows.memory, 1000, "audio/flac"
			end
			return nil, windows.reason
		end,
		flac_seconds = function() return windows.stated_seconds end,
	}, function(line) windows.lines[#windows.lines + 1] = line end)
	return MediaDecoder
end

-- Reads `frames` frames in one go, and returns the first frame's index and the bytes read.
local function read_frames(decoder, frames)
	local buffer = ffi.new("int16_t[?]", frames)
	local bytes = decoder:read_into(ffi.cast("uint8_t *", buffer), frames * 2)
	return buffer[0], bytes
end

describe("media_decoder.lua", function()
	it("reads from the file's start", function()
		local decoder = load_decoder(1).open("a.mp3")

		assert_deep_equal({ read_frames(decoder, 50) }, { 0, 100 })
	end)

	it("starts reading at the asked position when the seek lands before it", function()
		local decoder = load_decoder(1).open("a.mp3")

		assert_equal(decoder:seek(0.25), true)

		assert_deep_equal({ read_frames(decoder, 50) }, { 250, 100 })
	end)

	it("keeps every chunk whole once reading has reached the asked position", function()
		local decoder = load_decoder(1).open("a.mp3")
		decoder:seek(0.25)
		read_frames(decoder, 50)

		assert_deep_equal({ read_frames(decoder, 100) }, { 300, 200 })
	end)

	it("ends a song where its audio changes to another rate, and lets go of every piece, the one it drops included", function()
		local windows = { changes_at = 0.5, changed_rate = 500 }
		local decoder = load_decoder(1, windows).open("a.mp3")

		assert_deep_equal({ read_frames(decoder, 1000) }, { 0, 1000 })

		assert_equal(decoder:at_end(), true)
		assert_equal(decoder:read_failure(), nil)
		assert_equal(decoder:seek(0), false)
		assert_equal(windows.open_samples, 0)
	end)

	it("starts at the file's start again after a seek to 0", function()
		local decoder = load_decoder(1).open("a.mp3")
		read_frames(decoder, 300)

		assert_equal(decoder:seek(0), true)

		assert_deep_equal({ read_frames(decoder, 50) }, { 0, 100 })
	end)

	it("reads on from the file's start when Windows refuses the first seek", function()
		local decoder = load_decoder(1).open("a.mp3")

		assert_equal(decoder:seek(1.5), false)

		assert_deep_equal({ read_frames(decoder, 50) }, { 0, 100 })
		assert_equal(decoder:read_failure(), nil)
	end)

	it("refuses a position past the length Windows gives without asking Windows, whatever length the file states", function()
		-- Windows gives a FLAC song that states no length 0 seconds, and never returns from reading on after refusing a position in it.
		local cases = {
			{ windows_gives = 3, states = 3.7, asks_for = 3.5, opens_at = 3, then_asked = { 3 } },
			{ windows_gives = 0, states = nil, asks_for = 0.5, opens_at = 0, then_asked = {} },
		}
		for index, case in ipairs(cases) do
			local windows = { stated_seconds = case.states }
			local decoder = load_decoder(case.windows_gives, windows).open("a.flac")

			assert_equal(decoder:seek(case.asks_for), false, index)
			assert_deep_equal(windows.asked_positions, {})

			assert_equal(decoder:seek(case.opens_at), true, index)
			assert_deep_equal(windows.asked_positions, case.then_asked)
		end
	end)

	it("opens a song that Windows gives 0 seconds again to go back to its start, from memory too, and no other song", function()
		local cases = {
			{ gives_seconds = 0, opened_again = { "open a.flac" } },
			{ gives_seconds = 0, refuses = true, has_cover = true,
				opened_again = { "load all of a.flac", "open from memory as audio/flac", "free" } },
			{ gives_seconds = 0.5, opened_again = {} },
		}
		for index, windows in ipairs(cases) do
			local decoder = load_decoder(1, windows).open("a.flac")
			assert_deep_equal({ index, read_frames(decoder, 1100) }, { index, 0, 2000 })
			windows.calls = {}

			assert_equal(decoder:seek(0), true, index)

			assert_deep_equal({ index, read_frames(decoder, 1100) }, { index, 0, 2000 })
			assert_deep_equal(windows.calls, windows.opened_again)
			assert_equal(windows.open_readers, 1, index)
			decoder:close()
			assert_equal(windows.open_readers, 0, index)
		end
	end)

	it("does not go back to the start of a song that no longer opens, or that another format has replaced", function()
		for index, change in ipairs({ { refuses = true }, { sample_rate = SAMPLE_RATE * 2 } }) do
			local windows = { gives_seconds = 0 }
			local decoder = load_decoder(1, windows).open("a.flac")
			read_frames(decoder, 1100)
			windows.refuses, windows.sample_rate = change.refuses, change.sample_rate

			assert_equal(decoder:seek(0), false, index)

			assert_equal(decoder:at_end(), true, index)
			assert_equal(windows.open_readers, 1, index)
		end
	end)

	it("opens a file by its path when Windows takes it", function()
		local windows = { has_cover = true }

		load_decoder(1, windows).open("a.flac")

		assert_deep_equal(windows.calls, { "open a.flac" })
	end)

	it("plays a file Windows refuses from memory without its cover image, and frees that memory", function()
		local windows = { refuses = true, has_cover = true }
		local decoder = load_decoder(1, windows).open("a.flac")

		assert_deep_equal({ read_frames(decoder, 50) }, { 0, 100 })
		assert_deep_equal(windows.calls, { "open a.flac", "load all of a.flac", "open from memory as audio/flac", "free" })
	end)

	it("goes straight to memory the next time a refused file opens", function()
		local windows = { refuses = true, has_cover = true }
		local MediaDecoder = load_decoder(1, windows)
		MediaDecoder.duration("a.flac")

		MediaDecoder.open("a.flac")

		assert_deep_equal(windows.calls, {
			"open a.flac", "load the start of a.flac", "open from memory as audio/flac", "free",
			"load all of a.flac", "open from memory as audio/flac", "free",
		})
	end)

	it("opens a refused file by its path again once its cover image is gone", function()
		local windows = { refuses = true, has_cover = true }
		local MediaDecoder = load_decoder(1, windows)
		MediaDecoder.open("a.flac")
		windows.refuses, windows.has_cover = false, false

		local first, second = MediaDecoder.open("a.flac"), MediaDecoder.open("a.flac")

		assert_deep_equal({ first ~= nil, second ~= nil }, { true, true })
		assert_deep_equal(windows.calls, {
			"open a.flac", "load all of a.flac", "open from memory as audio/flac", "free",
			"load all of a.flac", "open a.flac",
			"open a.flac",
		})
	end)

	it("gives the duration of a refused file from its start", function()
		assert_equal(load_decoder(3, { refuses = true, has_cover = true }).duration("a.flac"), 3)
	end)

	it("takes the exact length a FLAC file states over the one Windows rounds down", function()
		local MediaDecoder = load_decoder(3, { stated_seconds = 3.7 })

		assert_deep_equal({ MediaDecoder.open("a.flac").duration, MediaDecoder.duration("a.flac") }, { 3.7, 3.7 })
	end)

	it("knows no length for a song that Windows gives 0 seconds, and still opens it", function()
		local MediaDecoder = load_decoder(0)

		assert_equal(MediaDecoder.open("a.flac").duration, nil)
		assert_deep_equal({ MediaDecoder.duration("a.flac") }, {})
	end)

	it("tells which lengths are only estimates: those of .mp3 and .aac files, unless they hold a FLAC song that states its own", function()
		local cases = {
			{ path = "a.mp3", is_estimate = true },
			{ path = "folder.wav/A.AAC", is_estimate = true },
			{ path = "a.m4a", is_estimate = false },
			{ path = "a.flac", is_estimate = false },
			{ path = "a.mp3", stated_seconds = 3.7, is_estimate = false },
		}
		for _, case in ipairs(cases) do
			local decoder = load_decoder(3, { stated_seconds = case.stated_seconds }).open(case.path)

			assert_equal(decoder.duration_is_estimate, case.is_estimate, case.path)
		end
	end)

	-- Counts to the end, and returns the steps that took and the length it found.
	local function count_to_end(count)
		for steps = 1, 100 do
			local is_over, seconds = count:step()
			if is_over then
				return steps, seconds
			end
			assert_equal(seconds, nil)
		end
		error("the count never ends")
	end

	it("counts a song's real length a few pieces at a time, from memory too, and leaves the decoder where it was", function()
		for _, windows in ipairs({ { gives_seconds = 2 }, { gives_seconds = 9, refuses = true, has_cover = true } }) do
			local decoder = load_decoder(5.05, windows).open("a.mp3")
			read_frames(decoder, 100)
			local count = decoder:count_length()
			assert_equal(windows.open_readers, 2)
			windows.reads = 0

			assert_deep_equal({ count:step() }, { false })
			assert_equal(windows.reads, 20)
			assert_deep_equal({ count_to_end(count) }, { 2, 5.05 })

			count:close()
			count:close()
			assert_equal(windows.open_readers, 1)
			assert_equal(windows.open_samples, 0)
			assert_deep_equal({ read_frames(decoder, 50) }, { 100, 100 })
		end
	end)

	it("logs a counted length that is more than a second off the one Windows gives", function()
		for given, line in pairs({
			[2] = "[decoder] a.mp3 is 5.0 s long, not the 2.0 s Windows gives it",
			[6.5] = "[decoder] a.mp3 is 5.0 s long, not the 6.5 s Windows gives it",
			[4.5] = false,
		}) do
			local windows = { gives_seconds = given }

			count_to_end(load_decoder(5, windows).open("a.mp3"):count_length())

			assert_deep_equal(windows.lines, { line or nil })
		end
	end)

	it("counts no length for a file that stops partway or whose pieces have no times", function()
		local stops = {}
		local count = load_decoder(5, stops).open("a.mp3"):count_length()
		count:step()
		stops.read_error = -9
		assert_deep_equal({ count_to_end(count) }, { 1 })

		assert_deep_equal({ count_to_end(load_decoder(5, { no_times = true }).open("a.mp3"):count_length()) }, { 3 })
	end)

	it("starts no count for a file that does not open again", function()
		local windows = {}
		local decoder = load_decoder(5, windows).open("a.mp3")
		windows.refuses = true

		assert_equal(decoder:count_length(), nil)
		assert_equal(windows.open_readers, 1)
	end)

	it("says why a file cannot be opened", function()
		local known = load_decoder(1, { refuses = true, reason = "it is an Ogg file" })
		local unknown = load_decoder(1, { refuses = true })
		local broken = load_decoder(1, { refuses = true, has_cover = true, refuses_memory = true })

		assert_deep_equal({
			select(2, known.open("a.flac")), select(2, known.duration("a.flac")),
			select(2, unknown.open("a.flac")), select(2, broken.open("a.flac")),
		}, {
			"opening the file failed with -1, since it is an Ogg file", "opening the file failed with -1, since it is an Ogg file",
			"opening the file failed with -1", "opening the file failed with -1",
		})
	end)

	it("leaves out a piece Windows gave no memory for, reads on after it, and logs only the first", function()
		local windows = { no_memory = true }
		local MediaDecoder = load_decoder(1, windows)
		local decoder = MediaDecoder.open("a.mp3")

		assert_deep_equal({ read_frames(decoder, 50) }, { 100, 100 })
		assert_deep_equal({ read_frames(decoder, 50) }, { 200, 100 })
		MediaDecoder.open("b.mp3")

		assert_equal(decoder:read_failure(), nil)
		assert_deep_equal(windows.lines, {
			"[decoder] Windows gave no memory for 100.0 ms of audio (0.2 KB), so that piece of a.mp3 is left out. "
				.. "A song that plays skips ahead there. Further pieces left out are not logged.",
		})
	end)

	it("logs a piece Windows could not hand over", function()
		local windows = {}
		local decoder = load_decoder(1, windows).open("a.mp3")
		windows.sample_error = -7

		assert_deep_equal({ read_frames(decoder, 150) }, { 0, 200 })

		assert_deep_equal(windows.lines, {
			"[decoder] Windows could not hand over decoded audio (-7), so that piece of a.mp3 is left out. "
				.. "A song that plays skips ahead there. Further pieces left out are not logged.",
		})
	end)

	it("logs no lost piece while it only reads a duration, and still logs the first one of a song that plays", function()
		local windows = { no_memory = true }
		local MediaDecoder = load_decoder(1, windows)

		MediaDecoder.duration("a.mp3")
		assert_deep_equal(windows.lines, {})

		MediaDecoder.open("b.mp3")
		assert_equal(#windows.lines, 1)
		assert_equal(windows.lines[1]:find("b.mp3", 1, true) ~= nil, true)
	end)

	it("logs nothing while every piece is read", function()
		local windows = {}
		local decoder = load_decoder(1, windows).open("a.mp3")

		read_frames(decoder, 1200)

		assert_deep_equal(windows.lines, {})
	end)
end)
