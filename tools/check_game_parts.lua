-- Checks the tables in docs/game-parts.md against the game's source, to run after a game update.
-- It names every file, folder, and name in the tables that the game no longer has, and changes nothing.
-- Run it from anywhere as `luajit tools/check_game_parts.lua <game source>`.
-- The game source is a folder with the game's Lua code, with the game's `scripts` folder inside it.
-- It exits non-zero when something is missing.

local game_source = arg[1]
if not game_source then
	io.stderr:write("usage: luajit tools/check_game_parts.lua <game source>\n")
	os.exit(2)
end
-- PowerShell passes "C:\game source\" with its last quote still on it, since the backslash before the quote escapes it.
game_source = game_source:gsub('[/\\"]+$', "")

local ROOT = arg[0]:gsub("[^/\\]+$", "") .. "../"
local PAGE = "docs/game-parts.md"
local IS_WINDOWS = package.config:sub(1, 1) == "\\"

-- The tables with this column first are read, and the page's other tables have no file to look in.
local FILE_COLUMN = "Game file"
-- The columns whose names in backticks are looked for in the row's file. A table has one of them.
local NAME_COLUMNS = { ["What the mod uses"] = true, ["Example"] = true }

local function fail(...)
	io.stderr:write(string.format(...), "\n")
	os.exit(2)
end

-- ###########################################################################
-- The page
-- ###########################################################################

local function cells_of(line)
	local cells = {}
	for cell in line:gmatch("|%s*([^|]-)%s*%f[|]") do
		cells[#cells + 1] = cell
	end
	return cells
end

-- The number of the column that holds a table's names, by the cells of its heading row.
local function find_name_column(header, section)
	for index, title in ipairs(header) do
		if NAME_COLUMNS[title] then
			return index
		end
	end
	fail("%s: the table under \"%s\" has no column of names this script knows", PAGE, section)
end

-- The rows of every table with a game file, in order, each { section, path, names }.
-- `section` is the heading above the table, and `names` is empty for a row that describes its part in words.
local function read_rows(page)
	local rows = {}
	local section = nil
	local name_column = nil -- The column of the table being read, or nil outside a table with a game file.
	local is_in_table = false
	for line in (page .. "\n"):gmatch("([^\n]*)\n") do
		local cells = cells_of(line)
		if #cells == 0 then
			section = line:match("^#+ (.+)$") or section
			is_in_table = false
		elseif not is_in_table then
			is_in_table = true
			name_column = cells[1] == FILE_COLUMN and find_name_column(cells, section) or nil
		elseif name_column and not cells[1]:find("^%-+$") then
			local path = cells[1]:match("^`([^`]+)`$")
			if not path then
				fail("%s: a row under \"%s\" starts with no path: %s", PAGE, section, cells[1])
			end
			local names = {}
			for name in (cells[name_column] or ""):gmatch("`([^`]+)`") do
				names[#names + 1] = name
			end
			rows[#rows + 1] = { section = section, path = path, names = names }
		end
	end
	return rows
end

-- ###########################################################################
-- The game's source
-- ###########################################################################

local function read_file(path)
	local file, err = io.open(path, "rb")
	if not file then
		return nil, err
	end
	local text = file:read("*a")
	file:close()
	return text
end

-- The paths of the Lua files in `folder` and the folders inside it, which is none when there is no such folder.
local function files_in(folder)
	local command = string.format("find '%s' -name '*.lua' 2>/dev/null", folder)
	if IS_WINDOWS then
		command = string.format('dir /b /s /a-d "%s\\*.lua" 2>nul', (folder:gsub("/", "\\")))
	end
	local pipe = assert(io.popen(command))
	local paths = {}
	for path in pipe:lines() do
		paths[#paths + 1] = path
	end
	pipe:close()
	return paths
end

-- The code at `path`, a file or a folder of the game's `scripts` folder, or nil when the game has no Lua code there.
-- The paths of the game's own files are cut out, since `mission` in "scripts/managers/mission/mission_manager" names a folder.
local function read_code(path)
	local full_path = game_source .. "/scripts/" .. path
	local texts = {}
	for _, file_path in ipairs(path:find("/$") and files_in(full_path:sub(1, -2)) or { full_path }) do
		texts[#texts + 1] = read_file(file_path)
	end
	if #texts == 0 then
		return nil
	end
	return (table.concat(texts, "\n"):gsub("@?scripts/[%w_/%.]+", ""))
end

-- Whether `code` has `name` as a whole word. A name that ends in "_" is the start of longer ones.
local function has_name(code, name)
	local pattern = "%f[%w_]" .. name:gsub("%p", "%%%0")
	return code:find(name:find("_$") and pattern or pattern .. "%f[^%w_]") ~= nil
end

-- ###########################################################################
-- The check
-- ###########################################################################

local page, page_error = read_file(ROOT .. PAGE)
if not page then
	fail("%s", page_error)
end
local rows = read_rows((page:gsub("\r\n", "\n")))
if #rows == 0 then
	fail("%s has no table with the column \"%s\", so there is nothing to check", PAGE, FILE_COLUMN)
end

local code_by_path = {} -- Path -> its code, or false when the game has none there.
local path_count, found_count, name_count = 0, 0, 0
local reports = {}
local is_reported = {} -- A missing file stands once for each section, however many rows it has there.
local function report(...)
	local text = string.format(...)
	if not is_reported[text] then
		is_reported[text] = true
		reports[#reports + 1] = text
	end
end

for _, row in ipairs(rows) do
	if code_by_path[row.path] == nil then
		code_by_path[row.path] = read_code(row.path) or false
		path_count = path_count + 1
		found_count = found_count + (code_by_path[row.path] and 1 or 0)
	end

	local code = code_by_path[row.path]
	name_count = name_count + #row.names
	if not code then
		report("%s: the game has no Lua code at scripts/%s", row.section, row.path)
	else
		for _, name in ipairs(row.names) do
			if not has_name(code, name) then
				report("%s: scripts/%s lacks %s", row.section, row.path, name)
			end
		end
	end
end

if found_count == 0 then
	fail("%s has none of the files in %s, so it is not a folder with the game's scripts folder inside it", game_source, PAGE)
end

for _, text in ipairs(reports) do
	print(text)
end
print(string.format("Checked %d rows of %s, with %d files and folders and %d names: %s.", #rows, PAGE, path_count, name_count,
	#reports == 0 and "nothing is missing" or #reports .. " missing"))
os.exit(#reports == 0 and 0 or 1)
