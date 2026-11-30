-- Checks that old_settings.lua carries a renamed setting's saved value over once, and never overwrites one.

local FakeEngine = require("tests.helpers.fake_engine")

local RENAMES = { { from = "menu_volume", to = "lowered_volume" } }

-- A DMF mod over `stored`, the saved settings by ID, which reads an unsaved setting as nil, as DMF does before it writes the defaults.
local function new_mod(stored)
	local mod = { stored = stored, lines = {} }
	function mod:get(setting_id)
		return self.stored[setting_id]
	end
	function mod:set(setting_id, value)
		self.stored[setting_id] = value
	end
	function mod:info(message, ...)
		self.lines[#self.lines + 1] = string.format(message, ...)
	end
	return mod
end

local function load_old_settings()
	return FakeEngine.new():load("modules/interface/old_settings")
end

describe("old_settings.lua", function()
	it("carries the old setting's value over to the new one and removes the old one", function()
		local OldSettings = load_old_settings()
		local mod = new_mod({ menu_volume = 30 })

		OldSettings.rename(mod, RENAMES)

		assert_deep_equal(mod.stored, { lowered_volume = 30 })
		assert_deep_equal(mod.lines, { "carried the setting menu_volume over to lowered_volume" })
	end)

	it("leaves both settings alone when the new one already has a value, so nothing is overwritten", function()
		local OldSettings = load_old_settings()
		local mod = new_mod({ menu_volume = 30, lowered_volume = 80 })

		OldSettings.rename(mod, RENAMES)

		assert_deep_equal(mod.stored, { menu_volume = 30, lowered_volume = 80 })
		assert_deep_equal(mod.lines, {})
	end)

	it("does nothing for a player who never had the old setting", function()
		local OldSettings = load_old_settings()
		local mod = new_mod({})

		OldSettings.rename(mod, RENAMES)

		assert_deep_equal(mod.stored, {})
		assert_deep_equal(mod.lines, {})
	end)
end)
