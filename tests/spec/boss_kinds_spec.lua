-- Checks that boss_kinds.lua tells a boss's kind from its breed's tags.

local BOSS_BREEDS = require("tests.helpers.boss_breeds")
local FakeEngine = require("tests.helpers.fake_engine")

local KINDS = {
	chaos_beast_of_nurgle = "monster",
	chaos_plague_ogryn = "monster",
	chaos_spawn = "monster",
	chaos_ogryn_houndmaster = "monster",
	chaos_daemonhost = "witch",
	chaos_daemonhost_torment = "witch",
	chaos_mutator_daemonhost = "witch",
	renegade_captain = "captain",
	renegade_twin_captain = "captain",
	renegade_twin_captain_two = "captain",
	cultist_captain = "cultist_captain",
	renegade_wizard = "lord",
}

local function load_boss_kinds()
	return FakeEngine.new():load("modules/situations/boss_kinds")
end

describe("boss_kinds.lua", function()
	it("names the kind of each of the game's bosses", function()
		local BossKinds = load_boss_kinds()
		local kinds = {}
		for name, tags in pairs(BOSS_BREEDS) do
			kinds[name] = BossKinds.of({ name = name, tags = tags })
		end

		assert_deep_equal(kinds, KINDS)
	end)

	it("names no kind for a breed with no tag of a boss, with no tags, or that is missing", function()
		local BossKinds = load_boss_kinds()

		assert_equal(BossKinds.of({ name = "chaos_poxwalker", tags = { horde = true, minion = true } }), nil)
		assert_equal(BossKinds.of({ name = "chaos_poxwalker" }), nil)
		assert_equal(BossKinds.of(nil), nil)
	end)
end)
