-- Checks that voice_chat.lua finds another player speaking in voice chat, and logs each start and stop once, without a name.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module, its log lines, and the voice channels the game's chat manager lists, by handle.
local function new_voice_chat()
	local VoiceChat = FakeEngine.new():load("modules/situations/voice_chat")
	local logged = {}
	local channels = {}
	rawset(Managers, "chat", { connected_voip_channels = function() return channels end })
	VoiceChat.init(function(text) logged[#logged + 1] = text end)
	return VoiceChat, logged, channels
end

-- A player as the game keeps them in a voice channel, speaking unless `fields` says otherwise.
local function participant(fields)
	local entry = { displayname = "Secret Name", account_id = "secret-account", is_speaking = true, is_muted_for_me = false, is_current_user = false }
	for key, value in pairs(fields or {}) do
		entry[key] = value
	end
	return entry
end

describe("voice_chat.lua", function()
	it("finds another player speaking in any voice channel", function()
		local VoiceChat, _, channels = new_voice_chat()
		channels.mission = { tag = "MISSION", participants = { you = participant({ is_current_user = true, is_speaking = false }) } }
		channels.party = { tag = "PARTY", participants = { friend = participant({ is_speaking = false }) } }
		assert_equal(VoiceChat.update(0.1), false)

		channels.party.participants.friend.is_speaking = true
		assert_equal(VoiceChat.update(0.1), true)
	end)

	it("leaves out your own voice", function()
		local VoiceChat, logged, channels = new_voice_chat()
		channels.party = { participants = { you = participant({ is_current_user = true }) } }

		assert_equal(VoiceChat.update(0.1), false)
		assert_deep_equal(logged, {})
	end)

	it("leaves out a player you have muted, also once they are muted while speaking", function()
		local VoiceChat, _, channels = new_voice_chat()
		local friend = participant()
		channels.party = { participants = { friend = friend } }
		assert_equal(VoiceChat.update(0.1), true)

		friend.is_muted_for_me = true
		assert_equal(VoiceChat.update(0.1), false)
	end)

	it("finds one player speaking beside others who are muted or quiet", function()
		local VoiceChat, _, channels = new_voice_chat()
		channels.mission = { participants = {
			muted = participant({ is_muted_for_me = true }),
			quiet = participant({ is_speaking = false }),
			friend = participant(),
		} }

		assert_equal(VoiceChat.update(0.1), true)
	end)

	it("stops once a speaking player leaves, or their channel closes", function()
		local VoiceChat, _, channels = new_voice_chat()
		channels.party = { participants = { friend = participant() } }
		assert_equal(VoiceChat.update(0.1), true)
		channels.party.participants.friend = nil
		assert_equal(VoiceChat.update(0.1), false)

		channels.party.participants.friend = participant()
		assert_equal(VoiceChat.update(0.1), true)
		channels.party = nil
		assert_equal(VoiceChat.update(0.1), false)
	end)

	it("finds no one speaking before the game has a chat manager", function()
		local VoiceChat, logged = new_voice_chat()
		rawset(Managers, "chat", nil)

		assert_equal(VoiceChat.update(0.1), false)
		assert_deep_equal(logged, {})
	end)

	it("logs each start and stop once, with how long the speech and the pause lasted, and never who spoke", function()
		local VoiceChat, logged, channels = new_voice_chat()
		local friend = participant()
		channels.party = { participants = { friend = friend } }
		VoiceChat.update(0.1)
		VoiceChat.update(1)
		VoiceChat.update(1)

		friend.is_speaking = false
		VoiceChat.update(0.5)
		VoiceChat.update(0.7)

		friend.is_speaking = true
		VoiceChat.update(0.5)
		assert_deep_equal(logged, {
			"[voice] another player speaks",
			"[voice] no other player speaks now, after 2.5s of speech",
			"[voice] another player speaks, 1.2s after the last speech",
		})
	end)

	it("logs a failure to read the game once, and finds no one speaking", function()
		local VoiceChat, logged = new_voice_chat()
		rawset(Managers, "chat", { connected_voip_channels = function() error("no voice", 0) end })

		assert_equal(VoiceChat.update(0.1), false)
		assert_equal(VoiceChat.update(0.1), false)
		assert_deep_equal(logged, { "[voice] could not read the voice chat: no voice" })
	end)
end)
