-- Checks that spectating.lua finds spectating from the game's camera, and logs each start, switch, and stop once.
-- The game is stood in for by globals, since the camera needs a running level.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module, its detailed log lines, the camera, which the tests change as the game would, and its always logged lines.
-- `camera.mode` is "first_person", "dead", or "observer", and `camera.follows` names a unit of `units`.
local function new_spectating()
	local Spectating = FakeEngine.new():load("modules/situations/spectating")
	local logged = {}
	local always_logged = {}

	local you = { is_human_controlled = function() return true end }
	local teammate = { is_human_controlled = function() return true end }
	local other_teammate = { is_human_controlled = function() return true end }
	local bot = { is_human_controlled = function() return false end }
	local units = {
		you = { owner = you },
		teammate = { owner = teammate },
		other_teammate = { owner = other_teammate },
		bot = { owner = bot },
		-- A unit the game no longer counts as its owner's character, as a removed body.
		old_body = { owner = you, is_old = true },
	}
	local camera = { mode = "first_person", follows = "you" }

	you.camera_handler = {
		is_observing = function() return camera.mode == "observer" end,
		camera_follow_unit = function() return units[camera.follows] end,
	}
	rawset(Managers.state, "extension", { has_system = function(_, name) return name == "side_system" end })
	rawset(Managers.state, "player_unit_spawn", {
		is_player_unit = function(_, unit) return unit.owner ~= nil and not unit.is_old end,
		owner = function(_, unit) return unit.owner end,
	})
	rawset(Managers, "player", { local_player = function() return you end })

	Spectating.init(function(text) always_logged[#always_logged + 1] = text end, {
		detail = function(text) logged[#logged + 1] = text end,
	})
	return Spectating, logged, camera, always_logged
end

describe("spectating.lua", function()
	it("finds no spectating while you play, or while the camera stays on your body after you die", function()
		local Spectating, logged, camera = new_spectating()
		assert_equal(Spectating.update(0.1), false)

		camera.mode = "dead"
		assert_equal(Spectating.update(0.1), false)
		assert_deep_equal(logged, {})
	end)

	it("finds spectating once the camera leaves your body for a teammate", function()
		local Spectating, logged, camera = new_spectating()
		camera.mode = "observer"
		camera.follows = "teammate"

		assert_equal(Spectating.update(0.1), true)
		assert_deep_equal(logged, { "[spectate] spectating started, watching a teammate" })
	end)

	it("finds spectating while you wait to be rescued with the camera on you", function()
		local Spectating, logged, camera = new_spectating()
		camera.mode = "observer"

		assert_equal(Spectating.update(0.1), true)
		assert_deep_equal(logged, { "[spectate] spectating started, watching you" })
	end)

	it("finds no spectating before your first spawn, when the camera observes but follows no one", function()
		local Spectating, logged, camera = new_spectating()
		camera.mode = "observer"
		camera.follows = nil

		assert_equal(Spectating.update(0.1), false)
		assert_deep_equal(logged, {})
	end)

	it("finds no spectating while the camera follows a unit that is no one's character", function()
		local Spectating, _, camera = new_spectating()
		camera.mode = "observer"
		camera.follows = "old_body"

		assert_equal(Spectating.update(0.1), false)
	end)

	it("finds no spectating outside a level, without asking for the local player", function()
		local Spectating, logged = new_spectating()
		rawset(Managers.state, "extension", nil)
		rawset(Managers, "player", nil)

		assert_equal(Spectating.update(0.1), false)
		assert_deep_equal(logged, {})
	end)

	it("logs each switch to another player while spectating, and the time spent once it ends", function()
		local Spectating, logged, camera = new_spectating()
		camera.mode = "observer"
		camera.follows = "teammate"
		Spectating.update(0.1)
		Spectating.update(10)

		camera.follows = "other_teammate"
		assert_equal(Spectating.update(5), true)
		camera.follows = "bot"
		assert_equal(Spectating.update(5), true)
		camera.follows = "you"
		assert_equal(Spectating.update(5), true)

		camera.mode = "first_person"
		assert_equal(Spectating.update(5), false)
		assert_deep_equal(logged, {
			"[spectate] spectating started, watching a teammate",
			"[spectate] now watching another teammate",
			"[spectate] now watching a bot",
			"[spectate] now watching you",
			"[spectate] spectating ended, after 30.0s",
		})
	end)

	it("logs a switch from you to a teammate as watching a teammate, and only a switch between teammates as another teammate", function()
		local Spectating, logged, camera = new_spectating()
		camera.mode = "observer"
		Spectating.update(0.1)

		camera.follows = "teammate"
		assert_equal(Spectating.update(0.1), true)
		camera.follows = "other_teammate"
		assert_equal(Spectating.update(0.1), true)
		assert_deep_equal(logged, {
			"[spectate] spectating started, watching you",
			"[spectate] now watching a teammate",
			"[spectate] now watching another teammate",
		})
	end)

	it("logs how long you played since spectating last ended when it starts again", function()
		local Spectating, logged, camera = new_spectating()
		camera.mode = "observer"
		Spectating.update(0.1)
		camera.mode = "first_person"
		Spectating.update(2)
		Spectating.update(40)

		camera.mode = "observer"
		camera.follows = "teammate"
		Spectating.update(8)
		assert_equal(logged[3], "[spectate] spectating started, watching a teammate, 48.0s after it last ended")
	end)

	it("counts a failure to read the camera as no spectating, and logs each kind once, without Detailed Logging too", function()
		local Spectating, logged, camera, always_logged = new_spectating()
		camera.mode = "observer"
		camera.follows = "teammate"
		Spectating.update(0.1)
		rawset(Managers, "player", { local_player = function() error("no camera") end })

		assert_equal(Spectating.update(0.1), false)
		assert_equal(Spectating.update(0.1), false)
		assert_equal(#always_logged, 1)
		assert_equal(always_logged[1]:find("[spectate] could not read the camera: ", 1, true), 1)
		assert_equal(#logged, 2)
		assert_equal(logged[2], "[spectate] spectating ended, after 0.1s")
	end)
end)
