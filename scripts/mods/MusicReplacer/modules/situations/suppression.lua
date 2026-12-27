-- Silences the game's music while a custom track plays.
-- The game's music comes from Wwise state groups and from Wwise events, and each source has its own lever below.
-- See docs/wwise-states-and-events.md for what each lever silences.
-- It knows nothing about audio files or playback, only which of the game's sources to silence for a context.

local Suppression = {}

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")
local GameEngine = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/game_engine")

-- The game's music that starts from a Wwise event instead of a state.
-- Each is a plain substring, matched against the full event name.
local SUPPRESSED_MUSIC_EVENT_PATTERNS = { "events/music/play_exploration" }

-- A cutscene starts its own music through an event whose name has both of these, such as play_cs03_music_116bpm.
-- Its stop events, such as stop_cs07_music, have "music" in their name too, but only play_ events start any.
-- That music can run on after the cutscene ends, under the custom song that takes over then.
local CUTSCENE_EVENT_PREFIX = "events/cinematics/play_"
local CUTSCENE_MUSIC_WORD = "music"

-- The mission's intro starts this stinger alongside its music state, before or after it.
-- So it is remembered like a cutscene's music, and stopped once a custom song or silence is about to take over.
local INTRO_STINGER_EVENT = "events/cinematics/play_mission_intro_stinger"

-- At most this many cutscene music events are remembered, the newest ones, since a level only has a few cutscenes.
local MAX_CUTSCENE_EVENTS = 8

local log_detail = function() end -- It does nothing unless Suppression.init is given a real logger.

local real_states = {} -- State group name -> the last value the game set, fed by Suppression.on_state_change.
local forced_groups = {} -- State group name -> true while that group is forced to "None" and not yet restored.

local events_suppressed = false
-- True while the levers are on, even with no context to serve, as while Menu plays over no situation.
local is_engaged = false
local engaged_context = nil -- The context whose custom song or silence the levers serve now, or nil.
local prepared_context = nil -- The context whose custom song or silence waits to take over, or nil.

-- Cutscene music events that started in this level, each { world, playing_id, name }, to stop once a custom song plays.
local cutscene_events = {}

-- State group name -> true while that group is suppressed and forced again after every real transition.
-- It is for groups the game changes repeatedly while a context lasts.
local reforced_groups = {}

-- ###########################################################################
-- State Forcing
-- ###########################################################################
-- The forced sets go straight to Wwise and never reach the _set_state hook, so context.lua keeps the game's real values.
-- The game calls _set_state for every group on every tick, but passes a state on to Wwise only when it changes.
-- So a state forced here stays forced until the game's next real change of that group.

-- Forces a state group to "None" once, and remembers that it did, so restore_group can undo it.
local function force_group_to_none(group_name)
	local real_value = real_states[group_name]

	if forced_groups[group_name] or not real_value or real_value == "None" then
		return
	end

	forced_groups[group_name] = true
	log_detail(string.format("[suppress] forcing %s %s -> None", group_name, real_value))
	GameEngine.set_state(group_name, "None")
end

local function restore_group(group_name)
	if not forced_groups[group_name] then
		return
	end

	forced_groups[group_name] = false
	log_detail(string.format("[suppress] restoring %s to %s", group_name, tostring(real_states[group_name])))
	GameEngine.set_state(group_name, real_states[group_name] or "None")
end

-- Forces a group to "None" and keeps forcing it after every real transition while on.
local function set_reforced_group(group_name, should_suppress)
	reforced_groups[group_name] = should_suppress or nil

	if should_suppress then
		force_group_to_none(group_name)
	else
		restore_group(group_name)
	end
end

-- ###########################################################################
-- Levers
-- ###########################################################################

-- Forces music_combat back to "None" for as long as it is on.
-- It is forced again after every real transition, since music_combat flaps between states repeatedly without ever settling.
-- Turning it on also forces the current value, otherwise a value set before suppression started plays until the next flap.
-- Turning it off restores the real value.
-- Without that, a boss that started while this was on would stay silent, since the game sends "boss" to Wwise only when it changes.
-- expeditions_intensity always holds the same value as music_combat, so the mod sets both together.
local function set_combat(should_suppress)
	set_reforced_group("music_combat", should_suppress)
	set_reforced_group("expeditions_intensity", should_suppress)
end

-- Forces music_zone to "None" so the game's hub music stops.
-- The hub does not run on music_combat, so the combat lever has no effect there.
-- Unlike the reforced groups, it is forced only once, and the forced value stays until the game's next real zone change.
-- Turning it off restores the real zone, otherwise the game's hub music would stay silent after the custom track stops.
local function set_zone(should_suppress)
	if should_suppress then
		force_group_to_none("music_zone")
	else
		restore_group("music_zone")
	end
end

-- Forces music_game_state to "None" so the game's own victory, defeat, and loading music stops.
-- The game changes this state repeatedly around a mission's start and end, so it is forced again after every real transition while on.
local function set_game_state(should_suppress)
	set_reforced_group("music_game_state", should_suppress)
end

-- The value of music_game_state on Havoc's reward screen in the hub, whose music the hub's zone does not carry.
local REWARD_SCREEN_STATE = "loadout"

-- True when the engaged or the prepared context is carried by `group_name`, as the catalog's `silences` names it.
local function is_carried_by(group_name)
	local engaged = Contexts.get(engaged_context)
	local prepared = Contexts.get(prepared_context)
	return (engaged ~= nil and engaged.silences == group_name) or (prepared ~= nil and prepared.silences == group_name)
end

-- Sets the game state lever to what the engaged and the prepared context need.
-- The reward screen opens and closes with no change of context, so this follows music_game_state too.
local function follow_game_state()
	local is_on_reward_screen = is_carried_by("music_zone") and real_states.music_game_state == REWARD_SCREEN_STATE
	set_game_state(is_carried_by("music_game_state") or is_on_reward_screen)
end

-- Forces music_objective to "None" so the game's own last stand or event music stops.
-- It is engaged for every ranked mission context, since this group decides the last stand, event and Mortis Trials wave.
-- Any other ranked context plays over this group's music only while those are skipped or have not taken over yet.
-- The game changes this group repeatedly, so it is forced again after every real transition while on.
local function set_objective(should_suppress)
	set_reforced_group("music_objective", should_suppress)
end

-- Stops the game's music events that match SUPPRESSED_MUSIC_EVENT_PATTERNS as soon as they start.
-- Mission event sequences start their own music through events, which the state forcing never reaches.
-- Only an event that starts while this is on is stopped, so the game's music is untouched once it is off.
local function set_events(should_suppress)
	events_suppressed = should_suppress
end

-- True for an event that plays a cutscene's music, by its name.
local function is_cutscene_music(event_name)
	return event_name:find(CUTSCENE_EVENT_PREFIX, 1, true) and event_name:find(CUTSCENE_MUSIC_WORD, 1, true) and true or false
end

local function is_intro_stinger(event_name)
	return event_name:find(INTRO_STINGER_EVENT, 1, true) ~= nil
end

-- The contexts whose own music the game starts from an event, each with the check that knows that event by its name.
local OWN_EVENT_CHECKS = { cutscene = is_cutscene_music, mission_intro = is_intro_stinger }

local function is_own_event(context_name, event_name)
	local check = OWN_EVENT_CHECKS[context_name]
	return check ~= nil and check(event_name)
end

-- ###########################################################################
-- Public API
-- ###########################################################################

-- Call once from the main mod file's top level.
-- `detail_logger`, if given, receives a line each time a lever forces, restores or stops something.
function Suppression.init(detail_logger)
	log_detail = detail_logger or log_detail
end

-- False when a game update has removed what it takes to silence the game's music for `context_name`.
-- The state groups carry most of that music, and a context whose own music starts from an event needs its events stopped too.
-- The play_exploration events do not count, since they start at any time in a mission, so counting them would leave it without songs.
function Suppression.can_silence(context_name)
	if not GameEngine.has("set_state") then
		return false
	end
	if OWN_EVENT_CHECKS[context_name] then
		return GameEngine.has("stop_event") and GameEngine.has("trigger_resource_event")
	end
	return true
end

-- The single trigger_resource_event hook in MusicReplacer.lua calls this for every Wwise event.
-- Returns true if the caller should stop the event it just started, which is never once the game cannot stop events any more.
-- A cutscene's music is stopped as it starts only while Cutscene itself plays a song or silence, or waits to.
-- The same goes for the intro's stinger and Mission Intro.
-- Under any other context, that situation can still be set to the game's music, so its event waits for Suppression.engage.
function Suppression.should_stop_event(event_name)
	if type(event_name) ~= "string" or not GameEngine.has("stop_event") then
		return false
	end

	if is_own_event(engaged_context, event_name) or is_own_event(prepared_context, event_name) then
		log_detail(string.format("[suppress] stopped the cutscene's music event: %s", event_name))
		return true
	end

	if not events_suppressed then
		return false
	end

	for _, pattern in ipairs(SUPPRESSED_MUSIC_EVENT_PATTERNS) do
		if event_name:find(pattern, 1, true) then
			log_detail(string.format("[suppress] stopped the game's music event: %s", event_name))
			return true
		end
	end

	return false
end

-- The trigger_resource_event hook calls this for every event that keeps playing, with its world and playing ID.
-- Cutscene music and the intro's stinger are remembered, so they can be stopped once a custom song takes over.
function Suppression.watch_event(wwise_world, event_name, playing_id)
	if type(event_name) ~= "string" then
		return
	end

	if not is_cutscene_music(event_name) and not is_intro_stinger(event_name) then
		return
	end

	if #cutscene_events >= MAX_CUTSCENE_EVENTS then
		table.remove(cutscene_events, 1)
	end
	cutscene_events[#cutscene_events + 1] = { world = wwise_world, playing_id = playing_id, name = event_name }
end

-- Forgets the cutscene music of the level that is ending.
-- The level's Wwise world goes with it, and stopping an event in a world the game has destroyed reaches freed memory.
function Suppression.forget_cutscene_music()
	cutscene_events = {}
end

-- Register with Context.on_state_change so the levers see every real transition.
-- A loading screen ends the level its cutscene music belonged to, so the events are forgotten there too.
-- Keeps the last real value of each group, and forces or releases a group again when the game replaces it.
function Suppression.on_state_change(group_name, new_state)
	real_states[group_name] = new_state

	if group_name == "music_game_state" and new_state == "loading" then
		Suppression.forget_cutscene_music()
	end

	if group_name == "music_zone" then
		forced_groups.music_zone = false -- The game just set a real zone, which replaces any forced value.
	elseif reforced_groups[group_name] and new_state ~= "None" then
		forced_groups[group_name] = true
		GameEngine.set_state(group_name, "None")
	else
		forced_groups[group_name] = false -- The game just set a real state, which replaces any forced value.
	end

	if group_name == "music_game_state" then
		follow_game_state()
	end
end

-- Forgets the game's states, which it can change unseen while the mod is off. Call after Suppression.release().
-- A state forced by an old value would stay forced, since the game sends its real one to Wwise only when it changes.
function Suppression.forget_states()
	real_states = {}
end

-- Stops any cutscene music still playing, since a custom song takes over now or is about to.
-- A cutscene's music already over has nothing left to stop, which Wwise ignores.
local function stop_cutscene_music()
	local can_stop = GameEngine.has("stop_event")
	for _, event in ipairs(cutscene_events) do
		local ok = pcall(GameEngine.stop_event, event.world, event.playing_id)
		if ok and can_stop then
			log_detail(string.format("[suppress] stopped the cutscene's music event: %s", event.name))
		end
	end
	cutscene_events = {}
end

-- Sets every lever to what the engaged context and the prepared one need together.
-- Combat and event suppression apply to every engaged context.
-- A context that one more state group carries, as the catalog's `silences` names, has that group forced too.
-- A prepared context needs only that group, so whatever else the game plays goes on until the context takes over.
local function set_levers()
	set_combat(is_engaged or is_carried_by("music_combat"))
	set_events(is_engaged)
	set_zone(is_carried_by("music_zone"))
	follow_game_state()
	-- Every music_objective value resolves a ranked context that outranks the rest.
	-- So while another ranked context plays, that music belongs to a skipped one.
	local context = Contexts.get(engaged_context)
	local is_ranked = context ~= nil and context.priority ~= nil
	set_objective(is_ranked or is_carried_by("music_objective"))
end

-- Turns on the levers for a context that has a custom track available, or that is set to silence.
function Suppression.engage(context_name)
	engaged_context = context_name
	is_engaged = true
	stop_cutscene_music()
	set_levers()
end

-- Silences the game's own music for a context whose custom song or silence waits to take over, on top of what is engaged.
-- Nil ends that, as when the change turns back, and restores what the engaged context does not silence itself.
function Suppression.prepare(context_name)
	if context_name == prepared_context then
		return
	end

	prepared_context = context_name
	-- The game can start such an event a moment before the state that names its context.
	if OWN_EVENT_CHECKS[context_name] then
		stop_cutscene_music()
	end
	set_levers()
end

-- Turns every lever off, for no context or a context with no custom track.
function Suppression.release()
	engaged_context = nil
	prepared_context = nil
	is_engaged = false
	set_levers()
end

-- True while the levers are on for `context_name`, which is nil while Menu plays over no situation.
function Suppression.serves(context_name)
	return is_engaged and engaged_context == context_name
end

-- True while the levers are on for a custom song or silence.
function Suppression.engaged()
	return is_engaged
end

return Suppression
