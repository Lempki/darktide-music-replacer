-- Loads context.lua through the fake engine and checks a few basic resolutions.

local FakeEngine = require("tests.helpers.fake_engine")

-- The game's view settings for the views the menu specs open, each with the menu state it declares, as scripts/ui/views/views.lua has them.
local MENU_VIEWS = {
	system_view = { wwise_states = { options = "ingame_menu" } },
	inventory_background_view = { wwise_states = { options = "ingame_menu" } },
	crafting_view = { wwise_states = { options = "vendor_menu" } },
	crafting_mechanicus_modify_view = {},
	penance_overview_view = { wwise_states = { options = "vendor_menu" } },
}

-- Opens `view_names` in the game's UI, lowest first, with the game's view settings from MENU_VIEWS.
local function open_views(view_names)
	package.loaded["scripts/ui/views/views"] = MENU_VIEWS
	rawset(Managers, "ui", { active_views = function() return view_names end })
end

-- Returns a fake engine and a freshly loaded and initialized context.lua.
local function load_context(settings)
	local engine = FakeEngine.new({ settings = settings })
	local Context = engine:load("modules/situations/context")
	Context.init(engine.mod, engine.hook)

	return engine, Context
end

describe("context.lua", function()
	it("hands the game's return values back through its state hook", function()
		local engine = FakeEngine.new()
		local Manager = CLASS.WwiseGameSyncManager
		local original = Manager._set_state
		rawset(Manager, "_set_state", function(...)
			original(...)
			return "first", nil, "third"
		end)
		local Context = engine:load("modules/situations/context")
		Context.init(engine.mod, engine.hook)

		local results = { n = 0 }
		local function collect(...)
			results = { n = select("#", ...), ... }
		end
		collect(engine.wwise_game_sync:_set_state("music_zone", "hub"))

		assert_deep_equal(results, { n = 3, "first", nil, "third" })
		assert_equal(engine:wwise_state("music_zone"), "hub")
	end)

	it("logs a failing listener with its error text intact, even with a percent sign in it, and tells its failure listeners", function()
		local engine = FakeEngine.new()
		local Context = engine:load("modules/situations/context")
		local lines = {}
		local failures = 0
		Context.on_change(function() error("disk at 100% full", 0) end)
		Context.on_state_change(function() error("volume at 50% now", 0) end)
		Context.on_failure(function() failures = failures + 1 end)
		Context.init(engine.mod, engine.hook, nil, function(line) lines[#lines + 1] = line end)

		engine:set_state("music_game_state", "loading")

		local failure_lines = {}
		for _, line in ipairs(lines) do
			if line:find("could not", 1, true) then
				failure_lines[#failure_lines + 1] = line
			end
		end
		assert_deep_equal(failure_lines, {
			"[context] could not follow a change of the game's music state: volume at 50% now",
			"[context] could not switch the music for a change in the game: disk at 100% full",
		})
		assert_equal(failures, 2)
		assert_deep_equal(engine.messages, {})
	end)

	it("resolves no context before any music state is set", function()
		local _, Context = load_context()

		assert_equal((Context.current()), nil)
	end)

	it("resolves hub in the hub zone", function()
		local engine, Context = load_context()

		engine:set_state("music_game_state", "loading")
		engine:set_state("music_zone", "hub")
		engine:set_state("music_game_state", "mission")

		assert_equal((Context.current()), "hub")
	end)

	it("reports each change to its listeners when leaving the hub", function()
		local engine, Context = load_context()
		local changes = {}

		Context.on_change(function(new_context, old_context)
			changes[#changes + 1] = { tostring(old_context), tostring(new_context) }
		end)

		-- The order the game sets these states in on a cold start into the hub and on leaving it.
		engine:set_state("music_game_state", "loading")
		engine:set_state("music_zone", "hub")
		engine:set_mission("hub_ship", { is_hub = true })
		Context.update(engine.mod, 0)
		engine:set_state("music_game_state", "mission")
		engine:set_state("music_zone", "None")
		engine:set_state("music_game_state", "loading")

		assert_deep_equal(changes, {
			{ "nil", "loading" },
			{ "loading", "hub" },
			{ "hub", "nil" },
			{ "nil", "loading" },
		})
	end)

	it("starts from a clean state on every load", function()
		local engine = load_context()
		engine:set_state("music_game_state", "loading")
		engine:set_state("music_zone", "hub")

		local _, Context = load_context()

		assert_equal((Context.current()), nil)
	end)
end)

describe("context.lua state logging", function()
	it("logs transitions of the music state groups it does not act on, and changes no context", function()
		local engine = FakeEngine.new()
		local Context = engine:load("modules/situations/context")
		local lines = {}
		Context.init(engine.mod, engine.hook, function(line) lines[#lines + 1] = line end)

		engine:set_state("music_objective", "end_event")
		engine:set_state("music_objective", "last_man_standing")
		engine:set_state("player_state", "knocked_down")
		engine:set_state("circumstance", "darkness_01")

		assert_deep_equal(lines, {
			"[raw] music_objective: None -> end_event",
			"[raw] music_objective: end_event -> last_man_standing",
			"[raw] circumstance: None -> darkness_01",
		})
		assert_equal((Context.current()), nil)
	end)

	it("logs expeditions_intensity only on the Expedition values it does not share with music_combat", function()
		local engine = FakeEngine.new()
		local Context = engine:load("modules/situations/context")
		local lines = {}
		Context.init(engine.mod, engine.hook, function(line) lines[#lines + 1] = line end)

		engine:set_state("expeditions_intensity", "normal")
		engine:set_state("expeditions_intensity", "None")
		engine:set_state("expeditions_intensity", "safe_room")
		engine:set_state("expeditions_intensity", "high_combat")
		engine:set_state("expeditions_intensity", "None")
		engine:set_state("expeditions_intensity", "boss")

		assert_deep_equal(lines, {
			"[raw] expeditions_intensity: None -> safe_room",
			"[raw] expeditions_intensity: safe_room -> high_combat",
			"[raw] expeditions_intensity: high_combat -> None",
		})
		assert_equal((Context.current()), nil)
	end)

	it("logs a boss encounter's start once, however often the game repeats it, and its end with the breed", function()
		local engine = FakeEngine.new()
		local Context = engine:load("modules/situations/context")
		local lines = {}
		Context.init(engine.mod, engine.hook, function(line) lines[#lines + 1] = line end)
		Context.update(engine.mod, 0)

		local dummy = { extension = { _breed = { name = "chaos_spawn" } } }
		for _ = 1, 25 do
			engine:fire_event("boss_encounter_start", dummy, dummy.extension)
		end
		engine:fire_event("boss_encounter_end", dummy, dummy.extension)
		engine:fire_event("boss_encounter_start", dummy, dummy.extension)

		assert_deep_equal(lines, {
			"[raw] boss_encounter_start breed=chaos_spawn",
			"[raw] boss_encounter_end breed=chaos_spawn",
			"[raw] boss_encounter_start breed=chaos_spawn",
		})
	end)
end)

describe("context.lua unknown game states", function()
	local function load_with_lines()
		local engine = FakeEngine.new()
		local Context = engine:load("modules/situations/context")
		local lines = {}
		Context.init(engine.mod, engine.hook, nil, function(line)
			if line:find("does not know", 1, true) then
				lines[#lines + 1] = line
			end
		end)
		return engine, Context, lines
	end

	it("logs a music_game_state value the mod does not know once, and resolves nothing for it", function()
		local engine, Context, lines = load_with_lines()

		engine:set_state("music_game_state", "new_state")
		assert_equal((Context.current()), nil)
		assert_equal(Context.idle_reason(), "unknown_state")
		engine:set_state("music_game_state", "loading")
		engine:set_state("music_game_state", "new_state")

		assert_deep_equal(lines, { "[context] music_game_state has a value the mod does not know, new_state, so it names no situation" })
	end)

	it("keeps Victory through an unknown value on the way to the score screen", function()
		local engine, Context, lines = load_with_lines()

		engine:set_state("music_game_state", "victory")
		engine:set_state("music_game_state", "new_state")

		assert_equal((Context.current()), "victory")
		assert_equal(#lines, 1)
	end)

	it("logs the same unknown value once for each state group", function()
		local engine, _, lines = load_with_lines()

		engine:set_state("music_game_state", "new_state")
		engine:set_state("music_game_state", "mission")
		engine:set_state("music_zone", "zone_1")
		engine:set_state("music_combat", "new_state")

		assert_deep_equal(lines, {
			"[context] music_game_state has a value the mod does not know, new_state, so it names no situation",
			"[context] music_combat has a value the mod does not know, new_state, so the game's music plays",
		})
	end)

	it("logs nothing for the values the game sets today", function()
		local engine, _, lines = load_with_lines()

		for _, state in ipairs({
			"title", "main_menu", "character_creation", "loading", "mission", "mission_board", "mission_ready", "loadout",
			"mission_briefing", "mission_intro", "cinematic", "cinematic_pot", "victory", "defeat", "game_score_win", "game_score_lose",
			"credits", "None",
		}) do
			engine:set_state("music_game_state", state)
		end

		assert_deep_equal(lines, {})
	end)
end)

describe("context.lua menus", function()
	it("reports a menu as open while the game sets the options group, and logs it without changing the context", function()
		local engine = FakeEngine.new()
		local Context = engine:load("modules/situations/context")
		local lines = {}
		local changes = 0
		Context.on_change(function() changes = changes + 1 end)
		Context.init(engine.mod, engine.hook, function(line) lines[#lines + 1] = line end)

		assert_equal(Context.menu_open(), false)
		engine:set_state("options", "ingame_menu")
		assert_equal(Context.menu_open(), true)
		engine:set_state("options", "vendor_menu")
		assert_equal(Context.menu_open(), true)
		engine:set_state("options", "None")
		assert_equal(Context.menu_open(), false)

		assert_deep_equal(lines, {
			"[raw] options: None -> ingame_menu",
			"[raw] options: ingame_menu -> vendor_menu",
			"[raw] options: vendor_menu -> None",
		})
		assert_equal(changes, 0)
	end)

	-- Returns a context in the hub, with `songs` telling whether a context's folders have songs.
	local function in_hub(settings, songs)
		local engine, Context = load_context(settings)
		Context.set_has_songs(songs or function() return false end)
		engine:set_state("music_game_state", "loading")
		engine:set_state("music_zone", "hub")
		engine:set_state("music_game_state", "mission")
		return engine, Context
	end

	local function menu_has_songs(context_name)
		return context_name == "menu"
	end

	it("plays Menu over the situation while a menu is open and Menu has songs, and names the situation underneath", function()
		local engine, Context = in_hub(nil, menu_has_songs)

		engine:set_state("options", "vendor_menu")
		assert_equal((Context.current()), "menu")
		assert_equal(Context.under_menu(), "hub")

		engine:set_state("options", "None")
		assert_equal((Context.current()), "hub")
		assert_equal(Context.under_menu(), nil)
	end)

	it("leaves the situation playing in a menu while Menu is set to Custom with no songs", function()
		local engine, Context = in_hub()

		engine:set_state("options", "ingame_menu")

		assert_equal((Context.current()), "hub")
		assert_equal(Context.under_menu(), nil)
	end)

	it("plays Menu set to Vanilla or Silence in a menu even with no songs", function()
		for _, source in ipairs({ "game", "silence" }) do
			local engine, Context = in_hub({ source_menu = source })

			engine:set_state("options", "ingame_menu")

			assert_equal((Context.current()), "menu")
		end
	end)

	it("counts the score screen as no menu, though the game reports one there", function()
		local engine, Context = in_hub(nil, menu_has_songs)
		engine:set_state("music_zone", "None")
		engine:set_state("music_game_state", "game_score_win")

		engine:set_state("options", "ingame_menu")

		assert_equal(Context.menu_open(), false)
		assert_equal(Context.current() ~= "menu", true)
	end)

	it("counts a cutscene video as no menu, whichever of its two groups the game sets and clears first", function()
		for _, source in ipairs({ "custom", "game", "silence" }) do
			for _, video_state in ipairs({ "cinematic", "cinematic_pot" }) do
				for _, groups in ipairs({ { "options", "music_game_state" }, { "music_game_state", "options" } }) do
					local engine, Context = in_hub({ source_menu = source }, menu_has_songs)
					local idle_states = { options = "None", music_game_state = "mission" }
					local changes = {}
					Context.on_change(function(new_context) changes[#changes + 1] = new_context end)

					engine:set_state(groups[1], video_state)
					assert_equal(Context.menu_open(), false)
					engine:set_state(groups[2], video_state)
					assert_equal(Context.menu_open(), false)
					assert_equal((Context.current()), "cutscene")

					engine:set_state(groups[1], idle_states[groups[1]])
					assert_equal(Context.menu_open(), false)
					engine:set_state(groups[2], idle_states[groups[2]])

					assert_deep_equal(changes, { "cutscene", "hub" })
				end
			end
		end
	end)

	it("gives way to Cutscene once a video starts over an open menu, and takes over again once the video ends", function()
		local engine, Context = in_hub(nil, menu_has_songs)
		engine:set_state("options", "ingame_menu")
		assert_equal((Context.current()), "menu")

		engine:set_state("options", "cinematic")
		engine:set_state("music_game_state", "cinematic")
		assert_equal((Context.current()), "cutscene")
		assert_equal(Context.under_menu(), nil)

		engine:set_state("music_game_state", "mission")
		engine:set_state("options", "ingame_menu")
		assert_equal((Context.current()), "menu")
		assert_equal(Context.under_menu(), "hub")
	end)

	it("names Menu's folders after the open views of the menu's kind, topmost first, the menu's state, and the situation underneath", function()
		local engine, Context = in_hub(nil, menu_has_songs)

		open_views({ "crafting_view", "crafting_mechanicus_modify_view" })
		engine:set_state("options", "vendor_menu")
		assert_deep_equal(Context.override_keys(engine.mod, "menu"), { "crafting_view", "vendor_menu", "hub" })

		open_views({ "system_view", "penance_overview_view" })
		Context.update(engine.mod, 0.016)
		assert_deep_equal(Context.override_keys(engine.mod, "menu"), { "penance_overview_view", "vendor_menu", "hub" })

		open_views({ "system_view", "inventory_background_view" })
		engine:set_state("options", "ingame_menu")
		assert_deep_equal(Context.override_keys(engine.mod, "menu"), { "inventory_background_view", "system_view", "ingame_menu", "hub" })
	end)

	it("takes over once a view of the same kind of menu opens whose folder has songs, though the game's state stays", function()
		local engine, Context
		engine, Context = in_hub(nil, function(context_name)
			return context_name == "menu" and Context.override_keys(engine.mod, "menu")[1] == "inventory_background_view"
		end)
		open_views({ "system_view" })
		engine:set_state("options", "ingame_menu")
		assert_equal((Context.current()), "hub")

		open_views({ "system_view", "inventory_background_view" })
		Context.update(engine.mod, 0.016)

		assert_equal((Context.current()), "menu")
	end)

	it("tells its listeners when the situation under Menu changes while Menu stays", function()
		local engine, Context = load_context()
		Context.set_has_songs(menu_has_songs)
		local unders = {}
		Context.on_under_menu_change(function(context_name) unders[#unders + 1] = tostring(context_name) end)
		engine:set_state("music_game_state", "main_menu")
		engine:set_state("options", "vendor_menu")
		assert_equal(Context.under_menu(), "character_select")

		engine:set_state("music_game_state", "title")

		assert_equal((Context.current()), "menu")
		assert_deep_equal(unders, { "title_screen" })
	end)
end)
