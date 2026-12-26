-- Pins debug_overlay.lua: the overlay's text, and adding and removing its element on the game's constant UI.
-- The constant UI is a stand-in with the fields and functions the game's own has.

local FakeEngine = require("tests.helpers.fake_engine")

local CLASS_NAME = "ConstantElementMusicReplacerOverlay"

-- A stand-in for the game's UIConstantElements, with two visibility groups.
local function new_constant_elements()
	local constant_elements = {
		_elements = {},
		_elements_array = { { __class_name = "ConstantElementChat" } },
		_visibility_groups = { { name = "in_loading" }, { name = "default" } },
		_visibility_group_parameters = {},
		_elements_hud_scale_lookup = {},
		_current_group_name = "default",
	}

	function constant_elements:_setup_visiblity_groups(definitions)
		for _, definition in ipairs(definitions) do
			for _, group in ipairs(self._visibility_groups) do
				group.visible_elements = group.visible_elements or {}
				group.visible_elements[definition.class_name] = true
			end
		end
	end

	function constant_elements:ui_renderer()
		return "renderer"
	end

	return constant_elements
end

-- Returns a loaded debug_overlay.lua over `constant_elements`, the elements it made, and the logged lines.
-- The last value is the game's UI, whose `current` is the constant UI, and `unavailable` how often the overlay said that it cannot show.
local function load_overlay(constant_elements, failing)
	local engine = FakeEngine.new()
	local DebugOverlay = engine:load("modules/interface/debug_overlay")
	local made = {}
	local lines = {}
	local ui = { current = constant_elements, unavailable = 0 }
	rawset(Managers, "ui", { ui_constant_elements = function() return ui.current end })

	DebugOverlay.init(function(line) lines[#lines + 1] = line end, {
		on_unavailable = function() ui.unavailable = ui.unavailable + 1 end,
		snapshot = function() return { context = "hub", status = "Custom" } end,
		create_element = function(parent, draw_layer)
			if failing then
				error("no renderer")
			end
			local element = { __class_name = CLASS_NAME, parent = parent, draw_layer = draw_layer, layouts = {} }
			function element:destroy(renderer) self.destroyed_with = renderer end
			function element:set_layout(scale, opacity) self.layouts[#self.layouts + 1] = scale .. "@" .. opacity end
			made[#made + 1] = element
			return element
		end,
	})

	return DebugOverlay, made, lines, ui
end

local function full_snapshot()
	return {
		context = "combat",
		situation = "Combat",
		status = "Custom",
		folder = "combat",
		song = "Antagonist - Valfaris.mp3",
		position = 83.4,
		duration = 265.6,
		duration_is_real = true,
		volume = 1,
		lowered_volume = 0.5,
		lowered_level = 1,
		song_level = 10 ^ (-7.9 / 20),
		evening_out = true,
	}
end

describe("debug_overlay.lua view", function()
	it("names the skipped situations going on in the tag, keeping the tag's color", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.skipped = { "boss", "horde" }

		local view = DebugOverlay.view(snapshot)

		assert_equal(view.tag, "Custom, boss and horde skipped")
		assert_equal(view.kind, "custom")
	end)

	it("shows the situation by its dropdown name with its choice, the folder, the song with its time, and the song's level", function()
		local DebugOverlay = load_overlay(new_constant_elements())

		assert_equal(DebugOverlay.text(full_snapshot()),
			"Combat (Custom)\n" ..
			"Folder: combat\n" ..
			"Song: Antagonist - Valfaris.mp3  1:23 / 4:25\n" ..
			"Level: -7.9 dB")
	end)

	it("marks a length that is only an estimate with a ~, and an unknown one with a ?", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		assert_equal(DebugOverlay.view(snapshot).time, "1:23 / 4:25")

		snapshot.duration_is_real = false
		assert_equal(DebugOverlay.view(snapshot).time, "1:23 / ~4:25")

		snapshot.duration = nil
		assert_equal(DebugOverlay.view(snapshot).time, "1:23 / ?")
	end)

	it("gives the song's progress as a share, and the choice's kind for the tag's color", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local view = DebugOverlay.view(full_snapshot())

		assert_equal(math.abs(view.progress - 83.4 / 265.6) < 1e-9, true)
		assert_equal(view.kind, "custom")
		assert_equal(DebugOverlay.view({ context = "event", status = "Vanilla, no songs" }).kind, "game")
		assert_equal(DebugOverlay.view({ context = "event", status = "Silence" }).kind, "silence")
	end)

	it("speaks about the volume only while something changes it", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.evening_out = false
		assert_equal(DebugOverlay.view(snapshot).level, "")

		snapshot.lowered_level = 0.72
		assert_equal(DebugOverlay.view(snapshot).level, "lowered 72%")

		snapshot.lowered_level = 0.5
		snapshot.evening_out = true
		assert_equal(DebugOverlay.view(snapshot).level, "lowered, -7.9 dB")
	end)

	it("lights the Lowered marker while anything lowers the music, its fades included, and the loudness marker while evening out", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()

		local view = DebugOverlay.view(snapshot)
		assert_equal(view.lowered, false)
		assert_equal(view.evening_out, true)
		assert_equal(view.loudness, "-7.9 dB")

		snapshot.lowered_level = 0.8
		snapshot.evening_out = false
		view = DebugOverlay.view(snapshot)
		assert_equal(view.lowered, true)
		assert_equal(view.evening_out, false)
		assert_equal(view.loudness, nil)
	end)

	it("names why the music is lowered only while the Lowered marker is lit", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.lowered_reason = "dialogue"

		assert_equal(DebugOverlay.view(snapshot).lowered_reason, nil)

		snapshot.lowered_level = 0.8
		assert_equal(DebugOverlay.view(snapshot).lowered_reason, "dialogue")
	end)

	it("says the song is not measured instead of its level while evening out plays it at its own level", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.song_level = 1
		snapshot.song_measured = false

		assert_equal(DebugOverlay.view(snapshot).loudness, "not measured")
		assert_equal(DebugOverlay.text(snapshot),
			"Combat (Custom)\n" ..
			"Folder: combat\n" ..
			"Song: Antagonist - Valfaris.mp3  1:23 / 4:25\n" ..
			"Level: not measured")

		snapshot.evening_out = false
		assert_equal(DebugOverlay.view(snapshot).loudness, nil)
		assert_equal(DebugOverlay.view(snapshot).level, "")

		snapshot.evening_out = true
		snapshot.song_measured = true
		assert_equal(DebugOverlay.view(snapshot).loudness, "+0.0 dB")
	end)

	it("adds a row for the hold and the pending change, with how much of the hold is left", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.hold = "combat"
		snapshot.hold_seconds = 6
		snapshot.hold_length = 8
		snapshot.pending = "boss"
		snapshot.pending_seconds = 0.4
		snapshot.pending_length = 0.6

		local view = DebugOverlay.view(snapshot)

		assert_equal(view.waiting, "combat hold 6.0s, boss in 0.4s")
		assert_equal(view.waiting_share, 0.75)
		assert_equal(DebugOverlay.text(snapshot):match("Waiting: [^\n]+"), "Waiting: combat hold 6.0s, boss in 0.4s")
	end)

	it("adds rows after the level for the song fading in and the loudest song fading out, with how many more fade out", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.fade_in = { level = 0.62, seconds_left = 1.24 }
		snapshot.fade_out = { song = "Sinister Fiend - Valfaris.mp3", level = 0.38, seconds_left = 1.24, more = 2 }

		local view = DebugOverlay.view(snapshot)

		assert_equal(view.fade_in_level, "62%")
		assert_equal(view.fade_in_seconds, "1.2s left")
		assert_equal(view.fade_in_share, 0.62)
		assert_equal(view.fade_out_level, "38%")
		assert_equal(view.fade_out_seconds, "1.2s left")
		assert_equal(view.fade_out_song, "Sinister Fiend - Valfaris.mp3 (+2 more)")
		assert_equal(view.fade_out_share, 0.38)
		assert_equal(DebugOverlay.text(snapshot),
			"Combat (Custom)\n" ..
			"Folder: combat\n" ..
			"Song: Antagonist - Valfaris.mp3  1:23 / 4:25\n" ..
			"Level: -7.9 dB\n" ..
			"Fade in: 62%, 1.2s left\n" ..
			"Fade out: 38%, 1.2s left, Sinister Fiend - Valfaris.mp3 (+2 more)")
	end)

	it("names the situation that waits for the song to end, with how much of the song is left", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.position = 50
		snapshot.duration = 200
		snapshot.after_song = "explore"

		local view = DebugOverlay.view(snapshot)

		assert_equal(view.waiting, "explore after this song")
		assert_equal(view.waiting_share, 0.75)
	end)

	it("names no other songs when only one fades out", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.fade_out = { song = "a.mp3", level = 0.5, seconds_left = 0.3, more = 0 }

		assert_equal(DebugOverlay.view(snapshot).fade_out_song, "a.mp3")
	end)

	it("adds a row for the measuring progress, with or without a song", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.measuring_done = 12
		snapshot.measuring_total = 40

		local view = DebugOverlay.view(snapshot)
		assert_equal(view.measuring, "12 / 40")
		assert_equal(view.measuring_share, 0.3)
		assert_equal(DebugOverlay.text(snapshot):match("Measuring: [^\n]+"), "Measuring: 12 / 40")

		local idle = { context = "event", status = "Vanilla, no songs", measuring_done = 0, measuring_total = 5 }
		assert_equal(DebugOverlay.view(idle).measuring, "0 / 5")
	end)

	it("puts the measuring row after the waiting row", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.hold = "combat"
		snapshot.hold_seconds = 6
		snapshot.hold_length = 8
		snapshot.measuring_done = 1
		snapshot.measuring_total = 2

		assert_equal(DebugOverlay.text(snapshot),
			"Combat (Custom)\n" ..
			"Folder: combat\n" ..
			"Waiting: combat hold 6.0s\n" ..
			"Measuring: 1 / 2\n" ..
			"Song: Antagonist - Valfaris.mp3  1:23 / 4:25\n" ..
			"Level: -7.9 dB")
	end)

	it("leaves out the measuring row without both counts", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		assert_equal(DebugOverlay.view(snapshot).measuring, nil)
		assert_equal(DebugOverlay.text(snapshot):find("Measuring"), nil)

		snapshot.measuring_done = 3
		local view = DebugOverlay.view(snapshot)
		assert_equal(view.measuring, nil)
		assert_equal(view.measuring_share, nil)
	end)

	it("keeps the measuring bar's share between 0 and 1", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.measuring_done = 50
		snapshot.measuring_total = 40
		assert_equal(DebugOverlay.view(snapshot).measuring_share, 1)

		snapshot.measuring_done = -1
		assert_equal(DebugOverlay.view(snapshot).measuring_share, 0)

		snapshot.measuring_done = 0
		snapshot.measuring_total = 0
		assert_equal(DebugOverlay.view(snapshot).measuring_share, 0)
	end)

	it("says what plays while no song of yours does, with no folder or song level, and keeps a long name whole for the element to fit", function()
		local DebugOverlay = load_overlay(new_constant_elements())

		local game = DebugOverlay.view({ context = "event", situation = "Event", status = "Vanilla, no songs", evening_out = true })
		assert_equal(game.idle, "The game's music plays")
		assert_equal(game.folder, nil)
		assert_equal(game.level, "")
		assert_equal(DebugOverlay.view({ context = "event", status = "Silence" }).idle, "Nothing plays")
		local paused = DebugOverlay.view({ context = "event", status = "Vanilla, paused", paused = true })
		assert_equal(paused.idle, "Nothing plays")
		assert_equal(paused.kind, "game")

		local snapshot = full_snapshot()
		snapshot.song = string.rep("a", 60) .. ".mp3"
		assert_equal(DebugOverlay.view(snapshot).song, string.rep("a", 60) .. ".mp3")
	end)

	-- Stands in for the element's measuring: a text fits while it has at most `limit` characters.
	local function fits_characters(limit)
		return function(text)
			local _, characters = text:gsub("[^\128-\191]", "")
			return characters <= limit
		end
	end

	it("fits a long name to its room by cutting it with an ellipsis, and leaves one that fits whole", function()
		local DebugOverlay = load_overlay(new_constant_elements())

		assert_equal(DebugOverlay.fit(string.rep("a", 60) .. ".mp3", fits_characters(48)), string.rep("a", 45) .. "...")
		assert_equal(DebugOverlay.fit("short.mp3", fits_characters(48)), "short.mp3")
		assert_equal(DebugOverlay.fit("abcdef", fits_characters(2)), "...")
	end)

	it("cuts a long name in another script between its characters, not inside one", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local kana = "\227\129\130" -- One Japanese character, three bytes in UTF-8.

		assert_equal(DebugOverlay.fit(string.rep(kana, 60) .. ".mp3", fits_characters(48)), string.rep(kana, 45) .. "...")
		assert_equal(DebugOverlay.fit(string.rep(kana, 48), fits_characters(48)), string.rep(kana, 48))
	end)

	it("shows markup in a song or folder name as plain text", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.song = "red {#color(255,0,0)}.mp3"
		snapshot.folder = "combat/{#reset()}"

		local view = DebugOverlay.view(snapshot)

		assert_equal(view.song, "red { #color(255,0,0)}.mp3")
		assert_equal(view.folder, "combat/{ #reset()}")
	end)

	it("lists the override names the situation looks for in a row of their own, saying which plays and which has no folder", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.context = "boss"
		snapshot.folder = "boss/chaos_spawn"
		snapshot.overrides = {
			{ name = "chaos_spawn", state = "playing" }, { name = "fm_cargo", state = "folder" }, { name = "havoc", state = "none" },
		}

		local view = DebugOverlay.view(snapshot)
		assert_equal(view.folder, "boss/chaos_spawn")
		assert_deep_equal(view.looks_for, snapshot.overrides)
		assert_equal(DebugOverlay.text(snapshot):find("Looks for: chaos_spawn [playing], fm_cargo, havoc [no folder]", 1, true) ~= nil, true)
	end)

	it("names the situation Menu plays over in a row of its own, with what that situation is set to", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.context = "menu"
		snapshot.underneath = "Hub"
		snapshot.underneath_source = "game"

		local view = DebugOverlay.view(snapshot)
		assert_equal(view.underneath, "Hub")
		assert_equal(view.underneath_tag, "Vanilla")
		assert_equal(view.underneath_kind, "game")
		assert_equal(DebugOverlay.text(snapshot):find("Underneath: Hub (Vanilla)", 1, true) ~= nil, true)

		snapshot.underneath = nil
		assert_equal(DebugOverlay.view(snapshot).underneath, nil)
	end)

	it("puts the enemies within Combat Distance after the team in the Mission table's first row, labeled with that distance", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.combat_meters = 30
		snapshot.enemies_near = { count = 3, after_you = 1, nearest = 4.4, meters = 30 }

		assert_deep_equal(DebugOverlay.view(snapshot).mission[1], { label = "Within 30 m", enemies = "3", nearest = "4 m", after_you = "1" })
		assert_equal(DebugOverlay.text(snapshot),
			"Combat (Custom)\n" ..
			"Folder: combat\n" ..
			"Within 30 m: 3 enemies, nearest 4 m, 1 after you\n" ..
			"Song: Antagonist - Valfaris.mp3  1:23 / 4:25\n" ..
			"Level: -7.9 dB")

		snapshot.enemies_near = { count = 1, after_you = 1, nearest = 0.4, meters = 30 }
		assert_equal(DebugOverlay.view(snapshot).mission[1].nearest, "<1 m")

		snapshot.enemies_near = nil
		assert_deep_equal(DebugOverlay.view(snapshot).mission[1], { label = "Within 30 m" })
	end)

	it("gives each kind of group a row of its own in a steady order, with the horn in the row of the horde it belongs to", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.hordes_near = {
			{ kind = "hounds", count = 4, after_you = 0, nearest = 40 },
			{ kind = "horde", count = 31, after_you = 12, nearest = 8.6 },
		}
		snapshot.horn = { kind = "arrival", seconds_ago = 3.2 }

		local mission = DebugOverlay.view(snapshot).mission
		assert_deep_equal(mission[2], { label = "Horde", enemies = "31", nearest = "9 m", after_you = "12", horn = "arrival, 3s ago" })
		assert_deep_equal(mission[3], { label = "Event horde" })
		assert_deep_equal(mission[4], { label = "Patrol" })
		assert_deep_equal(mission[5], { label = "Hound pack", enemies = "4", nearest = "40 m", after_you = "0" })

		snapshot.hordes_near = {}
		snapshot.horn = { kind = "event", seconds_ago = 1 }
		mission = DebugOverlay.view(snapshot).mission
		assert_deep_equal(mission[2], { label = "Horde" })
		assert_deep_equal(mission[3], { label = "Event horde", horn = "event, 1s ago" })
	end)

	it("falls back to the context's own name when the dropdown has no text", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		local snapshot = full_snapshot()
		snapshot.situation = "<source_combat>"

		assert_equal(DebugOverlay.view(snapshot).situation, "combat")
	end)

	it("names a moment that resolves no situation by its reason", function()
		local DebugOverlay = load_overlay(new_constant_elements())

		assert_equal(DebugOverlay.view({ status = "Vanilla", idle = "unknown_state" }).situation, "Unknown Music State")
		assert_equal(DebugOverlay.view({ status = "Vanilla" }).situation, "No situation")
	end)

	it("says so while the mod is turned off", function()
		local DebugOverlay = load_overlay(new_constant_elements())

		assert_equal(DebugOverlay.text({ turned_off = true }), "Music Replacer: turned off")
	end)

	it("reads the meter safely, as 0 when it fails", function()
		local DebugOverlay = load_overlay(new_constant_elements())
		assert_equal(DebugOverlay.meter(), 0)
	end)
end)

describe("debug_overlay.lua element", function()
	it("adds its element to every visibility group at the HUD Scale once turned on, and removes it all once turned off", function()
		local constant_elements = new_constant_elements()
		local DebugOverlay, made = load_overlay(constant_elements)

		DebugOverlay.update()
		assert_equal(#made, 0)

		DebugOverlay.set_enabled(true)

		assert_equal(constant_elements._elements[CLASS_NAME], made[1])
		assert_equal(constant_elements._elements_array[2], made[1])
		assert_equal(made[1].draw_layer, 900)
		assert_equal(constant_elements._visibility_groups[1].visible_elements[CLASS_NAME], true)
		assert_equal(constant_elements._elements_hud_scale_lookup[CLASS_NAME], true)
		assert_equal(constant_elements._current_group_name, nil)

		DebugOverlay.set_enabled(false)

		assert_equal(constant_elements._elements[CLASS_NAME], nil)
		assert_equal(#constant_elements._elements_array, 1)
		assert_equal(constant_elements._visibility_groups[2].visible_elements[CLASS_NAME], nil)
		assert_equal(constant_elements._elements_hud_scale_lookup[CLASS_NAME], nil)
		assert_equal(made[1].destroyed_with, "renderer")
	end)

	it("sizes its element and sets its backdrop without making a new one", function()
		local DebugOverlay, made = load_overlay(new_constant_elements())
		DebugOverlay.set_enabled(true, 1, 0.7)

		DebugOverlay.set_enabled(true, 1.5, 0.4)

		assert_equal(#made, 1)
		assert_deep_equal(made[1].layouts, { "1.5@0.4" })
		assert_equal(DebugOverlay.scale(), 1.5)
		assert_equal(DebugOverlay.opacity(), 0.4)
	end)

	it("adds its element again when the game builds a new UI", function()
		local first = new_constant_elements()
		local DebugOverlay, made, _, ui = load_overlay(first)
		DebugOverlay.set_enabled(true)

		local second = new_constant_elements()
		ui.current = second
		DebugOverlay.update()

		assert_equal(first._elements[CLASS_NAME], nil)
		assert_equal(second._elements[CLASS_NAME], made[2])
	end)

	it("adds its element to a new UI without touching the one the game tore down", function()
		local first = new_constant_elements()
		local DebugOverlay, made, _, ui = load_overlay(first)
		DebugOverlay.set_enabled(true)

		-- The game's teardown destroys every element, then drops its element list.
		made[1]:destroy("renderer")
		made[1].destroyed_with = nil
		first._elements_array = nil

		local second = new_constant_elements()
		ui.current = second
		DebugOverlay.update()

		assert_equal(made[1].destroyed_with, nil)
		assert_equal(second._elements[CLASS_NAME], made[2])
	end)

	it("logs once and stops trying when its element cannot be made", function()
		local constant_elements = new_constant_elements()
		local DebugOverlay, _, lines = load_overlay(constant_elements, true)

		DebugOverlay.set_enabled(true)
		DebugOverlay.update()
		DebugOverlay.update()

		assert_equal(#lines, 1)
		assert_equal(lines[1]:find("[overlay] could not be shown", 1, true) ~= nil, true)
		assert_equal(constant_elements._visibility_groups[1].visible_elements[CLASS_NAME], nil)
	end)

	it("logs once and says so when the game no longer has the function for its constant UI", function()
		local DebugOverlay, _, lines, ui = load_overlay(new_constant_elements())
		rawset(Managers, "ui", {})

		DebugOverlay.set_enabled(true)
		DebugOverlay.update()
		DebugOverlay.update()

		assert_deep_equal(lines, { "[overlay] could not be shown: the game no longer has UIManager.ui_constant_elements" })
		assert_equal(ui.unavailable, 1)
	end)

	it("logs each drawing failure once, however often it repeats", function()
		local DebugOverlay, _, lines = load_overlay(new_constant_elements())

		DebugOverlay.report_draw_failure("bad font")
		DebugOverlay.report_draw_failure("bad font")
		DebugOverlay.report_draw_failure("bad style")

		assert_deep_equal(lines, { "[overlay] drawing failed: bad font", "[overlay] drawing failed: bad style" })
	end)
end)
