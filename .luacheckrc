-- luacheck configuration. Run `luacheck .` from the repo root.

std = "luajit"

-- Engine and DMF globals the mod reads but never assigns.
local engine_globals = {
	"CLASS", "Color", "GameSession", "Managers", "Mods", "NetworkConstants", "RESOLUTION_LOOKUP", "ScriptUnit", "Unit", "Vector3",
	"class", "get_mod",
}

-- The mod reaches these only through game_engine.lua, whose functions game_check.lua looks for at startup.
-- They are left out for the mod's own files, so luacheck reports one that uses them directly.
local checked_engine_globals = { "Application", "Wwise", "WwiseWorld" }

read_globals = engine_globals

-- A method's implicit self often goes unused, as in callbacks the game calls as methods and in the test stand-ins.
-- Every other unused argument is reported, since it can be a misspelled or forgotten parameter.
self = false

-- Comment lines follow the 140 character limit. Code and string lines have none.
max_code_line_length = false
max_string_line_length = false
max_comment_line_length = 140

local spec_globals = { "assert_deep_equal", "assert_equal", "describe", "it" }

files["tests/run.lua"] = { globals = spec_globals }
files["tests/spec"] = { read_globals = spec_globals }
files["tests/spec/**/*.lua"] = { read_globals = checked_engine_globals }

-- The fake engine installs the engine globals.
files["tests/helpers"] = { globals = engine_globals }
files["tests/helpers/fake_engine.lua"] = { globals = checked_engine_globals }

exclude_files = { "dist" }
