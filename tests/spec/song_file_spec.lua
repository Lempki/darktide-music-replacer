-- Pins how song_file.lua finds the audio behind a cover image or tag, and what it reads into memory, over made-up files.
-- It also pins how it reads a FLAC file's length.

local ffi = require("ffi")
local FakeEngine = require("tests.helpers.fake_engine")

local STREAMINFO = ("i"):rep(34)
local AAC_FRAMES = "\255\241aac audio"
local FLAC_AUDIO = "\255\248flac audio"

local LAST = 0x80
local SEEK_TABLE, PADDING, TAGS, PICTURE = 3, 1, 4, 6

-- One FLAC metadata block of `kind`, whose size is three bytes, the most significant first.
local function flac_block(kind, content)
	local size = #content
	return string.char(kind, math.floor(size / 65536), math.floor(size / 256) % 256, size % 256) .. content
end

-- An ID3 tag around `content`, whose size is four bytes of seven bits each.
local function id3_tag(content, flags)
	local size = #content
	return "ID3\4\0" .. string.char(flags or 0, math.floor(size / 2097152), math.floor(size / 16384) % 128, math.floor(size / 128) % 128, size % 128)
		.. content
end

-- What the memory starts with for a FLAC song with no seek table: only the STREAMINFO block, marked as the last one.
local FLAC_START = "fLaC\128\0\0\34" .. STREAMINFO

-- A STREAMINFO block's content for 44.1 kHz stereo at 16 bits, whose last bytes before the checksum are the number of samples.
-- The most significant 4 of its 36 bits share a byte with the bits per sample.
local function stream_info(samples)
	local high = math.floor(samples / 4294967296)
	local low = samples % 4294967296
	return ("\16\0"):rep(2) .. ("\0"):rep(6) .. "\10\196\66" .. string.char(0xF0 + high, math.floor(low / 16777216), math.floor(low / 65536) % 256,
		math.floor(low / 256) % 256, low % 256) .. ("c"):rep(16)
end

-- Returns song_file.lua over one file with `content`, or over no file when it is nil, and what it did with the file.
local function load_song_file(content, options)
	options = options or {}
	local calls = { closed = 0, allocated = 0, freed = 0, most_read_at_once = 0 }
	local position = 0

	local kernel32 = {
		MusicReplacer_SetFilePointerEx = function(_, offset, target, origin)
			position = origin == 2 and (options.size or #content) + offset or offset
			target[0] = position
			return 1
		end,
		MusicReplacer_ReadFile = function(_, target, count, bytes_read)
			if options.breaks_at and position + count > options.breaks_at then
				return 0
			end
			local bytes = content:sub(position + 1, position + count)
			ffi.copy(target, bytes, #bytes)
			bytes_read[0] = #bytes
			position = position + #bytes
			calls.most_read_at_once = math.max(calls.most_read_at_once, #bytes)
			return 1
		end,
		MusicReplacer_CloseHandle = function() calls.closed = calls.closed + 1 return 1 end,
	}

	local SongFile = FakeEngine.new():load("modules/windows/song_file")
	SongFile.init({
		ffi = ffi,
		kernel32 = function() return kernel32 end,
		open_for_reading = function() return content and {} or nil end,
		alloc = function(bytes)
			if options.no_memory then
				return nil
			end
			calls.allocated = calls.allocated + 1
			return ffi.new("uint8_t[?]", bytes)
		end,
		free = function() calls.freed = calls.freed + 1 end,
	})
	return SongFile, calls
end

-- What song_file.lua hands over for a file with `content`, as a string, or nil and why.
local function load_bytes(content, max_flac_bytes)
	local memory, size_or_reason = load_song_file(content).load("song", max_flac_bytes)
	if not memory then
		return nil, size_or_reason
	end
	return ffi.string(memory, size_or_reason)
end

describe("song_file.lua", function()
	it("leaves out a FLAC file's cover image, tags, and padding", function()
		local content = "fLaC" .. flac_block(0, STREAMINFO) .. flac_block(TAGS, "tags")
			.. flac_block(PICTURE, ("c"):rep(70000)) .. flac_block(LAST + PADDING, ("\0"):rep(300)) .. FLAC_AUDIO

		assert_equal(load_bytes(content), FLAC_START .. FLAC_AUDIO)
	end)

	it("keeps a FLAC file's seek table, wherever it stands", function()
		local content = "fLaC" .. flac_block(0, STREAMINFO) .. flac_block(PICTURE, ("c"):rep(500)) .. flac_block(SEEK_TABLE, ("s"):rep(360))
			.. flac_block(LAST + TAGS, "tags") .. FLAC_AUDIO

		assert_equal(load_bytes(content), "fLaC" .. flac_block(0, STREAMINFO) .. flac_block(LAST + SEEK_TABLE, ("s"):rep(360)) .. FLAC_AUDIO)
	end)

	it("leaves out an ID3 tag in front of a FLAC file", function()
		local content = id3_tag(("c"):rep(20000)) .. "fLaC" .. flac_block(LAST, STREAMINFO) .. FLAC_AUDIO

		assert_equal(load_bytes(content), FLAC_START .. FLAC_AUDIO)
	end)

	it("leaves out an ID3 tag in front of an AAC file", function()
		assert_equal(load_bytes(id3_tag(("c"):rep(3000000)) .. AAC_FRAMES), AAC_FRAMES)
	end)

	it("leaves out several ID3 tags in a row, and a tag's footer", function()
		assert_equal(load_bytes(id3_tag("one", 0x10) .. "3DI footer" .. id3_tag("two") .. AAC_FRAMES), AAC_FRAMES)
	end)

	it("cuts a FLAC song short when only its start is asked for, but never an AAC song", function()
		local flac = "fLaC" .. flac_block(0, STREAMINFO) .. flac_block(LAST + PICTURE, "cover") .. FLAC_AUDIO

		assert_equal(load_bytes(flac, 4), FLAC_START .. FLAC_AUDIO:sub(1, 4))
		assert_equal(load_bytes(id3_tag("cover") .. AAC_FRAMES, 4), AAC_FRAMES)
	end)

	it("reads a cover image's size but never the image", function()
		local SongFile, calls = load_song_file("fLaC" .. flac_block(0, STREAMINFO) .. flac_block(LAST + PICTURE, ("c"):rep(100000)) .. FLAC_AUDIO)

		SongFile.load("song")

		assert_equal(calls.most_read_at_once < 100, true)
	end)

	it("hands over nothing when there is nothing to leave out", function()
		assert_equal(load_bytes("fLaC" .. flac_block(LAST, STREAMINFO) .. FLAC_AUDIO), nil)
		assert_equal(load_bytes("fLaC" .. flac_block(0, STREAMINFO) .. flac_block(LAST + SEEK_TABLE, "seek") .. FLAC_AUDIO), nil)
		assert_equal(load_bytes(AAC_FRAMES), nil)
	end)

	it("hands over nothing for other formats and broken files", function()
		local broken = {
			id3_tag("tag") .. "\255\251mp3 audio",
			id3_tag("tag"),
			"ID3",
			"fLaC",
			"fLaC" .. flac_block(TAGS, "tags") .. flac_block(LAST, STREAMINFO) .. FLAC_AUDIO, -- STREAMINFO has to come first.
			"fLaC" .. flac_block(0, STREAMINFO) .. "\134\255\255\255 a cover that is cut off",
			"fLaC" .. flac_block(0, STREAMINFO) .. flac_block(PADDING, ""):rep(2000) .. flac_block(LAST + TAGS, "tags") .. FLAC_AUDIO,
			("\0"):rep(200),
		}

		for index, content in ipairs(broken) do
			assert_deep_equal({ index, load_bytes(content) }, { index })
		end
	end)

	it("reads the exact length a FLAC file states, behind an ID3 tag and in front of a cover image too", function()
		local flac = "fLaC" .. flac_block(0, stream_info(471870)) .. flac_block(LAST + PICTURE, ("c"):rep(70000)) .. FLAC_AUDIO
		local SongFile, calls = load_song_file(id3_tag(("c"):rep(20000)) .. flac)

		assert_equal(load_song_file(flac).flac_seconds("song"), 10.7)
		assert_equal(SongFile.flac_seconds("song"), 10.7)
		assert_deep_equal({ calls.closed, calls.allocated, calls.most_read_at_once < 100 }, { 1, 0, true })
	end)

	it("reads a FLAC length of more samples than 32 bits hold", function()
		local content = "fLaC" .. flac_block(LAST, stream_info(2 * 4294967296 + 44100)) .. FLAC_AUDIO

		assert_equal(load_song_file(content).flac_seconds("song"), (2 * 4294967296 + 44100) / 44100)
	end)

	it("gives no length for a FLAC file that states none, for broken files, and for other formats", function()
		local without_rate = ("\0"):rep(13) .. stream_info(44100):sub(14)
		local contents = {
			"fLaC" .. flac_block(LAST, stream_info(0)) .. FLAC_AUDIO,
			"fLaC" .. flac_block(LAST, without_rate) .. FLAC_AUDIO,
			"fLaC" .. flac_block(TAGS, stream_info(44100)) .. FLAC_AUDIO, -- STREAMINFO has to come first.
			"fLaC" .. flac_block(LAST, stream_info(44100)):sub(1, 30),
			"fLaC",
			"",
			"OggS" .. flac_block(LAST, stream_info(44100)),
			id3_tag("tag") .. "\255\251mp3 audio" .. ("\0"):rep(100),
			id3_tag("tag"),
		}

		for index, content in ipairs(contents) do
			local SongFile, calls = load_song_file(content)
			assert_equal(SongFile.flac_seconds("song"), nil, index)
			assert_equal(calls.closed, 1, index)
		end
		assert_equal(load_song_file(nil).flac_seconds("song"), nil)
	end)

	it("names the audio's type", function()
		local flac = "fLaC" .. flac_block(0, STREAMINFO) .. flac_block(LAST + PICTURE, "cover") .. FLAC_AUDIO

		assert_deep_equal({
			select(3, load_song_file(flac).load("song")),
			select(3, load_song_file(id3_tag("cover") .. AAC_FRAMES).load("song")),
		}, { "audio/flac", "audio/aac" })
	end)

	it("says what a file with another format's content is", function()
		local reasons = {}
		for _, content in ipairs({ "", "OggS\0\2", "FORM\0\0\1\0AIFFCOMM", "FORM\0\0\1\0AIFCFVER", "<!DOCTYPE html><html>", "\n<HTML lang>" }) do
			reasons[#reasons + 1] = select(2, load_bytes(content))
		end

		assert_deep_equal(reasons, {
			"it is empty", "it is an Ogg file", "it is an AIFF file", "it is an AIFF file", "it is a web page", "it is a web page",
		})
	end)

	it("hands over nothing for a file that cannot be opened", function()
		assert_equal(load_song_file(nil).load("song"), nil)
	end)

	it("closes the file and frees the memory when reading fails", function()
		local content = id3_tag(("c"):rep(500)) .. AAC_FRAMES
		local SongFile, calls = load_song_file(content, { breaks_at = #content - 1 })

		assert_equal(SongFile.load("song"), nil)

		assert_deep_equal({ calls.closed, calls.allocated, calls.freed }, { 1, 1, 1 })
	end)

	it("refuses a song too large to keep in memory, and says so", function()
		local SongFile, calls = load_song_file(id3_tag("cover") .. AAC_FRAMES, { size = 600 * 1024 * 1024 })

		local memory, reason = SongFile.load("song")

		assert_deep_equal({ memory == nil, reason, calls.allocated, calls.closed },
			{ true, "its cover image or tags are in the way, and it is too large to play without them", 0, 1 })
	end)

	it("closes the file and says so when there is no memory", function()
		local SongFile, calls = load_song_file(id3_tag("cover") .. AAC_FRAMES, { no_memory = true })

		local memory, reason = SongFile.load("song")

		assert_deep_equal({ memory == nil, reason, calls.closed }, { true, "there is no memory to play it without its cover image and tags", 1 })
	end)
end)
