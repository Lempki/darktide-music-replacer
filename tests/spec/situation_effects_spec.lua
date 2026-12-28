-- Pins the parts of situation_effects.lua that music_replacer_spec.lua does not reach.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module over `settings`, with every situation at no intensity.
local function new_situation_effects(settings)
	local engine = FakeEngine.new({ settings = settings or {} })
	local SituationEffects = engine:load("modules/playback/situation_effects")
	SituationEffects.init(engine.mod, {
		audio_client = {},
		context = { intensity = function() return nil end },
	})
	return SituationEffects
end

describe("situation_effects.lua", function()
	it("plays Global for no situation, and for an Effects choice the dropdown no longer offers", function()
		local SituationEffects = new_situation_effects({ effects_hub = "profile_9", use_echo_0 = true, use_speed_0 = true, playback_speed_0 = 150 })

		assert_equal(SituationEffects.effects_for(nil), "0/echo")
		assert_equal(SituationEffects.speed_for(nil), 1.5)
		assert_equal(SituationEffects.effects_for("hub"), "0/echo")
		assert_equal(SituationEffects.speed_for("hub"), 1.5)
	end)

	it("routes a situation's songs by its own Effects settings, and by none of another situation's", function()
		local SituationEffects = new_situation_effects()

		assert_equal(SituationEffects.is_routing_setting("effects_horde", "horde"), true)
		assert_equal(SituationEffects.is_routing_setting("horde_effects_low", "horde"), true)
		assert_equal(SituationEffects.is_routing_setting("effects_hub", "horde"), false)
		assert_equal(SituationEffects.is_routing_setting("event_effects_low", "horde"), false)
		assert_equal(SituationEffects.is_routing_setting("horde_effects_low", nil), false)
	end)
end)
