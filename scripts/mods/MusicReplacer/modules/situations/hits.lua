-- Reads each attack the game reports into a hit on the player's team by an enemy, and each dodge of an enemy's attack.
-- It knows nothing about music, and only reports what the game sends to every player.
-- The server reports every attack's result to every player, so this works in someone else's game too.

local Hits = {}

local log = function() end -- It does nothing unless Hits.init is given a real logger.
local reported_failures = {} -- Error text -> true, so a failure that repeats on every hit is logged once.

-- The game's attack types, from its attack_settings.lua, by the kind of hit each is for the player.
-- An enemy that grabs, pounces, or pushes reaches the player in person, so those count as melee.
-- Arcs, explosions, and nets come from a distance, so those count as ranged.
local KINDS = {
	melee = "melee",
	push = "melee",
	door_smash = "melee",
	shout = "melee",
	incapacitating_pounce = "melee",
	incapacitating_grab = "melee",
	ranged = "ranged",
	explosion = "ranged",
	arc = "ranged",
	incapacitating_net = "ranged",
}

-- The game reports an attack on a player who is being helped up, or is hogtied, as dodged.
-- It does that player no harm, so it is no hit.
-- A real dodge is never reported as an attack, since the attack misses.
local HARMLESS_RESULT = "dodged"

-- The sounds the server plays for each player who dodges an enemy's attack, melee and ranged alike, from the game's dodge_success_melee.
-- They are the only sign of a dodge that reaches every player, and they name the player who dodged, not the enemy.
local DODGE_SOUNDS = {
	["wwise/events/player/play_player_dodge_melee_success"] = true,
	["wwise/events/player/play_player_dodge_melee_success_specials"] = true,
}

-- The damage profiles of the level's explosive and fire barrels, from the game's prop_damage_profile_templates.lua and its barrel fire.
-- The game reports a barrel's damage as dealt by whoever last damaged the barrel, which can be an enemy.
-- A barrel is part of the level, not an enemy's attack, so its damage is no hit.
-- Gas from a mission's circumstances needs no such list, since the game deals it with no attacker.
local LEVEL_DAMAGE_PROFILES = {
	barrel_explosion = true,
	barrel_explosion_close = true,
	fire_barrel_explosion = true,
	fire_barrel_explosion_close = true,
	liquid_area_fire_burning_barrel = true,
	promethium_barrel_explosion = true,
	promethium_barrel_explosion_close = true,
}

-- The hit that `attacking_unit` dealt `attacked_unit` with the damage profile named `damage_profile_name`.
-- Returns { kind, distance, on_you }, or nil when it is no hit by an enemy on the team.
-- `kind` is "melee" or "ranged", or "other" for damage of neither kind, such as burning.
-- `distance` is the attacker's distance from the player in meters, and `on_you` is true when the player was hit.
local function read_hit(damage_profile_name, attacked_unit, attacking_unit, attack_result, attack_type)
	if attack_result == HARMLESS_RESULT or LEVEL_DAMAGE_PROFILES[damage_profile_name] or attacked_unit == nil or attacking_unit == nil then
		return nil
	end

	local player = Managers.player and Managers.player:local_player(1)
	local player_unit = player and player.player_unit
	local extension_manager = Managers.state and Managers.state.extension
	if not (player_unit and extension_manager and extension_manager:has_system("side_system")) then
		return nil
	end

	local side_system = extension_manager:system("side_system")
	local is_on_you = attacked_unit == player_unit
	if not is_on_you and not side_system:is_ally(player_unit, attacked_unit) then
		return nil
	end
	-- An enemy that died in its attack, as a burster does, has no position left to measure.
	if not side_system:is_enemy(player_unit, attacking_unit) or not Unit.alive(attacking_unit) then
		return nil
	end

	return {
		kind = KINDS[attack_type] or "other",
		distance = Vector3.distance(Unit.world_position(attacking_unit, 1), Unit.world_position(player_unit, 1)),
		on_you = is_on_you,
	}
end

-- The dodge by `dodging_unit`, as { distance, on_you }, or nil when it is no dodge by the player or a teammate.
-- `distance` is the dodging player's distance from the player in meters, and `on_you` is true when the player dodged.
local function read_dodge(dodging_unit)
	local player = Managers.player and Managers.player:local_player(1)
	local player_unit = player and player.player_unit
	if not player_unit then
		return nil
	end
	if dodging_unit == player_unit then
		return { distance = 0, on_you = true }
	end

	local extension_manager = Managers.state and Managers.state.extension
	if not (extension_manager and extension_manager:has_system("side_system")) then
		return nil
	end
	if not extension_manager:system("side_system"):is_ally(player_unit, dodging_unit) then
		return nil
	end

	return {
		distance = Vector3.distance(Unit.world_position(dodging_unit, 1), Unit.world_position(player_unit, 1)),
		on_you = false,
	}
end

-- Logs a failure to read the game once for each kind.
local function report_failure(err)
	local text = tostring(err)
	if not reported_failures[text] then
		reported_failures[text] = true
		log("[hits] could not read a hit: " .. text)
	end
end

-- Call once from the main mod file's top level.
function Hits.init(logger)
	log = logger or log
end

-- Call with each attack result the game reports.
-- Returns the hit, as read_hit describes it, or nil when it is no hit by an enemy on the player's team.
-- A failure to read the game is logged once for each kind, and counts as no hit.
function Hits.read(damage_profile_name, attacked_unit, attacking_unit, attack_result, attack_type)
	local ok, hit = pcall(read_hit, damage_profile_name, attacked_unit, attacking_unit, attack_result, attack_type)
	if not ok then
		report_failure(hit)
		return nil
	end

	return hit
end

-- Call with each sound the game plays for one player alone, with the unit of the player it plays for.
-- Returns the dodge, as read_dodge describes it, or nil when the sound is no dodge by the player or a teammate.
-- A failure to read the game is logged once for each kind, and counts as no dodge.
function Hits.read_dodge(player_unit, event_name)
	if not DODGE_SOUNDS[event_name] then
		return nil
	end

	local ok, dodge = pcall(read_dodge, player_unit)
	if not ok then
		report_failure(dodge)
		return nil
	end

	return dodge
end

return Hits
