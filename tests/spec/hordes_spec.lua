-- Checks that hordes.lua learns each group's kind from its sound, and keeps the last horde horn.

local FakeEngine = require("tests.helpers.fake_engine")

local SOUNDS = "wwise/events/minions/"

-- Returns the module and its log lines.
local function new_hordes()
	local Hordes = FakeEngine.new():load("modules/situations/hordes")
	local lines = {}
	Hordes.init(function(line) lines[#lines + 1] = line end)
	return Hordes, lines
end

describe("hordes.lua", function()
	it("learns a horde, an event's horde, a patrol, and a hound pack from the sounds the game starts for their groups", function()
		local Hordes = new_hordes()

		Hordes.on_group_sound(1, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		Hordes.on_group_sound(2, SOUNDS .. "play_minion_terror_event_group_sfx_cultists")
		Hordes.on_group_sound(3, SOUNDS .. "play_minion_group_sfx_elite_patrole_traitor")
		Hordes.on_group_sound(4, SOUNDS .. "play_chaos_hound_group_sound")

		assert_equal(Hordes.kind_of(1), "horde")
		assert_equal(Hordes.kind_of(2), "event_horde")
		assert_equal(Hordes.kind_of(3), "patrol")
		assert_equal(Hordes.kind_of(4), "hounds")
		assert_equal(Hordes.kind_of(5), nil)
		assert_equal(Hordes.kind_of(nil), nil)
	end)

	it("counts the enemies of each kind of group, how many are after you, and the nearest, nearest kind first", function()
		local Hordes = new_hordes()
		Hordes.on_group_sound(1, SOUNDS .. "play_horde_group_sfx_newly_infected")
		Hordes.on_group_sound(2, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		Hordes.on_group_sound(3, SOUNDS .. "play_minion_group_sfx_elite_patrole_cultist")

		local near = Hordes.near({
			{ distance = 40, targets_you = false, group = 3 },
			{ distance = 25, targets_you = true, group = 1 },
			{ distance = 12, targets_you = false, group = 2 },
			{ distance = 3, targets_you = true },
			{ distance = 5, targets_you = true, group = 9 },
		})

		assert_deep_equal(near, {
			{ kind = "horde", count = 2, after_you = 1, nearest = 12 },
			{ kind = "patrol", count = 1, after_you = 0, nearest = 40 },
		})
	end)

	it("counts a group whose sound it does not know as another kind, and logs that sound once", function()
		local Hordes, lines = new_hordes()

		Hordes.on_group_sound(1, SOUNDS .. "play_new_group_sound")
		Hordes.on_group_sound(2, SOUNDS .. "play_new_group_sound")

		assert_equal(Hordes.kind_of(2), "other")
		assert_deep_equal(lines, {
			"[hordes] a group's sound the mod does not know: " .. SOUNDS .. "play_new_group_sound",
			"[hordes] new group 1: other, from play_new_group_sound",
			"[hordes] new group 2: other, from play_new_group_sound",
		})
	end)

	it("logs each new group once with its kind, and each horn as it sounds", function()
		local Hordes, lines = new_hordes()

		Hordes.on_group_sound(7, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		Hordes.on_group_sound(7, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		Hordes.on_sound(SOUNDS .. "play_signal_horde_poxwalkers_2d")
		Hordes.on_sound("wwise/events/weapon/play_lasgun")

		assert_deep_equal(lines, {
			"[hordes] new group 7: horde, from play_horde_group_sfx_poxwalkers",
			"[hordes] warning horn, play_signal_horde_poxwalkers_2d",
		})
	end)

	it("keeps the last horde horn, its kind, and how long ago it sounded, and leaves the other sounds alone", function()
		local Hordes = new_hordes()
		assert_equal(Hordes.horn(), nil)

		Hordes.on_sound(SOUNDS .. "play_signal_horde_poxwalkers_2d")
		Hordes.update(2)
		assert_deep_equal(Hordes.horn(), { kind = "warning", seconds_ago = 2 })

		Hordes.on_sound(SOUNDS .. "play_minion_horde_poxwalker_ambush_3d")
		Hordes.on_sound("wwise/events/weapon/play_lasgun")
		assert_deep_equal(Hordes.horn(), { kind = "arrival", seconds_ago = 0 })

		Hordes.on_sound(SOUNDS .. "play_mid_event_horde_signal")
		assert_equal(Hordes.horn().kind, "event")
	end)

	it("clears a horde's horn once every horde group that came after its warning or arrival is gone, and logs each group that ends", function()
		local Hordes, lines = new_hordes()
		Hordes.on_sound(SOUNDS .. "play_signal_horde_poxwalkers_2d")
		Hordes.on_group_sound(1, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		Hordes.on_sound(SOUNDS .. "play_signal_horde_poxwalkers_3d")
		Hordes.on_group_sound(2, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		Hordes.on_group_sound(3, SOUNDS .. "play_minion_group_sfx_elite_patrole_traitor")

		Hordes.on_group_gone(1)
		Hordes.on_group_gone(3)
		assert_equal(Hordes.horn().kind, "arrival")

		Hordes.on_group_gone(2)
		assert_equal(Hordes.horn(), nil)
		assert_equal(Hordes.kind_of(2), nil)
		assert_equal(lines[#lines], "[hordes] group 2 ended: horde")
	end)

	it("keeps a horde's horn while no horde group has come after it yet", function()
		local Hordes = new_hordes()
		Hordes.on_group_sound(1, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		Hordes.on_sound(SOUNDS .. "play_signal_horde_poxwalkers_2d")

		Hordes.on_group_gone(1)
		Hordes.on_event_end()

		assert_equal(Hordes.horn().kind, "warning")
	end)

	it("clears the horn of an event's horde when the event ends, whatever its groups do", function()
		local Hordes = new_hordes()
		Hordes.on_sound(SOUNDS .. "play_mid_event_horde_signal")
		Hordes.on_group_sound(1, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		Hordes.on_group_gone(1)
		assert_equal(Hordes.horn().kind, "event")

		Hordes.on_event_end()

		assert_equal(Hordes.horn(), nil)
	end)

	it("forgets the groups and the horn when the level ends, since the next level numbers its groups again", function()
		local Hordes = new_hordes()
		Hordes.on_group_sound(1, SOUNDS .. "play_horde_group_sfx_poxwalkers")
		Hordes.on_sound(SOUNDS .. "play_signal_horde_poxwalkers_2d")

		Hordes.forget()

		assert_equal(Hordes.kind_of(1), nil)
		assert_equal(Hordes.horn(), nil)
	end)
end)
