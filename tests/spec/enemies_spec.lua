-- Checks that enemies.lua reads each enemy after the team twice a second, and only where there is a level to read.
-- The game is stood in for by a reader, since the game reads need a running level.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module, its log lines, and a table whose `enemies` the reader returns.
local function new_enemies()
	local Enemies = FakeEngine.new():load("modules/situations/enemies")
	local lines = {}
	local world = { enemies = {} }
	Enemies.init(function(line) lines[#lines + 1] = line end, {
		read = function() return world.enemies end,
	})
	return Enemies, lines, world
end

local INVALID_ID = 0

-- Stands in for the game's level with the player at x = 0 and each enemy on the x axis, as `minions` lists them.
-- Each minion is { x = position, target = game object ID of its target, or INVALID_ID, or nil for no target field, group }.
-- `group` is the ID of the group it spawned in, or nil for a minion with no group field.
-- The player's game object ID is 1, and a teammate's is 2.
-- With `watched_x`, you are dead and watch the teammate, who stands there.
-- Returns a function that removes the globals it adds, since the fake engine does not reset them.
local function stand_in_level(minions, watched_x)
	local player_unit = { name = "player", x = 0 }
	local teammate_unit = { name = "teammate", x = watched_x }
	local units_by_id = { [1] = player_unit, [2] = teammate_unit }
	local fields = {}
	local listed = { size = #minions }
	for index, minion in ipairs(minions) do
		local unit = { x = minion.x }
		listed[index] = unit
		units_by_id[100 + index] = unit
		fields[100 + index] = { target_unit_id = minion.target, group_id = minion.group }
	end

	local side = { alive_units_by_tag = function() return listed end }
	local ids = {}
	for id, unit in pairs(units_by_id) do
		ids[unit] = id
	end

	rawset(Managers.state, "extension", {
		has_system = function() return true end,
		system = function() return { side_by_unit = { [player_unit] = side, [teammate_unit] = side } } end,
	})
	rawset(Managers.state, "unit_spawner", {
		game_object_id = function(_, unit) return ids[unit] end,
		unit = function(_, id) return units_by_id[id] end,
	})
	rawset(Managers.state, "game_session", { game_session = function() return "session" end })
	rawset(Managers.state, "player_unit_spawn", { is_player_unit = function(_, unit) return unit == teammate_unit end })
	rawset(Managers, "player", {
		local_player = function()
			if watched_x then
				return { camera_handler = { camera_follow_unit = function() return teammate_unit end } }
			end
			return { player_unit = player_unit }
		end,
	})
	local globals = {
		GameSession = {
			has_game_object_field = function(_, id, field) return fields[id] ~= nil and fields[id][field] ~= nil end,
			game_object_field = function(_, id, field) return fields[id][field] end,
		},
		NetworkConstants = { invalid_game_object_id = INVALID_ID },
		Unit = { world_position = function(unit) return unit.x end },
		Vector3 = { distance = function(a, b) return math.abs(a - b) end },
	}
	for name, global in pairs(globals) do
		rawset(_G, name, global)
	end

	return function()
		for name in pairs(globals) do
			rawset(_G, name, nil)
		end
	end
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

	it("reads each enemy with a target, with its distance, whether the player is its target, and the group it spawned in", function()
		local engine = FakeEngine.new()
		local remove_level = stand_in_level({
			{ x = 10, target = 1, group = 4 },
			{ x = -20, target = 2 },
			{ x = 5, target = INVALID_ID },
			{ x = 7 },
		})
		local Enemies = engine:load("modules/situations/enemies")
		Enemies.init(function() end)

		local enemies = Enemies.update(0.5)
		remove_level()

		assert_deep_equal(enemies, {
			{ distance = 10, targets_you = true, group = 4 },
			{ distance = 20, targets_you = false },
		})
	end)

	it("reads the enemies from the teammate you watch while you are dead", function()
		local engine = FakeEngine.new()
		local remove_level = stand_in_level({ { x = 110, target = 2 } }, 100)
		local Enemies = engine:load("modules/situations/enemies")
		Enemies.init(function() end)

		local enemies = Enemies.update(0.5)
		remove_level()

		assert_deep_equal(enemies, { { distance = 10, targets_you = true } })
	end)

	it("returns the enemies twice a second, and nothing in between", function()
		local Enemies, _, world = new_enemies()
		world.enemies = { { distance = 5, targets_you = true } }

		assert_deep_equal(Enemies.update(0.1), { { distance = 5, targets_you = true } })
		assert_equal(Enemies.update(0.3), nil)
		assert_deep_equal(Enemies.update(0.3), { { distance = 5, targets_you = true } })
	end)

	it("returns false where there is nothing to read, as on a loading screen", function()
		local Enemies, _, world = new_enemies()
		world.enemies = nil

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
