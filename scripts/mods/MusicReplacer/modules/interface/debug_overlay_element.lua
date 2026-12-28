-- The constant UI element that draws the debug overlay in the top left corner of the screen.
-- debug_overlay.lua adds and removes it, and gives it a view to draw.
-- The overlay is a stack of rows of fixed heights. Everything in a row is centered on the row's middle, so it all lines up.
-- The rows come in three sections, the situation, the song playing, and the mission, which the Show settings each turn on or off.
-- A divider sets apart each section shown from the one above it.
-- The overlay keeps one width, so it does not jump as names change, and longer text is cut or wrapped to fit.
-- The progress bar, the meter, and the dividers stretch to fill that width.
-- The backdrop covers the rows and fades out to the right.

require("scripts/ui/constant_elements/constant_element_base")

local UIRenderer = require("scripts/managers/ui/ui_renderer")
local UIWidget = require("scripts/managers/ui/ui_widget")
local UIWorkspaceSettings = require("scripts/settings/ui/ui_workspace_settings")

-- Large enough for the overlay at its largest size. Every pass is sized and placed inside it.
local AREA_SIZE = { 2400, 800 }

-- These are the sizes at 100%, and they scale with the Overlay Size setting.
local PADDING = 12
local GAP = 10
local ROW_GAP = 4
local WIDTH = 640
local FADE_WIDTH = 120
-- The narrowest the label column gets. It widens to the longest label, with room before the bar after it.
local LABEL_WIDTH = 78
local LABEL_ROOM = 8
-- The Looks for row wraps its names onto up to this many lines.
-- A Havoc run with long condition names needs four.
local LOOKS_FOR_LINES = 4
-- The room above and below the divider between two sections.
local DIVIDER_ROOM = 6
local WAITING_BAR_WIDTH = 90

-- The Mission table's rows, as debug_overlay.lua orders them: the enemies within Combat Distance, then each kind of group.
local MISSION_ROWS = { "near", "horde", "event_horde", "patrol", "hounds" }
-- The table's columns after the label, with their headers.
-- Each column is as wide as its header or its longest value, so the values keep their place as they change.
-- The numbers align right, so their digits line up, and the horn's text aligns left. Each header aligns like its values.
local MISSION_COLUMNS = {
	{ id = "enemies", header = "Enemies", longest = "000", alignment = "right" },
	{ id = "nearest", header = "Nearest", longest = "000 m", alignment = "right" },
	{ id = "after_you", header = "After you", longest = "000", alignment = "right" },
	{ id = "horn", header = "Horn", longest = "arrival, 000s ago", alignment = "left" },
}
-- The room between two of the table's columns.
local COLUMN_GAP = 18

-- The game measures text a little narrower than it draws it, so measured widths get this much extra.
local MEASURE_SLACK = 6

-- Text is placed in a pass far wider than itself, so it never wraps.
local TEXT_ROOM = 2000

-- The meter shows the last METER_RANGE_DB below full scale, and falls back slowly, so it reads like a level meter.
local METER_SEGMENTS = 16
local METER_HOT_SEGMENTS = 3
local METER_RANGE_DB = 48
local METER_FALL_PER_SECOND = 1.5
-- The narrowest a segment gets. The segments widen to stretch the meter across the room its row has.
local SEGMENT_WIDTH = 8
local SEGMENT_HEIGHT = 11
local SEGMENT_GAP = 3

-- The longest the song's time and level get, so the column they share keeps its width whatever they read.
local LONGEST_TIME = "00:00 / ~00:00"
local LONGEST_LOUDNESS = "not measured"
-- The longest a fade's level and seconds get, as both fade lengths go up to 10 seconds, so the song named after them stays put.
local LONGEST_FADE_LEVEL = "100%"
local LONGEST_FADE_SECONDS = "10.0s left"

-- Building the view makes strings, so it is refreshed a few times a second, and only the meter moves every frame.
local REFRESH_SECONDS = 0.25
-- A key's fade can last half a second, so the fade rows refresh this often while one runs, to show it move.
local FADE_REFRESH_SECONDS = 0.05

local BACKDROP_RGB = { 12, 13, 11 }
local TITLE_COLOR = { 255, 217, 165, 74 }
local TEXT_COLOR = { 255, 235, 235, 235 }
local DIM_COLOR = { 255, 150, 150, 145 }
local SOFT_COLOR = { 255, 185, 185, 180 }
local TRACK_COLOR = { 255, 58, 60, 56 }
local METER_ON_COLOR = { 255, 169, 217, 140 }
local METER_HOT_COLOR = { 255, 217, 165, 74 }
local WAITING_TRACK_COLOR = { 255, 70, 56, 32 }

-- The markers beside the meter, greyed out until the music is lowered or Even Out Loudness is on, when they light up.
local MARKER_OFF = { background = { 255, 40, 42, 38 }, text = { 255, 110, 110, 105 } }
local MARKER_ON = { background = { 255, 78, 64, 30 }, text = { 255, 230, 196, 120 } }
-- The Lowered marker lights blue, so it stays apart from the gold Loudness marker beside it, also for red-green color blindness.
local MARKER_LOWERED = { background = { 255, 30, 52, 78 }, text = { 255, 140, 190, 235 } }

-- The Lowered marker's word, by why the music is lowered, and "Lowered" while nothing lowers it.
-- The marker is as wide as the longest word, so the row stays still as the word changes.
local LOWERED_WORDS = { idle = "Lowered", menu = "Menu", dialogue = "Dialogue", voice_chat = "Voice" }

-- The rows with a bar always show, so the overlay keeps its height, and are greyed out like the markers while nothing happens.
-- An idle row still says what state it is in, so it does not look as if it failed to draw.
local FADE_ROW = { label = DIM_COLOR, track = TRACK_COLOR, text = SOFT_COLOR }
local PROGRESS_ROW = { label = TITLE_COLOR, track = WAITING_TRACK_COLOR, text = TITLE_COLOR }
local IDLE_ROW = { label = MARKER_OFF.text, track = MARKER_OFF.background, text = MARKER_OFF.text }
local IDLE_TEXT = "none"
-- The Mission table's empty cells show this, dimmed and aligned like its column's values, so every empty cell looks alike.
local EMPTY_CELL = "–"

-- The colors of the Looks for row's names: one playing now, one with a folder of songs, one whose songs would not play, and one with none.
local LOOKS_FOR_COLORS = { playing = TEXT_COLOR, folder = SOFT_COLOR, faulty = { 255, 230, 110, 100 }, none = MARKER_OFF.text }

-- Each choice's tag: green for your songs, gold for the game's music, and red for silence.
local TAG_COLORS = {
	custom = { background = { 255, 47, 74, 42 }, text = { 255, 169, 217, 140 } },
	game = { background = { 255, 78, 64, 30 }, text = { 255, 230, 196, 120 } },
	silence = { background = { 255, 84, 36, 36 }, text = { 255, 235, 160, 160 } },
}

-- The game's horizontal gradient fades toward its left edge, so these uvs flip it to fade toward the right.
local FADE_RIGHT_UVS = { { 1, 0 }, { 0, 1 } }

local function text_pass(id, font_type, font_size, color, alignment)
	return {
		pass_type = "text",
		value_id = id,
		value = "",
		style_id = id,
		style = {
			font_type = font_type,
			font_size = font_size,
			drop_shadow = true,
			text_color = color,
			text_horizontal_alignment = alignment or "left",
			text_vertical_alignment = "center",
			horizontal_alignment = "left",
			vertical_alignment = "top",
			size = { 0, 0 },
			offset = { 0, 0, 3 },
		},
	}
end

local function rect_pass(id, color, layer)
	return {
		pass_type = "rect",
		style_id = id,
		style = {
			color = color,
			horizontal_alignment = "left",
			vertical_alignment = "top",
			size = { 0, 0 },
			offset = { 0, 0, layer },
		},
	}
end

local passes = {
	rect_pass("solid", { 0, BACKDROP_RGB[1], BACKDROP_RGB[2], BACKDROP_RGB[3] }, 0),
	{
		pass_type = "texture_uv",
		style_id = "fade",
		value = "content/ui/materials/gradients/gradient_horizontal",
		style = {
			color = { 0, BACKDROP_RGB[1], BACKDROP_RGB[2], BACKDROP_RGB[3] },
			horizontal_alignment = "left",
			vertical_alignment = "top",
			size = { 0, 0 },
			offset = { 0, 0, 0 },
			uvs = FADE_RIGHT_UVS,
		},
	},
	text_pass("title", "machine_medium", 12, TITLE_COLOR),
	text_pass("situation", "machine_medium", 22, TEXT_COLOR),
	rect_pass("tag_background", TAG_COLORS.custom.background, 1),
	text_pass("tag", "proxima_nova_bold", 12, TAG_COLORS.custom.text, "center"),
	-- The situation underneath is drawn like the situation playing, only smaller.
	text_pass("underneath_label", "proxima_nova_medium", 13, DIM_COLOR),
	text_pass("underneath", "machine_medium", 15, SOFT_COLOR),
	text_pass("underneath_none", "proxima_nova_medium", 13, MARKER_OFF.text),
	rect_pass("underneath_tag_background", TAG_COLORS.custom.background, 1),
	text_pass("underneath_tag", "proxima_nova_bold", 11, TAG_COLORS.custom.text, "center"),
	-- Folder names are paths, so they are drawn in the game's monospaced font, which sets them apart from the labels.
	-- They are a size smaller than the other rows' text, so more of them fits before a name is cut or the names wrap.
	text_pass("folder_label", "proxima_nova_medium", 13, DIM_COLOR),
	text_pass("folder", "mono_tide_medium", 11, SOFT_COLOR),
	text_pass("folder_none", "proxima_nova_medium", 13, MARKER_OFF.text),
	text_pass("looks_for_label", "proxima_nova_medium", 13, DIM_COLOR),
	text_pass("looks_for_none", "proxima_nova_medium", 13, MARKER_OFF.text),
	-- The sections are three at most, so two dividers set them apart.
	rect_pass("divider_1", TRACK_COLOR, 1),
	rect_pass("divider_2", TRACK_COLOR, 1),
	text_pass("song", "proxima_nova_bold", 15, TEXT_COLOR),
	rect_pass("progress_track", TRACK_COLOR, 1),
	rect_pass("progress", TEXT_COLOR, 2),
	text_pass("time", "proxima_nova_medium", 13, SOFT_COLOR),
	text_pass("level_label", "proxima_nova_medium", 13, DIM_COLOR),
	rect_pass("lowered_background", MARKER_OFF.background, 1),
	text_pass("lowered", "proxima_nova_bold", 11, MARKER_OFF.text, "center"),
	rect_pass("evening_background", MARKER_OFF.background, 1),
	text_pass("evening", "proxima_nova_bold", 11, MARKER_OFF.text, "center"),
	text_pass("loudness", "proxima_nova_medium", 13, SOFT_COLOR),
	text_pass("waiting_label", "proxima_nova_medium", 13, TITLE_COLOR),
	rect_pass("waiting_track", WAITING_TRACK_COLOR, 1),
	rect_pass("waiting_bar", TITLE_COLOR, 2),
	text_pass("waiting", "proxima_nova_medium", 13, TITLE_COLOR),
	text_pass("measuring_label", "proxima_nova_medium", 13, TITLE_COLOR),
	rect_pass("measuring_track", WAITING_TRACK_COLOR, 1),
	rect_pass("measuring_bar", TITLE_COLOR, 2),
	text_pass("measuring", "proxima_nova_medium", 13, TITLE_COLOR),
	text_pass("fade_in_label", "proxima_nova_medium", 13, DIM_COLOR),
	rect_pass("fade_in_track", TRACK_COLOR, 1),
	rect_pass("fade_in_bar", TEXT_COLOR, 2),
	text_pass("fade_in_level", "proxima_nova_medium", 13, SOFT_COLOR),
	text_pass("fade_in_seconds", "proxima_nova_medium", 13, SOFT_COLOR),
	text_pass("fade_out_label", "proxima_nova_medium", 13, DIM_COLOR),
	rect_pass("fade_out_track", TRACK_COLOR, 1),
	rect_pass("fade_out_bar", TEXT_COLOR, 2),
	text_pass("fade_out_level", "proxima_nova_medium", 13, SOFT_COLOR),
	text_pass("fade_out_seconds", "proxima_nova_medium", 13, SOFT_COLOR),
	-- The song fading out gets what room is left after the fade's numbers, so it is a size smaller, as the folder names are.
	text_pass("fade_out_song", "proxima_nova_medium", 11, SOFT_COLOR),
}
for index = 1, METER_SEGMENTS do
	passes[#passes + 1] = rect_pass("segment_" .. index, TRACK_COLOR, 1)
end
for line = 1, LOOKS_FOR_LINES do
	passes[#passes + 1] = text_pass("looks_for_" .. line, "mono_tide_medium", 11, SOFT_COLOR)
end
for _, column in ipairs(MISSION_COLUMNS) do
	passes[#passes + 1] = text_pass("mission_header_" .. column.id, "proxima_nova_medium", 11, MARKER_OFF.text, column.alignment)
end
for _, row in ipairs(MISSION_ROWS) do
	passes[#passes + 1] = text_pass(row .. "_label", "proxima_nova_medium", 13, DIM_COLOR)
	for _, column in ipairs(MISSION_COLUMNS) do
		passes[#passes + 1] = text_pass(row .. "_" .. column.id, "proxima_nova_medium", 13, SOFT_COLOR, column.alignment)
	end
end

local FONT_SIZES = {}
local FONT_NAMES = {} -- Style id -> the game's font it draws in, which init swaps for the mod's own font type.
local PASS_IDS = {}
for _, pass in ipairs(passes) do
	PASS_IDS[#PASS_IDS + 1] = pass.style_id
	if pass.pass_type == "text" then
		FONT_SIZES[pass.style_id] = pass.style.font_size
		FONT_NAMES[pass.style_id] = pass.style.font_type
	end
end

local definitions = {
	scenegraph_definition = {
		screen = UIWorkspaceSettings.screen,
		overlay = {
			parent = "screen",
			vertical_alignment = "top",
			horizontal_alignment = "left",
			size = AREA_SIZE,
			-- The backdrop touches the screen's top and left edges, as the on-screen messages' does, so the overlay grows away from the corner.
			position = { 0, 0, 1 },
		},
	},
	widget_definitions = {
		overlay = UIWidget.create_definition(passes, "overlay"),
	},
}

-- `DebugOverlay` is the loaded debug_overlay.lua, and `Fonts` the loaded fonts.lua. Returns the element class.
return function(DebugOverlay, Fonts)
	-- After a mod reload, class() hands back the class from the first load, and the methods below replace its old ones.
	local Element = class("ConstantElementMusicReplacerOverlay", "ConstantElementBase")

	function Element:init(parent, draw_layer, start_scale)
		Element.super.init(self, parent, draw_layer, start_scale, definitions)
		-- The game's font manager exists once an element is created, so the mod's font types are registered here.
		local style = self._widgets_by_name.overlay.style
		for id, font_name in pairs(FONT_NAMES) do
			style[id].font_type = Fonts.type(font_name)
		end
		self._refresh_in = 0
		self._meter_fill = 0
		self:set_layout(DebugOverlay.scale(), DebugOverlay.opacity())
	end

	-- `scale` sizes everything, the fonts included, and `opacity` is the backdrop's, as a share.
	function Element:set_layout(scale, opacity)
		local style = self._widgets_by_name.overlay.style
		self._scale = scale
		for id, size in pairs(FONT_SIZES) do
			style[id].font_size = size * scale
		end
		local alpha = math.floor(255 * math.max(0, math.min(1, opacity)) + 0.5)
		style.solid.color[1] = alpha
		style.fade.color[1] = alpha
		self._refresh_in = 0
	end

	function Element:_text_width(ui_renderer, id, text)
		local style = self._widgets_by_name.overlay.style[id]
		local width = UIRenderer.styled_text_size(ui_renderer, text, style, AREA_SIZE)
		return width + MEASURE_SLACK * self._scale
	end

	-- Places text at `x` on the row starting at `y`, centered on the row.
	function Element:_text(id, x, y, row_height, width)
		local style = self._widgets_by_name.overlay.style[id]
		style.offset[1] = x
		style.offset[2] = y
		style.size[1] = width or TEXT_ROOM * self._scale
		style.size[2] = row_height
	end

	-- Places a box `width` by `height` at `x`, centered on the row starting at `y`.
	function Element:_box(id, x, y, row_height, width, height)
		local style = self._widgets_by_name.overlay.style[id]
		style.offset[1] = x
		style.offset[2] = y + (row_height - height) / 2
		style.size[1] = width
		style.size[2] = height
	end

	-- The game's markup for `text` drawn in `color`, an { alpha, red, green, blue } color.
	local function colored(text, color)
		return string.format("{#color(%d,%d,%d)}%s{#reset()}", color[2], color[3], color[4], text)
	end

	-- `text` cut with "..." to fit `max_width` in the pass `id`, or whole when it fits.
	function Element:_fit(ui_renderer, id, text, max_width)
		return DebugOverlay.fit(text, function(candidate)
			return self:_text_width(ui_renderer, id, candidate) <= max_width
		end)
	end

	-- Breaks the Looks for row's names into lines about `max_width` wide, as markup that colors each name.
	-- The names are measured without their markup, which draws no characters of its own.
	function Element:_looks_for_lines(ui_renderer, names, max_width)
		local lines = {}
		local line_text, line_markup = "", ""
		for index, override in ipairs(names) do
			local separator = index < #names and ", " or ""
			local piece = override.name .. separator
			local markup = colored(override.name, LOOKS_FOR_COLORS[override.state] or SOFT_COLOR) .. colored(separator, DIM_COLOR)
			local too_wide = line_text ~= "" and self:_text_width(ui_renderer, "looks_for_1", line_text .. piece) > max_width
			if too_wide and #lines < LOOKS_FOR_LINES - 1 then
				lines[#lines + 1] = { text = line_text, markup = line_markup }
				line_text, line_markup = "", ""
			end
			line_text = line_text .. piece
			line_markup = line_markup .. markup
		end
		lines[#lines + 1] = { text = line_text, markup = line_markup }
		return lines
	end

	-- Fills in the view's text and stacks the rows the view shows.
	function Element:_lay_out(ui_renderer, view)
		local widget = self._widgets_by_name.overlay
		local content = widget.content
		local style = widget.style
		local s = self._scale
		local padding = PADDING * s
		local gap = GAP * s

		-- Every pass starts hidden, and each shown row places its own.
		for _, id in ipairs(PASS_IDS) do
			style[id].size[1] = 0
			style[id].size[2] = 0
		end

		content.title = view.title or ""
		content.situation = view.situation or ""
		content.tag = view.tag or ""
		content.folder_label = "Folder"
		content.folder = view.folder or ""
		content.underneath_label = "Underneath"
		content.underneath = view.underneath or ""
		content.underneath_tag = view.underneath_tag or ""
		content.looks_for_label = "Looks for"
		content.folder_none = IDLE_TEXT
		content.looks_for_none = IDLE_TEXT
		content.underneath_none = IDLE_TEXT
		for _, column in ipairs(MISSION_COLUMNS) do
			content["mission_header_" .. column.id] = column.header
		end
		local mission = view.mission or {}
		for index, id in ipairs(MISSION_ROWS) do
			local cells = mission[index] or {}
			content[id .. "_label"] = cells.label or ""
			for _, column in ipairs(MISSION_COLUMNS) do
				local cell = id .. "_" .. column.id
				content[cell] = cells[column.id] or EMPTY_CELL
				style[cell].text_color = cells[column.id] and SOFT_COLOR or MARKER_OFF.text
			end
		end
		content.song = view.song or view.idle or ""
		content.time = view.time or ""
		content.level_label = "Level"
		content.lowered = LOWERED_WORDS[view.lowered_reason] or LOWERED_WORDS.idle
		content.evening = "Loudness"
		content.loudness = view.loudness or ""
		content.waiting_label = "Waiting"
		content.waiting = view.waiting or ""
		content.measuring_label = "Measuring"
		content.measuring = view.measuring or ""
		content.fade_in_label = "Fade in"
		content.fade_in_level = view.fade_in_level or ""
		content.fade_in_seconds = view.fade_in_seconds or ""
		content.fade_out_label = "Fade out"
		content.fade_out_level = view.fade_out_level or ""
		content.fade_out_seconds = view.fade_out_seconds or ""
		content.fade_out_song = view.fade_out_song or ""
		-- The player's own names can be in any alphabet.
		Fonts.prepare(content.folder)
		Fonts.prepare(content.song)
		Fonts.prepare(content.fade_out_song)
		for _, override in ipairs(view.looks_for or {}) do
			Fonts.prepare(override.name)
		end

		local tag_colors = TAG_COLORS[view.kind] or TAG_COLORS.game
		style.tag_background.color = tag_colors.background
		style.tag.text_color = tag_colors.text
		style.song.text_color = view.song and TEXT_COLOR or DIM_COLOR
		local lowered_colors = view.lowered and MARKER_LOWERED or MARKER_OFF
		style.lowered_background.color = lowered_colors.background
		style.lowered.text_color = lowered_colors.text
		local underneath_colors = TAG_COLORS[view.underneath_kind] or TAG_COLORS.custom
		style.underneath_tag_background.color = underneath_colors.background
		style.underneath_tag.text_color = underneath_colors.text
		local evening_colors = view.evening_out and MARKER_ON or MARKER_OFF
		style.evening_background.color = evening_colors.background
		style.evening.text_color = evening_colors.text

		local label_width = LABEL_WIDTH * s
		local label_ids = { "folder_label", "underneath_label", "looks_for_label", "measuring_label" }
		for _, id in ipairs(MISSION_ROWS) do
			label_ids[#label_ids + 1] = id .. "_label"
		end
		for _, id in ipairs(label_ids) do
			label_width = math.max(label_width, self:_text_width(ui_renderer, id, content[id]) + LABEL_ROOM * s)
		end
		local meter_width = METER_SEGMENTS * (SEGMENT_WIDTH + SEGMENT_GAP) * s - SEGMENT_GAP * s
		local waiting_bar_width = WAITING_BAR_WIDTH * s
		local situation_width = self:_text_width(ui_renderer, "situation", content.situation)
		local tag_width = view.tag and self:_text_width(ui_renderer, "tag", content.tag) + 12 * s or 0
		local lowered_width = 0
		for _, word in pairs(LOWERED_WORDS) do
			lowered_width = math.max(lowered_width, self:_text_width(ui_renderer, "lowered", word))
		end
		lowered_width = lowered_width + 10 * s
		local evening_width = self:_text_width(ui_renderer, "evening", content.evening) + 10 * s
		local marker_gap = 4 * s

		-- The progress bar ends where the Loudness marker ends, and the time and the level share the column after both.
		local markers_end = label_width + meter_width + gap + lowered_width + marker_gap + evening_width
		local column_width = math.max(
			self:_text_width(ui_renderer, "time", LONGEST_TIME), self:_text_width(ui_renderer, "loudness", LONGEST_LOUDNESS))

		-- A fade's level and seconds sit in columns as wide as they get, and the song fading out follows them.
		local bar_text_x = label_width + waiting_bar_width + gap
		local fade_level_width = self:_text_width(ui_renderer, "fade_in_level", LONGEST_FADE_LEVEL)
		local fade_seconds_x = bar_text_x + fade_level_width + gap
		local fade_song_x = fade_seconds_x + self:_text_width(ui_renderer, "fade_in_seconds", LONGEST_FADE_SECONDS) + gap

		-- The overlay is WIDTH wide, unless a row whose layout is fixed needs more, so names never change it.
		local inner = math.max(
			WIDTH * s - 2 * padding,
			self:_text_width(ui_renderer, "title", content.title),
			situation_width + (view.tag and gap + tag_width or 0),
			markers_end + gap + column_width,
			fade_song_x - gap)
		local width = math.ceil(inner + 2 * padding)

		-- The time and the level's column sit at the right edge, and the progress bar and the meter stretch up to it.
		local stretch = inner - gap - column_width - markers_end
		meter_width = meter_width + stretch
		-- Each segment and gap is a whole number of pixels, or the gaps draw unevenly, so the meter can end a few pixels short of its room.
		local segment_gap = math.max(1, math.floor(SEGMENT_GAP * s + 0.5))
		local segment_width = math.floor((meter_width + segment_gap) / METER_SEGMENTS) - segment_gap
		markers_end = markers_end + stretch

		-- The player's names and the waiting changes are cut to the room their row has.
		content.folder = self:_fit(ui_renderer, "folder", content.folder, inner - label_width)
		content.song = self:_fit(ui_renderer, "song", content.song, inner)
		content.waiting = self:_fit(ui_renderer, "waiting", content.waiting, inner - bar_text_x)
		content.fade_out_song = self:_fit(ui_renderer, "fade_out_song", content.fade_out_song, inner - fade_song_x)

		local looks_for_lines = view.looks_for and self:_looks_for_lines(ui_renderer, view.looks_for, inner - label_width) or {}
		for line, looks_for in ipairs(looks_for_lines) do
			content["looks_for_" .. line] = looks_for.markup
		end
		local underneath_tag_width = view.underneath and self:_text_width(ui_renderer, "underneath_tag", content.underneath_tag) + 10 * s or 0
		local underneath_width = view.underneath and self:_text_width(ui_renderer, "underneath", content.underneath) or 0

		local x = padding
		local y = padding
		local function next_row(height)
			y = y + height + ROW_GAP * s
		end

		local row = 14 * s
		self:_text("title", x, y, row)
		next_row(row)

		-- Places a steady row's label, greyed out with "none" after it while the row does not apply.
		-- Returns whether it applies, so the caller places the row's own text.
		local function steady_row(id, applies)
			style[id .. "_label"].text_color = applies and DIM_COLOR or IDLE_ROW.label
			self:_text(id .. "_label", x, y, row)
			if not applies then
				self:_text(id .. "_none", x + label_width, y, row)
				next_row(row)
			end
			return applies
		end

		-- Places a row's label and bar, greyed out with an empty bar while `share` is nil.
		-- Returns the row's colors, for the text after the bar.
		local function bar_row(id, colors, share)
			colors = share and colors or IDLE_ROW
			style[id .. "_label"].text_color = colors.label
			style[id .. "_track"].color = colors.track
			self:_text(id .. "_label", x, y, row)
			self:_box(id .. "_track", x + label_width, y, row, waiting_bar_width, 3 * s)
			self:_box(id .. "_bar", x + label_width, y, row, math.floor(waiting_bar_width * (share or 0) + 0.5), 3 * s)
			return colors
		end

		-- Places a bar row whose text follows its bar, such as Waiting.
		local function progress_row(id, idle_text)
			if not view[id] then
				content[id] = idle_text
			end
			local colors = bar_row(id, PROGRESS_ROW, view[id .. "_share"])
			style[id].text_color = colors.text
			self:_text(id, x + bar_text_x, y, row)
			next_row(row)
		end

		-- Before the starting overlay has a situation, the situation row says so on its own.
		if not view.tag then
			row = 26 * s
			self:_text("situation", x, y, row)
			next_row(row)
		end

		-- Each section the Show settings turn on follows a divider, except the first one shown, so no divider sets apart nothing.
		local sections = view.tag and DebugOverlay.sections() or {}
		local is_first_section = true
		local dividers = 0
		local function begin_section()
			if is_first_section then
				is_first_section = false
				return
			end
			dividers = dividers + 1
			y = y + DIVIDER_ROOM * s
			self:_box("divider_" .. dividers, x, y, 1 * s, inner, math.max(1, math.floor(s + 0.5)))
			y = y + 1 * s + DIVIDER_ROOM * s
		end

		-- The situation's own rows: its name, where it plays from, what it looks for, what it plays over, and what it waits for.
		-- They show whenever a situation does, greyed out with "none" while they do not apply, so the section keeps its height.
		if sections.situation then
			begin_section()
			row = 26 * s
			self:_text("situation", x, y, row)
			local tag_x = x + situation_width + gap
			self:_box("tag_background", tag_x, y, row, tag_width, 20 * s)
			self:_text("tag", tag_x, y, row, tag_width)
			next_row(row)

			row = 16 * s
			if steady_row("folder", view.folder ~= nil) then
				self:_text("folder", x + label_width, y, row)
				next_row(row)
			end

			if steady_row("looks_for", view.looks_for ~= nil) then
				for line = 1, #looks_for_lines do
					self:_text("looks_for_" .. line, x + label_width, y, row)
					next_row(row)
				end
			end

			if steady_row("underneath", view.underneath ~= nil) then
				self:_text("underneath", x + label_width, y, row)
				local underneath_tag_x = x + label_width + underneath_width + gap
				self:_box("underneath_tag_background", underneath_tag_x, y, row, underneath_tag_width, 15 * s)
				self:_text("underneath_tag", underneath_tag_x, y, row, underneath_tag_width)
				next_row(row)
			end

			progress_row("waiting", IDLE_TEXT)
		end

		-- The song's rows: its name, how far it has played, the meter, the fades, and the loudness measuring.
		if sections.song then
			begin_section()
			row = 18 * s
			self:_text("song", x, y, row)
			next_row(row)

			row = 16 * s
			if view.progress then
				self:_box("progress_track", x, y, row, markers_end, 4 * s)
				self:_box("progress", x, y, row, math.floor(markers_end * view.progress + 0.5), 4 * s)
				self:_text("time", x + markers_end + gap, y, row)
				next_row(row)
			end

			-- The meter only measures your songs, so its row is left out while none plays.
			if view.song then
				self:_text("level_label", x, y, row)
				for index = 1, METER_SEGMENTS do
					local segment_x = math.floor(x + label_width) + (index - 1) * (segment_width + segment_gap)
					self:_box("segment_" .. index, segment_x, y, row, segment_width, SEGMENT_HEIGHT * s)
				end
				local lowered_x = x + label_width + meter_width + gap
				self:_box("lowered_background", lowered_x, y, row, lowered_width, 15 * s)
				self:_text("lowered", lowered_x, y, row, lowered_width)
				local evening_x = lowered_x + lowered_width + marker_gap
				self:_box("evening_background", evening_x, y, row, evening_width, 15 * s)
				self:_text("evening", evening_x, y, row, evening_width)
				self:_text("loudness", x + markers_end + gap, y, row)
				next_row(row)
			end

			-- The fades sit under the meter they move, and always show, as the markers keep the meter's row steady.
			for _, id in ipairs({ "fade_in", "fade_out" }) do
				local share = view[id .. "_share"]
				local colors = bar_row(id, FADE_ROW, share)
				style[id .. "_seconds"].text_color = colors.text
				if share then
					self:_text(id .. "_level", x + bar_text_x, y, row)
					self:_text(id .. "_seconds", x + fade_seconds_x, y, row)
					if id == "fade_out" then
						self:_text("fade_out_song", x + fade_song_x, y, row)
					end
				else
					-- The idle word starts right after the bar, as the other rows' text does.
					content[id .. "_seconds"] = IDLE_TEXT
					self:_text(id .. "_seconds", x + bar_text_x, y, row)
				end
				next_row(row)
			end

			-- Even Out Loudness turned off measures nothing, which is not the same as having nothing left to measure.
			progress_row("measuring", view.evening_out and "all measured" or "off")
		end

		-- The mission's rows: the game's signals that Combat and the hordes follow, as a table under a header that names its columns.
		if sections.mission then
			begin_section()
			local columns = {}
			local column_x = x + label_width
			for _, column in ipairs(MISSION_COLUMNS) do
				local cell_width = math.max(
					self:_text_width(ui_renderer, "mission_header_" .. column.id, column.header),
					self:_text_width(ui_renderer, MISSION_ROWS[1] .. "_" .. column.id, column.longest))
				columns[column.id] = { x = column_x, width = cell_width }
				column_x = column_x + cell_width + COLUMN_GAP * s
			end

			row = 14 * s
			for _, column in ipairs(MISSION_COLUMNS) do
				local place = columns[column.id]
				self:_text("mission_header_" .. column.id, place.x, y, row, place.width)
			end
			next_row(row)

			row = 16 * s
			for index, id in ipairs(MISSION_ROWS) do
				local cells = mission[index] or {}
				local applies = false
				for _, column in ipairs(MISSION_COLUMNS) do
					applies = applies or cells[column.id] ~= nil
				end
				-- A row that does not apply greys its label, and its cells show the empty cell's dash like any other empty cell.
				style[id .. "_label"].text_color = applies and DIM_COLOR or IDLE_ROW.label
				self:_text(id .. "_label", x, y, row)
				for _, column in ipairs(MISSION_COLUMNS) do
					local place = columns[column.id]
					self:_text(id .. "_" .. column.id, place.x, y, row, place.width)
				end
				next_row(row)
			end
		end

		-- The last row added a gap below itself, which the padding replaces.
		local height = math.ceil(y - ROW_GAP * s + padding)
		self:_box("solid", 0, 0, height, width, height)
		self:_box("fade", width, 0, height, FADE_WIDTH * s, height)
	end

	-- Lights the meter's segments, falling back slowly after a peak.
	function Element:_update_meter(dt)
		local level = DebugOverlay.meter()
		local fill = 0
		if level > 0 then
			fill = math.max(0, math.min(1, 1 + 20 * math.log10(level) / METER_RANGE_DB))
		end
		self._meter_fill = math.max(fill, self._meter_fill - METER_FALL_PER_SECOND * dt)

		local style = self._widgets_by_name.overlay.style
		local lit = math.floor(self._meter_fill * METER_SEGMENTS + 0.5)
		for index = 1, METER_SEGMENTS do
			local color = TRACK_COLOR
			if index <= lit then
				color = index > METER_SEGMENTS - METER_HOT_SEGMENTS and METER_HOT_COLOR or METER_ON_COLOR
			end
			style["segment_" .. index].color = color
		end
	end

	function Element:update(dt, t, ui_renderer, render_settings, input_service)
		self._refresh_in = self._refresh_in - dt
		if self._refresh_in <= 0 then
			local view = DebugOverlay.current_view()
			self._refresh_in = (view.fade_in_level or view.fade_out_level) and FADE_REFRESH_SECONDS or REFRESH_SECONDS
			-- This runs inside the game's own UI update, so a failure here only leaves the overlay as it was.
			local ok, err = pcall(self._lay_out, self, ui_renderer, view)
			if not ok then
				DebugOverlay.report_draw_failure(err)
			end
		end

		local ok, err = pcall(self._update_meter, self, dt)
		if not ok then
			DebugOverlay.report_draw_failure(err)
		end

		Element.super.update(self, dt, t, ui_renderer, render_settings, input_service)
	end

	return Element
end
