-- Plays PCM audio through XAudio2, Windows' game audio engine, through LuaJIT's ffi.
-- XAudio2 mixes and plays on its own thread, so the game only needs to keep each voice's queue topped up.
-- No callback is ever registered, since LuaJIT cannot safely take calls from XAudio2's thread. Voice state is polled instead.
-- XAudio2 reads a submitted buffer's audio while it plays, so the caller keeps that memory alive until the queue has moved past it.
-- An error in XAudio2's own facility or in the Windows audio client's counts as a failed engine, so it and every voice must be made again.
-- Any other error fails only the voice it came from.
-- Docs: https://learn.microsoft.com/en-us/windows/win32/xaudio2/xaudio2-introduction

local XAudio = {}

-- XAudio2's structures use tight packing.
local CDEF = [[
#pragma pack(push, 1)
typedef struct {
	uint32_t Flags;
	uint32_t AudioBytes;
	const uint8_t *pAudioData;
	uint32_t PlayBegin;
	uint32_t PlayLength;
	uint32_t LoopBegin;
	uint32_t LoopLength;
	uint32_t LoopCount;
	void *pContext;
} MusicReplacer_XAUDIO2_BUFFER;

typedef struct {
	void *pCurrentBufferContext;
	uint32_t BuffersQueued;
	uint32_t SamplesPlayedLow;
	uint32_t SamplesPlayedHigh;
} MusicReplacer_XAUDIO2_VOICE_STATE;

typedef struct {
	uint32_t Flags;
	void *pOutputVoice;
} MusicReplacer_XAUDIO2_SEND_DESCRIPTOR;

typedef struct {
	uint32_t SendCount;
	MusicReplacer_XAUDIO2_SEND_DESCRIPTOR *pSends;
} MusicReplacer_XAUDIO2_VOICE_SENDS;

typedef struct {
	uint32_t CreationFlags;
	uint32_t ActiveFlags;
	uint32_t InputChannels;
	uint32_t InputSampleRate;
} MusicReplacer_XAUDIO2_VOICE_DETAILS;

typedef struct {
	void *pEffect;
	int32_t InitialState;
	uint32_t OutputChannels;
} MusicReplacer_XAUDIO2_EFFECT_DESCRIPTOR;

typedef struct {
	uint32_t EffectCount;
	MusicReplacer_XAUDIO2_EFFECT_DESCRIPTOR *pEffectDescriptors;
} MusicReplacer_XAUDIO2_EFFECT_CHAIN;

typedef struct {
	float WetDryMix;
	uint32_t ReflectionsDelay;
	uint8_t ReverbDelay;
	uint8_t RearDelay;
	uint8_t SideDelay;
	uint8_t PositionLeft;
	uint8_t PositionRight;
	uint8_t PositionMatrixLeft;
	uint8_t PositionMatrixRight;
	uint8_t EarlyDiffusion;
	uint8_t LateDiffusion;
	uint8_t LowEQGain;
	uint8_t LowEQCutoff;
	uint8_t HighEQGain;
	uint8_t HighEQCutoff;
	float RoomFilterFreq;
	float RoomFilterMain;
	float RoomFilterHF;
	float ReflectionsGain;
	float ReverbGain;
	float DecayTime;
	float Density;
	float RoomSize;
	int32_t DisableLateField;
} MusicReplacer_XAUDIO2FX_REVERB_PARAMETERS;

typedef struct {
	float FrequencyCenter0;
	float Gain0;
	float Bandwidth0;
	float FrequencyCenter1;
	float Gain1;
	float Bandwidth1;
	float FrequencyCenter2;
	float Gain2;
	float Bandwidth2;
	float FrequencyCenter3;
	float Gain3;
	float Bandwidth3;
} MusicReplacer_FXEQ_PARAMETERS;

typedef struct {
	float MaxDelay;
} MusicReplacer_FXECHO_INITDATA;

typedef struct {
	float WetDryMix;
	float Feedback;
	float Delay;
} MusicReplacer_FXECHO_PARAMETERS;
#pragma pack(pop)

int32_t MusicReplacer_XAudio2Create(void **engine, uint32_t flags, uint32_t processor) __asm__("XAudio2Create");
int32_t MusicReplacer_CreateAudioReverb(void **effect) __asm__("CreateAudioReverb");
int32_t MusicReplacer_CreateFX(const MusicReplacer_GUID *clsid, void **effect, const void *init_data, uint32_t init_size) __asm__("CreateFX");
]]

-- The effects voices' format. XAudio2's reverb takes 20,000 to 48,000 Hz, XAPOFX's EQ 22,000 to 48,000 Hz, and all of them stereo.
-- Every song with effects plays through the effects voice of its profile and setup, which converts its rate and channels.
-- They run at the output's rate when the effects take it, since XAudio2 sends a song to two voices at once only at one rate.
-- So a song crossfades between no effects and a profile on such an output, and a faster output gets the effects' fastest rate.
local EFFECTS_CHANNELS = 2
local EFFECTS_MIN_SAMPLE_RATE = 22000
local EFFECTS_MAX_SAMPLE_RATE = 48000

-- The classes CreateFX makes XAPOFX's effects from, CLSID_FXEQ and CLSID_FXEcho in xapofx.h.
local CLSID_FXEQ = { 0xF5E01117, 0xD6C4, 0x485A, { 0xA3, 0xF5, 0x69, 0x51, 0x96, 0xF3, 0xDB, 0xFA } }
local CLSID_FXECHO = { 0x5039D740, 0xF736, 0x449A, { 0x84, 0xD3, 0xA5, 0x62, 0x02, 0x55, 0x7B, 0x87 } }

-- The longest delay the echo is made for, xapofx.h's FXECHO_MAX_DELAY, so the Echo Delay setting can move all the way up.
-- The echo keeps a buffer this long, about 0.8 MB at 48,000 Hz in stereo.
local ECHO_MAX_DELAY_MS = 2000

-- Every effects voice's chain, in order: the EQ, then the echo, then the reverb.
-- So the echo repeats the song as the EQ shapes it, and the reverb places the song and its echoes in the room.
-- `name` is the effect's part of a setup's name, `parameters` the C structure of its parameters, and `what` its name in failures.
-- Each effect's index in the chain is its place here, counted from 0.
local CHAIN = {
	{ name = "eq", parameters = "MusicReplacer_FXEQ_PARAMETERS", what = "EQ" },
	{ name = "echo", parameters = "MusicReplacer_FXECHO_PARAMETERS", what = "echo" },
	{ name = "reverb", parameters = "MusicReplacer_XAUDIO2FX_REVERB_PARAMETERS", what = "reverb" },
}
local EFFECT_INDEX = {}
for position, effect in ipairs(CHAIN) do
	EFFECT_INDEX[effect.name] = position - 1
end

-- The effects setups a song can play through, by name, with the indexes of the effects each one turns on.
-- A setup's name joins the names of its effects with "+" in the chain's order, such as "eq+reverb".
-- There is a setup for every choice of one or more effects, seven for three effects.
-- Every setup's voice has the whole chain, with the effects it leaves out turned off, so each effect keeps its place in the chain.
local EFFECT_SETUPS = {}
for combination = 1, 2 ^ #CHAIN - 1 do
	local names, turned_on = {}, {}
	for position, effect in ipairs(CHAIN) do
		if math.floor(combination / 2 ^ (position - 1)) % 2 == 1 then
			names[#names + 1] = effect.name
			turned_on[position - 1] = true
		end
	end
	EFFECT_SETUPS[table.concat(names, "+")] = turned_on
end

-- XAudio2's default processor, processor 1. Microsoft advises it over choosing processors, which can get in the scheduler's way.
-- Setting more than one processor bit would also start a worker thread for each.
local XAUDIO2_DEFAULT_PROCESSOR = 1

-- XAudio2's own default for the highest frequency ratio a voice allows, which caps Playback Speed at 200%.
local XAUDIO2_DEFAULT_FREQ_RATIO = 2

local XAUDIO2_END_OF_STREAM = 0x40
local XAUDIO2_VOICE_NOSAMPLESPLAYED = 0x100

-- AudioCategory_GameEffects, XAudio2's default category.
-- Microsoft gives game music AudioCategory_GameMedia.
-- Windows mutes that category while another application plays music in the background, and Windows Media Player faded it out in game.
local AUDIO_CATEGORY_GAME_EFFECTS = 6

-- The formats XAudio2 can play. A voice for anything else is always refused, whatever state the engine is in.
local MIN_SAMPLE_RATE = 1000
local MAX_SAMPLE_RATE = 200000
local MAX_CHANNELS = 64

-- XAudio2 takes volumes from -2^24 to 2^24, where a negative one inverts the phase.
-- A volume here is never negative, so Voice:set_volume() keeps it between 0 and this.
local MAX_VOLUME = 2 ^ 24

-- The top 16 bits of an error HRESULT in XAudio2's own facility, such as XAUDIO2_E_DEVICE_INVALIDATED, or the audio client's.
-- XAudio2's own codes stand for invalid calls, failed effects, and a lost device, while an invalid argument has no code.
-- So neither prefix points at one voice's arguments.
local XAUDIO2_ERROR_PREFIX = 0x8896
local AUDCLNT_ERROR_PREFIX = 0x8889

-- Signatures with the object pointer first. IXAudio2 starts with IUnknown's three slots, and its voices have no IUnknown.
local CREATE_SOURCE_VOICE = { 5, "int32_t (*)(void *, void **, const MusicReplacer_WAVEFORMATEX *, uint32_t, float, void *, " ..
	"const MusicReplacer_XAUDIO2_VOICE_SENDS *, void *)" }
local CREATE_SUBMIX_VOICE = { 6, "int32_t (*)(void *, void **, uint32_t, uint32_t, uint32_t, uint32_t, void *, " ..
	"const MusicReplacer_XAUDIO2_EFFECT_CHAIN *)" }
local CREATE_MASTERING_VOICE = { 7, "int32_t (*)(void *, void **, uint32_t, uint32_t, uint32_t, const uint16_t *, void *, int32_t)" }
local DESTROY_VOICE = { 18, "void (*)(void *)" } -- IXAudio2Voice's slot, also used on the mastering voice.
local GET_VOICE_DETAILS = { 0, "void (*)(void *, MusicReplacer_XAUDIO2_VOICE_DETAILS *)" } -- IXAudio2Voice's slot.
local SET_EFFECT_PARAMETERS = { 6, "int32_t (*)(void *, uint32_t, const void *, uint32_t, uint32_t)" } -- IXAudio2Voice's slot.

-- Slots 0 to 18 are IXAudio2Voice's, and 19 onward are IXAudio2SourceVoice's.
local VOICE_METHODS = {
	set_output_voices = { 1, "int32_t (*)(void *, const MusicReplacer_XAUDIO2_VOICE_SENDS *)" },
	set_volume = { 12, "int32_t (*)(void *, float, uint32_t)" },
	set_output_matrix = { 16, "int32_t (*)(void *, void *, uint32_t, uint32_t, const float *, uint32_t)" },
	get_output_matrix = { 17, "void (*)(void *, void *, uint32_t, uint32_t, float *)" },
	destroy_voice = DESTROY_VOICE,
	start = { 19, "int32_t (*)(void *, uint32_t, uint32_t)" },
	stop = { 20, "int32_t (*)(void *, uint32_t, uint32_t)" },
	submit_source_buffer = { 21, "int32_t (*)(void *, const MusicReplacer_XAUDIO2_BUFFER *, void *)" },
	get_state = { 25, "void (*)(void *, MusicReplacer_XAUDIO2_VOICE_STATE *, uint32_t)" },
	set_frequency_ratio = { 26, "int32_t (*)(void *, float, uint32_t)" },
}

local NativeFfi = nil
local ffi = nil
local library = nil -- Kept for the engine's lifetime, since a collected ffi library unloads its DLL.
local engine = nil
local mastering_voice = nil
local mastering_channels = 0 -- The output's channels, which a song's send to it is mixed into.
local mastering_rate = 0 -- The output's sample rate, which Windows' audio device sets.
local effects_rate = EFFECTS_MAX_SAMPLE_RATE -- The effects voices' sample rate, the output's when the effects take it.
local init_error = nil
local init_can_retry = false -- True when init_error came from creating the engine or its output, which an audio device coming back can fix.
local failure = nil -- Why the engine stopped working, or nil.

-- A song's effects are named by its effect profile's number and its setup's name, such as "2/eq+reverb".
-- Each profile has its own effect parameters, so the songs of two profiles sound different with the same effects on.
local EFFECTS_PATTERN = "^(%d+)/(.+)$"

-- Each effects voice by its effects' name, such as "2/eq+reverb", made the first time a song asks for those effects.
-- Each holds `voice`, `profile`, and `sends`, the send list that points source voices at it.
-- `descriptor` is the send list's descriptor.
-- The descriptor is kept here, since the garbage collector would free it while the send list still points to it.
-- `senders` counts the source voices sending to it, and `idle_seconds` how long it has had none.
local effects_voices = {}

-- How long an effects voice stays once no song sends to it, so a song that comes back soon finds it ready, and the reverb's tail rings out.
-- XAudio2 runs every effects voice on every pass, even with nothing sent to it, measured at about 0.3% of its audio thread each.
-- So a voice no song has used for this long is freed, and is made again if a song asks for those effects later.
local EFFECTS_IDLE_SECONDS = 30
local effects_error = nil -- Why an effects voice could not be made, or nil. Songs then play without effects.
-- Each profile's effect parameters, by profile number and then by the effect's name in CHAIN.
-- They are as Reverb.native(), Equalizer.native(), and Echo.native() give them.
-- They are kept so a voice made later, or a rebuilt engine's voices, get them too.
local effect_parameters = {}

local function call(object, method, ...)
	return NativeFfi.call(object, method[1], method[2], ...)
end

-- `native_ffi` is a loaded native_ffi.lua.
function XAudio.init(native_ffi)
	NativeFfi = native_ffi
	ffi = native_ffi and native_ffi.ffi
end

-- Creates the engine and its output once. Returns false, with XAudio.error() saying why, when it cannot.
function XAudio.available()
	if engine ~= nil then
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
		library = ffi.load("xaudio2_9")
	end)

	if not ok then
		init_error = "loading XAudio2 failed: " .. tostring(err)
		return false
	end

	NativeFfi.ensure_com()

	local out = ffi.new("void *[1]")
	local hresult = library.MusicReplacer_XAudio2Create(out, 0, XAUDIO2_DEFAULT_PROCESSOR)
	if not NativeFfi.succeeded(hresult) then
		init_error = "XAudio2Create failed with " .. NativeFfi.hex(hresult)
		init_can_retry = true
		return false
	end
	local created = out[0]

	-- This fails while Windows has no audio output at all, for example right after the only headset is unplugged.
	-- A nil device ID asks for Windows' default output.
	hresult = call(created, CREATE_MASTERING_VOICE, out, 0, 0, 0, nil, nil, AUDIO_CATEGORY_GAME_EFFECTS)
	if not NativeFfi.succeeded(hresult) then
		NativeFfi.release(created)
		init_error = "creating the output failed with " .. NativeFfi.hex(hresult)
		init_can_retry = true
		return false
	end

	engine = created
	mastering_voice = out[0]
	local details = ffi.new("MusicReplacer_XAUDIO2_VOICE_DETAILS")
	call(mastering_voice, GET_VOICE_DETAILS, details)
	mastering_channels = details.InputChannels
	mastering_rate = details.InputSampleRate
	effects_rate = EFFECTS_MAX_SAMPLE_RATE
	if mastering_rate >= EFFECTS_MIN_SAMPLE_RATE and mastering_rate <= EFFECTS_MAX_SAMPLE_RATE then
		effects_rate = mastering_rate
	end
	return true
end

function XAudio.error()
	return init_error
end

-- True when the engine could not be created for a reason that can pass, such as having no audio output.
-- Calling XAudio.shutdown() clears the error, so the next XAudio.available() tries again.
function XAudio.can_retry()
	return init_error ~= nil and init_can_retry
end

-- Why the engine stopped working, or nil. Destroy every voice, call XAudio.shutdown(), and start again to recover.
function XAudio.failure()
	return failure
end

local function is_engine_error(hresult)
	local prefix = math.floor((hresult < 0 and hresult + 2 ^ 32 or hresult) / 65536)
	return prefix == XAUDIO2_ERROR_PREFIX or prefix == AUDCLNT_ERROR_PREFIX
end

-- Why XAudio2 can never play `format`, or nil when it can.
function XAudio.format_error(format)
	local channels, rate = format.nChannels, format.nSamplesPerSec
	if channels < 1 or channels > MAX_CHANNELS or rate < MIN_SAMPLE_RATE or rate > MAX_SAMPLE_RATE then
		return string.format("XAudio2 cannot play %d channel(s) at %d Hz", channels, rate)
	end
	return nil
end

-- Copies profile `profile`'s kept parameters of the effect named `name` into it in the chain of every effects voice of that profile.
-- Returns false when XAudio2 refuses them.
-- With no effects voice yet, nothing is copied, which matters at startup: XAudio2 and its C structures are not loaded until a song plays.
local function apply_effect(profile, name)
	local parameters = effect_parameters[profile] and effect_parameters[profile][name]
	if not parameters or next(effects_voices) == nil then
		return true
	end

	local index = EFFECT_INDEX[name]
	local effect = CHAIN[index + 1]
	local native = ffi.new(effect.parameters)
	for field, value in pairs(parameters) do
		native[field] = value
	end

	local applied = true
	for _, effects in pairs(effects_voices) do
		if effects.profile == profile then
			local hresult = call(effects.voice, SET_EFFECT_PARAMETERS, index, native, ffi.sizeof(native), 0)
			if not NativeFfi.succeeded(hresult) then
				applied = false
				if is_engine_error(hresult) then
					failure = failure or string.format("setting the %s failed with %s", effect.what, NativeFfi.hex(hresult))
				end
			end
		end
	end
	return applied
end

local function xapofx_class(clsid)
	return NativeFfi.guid(clsid[1], clsid[2], clsid[3], clsid[4])
end

-- Makes the effect named `name` into `out`, a void * slot. Returns the HRESULT.
local function create_effect(name, out)
	if name == "eq" then
		return library.MusicReplacer_CreateFX(xapofx_class(CLSID_FXEQ), out, nil, 0)
	elseif name == "echo" then
		local init = ffi.new("MusicReplacer_FXECHO_INITDATA")
		init.MaxDelay = ECHO_MAX_DELAY_MS
		return library.MusicReplacer_CreateFX(xapofx_class(CLSID_FXECHO), out, init, ffi.sizeof(init))
	end
	return library.MusicReplacer_CreateAudioReverb(out)
end

-- The send list to the voice of the effects named `effects`, such as "2/eq+reverb", made the first time a song asks for them.
-- Returns nil, with XAudio.effects_error() saying why, when the voice cannot be made.
-- The voice sends to the output, so a song sent to it plays with its effects.
local function effects_sends(effects)
	local profile, setup = effects:match(EFFECTS_PATTERN)
	local turned_on = setup and EFFECT_SETUPS[setup]
	if not turned_on then
		return nil
	end
	profile = tonumber(profile)
	if effects_voices[effects] then
		return effects_voices[effects].sends
	end
	if effects_error then
		return nil
	end

	local effects_out = ffi.new("void *[?]", #CHAIN)
	for position, effect in ipairs(CHAIN) do
		local hresult = create_effect(effect.name, effects_out + (position - 1))
		if not NativeFfi.succeeded(hresult) then
			for made = 0, position - 2 do
				NativeFfi.release(effects_out[made])
			end
			effects_error = string.format("creating the %s failed with %s", effect.what, NativeFfi.hex(hresult))
			return nil
		end
	end

	local descriptors = ffi.new("MusicReplacer_XAUDIO2_EFFECT_DESCRIPTOR[?]", #CHAIN)
	for index = 0, #CHAIN - 1 do
		descriptors[index].pEffect = effects_out[index]
		descriptors[index].InitialState = turned_on[index] and 1 or 0
		descriptors[index].OutputChannels = EFFECTS_CHANNELS
	end
	local chain = ffi.new("MusicReplacer_XAUDIO2_EFFECT_CHAIN")
	chain.EffectCount = #CHAIN
	chain.pEffectDescriptors = descriptors

	local out = ffi.new("void *[1]")
	local hresult = call(engine, CREATE_SUBMIX_VOICE, out, EFFECTS_CHANNELS, effects_rate, 0, 0, nil, chain)
	-- The voice holds its own reference to each effect, so these are let go either way.
	for index = 0, #CHAIN - 1 do
		NativeFfi.release(effects_out[index])
	end
	if not NativeFfi.succeeded(hresult) then
		effects_error = "creating the effects voice failed with " .. NativeFfi.hex(hresult)
		if is_engine_error(hresult) then
			failure = failure or effects_error
		end
		return nil
	end

	-- One send list serves every source voice that sends to this voice.
	local descriptor = ffi.new("MusicReplacer_XAUDIO2_SEND_DESCRIPTOR[1]")
	descriptor[0].Flags = 0
	descriptor[0].pOutputVoice = out[0]
	local sends = ffi.new("MusicReplacer_XAUDIO2_VOICE_SENDS")
	sends.SendCount = 1
	sends.pSends = descriptor
	effects_voices[effects] = { voice = out[0], profile = profile, sends = sends, descriptor = descriptor, senders = 0, idle_seconds = 0 }

	for _, effect in ipairs(CHAIN) do
		apply_effect(profile, effect.name)
	end
	return sends
end

-- Counts a source voice in or out of the senders of the effects voice named `effects`, which nil leaves alone.
local function count_sender(effects, change)
	local effects_voice = effects and effects_voices[effects]
	if effects_voice then
		effects_voice.senders = effects_voice.senders + change
		effects_voice.idle_seconds = 0
	end
end

-- Frees the effects voices that no song has sent to for EFFECTS_IDLE_SECONDS. Call on every update.
-- XAudio2 cannot free a voice that another voice sends to, so a voice with senders always stays.
function XAudio.free_idle_effects(dt)
	for effects, effects_voice in pairs(effects_voices) do
		if effects_voice.senders > 0 then
			effects_voice.idle_seconds = 0
		else
			effects_voice.idle_seconds = effects_voice.idle_seconds + dt
			if effects_voice.idle_seconds >= EFFECTS_IDLE_SECONDS then
				call(effects_voice.voice, DESTROY_VOICE)
				effects_voices[effects] = nil
			end
		end
	end
end

-- Why the effects could not be made, such as on a Windows whose XAudio2 has no reverb, EQ, or echo, or nil.
-- Songs still play then, only without effects.
function XAudio.effects_error()
	return effects_error
end

-- Sets effect profile `profile`'s reverb to `parameters`, the fields of XAUDIO2FX_REVERB_PARAMETERS as Reverb.native() gives them.
-- Every effects voice of that profile gets them at once, and one made later gets them when it is made.
function XAudio.set_reverb(profile, parameters)
	effect_parameters[profile] = effect_parameters[profile] or {}
	effect_parameters[profile].reverb = parameters
	return apply_effect(profile, "reverb")
end

-- Sets effect profile `profile`'s EQ to `parameters`, the fields of FXEQ_PARAMETERS as Equalizer.native() gives them.
-- Every effects voice of that profile gets them at once, and one made later gets them when it is made.
function XAudio.set_eq(profile, parameters)
	effect_parameters[profile] = effect_parameters[profile] or {}
	effect_parameters[profile].eq = parameters
	return apply_effect(profile, "eq")
end

-- Sets effect profile `profile`'s echo to `parameters`, the fields of FXECHO_PARAMETERS as Echo.native() gives them.
-- Every effects voice of that profile gets them at once, and one made later gets them when it is made.
function XAudio.set_echo(profile, parameters)
	effect_parameters[profile] = effect_parameters[profile] or {}
	effect_parameters[profile].echo = parameters
	return apply_effect(profile, "echo")
end

local Voice = {}
Voice.__index = Voice

-- Creates a stopped voice for PCM in `format`, a MusicReplacer_WAVEFORMATEX.
-- With `opts.effects`, the name of a profile's effects such as "2/eq+reverb", it plays through their voice.
-- It plays straight to the output with no setup, or when the effects could not be made.
-- Returns the voice, or nil, why, and true when XAudio2 itself refused the voice, which a failed engine also does.
-- A refusal counts as an engine failure only for an error in XAudio2's own facility or the audio client's, which no file's format causes.
function XAudio.create_voice(format, opts)
	if not XAudio.available() then
		return nil, init_error, false
	end

	local sends = opts and opts.effects and effects_sends(opts.effects) or nil

	local out = ffi.new("void *[1]")
	local hresult = call(engine, CREATE_SOURCE_VOICE, out, format, 0, XAUDIO2_DEFAULT_FREQ_RATIO, nil, sends, nil)
	if not NativeFfi.succeeded(hresult) then
		local reason = "creating a voice failed with " .. NativeFfi.hex(hresult)
		if is_engine_error(hresult) then
			failure = failure or reason
		end
		return nil, reason, true
	end

	local pointer = out[0]
	local effects = sends and opts.effects or nil
	count_sender(effects, 1)

	-- The voice's methods run every frame, so they are bound once instead of cast on every call, which keeps the Lua heap quiet.
	local vtable = ffi.cast("MusicReplacer_ComObject *", pointer).lpVtbl
	local methods = {}
	for name, method in pairs(VOICE_METHODS) do
		methods[name] = ffi.cast(ffi.typeof(method[2]), vtable[method[1]])
	end

	return setmetatable({
		pointer = pointer,
		methods = methods,
		channels = format.nChannels,
		effects = effects, -- The name of the effects voice it sends to, or nil.
		-- Both are made once, so submitting and polling allocate nothing on the Lua heap.
		-- XAudio2 lets the buffer descriptor be reused as soon as SubmitSourceBuffer returns. Only the audio it points to must stay alive.
		buffer = ffi.new("MusicReplacer_XAUDIO2_BUFFER"),
		state = ffi.new("MusicReplacer_XAUDIO2_VOICE_STATE"),
	}, Voice)
end

-- `flags` is XAUDIO2_VOICE_NOSAMPLESPLAYED when only the queue is needed, which spares XAudio2 working out the samples played.
local function read_state(self, flags)
	self.methods.get_state(self.pointer, self.state, flags)
	return self.state
end

-- Calls one of the voice's methods. A destroyed voice has no native object left, so it is not called at all.
local function checked_voice(self, what, name, ...)
	if self.pointer == nil then
		return false
	end

	local hresult = self.methods[name](self.pointer, ...)
	if NativeFfi.succeeded(hresult) then
		return true
	end

	local reason = string.format("%s failed with %s", what, NativeFfi.hex(hresult))
	if is_engine_error(hresult) then
		failure = failure or reason
	else
		self.error = self.error or reason
	end
	return false
end

-- Why one of this voice's calls failed while the engine works, or nil.
function Voice:failure()
	return self.error
end

-- Buffers submitted and not yet played.
function Voice:queued()
	if self.pointer == nil then
		return 0
	end
	return read_state(self, XAUDIO2_VOICE_NOSAMPLESPLAYED).BuffersQueued
end

-- Samples played since the voice was created, across every buffer.
-- Read as two halves, since a 64-bit field would come back as a new object on every read.
function Voice:samples_played()
	if self.pointer == nil then
		return 0
	end
	local state = read_state(self, 0)
	return state.SamplesPlayedLow + state.SamplesPlayedHigh * 4294967296
end

-- Queues `bytes` at `data`. The caller keeps that memory alive until the queue has moved past it.
-- `last` marks the end of the stream. Returns false when XAudio2 refuses the buffer.
-- player.lua never queues more than its 16 slots, far below XAudio2's 64, so the queue cannot be full here.
function Voice:submit(data, bytes, last)
	local buffer = self.buffer
	buffer.Flags = last and XAUDIO2_END_OF_STREAM or 0
	buffer.AudioBytes = bytes
	buffer.pAudioData = data

	return checked_voice(self, "submitting audio", "submit_source_buffer", buffer, nil)
end

-- Volume as a linear amplitude scale. 1 plays the audio as decoded, 0 is silent. Returns false when XAudio2 refuses it.
function Voice:set_volume(volume)
	-- NaN fails every comparison, so it falls to 0 here instead of reaching XAudio2.
	local safe = volume > 0 and math.min(volume, MAX_VOLUME) or 0
	return checked_voice(self, "setting a volume", "set_volume", safe, 0)
end

-- Sends the voice through the voice of the effects named `effects`, such as "2/eq+reverb", or straight to the output with nil.
-- The change takes effect from the voice's next processing pass.
-- Effects that could not be made leave it playing straight to the output. Returns false when XAudio2 refuses the change.
-- A crossfade under way ends where it is, since its sends are replaced.
function Voice:set_effects(effects)
	local sends = effects and effects_sends(effects) or nil
	if not checked_voice(self, "changing a voice's output", "set_output_voices", sends) then
		return false
	end
	if self.crossfade then
		count_sender(self.crossfade.target, -1)
		self.crossfade = nil
	end
	count_sender(self.effects, -1)
	self.effects = sends and effects or nil
	count_sender(self.effects, 1)
	return true
end

-- The voice a song sends to for the effects named `effects`, and that voice's channels: the effects voice, or the output for nil.
local function destination(effects)
	local effects_voice = effects and effects_voices[effects]
	if effects_voice then
		return effects_voice.voice, EFFECTS_CHANNELS
	end
	return mastering_voice, mastering_channels
end

-- XAudio2's default mix of the voice into `to_voice`, which it sets up for each new send, as a matrix to scale.
local function default_matrix(self, to_voice, to_channels)
	local matrix = ffi.new("float[?]", self.channels * to_channels)
	self.methods.get_output_matrix(self.pointer, to_voice, self.channels, to_channels, matrix)
	return matrix
end

-- Starts a crossfade from the effects the voice plays through to those named `effects`, or to none with nil.
-- The voice sends to both until Voice:end_effects_crossfade(), and Voice:set_effects_mix() moves the share between them.
-- Returns false, with nothing changed, when there is nothing to crossfade, one is already under way, or XAudio2 refuses the sends.
function Voice:begin_effects_crossfade(effects)
	if self.pointer == nil or self.crossfade then
		return false
	end
	local target = effects and effects_sends(effects) and effects or nil
	if target == self.effects then
		return false
	end
	-- XAudio2 refuses sends to voices of different sample rates as an invalid call, which counts as a failed engine.
	-- The effects voices run at the output's rate only when the effects take it, so a crossfade to or from no effects needs that.
	if (target == nil or self.effects == nil) and mastering_rate ~= effects_rate then
		return false
	end

	local from_voice, from_channels = destination(self.effects)
	local to_voice, to_channels = destination(target)
	local descriptor = ffi.new("MusicReplacer_XAUDIO2_SEND_DESCRIPTOR[2]")
	descriptor[0].Flags = 0
	descriptor[0].pOutputVoice = from_voice
	descriptor[1].Flags = 0
	descriptor[1].pOutputVoice = to_voice
	local sends = ffi.new("MusicReplacer_XAUDIO2_VOICE_SENDS")
	sends.SendCount = 2
	sends.pSends = descriptor
	if not checked_voice(self, "changing a voice's output", "set_output_voices", sends) then
		return false
	end

	count_sender(target, 1)
	-- The send list and the matrices stay referenced here, so the garbage collector cannot free them while a call still reads them.
	self.crossfade = {
		target = target,
		descriptor = descriptor,
		sends = sends,
		from = { voice = from_voice, channels = from_channels, default = default_matrix(self, from_voice, from_channels),
			levels = ffi.new("float[?]", self.channels * from_channels) },
		to = { voice = to_voice, channels = to_channels, default = default_matrix(self, to_voice, to_channels),
			levels = ffi.new("float[?]", self.channels * to_channels) },
	}
	return self:set_effects_mix(0)
end

-- Sets one send of a crossfade to its default mix times `gain`.
local function scale_send(self, send, gain)
	for index = 0, self.channels * send.channels - 1 do
		send.levels[index] = send.default[index] * gain
	end
	return checked_voice(self, "mixing a voice's effects", "set_output_matrix", send.voice, self.channels, send.channels, send.levels, 0)
end

-- Moves a crossfade under way to `share` of the way to its new effects, from 0 to 1.
-- The two sends carry the same song, so their levels add up to 1 on a straight line, which keeps its loudness even.
-- Returns false when no crossfade is under way or XAudio2 refuses the levels.
function Voice:set_effects_mix(share)
	local crossfade = self.crossfade
	if not crossfade or self.pointer == nil then
		return false
	end
	local from_ok = scale_send(self, crossfade.from, 1 - share)
	local to_ok = scale_send(self, crossfade.to, share)
	return from_ok and to_ok
end

-- Ends a crossfade under way, with the voice sending to its new effects alone. Returns false when XAudio2 refuses the change.
function Voice:end_effects_crossfade()
	local crossfade = self.crossfade
	if not crossfade then
		return true
	end
	self.crossfade = nil

	local target_voice = crossfade.target and effects_voices[crossfade.target]
	local ok = checked_voice(self, "changing a voice's output", "set_output_voices", target_voice and target_voice.sends or nil)
	count_sender(self.effects, -1)
	self.effects = crossfade.target
	return ok
end

-- Plays the voice at `speed` times its rate, which raises or lowers its pitch with it, like a tape, from its next processing pass.
-- Its samples played still count the song's own samples, so positions read from them stay in the song's time.
-- Returns false when XAudio2 refuses it.
function Voice:set_speed(speed)
	return checked_voice(self, "setting a voice's speed", "set_frequency_ratio", speed, 0)
end

-- Returns false when XAudio2 refuses it.
function Voice:start()
	return checked_voice(self, "starting a voice", "start", 0, 0)
end

-- Returns false when XAudio2 refuses it.
function Voice:stop()
	return checked_voice(self, "stopping a voice", "stop", 0, 0)
end

-- Stops and frees the voice. DestroyVoice waits for XAudio2's thread to be idle.
-- So XAudio2 has finished with every buffer once this returns.
function Voice:destroy()
	if self.pointer ~= nil then
		self.methods.destroy_voice(self.pointer)
		self.pointer = nil
		count_sender(self.effects, -1)
		self.effects = nil
		if self.crossfade then
			count_sender(self.crossfade.target, -1)
			self.crossfade = nil
		end
	end
end

-- Frees the output and the engine. Destroy every voice first, since XAudio2 cannot destroy the output while a voice exists.
-- The effects voices go first, since every song that sent to them is gone by then.
-- A failure to make one is forgotten too, so a rebuilt engine tries again.
-- The effects' parameters are kept for the next effects voices.
function XAudio.shutdown()
	for _, effects in pairs(effects_voices) do
		call(effects.voice, DESTROY_VOICE)
	end
	effects_voices = {}
	effects_error = nil

	if mastering_voice ~= nil then
		call(mastering_voice, DESTROY_VOICE)
		mastering_voice = nil
	end

	if engine ~= nil then
		NativeFfi.release(engine)
		engine = nil
	end

	failure = nil
	init_error = nil
	init_can_retry = false
end

return XAudio
