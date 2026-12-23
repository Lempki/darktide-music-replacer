-- Checks that hits.lua reads each attack the game reports into a hit on the player's team by an enemy.
-- The game is stood in for by globals, since the game reads need a running level.

local FakeEngine = require("tests.helpers.fake_engine")

-- Stands in for the game's level with the player at x = 0, a teammate, an enemy at x = 12, a dead enemy, and a stranger on neither side.
-- Returns the units by name, and a function that removes the globals it adds, since the fake engine does not reset them.
local function stand_in_level()
	local units = {
		player = { x = 0 },
		teammate = { x = 40 },
		enemy = { x = 12, alive = true },
		dead_enemy = { x = 3, alive = false },
		stranger = { x = 5, alive = true },
	}
	local allies = { [units.teammate] = true }
	local enemies = { [units.enemy] = true, [units.dead_enemy] = true }
	local side_system = {
		is_ally = function(_, _, unit) return allies[unit] == true end,
		is_enemy = function(_, _, unit) return enemies[unit] == true end,
	}

	rawset(Managers.state, "extension", {
		has_system = function() return true end,
		system = function() return side_system end,
	})
	rawset(Managers, "player", { local_player = function() return { player_unit = units.player } end })
	local globals = {
		Unit = {
			world_position = function(unit) return unit.x end,
			alive = function(unit) return unit.alive end,
		},
		Vector3 = { distance = function(a, b) return math.abs(a - b) end },
	}
	for name, global in pairs(globals) do
		rawset(_G, name, global)
	end

	return units, function()
		for name in pairs(globals) do
			rawset(_G, name, nil)
		end
	end
end

local function new_hits()
	local Hits = FakeEngine.new():load("modules/situations/hits")
	local lines = {}
	Hits.init(function(line) lines[#lines + 1] = line end)
	return Hits, lines
end

describe("hits.lua", function()
	it("reads a hit by an enemy on the player or a teammate, with the enemy's distance from the player", function()
		local Hits = new_hits()
		local units, remove_level = stand_in_level()

		local on_you = Hits.read("default", units.player, units.enemy, "damaged", "melee")
		local on_teammate = Hits.read("default", units.teammate, units.enemy, "toughness_absorbed", "ranged")
		remove_level()

		assert_deep_equal(on_you, { kind = "melee", distance = 12, on_you = true })
		assert_deep_equal(on_teammate, { kind = "ranged", distance = 12, on_you = false })
	end)

	it("sorts each attack type into melee, ranged, or other", function()
		local Hits = new_hits()
		local units, remove_level = stand_in_level()

		local kinds = {}
		for _, attack_type in ipairs({ "melee", "push", "incapacitating_grab", "explosion", "incapacitating_net", "buff" }) do
			kinds[#kinds + 1] = Hits.read("default", units.player, units.enemy, "damaged", attack_type).kind
		end
		local untyped = Hits.read("default", units.player, units.enemy, "damaged", nil)
		remove_level()

		assert_deep_equal(kinds, { "melee", "melee", "melee", "ranged", "ranged", "other" })
		assert_equal(untyped.kind, "other")
	end)

	it("counts a blocked hit, and no harmless one on a player being helped up or hogtied", function()
		local Hits = new_hits()
		local units, remove_level = stand_in_level()

		local blocked = Hits.read("default", units.player, units.enemy, "blocked", "melee")
		local dodged = Hits.read("default", units.player, units.enemy, "dodged", "melee")
		remove_level()

		assert_equal(blocked.kind, "melee")
		assert_equal(dodged, nil)
	end)

	it("reads no hit on an enemy, by a non-enemy, or by an enemy that died in its attack", function()
		local Hits = new_hits()
		local units, remove_level = stand_in_level()

		local on_enemy = Hits.read("default", units.enemy, units.player, "damaged", "melee")
		local by_stranger = Hits.read("default", units.player, units.stranger, "damaged", "melee")
		local by_dead_enemy = Hits.read("default", units.player, units.dead_enemy, "damaged", "explosion")
		local by_nobody = Hits.read("default", units.player, nil, "damaged", "buff")
		remove_level()

		assert_equal(on_enemy, nil)
		assert_equal(by_stranger, nil)
		assert_equal(by_dead_enemy, nil)
		assert_equal(by_nobody, nil)
	end)

	it("reads no hit from the level's barrels, even when an enemy set one off", function()
		local Hits = new_hits()
		local units, remove_level = stand_in_level()

		local explosion = Hits.read("barrel_explosion_close", units.player, units.enemy, "damaged", "ranged")
		local fire = Hits.read("liquid_area_fire_burning_barrel", units.player, units.enemy, "damaged", nil)
		remove_level()

		assert_equal(explosion, nil)
		assert_equal(fire, nil)
	end)

	it("reads a dodge by the player or a teammate from its sound, with the dodging player's distance", function()
		local Hits = new_hits()
		local units, remove_level = stand_in_level()

		local by_you = Hits.read_dodge(units.player, "wwise/events/player/play_player_dodge_melee_success")
		local by_teammate = Hits.read_dodge(units.teammate, "wwise/events/player/play_player_dodge_melee_success_specials")
		local by_stranger = Hits.read_dodge(units.stranger, "wwise/events/player/play_player_dodge_melee_success")
		local other_sound = Hits.read_dodge(units.player, "wwise/events/player/play_player_block_melee")
		remove_level()

		assert_deep_equal(by_you, { distance = 0, on_you = true })
		assert_deep_equal(by_teammate, { distance = 40, on_you = false })
		assert_equal(by_stranger, nil)
		assert_equal(other_sound, nil)
	end)

	it("reads a player or teammate as suppressed once the game's count rises to 3, with the suppressed player's distance", function()
		local Hits = new_hits()
		local units, remove_level = stand_in_level()

		local you = Hits.read_suppression(units.player, 2, 3)
		local teammate = Hits.read_suppression(units.teammate, 3.5, 4.5)
		local stray_shots = Hits.read_suppression(units.player, 0, 2.9)
		local stranger = Hits.read_suppression(units.stranger, 4, 5)
		local unchanged = Hits.read_suppression(units.player, 5, 5)
		local falling = Hits.read_suppression(units.player, 5, 4)
		remove_level()

		assert_deep_equal(you, { distance = 0, on_you = true })
		assert_deep_equal(teammate, { distance = 40, on_you = false })
		assert_equal(stray_shots, nil)
		assert_equal(stranger, nil)
		assert_equal(unchanged, nil)
		assert_equal(falling, nil)
	end)

	it("logs a suppression count the game no longer has once, and reads no suppression", function()
		local Hits, lines = new_hits()
		local units, remove_level = stand_in_level()

		local first = Hits.read_suppression(units.player, nil, nil)
		local second = Hits.read_suppression(units.player, nil, nil)
		remove_level()

		assert_equal(first, nil)
		assert_equal(second, nil)
		assert_equal(#lines, 1)
		assert_equal(lines[1]:find("[hits] could not read a hit", 1, true), 1)
	end)

	it("reads the player and each teammate a living enemy holds, with the held player's distance", function()
		local Hits = new_hits()
		local units, remove_level = stand_in_level()
		local disabled_states = {
			[units.player] = { is_disabled = true, disabling_unit = units.enemy, disabling_type = "netted" },
			[units.teammate] = { is_disabled = true, disabling_unit = units.enemy, disabling_type = "pounced" },
			[units.stranger] = { is_disabled = true, disabling_unit = units.enemy, disabling_type = "pounced" },
		}
		local function read_with(states)
			rawset(_G, "ScriptUnit", {
				has_extension = function(unit)
					return { read_component = function() return states[unit] end }
				end,
			})
			rawset(Managers, "player", {
				local_player = function() return { player_unit = units.player } end,
				players = function()
					return { { player_unit = units.player }, { player_unit = units.teammate }, { player_unit = units.stranger } }
				end,
			})
			return Hits.read_held()
		end

		local held = read_with(disabled_states)
		local by_dead_enemy = read_with({ [units.player] = { is_disabled = true, disabling_unit = units.dead_enemy, disabling_type = "netted" } })
		local by_stranger = read_with({ [units.player] = { is_disabled = true, disabling_unit = units.stranger, disabling_type = "netted" } })
		local free = read_with({ [units.player] = { is_disabled = false, disabling_unit = units.enemy, disabling_type = "none" } })
		rawset(_G, "ScriptUnit", nil)
		remove_level()

		table.sort(held, function(a, b) return a.distance < b.distance end)
		assert_deep_equal(held, {
			{ distance = 0, on_you = true, disabling_type = "netted" },
			{ distance = 40, on_you = false, disabling_type = "pounced" },
		})
		assert_deep_equal(by_dead_enemy, {})
		assert_deep_equal(by_stranger, {})
		assert_deep_equal(free, {})
	end)

	it("reads a hit on the teammate you watch while you are dead as one on you, with the enemy's distance from them", function()
		local Hits = new_hits()
		local units, remove_level = stand_in_level()
		rawset(Managers.state, "player_unit_spawn", { is_player_unit = function(_, unit) return unit == units.teammate end })
		rawset(Managers, "player", {
			local_player = function() return { camera_handler = { camera_follow_unit = function() return units.teammate end } } end,
		})

		local hit = Hits.read("default", units.teammate, units.enemy, "damaged", "melee")
		remove_level()

		assert_deep_equal(hit, { kind = "melee", distance = 28, on_you = true })
	end)

	it("logs a failure to read the game once, and reads no hit, dodge, suppression, or hold", function()
		local Hits, lines = new_hits()
		rawset(Managers, "player", { local_player = function() error("no player") end })

		assert_equal(Hits.read("default", {}, {}, "damaged", "melee"), nil)
		assert_equal(Hits.read("default", {}, {}, "damaged", "melee"), nil)
		assert_equal(Hits.read_dodge({}, "wwise/events/player/play_player_dodge_melee_success"), nil)
		assert_equal(Hits.read_suppression({}, 2, 3), nil)
		assert_deep_equal(Hits.read_held(), {})

		assert_equal(#lines, 1)
		assert_equal(lines[1]:find("[hits] could not read a hit", 1, true), 1)
	end)
end)
