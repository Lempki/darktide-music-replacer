-- Checks that vanilla_volume.lua holds the game's music parameter at its share of the Music slider.
-- It also checks that it follows the slider when the game sets the parameter itself.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module, the engine, and its detailed log lines, with the game's Music slider at `slider`.
-- `missing`, if given, is what the game does not have, as FakeEngine.new() takes it.
local function new_vanilla_volume(slider, missing)
	local engine = FakeEngine.new({ user_settings = { options_music_slider = slider }, missing = missing })
	local VanillaVolume = engine:load("modules/situations/vanilla_volume")
	local logged = {}
	VanillaVolume.init(function(text) logged[#logged + 1] = text end)
	return VanillaVolume, engine, logged
end

local function music_parameter(engine)
	return engine.wwise_parameters.options_music_slider
end

local function is_music_paused(engine)
	return engine.paused_ids[1] == true
end

describe("vanilla_volume.lua", function()
	it("sets the game's music to its share of the Music slider, and logs a share once it has stayed the same for a second", function()
		local VanillaVolume, engine, logged = new_vanilla_volume(60)

		VanillaVolume.update(0.1, 0.5)
		assert_equal(music_parameter(engine), 30)
		VanillaVolume.update(0.9, 0.5)
		assert_deep_equal(logged, {})

		VanillaVolume.update(0.2, 0.5)
		VanillaVolume.update(5, 0.5)
		assert_deep_equal(logged, { "[vanilla] the game's music plays at 50% of the Music slider" })
	end)

	it("follows a drag of the setting at once, and logs only the share it ends on", function()
		local VanillaVolume, engine, logged = new_vanilla_volume(100)

		-- The whole drag takes longer than a second, but no share lasts that long before its end.
		for percent = 99, 40, -1 do
			VanillaVolume.update(0.1, percent / 100)
			assert_equal(music_parameter(engine), 100 * (percent / 100))
		end
		assert_deep_equal(logged, {})

		VanillaVolume.update(1.1, 0.4)
		assert_deep_equal(logged, { "[vanilla] the game's music plays at 40% of the Music slider" })
	end)

	it("logs nothing for a drag that ends on the share logged last", function()
		local VanillaVolume, _, logged = new_vanilla_volume(60)
		VanillaVolume.update(0.1, 0.5)
		VanillaVolume.update(1.1, 0.5)

		VanillaVolume.update(0.1, 0.7)
		VanillaVolume.update(0.1, 0.5)
		VanillaVolume.update(1.1, 0.5)
		assert_deep_equal(logged, { "[vanilla] the game's music plays at 50% of the Music slider" })
	end)

	it("leaves the parameter alone while it already holds the wanted value", function()
		local VanillaVolume, engine, logged = new_vanilla_volume(60)

		VanillaVolume.update(1.1, 1)
		assert_deep_equal(engine.parameter_calls, {})
		assert_deep_equal(logged, {})

		VanillaVolume.update(0.1, 0.5)
		VanillaVolume.update(0.1, 0.5)
		assert_deep_equal(engine.parameter_calls, { { "options_music_slider", 30 } })
	end)

	it("fades the game's music out for a pause and back in after it, over half a second each, whatever the Music slider does", function()
		local VanillaVolume, engine = new_vanilla_volume(60)
		VanillaVolume.update(0.1, 0.5, false)

		VanillaVolume.update(0.25, 0.5, true)
		assert_equal(music_parameter(engine), 15)
		VanillaVolume.update(0.25, 0.5, true)
		assert_equal(music_parameter(engine), 0)

		engine.user_settings.options_music_slider = 80
		Wwise.set_parameter("options_music_slider", 80)
		VanillaVolume.update(5, 0.5, true)
		assert_equal(music_parameter(engine), 0)

		VanillaVolume.update(0.25, 0.5, false)
		assert_equal(music_parameter(engine), 20)
		VanillaVolume.update(5, 0.5, false)
		assert_equal(music_parameter(engine), 40)
	end)

	it("pauses the game's music once it has faded out, and continues it before it fades back in", function()
		local VanillaVolume, engine, logged = new_vanilla_volume(60)

		VanillaVolume.update(0.25, 1, true)
		assert_equal(is_music_paused(engine), false)
		VanillaVolume.update(0.25, 1, true)
		assert_equal(music_parameter(engine), 0)
		assert_equal(is_music_paused(engine), false)
		VanillaVolume.update(0.1, 1, true)
		assert_equal(is_music_paused(engine), true)

		VanillaVolume.update(0.25, 1, false)
		assert_equal(is_music_paused(engine), false)
		assert_equal(music_parameter(engine), 30)
		assert_deep_equal(logged, { "[vanilla] the game's music is paused", "[vanilla] the game's music continues where it was paused" })
	end)

	it("never pauses the game's music when the pause ends before it has faded out", function()
		local VanillaVolume, engine, logged = new_vanilla_volume(60)

		VanillaVolume.update(0.25, 1, true)
		VanillaVolume.update(0.5, 1, false)

		assert_equal(is_music_paused(engine), false)
		assert_equal(music_parameter(engine), 60)
		assert_deep_equal(logged, {})
	end)

	it("continues the game's music when the mod is turned off or reloaded during a pause", function()
		local VanillaVolume, engine = new_vanilla_volume(60)
		VanillaVolume.update(1, 1, true)
		VanillaVolume.update(1, 1, true)
		assert_equal(is_music_paused(engine), true)

		VanillaVolume.restore()
		assert_equal(is_music_paused(engine), false)
		assert_equal(music_parameter(engine), 60)
	end)

	it("only silences the game's music when no event plays under its playing ID", function()
		local VanillaVolume, engine = new_vanilla_volume(60)
		engine.playing_ids = {}

		VanillaVolume.update(1, 1, true)
		VanillaVolume.update(1, 1, true)

		assert_equal(is_music_paused(engine), false)
		assert_equal(music_parameter(engine), 0)
	end)

	it("plays at the full share again when the mod is turned off and on during a pause", function()
		local VanillaVolume, engine = new_vanilla_volume(60)
		VanillaVolume.update(5, 0.5, true)

		VanillaVolume.restore()
		assert_equal(music_parameter(engine), 60)
		VanillaVolume.update(0, 0.5, false)
		assert_equal(music_parameter(engine), 30)
	end)

	it("follows a change of the Music slider, which the game sets in Wwise itself", function()
		local VanillaVolume, engine = new_vanilla_volume(60)
		VanillaVolume.update(0.1, 0.5)

		-- The game's slider sets the parameter to its own value as it moves.
		engine.user_settings.options_music_slider = 80
		Wwise.set_parameter("options_music_slider", 80)
		VanillaVolume.update(0.1, 0.5)
		assert_equal(music_parameter(engine), 40)
	end)

	it("sets the share again after the game sets the slider's unchanged value, as its settings do when they apply", function()
		local VanillaVolume, engine = new_vanilla_volume(60)
		VanillaVolume.update(0.1, 0.5)

		Wwise.set_parameter("options_music_slider", 60)
		VanillaVolume.update(0.1, 0.5)
		assert_equal(music_parameter(engine), 30)
	end)

	it("sets the parameter again while Wwise still reads the old value, until it takes the new one", function()
		local VanillaVolume, engine = new_vanilla_volume(60)
		-- Wwise takes a new value on its next update, so a read right after a set still gives the old one.
		rawset(Wwise, "set_parameter", function(name, value)
			engine.parameter_calls[#engine.parameter_calls + 1] = { name, value }
		end)

		VanillaVolume.update(0.1, 0.5)
		VanillaVolume.update(0.1, 0.5)
		assert_deep_equal(engine.parameter_calls, { { "options_music_slider", 30 }, { "options_music_slider", 30 } })

		engine.wwise_parameters.options_music_slider = 30
		VanillaVolume.update(0.1, 0.5)
		assert_equal(#engine.parameter_calls, 2)
	end)

	it("compares with the value it set last while the game has no music manager", function()
		local VanillaVolume, engine = new_vanilla_volume(60)
		rawset(Managers, "wwise_game_sync", nil)

		VanillaVolume.update(0.1, 0.5)
		VanillaVolume.update(0.1, 0.5)
		assert_deep_equal(engine.parameter_calls, { { "options_music_slider", 30 } })
	end)

	it("plays the game's music at its share of the slider's default of 100 before the slider is saved", function()
		local VanillaVolume, engine = new_vanilla_volume(nil)

		VanillaVolume.update(0.1, 0.25)
		assert_equal(music_parameter(engine), 25)
	end)

	it("sets the parameter back to the slider's value on restore, and logs the share again once it applies again", function()
		local VanillaVolume, engine, logged = new_vanilla_volume(60)
		VanillaVolume.update(0.1, 0.5)
		VanillaVolume.update(1.1, 0.5)

		VanillaVolume.restore()
		assert_equal(music_parameter(engine), 60)

		VanillaVolume.update(0.1, 0.5)
		assert_equal(music_parameter(engine), 30)
		VanillaVolume.update(1.1, 0.5)
		assert_deep_equal(logged, {
			"[vanilla] the game's music plays at 50% of the Music slider",
			"[vanilla] the game's music plays at 50% of the Music slider",
		})
	end)
end)

describe("vanilla_volume.lua when a game update has removed an engine function", function()
	it("leaves the game's music at its slider, and logs no share, without a function it sets the volume with", function()
		for table_name, function_name in pairs({ Application = "user_setting", Wwise = "set_parameter" }) do
			local VanillaVolume, engine, logged = new_vanilla_volume(60, { [table_name] = function_name })

			VanillaVolume.update(0.1, 0.5)
			VanillaVolume.update(1.1, 0.5)
			VanillaVolume.restore()

			assert_equal(music_parameter(engine), 60)
			assert_deep_equal(engine.parameter_calls, {})
			assert_deep_equal(logged, {})
		end
	end)

	it("only silences the game's music during a pause without a function it pauses or continues it with", function()
		for _, function_name in ipairs({ "is_playing", "pause_event", "resume_event" }) do
			local VanillaVolume, engine = new_vanilla_volume(60, { WwiseWorld = function_name })

			VanillaVolume.update(1, 1, true)
			VanillaVolume.update(1, 1, true)
			assert_equal(is_music_paused(engine), false)
			assert_equal(music_parameter(engine), 0)

			VanillaVolume.update(1, 1, false)
			assert_equal(music_parameter(engine), 60)
		end
	end)

	it("still sets the volume when the parameter cannot be read back, once for each change", function()
		local VanillaVolume, engine = new_vanilla_volume(60, { WwiseWorld = "get_global_parameter" })

		VanillaVolume.update(0.1, 0.5)
		VanillaVolume.update(0.1, 0.5)
		engine.user_settings.options_music_slider = 80
		VanillaVolume.update(0.1, 0.5)

		assert_deep_equal(engine.parameter_calls, { { "options_music_slider", 30 }, { "options_music_slider", 40 } })
	end)
end)
