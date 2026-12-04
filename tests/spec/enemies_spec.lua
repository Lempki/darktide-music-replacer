-- Checks that enemies.lua reads the game twice a second, and only where there is a level to read.
-- The game is stood in for by a reader, since the game reads need a running level.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module, its log lines, and a table whose `distances` the reader returns.
local function new_enemies()
	local Enemies = FakeEngine.new():load("modules/situations/enemies")
	local lines = {}
	local world = { distances = {} }
	Enemies.init(function(line) lines[#lines + 1] = line end, {
		read = function() return world.distances end,
	})
	return Enemies, lines, world
end

describe("enemies.lua", function()
	-- Asking for the local player before the network is up crashes the game, which no pcall catches.
	it("reads no player outside a level, as on the title screen", function()
		local engine = FakeEngine.new()
		local asked_for_player = false
		rawset(Managers, "player", {
			local_player = function()
				asked_for_player = true
			end,
		})
		local Enemies = engine:load("modules/situations/enemies")
		Enemies.init(function() end)

		assert_equal(Enemies.update(0.5), false)
		assert_equal(asked_for_player, false)
	end)

	it("returns the distances twice a second, and nothing in between", function()
		local Enemies, _, world = new_enemies()
		world.distances = { 5, 40 }

		assert_deep_equal(Enemies.update(0.1), { 5, 40 })
		assert_equal(Enemies.update(0.3), nil)
		assert_deep_equal(Enemies.update(0.3), { 5, 40 })
	end)

	it("returns false where there is nothing to read, as on a loading screen", function()
		local Enemies, _, world = new_enemies()
		world.distances = nil

		assert_equal(Enemies.update(0.5), false)
	end)

	it("logs a failure to read the game once, and counts it as nothing to read", function()
		local Enemies = FakeEngine.new():load("modules/situations/enemies")
		local lines = {}
		Enemies.init(function(line) lines[#lines + 1] = line end, { read = function() error("no side", 0) end })

		assert_equal(Enemies.update(0.5), false)
		assert_equal(Enemies.update(0.5), false)
		assert_deep_equal(lines, { "[enemies] could not read the enemies: no side" })
	end)
end)
