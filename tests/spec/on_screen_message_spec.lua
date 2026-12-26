-- Pins on_screen_message.lua: how the on-screen message fades in, holds, fades out, and is pushed aside by a newer one.
-- It also pins adding and removing its element on the game's constant UI.
-- The constant UI is a stand-in with the fields and functions the game's own has.

local FakeEngine = require("tests.helpers.fake_engine")

local CLASS_NAME = "ConstantElementMusicReplacerOnScreenMessage"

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

-- Returns a loaded on_screen_message.lua, turned on, with no constant UI to add its element to.
local function load_on_screen_message()
	local engine = FakeEngine.new()
	local OnScreenMessage = engine:load("modules/interface/on_screen_message")
	OnScreenMessage.set_enabled(true)
	return OnScreenMessage
end

-- Returns a loaded on_screen_message.lua over `constant_elements`, still turned off, the elements it made, and the logged lines.
-- The last value counts how often it said that its element cannot show, as `count`.
local function load_with_element(constant_elements, failing)
	local engine = FakeEngine.new()
	local OnScreenMessage = engine:load("modules/interface/on_screen_message")
	local made = {}
	local lines = {}
	local unavailable = { count = 0 }
	rawset(Managers, "ui", { ui_constant_elements = function() return constant_elements end })

	OnScreenMessage.init(function(line) lines[#lines + 1] = line end, {
		on_unavailable = function() unavailable.count = unavailable.count + 1 end,
		create_element = function(parent, draw_layer)
			if failing then
				error("no renderer")
			end
			local element = { __class_name = CLASS_NAME, parent = parent, draw_layer = draw_layer, layouts = {} }
			function element:destroy(renderer) self.destroyed_with = renderer end
			function element:set_layout(look) self.layouts[#self.layouts + 1] = look end
			made[#made + 1] = element
			return element
		end,
	})

	return OnScreenMessage, made, lines, unavailable
end

-- The lines showing now, oldest first, each as its text, opacity, and place.
local function lines_of(OnScreenMessage)
	local lines = {}
	for index = 1, OnScreenMessage.line_count() do
		local text, opacity, place = OnScreenMessage.line(index)
		lines[#lines + 1] = { text = text, opacity = opacity, place = place }
	end
	return lines
end

-- Checks the texts and opacities showing now, with opacities compared to within rounding.
-- An expected line's third value, when given, is its place: 0 at the corner and 1 in the previous line's place.
local function assert_lines(OnScreenMessage, expected)
	local lines = lines_of(OnScreenMessage)
	local texts = {}
	local expected_texts = {}
	for index, line in ipairs(lines) do
		texts[index] = line.text
	end
	for index, line in ipairs(expected) do
		expected_texts[index] = line[1]
	end
	assert_deep_equal(texts, expected_texts)

	for index, line in ipairs(expected) do
		local opacity = lines[index].opacity
		assert_equal(math.abs(opacity - line[2]) < 1e-9, true, line[1] .. "'s opacity " .. tostring(opacity))
		if line[3] then
			local place = lines[index].place
			assert_equal(math.abs(place - line[3]) < 1e-9, true, line[1] .. "'s place " .. tostring(place))
		end
	end
end

describe("on_screen_message.lua", function()
	it("shows nothing before a message", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.advance(1)

		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("fades a message in over 0.4 s", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		assert_lines(OnScreenMessage, { { "Next", 0 } })

		OnScreenMessage.advance(0.1)
		assert_lines(OnScreenMessage, { { "Next", 0.25 } })

		OnScreenMessage.advance(0.3)
		assert_lines(OnScreenMessage, { { "Next", 1 } })
	end)

	it("holds a message at full opacity until 4.4 s after it shows, then fades it out by 5.4 s", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.advance(4)
		assert_lines(OnScreenMessage, { { "Next", 1 } })

		OnScreenMessage.advance(0.25)
		assert_lines(OnScreenMessage, { { "Next", 0.75 } })

		OnScreenMessage.advance(0.75)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	-- A line fading in where the old one leaves makes the old one seem to stay, so the new one waits for the push.
	it("pushes the message showing into the previous line's place over 0.3 s, then fades a different one in at the corner over 0.3 s", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("Previous")
		assert_lines(OnScreenMessage, { { "Next", 1, 0 }, { "Previous", 0, 0 } })

		OnScreenMessage.advance(0.15)
		assert_lines(OnScreenMessage, { { "Next", 1, 0.5 }, { "Previous", 0, 0 } })

		OnScreenMessage.advance(0.15)
		assert_lines(OnScreenMessage, { { "Next", 1, 1 }, { "Previous", 0, 0 } })

		OnScreenMessage.advance(0.15)
		assert_lines(OnScreenMessage, { { "Next", 1, 1 }, { "Previous", 0.5, 0 } })

		OnScreenMessage.advance(0.15)
		assert_lines(OnScreenMessage, { { "Next", 1, 1 }, { "Previous", 1, 0 } })
	end)

	it("keeps a pushed message's own timer, so it fades out when it would have, before the newer one", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.advance(2)
		OnScreenMessage.show("Previous")
		OnScreenMessage.advance(2)
		assert_lines(OnScreenMessage, { { "Next", 1, 1 }, { "Previous", 1, 0 } })

		OnScreenMessage.advance(0.5)
		assert_lines(OnScreenMessage, { { "Next", 0.5, 1 }, { "Previous", 1, 0 } })

		OnScreenMessage.advance(0.5)
		assert_lines(OnScreenMessage, { { "Previous", 1, 0 } })

		OnScreenMessage.advance(1.3)
		assert_lines(OnScreenMessage, { { "Previous", 1, 0 } })

		OnScreenMessage.advance(1.3)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("pushes the previous message out when a third shows, fading it out where it was over 0.3 s", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("A")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("B")
		OnScreenMessage.advance(0.6)
		OnScreenMessage.show("C")
		assert_lines(OnScreenMessage, { { "A", 1, 1 }, { "B", 1, 0 }, { "C", 0, 0 } })

		OnScreenMessage.advance(0.15)
		assert_lines(OnScreenMessage, { { "A", 0.5, 1 }, { "B", 1, 0.5 }, { "C", 0, 0 } })

		OnScreenMessage.advance(0.15)
		assert_lines(OnScreenMessage, { { "B", 1, 1 }, { "C", 0, 0 } })

		OnScreenMessage.advance(0.3)
		assert_lines(OnScreenMessage, { { "B", 1, 1 }, { "C", 1, 0 } })
	end)

	it("shows a text again at the corner while its older copy leaves the previous line's place", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("A")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("B")
		OnScreenMessage.advance(0.6)
		OnScreenMessage.show("A")

		assert_lines(OnScreenMessage, { { "A", 1, 1 }, { "B", 1, 0 }, { "A", 0, 0 } })
	end)

	it("keeps the line of the same text shown again, and fades it back in from the opacity it has", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Paused")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.advance(4)
		OnScreenMessage.advance(0.5)
		OnScreenMessage.show("Paused")
		assert_lines(OnScreenMessage, { { "Paused", 0.5 } })

		OnScreenMessage.advance(0.2)
		assert_lines(OnScreenMessage, { { "Paused", 1 } })
	end)

	it("keeps a pushing message waiting for the push when its text shows again", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("Previous")
		OnScreenMessage.advance(0.1)
		OnScreenMessage.show("Previous")
		OnScreenMessage.advance(0.1)

		assert_lines(OnScreenMessage, { { "Next", 1 }, { "Previous", 0 } })
	end)

	it("starts the hold over when the same text shows again during it", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Paused")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.advance(2)
		OnScreenMessage.show("Paused")
		OnScreenMessage.advance(4)
		assert_lines(OnScreenMessage, { { "Paused", 1 } })

		OnScreenMessage.advance(1)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("keeps at most 2 lines leaving, dropping the faintest rather than the oldest", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("A")
		OnScreenMessage.advance(0.6)
		OnScreenMessage.show("B")
		OnScreenMessage.advance(0.39)
		OnScreenMessage.show("C")
		OnScreenMessage.advance(0.03)
		OnScreenMessage.show("D")
		assert_lines(OnScreenMessage, { { "A", 0.9, 1 }, { "B", 0.4, 1 }, { "C", 0, 0 }, { "D", 0, 0 } })

		OnScreenMessage.show("E")

		assert_lines(OnScreenMessage, { { "A", 0.9, 1 }, { "B", 0.4, 1 }, { "D", 0, 0 }, { "E", 0, 0 } })
	end)

	it("carries a long frame's time through the fade in and the hold into the fade out", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(5)

		assert_lines(OnScreenMessage, { { "Next", 0.4 } })
	end)

	it("carries a long frame past the push into the new message's hold", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("Previous")
		OnScreenMessage.advance(0.7)
		assert_lines(OnScreenMessage, { { "Next", 1, 1 }, { "Previous", 1, 0 } })

		OnScreenMessage.advance(3.6)
		assert_lines(OnScreenMessage, { { "Next", 0.7, 1 }, { "Previous", 1, 0 } })

		OnScreenMessage.advance(0.5)
		assert_lines(OnScreenMessage, { { "Next", 0.2, 1 }, { "Previous", 0.8, 0 } })
	end)

	it("holds and fades out for as long as its timing says", function()
		local OnScreenMessage = load_on_screen_message()
		OnScreenMessage.set_timing(5, 2)

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.advance(5)
		assert_lines(OnScreenMessage, { { "Next", 1 } })

		OnScreenMessage.advance(1)
		assert_lines(OnScreenMessage, { { "Next", 0.5 } })

		OnScreenMessage.advance(1)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("hides a message at once after its hold when its fade out is 0", function()
		local OnScreenMessage = load_on_screen_message()
		OnScreenMessage.set_timing(3, 0)

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.advance(3)
		assert_lines(OnScreenMessage, { { "Next", 1 } })

		OnScreenMessage.advance(0.01)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	-- A message that pushes another starts 0.6 s in, after the push and its own fade in, so that is what it counts.
	it("says how long a new message stays on screen at most: 0.6 s to show, then the hold and the fade out its timing sets", function()
		local OnScreenMessage = load_on_screen_message()
		assert_equal(math.abs(OnScreenMessage.seconds_shown() - 5.6) < 1e-9, true)

		OnScreenMessage.set_timing(1, 2)
		assert_equal(math.abs(OnScreenMessage.seconds_shown() - 3.6) < 1e-9, true)

		OnScreenMessage.show("Press again")
		OnScreenMessage.advance(3.3)
		assert_equal(OnScreenMessage.line_count(), 1)
		OnScreenMessage.advance(0.2)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("shows nothing once a single frame outlasts the whole message", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(5.4)

		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("shows nothing while turned off, and forgets the lines showing when turned off", function()
		local OnScreenMessage = load_on_screen_message()
		OnScreenMessage.show("Next")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("Restart")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("Pause")

		OnScreenMessage.set_enabled(false)
		assert_equal(OnScreenMessage.line_count(), 0)

		OnScreenMessage.show("Previous")
		assert_equal(OnScreenMessage.line_count(), 0)

		OnScreenMessage.set_enabled(true)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)
end)

describe("on_screen_message.lua kinds", function()
	-- The kind of each line showing now, oldest first.
	local function kinds_of(OnScreenMessage)
		local kinds = {}
		for index = 1, OnScreenMessage.line_count() do
			local _, _, _, kind = OnScreenMessage.line(index)
			kinds[index] = kind
		end
		return kinds
	end

	it("shows a message of the message kind unless told another, and an unknown kind as a message", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.show("Pause", "sparkly")

		assert_deep_equal(kinds_of(OnScreenMessage), { "message", "message" })
	end)

	it("keeps each line's kind as it is pushed aside and pushed out", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("42 songs", "notice")
		OnScreenMessage.show("Next")
		OnScreenMessage.show("41 songs", "notice")

		assert_deep_equal(kinds_of(OnScreenMessage), { "notice", "message", "notice" })
	end)

	it("pushes the same text aside when it shows again as another kind", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Same", "notice")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("Same", "error")

		assert_lines(OnScreenMessage, { { "Same", 1, 0 }, { "Same", 0, 0 } })
		assert_deep_equal(kinds_of(OnScreenMessage), { "notice", "error" })
	end)

	it("logs every message with its kind, even while turned off", function()
		local OnScreenMessage = load_on_screen_message()
		local logged = {}
		OnScreenMessage.init(function(line) logged[#logged + 1] = line end, {})

		OnScreenMessage.show("Next song: a.mp3")
		OnScreenMessage.show("Could not play", "error")
		OnScreenMessage.set_enabled(false)
		OnScreenMessage.show("Pause")

		assert_deep_equal(logged, {
			"[on-screen message] message: Next song: a.mp3",
			"[on-screen message] error: Could not play",
			"[on-screen message] message: Pause",
		})
	end)

	it("hides notices and errors whose kind is turned off, still logging them", function()
		local OnScreenMessage = load_on_screen_message()
		local logged = {}
		OnScreenMessage.init(function(line) logged[#logged + 1] = line end, {})
		OnScreenMessage.set_shown_kinds({ notice = false, error = true })

		OnScreenMessage.show("42 songs", "notice")
		OnScreenMessage.show("Could not play", "error")
		OnScreenMessage.show("Next")

		assert_deep_equal(kinds_of(OnScreenMessage), { "message", "error" })
		assert_equal(logged[1], "[on-screen message] notice: 42 songs")

		OnScreenMessage.set_shown_kinds({ notice = true, error = false })
		OnScreenMessage.show("Could not open", "error")
		OnScreenMessage.show("41 songs", "notice")

		assert_deep_equal(kinds_of(OnScreenMessage), { "message", "notice", "error" })
	end)
end)

describe("on_screen_message.lua errors", function()
	it("holds an error for twice as long as another message", function()
		local OnScreenMessage = load_on_screen_message()
		OnScreenMessage.set_timing(3, 1)

		OnScreenMessage.show("Could not play", "error")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.advance(6)
		assert_lines(OnScreenMessage, { { "Could not play", 1, 0 } })

		OnScreenMessage.advance(0.5)
		assert_lines(OnScreenMessage, { { "Could not play", 0.5, 0 } })

		OnScreenMessage.advance(0.5)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("pushes another message aside for an error, as for any newer message", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("Could not play", "error")
		assert_lines(OnScreenMessage, { { "Next", 1, 0 }, { "Could not play", 0, 0 } })

		OnScreenMessage.advance(0.6)
		assert_lines(OnScreenMessage, { { "Next", 1, 1 }, { "Could not play", 1, 0 } })
	end)

	it("keeps an error at the corner while newer messages show in the previous line's place and replace only each other", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Could not play", "error")
		OnScreenMessage.show("Now playing: a.mp3")
		assert_lines(OnScreenMessage, { { "Now playing: a.mp3", 0, 1 }, { "Could not play", 0, 0 } })

		OnScreenMessage.advance(0.4)
		assert_lines(OnScreenMessage, { { "Now playing: a.mp3", 1, 1 }, { "Could not play", 1, 0 } })

		-- The new message waits while the one it replaces fades out where it is.
		OnScreenMessage.show("42 songs", "notice")
		OnScreenMessage.advance(0.15)
		assert_lines(OnScreenMessage, { { "Now playing: a.mp3", 0.5, 1 }, { "42 songs", 0, 1 }, { "Could not play", 1, 0 } })

		OnScreenMessage.advance(0.15)
		assert_lines(OnScreenMessage, { { "42 songs", 0, 1 }, { "Could not play", 1, 0 } })

		OnScreenMessage.advance(0.3)
		assert_lines(OnScreenMessage, { { "42 songs", 1, 1 }, { "Could not play", 1, 0 } })
	end)

	it("starts the hold over when the text beside an error shows again", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Could not play", "error")
		OnScreenMessage.show("Paused")
		OnScreenMessage.advance(0.4)
		OnScreenMessage.advance(3)
		OnScreenMessage.show("Paused")
		assert_lines(OnScreenMessage, { { "Paused", 1, 1 }, { "Could not play", 1, 0 } })

		OnScreenMessage.advance(4)
		assert_lines(OnScreenMessage, { { "Paused", 1, 1 }, { "Could not play", 1, 0 } })
	end)

	it("gives the corner back to the next message once an error is gone, leaving the message beside it in place", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Could not play", "error")
		OnScreenMessage.advance(8.4)
		OnScreenMessage.show("Next")
		OnScreenMessage.advance(1)
		assert_lines(OnScreenMessage, { { "Next", 1, 1 } })

		OnScreenMessage.show("Pause")
		OnScreenMessage.advance(0.4)
		assert_lines(OnScreenMessage, { { "Next", 1, 1 }, { "Pause", 1, 0 } })
	end)

	it("keeps the line of the same text shown again after the error it showed beside is gone", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Could not play", "error")
		OnScreenMessage.advance(8.4)
		OnScreenMessage.show("Paused")
		OnScreenMessage.advance(1)
		OnScreenMessage.show("Paused")
		OnScreenMessage.advance(4)

		assert_lines(OnScreenMessage, { { "Paused", 1, 1 } })
	end)

	it("shows errors that come together one after another, each for its whole time", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("A", "error")
		OnScreenMessage.show("B", "error")
		OnScreenMessage.show("C", "error")
		OnScreenMessage.advance(8.4)
		assert_lines(OnScreenMessage, { { "A", 1, 0 } })

		OnScreenMessage.advance(1)
		assert_lines(OnScreenMessage, { { "B", 0, 0 } })

		OnScreenMessage.advance(8.4)
		assert_lines(OnScreenMessage, { { "B", 1, 0 } })

		OnScreenMessage.advance(1)
		OnScreenMessage.advance(0.4)
		assert_lines(OnScreenMessage, { { "C", 1, 0 } })

		OnScreenMessage.advance(9)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("shows an error that repeats while it shows or waits only once, without holding it for longer", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("A", "error")
		OnScreenMessage.show("B", "error")
		OnScreenMessage.show("B", "error")
		OnScreenMessage.advance(5)
		OnScreenMessage.show("A", "error")
		OnScreenMessage.advance(4.4)
		assert_lines(OnScreenMessage, { { "B", 0, 0 } })

		OnScreenMessage.advance(9.4)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("forgets the errors that wait once errors or all messages are turned off", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("A", "error")
		OnScreenMessage.show("B", "error")
		OnScreenMessage.set_shown_kinds({ notice = true, error = false })
		OnScreenMessage.advance(9.4)
		assert_equal(OnScreenMessage.line_count(), 0)

		OnScreenMessage.set_shown_kinds({ notice = true, error = true })
		OnScreenMessage.show("A", "error")
		OnScreenMessage.show("B", "error")
		OnScreenMessage.set_enabled(false)
		OnScreenMessage.set_enabled(true)
		OnScreenMessage.advance(0.1)
		assert_equal(OnScreenMessage.line_count(), 0)
	end)

	it("never shows more lines than the element draws", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show("Next")
		OnScreenMessage.show("Could not play", "error")
		for press = 1, 10 do
			OnScreenMessage.show("Press " .. press)
			OnScreenMessage.advance(0.05)
			assert_equal(OnScreenMessage.line_count() <= OnScreenMessage.MAX_LINES, true)
		end
	end)
end)

describe("on_screen_message.lua fit", function()
	-- Every character is 10 wide, and the ellipsis too.
	local function width_of(text)
		local _, characters = text:gsub("[%z\1-\127\194-\244][\128-\191]*", "")
		return characters * 10
	end

	it("keeps a text that fits whole", function()
		local OnScreenMessage = load_on_screen_message()

		assert_equal(OnScreenMessage.fit("Next song", 90, width_of), "Next song")
	end)

	it("cuts a longer text to the most characters that fit beside an ellipsis", function()
		local OnScreenMessage = load_on_screen_message()

		assert_equal(OnScreenMessage.fit("Now playing: song", 90, width_of), "Now play…")
	end)

	it("drops spaces left before the ellipsis", function()
		local OnScreenMessage = load_on_screen_message()

		assert_equal(OnScreenMessage.fit("Now playing: song", 50, width_of), "Now…")
	end)

	it("never splits a character that takes several bytes", function()
		local OnScreenMessage = load_on_screen_message()

		assert_equal(OnScreenMessage.fit("曲名：夜の街を歩く", 50, width_of), "曲名：夜…")
	end)

	it("shows only the ellipsis when not even one character fits beside it", function()
		local OnScreenMessage = load_on_screen_message()

		assert_equal(OnScreenMessage.fit("Next", 15, width_of), "…")
	end)
end)

describe("on_screen_message.lua song names", function()
	local TEXT = "Now playing: Song.mp3"
	local NAME = { 14, 21 }
	-- A message color of 200 grey shades its own words to 120.
	local GREY = { 200, 200, 200 }
	local SHADE = "{#color(120,120,120)}"

	it("draws a message's own words in a darker shade, and the song name in the message's color", function()
		local OnScreenMessage = load_on_screen_message()

		assert_equal(OnScreenMessage.toned(TEXT, TEXT, NAME, GREY), SHADE .. "Now playing: {#reset()}Song.mp3")
	end)

	it("shades the words after a name too, as a translation that names the song first has them", function()
		local OnScreenMessage = load_on_screen_message()
		local text = "Song.mp3 wird gespielt"

		assert_equal(OnScreenMessage.toned(text, text, { 1, 8 }, GREY), "Song.mp3" .. SHADE .. " wird gespielt{#reset()}")
	end)

	it("keeps a cut's ellipsis in the shade of what it cuts", function()
		local OnScreenMessage = load_on_screen_message()

		assert_equal(OnScreenMessage.toned("Now playing: Son…", TEXT, NAME, GREY), SHADE .. "Now playing: {#reset()}Son…")
		assert_equal(OnScreenMessage.toned("Now play…", TEXT, NAME, GREY), SHADE .. "Now play…{#reset()}")
		local text = "Song.mp3 wird gespielt"
		assert_equal(OnScreenMessage.toned("Song.mp3 wird…", text, { 1, 8 }, GREY), "Song.mp3" .. SHADE .. " wird…{#reset()}")
	end)

	it("keeps where the song name sits with a message as it is pushed along, for messages of their own only", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.show(TEXT, "message", NAME)
		OnScreenMessage.advance(0.4)
		OnScreenMessage.show("Found 12 songs.", "notice", { 7, 8 })

		local _, _, _, _, pushed_name = OnScreenMessage.line(1)
		local _, _, _, _, notice_name = OnScreenMessage.line(2)
		assert_deep_equal(pushed_name, NAME)
		assert_equal(notice_name, nil)
	end)
end)

describe("on_screen_message.lua look", function()
	it("starts at 100% size, in muted grey at 85% opacity, in the bottom left corner, on a 70% backdrop", function()
		local OnScreenMessage = load_on_screen_message()

		assert_deep_equal(OnScreenMessage.look(),
			{ scale = 1, color = { 217, 200, 200, 195 }, notice_color = { 217, 235, 180, 80 }, error_color = { 217, 240, 100, 90 },
				corner = "bottom_left", offset_x = 0, offset_y = 0, backdrop_opacity = 0.7 })
	end)

	it("takes the look it is given", function()
		local OnScreenMessage = load_on_screen_message()
		local look = { scale = 1.5, color = { 255, 10, 20, 30 }, notice_color = { 255, 40, 50, 60 }, error_color = { 255, 70, 80, 90 },
			corner = "top_right", offset_x = 300, offset_y = 40, backdrop_opacity = 0 }

		OnScreenMessage.set_enabled(true, look)

		assert_deep_equal(OnScreenMessage.look(), look)
	end)

	it("returns to the default look when given a look with no values", function()
		local OnScreenMessage = load_on_screen_message()
		OnScreenMessage.set_enabled(true, { scale = 1.5, color = { 255, 10, 20, 30 }, notice_color = { 255, 40, 50, 60 },
			error_color = { 255, 70, 80, 90 }, corner = "top_right", offset_x = 300, offset_y = 40, backdrop_opacity = 0 })

		OnScreenMessage.set_enabled(true, {})

		assert_deep_equal(OnScreenMessage.look(),
			{ scale = 1, color = { 217, 200, 200, 195 }, notice_color = { 217, 235, 180, 80 }, error_color = { 217, 240, 100, 90 },
				corner = "bottom_left", offset_x = 0, offset_y = 0, backdrop_opacity = 0.7 })
	end)

	it("treats a saved negative offset as 0, so the message never moves past its corner", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.set_enabled(true, { scale = 1, color = { 217, 200, 200, 195 }, corner = "top_right", offset_x = -10, offset_y = -20 })

		assert_equal(OnScreenMessage.look().offset_x, 0)
		assert_equal(OnScreenMessage.look().offset_y, 0)
	end)

	it("keeps the bottom left corner when the saved corner is not one it knows", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.set_enabled(true, { scale = 1, color = { 217, 200, 200, 195 }, corner = "middle", offset_x = 0, offset_y = 0 })

		assert_equal(OnScreenMessage.look().corner, "bottom_left")
	end)

	it("keeps the default notice and error colors when the saved ones are not four numbers", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.set_enabled(true, { scale = 1, notice_color = { 255, 10 }, error_color = "red", offset_x = 0, offset_y = 0 })

		assert_deep_equal(OnScreenMessage.look().notice_color, { 217, 235, 180, 80 })
		assert_deep_equal(OnScreenMessage.look().error_color, { 217, 240, 100, 90 })
	end)

	it("keeps the default color when the saved color is not four numbers", function()
		local OnScreenMessage = load_on_screen_message()

		OnScreenMessage.set_enabled(true, { scale = 1, color = { 255, 10, 20 }, offset_x = 0, offset_y = 0 })
		assert_deep_equal(OnScreenMessage.look().color, { 217, 200, 200, 195 })

		OnScreenMessage.set_enabled(true, { scale = 1, color = "grey", offset_x = 0, offset_y = 0 })
		assert_deep_equal(OnScreenMessage.look().color, { 217, 200, 200, 195 })
	end)
end)

describe("on_screen_message.lua placement", function()
	local function placement(corner, offset_x, offset_y)
		local OnScreenMessage = load_on_screen_message()
		return OnScreenMessage.placement({ corner = corner, offset_x = offset_x, offset_y = offset_y })
	end

	it("puts the backdrop against its corner's edges at offsets of 0", function()
		assert_deep_equal(placement("bottom_left", 0, 0),
			{ horizontal = "left", vertical = "bottom", toward_x = 1, toward_y = -1, x = 0, y = 0 })
	end)

	it("aligns to the corner's side, and moves inward from every corner as the offsets grow", function()
		assert_deep_equal(placement("bottom_left", 10, 20),
			{ horizontal = "left", vertical = "bottom", toward_x = 1, toward_y = -1, x = 10, y = -20 })
		assert_deep_equal(placement("bottom_right", 10, 20),
			{ horizontal = "right", vertical = "bottom", toward_x = -1, toward_y = -1, x = -10, y = -20 })
		assert_deep_equal(placement("top_left", 10, 20),
			{ horizontal = "left", vertical = "top", toward_x = 1, toward_y = 1, x = 10, y = 20 })
		assert_deep_equal(placement("top_right", 10, 20),
			{ horizontal = "right", vertical = "top", toward_x = -1, toward_y = 1, x = -10, y = 20 })
	end)
end)

describe("on_screen_message.lua element", function()
	it("adds its element to every visibility group at the HUD Scale once turned on, and removes it all once turned off", function()
		local constant_elements = new_constant_elements()
		local OnScreenMessage, made = load_with_element(constant_elements)

		OnScreenMessage.update()
		assert_equal(#made, 0)

		OnScreenMessage.set_enabled(true)

		assert_equal(constant_elements._elements[CLASS_NAME], made[1])
		assert_equal(constant_elements._elements_array[2], made[1])
		assert_equal(made[1].draw_layer, 900)
		assert_equal(constant_elements._visibility_groups[1].visible_elements[CLASS_NAME], true)
		assert_equal(constant_elements._elements_hud_scale_lookup[CLASS_NAME], true)

		OnScreenMessage.set_enabled(false)

		assert_equal(constant_elements._elements[CLASS_NAME], nil)
		assert_equal(#constant_elements._elements_array, 1)
		assert_equal(constant_elements._visibility_groups[2].visible_elements[CLASS_NAME], nil)
		assert_equal(constant_elements._elements_hud_scale_lookup[CLASS_NAME], nil)
		assert_equal(made[1].destroyed_with, "renderer")
	end)

	it("gives its element a new look without making a new one", function()
		local OnScreenMessage, made = load_with_element(new_constant_elements())
		OnScreenMessage.set_enabled(true)

		local look = { scale = 2, color = { 255, 10, 20, 30 }, notice_color = { 255, 40, 50, 60 }, error_color = { 255, 70, 80, 90 },
			corner = "top_left", offset_x = 5, offset_y = 6, backdrop_opacity = 0.5 }

		OnScreenMessage.set_enabled(true, look)

		assert_equal(#made, 1)
		assert_deep_equal(made[1].layouts, { look })
	end)

	it("removes its element on shutdown", function()
		local constant_elements = new_constant_elements()
		local OnScreenMessage, made = load_with_element(constant_elements)
		OnScreenMessage.set_enabled(true)

		OnScreenMessage.shutdown()

		assert_equal(constant_elements._elements[CLASS_NAME], nil)
		assert_equal(made[1].destroyed_with, "renderer")
	end)

	it("logs once and stops trying when its element cannot be made", function()
		local constant_elements = new_constant_elements()
		local OnScreenMessage, _, lines, unavailable = load_with_element(constant_elements, true)

		OnScreenMessage.set_enabled(true)
		OnScreenMessage.update()
		OnScreenMessage.update()

		assert_equal(#lines, 1)
		assert_equal(lines[1]:find("[on-screen message] could not be shown", 1, true) ~= nil, true)
		assert_equal(unavailable.count, 1)
		assert_equal(constant_elements._visibility_groups[1].visible_elements[CLASS_NAME], nil)
	end)

	it("logs once and says so when the game no longer has the function for its constant UI", function()
		local OnScreenMessage, _, lines, unavailable = load_with_element(new_constant_elements())
		rawset(Managers, "ui", {})

		OnScreenMessage.set_enabled(true)
		OnScreenMessage.update()
		OnScreenMessage.update()

		assert_deep_equal(lines, { "[on-screen message] could not be shown: the game no longer has UIManager.ui_constant_elements" })
		assert_equal(unavailable.count, 1)
	end)

	it("waits, and logs nothing, while the game has no UI or no constant UI yet", function()
		local OnScreenMessage, made, lines, unavailable = load_with_element(nil)
		local ui = Managers.ui
		rawset(Managers, "ui", nil)
		OnScreenMessage.set_enabled(true)
		OnScreenMessage.update()

		rawset(Managers, "ui", ui)
		OnScreenMessage.update()

		assert_equal(#made, 0)
		assert_deep_equal(lines, {})
		assert_equal(unavailable.count, 0)
	end)

	it("logs each drawing failure once, however often it repeats", function()
		local OnScreenMessage, _, lines = load_with_element(new_constant_elements())

		OnScreenMessage.report_draw_failure("bad font")
		OnScreenMessage.report_draw_failure("bad font")
		OnScreenMessage.report_draw_failure("bad style")

		assert_deep_equal(lines, { "[on-screen message] drawing failed: bad font", "[on-screen message] drawing failed: bad style" })
	end)
end)
