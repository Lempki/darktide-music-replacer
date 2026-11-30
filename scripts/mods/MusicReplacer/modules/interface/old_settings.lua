-- Carries a player's saved value over from a setting's old ID to its new one, so a renamed setting keeps what the player chose.
-- Call it from MusicReplacer_data.lua, which DMF runs before it writes each widget's default into the settings.
-- Until then a setting the player never had reads as nil, which tells it apart from one they chose.
-- A new setting that already has a value stays as it is, and the old one is left alone, so nothing is ever overwritten.

local OldSettings = {}

-- Copies each of `renames`, a list of { from, to } setting IDs, from its old ID to its new one, and removes the old one.
-- `mod` is the DMF mod, whose info log receives a line for each setting carried over.
function OldSettings.rename(mod, renames)
	for _, rename in ipairs(renames) do
		local old_value = mod:get(rename.from)
		if old_value ~= nil and mod:get(rename.to) == nil then
			mod:set(rename.to, old_value)
			mod:set(rename.from, nil)
			mod:info("carried the setting %s over to %s", rename.from, rename.to)
		end
	end
end

return OldSettings
