-- Pins the parts of lowering.lua that music_replacer_spec.lua does not reach.
-- The context, the dialogue, and the voice chat are stand-ins.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module as it is right after a load, and `game`, which says whether a menu is open, a line plays, and a player speaks.
-- `game` also counts how often the dialogue and the voice chat were updated.
local function new_lowering(settings)
	local game = { dialogue_updates = 0, voice_chat_updates = 0 }
	local engine = FakeEngine.new({ settings = settings })
	local Lowering = engine:load("modules/playback/lowering")
	Lowering.init(engine.mod, {
		context = {
			current = function() return "hub" end,
			menu_open = function() return game.is_menu_open == true end,
		},
		dialogue = {
			update = function()
				game.dialogue_updates = game.dialogue_updates + 1
				return game.is_line_playing == true
			end,
		},
		voice_chat = {
			update = function()
				game.voice_chat_updates = game.voice_chat_updates + 1
				return game.is_player_speaking == true
			end,
		},
	})
	return Lowering, game
end

describe("lowering.lua", function()
	it("lowers nothing right after a load, with every way to lower the music on", function()
		local Lowering = new_lowering({ lower_for_menus = true, lower_for_dialogue = true, lower_for_voice_chat = true })

		assert_equal(Lowering.update(0, "hub"), 1)
		assert_equal(Lowering.reason(), nil)
	end)

	it("updates the dialogue and the voice chat on every tick, whatever lowers the music and whatever is off", function()
		for _, is_on in ipairs({ true, false }) do
			local Lowering, game = new_lowering({ lower_for_menus = is_on, lower_for_dialogue = is_on, lower_for_voice_chat = is_on })
			game.is_menu_open, game.is_line_playing, game.is_player_speaking = true, true, true

			Lowering.update(0.1, "hub")
			Lowering.update(0.1, "hub")

			assert_equal(game.dialogue_updates, 2)
			assert_equal(game.voice_chat_updates, 2)
		end
	end)
end)
