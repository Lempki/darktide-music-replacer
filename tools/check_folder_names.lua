-- Checks docs/override-folders.md against a folder-names.txt that the mod wrote, to run after a game update.
-- It names every folder name the page lacks, and every one on the page that the game no longer has, and changes nothing.
-- Run it from anywhere as `luajit tools/check_folder_names.lua <folder-names.txt> [<game source>]`.
-- The game source is a folder with the game's Lua code. With it, the menus that other mods add to the list are left out of the check.
-- It exits non-zero when it finds a difference.

local list_path, game_source = arg[1], arg[2]
if not list_path then
	io.stderr:write("usage: luajit tools/check_folder_names.lua <folder-names.txt> [<game source>]\n")
	os.exit(2)
end

local ROOT = arg[0]:gsub("[^/\\]+$", "") .. "../"
local PAGE = "docs/override-folders.md"
local CONTEXTS = "scripts/mods/MusicReplacer/modules/situations/contexts.lua"
-- The game source's files that name its menus: each view, and the music state that several views share, such as credit_store_menu.
local MENU_SOURCES = { "scripts/ui/views/views.lua", "scripts/settings/wwise_game_sync/wwise_game_sync_settings.lua" }

-- The heading on the page that covers each section of the list.
local PAGE_HEADINGS = {
	["Game modes"] = "### Names for a mission",
	["Missions"] = "## Missions",
	["Circumstances"] = "### Shared names",
	["Live events"] = "### Live events",
	["Havoc conditions"] = "### Havoc",
	["Bosses"] = "### Bosses",
	["Event kinds"] = "## Event kinds",
	["Mortis Trials"] = "### Names for a moment",
	["Expeditions"] = "### Names for a moment",
	["Other moments"] = "### Names for a moment",
	["Cutscenes"] = "## Cutscenes",
	["Menus"] = "## Menus",
}

-- The section with too many names for the page, which only points to it.
local SECTION_NOT_ON_PAGE = "Other circumstances"

-- The names the page leaves out on purpose, by section.
local LEFT_OUT = {
	-- No code of the game picks these, and the game has no finished name for any of them.
	["Circumstances"] = { "more_hordes_01", "more_monsters_01", "more_specials_01", "more_witches_01", "noir_01" },
	-- Only objectives that every mission shares have these, and no mission has one of its own.
	["Event kinds"] = { "kill_mission", "last_stand", "purge_mission" },
	-- The game plays a video on the first visit instead, which has no name of its own.
	["Cutscenes"] = { "hub_location_intro_barber", "hub_location_intro_mission_board", "hub_location_intro_training_grounds" },
}

-- Words in backticks on the page that name no folder of a situation or a moment.
local OTHER_NAMES = { _view = true, audio = true, silence = true, vanilla = true }

local function read_file(path)
	local file, err = io.open(path, "rb")
	if not file then
		io.stderr:write(tostring(err), "\n")
		os.exit(2)
	end
	local text = file:read("*a")
	file:close()
	return (text:gsub("\r\n", "\n"))
end

local function sorted_keys(set)
	local keys = {}
	for key in pairs(set) do
		keys[#keys + 1] = key
	end
	table.sort(keys)
	return keys
end

-- ###########################################################################
-- The list
-- ###########################################################################

-- The list's sections in order, each { title, names }, with `names` as a set.
-- A section with headings has its rows set in by four spaces, and only the headings under Menus are folder names too.
local function read_list(text)
	local sections = {}
	local previous_line = nil
	for line in text:gmatch("[^\n]+") do
		local section = sections[#sections]
		if line:find("^=+$") then
			sections[#sections + 1] = { title = previous_line, rows = {}, has_headings = false, names = {} }
		elseif section then
			local indent, name = line:match("^( +)([%w_]+)")
			if name then
				section.rows[#section.rows + 1] = { indent = #indent, name = name }
				section.has_headings = section.has_headings or #indent == 4
			end
		end
		previous_line = line
	end

	for _, section in ipairs(sections) do
		for _, row in ipairs(section.rows) do
			local is_menu_kind = section.title == "Menus" and row.indent == 2
			if row.indent == (section.has_headings and 4 or 2) or is_menu_kind then
				section.names[row.name] = true
			end
		end
	end
	return sections
end

-- ###########################################################################
-- The page
-- ###########################################################################

-- The part of the page under `heading`, up to the next heading of the same level or a higher one, or nil when it has none.
local function page_part(page, heading)
	local _, heading_end = page:find("\n" .. heading .. "\n", 1, true)
	if not heading_end then
		return nil
	end

	local level = #heading:match("^#+")
	local position = heading_end
	while true do
		local start, _, marks = page:find("\n(#+) ", position)
		if not start then
			return page:sub(heading_end)
		end
		if #marks <= level then
			return page:sub(heading_end, start)
		end
		position = start + 1
	end
end

-- Calls `found(name)` for each name of a range such as `operation_stage_1` to `operation_stage_4`, its ends included.
local function each_in_ranges(text, found)
	for first, last in text:gmatch("`([%w_]+)` to `([%w_]+)`") do
		local prefix, first_digits = first:match("^(.-)(%d+)$")
		local last_prefix, last_digits = last:match("^(.-)(%d+)$")
		if prefix and prefix == last_prefix then
			for number = tonumber(first_digits), tonumber(last_digits) do
				found(prefix .. string.format("%0" .. #first_digits .. "d", number))
			end
		end
	end
end

-- The names that stand alone in backticks in `text`, those inside a range included, as a set.
local function names_in(text)
	local names = {}
	for name in text:gmatch("`([%w_]+)`") do
		names[name] = true
	end
	each_in_ranges(text, function(name) names[name] = true end)
	return names
end

-- Every name in backticks on the page, those inside a path such as `boss\chaos_spawn+havoc\` included, as a set.
local function all_names_in(page)
	local names = names_in(page)
	for path in page:gmatch("`([%w_+]+\\[%w_+\\]*)`") do
		for name in path:gmatch("[%w_]+") do
			names[name] = true
		end
	end
	return names
end

-- ###########################################################################
-- The check
-- ###########################################################################

local difference_count = 0
local function report(...)
	difference_count = difference_count + 1
	print(string.format(...))
end

local page = read_file(ROOT .. PAGE)
local sections = read_list(read_file(list_path))
local game_menus = nil
if game_source then
	game_menus = ""
	for _, path in ipairs(MENU_SOURCES) do
		game_menus = game_menus .. read_file(game_source .. "/" .. path) .. "\n"
	end
end

local section_by_title = {}
local listed = {}
local other_mods_menus = {}
for _, section in ipairs(sections) do
	section_by_title[section.title] = section
	if not PAGE_HEADINGS[section.title] and section.title ~= SECTION_NOT_ON_PAGE then
		report("%s: the list has this section, and this script does not know it", section.title)
	end
	for name in pairs(section.names) do
		listed[name] = true
	end
end

local function report_missing_section(title)
	report("%s: the list lacks this section, and diagnostic.log says why", title)
end

if not section_by_title[SECTION_NOT_ON_PAGE] then
	report_missing_section(SECTION_NOT_ON_PAGE)
end

for _, title in ipairs(sorted_keys(PAGE_HEADINGS)) do
	local section = section_by_title[title]
	local part = page_part(page, PAGE_HEADINGS[title])
	if not section then
		report_missing_section(title)
	elseif not part then
		report("%s: the page has no heading \"%s\"", title, PAGE_HEADINGS[title])
	else
		local on_page = names_in(part)
		local is_left_out = {}
		for _, name in ipairs(LEFT_OUT[title] or {}) do
			is_left_out[name] = true
			if not section.names[name] then
				report("%s: the game no longer has %s, which this script leaves out", title, name)
			end
		end

		for _, name in ipairs(sorted_keys(section.names)) do
			local is_other_mods = game_menus and title == "Menus" and not game_menus:find("%f[%w_]" .. name .. "%f[^%w_]")
			if is_other_mods then
				other_mods_menus[#other_mods_menus + 1] = name
			elseif not (on_page[name] or is_left_out[name]) then
				report("%s: the page lacks %s", title, name)
			end
		end
	end
end

local is_situation = {}
for _, context in ipairs(dofile(ROOT .. CONTEXTS).list) do
	is_situation[context.id] = true
end
for _, name in ipairs(sorted_keys(all_names_in(page))) do
	if not (listed[name] or is_situation[name] or OTHER_NAMES[name]) then
		report("The page has %s, and the list does not", name)
	end
end

-- A menu that is newer than the game source lands here too, so the names are shown.
if #other_mods_menus > 0 then
	print("Left out, since the game source has no such menu: " .. table.concat(other_mods_menus, ", "))
end
if difference_count == 0 then
	print(PAGE .. " matches the list.")
end
os.exit(difference_count == 0 and 0 or 1)
