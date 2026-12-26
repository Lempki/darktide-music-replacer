-- Tells what kind of boss a breed is, from the tags the game gives it.
-- The kind comes from the tags and not from the breed's name, so a new breed with one of them needs no change to the mod.

local BossKinds = {}

-- The tags the game gives its bosses, in the order that names a boss's kind when it has several.
-- A daemonhost is a witch and a monster at once, and the game's boss music leaves witches out.
BossKinds.TAGS = { "witch", "lord", "captain", "cultist_captain", "monster" }

-- The kind of a breed, which is the first of those tags it has, or nil for a breed with none of them.
function BossKinds.of(breed)
	local tags = breed and breed.tags
	if not tags then
		return nil
	end

	for _, tag in ipairs(BossKinds.TAGS) do
		if tags[tag] then
			return tag
		end
	end
	return nil
end

return BossKinds
