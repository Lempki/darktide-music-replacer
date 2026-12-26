-- Shows what the mod is doing in the top left corner of the screen: the situation, the song and how loud it plays, and the mission.
-- It is a debug aid behind the Debug Overlay setting, so it is off by default.
--
-- The text is drawn by an element in the game's constant UI, which constant_element_slot.lua keeps there.

local ConstantElementSlot = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/constant_element_slot")

local DebugOverlay = {}

-- Above most constant elements, such as the subtitles, so the text stays readable.
local DRAW_LAYER = 900

local slot = ConstantElementSlot.new("ConstantElementMusicReplacerOverlay", DRAW_LAYER, { use_hud_scale = true })

local snapshot_fn = function() return nil end
local meter_fn = function() return 0 end
local create_element = nil
local on_unavailable = nil -- Called once when the element cannot be added.
local log = function() end
local enabled = false
local scale = 1 -- The Overlay Size setting, as a factor.
local opacity = 0.7 -- The Backdrop Opacity setting, as a share.
-- The sections the Show settings turn on, by name. Each keeps its own setting, so turning the overlay off and on again keeps them.
local sections = { situation = true, song = true, mission = false }

local function minutes(seconds)
	seconds = math.max(0, math.floor(seconds or 0))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- The song's length, with a "~" while it is only an estimate, or "?" while it is not known.
local function length_words(snapshot)
	if not snapshot.duration then
		return "?"
	end
	return (snapshot.duration_is_real and "" or "~") .. minutes(snapshot.duration)
end

local function decibels(level)
	return level > 0 and 20 * math.log10(level) or -math.huge
end

local function percent(share)
	return math.floor(share * 100 + 0.5)
end

-- `text` itself when `fits(text)`, else its longest start that fits with "..." after it.
-- The overlay keeps its width, so the element cuts a long name to the room it has, as it measures it.
-- It cuts between characters, since a name in another script uses several bytes per character and half a character garbles the text.
function DebugOverlay.fit(text, fits)
	if fits(text) then
		return text
	end

	-- The byte each character starts after, so text:sub(1, starts[count]) holds the characters before the count-th one.
	-- Each UTF-8 character starts with a byte outside 0x80 to 0xBF.
	local starts = {}
	for index = 1, #text do
		local byte = text:byte(index)
		if byte < 0x80 or byte >= 0xC0 then
			starts[#starts + 1] = index - 1
		end
	end

	local best = "..."
	local low, high = 2, #starts
	while low <= high do
		local middle = math.floor((low + high) / 2)
		local candidate = text:sub(1, starts[middle]) .. "..."
		if fits(candidate) then
			best = candidate
			low = middle + 1
		else
			high = middle - 1
		end
	end
	return best
end

-- File and folder names are the player's own text, and "{#" starts a tag in the game's markup, so it is broken up.
local function plain(text)
	return (text:gsub("{#", "{ #"))
end

-- What the overlay names a moment that resolves no situation, by the reason context.lua gives.
local IDLE_NAMES = { unknown_state = "Unknown Music State" }

-- The choice a status names, which colors its tag: "custom", "silence", or "game" for every reason the game's music plays.
local function kind_of(status)
	status = tostring(status)
	if status:find("^Custom") then
		return "custom"
	elseif status:find("^Silence") then
		return "silence"
	end
	return "game"
end

-- The song's own level while Even Out Loudness is on, or nil.
-- A song not measured when its level was set plays at its own level, and +0.0 dB would read as measured, so it says so instead.
local function song_loudness(snapshot)
	if not (snapshot.evening_out and snapshot.song) then
		return nil
	end
	if snapshot.song_measured == false then
		return "not measured"
	end
	return string.format("%+.1f dB", decibels(snapshot.song_level or 1))
end

-- How far Lowered Volume lowers the music, while the fade is under way or done, and the song's own level while Even Out Loudness is on.
-- The settings that stay the same are left out, so the line only speaks when something changes what you hear.
local function level_words(snapshot)
	local words = {}
	local lowered_level = snapshot.lowered_level or 1
	if lowered_level < 1 then
		if percent(lowered_level) == percent(snapshot.lowered_volume or 1) then
			words[#words + 1] = "lowered"
		else
			words[#words + 1] = string.format("lowered %d%%", percent(lowered_level))
		end
	end
	local loudness = song_loudness(snapshot)
	if loudness then
		words[#words + 1] = loudness
	end
	return table.concat(words, ", ")
end

-- The Mission table's rows after the enemies within Combat Distance: each kind of group that hordes.lua tells apart, in a steady order.
-- A group whose sound the mod does not know has no row, and diagnostic.log names its sound.
local GROUP_ROWS = {
	{ kind = "horde", label = "Horde" },
	{ kind = "event_horde", label = "Event horde" },
	{ kind = "patrol", label = "Patrol" },
	{ kind = "hounds", label = "Hound pack" },
}

-- The table row each kind of horde horn belongs to: an ordinary horde's warning and arrival, and the horn of an event's horde.
local HORN_ROWS = { warning = "horde", arrival = "horde", event = "event_horde" }

-- An enemy closer than a meter would round to 0 m, which reads as if it stood inside the player.
local function meters(distance)
	if distance < 1 then
		return "<1 m"
	end
	return string.format("%d m", math.floor(distance + 0.5))
end

-- The tag text of each choice the situation under Menu can be set to, by the source_ settings' values.
local SOURCE_TAGS = { custom = "Custom", game = "Vanilla", silence = "Silence" }

-- What the overlay shows for a snapshot from MusicReplacer.lua, as plain fields for the element to draw.
-- A field of the view is only set when it is shown, and idle says what plays while no song of yours does.
-- The Lowered marker lights while anything lowers the music, its fades included, so it says why the meter reads lower.
-- While lit, it names the reason: "menu", "dialogue", or "voice_chat".
function DebugOverlay.view(snapshot)
	local view = { title = "Music Replacer" }

	if not snapshot then
		view.situation = "Starting"
		return view
	end

	if snapshot.turned_off then
		view.situation = "Turned off"
		return view
	end

	-- DMF marks a string it has no text for as "<id>", so the context's own name stands in.
	local situation = snapshot.situation
	if not situation or situation:find("^<") then
		situation = snapshot.context
	end
	view.situation = situation or IDLE_NAMES[snapshot.idle] or "No situation"
	view.tag = tostring(snapshot.status)
	view.kind = kind_of(snapshot.status)
	-- A skipped situation that is going on is why this one plays, so the tag names it, as it names why the game's music plays.
	if snapshot.skipped and #snapshot.skipped > 0 then
		view.tag = view.tag .. ", " .. table.concat(snapshot.skipped, " and ") .. " skipped"
	end

	-- Menu plays over another situation, which names one of its override folders, so it gets a row of its own.
	if snapshot.underneath then
		view.underneath = snapshot.underneath
		view.underneath_tag = SOURCE_TAGS[snapshot.underneath_source] or SOURCE_TAGS.custom
		view.underneath_kind = kind_of(view.underneath_tag)
	end

	if snapshot.context and snapshot.folder then
		view.folder = plain(snapshot.folder)
	end

	-- The Mission table starts with the enemies Combat counts, so a player can judge Combat Enemies and Combat Distance against a fight.
	-- Then come each kind of group after the team and the horn of its horde, so a player can see what the game sends for a horde.
	-- Each row has its label and its cells, enemies, nearest, after_you, and horn, each nil while it is empty.
	-- A row with no cells does not apply, and the overlay greys it out.
	local near_row = { label = snapshot.combat_meters and string.format("Within %d m", snapshot.combat_meters) or "Near you" }
	local enemies_near = snapshot.enemies_near
	if enemies_near then
		near_row.enemies = tostring(enemies_near.count)
		near_row.nearest = enemies_near.nearest and meters(enemies_near.nearest) or nil
		near_row.after_you = tostring(enemies_near.after_you)
	end
	view.mission = { near_row }

	local rows_by_kind = {}
	for _, group_row in ipairs(GROUP_ROWS) do
		local row = { label = group_row.label }
		rows_by_kind[group_row.kind] = row
		view.mission[#view.mission + 1] = row
	end
	for _, group in ipairs(snapshot.hordes_near or {}) do
		local row = rows_by_kind[group.kind]
		if row then
			row.enemies = tostring(group.count)
			row.nearest = meters(group.nearest)
			row.after_you = tostring(group.after_you)
		end
	end
	if snapshot.horn then
		local row = rows_by_kind[HORN_ROWS[snapshot.horn.kind]]
		if row then
			row.horn = string.format("%s, %.0fs ago", snapshot.horn.kind, snapshot.horn.seconds_ago)
		end
	end

	-- The override names the context looks for, best first, so a player can see which folder to make.
	-- Each keeps whether it plays now, has a folder, or has none, which the element colors.
	if snapshot.context and snapshot.overrides then
		view.looks_for = {}
		for index, override in ipairs(snapshot.overrides) do
			view.looks_for[index] = { name = plain(override.name), state = override.state }
		end
	end

	-- Holds and changes that are still settling explain why the music has not changed yet.
	local timing = {}
	local share = nil
	if snapshot.hold then
		timing[#timing + 1] = string.format("%s hold %.1fs", snapshot.hold, snapshot.hold_seconds or 0)
		share = (snapshot.hold_length or 0) > 0 and (snapshot.hold_seconds or 0) / snapshot.hold_length or nil
	end
	if snapshot.pending then
		timing[#timing + 1] = string.format("%s in %.1fs", snapshot.pending, snapshot.pending_seconds or 0)
		if not share and (snapshot.pending_length or 0) > 0 then
			share = (snapshot.pending_seconds or 0) / snapshot.pending_length
		end
	end
	-- Let Songs Finish holds a change back until the song ends, so the bar shows how much of the song is left.
	if snapshot.after_song then
		timing[#timing + 1] = string.format("%s after this song", snapshot.after_song)
		if not share and (snapshot.duration or 0) > 0 then
			share = 1 - (snapshot.position or 0) / snapshot.duration
		end
	end
	if #timing > 0 then
		view.waiting = table.concat(timing, ", ")
		view.waiting_share = share and math.max(0, math.min(1, share)) or 1
	end

	-- Even Out Loudness measures songs whatever plays, so this row shows with or without a song.
	if snapshot.measuring_done and snapshot.measuring_total then
		view.measuring = string.format("%d / %d", snapshot.measuring_done, snapshot.measuring_total)
		local measuring_share = snapshot.measuring_total > 0 and snapshot.measuring_done / snapshot.measuring_total or 0
		view.measuring_share = math.max(0, math.min(1, measuring_share))
	end

	if not snapshot.song then
		view.idle = (snapshot.paused or view.kind == "silence") and "Nothing plays" or view.kind == "game" and "The game's music plays" or "No song playing"
	else
		view.song = plain(snapshot.song)
		view.time = minutes(snapshot.position) .. " / " .. length_words(snapshot)
		if snapshot.duration and snapshot.duration > 0 then
			view.progress = math.max(0, math.min(1, (snapshot.position or 0) / snapshot.duration))
		end
	end

	-- The fades under way, each by its level and seconds left, so a crossfade shows both of its songs.
	-- The song fading in is the one the song row names, so only the song fading out is named.
	-- The level and the seconds are separate, so the overlay can give each a column that keeps its width as they count.
	if snapshot.fade_in then
		view.fade_in_level = string.format("%d%%", percent(snapshot.fade_in.level))
		view.fade_in_seconds = string.format("%.1fs left", snapshot.fade_in.seconds_left)
		view.fade_in_share = math.max(0, math.min(1, snapshot.fade_in.level))
	end
	if snapshot.fade_out then
		local fade_out = snapshot.fade_out
		local song = plain(fade_out.song)
		if (fade_out.more or 0) > 0 then
			song = song .. string.format(" (+%d more)", fade_out.more)
		end
		view.fade_out_level = string.format("%d%%", percent(fade_out.level))
		view.fade_out_seconds = string.format("%.1fs left", fade_out.seconds_left)
		view.fade_out_song = song
		view.fade_out_share = math.max(0, math.min(1, fade_out.level))
	end

	view.level = level_words(snapshot)
	view.lowered = (snapshot.lowered_level or 1) < 1
	view.lowered_reason = view.lowered and snapshot.lowered_reason or nil
	view.evening_out = snapshot.evening_out == true
	view.loudness = song_loudness(snapshot)

	return view
end

-- The overlay as plain text, one row per line, for the log and the specs.
-- The rows the overlay greys out while they have nothing to show are left out here.
function DebugOverlay.text(snapshot)
	local view = DebugOverlay.view(snapshot)
	if not view.tag then
		return view.title .. ": " .. view.situation:lower()
	end

	local rows = { view.situation .. " (" .. view.tag .. ")" }
	if view.folder then
		rows[#rows + 1] = "Folder: " .. view.folder
	end
	if view.looks_for then
		local names = {}
		for _, override in ipairs(view.looks_for) do
			local marks = { playing = " [playing]", none = " [no folder]" }
			names[#names + 1] = override.name .. (marks[override.state] or "")
		end
		rows[#rows + 1] = "Looks for: " .. table.concat(names, ", ")
	end
	if view.underneath then
		rows[#rows + 1] = "Underneath: " .. view.underneath .. " (" .. view.underneath_tag .. ")"
	end
	for _, row in ipairs(view.mission) do
		local cells = {}
		if row.enemies then
			cells[#cells + 1] = row.enemies .. " enemies"
		end
		if row.nearest then
			cells[#cells + 1] = "nearest " .. row.nearest
		end
		if row.after_you then
			cells[#cells + 1] = row.after_you .. " after you"
		end
		if row.horn then
			cells[#cells + 1] = "horn " .. row.horn
		end
		if #cells > 0 then
			rows[#rows + 1] = row.label .. ": " .. table.concat(cells, ", ")
		end
	end
	if view.waiting then
		rows[#rows + 1] = "Waiting: " .. view.waiting
	end
	if view.measuring then
		rows[#rows + 1] = "Measuring: " .. view.measuring
	end
	rows[#rows + 1] = "Song: " .. (view.song and (view.song .. "  " .. view.time) or "none")
	if view.level ~= "" then
		rows[#rows + 1] = "Level: " .. view.level
	end
	if view.fade_in_level then
		rows[#rows + 1] = "Fade in: " .. view.fade_in_level .. ", " .. view.fade_in_seconds
	end
	if view.fade_out_level then
		rows[#rows + 1] = "Fade out: " .. view.fade_out_level .. ", " .. view.fade_out_seconds .. ", " .. view.fade_out_song
	end
	return table.concat(rows, "\n")
end

-- The current view, for the element to draw. A failure shows as the situation, so the overlay still says something.
function DebugOverlay.current_view()
	local ok, view = pcall(DebugOverlay.view, snapshot_fn())
	return ok and view or { title = "Music Replacer", situation = "error: " .. tostring(view) }
end

-- How loud the music sounds now, as a share of full scale, for the meter. Cheap enough to read every frame.
function DebugOverlay.meter()
	local ok, level = pcall(meter_fn)
	return ok and tonumber(level) or 0
end

function DebugOverlay.opacity()
	return opacity
end

function DebugOverlay.scale()
	return scale
end

-- The sections shown, as { situation, song, mission }, each true while shown.
function DebugOverlay.sections()
	return sections
end

-- Shows or hides each section, by the Show settings, as { situation, song, mission }.
function DebugOverlay.set_sections(shown)
	sections = { situation = shown.situation == true, song = shown.song == true, mission = shown.mission == true }
end

-- `options.snapshot()` returns the state to show, and `options.meter()` how loud the music sounds now.
-- `options.create_element(constant_elements, draw_layer)` makes the element.
-- `options.on_unavailable()`, if given, is called once when the element cannot be added to the game's constant UI.
function DebugOverlay.init(logger, options)
	log = logger or log
	snapshot_fn = options.snapshot or snapshot_fn
	meter_fn = options.meter or meter_fn
	create_element = options.create_element
	on_unavailable = options.on_unavailable
end

-- Call every update. Adds the element once the game's UI exists, and adds it again if the UI was rebuilt.
function DebugOverlay.update()
	if not enabled or not create_element then
		return
	end

	local err = slot:update(create_element)
	if err then
		log("[overlay] could not be shown: " .. err)
		if on_unavailable then
			on_unavailable()
		end
	end
end

local reported_draw_failures = {} -- error text -> true.

-- The element calls this when drawing fails. A failure repeats every frame, so each one is logged once.
function DebugOverlay.report_draw_failure(err)
	local text = tostring(err)
	if reported_draw_failures[text] then
		return
	end
	reported_draw_failures[text] = true
	log("[overlay] drawing failed: " .. text)
end

-- Turns the overlay on or off, sizes it by `new_scale`, and sets its backdrop's opacity to `new_opacity`, both as factors.
function DebugOverlay.set_enabled(on, new_scale, new_opacity)
	enabled = on == true
	scale = new_scale or scale
	opacity = new_opacity or opacity

	if not enabled then
		slot:remove()
		return
	end

	local element = slot:element()
	if element and element.set_layout then
		element:set_layout(scale, opacity)
	end

	DebugOverlay.update()
end

-- Call from the main mod file's mod.on_unload.
function DebugOverlay.shutdown()
	slot:remove()
end

return DebugOverlay
