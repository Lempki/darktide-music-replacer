-- Checks that watched_player.lua finds the player the camera follows, and falls back to your own character.
-- The game is stood in for by globals, since the game reads need a running level.

local FakeEngine = require("tests.helpers.fake_engine")

local OWN_UNIT = { name = "own" }
local TEAMMATE_UNIT = { name = "teammate" }
local CUTSCENE_CAMERA_UNIT = { name = "cutscene camera" }

-- Returns the unit found while your character is `own_unit` and the camera follows `camera_unit`.
local function unit_found(own_unit, camera_unit)
	local WatchedPlayer = FakeEngine.new():load("modules/situations/watched_player")
	rawset(Managers.state, "player_unit_spawn", {
		is_player_unit = function(_, unit) return unit == OWN_UNIT or unit == TEAMMATE_UNIT end,
	})
	rawset(Managers, "player", {
		local_player = function()
			return {
				player_unit = own_unit,
				camera_handler = { camera_follow_unit = function() return camera_unit end },
			}
		end,
	})

	return WatchedPlayer.unit()
end

describe("watched_player.lua", function()
	it("finds your own character while the camera follows it", function()
		assert_equal(unit_found(OWN_UNIT, OWN_UNIT), OWN_UNIT)
	end)

	it("finds the teammate you watch while you are dead", function()
		assert_equal(unit_found(nil, TEAMMATE_UNIT), TEAMMATE_UNIT)
	end)

	it("finds the teammate you watch while your own character waits to be rescued", function()
		assert_equal(unit_found(OWN_UNIT, TEAMMATE_UNIT), TEAMMATE_UNIT)
	end)

	it("finds your own character during a cutscene, when the camera follows no player", function()
		assert_equal(unit_found(OWN_UNIT, CUTSCENE_CAMERA_UNIT), OWN_UNIT)
	end)

	it("finds your own character before the camera follows anything", function()
		assert_equal(unit_found(OWN_UNIT, nil), OWN_UNIT)
	end)

	it("finds no one while you are dead and the camera follows no one", function()
		assert_equal(unit_found(nil, nil), nil)
	end)

	it("finds no one before there is a local player", function()
		local WatchedPlayer = FakeEngine.new():load("modules/situations/watched_player")
		rawset(Managers, "player", { local_player = function() return nil end })

		assert_equal(WatchedPlayer.unit(), nil)
	end)
end)
