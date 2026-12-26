-- Pins the override folders inside a context folder: which names context.lua offers, and how library.lua lists them.
-- MusicReplacer.lua's use of them is pinned in music_replacer_spec.lua.

local FakeEngine = require("tests.helpers.fake_engine")
local Harness = require("tests.helpers.context_harness")

local ROOT = "./../mods/MusicReplacer/audio"

-- What the game's mechanism data holds for a Havoc run, in the order the game writes it.
-- It is the mission, rank, theme, faction, conditions, modifiers, challenge, and resistance.
local HAVOC_DATA = "fm_cargo;20;default;renegade;mutator_havoc_tougher_skin;1.1;4;4"

-- Returns a harness that has just entered `mission_name` in zone_3.
local function in_mission(mission_name, settings)
	local harness = Harness.new(settings)
	harness:cold_start_to_hub()
	harness:leave_hub()
	harness:enter_mission(mission_name or "fm_cargo", "zone_3")
	return harness
end

describe("context.lua override names", function()
	it("offers the mission's code for any mission context, and nothing of the hub", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "hub"), {})

		harness:leave_hub()
		harness:enter_mission("fm_cargo", "zone_3")

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "explore"), { "fm_cargo" })
	end)

	it("offers the event's kind first, keeps it through the event hold, and drops it once the event is over", function()
		local harness = in_mission()

		harness:state("music_objective", "fortification_event")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fortification_event", "fm_cargo" })

		harness:state("music_objective", "None")
		harness:wait(2)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fortification_event", "fm_cargo" })

		harness:state("music_objective", "escape_event")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "escape_event", "fm_cargo" })

		harness:state("music_objective", "None")
		harness:wait(8.2)
		assert_equal(harness:current(), "explore")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fm_cargo" })
	end)

	it("offers the cutscene playing as Cutscene's override folder, and no mission or game mode", function()
		local harness = in_mission()
		local cutscene = "none"
		rawset(Managers.state, "extension", {
			has_system = function(_, name) return name == "cinematic_scene_system" end,
			system = function() return { current_cinematic_name = function() return cutscene end } end,
		})

		harness:state("music_game_state", "cinematic")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "cutscene"), {})

		cutscene = "traitor_captain_intro"
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "cutscene"), { "traitor_captain_intro" })
	end)

	it("keeps the event's kind through a cutscene in the middle of the event", function()
		local harness = in_mission()
		harness:state("music_objective", "fortification_event")

		harness:state("music_game_state", "cinematic")
		assert_equal(harness:current(), "cutscene")
		harness:state("music_game_state", "mission")

		assert_equal(harness:current(), "event")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fortification_event", "fm_cargo" })
	end)

	it("offers the boss's kind once the game names it", function()
		local harness = in_mission()
		harness:state("music_combat", "boss")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "boss"), { "fm_cargo" })

		harness:boss_start(harness:new_boss("chaos_spawn"))

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "boss"), { "chaos_spawn", "fm_cargo" })
	end)

	it("offers a captain's kind during another boss only while captains play boss music", function()
		local harness = in_mission()
		harness:state("music_combat", "boss")
		harness:boss_start(harness:new_boss("renegade_captain"))
		harness:boss_start(harness:new_boss("chaos_spawn"))

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "boss"), { "chaos_spawn", "fm_cargo" })

		harness:set_setting("captain_boss_music", true)

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "boss"), { "renegade_captain", "fm_cargo" })
	end)

	-- Bosses can come back to back, as in Mortis Trials and Havoc, and the music should not change with each.
	it("keeps the first boss's kind while later bosses come, and offers the next one once the first boss's window closes", function()
		local harness = in_mission()
		local spawn = harness:new_boss("chaos_spawn")
		harness:state("music_combat", "boss")
		harness:boss_start(spawn)
		harness:boss_start(harness:new_boss("chaos_beast_of_nurgle"))
		harness:boss_start(harness:new_boss("chaos_plague_ogryn"))

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "boss"), { "chaos_spawn", "fm_cargo" })

		harness:boss_end(spawn)

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "boss"), { "chaos_beast_of_nurgle", "fm_cargo" })
	end)

	-- The game state returns to "mission" for up to a second between matchmaking and the loading screen.
	it("offers matchmaking in the hub by the game's name for it, and nothing 2 seconds after it ends", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()

		harness:state("music_game_state", "mission_ready")
		assert_equal(harness:current(), "hub")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "hub"), { "mission_ready" })

		harness:state("music_game_state", "mission")
		harness:wait(1.9)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "hub"), { "mission_ready" })

		harness:wait(0.2)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "hub"), {})
	end)

	it("offers character creation inside character select", function()
		local harness = Harness.new()
		harness:state("music_game_state", "title")
		harness:state("music_game_state", "main_menu")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "character_select"), {})

		harness:state("music_game_state", "character_creation")
		assert_equal(harness:current(), "character_select")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "character_select"), { "character_creation" })
	end)

	it("offers the score screen inside victory and defeat, but not the moment of the win or loss", function()
		local won = in_mission()
		won:state("music_game_state", "victory")
		assert_deep_equal(won.Context.override_keys(won.engine.mod, "victory"), { "fm_cargo" })

		won:state("music_game_state", "mission")
		won:state("music_zone", "None")
		won:state("music_game_state", "game_score_win")
		assert_equal(won:current(), "victory")
		assert_deep_equal(won.Context.override_keys(won.engine.mod, "victory"), { "game_score_win", "fm_cargo" })

		local lost = in_mission()
		lost:state("music_game_state", "defeat")
		lost:state("music_game_state", "mission")
		lost:state("music_zone", "None")
		lost:state("music_game_state", "game_score_lose")
		assert_equal(lost:current(), "defeat")
		assert_deep_equal(lost.Context.override_keys(lost.engine.mod, "defeat"), { "game_score_lose", "fm_cargo" })
	end)

	it("offers the kind of Mortis Trials wave first", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("psykhanium", { game_mode_name = "survival" })
		harness:enter_mission("psykhanium", "horde_mode")

		harness:state("music_objective", "horde_mode_wave_last")

		assert_equal(harness:current(), "mortis_trials_wave")
		assert_equal(harness.Context.override_keys(harness.engine.mod, "mortis_trials_wave")[1], "horde_mode_wave_last")
	end)

	it("offers an Expedition fight's level first, keeps it through the combat hold, and drops it once the fight is over", function()
		local harness = Harness.new({ combat_hold_seconds = 8 })
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness:enter_mission("exp_wastes", "expeditions")

		harness:state("music_combat", "low_combat")
		assert_equal(harness.Context.override_keys(harness.engine.mod, "expedition_combat")[1], "low_combat")

		harness:state("music_combat", "high_combat")
		harness:state("music_combat", "no_combat")
		harness:wait(2)
		assert_equal(harness:current(), "expedition_combat")
		assert_equal(harness.Context.override_keys(harness.engine.mod, "expedition_combat")[1], "high_combat")

		harness:wait(7)
		assert_equal(harness:current(), "explore")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "expedition_combat"), { "exp_wastes", "expeditions" })
	end)

	it("offers expeditions during an Expedition, by its game mode", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mission("exp_wastes", { game_mode_name = "expedition" })
		harness:tick(0)

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "combat"), { "exp_wastes", "expeditions" })
	end)

	it("offers mortis_trials during Mortis Trials, by its game mode", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mission("psykhanium", { game_mode_name = "survival" })
		harness:tick(0)

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mortis_trials_wave"), { "psykhanium", "mortis_trials" })
	end)

	-- The level names its mission only seconds before the briefing ends, so the briefing would get its override too late.
	it("offers the upcoming mission and its game mode from the mechanism data on the way into a mission", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness.engine:set_mechanism_mission("hub_ship", { is_hub = true })
		harness:state("music_game_state", "mission_board")
		harness:state("music_game_state", "mission_ready")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "hub"), { "mission_ready" })

		harness:leave_hub()
		harness.engine:set_mechanism_mission("psykhanium", { game_mode_name = "survival" })
		harness:state("music_game_state", "loadout")
		harness:state("music_game_state", "loading")
		harness:state("music_game_state", "mission_briefing")
		harness:tick(0)

		assert_equal(harness:current(), "mission_briefing")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_briefing"), { "psykhanium", "mortis_trials" })
	end)

	it("offers an upcoming Expedition through the preparation screen and the briefing", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("exp_wastes", { game_mode_name = "expedition" })
		harness:state("music_game_state", "loadout")
		harness:tick(0)

		assert_equal(harness:current(), "mission_preparation")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), { "exp_wastes", "expeditions" })

		harness:state("music_game_state", "loading")
		harness:state("music_game_state", "mission_briefing")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_briefing"), { "exp_wastes", "expeditions" })
	end)

	it("offers no upcoming mission on Havoc's reward screen in the hub, which starts no trip", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness.engine:set_mechanism_mission("fm_cargo")

		harness:state("music_game_state", "loadout")
		harness:tick(0)

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), {})
	end)

	-- After a mission, the mechanism data still names it until the hub loads.
	it("offers no upcoming mission on a loading screen out of a mission", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("psykhanium", { game_mode_name = "survival" })
		harness:enter_mission("psykhanium", "horde_mode")
		harness:end_with_victory("horde_mode")
		harness:tick(0)

		assert_equal(harness:current(), "loading")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "loading"), {})
	end)

	-- These belong to no one mission, so a mission folder in them would apply only when the game happens to name a mission.
	it("offers no mission or game mode to the title screen, character select, the hub, or loading, even while the game names one", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("psykhanium", { game_mode_name = "survival" })
		-- Matchmaking's own moment, which the hub offers, lasts 2 seconds past it.
		harness:wait(3)

		for _, context_name in ipairs({ "title_screen", "character_select", "hub", "loading" }) do
			assert_deep_equal(harness.Context.override_keys(harness.engine.mod, context_name), {})
		end
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), { "psykhanium", "mortis_trials" })
	end)

	it("offers havoc from the preparation screen on while the game has Havoc data, with no change as the level loads", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, HAVOC_DATA)
		harness:state("music_game_state", "loadout")
		harness:tick(0)
		assert_equal(harness:current(), "mission_preparation")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), { "fm_cargo", "havoc" })

		harness:state("music_game_state", "loading")
		harness:state("music_game_state", "mission_briefing")
		harness:tick(0)
		assert_equal(harness:current(), "mission_briefing")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_briefing"), { "fm_cargo", "havoc" })

		harness:mission("fm_cargo")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_briefing"), { "fm_cargo", "havoc" })

		harness:state("music_zone", "zone_3")
		harness:state("music_game_state", "mission_intro")
		harness:state("music_game_state", "mission")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "fm_cargo", "havoc" })
	end)

	it("offers no havoc for an empty Havoc text, on the way into the mission or in it", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, "")
		harness:state("music_game_state", "loadout")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), { "fm_cargo" })

		harness:enter_mission("fm_cargo", "zone_3")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "fm_cargo" })
	end)

	it("offers no game mode, without an error, while the game has no mechanism data or fails to give it", function()
		local mechanisms = {
			{ name = "no manager", manager = nil },
			{ name = "no function", manager = {} },
			{ name = "no data", manager = { mechanism_data = function() return nil end } },
			{ name = "other fields", manager = { mechanism_data = function() return { map = "fm_cargo", havoc = HAVOC_DATA } end } },
			{ name = "an error", manager = { mechanism_data = function() error("no mechanism") end } },
		}

		for _, mechanism in ipairs(mechanisms) do
			local harness = Harness.new()
			harness:cold_start_to_hub()
			harness:leave_hub()
			rawset(Managers, "mechanism", mechanism.manager)
			harness:state("music_game_state", "loadout")
			harness:tick(0)
			assert_equal(table.concat(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), " "), "", mechanism.name)

			harness:enter_mission("fm_cargo", "zone_3")
			assert_equal(table.concat(harness.Context.override_keys(harness.engine.mod, "horde"), " "), "fm_cargo", mechanism.name)
		end
	end)

	it("offers no havoc once the player leaves the preparation screen, or in an ordinary run of the same mission after it", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, HAVOC_DATA)
		harness:state("music_game_state", "loadout")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), { "fm_cargo", "havoc" })

		harness.engine:set_mechanism_mission("hub_ship", { is_hub = true })
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), {})

		harness.engine:set_mechanism_mission("fm_cargo", {}, HAVOC_DATA)
		harness:enter_mission("fm_cargo", "zone_3")
		harness:end_with_victory("zone_3")
		harness.engine:set_mechanism_mission("hub_ship", { is_hub = true })
		harness:arrive_in_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {})
		harness:state("music_game_state", "loadout")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), { "fm_cargo" })

		harness:enter_mission("fm_cargo", "zone_3")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "fm_cargo" })
	end)

	-- Leaving a mission clears the mechanism data a moment before the level is gone.
	it("keeps the circumstance and havoc until the level is gone when the player leaves a mission", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, HAVOC_DATA, "darkness_01")
		harness:enter_mission("fm_cargo", "zone_3")

		rawset(Managers, "mechanism", { mechanism_data = function() return {} end })
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "fm_cargo", "darkness_01", "havoc" })

		harness:mission(nil)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), {})
	end)

	it("keeps the mission's code and game mode on the score screen, after the game stops reporting them", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, HAVOC_DATA)
		harness:enter_mission("fm_cargo", "zone_3")

		harness:state("music_game_state", "victory")
		harness:state("music_game_state", "mission")
		harness:state("music_zone", "None")
		harness:state("music_game_state", "game_score_win")
		harness:mission(nil)
		harness:tick(0)

		assert_equal(harness:current(), "victory")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "victory"), { "game_score_win", "fm_cargo", "havoc" })

		harness:state("music_game_state", "loading")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "victory"), { "game_score_win" })
	end)

	it("offers the mission's circumstance after its code and before the game mode, from the preparation screen on", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, HAVOC_DATA, "darkness_01")
		harness:state("music_game_state", "loadout")
		harness:tick(0)
		assert_equal(harness:current(), "mission_preparation")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), { "fm_cargo", "darkness_01", "havoc" })

		harness:state("music_game_state", "loading")
		harness:state("music_game_state", "mission_briefing")
		harness:tick(0)
		assert_equal(harness:current(), "mission_briefing")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_briefing"), { "fm_cargo", "darkness_01", "havoc" })

		harness:mission("fm_cargo")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_briefing"), { "fm_cargo", "darkness_01", "havoc" })

		harness:state("circumstance", "darkness_01")
		harness:state("music_zone", "zone_3")
		harness:state("music_game_state", "mission_intro")
		harness:state("music_game_state", "mission")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "explore"), { "fm_cargo", "darkness_01", "havoc" })
	end)

	it("offers the circumstance in the briefing of a mission joined in progress, which has no preparation screen", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:state("music_zone", "None")
		harness:state("music_game_state", "loading")
		harness:mission(nil)
		harness.engine:set_mechanism_mission("fm_cargo", {}, nil, "darkness_01")
		harness:state("music_game_state", "mission_briefing")
		harness:tick(0)

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_briefing"), { "fm_cargo", "darkness_01" })
	end)

	it("names a circumstance by its code, its live event, and the game's music, on the way into the mission and in it", function()
		local circumstances = {
			{ name = "darkness_01", expected = "fm_cargo darkness_01" },
			{ name = "toxic_gas_01", expected = "fm_cargo toxic_gas_01 ventilation_purge_01" },
			{ name = "waves_of_specials_01", expected = "fm_cargo waves_of_specials_01" },
			{ name = "flash_mission_01", expected = "fm_cargo flash_mission_01" },
			{ name = "rotten_armor", expected = "fm_cargo rotten_armor" },
			{ name = "rotten_armor_darkness", expected = "fm_cargo rotten_armor_darkness rotten_armor darkness_01" },
			{ name = "saints_grudge_core_gas", expected = "fm_cargo saints_grudge_core_gas saints_grudge ventilation_purge_01" },
			{ name = "hub_skulls", expected = "fm_cargo hub_skulls" },
			{ name = "default", expected = "fm_cargo" },
			{ name = "not_a_circumstance", expected = "fm_cargo" },
		}

		for _, circumstance in ipairs(circumstances) do
			local harness = Harness.new()
			harness:cold_start_to_hub()
			harness:leave_hub()
			harness.engine:set_mechanism_mission("fm_cargo", {}, nil, circumstance.name)
			harness:state("music_game_state", "loadout")
			harness:tick(0)
			local preparation_keys = harness.Context.override_keys(harness.engine.mod, "mission_preparation")
			assert_equal(table.concat(preparation_keys, " "), circumstance.expected, circumstance.name)

			harness:enter_mission("fm_cargo", "zone_3")
			assert_equal(table.concat(harness.Context.override_keys(harness.engine.mod, "explore"), " "), circumstance.expected, circumstance.name)
		end
	end)

	it("names every circumstance of a Havoc run, in the game's order, from the preparation screen to the score screen", function()
		local harness = Harness.new()
		local expected = { "fm_cargo", "mutator_havoc_rotten_armor", "mutator_havoc_enraged", "toxic_gas_01", "ventilation_purge_01", "havoc" }
		local havoc_data = "fm_cargo;40;toxic_gas;mixed;mutator_havoc_rotten_armor:mutator_havoc_enraged:toxic_gas_01;1.1;5;5"
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, havoc_data)
		harness:state("music_game_state", "loadout")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), expected)

		harness:enter_mission("fm_cargo", "zone_3")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "explore"), expected)

		harness:state("music_game_state", "victory")
		harness:state("music_game_state", "mission")
		harness:state("music_zone", "None")
		harness:state("music_game_state", "game_score_win")
		harness:mission(nil)
		harness:tick(0)
		table.insert(expected, 1, "game_score_win")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "victory"), expected)
	end)

	it("offers havoc without its circumstances, without an error, when the game no longer reads its data as before", function()
		local HAVOC_PATH = "scripts/utilities/havoc"
		local changes = {
			{ name = "no function", havoc = {} },
			{ name = "an error", havoc = { parse_data = function() error("another format") end } },
			{ name = "another field", havoc = { parse_data = function() return { conditions = { "darkness_01" } } end } },
		}

		for _, change in ipairs(changes) do
			local harness = Harness.new()
			package.loaded[HAVOC_PATH] = change.havoc
			harness:cold_start_to_hub()
			harness:leave_hub()
			harness.engine:set_mechanism_mission("fm_cargo", {}, "fm_cargo;40;darkness;mixed;darkness_01;1.1;5;5")
			harness:enter_mission("fm_cargo", "zone_3")
			assert_equal(table.concat(harness.Context.override_keys(harness.engine.mod, "explore"), " "), "fm_cargo havoc", change.name)
		end
	end)

	it("offers the circumstance's other names, without an error, when the game's live events are gone", function()
		local harness = Harness.new()
		package.loaded["scripts/settings/live_event/live_events"] = nil
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, nil, "rotten_armor_darkness")
		harness:enter_mission("fm_cargo", "zone_3")

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "explore"), { "fm_cargo", "rotten_armor_darkness", "darkness_01" })
	end)

	it("offers no circumstance, without an error, when the game's circumstance templates are gone", function()
		local TEMPLATES_PATH = "scripts/settings/circumstance/circumstance_templates"
		local changes = {
			{ name = "no file", templates = nil },
			{ name = "no table", templates = "templates" },
			{ name = "no template table", templates = { darkness_01 = "darkness_01" } },
		}

		for _, change in ipairs(changes) do
			local harness = Harness.new()
			package.loaded[TEMPLATES_PATH] = change.templates
			harness:cold_start_to_hub()
			harness:leave_hub()
			harness.engine:set_mechanism_mission("fm_cargo", {}, nil, "darkness_01")
			harness:state("music_game_state", "loadout")
			harness:tick(0)
			assert_equal(table.concat(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), " "), "fm_cargo", change.name)

			harness:enter_mission("fm_cargo", "zone_3")
			assert_equal(table.concat(harness.Context.override_keys(harness.engine.mod, "explore"), " "), "fm_cargo", change.name)
		end
	end)

	it("offers the circumstance no longer once the player leaves the preparation screen, or in a later mission without one", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, nil, "darkness_01")
		harness:state("music_game_state", "loadout")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), { "fm_cargo", "darkness_01" })

		harness.engine:set_mechanism_mission("hub_ship", { is_hub = true }, nil, "hub_skulls")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), {})

		harness.engine:set_mechanism_mission("fm_cargo", {}, nil, "darkness_01")
		harness:enter_mission("fm_cargo", "zone_3")
		harness:end_with_victory("zone_3")
		harness.engine:set_mechanism_mission("hub_ship", { is_hub = true }, nil, "hub_skulls")
		harness:arrive_in_hub()
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), {})

		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {})
		harness:state("music_game_state", "loadout")
		harness:tick(0)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "mission_preparation"), { "fm_cargo" })

		harness:enter_mission("fm_cargo", "zone_3")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "explore"), { "fm_cargo" })
	end)

	it("keeps the circumstance on the score screen after a win and a loss, though the game's music state for it is over", function()
		local endings = {
			{ context = "victory", score_state = "game_score_win" },
			{ context = "defeat", score_state = "game_score_lose" },
		}

		for _, ending in ipairs(endings) do
			local harness = Harness.new()
			harness:cold_start_to_hub()
			harness:leave_hub()
			harness.engine:set_mechanism_mission("fm_cargo", {}, nil, "darkness_01")
			harness:enter_mission("fm_cargo", "zone_3")
			harness:state("circumstance", "darkness_01")

			harness:state("music_game_state", ending.context)
			harness:state("music_game_state", "mission")
			harness:state("music_zone", "None")
			harness:state("circumstance", "None")
			harness:state("music_game_state", ending.score_state)
			harness:mission(nil)
			harness:tick(0)

			assert_equal(harness:current(), ending.context)
			assert_deep_equal(harness.Context.override_keys(harness.engine.mod, ending.context),
				{ ending.score_state, "fm_cargo", "darkness_01" })
		end
	end)

	it("offers the event's intensity only while an event plays, since the game sets it all through a mission", function()
		local harness = in_mission()
		harness:state("event_intensity", "high")

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "explore"), { "fm_cargo" })
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "combat"), { "fm_cargo" })
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fm_cargo" })

		harness:state("music_objective", "fortification_event")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fortification_event", "high_intensity", "fm_cargo" })
	end)

	it("offers the event's intensity after the event's kind, turning low once low has lasted Intensity Hold, until the event is over", function()
		local harness = in_mission()

		harness:state("music_objective", "fortification_event")
		harness:state("event_intensity", "high")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fortification_event", "high_intensity", "fm_cargo" })

		harness:state("event_intensity", "low")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fortification_event", "high_intensity", "fm_cargo" })
		harness:wait(5.1)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fortification_event", "low_intensity", "fm_cargo" })

		harness:state("event_intensity", "None")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fortification_event", "low_intensity", "fm_cargo" })

		harness:state("music_objective", "None")
		harness:wait(8.1)
		assert_equal(harness:current(), "explore")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "event"), { "fm_cargo" })
	end)

	it("offers the horde's intensity to Horde, keeping the last one through the game's drop-outs until Horde is over", function()
		local harness = in_mission()

		harness:state("music_combat", "horde_high")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "high_intensity", "fm_cargo" })
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "combat"), { "fm_cargo" })

		harness:state("music_combat", "horde_low")
		harness:wait(5.1)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "low_intensity", "fm_cargo" })

		harness:state("music_combat", "None")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "low_intensity", "fm_cargo" })

		harness:wait(8.1)
		assert_equal(harness:current(), "explore")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "fm_cargo" })
	end)

	it("takes a horde's intensity from its enemies near you under Enemies Near, high from High Intensity Enemies", function()
		local harness = in_mission(nil, { horde_follows = "near", horde_high_enemies = 8 })

		harness:horde(5)
		assert_equal(harness:current(), "horde")
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "low_intensity", "fm_cargo" })

		harness:horde(8)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "high_intensity", "fm_cargo" })

		-- A drop below the count waits out Intensity Hold, as the game's low does.
		harness:horde(7)
		harness:wait(4.9)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "high_intensity", "fm_cargo" })
		harness:wait(0.2)
		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "low_intensity", "fm_cargo" })
	end)

	it("ignores the game's horde state for the intensity under Enemies Near", function()
		local harness = in_mission(nil, { horde_follows = "near" })

		harness:state("music_combat", "horde_high")
		harness:horde(5)

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "low_intensity", "fm_cargo" })
	end)

	it("follows a change of High Intensity Enemies at once during a horde", function()
		local harness = in_mission(nil, { horde_follows = "near" })
		harness:horde(6)

		harness:set_setting("horde_high_enemies", 6)

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "horde"), { "high_intensity", "fm_cargo" })
	end)

	it("offers no circumstance or intensity to a context that belongs to no one mission", function()
		local harness = Harness.new()
		harness:cold_start_to_hub()
		harness:leave_hub()
		harness.engine:set_mechanism_mission("fm_cargo", {}, nil, "darkness_01")
		harness:enter_mission("fm_cargo", "zone_3")
		harness:state("event_intensity", "high")

		assert_deep_equal(harness.Context.override_keys(harness.engine.mod, "loading"), {})
	end)
end)

describe("override_folders.lua", function()
	local OverrideFolders = FakeEngine.new():load("modules/songs/override_folders")

	-- What a Chaos Spawn fight in a Havoc run of Spillway offers, most specific first.
	local KEYS = { "chaos_spawn", "spillway", "havoc" }

	it("applies a folder of one condition while that condition holds", function()
		assert_deep_equal(OverrideFolders.matching({ "chaos_spawn", "fm_cargo", "expeditions" }, KEYS), { "chaos_spawn" })
	end)

	it("applies a combined folder only while every one of its conditions holds", function()
		assert_deep_equal(OverrideFolders.matching({ "chaos_spawn+havoc", "chaos_spawn+expeditions", "beast+havoc" }, KEYS), { "chaos_spawn+havoc" })
	end)

	it("puts a folder with more conditions first, then compares conditions one by one from the most specific", function()
		local names = { "havoc", "spillway", "chaos_spawn", "spillway+havoc", "chaos_spawn+havoc", "chaos_spawn+spillway", "chaos_spawn+spillway+havoc" }

		assert_deep_equal(OverrideFolders.matching(names, KEYS), {
			"chaos_spawn+spillway+havoc",
			"chaos_spawn+spillway",
			"chaos_spawn+havoc",
			"spillway+havoc",
			"chaos_spawn",
			"spillway",
			"havoc",
		})
	end)

	it("applies a combined folder whatever order its conditions are written in", function()
		assert_deep_equal(OverrideFolders.matching({ "havoc+chaos_spawn" }, KEYS), { "havoc+chaos_spawn" })
	end)

	it("matches the game's names in any letter case", function()
		assert_deep_equal(OverrideFolders.matching({ "chaos_spawn" }, { "Chaos_Spawn" }), { "chaos_spawn" })
	end)

	it("never applies a name with an empty or repeated condition", function()
		assert_deep_equal(OverrideFolders.matching({ "chaos_spawn+", "+havoc", "chaos_spawn++havoc", "havoc+havoc", "" }, KEYS), {})
	end)
end)

-- A fake audio_folders.lua over `disk`, which maps a folder key to its file names, with subfolders found from the keys.
local function new_audio_folders(disk)
	local folders = {}

	function folders.available() return true end
	function folders.create() end
	function folders.watch() return { changed = function() return false end, close = function() end } end
	function folders.exists() return true end
	function folders.duration() return 100 end
	-- Windows ignores case in paths, so the fake does too.
	function folders.list(folder)
		local wanted = folder:sub(#ROOT + 2):lower()
		for key, names in pairs(disk) do
			if key:lower() == wanted then
				return { unpack(names) }
			end
		end
		return nil
	end
	function folders.subfolders(folder)
		local context_name = folder:sub(#ROOT + 2)
		local names = {}
		for key in pairs(disk) do
			local name = key:match("^" .. context_name .. "/(.+)$")
			if name then
				names[#names + 1] = name
			end
		end
		table.sort(names)
		return names
	end

	return folders
end

local function listed_library(disk)
	local engine = FakeEngine.new()
	local Library = engine:load("modules/songs/library")
	local lines = {}
	local listings = {}
	Library.on_listed(function(entries) listings[#listings + 1] = entries end)
	Library.init(function(line) lines[#lines + 1] = line end, new_audio_folders(disk))
	Library.update(0.016)
	return Library, lines, listings
end

describe("library.lua override folders", function()
	it("lists each override folder under its lowercase key, and logs how many files it has", function()
		local Library, lines = listed_library({
			boss = { "b.mp3" },
			["boss/Chaos_Spawn"] = { "spawn.mp3" },
		})

		assert_equal(Library.has_files("boss/chaos_spawn"), true)
		assert_equal(Library.usable_entries("boss/chaos_spawn")[1].file_path, "boss/chaos_spawn/spawn.mp3")
		assert_equal(lines[1]:find("boss=1 boss/chaos_spawn=1", 1, true) ~= nil, true, lines[1])
	end)

	it("reports no files for an empty or missing override folder", function()
		local Library = listed_library({ ["event/escape_event"] = {} })

		assert_equal(Library.has_files("event/escape_event"), false)
		assert_equal(Library.has_files("event/kill_event"), false)
		assert_equal(Library.usable_entries("event/escape_event"), nil)
	end)

	it("passes override files on with every listing, after their context's own files", function()
		local _, _, listings = listed_library({
			boss = { "b.mp3" },
			["boss/chaos_spawn"] = { "spawn.mp3" },
		})

		local file_paths = {}
		for _, entry in ipairs(listings[1]) do
			file_paths[#file_paths + 1] = entry.file_path
		end
		assert_deep_equal(file_paths, { "boss/b.mp3", "boss/chaos_spawn/spawn.mp3" })
	end)

	it("names a context's override folders in lowercase, combined ones included", function()
		local Library = listed_library({
			boss = { "b.mp3" },
			["boss/Chaos_Spawn"] = { "spawn.mp3" },
			["boss/chaos_spawn+Havoc"] = { "havoc.mp3" },
		})

		assert_deep_equal(Library.override_folder_names("boss"), { "chaos_spawn", "chaos_spawn+havoc" })
		assert_deep_equal(Library.override_folder_names("hub"), {})
	end)
end)
