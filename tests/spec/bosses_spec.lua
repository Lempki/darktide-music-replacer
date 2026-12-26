-- Checks that bosses.lua reads the game a few times a second, and only where there is a level to read.
-- The game is stood in for by a reader, since the game reads need a running level.

local BOSS_BREEDS = require("tests.helpers.boss_breeds")
local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module, its log lines, and a table whose `bosses` the reader returns.
local function new_bosses()
	local Bosses = FakeEngine.new():load("modules/situations/bosses")
	local lines = {}
	local world = { bosses = {} }
	Bosses.init(function(line) lines[#lines + 1] = line end, {
		read = function() return world.bosses end,
	})
	return Bosses, lines, world
end

-- Reads a fake level once, with the real reader, while you watch a teammate at 100 m along a line.
-- Each boss unit is { x, breed }, with its place on that line and the game's breed table.
local function read_level(boss_units)
	local engine = FakeEngine.new()
	local teammate_unit = { x = 100 }
	local side = {
		alive_units_by_tag = function(_, _, tag)
			local units = { size = 0 }
			for _, unit in ipairs(boss_units) do
				if unit.breed.tags[tag] then
					units.size = units.size + 1
					units[units.size] = unit
				end
			end
			return units
		end,
	}
	rawset(Managers.state, "extension", {
		has_system = function() return true end,
		system = function() return { side_by_unit = { [teammate_unit] = side } } end,
	})
	rawset(Managers.state, "player_unit_spawn", { is_player_unit = function(_, unit) return unit == teammate_unit end })
	rawset(Managers, "player", {
		local_player = function() return { camera_handler = { camera_follow_unit = function() return teammate_unit end } } end,
	})
	local globals = {
		ScriptUnit = {
			has_extension = function(unit, system)
				return system == "unit_data_system" and { breed = function() return unit.breed end } or nil
			end,
		},
		Unit = { world_position = function(unit) return unit.x end },
		Vector3 = { distance = function(a, b) return math.abs(a - b) end },
	}
	for name, global in pairs(globals) do
		rawset(_G, name, global)
	end
	local Bosses = engine:load("modules/situations/bosses")
	Bosses.init(function() end)

	local bosses = Bosses.update(0.25)
	for name in pairs(globals) do
		rawset(_G, name, nil)
	end
	return bosses
end

local function spawn(unit)
	return { unit = unit, breed = "chaos_spawn", kind = "monster", weakened = false, distance = 60, target = "nobody" }
end

describe("bosses.lua", function()
	-- Asking for the local player before the network is up crashes the game, which no pcall catches.
	it("reads no player outside a level, as on the title screen", function()
		local engine = FakeEngine.new()
		local asked_for_player = false
		rawset(Managers, "player", {
			local_player = function()
				asked_for_player = true
			end,
		})
		local Bosses = engine:load("modules/situations/bosses")
		Bosses.init(function() end)

		assert_equal(Bosses.update(0.25), nil)
		assert_equal(asked_for_player, false)
	end)

	it("measures a boss's distance from the teammate you watch while you are dead", function()
		local bosses = read_level({ { x = 130, breed = { name = "chaos_spawn", tags = BOSS_BREEDS.chaos_spawn } } })

		assert_equal(#bosses, 1)
		assert_equal(bosses[1].distance, 30)
	end)

	-- Boss Near takes the kind from here, and Boss from the breed, so the two have to agree.
	it("gives each of the game's bosses once, with the kind its breed has", function()
		for name, tags in pairs(BOSS_BREEDS) do
			local breed = { name = name, tags = tags }

			local bosses = read_level({ { x = 130, breed = breed } })

			assert_equal(#bosses, 1, name)
			assert_equal(bosses[1].breed, name)
			assert_equal(bosses[1].kind, FakeEngine.new():load("modules/situations/boss_kinds").of(breed), name)
		end
	end)

	it("returns the bosses and the seconds since the last read", function()
		local Bosses, _, world = new_bosses()
		local boss = spawn("unit_a")
		world.bosses = { boss }

		Bosses.update(0.25)
		Bosses.update(0.2)
		local bosses, elapsed = Bosses.update(0.1)

		assert_deep_equal(bosses, { boss })
		assert_equal(math.floor(elapsed * 100 + 0.5), 30)
	end)

	it("reads the game only a few times a second", function()
		local Bosses, _, world = new_bosses()
		world.bosses = { spawn("unit_a") }

		Bosses.update(0.25)
		local bosses = Bosses.update(0.1)

		assert_equal(bosses, nil)
	end)

	it("returns nothing while the game has nothing to read, as on a loading screen", function()
		local Bosses, _, world = new_bosses()
		world.bosses = nil

		assert_equal(Bosses.update(0.25), nil)
	end)

	it("logs a failure to read the game once, and keeps trying", function()
		local Bosses, lines = new_bosses()
		local calls = 0
		Bosses.init(function(line) lines[#lines + 1] = line end, {
			read = function()
				calls = calls + 1
				error("no side system", 0)
			end,
		})

		Bosses.update(0.25)
		Bosses.update(0.25)

		assert_deep_equal(lines, { "[boss] could not read the bosses: no side system" })
		assert_equal(calls, 2)
	end)
end)
