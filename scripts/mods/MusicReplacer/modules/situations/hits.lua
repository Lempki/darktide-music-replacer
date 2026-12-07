-- Reads each attack the game reports into a hit on the player's team by an enemy.
-- It also reads each dodge of an enemy's attack, each shot that leaves a player suppressed, and each player an enemy holds.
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

-- The game's suppression count at which a player is suppressed, its NUM_HITS_FOR_LOW_SUPPRESSION in player_suppression_extension.lua.
-- From there on, the player's aim sways and the player calls out being pinned down.
-- Below it, a few stray shots passing by suppress no one.
local SUPPRESSED_HITS = 3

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

-- A dodge or a suppressing shot on `team_unit`, as { distance, on_you }.
-- Returns nil when that unit is neither the player nor a teammate.
-- `distance` is that unit's distance from the player in meters, and `on_you` is true when it is the player.
-- The game names no enemy for either, so the teammate's own distance stands in for the enemy's.
local function read_on_team(team_unit)
	local player = Managers.player and Managers.player:local_player(1)
	local player_unit = player and player.player_unit
	if not player_unit then
		return nil
	end
	if team_unit == player_unit then
		return { distance = 0, on_you = true }
	end

	local extension_manager = Managers.state and Managers.state.extension
	if not (extension_manager and extension_manager:has_system("side_system")) then
		return nil
	end
	if not extension_manager:system("side_system"):is_ally(player_unit, team_unit) then
		return nil
	end

	return {
		distance = Vector3.distance(Unit.world_position(team_unit, 1), Unit.world_position(player_unit, 1)),
		on_you = false,
	}
end

-- The player and each teammate an enemy holds now, as a list of { distance, on_you, disabling_type }.
-- The game keeps each player's disabled state with the unit that disables them, on every player's machine.
-- Only a living enemy counts, so being disabled by anything else, or by an enemy that has just died, is no hold.
-- `distance` is the held player's distance from the player in meters, and `disabling_type` is the game's, such as "netted" or "pounced".
local function read_held()
	local held = {}
	local player = Managers.player and Managers.player:local_player(1)
	local player_unit = player and player.player_unit
	local extension_manager = Managers.state and Managers.state.extension
	if not (player_unit and extension_manager and extension_manager:has_system("side_system")) then
		return held
	end

	local side_system = extension_manager:system("side_system")
	local player_position = Unit.world_position(player_unit, 1)
	for _, team_player in pairs(Managers.player:players()) do
		local team_unit = team_player.player_unit
		local unit_data = team_unit and ScriptUnit.has_extension(team_unit, "unit_data_system")
		local disabled_state = unit_data and unit_data:read_component("disabled_character_state")
		local disabling_unit = disabled_state and disabled_state.is_disabled and disabled_state.disabling_unit
		if disabling_unit and (team_unit == player_unit or side_system:is_ally(player_unit, team_unit))
			and side_system:is_enemy(player_unit, disabling_unit) and Unit.alive(disabling_unit) then
			held[#held + 1] = {
				distance = Vector3.distance(Unit.world_position(team_unit, 1), player_position),
				on_you = team_unit == player_unit,
				disabling_type = disabled_state.disabling_type,
			}
		end
	end

	return held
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
-- Returns the dodge, as read_on_team describes it, or nil when the sound is no dodge by the player or a teammate.
-- A failure to read the game is logged once for each kind, and counts as no dodge.
function Hits.read_dodge(player_unit, event_name)
	if not DODGE_SOUNDS[event_name] then
		return nil
	end

	local ok, dodge = pcall(read_on_team, player_unit)
	if not ok then
		report_failure(dodge)
		return nil
	end

	return dodge
end

-- Call with each rise in a player's suppression count, with the unit of that player.
-- Returns the suppressing shot, as read_on_team describes it, or nil when the player or teammate is not suppressed by it.
-- A failure to read the game is logged once for each kind, and counts as no suppression.
function Hits.read_suppression(player_unit, num_suppression_hits)
	if num_suppression_hits < SUPPRESSED_HITS then
		return nil
	end

	local ok, suppression = pcall(read_on_team, player_unit)
	if not ok then
		report_failure(suppression)
		return nil
	end

	return suppression
end

-- Call at each read of the enemies.
-- Returns the player and teammates an enemy holds now, as read_held describes them, or an empty list when it holds none.
-- A failure to read the game is logged once for each kind, and counts as no one held.
function Hits.read_held()
	local ok, held = pcall(read_held)
	if not ok then
		report_failure(held)
		return {}
	end

	return held
end

return Hits
