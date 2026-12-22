-- Every context the mod can resolve, in the order the mod options list their dropdowns and the audio folders are listed.
-- Each entry says what the other modules need to know about its context, so a new context is one entry here.
-- It also needs its strings in MusicReplacer_localization.lua, and the rule that resolves it in context.lua.
--
-- Fields:
--	* id: the context's name, which is also its audio folder's name and its setting's "source_" suffix.
--	* own_settings: true when its choice is a dropdown of its own, not one of the situations the Situation dropdown offers.
--	* silences: the game's state group that carries this context, forced to "None" while its custom song plays, or waits to.
--	  Every custom song silences music_combat and the exploration music events too.
--	  So music_combat is listed only where it carries the context.
--	* priority: its rank among the mission contexts, lowest first, matching the order context.lua resolves them in.
--	  A ranked context set to Skip leaves the ranking, so context.lua resolves the one below it instead.
--	* resume: "always" when its song continues whenever it returns, "sequence" when only within one horde, fight, or event.
--	* loading_screen: true for a loading screen's context, which waits longer before it takes over.
--	* fallback: the context whose choice and folders it follows while its own choice is Custom and its own folders have no songs.
--	  Boss Near is the start of a boss fight, so a player who fills only Boss's folders hears them from the moment a boss comes near.
--	  It then also does what Boss is set to, so skipping or silencing boss music covers Boss Near too.
--	* default_source: its choice before the player sets one, "custom" when not given, as the source_ settings name it.
--	* mission_overrides: false for a context that belongs to no one mission, so no mission code or game mode names its override folders.
--	  Without it, such a folder would apply only when the game happens to name a mission early or late, which no player could rely on.
--	* on_top: true for a context that plays over another one, which context.lua names, so it silences the game's music as that one does.
--	* ends_at_once: true for a context whose song gives way at once when it ends, even with Let Songs Finish on.

local Contexts = {}

Contexts.list = {
	-- A menu opens on top of any situation, so Menu ranks above them all, and the game names what plays once it closes.
	{ id = "menu", resume = "always", mission_overrides = false, on_top = true },
	{ id = "title_screen", silences = "music_game_state", mission_overrides = false },
	{ id = "character_select", silences = "music_game_state", mission_overrides = false },
	{ id = "hub", silences = "music_zone", mission_overrides = false },
	{ id = "loading", silences = "music_game_state", loading_screen = true, mission_overrides = false },
	{ id = "mission_preparation", silences = "music_game_state" },
	{ id = "mission_briefing", silences = "music_game_state", loading_screen = true },
	{ id = "mission_intro", silences = "music_game_state" },
	{ id = "explore", priority = 1, resume = "always" },
	{ id = "combat", silences = "music_combat", priority = 2, resume = "always" },
	{ id = "horde", silences = "music_combat", priority = 3, resume = "sequence" },
	{ id = "boss_near", silences = "music_combat", priority = 4, resume = "sequence", fallback = "boss" },
	{ id = "boss", silences = "music_combat", priority = 5, resume = "sequence" },
	{ id = "event", silences = "music_objective", priority = 6, resume = "sequence" },
	{ id = "last_stand", silences = "music_objective", priority = 7 },
	-- While you spectate, you take no part in the mission, so Spectating ranks above every mission situation.
	-- It is skipped by default, so the music keeps following the character the camera shows.
	-- Once you control your character again, the mission is yours again, so its music takes over without waiting for the song.
	{ id = "spectating", priority = 8, default_source = "skip", ends_at_once = true },
	{ id = "victory", silences = "music_game_state" },
	{ id = "defeat", silences = "music_game_state" },
	-- Cutscenes keep the game's music unless the player chooses otherwise, since their music is scored to the scene.
	-- Each is named by its scene, so the scene's name finds it, not the mission it plays in.
	{ id = "cutscene", silences = "music_game_state", default_source = "game", mission_overrides = false },
	-- Mortis Trials' wave and break rank like event and explore, which they replace there.
	{ id = "mortis_trials_wave", silences = "music_objective", priority = 6, resume = "always" },
	{ id = "mortis_trials_break", priority = 1, resume = "always" },
	-- An Expedition rates its fights, safe rooms, and extraction instead of hordes and bosses.
	-- Its fights and safe rooms take turns with explore like combat and explore, and its extraction is a finale like an event.
	{ id = "expedition_combat", silences = "music_combat", priority = 2, resume = "always" },
	{ id = "expedition_safe_room", silences = "music_combat", priority = 1, resume = "always" },
	{ id = "expedition_extraction", silences = "music_combat", priority = 6 },
	-- The Meat Grinder is where players try out loadouts and songs, so its choice has a dropdown of its own.
	{ id = "meat_grinder", own_settings = true },
}

local by_id = {}
for _, context in ipairs(Contexts.list) do
	by_id[context.id] = context
end

-- The entry for `id`, or nil for a context the catalog does not know.
function Contexts.get(id)
	return id and by_id[id]
end

-- True for a context that plays over another one, as Menu does.
function Contexts.is_on_top(id)
	local context = by_id[id]
	return context ~= nil and context.on_top == true
end

-- The context whose choice and folders `id` follows while its own folders are empty, or nil.
function Contexts.fallback(id)
	local context = by_id[id]
	return context and context.fallback
end

-- True when the context can be set to Skip, which lets the context ranked below it play instead.
-- Only a context ranked above the lowest rank can, since nothing ranks below explore, Mortis Trials' break, or an Expedition's safe room.
function Contexts.can_skip(id)
	local context = by_id[id]
	return context ~= nil and context.priority ~= nil and context.priority > 1
end

return Contexts
