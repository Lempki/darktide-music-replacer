-- Pins how context.lua switches between explore and combat, including the combat hold.

local Harness = require("tests.helpers.context_harness")

-- Returns a harness that has just entered a mission with a zone, with the given combat hold.
local function in_mission(hold_seconds)
	local harness = Harness.new({ combat_hold_seconds = hold_seconds })
	harness:cold_start_to_hub()
	harness:leave_hub()
	harness:enter_mission("lm_cooling", "zone_3")
	harness:clear_changes()

	return harness
end

describe("context.lua combat", function()
	it("switches to combat at once when combat starts", function()
		local harness = in_mission(8)

		harness:fight(true)

		assert_deep_equal(harness.changes, { "combat" })
	end)

	it("holds combat for the full hold after combat goes quiet, then returns to explore", function()
		local harness = in_mission(8)

		harness:fight(true)
		harness:wait(3)
		harness:fight(false)
		harness:wait(7.8)

		assert_equal(harness:current(), "combat")

		harness:wait(0.3)

		assert_equal(harness:current(), "explore")
		assert_deep_equal(harness.changes, { "combat", "explore" })
	end)

	it("shortens a running hold at once when its setting is lowered, and ends it when set to 0", function()
		local harness = in_mission(30)
		harness:fight(true)
		harness:fight(false)
		harness:wait(1)

		-- Written straight into the settings, as the mod options do, with no refresh, since the hold settings ask for none.
		harness.settings.combat_hold_seconds = 2
		harness:wait(1.9)
		assert_equal(harness:current(), "combat")
		harness:wait(0.2)
		assert_equal(harness:current(), "explore")

		harness:fight(true)
		harness:fight(false)
		harness.settings.combat_hold_seconds = 0
		harness:wait(0.1)
		assert_equal(harness:current(), "explore")
	end)

	it("reports the combat hold and its seconds left while it keeps combat", function()
		local harness = in_mission(8)
		harness:fight(true)
		assert_equal(harness.Context.hold(), nil)

		harness:fight(false)
		harness:wait(3)

		local hold, seconds = harness.Context.hold()
		assert_equal(hold, "combat")
		assert_equal(math.abs(seconds - 5) < 0.15, true)

		harness:wait(5.2)
		assert_equal(harness.Context.hold(), nil)
	end)

	it("does not drain the hold while combat is still going", function()
		local harness = in_mission(8)

		harness:fight(true)
		harness:wait(60)
		harness:fight(false)
		harness:wait(7.8)

		assert_equal(harness:current(), "combat")
	end)

	it("counts the hold from the last time combat went quiet when combat flaps", function()
		local harness = in_mission(8)

		harness:fight(true)
		harness:wait(2)
		harness:fight(false)
		harness:wait(5)
		harness:fight(true)
		harness:wait(1)
		harness:fight(false)
		harness:wait(7.8)

		assert_equal(harness:current(), "combat")

		harness:wait(0.3)

		assert_equal(harness:current(), "explore")
		assert_deep_equal(harness.changes, { "combat", "explore" })
	end)

	it("returns to explore at once with a hold of zero", function()
		local harness = in_mission(0)

		harness:fight(true)
		harness:fight(false)

		assert_deep_equal(harness.changes, { "combat", "explore" })
	end)

	it("leaves explore playing while the game reports combat for an enemy far away that targets you", function()
		local harness = in_mission(8)

		harness:state("music_combat", "normal")

		assert_equal(harness:current(), "explore")
	end)

	it("counts only the enemies within Combat Distance, and starts once Combat Enemies of them are after the team", function()
		local harness = in_mission(0)
		local mod = harness.engine.mod

		harness.Context.on_enemies(mod, Harness.enemies_at(5, 12, 31))
		assert_equal(harness:current(), "explore")

		harness.Context.on_enemies(mod, Harness.enemies_at(5, 12, 29))
		assert_equal(harness:current(), "combat")
	end)

	it("keeps the fight going while one enemy within Combat Distance is still after the team", function()
		local harness = in_mission(0)
		local mod = harness.engine.mod
		harness.Context.on_enemies(mod, Harness.enemies_at(5, 12, 20))

		harness.Context.on_enemies(mod, Harness.enemies_at(5, 40))
		assert_equal(harness:current(), "combat")

		harness.Context.on_enemies(mod, Harness.enemies_at(40))
		assert_equal(harness:current(), "explore")
	end)

	it("starts no fight for fewer than Combat Enemies, even right after one ended", function()
		local harness = in_mission(0)
		local mod = harness.engine.mod
		harness.Context.on_enemies(mod, Harness.enemies_at(5, 12, 20))
		harness.Context.on_enemies(mod, {})

		harness.Context.on_enemies(mod, Harness.enemies_at(5))
		assert_equal(harness:current(), "explore")
	end)

	it("follows Combat Enemies and Combat Distance from the next read of the enemies", function()
		local harness = in_mission(0)
		local mod = harness.engine.mod
		harness.settings.combat_enemies = 1
		harness.Context.on_enemies(mod, Harness.enemies_at(50))
		assert_equal(harness:current(), "explore")

		harness.settings.combat_distance_meters = 60
		harness.Context.on_enemies(mod, Harness.enemies_at(50))
		assert_equal(harness:current(), "combat")
	end)

	it("tells how many enemies within Combat Distance are after the team, and how many of them are after the player", function()
		local harness = in_mission(0)
		local mod = harness.engine.mod

		harness.Context.on_enemies(mod, {
			{ distance = 5, targets_you = true },
			{ distance = 12, targets_you = false },
			{ distance = 40, targets_you = true },
		})
		assert_deep_equal(harness.Context.enemies_near(), { count = 2, after_you = 1, nearest = 5, meters = 30 })

		harness.Context.on_enemies(mod, false)
		assert_equal(harness.Context.enemies_near(), nil)
	end)

	it("counts only the enemies after the player when Counts For is Only You", function()
		local harness = in_mission(0)
		local mod = harness.engine.mod
		mod:set("combat_counts_for", "you")
		local teammates_fight = {
			{ distance = 5, targets_you = false },
			{ distance = 6, targets_you = false },
			{ distance = 7, targets_you = false },
			{ distance = 8, targets_you = true },
		}

		harness.Context.on_enemies(mod, teammates_fight)
		assert_deep_equal(harness.Context.enemies_near(), { count = 1, after_you = 1, nearest = 8, meters = 30 })
		assert_equal(harness:current(), "explore")

		mod:set("combat_counts_for", "team")
		harness.Context.on_enemies(mod, teammates_fight)
		assert_equal(harness:current(), "combat")
	end)

	it("starts combat at a hit of the kind Hits Start Combat counts, and holds it for the combat hold", function()
		local harness = in_mission(8)
		local mod = harness.engine.mod

		harness.Context.on_hit(mod, { kind = "melee", distance = 2, on_you = true })
		assert_equal(harness:current(), "explore")

		mod:set("combat_hits", "ranged")
		harness.Context.on_hit(mod, { kind = "melee", distance = 2, on_you = true })
		assert_equal(harness:current(), "explore")

		harness.Context.on_hit(mod, { kind = "ranged", distance = 25, on_you = true })
		assert_equal(harness:current(), "combat")
		harness:wait(7.9)
		assert_equal(harness:current(), "combat")
		harness:wait(0.2)
		assert_equal(harness:current(), "explore")
	end)

	it("counts a hit of neither kind, such as burning, with Melee and with Ranged alike", function()
		local harness = in_mission(8)
		local mod = harness.engine.mod

		mod:set("combat_hits", "melee")
		harness.Context.on_hit(mod, { kind = "other", distance = 2, on_you = true })

		assert_equal(harness:current(), "combat")
	end)

	it("counts a hit on a teammate only from an enemy within Combat Distance, and never with Counts For set to Only You", function()
		local harness = in_mission(8)
		local mod = harness.engine.mod
		mod:set("combat_hits", "both")

		harness.Context.on_hit(mod, { kind = "melee", distance = 31, on_you = false })
		assert_equal(harness:current(), "explore")

		mod:set("combat_counts_for", "you")
		harness.Context.on_hit(mod, { kind = "melee", distance = 10, on_you = false })
		assert_equal(harness:current(), "explore")

		mod:set("combat_counts_for", "team")
		harness.Context.on_hit(mod, { kind = "melee", distance = 10, on_you = false })
		assert_equal(harness:current(), "combat")
	end)

	it("starts combat at a dodge with Dodges Start Combat on, and a teammate's only within Combat Distance", function()
		local harness = in_mission(8)
		local mod = harness.engine.mod

		harness.Context.on_dodge(mod, { distance = 0, on_you = true })
		assert_equal(harness:current(), "explore")

		mod:set("combat_dodges", true)
		harness.Context.on_dodge(mod, { distance = 31, on_you = false })
		assert_equal(harness:current(), "explore")

		harness.Context.on_dodge(mod, { distance = 12, on_you = false })
		assert_equal(harness:current(), "combat")
		harness:wait(8.1)
		assert_equal(harness:current(), "explore")

		mod:set("combat_counts_for", "you")
		harness.Context.on_dodge(mod, { distance = 12, on_you = false })
		assert_equal(harness:current(), "explore")
		harness.Context.on_dodge(mod, { distance = 0, on_you = true })
		assert_equal(harness:current(), "combat")
	end)

	it("starts combat at suppression with Suppression Starts Combat on, and a teammate's only within Combat Distance", function()
		local harness = in_mission(8)
		local mod = harness.engine.mod

		harness.Context.on_suppression(mod, { distance = 0, on_you = true })
		assert_equal(harness:current(), "explore")

		mod:set("combat_suppression", true)
		harness.Context.on_suppression(mod, { distance = 31, on_you = false })
		assert_equal(harness:current(), "explore")

		harness.Context.on_suppression(mod, { distance = 12, on_you = false })
		assert_equal(harness:current(), "combat")
		harness:wait(8.1)
		assert_equal(harness:current(), "explore")

		mod:set("combat_counts_for", "you")
		harness.Context.on_suppression(mod, { distance = 12, on_you = false })
		assert_equal(harness:current(), "explore")
		harness.Context.on_suppression(mod, { distance = 0, on_you = true })
		assert_equal(harness:current(), "combat")
	end)

	it("plays combat for as long as an enemy holds you with Disables Start Combat on, then holds it", function()
		local harness = in_mission(8)
		local mod = harness.engine.mod
		local netted = { { distance = 0, on_you = true, disabling_type = "netted" } }

		harness.Context.on_held(mod, netted)
		assert_equal(harness:current(), "explore")

		mod:set("combat_disables", true)
		harness.Context.on_held(mod, netted)
		assert_equal(harness:current(), "combat")
		harness:wait(30)
		harness.Context.on_held(mod, netted)
		assert_equal(harness:current(), "combat")

		harness.Context.on_held(mod, {})
		assert_equal(harness:current(), "combat")
		harness:wait(8.1)
		assert_equal(harness:current(), "explore")
	end)

	it("plays combat while an enemy holds a teammate within Combat Distance, and with Only You never", function()
		local harness = in_mission(0)
		local mod = harness.engine.mod
		mod:set("combat_disables", true)

		harness.Context.on_held(mod, { { distance = 31, on_you = false, disabling_type = "pounced" } })
		assert_equal(harness:current(), "explore")

		harness.Context.on_held(mod, { { distance = 12, on_you = false, disabling_type = "pounced" } })
		assert_equal(harness:current(), "combat")
		harness.Context.on_held(mod, {})
		assert_equal(harness:current(), "explore")

		mod:set("combat_counts_for", "you")
		harness.Context.on_held(mod, { { distance = 12, on_you = false, disabling_type = "pounced" } })
		assert_equal(harness:current(), "explore")
	end)

	it("starts nothing at a hit with no combat hold", function()
		local harness = in_mission(0)
		local mod = harness.engine.mod
		mod:set("combat_hits", "both")

		harness.Context.on_hit(mod, { kind = "melee", distance = 2, on_you = true })

		assert_equal(harness:current(), "explore")
		assert_deep_equal(harness.changes, {})
	end)

	it("has no enemies to tell of in the hub", function()
		local harness = Harness.new({ combat_hold_seconds = 0 })
		harness:cold_start_to_hub()

		harness.Context.on_enemies(harness.engine.mod, {})

		assert_equal(harness.Context.enemies_near(), nil)
	end)

	it("ends the fight, then holds combat, where there are no enemies to read, as on a loading screen", function()
		local harness = in_mission(8)
		harness:fight(true)

		harness.Context.on_enemies(harness.engine.mod, false)
		assert_equal(harness.Context.hold(), "combat")
	end)

	it("drops the hold on a real zone change", function()
		local harness = in_mission(8)

		harness:fight(true)
		harness:fight(false)
		harness:state("music_zone", "zone_4")

		assert_equal(harness:current(), "explore")
	end)
end)

describe("context.lua unknown combat states", function()
	-- A value the game adds later must not be silenced under an explore song, so the game's music for it plays.
	it("hands an unknown music_combat value to the game's music, and logs it once", function()
		local lines = {}
		local harness = Harness.new({ combat_hold_seconds = 0 }, function(line) lines[#lines + 1] = line end)
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		assert_equal(harness:current(), "explore")

		harness:state("music_combat", "new_state")
		assert_equal(harness:current(), nil)

		harness:state("music_combat", "None")
		assert_equal(harness:current(), "explore")
		harness:state("music_combat", "new_state")

		assert_deep_equal(lines, { "[context] music_combat has a value the mod does not know, new_state, so the game's music plays" })
	end)

	it("still plays event and last stand music over an unknown value", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		harness:state("music_combat", "new_state")

		harness:state("music_objective", "kill_event")
		assert_equal(harness:current(), "event")

		harness:state("music_objective", "last_man_standing")
		assert_equal(harness:current(), "last_stand")
	end)

	it("gives the debug overlay a reason while no situation resolves", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("lm_cooling", "zone_3")
		assert_equal(harness.Context.idle_reason(), nil)

		harness:state("music_combat", "new_state")
		assert_equal(harness.Context.idle_reason(), "unknown_state")
	end)

	it("knows every value the game sends today, the Expedition ones included", function()
		local harness = Harness.new({ combat_hold_seconds = 0 })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("exp_wastes", "expeditions")

		for _, state in ipairs({ "no_combat", "low_combat", "med_combat", "high_combat", "safe_room", "extraction" }) do
			harness:state("music_combat", state)
			assert_equal(harness:current() ~= nil, true, state)
		end
	end)
end)
