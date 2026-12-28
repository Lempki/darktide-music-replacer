-- Pins the parts of situation_settings.lua that music_replacer_spec.lua does not reach.

local FakeEngine = require("tests.helpers.fake_engine")

local function new_situation_settings()
	local engine = FakeEngine.new({ settings = {} })
	local SituationSettings = engine:load("modules/situations/situation_settings")
	SituationSettings.init(engine.mod)
	return SituationSettings
end

describe("situation_settings.lua", function()
	it("plays a situation without a Volume setting, such as the Meat Grinder, at the full share", function()
		assert_equal(new_situation_settings().volume_share("meat_grinder"), 1)
	end)

	it("reads no situation as the full share and no Fade Length of its own", function()
		local SituationSettings = new_situation_settings()

		assert_equal(SituationSettings.volume_share(nil), 1)
		assert_equal(SituationSettings.fade_seconds(nil), nil)
	end)
end)
