-- Pins how context.lua resolves hordes, from the game's horde music states by default, or from the enemies of the hordes near the player.

local Harness = require("tests.helpers.context_harness")

-- Returns a harness that has just entered a mission with a zone, with the given horde hold and the default combat hold of 8 seconds.
-- `settings`, if given, go over the defaults.
local function in_mission(horde_hold_seconds, settings)
	settings = settings or {}
	settings.horde_hold_seconds = horde_hold_seconds
	local harness = Harness.new(settings)
	harness:cold_start_to_hub()
	harness:leave_hub()
	harness:enter_mission("lm_cooling", "zone_3")
	harness:clear_changes()

	return harness
end

-- Returns a harness as in_mission does, with Horde Detection set to Enemies Near.
local function near_mission(horde_hold_seconds, settings)
	settings = settings or {}
	settings.horde_follows = "near"
	return in_mission(horde_hold_seconds, settings)
end

-- `count` enemies of a group of `kind` after the team at `distance`, after the player when `targets_you`.
local function group_at(kind, count, distance, targets_you)
	local enemies = {}
	for index = 1, count do
		enemies[index] = { distance = distance, targets_you = targets_you == true, kind = kind }
	end
	return enemies
end

describe("context.lua hordes like the game", function()
	it("rises to high intensity at once, and drops to low only once the game's low has lasted Intensity Hold", function()
		local harness = in_mission(8)

		harness:state("music_combat", "horde_high")
		assert_equal(harness.Context.intensity("horde"), "high")

		harness:state("music_combat", "horde_low")
		harness:wait(4.9)
		assert_equal(harness.Context.intensity("horde"), "high")

		-- A flip back to high starts the wait over.
		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "horde_low")
		harness:wait(4.9)
		assert_equal(harness.Context.intensity("horde"), "high")

		harness:wait(0.2)
		assert_equal(harness.Context.intensity("horde"), "low")

		harness:state("music_combat", "horde_high")
		assert_equal(harness.Context.intensity("horde"), "high")
	end)

	it("keeps waiting to drop to low through the game's drop-outs", function()
		local harness = in_mission(8)
		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "horde_low")
		harness:wait(2)

		harness:state("music_combat", "None")
		harness:wait(3.1)

		assert_equal(harness.Context.intensity("horde"), "low")
	end)

	it("follows every drop to low at once with Intensity Hold at 0", function()
		local harness = in_mission(8, { horde_intensity_hold_seconds = 0 })
		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "horde_low")

		assert_equal(harness.Context.intensity("horde"), "low")
	end)

	it("resolves horde for both horde states, without switching between them", function()
		local harness = in_mission(3)

		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "horde_low")
		harness:state("music_combat", "horde_high")

		assert_deep_equal(harness.changes, { "horde" })
	end)

	it("switches from combat to horde at once when a horde arrives", function()
		local harness = in_mission(3)

		harness:fight(true)
		harness:state("music_combat", "horde_high")

		assert_deep_equal(harness.changes, { "combat", "horde" })
	end)

	it("shortens a running horde hold at once when its setting is lowered", function()
		local harness = in_mission(30)
		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "None")
		harness:wait(1)

		-- Written straight into the settings, as the mod options do, with no refresh, since the hold settings ask for none.
		harness.settings.horde_hold_seconds = 0
		harness:wait(0.1)

		assert_equal(harness:current(), "explore")
	end)

	-- A horde often drops out for a second or two and returns.
	it("keeps horde through a short drop out of the horde state", function()
		local harness = in_mission(3)

		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "None")
		harness:wait(2)
		harness:state("music_combat", "horde_low")
		harness:fight(true)
		harness:wait(2)
		harness:state("music_combat", "horde_high")

		assert_deep_equal(harness.changes, { "horde" })
	end)

	it("returns to explore once the hold runs out after a horde ends into no combat", function()
		local harness = in_mission(3)

		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "None")
		harness:wait(2.8)

		assert_equal(harness:current(), "horde")

		harness:wait(0.3)

		assert_deep_equal(harness.changes, { "horde", "explore" })
	end)

	it("returns to combat and its own hold once the horde hold runs out during plain combat", function()
		local harness = in_mission(3)

		harness:state("music_combat", "horde_high")
		harness:fight(true)
		harness:state("music_combat", "None")
		harness:wait(3.2)

		assert_equal(harness:current(), "combat")

		harness:fight(false)
		harness:wait(8.2)

		assert_deep_equal(harness.changes, { "horde", "combat", "explore" })
	end)

	it("gives way to a boss, and returns once the boss is gone while the horde lasts", function()
		local harness = in_mission(3)

		local boss = harness:new_boss("chaos_spawn")

		harness:state("music_combat", "horde_high")
		harness:boss_start(boss)
		harness:boss_end(boss)

		assert_deep_equal(harness.changes, { "horde", "boss", "horde" })
	end)

	it("gives way to event music", function()
		local harness = in_mission(3)
		harness:state("music_combat", "horde_high")

		harness:state("music_objective", "fortification_event")

		assert_deep_equal(harness.changes, { "horde", "event" })
	end)

	it("holds for 8 seconds by default, independent of the combat hold", function()
		local harness = Harness.new({ combat_hold_seconds = 20 })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:clear_changes()

		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "None")
		harness:wait(7.8)

		assert_equal(harness:current(), "horde")

		harness:wait(0.3)

		assert_equal(harness:current(), "explore")
	end)

	it("drops the horde hold on a real zone change", function()
		local harness = in_mission(3)

		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "None")
		harness:state("music_zone", "zone_4")

		assert_equal(harness:current(), "explore")
	end)

	it("returns to explore at once with a hold of zero", function()
		local harness = in_mission(0)

		harness:state("music_combat", "horde_high")
		harness:state("music_combat", "None")

		assert_deep_equal(harness.changes, { "horde", "explore" })
	end)
end)

describe("context.lua hordes from the enemies near", function()
	it("follows the horde's enemies near only with Enemies Near, and the game's horde state by default", function()
		local harness = in_mission(0, { horde_follows = "game" })

		harness:horde(5)
		assert_equal(harness:current(), "combat")

		harness:set_setting("horde_follows", "near")
		assert_equal(harness:current(), "horde")
	end)

	it("starts at Horde Enemies of a horde near the team, and plays until none of them are left", function()
		local harness = near_mission(0)

		harness:horde(4)
		assert_equal(harness:current(), "combat")
		harness:horde(5)
		assert_equal(harness:current(), "horde")
		harness:horde(1)
		assert_equal(harness:current(), "horde")
		harness:horde(0, 3)
		assert_equal(harness:current(), "combat")
	end)

	it("counts only a horde's enemies within Horde Distance", function()
		local harness = near_mission(0)
		local mod = harness.engine.mod

		harness.Context.on_enemies(mod, group_at("horde", 5, 31))
		assert_equal(harness:current(), "explore")

		mod:set("horde_distance_meters", 40)
		harness.Context.on_enemies(mod, group_at("horde", 5, 31))
		assert_equal(harness:current(), "horde")
	end)

	it("counts only the horde's enemies after the player with Counts For set to Only You", function()
		local harness = near_mission(0, { horde_counts_for = "you" })
		local mod = harness.engine.mod

		harness.Context.on_enemies(mod, group_at("horde", 5, 5, false))
		assert_equal(harness:current(), "combat")

		harness.Context.on_enemies(mod, group_at("horde", 5, 5, true))
		assert_equal(harness:current(), "horde")
	end)

	it("counts hound packs and patrols only with their settings on, and each kind on its own", function()
		local harness = near_mission(0, { combat_enemies = 20 })
		local mod = harness.engine.mod
		local function read(...)
			local enemies = {}
			for _, group in ipairs({ ... }) do
				for _, enemy in ipairs(group) do
					enemies[#enemies + 1] = enemy
				end
			end
			harness.Context.on_enemies(mod, enemies)
		end

		read(group_at("hounds", 5, 5), group_at("patrol", 5, 5))
		assert_equal(harness:current(), "explore")

		mod:set("horde_hound_packs", true)
		read(group_at("hounds", 5, 5))
		assert_equal(harness:current(), "horde")
		read({})

		mod:set("horde_patrols", true)
		read(group_at("hounds", 2, 5), group_at("patrol", 2, 5), group_at("horde", 2, 5))
		assert_equal(harness:current(), "explore")
		read(group_at("patrol", 5, 5))
		assert_equal(harness:current(), "horde")
	end)

	it("switches from combat to horde at once when a horde arrives", function()
		local harness = near_mission(3)

		harness:fight(true)
		harness:horde(5)

		assert_deep_equal(harness.changes, { "combat", "horde" })
	end)

	it("shortens a running horde hold at once when its setting is lowered", function()
		local harness = near_mission(30)
		harness:horde(5)
		harness:horde(0)
		harness:wait(1)

		-- Written straight into the settings, as the mod options do, with no refresh, since the hold settings ask for none.
		harness.settings.horde_hold_seconds = 0
		harness:wait(0.1)

		assert_equal(harness:current(), "explore")
	end)

	-- A horde arrives in groups a few seconds apart, so its enemies near the team can run out between them.
	it("keeps horde through a short gap between a horde's groups", function()
		local harness = near_mission(3)

		harness:horde(5)
		harness:horde(0)
		harness:wait(2)
		harness:horde(5)

		assert_deep_equal(harness.changes, { "horde" })
	end)

	it("returns to explore once the hold runs out after a horde ends into no combat", function()
		local harness = near_mission(3)

		harness:horde(5)
		harness:horde(0)
		harness:wait(2.8)

		assert_equal(harness:current(), "horde")

		harness:wait(0.3)

		assert_deep_equal(harness.changes, { "horde", "explore" })
	end)

	it("returns to combat and its own hold once the horde hold runs out during plain combat", function()
		local harness = near_mission(3)

		harness:horde(5, 3)
		harness:horde(0, 3)
		harness:wait(3.2)

		assert_equal(harness:current(), "combat")

		harness:fight(false)
		harness:wait(8.2)

		assert_deep_equal(harness.changes, { "horde", "combat", "explore" })
	end)

	it("gives way to a boss, and returns once the boss is gone while the horde lasts", function()
		local harness = near_mission(3)

		local boss = harness:new_boss("chaos_spawn")

		harness:horde(5)
		harness:boss_start(boss)
		harness:boss_end(boss)

		assert_deep_equal(harness.changes, { "horde", "boss", "horde" })
	end)

	it("follows the horde's enemies while the game reports its boss state", function()
		local harness = near_mission(0)

		harness:state("music_combat", "boss")
		harness:horde(5)

		assert_equal(harness:current(), "horde")
	end)

	it("gives way to event music", function()
		local harness = near_mission(3)
		harness:horde(5)

		harness:state("music_objective", "fortification_event")

		assert_deep_equal(harness.changes, { "horde", "event" })
	end)

	it("holds for 8 seconds by default, independent of the combat hold", function()
		local harness = Harness.new({ combat_hold_seconds = 20, horde_follows = "near" })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:clear_changes()

		harness:horde(5)
		harness:horde(0)
		harness:wait(7.8)

		assert_equal(harness:current(), "horde")

		harness:wait(0.3)

		assert_equal(harness:current(), "explore")
	end)

	it("drops the horde hold on a real zone change", function()
		local harness = near_mission(3)

		harness:horde(5)
		harness:horde(0)
		harness:state("music_zone", "zone_4")

		assert_equal(harness:current(), "explore")
	end)

	it("ends the horde, then holds it, where there are no enemies to read, as on a loading screen", function()
		local harness = near_mission(3)
		harness:horde(5)

		harness.Context.on_enemies(harness.engine.mod, false)

		assert_equal(harness.Context.hold(), "horde")
	end)

	it("returns to explore at once with a hold of zero", function()
		local harness = near_mission(0)

		harness:horde(5)
		harness:horde(0)

		assert_deep_equal(harness.changes, { "horde", "explore" })
	end)

	it("names the count the horde's intensity follows under Enemies Near", function()
		local lines = {}
		local harness = Harness.new({ horde_follows = "near" }, nil, function(line) lines[#lines + 1] = line end)
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")

		harness:horde(12)

		local logged = nil
		for _, line in ipairs(lines) do
			if line:find("[horde] intensity", 1, true) then
				logged = line
			end
		end
		assert_equal(logged, "[horde] intensity high, 12 enemies of one horde within 30 m are after the team")
	end)
end)
