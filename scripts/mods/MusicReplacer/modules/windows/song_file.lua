-- Reads a FLAC or AAC file into memory without the cover image and tags in front of its audio, and the length a FLAC file states.
-- Windows opens a .flac file only when its audio starts within the first 4 MB, and an .aac file only when its tag is under about 2 KB.
-- A cover image can be larger than that, so media_decoder.lua plays such a file from memory instead. The file itself is only read.
-- FLAC's layout: https://www.rfc-editor.org/rfc/rfc9639.html, and an ID3 tag's: https://id3.org/id3v2.4.0-structure

local SongFile = {}

-- The whole song stays in memory while it plays, and reading it holds up the game's thread, so a larger one is refused.
local MAX_BYTES = 512 * 1024 * 1024

-- A FLAC file has a handful of metadata blocks. The limit keeps a broken file from being walked block by block to its end.
local MAX_FLAC_BLOCKS = 1000

-- A seek table takes 18 bytes for every few seconds of audio, so a larger one is broken and is left out.
local MAX_SEEK_TABLE_BYTES = 1024 * 1024

local ID3_HEADER_BYTES = 10
local ID3_FOOTER_FLAG = 0x10
local FLAC_MAGIC = "fLaC"
local FLAC_BLOCK_HEADER_BYTES = 4
local FLAC_LAST_BLOCK_FLAG = 0x80
local FLAC_STREAMINFO = 0
local FLAC_STREAMINFO_BYTES = 34
local FLAC_SEEK_TABLE = 3

local CONTENT_BYTES = 64 -- Enough of a file's start to tell what it is.
local FILE_BEGIN = 0
local FILE_END = 2

local NativeFfi = nil

-- `native_ffi` is a loaded native_ffi.lua.
function SongFile.init(native_ffi)
	NativeFfi = native_ffi
end

-- Where the file's content starts after any ID3 tags in front of it. Some programs write more than one.
local function skip_id3_tags(read_at)
	local offset = 0
	while true do
		local header = read_at(offset, ID3_HEADER_BYTES)
		if #header < ID3_HEADER_BYTES or header:sub(1, 3) ~= "ID3" then
			return offset
		end

		-- The size is four bytes of seven bits each, and leaves out the header and the footer.
		local flags, a, b, c, d = header:byte(6, 10)
		offset = offset + ID3_HEADER_BYTES + a * 2097152 + b * 16384 + c * 128 + d
		if bit.band(flags, ID3_FOOTER_FLAG) ~= 0 then
			offset = offset + ID3_HEADER_BYTES
		end
	end
end

-- A FLAC metadata block around `content`. The last block before the audio is marked as such.
local function flac_block(kind, content, is_last)
	local size = #content
	return string.char(is_last and kind + FLAC_LAST_BLOCK_FLAG or kind, math.floor(size / 65536), math.floor(size / 256) % 256, size % 256)
		.. content
end

-- The content of a FLAC file's first metadata block, which is at `offset`, or nil when it is not the STREAMINFO block it has to be.
local function read_stream_info(read_at, offset)
	local block = read_at(offset, FLAC_BLOCK_HEADER_BYTES + FLAC_STREAMINFO_BYTES)
	if #block < FLAC_BLOCK_HEADER_BYTES + FLAC_STREAMINFO_BYTES then
		return nil
	end

	local kind, a, b, c = block:byte(1, FLAC_BLOCK_HEADER_BYTES)
	if bit.band(kind, 0x7F) ~= FLAC_STREAMINFO or a * 65536 + b * 256 + c ~= FLAC_STREAMINFO_BYTES then
		return nil
	end
	return block:sub(FLAC_BLOCK_HEADER_BYTES + 1)
end

-- The length in seconds that a STREAMINFO block states, or nil when it states none.
-- It holds 20 bits of sample rate, 3 of channels, 5 of bits per sample, and 36 of the number of samples, from its 11th byte on.
-- The number of samples is 0 when the program that wrote the file did not know it, as when it wrote into a pipe.
local function stated_seconds(stream_info)
	local a, b, c, d, e, f, g, h = stream_info:byte(11, 18)
	local sample_rate = a * 4096 + b * 16 + math.floor(c / 16)
	local samples = (d % 16) * 4294967296 + e * 16777216 + f * 65536 + g * 256 + h
	if sample_rate == 0 or samples == 0 then
		return nil
	end
	return samples / sample_rate
end

-- Finds the audio of a FLAC file whose first metadata block is at `offset`.
-- Playing needs the first block, STREAMINFO, and Windows lands seconds off when it seeks without the seek table.
-- Its positions count from the first audio, so they stay right. The other blocks hold the cover image, the tags, and padding.
local function find_flac_audio(read_at, offset)
	local stream_info = read_stream_info(read_at, offset)
	if not stream_info then
		return nil
	end

	local seek_table = nil
	for _ = 1, MAX_FLAC_BLOCKS do
		local header = read_at(offset, FLAC_BLOCK_HEADER_BYTES)
		if #header < FLAC_BLOCK_HEADER_BYTES then
			return nil
		end

		local kind, a, b, c = header:byte(1, FLAC_BLOCK_HEADER_BYTES)
		local size = a * 65536 + b * 256 + c
		offset = offset + FLAC_BLOCK_HEADER_BYTES
		if bit.band(kind, 0x7F) == FLAC_SEEK_TABLE and size <= MAX_SEEK_TABLE_BYTES then
			seek_table = read_at(offset, size)
		end

		offset = offset + size
		if kind >= FLAC_LAST_BLOCK_FLAG then
			local start = FLAC_MAGIC .. flac_block(FLAC_STREAMINFO, stream_info, not seek_table)
			if seek_table then
				start = start .. flac_block(FLAC_SEEK_TABLE, seek_table, true)
			end
			return { format = "flac", start = start, audio_offset = offset }
		end
	end
	return nil
end

-- An .aac file is a row of frames, each of which starts with twelve set bits and then two that are 0.
local function is_aac_frame(bytes)
	local first, second = bytes:byte(1, 2)
	return second ~= nil and first == 0xFF and bit.band(second, 0xF6) == 0xF0
end

-- Finds the audio behind a cover image or tag. `read_at(offset, count)` returns the file's bytes there, fewer at its end.
-- Returns a table with the format, the `start` that belongs in front of the audio, and the audio's offset in the file.
-- Returns nil for any other format, for a broken file, and when nothing can be left out.
local function find_audio(read_at)
	local offset = skip_id3_tags(read_at)
	local magic = read_at(offset, #FLAC_MAGIC)

	local audio = nil
	if magic == FLAC_MAGIC then
		audio = find_flac_audio(read_at, offset + #FLAC_MAGIC)
	elseif is_aac_frame(magic) then
		audio = { format = "aac", start = "", audio_offset = offset }
	end

	if audio and audio.audio_offset > #audio.start then
		return audio
	end
	return nil
end

-- Why Windows cannot play a file that starts with other content than its name says, or nil when the content gives no answer.
local function wrong_content(read_at)
	local bytes = read_at(0, CONTENT_BYTES)
	if bytes == "" then
		return "it is empty"
	elseif bytes:sub(1, 4) == "OggS" then
		return "it is an Ogg file"
	elseif bytes:sub(1, 4) == "FORM" and bytes:sub(9, 11) == "AIF" then
		return "it is an AIFF file"
	elseif bytes:lower():find("^%s*<!doctype html") or bytes:lower():find("^%s*<html") then
		return "it is a web page"
	end
	return nil
end

-- Moves an open file to `offset` from `origin`, and returns the position from the file's start, or nil.
local function move_to(handle, offset, origin)
	local position = NativeFfi.ffi.new("int64_t[1]")
	if NativeFfi.kernel32().MusicReplacer_SetFilePointerEx(handle, offset, position, origin) == 0 then
		return nil
	end
	return tonumber(position[0])
end

-- Reads `count` bytes from an open file's position into `target`, and returns how many it read.
local function read_into(handle, target, count)
	local bytes_read = NativeFfi.ffi.new("uint32_t[1]")
	if NativeFfi.kernel32().MusicReplacer_ReadFile(handle, target, count, bytes_read, nil) == 0 then
		return 0
	end
	return bytes_read[0]
end

-- The read_at(offset, count) of an open file, which returns the file's bytes there, fewer at its end.
local function reader_of(handle)
	return function(offset, count)
		if not move_to(handle, offset, FILE_BEGIN) then
			return ""
		end
		local buffer = NativeFfi.ffi.new("uint8_t[?]", count)
		return NativeFfi.ffi.string(buffer, read_into(handle, buffer, count))
	end
end

local function load_from(handle, max_flac_bytes)
	local read_at = reader_of(handle)
	local audio = find_audio(read_at)
	if not audio then
		return nil, wrong_content(read_at)
	end

	local audio_bytes = (move_to(handle, 0, FILE_END) or 0) - audio.audio_offset
	if audio.format == "flac" and max_flac_bytes then
		audio_bytes = math.min(audio_bytes, max_flac_bytes)
	end
	if audio_bytes <= 0 then
		return nil
	end

	local start_bytes = #audio.start
	local size = start_bytes + audio_bytes
	if size > MAX_BYTES then
		return nil, "its cover image or tags are in the way, and it is too large to play without them"
	end

	local memory = NativeFfi.alloc(size)
	if not memory then
		return nil, "there is no memory to play it without its cover image and tags"
	end

	NativeFfi.ffi.copy(memory, audio.start, start_bytes)
	if not move_to(handle, audio.audio_offset, FILE_BEGIN) or read_into(handle, memory + start_bytes, audio_bytes) ~= audio_bytes then
		NativeFfi.free(memory)
		return nil
	end
	return memory, size, "audio/" .. audio.format
end

-- Reads the song at `path` into memory, without the cover image and tags in front of its audio.
-- `max_flac_bytes` cuts a FLAC song's audio short, for when only its header matters. An AAC song's length depends on all of it.
-- Returns the memory, which the caller frees with NativeFfi.free(), its size, and the audio's MIME type.
-- Returns nil when the song cannot be played this way, and why Windows cannot open the file, when that is known.
function SongFile.load(path, max_flac_bytes)
	local handle = NativeFfi.open_for_reading(path)
	if not handle then
		return nil
	end

	local memory, size_or_reason, mime_type = load_from(handle, max_flac_bytes)
	NativeFfi.kernel32().MusicReplacer_CloseHandle(handle)
	return memory, size_or_reason, mime_type
end

-- The length in seconds that the FLAC file at `path` states in front of its audio, exact to the sample.
-- Returns nil for a FLAC file that states none, and for any other file, whatever its name says.
function SongFile.flac_seconds(path)
	local handle = NativeFfi.open_for_reading(path)
	if not handle then
		return nil
	end

	local read_at = reader_of(handle)
	local offset = skip_id3_tags(read_at)
	local stream_info = nil
	if read_at(offset, #FLAC_MAGIC) == FLAC_MAGIC then
		stream_info = read_stream_info(read_at, offset + #FLAC_MAGIC)
	end
	NativeFfi.kernel32().MusicReplacer_CloseHandle(handle)
	return stream_info and stated_seconds(stream_info)
end

return SongFile
