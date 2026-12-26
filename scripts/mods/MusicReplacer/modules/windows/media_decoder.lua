-- Decodes an audio file to 16-bit PCM with Windows Media Foundation, a chunk at a time, through LuaJIT's ffi.
-- Media Foundation ships with Windows and handles mp3, m4a/aac, wav, flac, and wma. It has no Ogg or Opus support.
-- The source reader runs synchronously on the calling thread, so no Media Foundation thread ever calls back into Lua.
-- Docs: https://learn.microsoft.com/en-us/windows/win32/medfound/using-the-source-reader-to-process-media-data

local MediaDecoder = {}

local CDEF = [[
typedef struct { uint16_t vt; uint16_t reserved1; uint16_t reserved2; uint16_t reserved3; int64_t value; int64_t padding; } MusicReplacer_PROPVARIANT;

int32_t MusicReplacer_MFStartup(uint32_t version, uint32_t flags) __asm__("MFStartup");
int32_t MusicReplacer_MFShutdown(void) __asm__("MFShutdown");
int32_t MusicReplacer_MFCreateMediaType(void **media_type) __asm__("MFCreateMediaType");
int32_t MusicReplacer_MFCreateWaveFormatExFromMFMediaType(void *media_type, MusicReplacer_WAVEFORMATEX **format, uint32_t *size,
	uint32_t flags) __asm__("MFCreateWaveFormatExFromMFMediaType");
int32_t MusicReplacer_MFCreateSourceReaderFromURL(const uint16_t *url, void *attributes, void **reader)
	__asm__("MFCreateSourceReaderFromURL");
int32_t MusicReplacer_MFCreateSourceReaderFromByteStream(void *byte_stream, void *attributes, void **reader)
	__asm__("MFCreateSourceReaderFromByteStream");
int32_t MusicReplacer_MFCreateMFByteStreamOnStream(void *stream, void **byte_stream) __asm__("MFCreateMFByteStreamOnStream");
void *MusicReplacer_SHCreateMemStream(const void *data, uint32_t bytes) __asm__("SHCreateMemStream");
]]

local MF_VERSION = 0x00020070
local MFSTARTUP_LITE = 1 -- Leaves the sockets library uninitialized, since the mod only opens local files.

local FIRST_AUDIO_STREAM = 0xFFFFFFFD
local ALL_STREAMS = 0xFFFFFFFE
local MEDIA_SOURCE = 0xFFFFFFFF
local ERROR_FLAG = 0x1
local END_OF_STREAM_FLAG = 0x2
local MEDIA_TYPE_CHANGED_FLAG = 0x20

-- Reads in a row that bring no sample before the file counts as ended. Real files bring one with nearly every read.
local MAX_EMPTY_READS = 100
local VT_I8 = 20
local HUNDRED_NANOSECONDS = 10000000

-- How much audio of a FLAC song that plays from memory is read for its duration, which stands in front of the audio.
-- The first audio shows that the song plays, and reading every such song whole would hold up the launch.
local DURATION_FLAC_BYTES = 1024 * 1024

-- Windows estimates the length of these files from a bit rate, unless an MP3 file states its length.
local ESTIMATED_EXTENSIONS = { mp3 = true, aac = true }

-- How many pieces of a file one LengthCount:step() reads, which takes less than a millisecond.
local PIECES_PER_STEP = 20
-- A counted length further than this from the one Windows gives is logged.
local LOGGED_LENGTH_ERROR_SECONDS = 1

-- Signatures with the object pointer first. Indexes are vtable slots, counting IUnknown's three.
local QUERY_INTERFACE = { 0, "int32_t (*)(void *, const MusicReplacer_GUID *, void **)" } -- IUnknown
local SET_GUID = { 24, "int32_t (*)(void *, const MusicReplacer_GUID *, const MusicReplacer_GUID *)" } -- IMFAttributes
local SET_UINT32 = { 21, "int32_t (*)(void *, const MusicReplacer_GUID *, uint32_t)" }
local SET_STRING = { 25, "int32_t (*)(void *, const MusicReplacer_GUID *, const uint16_t *)" }
local SET_STREAM_SELECTION = { 4, "int32_t (*)(void *, uint32_t, int32_t)" } -- IMFSourceReader
local GET_CURRENT_MEDIA_TYPE = { 6, "int32_t (*)(void *, uint32_t, void **)" }
local SET_CURRENT_MEDIA_TYPE = { 7, "int32_t (*)(void *, uint32_t, uint32_t *, void *)" }
local SET_CURRENT_POSITION = { 8, "int32_t (*)(void *, const MusicReplacer_GUID *, const MusicReplacer_PROPVARIANT *)" }
local READ_SAMPLE = { 9, "int32_t (*)(void *, uint32_t, uint32_t, uint32_t *, uint32_t *, int64_t *, void **)" }
local GET_PRESENTATION_ATTRIBUTE = { 12, "int32_t (*)(void *, uint32_t, const MusicReplacer_GUID *, MusicReplacer_PROPVARIANT *)" }
local GET_SAMPLE_DURATION = { 37, "int32_t (*)(void *, int64_t *)" } -- IMFSample
local CONVERT_TO_CONTIGUOUS_BUFFER = { 41, "int32_t (*)(void *, void **)" }
local LOCK = { 3, "int32_t (*)(void *, uint8_t **, uint32_t *, uint32_t *)" } -- IMFMediaBuffer
local UNLOCK = { 4, "int32_t (*)(void *)" }

local NativeFfi = nil
local SongFile = nil
local ffi = nil
local mfplat = nil
local mfreadwrite = nil
local guids = {}
-- Path -> true for the songs that play from memory, since Windows refused their files.
-- A refusal takes Windows tens of milliseconds and leaves two handles open each time, so such a file is not tried again.
local plays_from_memory = {}
local init_error = nil
local log = function() end
local is_lost_piece_logged = false

local function call(object, method, ...)
	return NativeFfi.call(object, method[1], method[2], ...)
end

-- `native_ffi` is a loaded native_ffi.lua, and `song_file` an initialized song_file.lua.
-- `logger`, if given, receives the decoder's log lines.
function MediaDecoder.init(native_ffi, song_file, logger)
	NativeFfi = native_ffi
	SongFile = song_file
	log = logger or log
	ffi = native_ffi and native_ffi.ffi
end

-- Starts Media Foundation once. Returns false, with MediaDecoder.error() saying why, when it cannot.
function MediaDecoder.available()
	if mfreadwrite then
		return true
	end

	if init_error then
		return false
	end

	if not NativeFfi or not NativeFfi.load() then
		init_error = NativeFfi and NativeFfi.error() or "native_ffi.lua is not loaded"
		return false
	end

	local ok, err = pcall(function()
		NativeFfi.define(CDEF)

		mfplat = ffi.load("mfplat")
		mfreadwrite = ffi.load("mfreadwrite")
	end)

	if not ok then
		mfreadwrite = nil
		init_error = "loading Media Foundation failed: " .. tostring(err)
		return false
	end

	local guid = NativeFfi.guid
	guids.major_type = guid(0x48EBA18E, 0xF8C9, 0x4687, { 0xBF, 0x11, 0x0A, 0x74, 0xC9, 0xF9, 0x6A, 0x8F })
	guids.subtype = guid(0xF7E34C9A, 0x42E8, 0x4714, { 0xB7, 0x4B, 0xCB, 0x29, 0xD7, 0x2C, 0x35, 0xE5 })
	guids.audio = guid(0x73647561, 0x0000, 0x0010, { 0x80, 0x00, 0x00, 0xAA, 0x00, 0x38, 0x9B, 0x71 })
	guids.pcm = guid(0x00000001, 0x0000, 0x0010, { 0x80, 0x00, 0x00, 0xAA, 0x00, 0x38, 0x9B, 0x71 })
	guids.bits_per_sample = guid(0xF2DEB57F, 0x40FA, 0x4764, { 0xAA, 0x33, 0xED, 0x4F, 0x2D, 0x1F, 0xF6, 0x69 })
	guids.duration = guid(0x6C990D33, 0xBB8E, 0x477A, { 0x85, 0x98, 0x0D, 0x5D, 0x96, 0xFC, 0xD8, 0x8A })
	guids.attributes = guid(0x2CD2D921, 0xC447, 0x44A7, { 0xA1, 0x3C, 0x4A, 0xDA, 0xBF, 0xC2, 0x47, 0xE3 })
	guids.content_type = guid(0xFC358289, 0x3CB6, 0x460C, { 0xA4, 0x24, 0xB6, 0x68, 0x12, 0x60, 0x37, 0x5A })
	guids.null = guid(0, 0, 0, { 0, 0, 0, 0, 0, 0, 0, 0 })

	NativeFfi.ensure_com()

	local hresult = mfplat.MusicReplacer_MFStartup(MF_VERSION, MFSTARTUP_LITE)
	if not NativeFfi.succeeded(hresult) then
		mfreadwrite = nil
		init_error = "MFStartup failed with " .. NativeFfi.hex(hresult)
		return false
	end

	return true
end

-- Call from mod.on_unload, after every decoder is closed. It pairs the MFStartup in MediaDecoder.available().
-- Otherwise a mod reload leaves Media Foundation's work threads running in a DLL that the old module's handle can unload.
function MediaDecoder.shutdown()
	if mfreadwrite then
		mfplat.MusicReplacer_MFShutdown()
		mfreadwrite = nil
	end
end

function MediaDecoder.error()
	return init_error
end

local Decoder = {}
Decoder.__index = Decoder

-- Reads back the exact format the reader decodes to now, as a plain 16-bit PCM format, or nil and why.
local function read_format(reader)
	local out = ffi.new("void *[1]")
	local succeeded = NativeFfi.succeeded

	if not succeeded(call(reader, GET_CURRENT_MEDIA_TYPE, FIRST_AUDIO_STREAM, out)) then
		return nil, "reading the decoded format failed"
	end
	local actual = out[0]
	local format_out = ffi.new("MusicReplacer_WAVEFORMATEX *[1]")
	local size = ffi.new("uint32_t[1]")
	local hresult = mfplat.MusicReplacer_MFCreateWaveFormatExFromMFMediaType(actual, format_out, size, 0)
	NativeFfi.release(actual)

	if not succeeded(hresult) then
		return nil, "converting the decoded format failed"
	end

	-- A plain PCM format with no extension, copied so Windows' allocation can be freed at once.
	local format = ffi.new("MusicReplacer_WAVEFORMATEX")
	format.wFormatTag = 1
	format.nChannels = format_out[0].nChannels
	format.nSamplesPerSec = format_out[0].nSamplesPerSec
	format.wBitsPerSample = 16
	format.nBlockAlign = format.nChannels * 2
	format.nAvgBytesPerSec = format.nSamplesPerSec * format.nBlockAlign
	format.cbSize = 0
	NativeFfi.ole32().MusicReplacer_CoTaskMemFree(format_out[0])

	return format
end

-- Asks the reader for 16-bit PCM from the first audio stream, then reads back the exact format it chose.
local function configure_pcm(reader)
	local out = ffi.new("void *[1]")

	-- Only the first audio stream stays selected, so the reader decodes nothing that does not play.
	call(reader, SET_STREAM_SELECTION, ALL_STREAMS, 0)
	call(reader, SET_STREAM_SELECTION, FIRST_AUDIO_STREAM, 1)

	if not NativeFfi.succeeded(mfplat.MusicReplacer_MFCreateMediaType(out)) then
		return nil, "creating a media type failed"
	end
	local wanted = out[0]
	call(wanted, SET_GUID, guids.major_type, guids.audio)
	call(wanted, SET_GUID, guids.subtype, guids.pcm)
	call(wanted, SET_UINT32, guids.bits_per_sample, 16)
	local hresult = call(reader, SET_CURRENT_MEDIA_TYPE, FIRST_AUDIO_STREAM, nil, wanted)
	NativeFfi.release(wanted)

	if not NativeFfi.succeeded(hresult) then
		return nil, "the file has no audio stream Windows can decode to PCM (" .. NativeFfi.hex(hresult) .. ")"
	end

	return read_format(reader)
end

-- The length in seconds that Windows gives, or nil.
local function read_windows_duration(reader)
	local value = ffi.new("MusicReplacer_PROPVARIANT")
	if NativeFfi.succeeded(call(reader, GET_PRESENTATION_ATTRIBUTE, MEDIA_SOURCE, guids.duration, value)) then
		return tonumber(value.value) / HUNDRED_NANOSECONDS
	end
	return nil
end

-- The length in seconds of the song at `path`, or nil when it is not known, and whether it can be seconds off.
-- Windows rounds a FLAC song's length down to a whole second, so the exact one its file states counts first.
-- For a FLAC song that states none, Windows gives 0, which is no length either.
local function song_duration(path, windows_duration)
	local stated = SongFile.flac_seconds(path)
	if stated then
		return stated, false
	end
	local extension = path:match("%.([^.]+)$") or ""
	return windows_duration ~= 0 and windows_duration or nil, ESTIMATED_EXTENSIONS[extension:lower()] == true
end

-- Tells Windows what a byte stream holds. A file's name does so by its extension, and a stream has no name.
local function set_content_type(byte_stream, mime_type)
	local out = ffi.new("void *[1]")
	if NativeFfi.succeeded(call(byte_stream, QUERY_INTERFACE, guids.attributes, out)) then
		call(out[0], SET_STRING, guids.content_type, NativeFfi.wide(mime_type))
		NativeFfi.release(out[0])
	end
end

-- Opens a reader over `size` bytes at `memory`, which Windows copies, so the caller can free them at once. Returns nil on failure.
-- The reader keeps the streams underneath alive for as long as it needs them.
local function open_reader_from_memory(memory, size, mime_type)
	local stream = NativeFfi.shlwapi().MusicReplacer_SHCreateMemStream(memory, size)
	if stream == nil then
		return nil
	end

	local out = ffi.new("void *[1]")
	local hresult = mfplat.MusicReplacer_MFCreateMFByteStreamOnStream(stream, out)
	NativeFfi.release(stream)
	if not NativeFfi.succeeded(hresult) then
		return nil
	end

	local byte_stream = out[0]
	set_content_type(byte_stream, mime_type)
	hresult = mfreadwrite.MusicReplacer_MFCreateSourceReaderFromByteStream(byte_stream, nil, out)
	NativeFfi.release(byte_stream)
	if not NativeFfi.succeeded(hresult) then
		return nil
	end
	return out[0]
end

-- Opens a reader over the song at `path` without its cover image and tags, which song_file.lua explains.
-- Returns nil on failure, and why Windows cannot open the file, when that is known.
local function open_reader_without_cover(path, max_flac_bytes)
	local memory, size_or_reason, mime_type = SongFile.load(path, max_flac_bytes)
	if not memory then
		return nil, size_or_reason
	end

	local reader = open_reader_from_memory(memory, size_or_reason, mime_type)
	NativeFfi.free(memory)
	return reader
end

-- Opens a reader over the file at `path`, or over the song without its cover image when Windows refuses the file.
-- Returns nil and why on failure.
local function open_reader(path, max_flac_bytes)
	if plays_from_memory[path] then
		local reader = open_reader_without_cover(path, max_flac_bytes)
		if reader then
			return reader
		end
		-- The file has changed, so it opens like any other again.
		plays_from_memory[path] = nil
	end

	local out = ffi.new("void *[1]")
	local hresult = mfreadwrite.MusicReplacer_MFCreateSourceReaderFromURL(NativeFfi.wide_full_path(path), nil, out)
	if NativeFfi.succeeded(hresult) then
		return out[0]
	end

	local reader, reason = open_reader_without_cover(path, max_flac_bytes)
	if reader then
		plays_from_memory[path] = true
		return reader
	end

	local err = "opening the file failed with " .. NativeFfi.hex(hresult)
	return nil, reason and err .. ", since " .. reason or err
end

-- Opens a reader that decodes the song at `path` to PCM. Returns it and its format, or nil and why.
local function open_pcm_reader(path, max_flac_bytes)
	local reader, open_error = open_reader(path, max_flac_bytes)
	if not reader then
		return nil, open_error
	end

	local format, format_error = configure_pcm(reader)
	if not format then
		NativeFfi.release(reader)
		return nil, format_error
	end
	return reader, format
end

local function open_decoder(path, max_flac_bytes)
	if not MediaDecoder.available() then
		return nil, init_error
	end

	local reader, format_or_reason = open_pcm_reader(path, max_flac_bytes)
	if not reader then
		return nil, format_or_reason
	end

	local windows_duration = read_windows_duration(reader)
	local duration, duration_is_estimate = song_duration(path, windows_duration)
	local decoder = setmetatable({
		path = path,
		only_reads_duration = max_flac_bytes ~= nil, -- Nothing it decodes is ever used.
		reader = reader,
		-- Read many times a second, so it is fetched from the reader once.
		read_sample = NativeFfi.method(reader, READ_SAMPLE[1], READ_SAMPLE[2]),
		format = format_or_reason,
		duration = duration,
		duration_is_estimate = duration_is_estimate, -- Whether the duration can be seconds off, so count_length() is worth its reads.
		windows_duration = windows_duration, -- The last position Windows can open, whatever the song's own length is.
		source_ended = false,
		format_changed = false,
		read_error = nil, -- Why reading stopped before the file's end, if it did.
		empty_reads = 0,
		-- The part of a decoded chunk that did not fit the caller's buffer, on the Windows heap.
		carry = nil,
		carry_capacity = 0,
		carry_offset = 0,
		carry_bytes = 0,
		-- The position the last seek asked for, in 100-nanosecond units, until decoding reaches it.
		seek_target = nil,
		-- Out parameters, made once so reading allocates nothing on the Lua heap.
		stream_index = ffi.new("uint32_t[1]"),
		flags = ffi.new("uint32_t[1]"),
		timestamp = ffi.new("int64_t[1]"),
		out = ffi.new("void *[1]"),
		data = ffi.new("uint8_t *[1]"),
		length = ffi.new("uint32_t[1]"),
	}, Decoder)

	decoder:prime()
	return decoder
end

-- Opens `path`, a UTF-8 file path, absolute or relative to the game's working directory. Returns a decoder, or nil and why.
function MediaDecoder.open(path)
	return open_decoder(path)
end

-- The duration of the file at `path` in seconds, or nil when Windows cannot tell. The second value says why it cannot be opened.
function MediaDecoder.duration(path)
	local decoder, err = open_decoder(path, DURATION_FLAC_BYTES)
	if not decoder then
		return nil, err
	end

	local duration = decoder.duration
	decoder:close()
	return duration
end

-- Logs that a piece of the song is lost, with `reason` as the sentence's start.
-- Only the first one is logged, since a PC short of memory can lose every piece from there on.
local function log_lost_piece(self, reason)
	if is_lost_piece_logged or self.only_reads_duration then
		return
	end
	is_lost_piece_logged = true
	log(string.format("[decoder] %s, so that piece of %s is left out. A song that plays skips ahead there. Further pieces left out are not logged.",
		reason, self.path))
end

-- Keeps the bytes of a decoded chunk that did not fit, growing the carry buffer when a chunk is larger than any before.
local function keep_rest(self, source, bytes)
	if bytes > self.carry_capacity then
		NativeFfi.free(self.carry)
		self.carry = NativeFfi.alloc(bytes)
		self.carry_capacity = self.carry and bytes or 0
		if not self.carry then
			self.carry_bytes = 0
			log_lost_piece(self, string.format("Windows gave no memory for %.1f ms of audio (%.1f KB)",
				bytes / self.format.nAvgBytesPerSec * 1000, bytes / 1024))
			return
		end
	end

	ffi.copy(self.carry, source, bytes)
	self.carry_offset = 0
	self.carry_bytes = bytes
end

local function has_flag(flags, flag)
	return bit.band(flags, flag) ~= 0
end

-- Whether a voice made for one of the two formats can play the other.
local function plays_like(format, other)
	return format.nChannels == other.nChannels and format.nSamplesPerSec == other.nSamplesPerSec
end

-- Whether to follow a format change the reader reports, which also updates the format before any audio has been handed out.
-- An AAC file at 24 kHz or less is first reported at twice its rate, and a mono one as stereo, in case it is HE-AAC.
-- Its real format comes with its first sample, so a change at that point is the file's true format.
-- Later, only a change that keeps the channels and the rate is followed, since a voice keeps the format it was created with.
local function follows_format_change(self)
	local format = read_format(self.reader)
	if not format then
		return false
	end

	if self.priming then
		self.format = format
		return true
	end

	return plays_like(format, self.format)
end

-- Reads the next sample, and notes when the file ends or cannot be read on. Returns the sample, which the caller releases, or nil.
local function read_next(self)
	self.out[0] = nil
	local hresult = self.read_sample(self.reader, FIRST_AUDIO_STREAM, 0, self.stream_index, self.flags, self.timestamp, self.out)
	local flags = self.flags[0]
	if not NativeFfi.succeeded(hresult) then
		self.source_ended = true
		self.read_error = "reading it failed with " .. NativeFfi.hex(hresult)
	elseif has_flag(flags, ERROR_FLAG) then
		self.source_ended = true
		self.read_error = "the reader reported an error"
	elseif has_flag(flags, END_OF_STREAM_FLAG) then
		self.source_ended = true
	end

	local sample = self.out[0]
	-- A reader that keeps answering with no sample and no end, as a broken file can, would otherwise spin the game's thread.
	if sample == nil then
		self.empty_reads = self.empty_reads + 1
		if self.empty_reads >= MAX_EMPTY_READS then
			self.source_ended = true
			self.read_error = string.format("the reader brought no audio %d times in a row", MAX_EMPTY_READS)
		end
	else
		self.empty_reads = 0
	end

	return sample
end

-- Reads the next decoded sample, and follows a change of format where the voice can. Returns the sample as read_next() does.
local function next_sample(self)
	local sample = read_next(self)

	-- A file whose format really changes partway, such as an mp3 that mixes sample rates, would play the rest at the wrong speed.
	-- So the file ends there instead, and the changed sample is dropped.
	if has_flag(self.flags[0], MEDIA_TYPE_CHANGED_FLAG) and not follows_format_change(self) then
		self.source_ended = true
		self.format_changed = true
		if sample ~= nil then
			NativeFfi.release(sample)
			sample = nil
		end
	end

	return sample
end

local LengthCount = {}
LengthCount.__index = LengthCount

-- Starts counting the song's real length, or returns nil when its file does not open again.
-- A second reader hands out the file's audio as it is stored, undecoded, and Windows tells how long each piece of it plays.
-- That reads the whole file, but takes about a thirtieth of the time that decoding it does.
function Decoder:count_length()
	local reader = open_reader(self.path)
	if not reader then
		return nil
	end

	call(reader, SET_STREAM_SELECTION, ALL_STREAMS, 0)
	call(reader, SET_STREAM_SELECTION, FIRST_AUDIO_STREAM, 1)
	return setmetatable({
		path = self.path,
		windows_duration = self.windows_duration,
		reader = reader,
		read_sample = NativeFfi.method(reader, READ_SAMPLE[1], READ_SAMPLE[2]),
		counted = 0, -- In 100-nanosecond units.
		source_ended = false,
		read_error = nil,
		empty_reads = 0,
		stream_index = ffi.new("uint32_t[1]"),
		flags = ffi.new("uint32_t[1]"),
		timestamp = ffi.new("int64_t[1]"),
		out = ffi.new("void *[1]"),
		piece = ffi.new("int64_t[1]"),
	}, LengthCount)
end

-- The counted length in seconds, or nil when the file could not be read to its end or its pieces have no times.
local function counted_seconds(self)
	if self.read_error or self.counted == 0 then
		return nil
	end

	local seconds = self.counted / HUNDRED_NANOSECONDS
	local given = self.windows_duration
	if given and math.abs(seconds - given) > LOGGED_LENGTH_ERROR_SECONDS then
		log(string.format("[decoder] %s is %.1f s long, not the %.1f s Windows gives it", self.path, seconds, given))
	end
	return seconds
end

-- Counts on by a few pieces. Returns whether the count is over, and then the song's length in seconds, or nil when it failed.
function LengthCount:step()
	for _ = 1, PIECES_PER_STEP do
		local sample = read_next(self)
		if sample ~= nil then
			if NativeFfi.succeeded(call(sample, GET_SAMPLE_DURATION, self.piece)) then
				self.counted = self.counted + tonumber(self.piece[0])
			end
			NativeFfi.release(sample)
		end
		if self.source_ended then
			return true, counted_seconds(self)
		end
	end
	return false
end

-- Closes the count's reader. Call it once the count is over or no longer needed.
function LengthCount:close()
	if self.reader ~= nil then
		NativeFfi.release(self.reader)
		self.reader = nil
	end
end

-- How many of a decoded chunk's `length` bytes play before the position the last seek asked for, in whole frames.
-- Once a chunk reaches that position, later chunks are kept whole.
local function bytes_before_seek_target(self, length)
	local early = self.seek_target - tonumber(self.timestamp[0])
	if early <= 0 then
		self.seek_target = nil
		return 0
	end

	local frames = math.floor(early * self.format.nSamplesPerSec / HUNDRED_NANOSECONDS + 0.5)
	local bytes = frames * self.format.nBlockAlign
	if bytes < length then
		self.seek_target = nil
		return bytes
	end
	return length
end

-- Copies up to `room` bytes of `sample` to `target`, keeps the rest for the next read, and releases the sample.
-- Returns how many bytes it copied.
local function take_sample(self, sample, target, room)
	local count = 0

	local hresult = call(sample, CONVERT_TO_CONTIGUOUS_BUFFER, self.out)
	if NativeFfi.succeeded(hresult) then
		local buffer = self.out[0]
		hresult = call(buffer, LOCK, self.data, nil, self.length)
		if NativeFfi.succeeded(hresult) then
			local length = self.length[0]
			local skipped = 0
			if self.seek_target then
				skipped = bytes_before_seek_target(self, length)
			end
			local source = self.data[0] + skipped
			local available = length - skipped

			count = math.min(available, room)
			if count > 0 then
				ffi.copy(target, source, count)
			end

			if available > count then
				keep_rest(self, source + count, available - count)
			end

			call(buffer, UNLOCK)
		end
		NativeFfi.release(buffer)
	end
	NativeFfi.release(sample)

	-- Joining a sample's parts into one buffer takes memory too, so this fails when Windows has none.
	if not NativeFfi.succeeded(hresult) then
		log_lost_piece(self, "Windows could not hand over decoded audio (" .. NativeFfi.hex(hresult) .. ")")
	end

	return count
end

-- Reads the first sample ahead and keeps it for the first read, so `format` is already the one the file plays in.
-- Called once by open_decoder.
function Decoder:prime()
	self.priming = true
	local sample = next_sample(self)
	self.priming = false

	if sample ~= nil then
		take_sample(self, sample, nil, 0)
	end
end

-- Fills `target`, a byte pointer with room for `capacity` bytes, and returns how many bytes it wrote.
-- It writes fewer only once reading stopped: at the end of the file, or before it, as read_failure() then says.
-- Keep `capacity` a multiple of the format's block size.
function Decoder:read_into(target, capacity)
	local written = 0

	if self.carry_bytes > 0 then
		local count = math.min(self.carry_bytes, capacity)
		ffi.copy(target, self.carry + self.carry_offset, count)
		self.carry_offset = self.carry_offset + count
		self.carry_bytes = self.carry_bytes - count
		written = count
	end

	while written < capacity and not self.source_ended and self.reader ~= nil do
		local sample = next_sample(self)
		if sample ~= nil then
			written = written + take_sample(self, sample, target + written, capacity - written)
		end
	end

	return written
end

-- True once every decoded byte has been handed out.
function Decoder:at_end()
	return self.source_ended and self.carry_bytes == 0
end

-- Why reading stopped before the file's end, or nil while it reads on or after a real end.
-- A format change partway is not a failure, since playback ends there too.
function Decoder:read_failure()
	return self.read_error
end

-- Opens the file again, so reading starts at its beginning. Returns false with the old reader kept when that fails.
-- The voice cannot follow a file that was replaced by one in another format, so that fails too.
local function reopen(self)
	local reader, format = open_pcm_reader(self.path)
	if not reader then
		return false
	end
	if not plays_like(format, self.format) then
		NativeFfi.release(reader)
		return false
	end

	NativeFfi.release(self.reader)
	self.reader = reader
	self.read_sample = NativeFfi.method(reader, READ_SAMPLE[1], READ_SAMPLE[2])
	return true
end

-- Moves to `seconds` into the file. Returns true on success, and false with reading left where it was.
-- Media Foundation refuses a position past the length it gives, so it is not asked for one.
-- After refusing one in a FLAC song it gives 0 seconds, its next read never returns, which would freeze the game.
-- It takes the start of such a song but then brings no more audio, so the song is opened again to go back there.
-- Media Foundation lands at or before the asked position, so the audio decoded before it is dropped, and reading starts there exactly.
function Decoder:seek(seconds)
	local position = ffi.new("MusicReplacer_PROPVARIANT")
	position.vt = VT_I8
	position.value = math.floor(seconds * HUNDRED_NANOSECONDS)

	-- After a format change the file plays no further, not even from its start, since the voice cannot follow.
	-- A closed decoder has no reader left to call.
	if self.format_changed or self.reader == nil then
		return false
	end

	if self.windows_duration and seconds > self.windows_duration then
		return false
	end

	local ok
	if self.windows_duration == 0 then
		ok = reopen(self)
	else
		ok = NativeFfi.succeeded(call(self.reader, SET_CURRENT_POSITION, guids.null, position))
	end
	-- Audio kept from before the seek belongs to the old position, so it is dropped.
	if ok then
		self.source_ended = false
		self.read_error = nil
		self.carry_bytes = 0
		self.empty_reads = 0
		self.seek_target = tonumber(position.value)
	end
	return ok
end

function Decoder:close()
	if self.reader ~= nil then
		NativeFfi.release(self.reader)
		self.reader = nil
	end

	NativeFfi.free(self.carry)
	self.carry = nil
	self.carry_capacity = 0
	self.carry_bytes = 0
end

return MediaDecoder
