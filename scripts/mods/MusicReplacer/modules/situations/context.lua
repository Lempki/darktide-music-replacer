-- Tracks the game state that decides which music should play, and resolves it into one `resolved_context` string.
-- Knows nothing about audio files or playback.
-- See library.lua for file lookup and MusicReplacer.lua for the wiring.
-- Each situation's rule sits beside the code that decides it, and resolve() shows the order they are checked in.

local Context = {}

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")
local Circumstances = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/circumstances")
local BossKinds = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/boss_kinds")

-- ###########################################################################
-- State
-- ###########################################################################

-- The game's current value of each state group, as the hook last saw it.
local music_combat = nil
-- What the game's combat check reports with its boss check left out, while music_combat is "boss", else nil.
local combat_under_boss = nil
local music_zone = nil
local music_game_state = nil
local music_objective = nil
local menu_state = nil -- The "options" group, which names the kind of menu open, or the cutscene state while a cutscene video plays.
local mission_name = nil -- Name of the current mission, or nil while none is loaded.
local mission_is_hub = false -- True while the loaded mission's template is the hub.
local mission_is_operation = false -- True while the loaded mission is an Operation.
local mission_mode = nil -- "havoc", "expeditions", or "mortis_trials" while one runs, else nil.
local upcoming_mission = nil -- The mission a trip into a mission leads to, before its level names it, else nil.
local upcoming_mode = nil -- That mission's game mode, else nil.
local upcoming_circumstance_names = {} -- The folder names that mission's circumstances give it, as circumstances.lua lists them.
local heading_to_mission = false -- True from the Mission Terminal's "mission_ready" until the trip into a mission ends.
local matchmaking_pass_seconds = 0 -- Seconds left for "mission" after matchmaking to give way to the trip's loading screen, else 0.
local event_kind = nil -- The music_objective value of the event playing now, kept through its hold, or nil.
local event_category = nil -- The event_category group's "mid_event" or "end_event", from the game's active objectives, else nil.
local event_is_end = false -- True once the game marked the event playing now as an end event, kept through its hold.
local expedition_fight_level = nil -- The music_combat value of the Expedition fight playing now, kept through its hold, or nil.
local circumstance_names = {} -- The folder names the current mission's circumstances give it, as circumstances.lua lists them.
local event_intensity = nil -- The event_intensity group's "high" or "low", which the game sets all through a level, else nil.

-- The intensities the mod follows, by name, each "high" or "low" while its situations play, else nil.
-- `situations` are the contexts it applies to, and `hold_setting_id` the setting a drop from high to low waits for.
-- `value` is the intensity now, kept until its situations are over, and `drop_seconds` the wait left before it turns low, or nil.
-- The game flips between high and low every second or two, so only a drop that lasts the hold counts, while a rise counts at once.
--	* horde follows the game's horde state, "horde_high" from 10 enemies after the team and "horde_low" from 5 to 9.
--	  The game drops to "None" for a moment whenever few enemies are on the player, which leaves the horde as it was.
--	  Under Enemies Near it follows the count of the horde near the player instead, against `horde_high_enemies`.
--	* event follows the event_intensity group.
--	  The game counts it in seconds, which run down, and reports high while any are left.
--	  Starting a kill, demolition, or luggable objective adds 80, while a decode or zone objective adds none and a collect one takes 80 away.
--	  Progress on the objective adds more, as does a decoder that starts moving, and a blocked decoder takes 30 away.
--	  Only during an event does it say something about the music, as whether the event's progress moves on.
--	  Elsewhere it flips several times a mission, which would switch folders mid-song.
local INTENSITIES = {
	horde = { situations = { horde = true }, hold_setting_id = "horde_intensity_hold_seconds", value = nil, drop_seconds = nil },
	event = { situations = { event = true, mortis_trials_wave = true }, hold_setting_id = "event_intensity_hold_seconds",
		value = nil, drop_seconds = nil },
}
local HORDE_INTENSITIES = { horde_high = "high", horde_low = "low" }
local state_moment = nil -- The moment music_game_state names now, or named less than MOMENT_GRACE_SECONDS ago, else nil.
local state_moment_grace = 0 -- Seconds left of state_moment once the game state has moved on, else 0.
local mission_outcome = nil -- "victory" or "defeat" from that game state until the next level starts, else nil.
local open_bosses = {} -- Boss unit -> { breed, kind, order, weakened } for every open encounter window.
local boss_open_order = 0 -- Counts up with every newly opened window, so the earliest one can be found.
local near_bosses = {} -- Boss unit -> { breed, kind, order, weakened } for every boss near enough, until it is far enough away again.
-- Boss unit -> true once its encounter window has closed.
-- The game sends the end event as the boss dies, a moment before the boss leaves the list of the living, so it must not come near again.
local finished_bosses = {}
local boss_near_order = 0 -- Counts up with every boss that comes near, so the first one can be found.
local is_fight_near = false -- True while enough enemies near the player are after the team, by the Combat Music settings.
local is_horde_near = false -- True while enough enemies of one horde near the player are after the team, by the Horde Music settings.
local horde_near_count = 0 -- The enemies of the largest counted kind near the player at the last read, by the Horde Music settings.
local is_event_horde_near = false -- True while enemies of an event's hordes within Event Horde Distance are after the team, or you.
local is_held = false -- True while an enemy holds the player, or a teammate who counts, by the Combat Music settings.
local is_hit_now = false -- True only while the context resolves for a hit, a dodge, or a suppressing shot that starts combat.
local is_spectating = false -- True while you spectate, as Spectating.update reads it from the game's camera.
-- The enemies after the team within Combat Distance at the last read, as Context.enemies_near() returns them.
local enemies_near = nil

local resolved_context = nil -- Last computed context string, for example "hub".

-- State group name -> true once the hook has seen that group since this module loaded or Context.relearn() ran.
-- The game calls _set_state for every group on every tick, even when its value is unchanged.
-- So a group not yet seen is caught up on the next tick.
local learned_groups = {}
local change_listeners = {}
local state_listeners = {}
local mission_listeners = {}
local has_tried_boss_events = false -- True once registering the boss events was tried, whether it worked or not.
local log_detail = function() end -- It does nothing unless Context.init is given a real logger.
local log = function() end -- The same for the important lines, which are always logged.
local failure_listeners = {}
local boss_event_failure_listeners = {}

-- A listener that fails is logged with its error, and Context.on_failure's listeners tell the player.
local function listener_failed(description, err)
	log("[context] " .. description .. ": " .. tostring(err))
	for _, listener in ipairs(failure_listeners) do
		listener()
	end
end

-- The holds that keep a context playing for a while after its state went quiet, in the order resolve() checks them.
-- Enemies come and go between attacks, and the game's states drop out for moments, so without a hold a lull would switch the music.
-- Each is named after the context it keeps, and `remaining` is its seconds left.
-- Its setting always has a value, since DMF writes every setting's default before the mod's script runs.
local HOLDS = {
	{ name = "event", setting_id = "event_hold_seconds", remaining = 0 },
	{ name = "horde", setting_id = "horde_hold_seconds", remaining = 0 },
	{ name = "combat", setting_id = "combat_hold_seconds", remaining = 0 },
	-- An Expedition's fights flip on and off as often as ordinary ones, so they share the combat hold's setting.
	{ name = "expedition_combat", setting_id = "combat_hold_seconds", remaining = 0 },
}

local hold_named = {}
for _, hold in ipairs(HOLDS) do
	hold_named[hold.name] = hold
end

local active_hold = nil -- The name of the hold the resolved context comes from, else nil.

local MISSION_OUTCOME_CONTEXTS = { victory = "victory", defeat = "defeat" }

-- The kinds of boss, as boss_kinds.lua names them, that count by a setting of their own.
-- The game's own boss check leaves them out.
-- Several breeds share a kind, such as the daemonhosts for mutators and other modes, and all breeds of a kind behave alike.
-- Scripted captains appear during events, which win over bosses, so the captains' setting only matters for random ones.
local OPT_IN_BOSS_SETTINGS = {
	witch = "daemonhost_boss_music",
	captain = "captain_boss_music",
	cultist_captain = "captain_boss_music",
}

-- How much farther away than its distance setting a boss has to get before it lets go.
-- Without it, moving back and forth at the edge of that distance would keep switching the music.
-- Those distances are settings, so a fixed margin keeps the let-go distance beyond them whatever they are set to.
local LET_GO_MARGIN_METERS = 40

-- The music_objective value the game sets while one player of the team is alive.
local LAST_MAN_STANDING = "last_man_standing"

-- Music-related state groups that decide no context, logged so their transitions show up with Detailed Logging on.
-- The event's intensity also names override folders, through Context.override_keys().
local LOGGED_ONLY_STATE_GROUPS = {
	music_objective_progression = true,
	event_intensity = true,
	event_category = true,
	circumstance = true,
}

-- expeditions_intensity copies music_combat, so it is only logged on the Expedition values.
local EXPEDITION_ONLY_COMBAT_STATES = {
	no_combat = true,
	low_combat = true,
	med_combat = true,
	high_combat = true,
	safe_room = true,
	extraction = true,
}

-- An Expedition's fight levels, which resolve "expedition_combat".
-- The level follows how alert the enemy is, not how hard the fight is.
local EXPEDITION_FIGHT_STATES = { low_combat = true, med_combat = true, high_combat = true }

-- The values the game's wwise_game_sync_settings.lua lists for music_combat, and those it lists for music_expedition_combat.
-- Every Expedition sets the second ones in music_combat too.
-- The mod cannot tell what any other value means, so everything ranked below an event resolves no context then.
-- The game's music plays instead, rather than an explore song silencing it.
local KNOWN_COMBAT_STATES = { None = true, normal = true, horde_low = true, horde_high = true, boss = true }
for state in pairs(EXPEDITION_ONLY_COMBAT_STATES) do
	KNOWN_COMBAT_STATES[state] = true
end

-- Unknown values already logged, by their state group and value, so each is logged once.
local reported_unknown_states = {}

-- `consequence` says what the unknown value means for the music, for the log line.
local function report_unknown_state(group_name, state, consequence)
	local key = string.format("%s: %s", group_name, tostring(state))
	if not reported_unknown_states[key] then
		reported_unknown_states[key] = true
		log(string.format("[context] %s has a value the mod does not know, %s, so %s", group_name, tostring(state), consequence))
	end
end

-- Game states in which the player is in the hub or a mission, rather than on a loading screen, a briefing or a menu.
local IN_WORLD_GAME_STATES = { mission = true, mission_board = true, mission_ready = true }

-- The in-world game states that name what the player does rather than where they are: the Mission Terminal and matchmaking.
local MISSION_SEARCH_GAME_STATES = { mission_board = true, mission_ready = true }

-- Game states of a loading screen, and of the briefing before a mission.
-- They decide alone, whatever zone is set, since the game sends the next zone before they end.
-- The hub's comes about 10 seconds before the loading screen ends, and a mission's partway through the briefing.
local LOADING_GAME_STATES = { loading = true, mission_loading = true, mission_briefing = true }

-- Game states of a cutscene, which each cutscene names in its template.
-- Story cutscenes use "cinematic", and the hub's own, such as Path of Trust and the hub location intros, use "cinematic_pot".
-- A cutscene video sets its state in the "options" group too.
local CUTSCENE_GAME_STATES = { cinematic = true, cinematic_pot = true }

-- Game states that end a trip into a mission: the mission's intro, its end, a cutscene, the title screen, and character select.
-- A mission picked from character select returns the game state to "main_menu" first, which ends the trip there.
local ARRIVAL_GAME_STATES = {
	mission_intro = true,
	victory = true,
	defeat = true,
	game_score_win = true,
	game_score_lose = true,
	main_menu = true,
	title = true,
}
for state in pairs(CUTSCENE_GAME_STATES) do
	ARRIVAL_GAME_STATES[state] = true
end

-- Matchmaking that finds a mission returns the game state to "mission" for about a second before the loading screen.
-- Matchmaking that ends without one with the Mission Terminal closed, as after a declined party vote, leaves it there.
-- So "mission" that outlasts this after matchmaking ends the trip.
-- Ending a real trip early only costs its first loading screen the mission's override names.
-- The preparation screen and the briefing start the trip again.
local MATCHMAKING_PASS_SECONDS = 5

-- Game states of the mission preparation screen, where the party gathers before a mission of any game mode.
local PREPARATION_GAME_STATES = { loadout = true, loadout_ready = true }

-- Game states of the menus before the hub, by the context each resolves.
-- Character creation is a step inside character select, so it keeps character select's music.
local MENU_CONTEXTS = { title = "title_screen", main_menu = "character_select", character_creation = "character_select" }

-- Game states that name a moment inside a context, by that context, for its override folders.
-- "mission_ready" is matchmaking, from choosing a mission until it starts, and the score screens follow a mission's end.
local MOMENT_GAME_STATES = {
	hub = { mission_ready = true },
	character_select = { character_creation = true },
	victory = { game_score_win = true },
	defeat = { game_score_lose = true },
}

-- Game states the mod knows and gives no situation: no state at all, and the credits.
local UNUSED_GAME_STATES = { None = true, credits = true }

-- Every game state the mod knows, from the lists above, so a value a game update adds is logged.
local KNOWN_GAME_STATES = {}
for _, states in ipairs({
	IN_WORLD_GAME_STATES, LOADING_GAME_STATES, ARRIVAL_GAME_STATES, PREPARATION_GAME_STATES, MENU_CONTEXTS, UNUSED_GAME_STATES,
}) do
	for state in pairs(states) do
		KNOWN_GAME_STATES[state] = true
	end
end

local MOMENT_GAME_STATE_NAMES = {}
for _, moments in pairs(MOMENT_GAME_STATES) do
	for state in pairs(moments) do
		MOMENT_GAME_STATE_NAMES[state] = true
	end
end

-- How long a moment named by the game state outlasts it.
-- The game state passes through another value for up to a second before the next context, as from matchmaking to the loading screen.
-- Without it, the context's main folder would take over for that second.
local MOMENT_GRACE_SECONDS = 2

-- The mission name of the training area where the Meat Grinder runs.
-- Its template has no wwise_state, so music_zone reads "None" there.
local MEAT_GRINDER_MISSION = "tg_shooting_range"

-- The situations the Meat Grinder's One Situation can play: every context but those with a settings group of their own, and Menu.
-- Menu plays over the Meat Grinder as over any other situation, so it is no situation to play instead.
local MEAT_GRINDER_SITUATIONS = {}
for _, context in ipairs(Contexts.list) do
	MEAT_GRINDER_SITUATIONS[context.id] = not (context.own_settings or context.on_top) or nil
end

-- The score screen's view reports a menu to the game's audio, but no player opens or closes the score screen.
-- So it counts as no menu, and Victory and Defeat keep it.
local SCORE_SCREEN_GAME_STATES = { game_score_win = true, game_score_lose = true }

-- The music_zone value the game sets for Mortis Trials.
local MORTIS_TRIALS_ZONE = "horde_mode"

-- ###########################################################################
-- Resolution
-- ###########################################################################

-- The game reports no boss near while an enemy it tags as a lord is alive, such as Rodin Karnak in Spillway, whose fight is an event.
-- So a lord counts for neither Boss Near nor Boss.
-- A captain or daemonhost counts by its own setting alone, whether it is weakened or not.
-- A weakened monstrosity counts by its setting too, since the game's own boss check leaves it out.
local function counts_as_boss(mod, boss)
	if boss.kind == "lord" then
		return false
	end

	local own_setting = OPT_IN_BOSS_SETTINGS[boss.kind]
	if own_setting then
		return mod:get(own_setting) == true
	end
	return not boss.weakened or mod:get("weakened_boss_music") == true
end

-- Breed name of the earliest opened encounter window that counts as a boss, or nil when none does.
-- Bosses can come back to back, so the first one keeps its folder until its window closes, instead of the music changing with each.
-- A captain or daemonhost with its setting off does not name the folder during another boss's fight.
local function current_boss_breed(mod)
	local first = nil

	for _, boss in pairs(open_bosses) do
		if counts_as_boss(mod, boss) and (not first or boss.order < first.order) then
			first = boss
		end
	end

	return first and first.breed
end

-- A boss fight lasts while the boss's encounter window is open, which the game opens with the boss's HP bar.
-- A monstrosity opens it when first hurt, and a captain or a daemonhost when it notices a player.
-- It closes only once the boss has died or despawned, so the fight needs no hold.
-- An Expedition keeps to its own situations, so no boss fights or comes near there.
local function is_boss_active(mod)
	return mission_mode ~= "expeditions" and current_boss_breed(mod) ~= nil
end

-- The first boss to come near that counts as a boss, or nil while none does.
-- It keeps the music until it is gone or far enough away, instead of the music changing with each boss.
local function first_near_boss(mod)
	local first = nil

	for _, boss in pairs(near_bosses) do
		if counts_as_boss(mod, boss) and (not first or boss.order < first.order) then
			first = boss
		end
	end

	return first
end

local function is_boss_near(mod)
	return mission_mode ~= "expeditions" and first_near_boss(mod) ~= nil
end

-- The combat state that decides hordes: the game's own, or the one under its boss state.
-- The game reports "boss" in place of every other state once a boss has come near, for as long as any monstrosity lives.
-- With the state under it, a boss left far behind still lets hordes play their music.
local function fight_state()
	if music_combat == "boss" then
		return combat_under_boss or "None"
	end
	return music_combat
end

-- With Horde Detection following the game, both of the levels it reports count as a horde.
-- The game reports a horde only while at least 5 enemies are aggroed, so it drops out for a second or two mid-horde, which the hold covers.
-- At Enemies Near, the enemies near the player decide, as read_horde_near describes.
local function is_horde_active(mod)
	if mod:get("horde_follows") == "near" then
		return is_horde_near
	end
	local state = fight_state()
	return state == "horde_low" or state == "horde_high"
end

-- Starts the named hold at its full length, while its state is still active.
local function start_hold(mod, name)
	local hold = hold_named[name]
	hold.remaining = mod:get(hold.setting_id)
	hold.length = hold.remaining
end

-- True while the named hold keeps its context, which is then the hold the overlay shows.
local function holding(name)
	local hold = hold_named[name]
	if hold.remaining <= 0 then
		return false
	end

	log_detail(string.format("[hold] %s quiet, holding %s for %.1fs more", name, name, hold.remaining))
	active_hold = name
	return true
end

-- Every music_objective value but last stand's is the music of a mission event, for example "kill_event" or "fortification_event".
-- Operations count as one event from start to end.
-- Some events clear the group for a few seconds between their stages, such as Cargo's end event, which the hold covers.
-- With Event Hordes Keep Event on, an event goes on after the game clears its music while its hordes are still after the team.
-- Some events are several objectives in a row, such as Warren 6-19's gauntlet, and the game clears its music between them.
local function is_event_active(mod)
	if (music_objective ~= nil and music_objective ~= "None" and music_objective ~= LAST_MAN_STANDING) or mission_is_operation then
		return true
	end
	return event_kind ~= nil and is_event_horde_near and mod:get("event_hordes_keep_event") == true
end

-- The category the game's objectives give the event now, "mid_event" or "end_event", read where the event_category group reads it, or nil.
-- The game updates its state groups in no fixed order, so the group can report it a moment after music_objective.
local function objective_event_category()
	local extension_manager = Managers and Managers.state and Managers.state.extension
	if not (extension_manager and extension_manager:has_system("mission_objective_system")) then
		return nil
	end
	local ok, category = pcall(function()
		return extension_manager:system("mission_objective_system"):objective_event_type()
	end)
	return ok and category or nil
end

-- Whether Event plays for the kind of event running now, by its setting in Event Music.
-- An Operation is one event from start to end, so its stages and escape are of its kind.
-- An end event can clear its category before its last stage is over, so the end lasts through the event and its hold.
-- An objective the game marks as neither is a mid event.
local function event_kind_plays(mod)
	local setting_id = "mid_event_music"
	if mission_is_operation then
		setting_id = "operation_event_music"
	elseif event_kind == "escape_event" then
		setting_id = "escape_event_music"
	elseif event_is_end then
		setting_id = "end_event_music"
	end
	return mod:get(setting_id) ~= false
end

-- Combat is a fight near the player, as follow_fight_near, on_held, and start_combat_at tell it, not the game's own combat state.
-- That state turns on for any enemy that targets the player, however far away, and drops out in mid-fight lulls.
local function is_combat_active()
	return is_fight_near or is_held or is_hit_now
end

-- Whether a context borrows its fallback's folders, as situation_folders.lua tells from the files, through Context.set_borrowing().
local borrows_folders = function() return false end

-- Whether one of a context's folders has songs to play, as situation_folders.lua tells from the files, through Context.set_has_songs().
local has_songs = function() return false end

local under_menu = nil -- The situation Menu plays over while it has taken over, or nil.
local without_menu = nil -- The situation that resolved last with no regard to an open menu, or nil, also while Menu has not taken over.
local under_menu_listeners = {}
local intensity_listeners = {}
local named_menu_views = "" -- The views that named the open menu at the last update, joined into one text.

local VIEWS_PATH = "scripts/ui/views/views"

-- A cutscene video reports its state where a menu would, but it is a cutscene, so it counts as no menu.
local function is_menu_open()
	return menu_state ~= nil and menu_state ~= "None" and not CUTSCENE_GAME_STATES[menu_state]
		and not SCORE_SCREEN_GAME_STATES[music_game_state]
end

-- The views that name the open menu for Menu's override folders, topmost first.
-- They are the open views that declare the menu's state, as the game's own view settings list them.
-- A vendor's tabs open as views of their own above its background view, so the background view names the vendor through all its tabs.
-- The Esc menu stays open under the menus opened from it, such as the Operative Menu, so each of those names its menu too.
-- A view a game update adds names its menu too, since the game's own list says which state each view declares.
local function menu_views()
	local names = {}
	local ui = Managers and Managers.ui
	if not ui or not ui.active_views then
		return names
	end

	local loaded, views = pcall(require, VIEWS_PATH)
	if not loaded or type(views) ~= "table" then
		return names
	end

	local open_views = ui:active_views() or {}
	for index = #open_views, 1, -1 do
		local settings = views[open_views[index]]
		local states = settings and settings.wwise_states
		if states and states.options == menu_state then
			names[#names + 1] = open_views[index]
		end
	end
	return names
end

-- True while a menu is open and Menu plays something of its own: its songs, the game's music, or silence.
-- Set to Custom with no songs, it leaves the situation underneath playing, as if no menu were open.
local function menu_takes_over(mod)
	if not is_menu_open() then
		return false
	end

	local source = mod:get("source_menu")
	return source == "game" or source == "silence" or has_songs("menu")
end

-- True when the context is set to Skip, so resolve() passes it over for the one ranked below.
-- A context that borrows its fallback's folders follows its fallback's choice, so it is passed over while its fallback is skipped.
local function is_skipped(mod, context_name)
	if not Contexts.can_skip(context_name) then
		return false
	end

	local source = mod:get("source_" .. context_name)
	if source == "skip" then
		return true
	end

	local fallback = Contexts.fallback(context_name)
	local follows_fallback = source ~= "game" and source ~= "silence" and fallback ~= nil and borrows_folders(context_name)
	return follows_fallback and is_skipped(mod, fallback)
end

local skipped_now = {} -- The skipped contexts whose state was active at the last resolve, highest first.

-- True when the context's state is active and it is not skipped, so it is the one to resolve.
-- An active context that is skipped is remembered, so the debug overlay can name it.
local function takes_over(mod, context_name, is_active)
	if not is_active then
		return false
	end

	if is_skipped(mod, context_name) then
		skipped_now[#skipped_now + 1] = context_name
		return false
	end

	return true
end

local function is_expedition_fight_active()
	return EXPEDITION_FIGHT_STATES[music_combat] == true
end

hold_named.event.is_active = is_event_active
hold_named.horde.is_active = is_horde_active
hold_named.combat.is_active = is_combat_active
hold_named.expedition_combat.is_active = is_expedition_fight_active

-- The game modes a mission template names, by the game's name for each.
local TEMPLATE_MODES = { expedition = "expeditions", survival = "mortis_trials" }

-- The game mode of a Havoc run, which no mission template names.
local HAVOC_MODE = "havoc"

-- The game mode a mission template names: "expeditions" or "mortis_trials", else nil.
local function template_mode(template)
	return template and TEMPLATE_MODES[template.game_mode_name]
end

-- The game's data on the mission the player is in or on the way to, or an empty table when there is none.
-- The client gets it from the mission server before the level loads, since the game loads the level by it.
local function read_mechanism_data()
	local mechanism = Managers and Managers.mechanism
	if not mechanism or not mechanism.mechanism_data then
		return {}
	end

	local ok, data = pcall(mechanism.mechanism_data, mechanism)
	return ok and type(data) == "table" and data or {}
end

-- The template called `name` in the game's settings file at `path`, or nil when there is none.
-- The file is loaded here, under pcall, so a change in the game's files costs only what the template tells, never the mod's start.
local function read_template(path, name)
	local ok, templates = pcall(require, path)
	local template = ok and type(templates) == "table" and name and templates[name]
	return type(template) == "table" and template or nil
end

-- The game mode of the mission whose template this is, "havoc" during a Havoc run, else nil.
-- Havoc changes no music state and uses the ordinary templates, so it is told apart by its data in the mechanism data.
local function read_mode(template)
	local mode = template_mode(template)
	if mode then
		return mode
	end

	-- An empty text is no Havoc run, as in the game's own check when it marks a Havoc run for its crash reports.
	local havoc_data = read_mechanism_data().havoc_data
	if havoc_data and havoc_data ~= "" then
		return HAVOC_MODE
	end

	return nil
end

-- Returns the current mission's name, whether its template is the hub, whether it is an Operation, and its template.
-- Returns nil, false, false, nil before a level has loaded.
local function read_mission()
	local game_state = Managers and Managers.state
	local mission_manager = game_state and game_state.mission

	if not mission_manager then
		return nil, false, false, nil
	end

	local ok, name = pcall(mission_manager.mission_name, mission_manager)

	if not ok or not name then
		return nil, false, false, nil
	end

	local template_ok, template = pcall(mission_manager.mission, mission_manager)
	template = template_ok and type(template) == "table" and template or nil

	return name, template ~= nil and template.is_hub == true, template ~= nil and template.mission_type == "operations", template
end

-- The mission a trip into a mission leads to, and its template, from the game's mechanism data, else nil.
-- In the hub, the data names the hub, which leads nowhere.
local function read_upcoming_mission()
	local name = read_mechanism_data().mission_name
	local template = read_template("scripts/settings/mission/mission_templates", name)
	if not template or template.is_hub then
		return nil, nil
	end

	return name, template
end

-- Wwise reports "None" as a string, not as nil.
local function has_no_zone()
	return music_zone == nil or music_zone == "None"
end

-- Some missions never report a zone, so a "mission" game state with no zone still counts as a mission.
-- It does not count while the hub is loaded, since leaving the hub clears the zone a moment before the game state changes.
-- Nor does it count with no mission loaded, since leaving for character select unloads the hub a few seconds before that change.
local function is_zoneless_mission()
	return has_no_zone() and music_game_state == "mission" and not mission_outcome and mission_name ~= nil and not mission_is_hub
end

local function resolve(mod)
	active_hold = nil
	skipped_now = {}

	-- A cutscene is its own situation, whatever zone or outcome is still set.
	if CUTSCENE_GAME_STATES[music_game_state] then
		return "cutscene"
	end

	-- The menus come before the outcome, since a mission's end always passes a loading screen before them.
	if MENU_CONTEXTS[music_game_state] then
		return MENU_CONTEXTS[music_game_state]
	end

	-- Victory and defeat are checked before the boss signals, since a wipe can leave a boss encounter open.
	if mission_outcome then
		return MISSION_OUTCOME_CONTEXTS[mission_outcome]
	end

	-- A loading screen clears the outcome, so the loading screen after a mission's end gets here too.
	-- The game reports the briefing as a state of its own, also when joining a mission in progress.
	-- So every other loading screen is plain loading, wherever it leads.
	if LOADING_GAME_STATES[music_game_state] then
		return music_game_state == "mission_briefing" and "mission_briefing" or "loading"
	end

	-- Havoc's reward screen in the hub reports the preparation screen's state too, but the player is still at the terminal.
	-- Leaving the hub clears its zone before the preparation screen opens, so the zone tells the two apart.
	if PREPARATION_GAME_STATES[music_game_state] then
		return music_zone == "hub" and "hub" or "mission_preparation"
	end

	if music_game_state == "mission_intro" then
		return "mission_intro"
	end

	if not IN_WORLD_GAME_STATES[music_game_state] then
		return nil
	end

	-- The Meat Grinder is where players try out loadouts and songs, so its own setting decides what it resolves.
	if mission_name == MEAT_GRINDER_MISSION then
		local mode = mod:get("source_meat_grinder")
		if mode == "situation" then
			-- A stored situation the catalog no longer has resolves none, so the game's music plays.
			-- A skipped one follows the mission instead, as with Like a Mission, so Skip means the same everywhere.
			local situation = mod:get("meat_grinder_situation")
			if not MEAT_GRINDER_SITUATIONS[situation] then
				return nil
			end
			if not is_skipped(mod, situation) then
				return situation
			end
		elseif mode ~= "mission" then
			-- Silence and the Meat Grinder folder last through every fight with the dummies.
			return "meat_grinder"
		end
	end

	-- The Mission Terminal and matchmaking only refine where the player is, so with no level loaded, the player is still at character select.
	-- The game reports them there when it is reached from character select, as other mods allow.
	if MISSION_SEARCH_GAME_STATES[music_game_state] and mission_name == nil and has_no_zone() then
		return "character_select"
	end

	-- No zone outside a zoneless mission means the player is between levels, as when leaving the hub clears its zone first.
	-- This comes before the boss signals, since `music_combat` can stay at "boss" after a level ends.
	-- The Meat Grinder's boss dummies leave it so.
	if has_no_zone() and not is_zoneless_mission() then
		return nil
	end

	-- Only the zone tells the hub from a mission, since `music_game_state` is "mission" in both.
	-- It wins over every mission state, since quitting mid-event or mid-last-stand can leave `music_objective` set.
	if music_zone == "hub" then
		return "hub"
	end

	-- From here on, a ranked context set to Skip is passed over, so the check below it resolves instead.
	-- A skipped context's hold does not keep it either.
	-- Spectating comes first, in Mortis Trials and Expeditions too, since you take no part in the mission while you spectate.
	if takes_over(mod, "spectating", is_spectating) then
		return "spectating"
	end

	if takes_over(mod, "last_stand", music_objective == LAST_MAN_STANDING) then
		return "last_stand"
	end

	-- Mortis Trials sets `music_objective` for its waves, objective rounds, and final win, and clears it for the breaks.
	-- Bosses, hordes, and combat change neither, since nearly every wave brings bosses.
	if music_zone == MORTIS_TRIALS_ZONE then
		local in_wave = music_objective ~= nil and music_objective ~= "None"
		return takes_over(mod, "mortis_trials_wave", in_wave) and "mortis_trials_wave" or "mortis_trials_break"
	end

	-- An Expedition's extraction is its finale, so it ranks like an event, below a last stand.
	if takes_over(mod, "expedition_extraction", music_combat == "extraction") then
		return "expedition_extraction"
	end

	-- An event wins over bosses, so a scripted boss fight stays on Event.
	-- Operations script their music across the whole mission, in stages with short gaps between them, so each is one long event.
	-- An event of a kind set not to play Event falls to the checks below, and its hold keeps no Event either.
	local event_plays = event_kind_plays(mod)
	if takes_over(mod, "event", is_event_active(mod) and event_plays) then
		start_hold(mod, "event")
		return "event"
	end

	if not is_skipped(mod, "event") and event_plays and holding("event") then
		return "event"
	end

	if music_combat ~= nil and not KNOWN_COMBAT_STATES[music_combat] then
		report_unknown_state("music_combat", music_combat, "the game's music plays")
		return nil
	end

	if takes_over(mod, "boss", is_boss_active(mod)) then
		return "boss"
	end

	-- A boss that is near outranks a horde, as in the game's own combat check.
	if takes_over(mod, "boss_near", is_boss_near(mod)) then
		return "boss_near"
	end

	if has_no_zone() and resolved_context == nil then
		log_detail(string.format("[zoneless] music_zone=%s with music_game_state=%s, treating as a mission", tostring(music_zone), tostring(music_game_state)))
	end

	-- A skipped horde falls to the combat check below, which counts its enemies like any others.
	if takes_over(mod, "horde", is_horde_active(mod)) then
		start_hold(mod, "horde")
		-- Once the horde hold runs out, the plain combat state decides, with no combat hold left over from before the horde.
		hold_named.combat.remaining = 0
		return "horde"
	end

	if not is_skipped(mod, "horde") and holding("horde") then
		return "horde"
	end

	if takes_over(mod, "combat", is_combat_active()) then
		start_hold(mod, "combat")
		return "combat"
	end

	if not is_skipped(mod, "combat") and holding("combat") then
		return "combat"
	end

	if takes_over(mod, "expedition_combat", is_expedition_fight_active()) then
		start_hold(mod, "expedition_combat")
		return "expedition_combat"
	end

	if not is_skipped(mod, "expedition_combat") and holding("expedition_combat") then
		return "expedition_combat"
	end

	if music_combat == "safe_room" then
		return "expedition_safe_room"
	end

	return "explore"
end

-- The intensity reported now for the intensity named `name`, "high", "low", or nil when neither is.
-- Under Enemies Near, the horde's comes from the same count that starts it, high from High Intensity Enemies of one kind.
local function reported_intensity(mod, name)
	if name ~= "horde" then
		return event_intensity
	end
	if mod:get("horde_follows") ~= "near" then
		return HORDE_INTENSITIES[fight_state()]
	end
	if not is_horde_near then
		return nil
	end
	return horde_near_count >= mod:get("horde_high_enemies") and "high" or "low"
end

-- Keeps the intensity named `name` by what the game reports while `situation` is one of its situations, even under Menu.
-- It tells the listeners of a change.
-- A rise to high follows at once, and a drop to low only once its hold has passed since the game reported low.
local function follow_intensity(mod, name, situation)
	local intensity = INTENSITIES[name]
	local value = nil
	if intensity.situations[situation] then
		local reported = reported_intensity(mod, name)
		value = intensity.value
		if reported == "high" then
			value = "high"
			intensity.drop_seconds = nil
		elseif intensity.value ~= "high" then
			value = reported or intensity.value
		elseif reported == "low" and not intensity.drop_seconds then
			intensity.drop_seconds = mod:get(intensity.hold_setting_id) or 0
		end
		if value == "high" and intensity.drop_seconds and intensity.drop_seconds <= 0 then
			value = "low"
			intensity.drop_seconds = nil
		end
	else
		intensity.drop_seconds = nil
	end
	if value == intensity.value then
		return
	end

	intensity.value = value
	-- Under Enemies Near, the horde's line names the count it follows, which no other line logs as it changes.
	local count_text = ""
	if name == "horde" and value and mod:get("horde_follows") == "near" then
		count_text = string.format(", %d enemies of one horde within %d m are after %s", horde_near_count,
			mod:get("horde_distance_meters"), mod:get("horde_counts_for") == "you" and "you" or "the team")
	end
	log_detail(string.format("[%s] intensity %s%s", name, tostring(value), count_text))
	for _, listener in ipairs(intensity_listeners) do
		local ok, err = pcall(listener, name, value)
		if not ok then
			listener_failed("could not follow a change in the " .. name .. "'s intensity", err)
		end
	end
end

local function recompute(mod)
	local new_context = resolve(mod)
	for name in pairs(INTENSITIES) do
		follow_intensity(mod, name, new_context)
	end

	-- The situation underneath still resolves while Menu plays over it, so its holds and states keep up, and Menu knows what it silences.
	-- It is set before Menu decides, since Menu's override folders that name it decide whether Menu has songs.
	local previous_under_menu = under_menu
	under_menu = new_context
	without_menu = new_context
	if menu_takes_over(mod) then
		new_context = "menu"
	else
		under_menu = nil
	end
	if new_context == "menu" and resolved_context == "menu" and under_menu ~= previous_under_menu then
		for _, listener in ipairs(under_menu_listeners) do
			local ok, err = pcall(listener, under_menu)
			if not ok then
				listener_failed("could not follow a change under the menu", err)
			end
		end
	end

	-- An event's kind lasts until the event and its hold are over, so a cutscene in the middle of it keeps it for its return.
	-- The game does not set music_objective again after such an interruption, so the kind would not come back on its own.
	-- The category starts the next event as the game reports it, since it can arrive a moment before the event's music_objective.
	if not is_event_active(mod) and hold_named.event.remaining == 0 then
		event_kind = nil
		event_is_end = event_category == "end_event"
	end
	-- An Expedition fight's level lasts through its hold the same way, so a lull does not switch to the main folder.
	if not is_expedition_fight_active() and hold_named.expedition_combat.remaining == 0 then
		expedition_fight_level = nil
	end

	if new_context == resolved_context then
		return
	end

	local old_context = resolved_context
	resolved_context = new_context

	-- A boss window can stay open under other music, such as an event, where its breed says nothing about what plays.
	local boss_breed = resolved_context == "boss" and current_boss_breed(mod) or nil

	for _, listener in ipairs(change_listeners) do
		local ok, err = pcall(listener, resolved_context, old_context, boss_breed)
		if not ok then
			listener_failed("could not switch the music for a change in the game", err)
		end
	end
end

-- ###########################################################################
-- The moment a context plays in
-- ###########################################################################

-- The name of the cutscene playing now, such as "path_of_trust_03", from the game's cutscene system, or nil.
local function cutscene_name()
	local extension_manager = Managers and Managers.state and Managers.state.extension
	if not extension_manager or not extension_manager:has_system("cinematic_scene_system") then
		return nil
	end
	local ok, name = pcall(function()
		return extension_manager:system("cinematic_scene_system"):current_cinematic_name()
	end)
	return ok and name ~= "none" and name or nil
end

-- The game's own name for the moment `context_name` plays in now, or nil where the game names none.
-- Hordes get none, since every horde starts at "horde_high" and drops to "horde_low" as it thins out.
local function moment_kind(mod, context_name)
	if context_name == "cutscene" then
		return cutscene_name()
	elseif context_name == "event" then
		return event_kind
	elseif context_name == "boss" then
		return current_boss_breed(mod)
	elseif context_name == "boss_near" then
		local boss = first_near_boss(mod)
		return boss and boss.breed
	elseif context_name == "mortis_trials_wave" then
		-- The Meat Grinder's One Situation plays a wave while none runs, when the group is "None".
		return music_objective ~= "None" and music_objective or nil
	elseif context_name == "expedition_combat" then
		return expedition_fight_level
	end

	local moments = MOMENT_GAME_STATES[context_name]
	if moments and state_moment and moments[state_moment] then
		return state_moment
	end
	return nil
end

-- ###########################################################################
-- Following the game's music states
-- ###########################################################################

-- A group caught up with its value unchanged, after a load or Context.relearn(), has no real previous value to show.
local function describe_transition(group_name, from, to)
	if from == to then
		return string.format("[raw] %s: %s, read again", group_name, tostring(to))
	end

	return string.format("[raw] %s: %s -> %s", group_name, tostring(from), tostring(to))
end

-- Tracks a real transition of a state group, after the game has set it.
local function track_transition(mod, group_name, current, new_state)
	learned_groups[group_name] = true

	if group_name == "music_combat" then
		music_combat = new_state
		log_detail(describe_transition(group_name, current, new_state))
		if EXPEDITION_FIGHT_STATES[new_state] then
			expedition_fight_level = new_state
		end
	elseif group_name == "music_zone" then
		log_detail(describe_transition(group_name, music_zone, new_state))

		-- Catching up after a load or Context.relearn() is not a zone change, so it keeps the outcome and the boss windows.
		local zone_changed = music_zone ~= nil and new_state ~= music_zone
		music_zone = new_state

		if zone_changed then
			-- A real zone means a new level has started, which ends the previous mission's outcome.
			-- The score screen sets the zone to "None", so that case keeps the outcome.
			if not has_no_zone() then
				mission_outcome = nil
			end

			-- A real zone change clears both boss signals, since either can get stuck on its own.
			-- The tracked combat state corrects itself on the next transition, and a boss window still open keeps the boss active.
			music_combat = nil
			combat_under_boss = nil
			open_bosses = {}
			near_bosses = {}
			finished_bosses = {}
			-- The next read of the enemies starts the fight again if one goes on.
			is_fight_near = false
			is_horde_near = false
			horde_near_count = 0
			is_event_horde_near = false
			is_held = false
			-- A new zone starts fresh, not partway through the last hold.
			for _, hold in ipairs(HOLDS) do
				hold.remaining = 0
			end
		end
	elseif group_name == "music_game_state" then
		log_detail(describe_transition(group_name, current, new_state))
		music_game_state = new_state
		-- Victory and Defeat play on through such a value, and an open menu can play over it, so the line promises no music.
		if not KNOWN_GAME_STATES[new_state] then
			report_unknown_state(group_name, new_state, "it names no situation")
		end

		if MOMENT_GAME_STATE_NAMES[new_state] then
			state_moment = new_state
			state_moment_grace = 0
		elseif state_moment and state_moment_grace == 0 then
			state_moment_grace = MOMENT_GRACE_SECONDS
		end

		-- A loading screen that ends in "mission" has reached its level, such as when joining a mission in progress.
		-- Catching up inside a level ends the trip too, since its arrival can pass while the mod is off.
		-- The Mission Terminal comes before every "mission_ready", so a ready that was taken back does not linger.
		-- In the hub, "loadout" is Havoc's reward screen, which starts no trip.
		local arrived = new_state == "mission" and (current == "loading" or current == "mission")
		local is_preparing = new_state == "loadout" and music_zone ~= "hub"
		if new_state == "mission_ready" or is_preparing or new_state == "mission_briefing" then
			heading_to_mission = true
		elseif new_state == "mission_board" or ARRIVAL_GAME_STATES[new_state] or arrived then
			heading_to_mission = false
		end

		-- Any next state, such as the loading screen, shows how the matchmaking ended, so the wait stops.
		if current == "mission_ready" and new_state == "mission" then
			matchmaking_pass_seconds = MATCHMAKING_PASS_SECONDS
		else
			matchmaking_pass_seconds = 0
		end

		-- The state returns to "mission" between victory or defeat and the next loading screen.
		-- So within this group, only a loading screen or a mission intro clears the outcome.
		if new_state == "victory" or new_state == "game_score_win" then
			mission_outcome = "victory"
		elseif new_state == "defeat" or new_state == "game_score_lose" then
			mission_outcome = "defeat"
		elseif new_state == "loading" or new_state == "mission_intro" or MENU_CONTEXTS[new_state] then
			-- A menu after a mission's end means the mission is over, as when a mod returns the player to character select.
			-- Otherwise the outcome plays again from its start once the game leaves the menu.
			mission_outcome = nil
		end

		-- A zoneless mission can follow another level with no zone change, which would otherwise keep a stale window open.
		if new_state == "loading" then
			open_bosses = {}
			near_bosses = {}
			finished_bosses = {}
		end
	elseif group_name == "music_objective" then
		log_detail(describe_transition(group_name, current, new_state))
		music_objective = new_state
		if new_state ~= "None" and new_state ~= LAST_MAN_STANDING then
			event_kind = new_state
			if objective_event_category() == "end_event" then
				event_is_end = true
			end
		end
	elseif group_name == "options" then
		log_detail(describe_transition(group_name, current, new_state))
		menu_state = new_state
	else
		local expedition_only = group_name == "expeditions_intensity"
			and (EXPEDITION_ONLY_COMBAT_STATES[new_state] or EXPEDITION_ONLY_COMBAT_STATES[current])
		if LOGGED_ONLY_STATE_GROUPS[group_name] or expedition_only then
			log_detail(describe_transition(group_name, current, new_state))
		end

		if group_name == "event_intensity" then
			event_intensity = new_state ~= "None" and new_state or nil
			-- It decides no context, but it names override folders, and resolving follows it into the event's held intensity.
			recompute(mod)
			return
		elseif group_name == "event_category" then
			event_category = new_state ~= "None" and new_state or nil
			if event_category == "end_event" then
				event_is_end = true
			end
			-- It decides whether the event's kind plays Event.
			recompute(mod)
			return
		end

		-- expeditions_intensity decides no context, but its listeners still need it, since the silencing forces it with music_combat.
		if group_name ~= "expeditions_intensity" then
			return
		end
	end

	for _, listener in ipairs(state_listeners) do
		local ok, err = pcall(listener, group_name, new_state)
		if not ok then
			listener_failed("could not follow a change of the game's music state", err)
		end
	end

	if group_name ~= "expeditions_intensity" then
		recompute(mod)
	end
end

-- The game's music parameters as its combat check sees them, but with no boss near.
local function without_boss_check(parameters)
	return setmetatable({ boss_near = function() return false end }, {
		__index = function(_, key)
			local field = parameters[key]
			if type(field) == "function" then
				return function(_, ...) return field(parameters, ...) end
			end
			return field
		end,
	})
end

local reported_under_boss_failure = false

-- What the game's combat check `check` reports for `combat_group` with its boss check left out, or nil when that fails.
-- It is the game's own check, so the mod follows the game's rules for combat and hordes instead of copying them.
local function check_without_boss(check, combat_group)
	local proxy = setmetatable({ _music_parameter_extension = without_boss_check(combat_group._music_parameter_extension) }, { __index = combat_group })
	local ok, state = pcall(check, proxy)
	if ok then
		return state
	end
	if not reported_under_boss_failure then
		reported_under_boss_failure = true
		log("[context] could not read the combat under the game's boss state: " .. tostring(state))
	end
	return nil
end

-- Follows the combat under the boss state, as the game's combat check reports it on every tick.
-- Leaving the boss state is a transition of music_combat itself, which resolves again, so only a change under it does so here.
local function track_combat_under_boss(mod, state)
	if state == combat_under_boss then
		return
	end

	log_detail(string.format("[raw] music_combat under boss: %s -> %s", tostring(combat_under_boss), tostring(state)))
	combat_under_boss = state
	if music_combat == "boss" then
		recompute(mod)
	end
end

-- Hands the game's own return values back through the hook, so the hook stays invisible to the game.
local function after_set_state(mod, group_name, current, new_state, is_transition, ...)
	if is_transition then
		track_transition(mod, group_name, current, new_state)
	end

	return ...
end

-- ###########################################################################
-- Following the fight near the player
-- ###########################################################################

-- Whether `enemy` is within `meters` of the player and after the team, or after the player when `is_only_you`.
local function is_counted(enemy, meters, is_only_you)
	return enemy.distance <= meters and (enemy.targets_you or not is_only_you)
end

-- Whether the enemies of a group of `kind`, as Hordes.kind_of names it, count toward a horde by the Horde Music settings.
local function counts_as_horde(mod, kind)
	if kind == "horde" then
		return true
	elseif kind == "hounds" then
		return mod:get("horde_hound_packs")
	elseif kind == "patrol" then
		return mod:get("horde_patrols")
	end
	return false
end

-- Whether a horde is near by the Horde Music settings, from one read of the enemies.
-- It starts once at least Horde Enemies of one kind are within the Horde Distance, outside an Expedition.
-- Each kind counts on its own, so a few hounds and a few horde enemies together start no horde.
-- It goes on until none of the counted kinds are left within that distance, so the last few enemies of a horde still play Horde.
-- Returns whether it is near, and the count of the largest kind for the log.
local function read_horde_near(mod, enemies)
	if enemies == false or mission_mode == "expeditions" then
		return false, 0
	end

	local horde_distance = mod:get("horde_distance_meters")
	local is_only_you = mod:get("horde_counts_for") == "you"
	local counts_by_kind = {}
	local largest_count = 0
	for _, enemy in ipairs(enemies) do
		if counts_as_horde(mod, enemy.kind) and is_counted(enemy, horde_distance, is_only_you) then
			counts_by_kind[enemy.kind] = (counts_by_kind[enemy.kind] or 0) + 1
			largest_count = math.max(largest_count, counts_by_kind[enemy.kind])
		end
	end

	local enemies_needed = is_horde_near and 1 or mod:get("horde_enemies")
	return largest_count >= enemies_needed, largest_count
end

-- Follows whether a horde is near, and how many of its enemies are, for Horde Detection at Enemies Near.
-- Returns true when the context or the horde's intensity can change by it.
local function follow_horde_near(mod, enemies)
	local intensity_before = reported_intensity(mod, "horde")
	local was_near = is_horde_near
	is_horde_near, horde_near_count = read_horde_near(mod, enemies)

	-- Only the setting in use decides the music, so only then is the change logged and resolved.
	local is_changed = is_horde_near ~= was_near and mod:get("horde_follows") == "near"
	if is_changed then
		log_detail(string.format("[horde] %s, %d enemies of one horde within %d m are after %s",
			is_horde_near and "started" or "quiet", horde_near_count, mod:get("horde_distance_meters"),
			mod:get("horde_counts_for") == "you" and "you" or "the team"))
	end

	-- A count that crosses High Intensity Enemies changes the horde's intensity, which resolving follows.
	return is_changed or reported_intensity(mod, "horde") ~= intensity_before
end

-- Follows whether an event's hordes are near, by Event Music's own Counts For and distance, for Event Hordes Keep Event.
-- Returns true when that changed.
local function follow_event_hordes_near(mod, enemies)
	local event_horde_distance = mod:get("event_horde_distance_meters")
	local is_only_you = mod:get("event_horde_counts_for") == "you"
	local count = 0
	for _, enemy in ipairs(enemies or {}) do
		if enemy.kind == "event_horde" and is_counted(enemy, event_horde_distance, is_only_you) then
			count = count + 1
		end
	end

	local is_near_now = mission_mode ~= "expeditions" and count > 0
	if is_near_now == is_event_horde_near then
		return false
	end

	is_event_horde_near = is_near_now
	-- It logs only while it can keep an event, so the log shows the hordes that decide the music.
	if event_kind ~= nil and mod:get("event_hordes_keep_event") then
		log_detail(string.format("[event] %s, %d enemies of the event's hordes within %d m are after %s",
			is_event_horde_near and "hordes near" or "hordes gone", count, event_horde_distance, is_only_you and "you" or "the team"))
	end
	return true
end

-- Follows whether a fight is near, and keeps its enemies for the debug overlay.
-- A fight starts once at least Combat Enemies of them are within the Combat Distance, outside an Expedition.
-- With Counts For set to Only You, only the enemies after the player count.
-- It goes on until none of them are left within that distance, so the last few enemies of a fight still play Combat.
-- Returns true when that changed.
local function follow_fight_near(mod, enemies)
	local combat_distance = mod:get("combat_distance_meters")
	local is_only_you = mod:get("combat_counts_for") == "you"
	local count, after_you, nearest = 0, 0, nil
	for _, enemy in ipairs(enemies or {}) do
		if is_counted(enemy, combat_distance, is_only_you) then
			count = count + 1
			nearest = math.min(nearest or enemy.distance, enemy.distance)
			if enemy.targets_you then
				after_you = after_you + 1
			end
		end
	end
	enemies_near = enemies and { count = count, after_you = after_you, nearest = nearest, meters = combat_distance } or nil

	local enemies_needed = is_fight_near and 1 or mod:get("combat_enemies")
	local is_near_now = mission_mode ~= "expeditions" and count >= enemies_needed
	if is_near_now == is_fight_near then
		return false
	end

	is_fight_near = is_near_now
	log_detail(string.format("[fight] %s, %d enemies within %d m are after %s",
		is_fight_near and "started" or "quiet", count, combat_distance, is_only_you and "you" or "the team"))
	return true
end

-- Starts combat for a hit, a dodge, or a suppressing shot, outside an Expedition, and the combat hold keeps it.
-- It lasts no time of its own, so with no combat hold it starts nothing.
-- One on a teammate counts when `distance` is within Combat Distance and Counts For is Your Team.
-- `describe()` names it for the log, and is only called when it starts combat.
local function start_combat_at(mod, on_you, distance, describe)
	if music_zone == "hub" or mission_mode == "expeditions" or mod:get("combat_hold_seconds") == 0 then
		return
	end
	if not on_you and (mod:get("combat_counts_for") == "you" or distance > mod:get("combat_distance_meters")) then
		return
	end
	-- A fight near the player already keeps combat active, so a hit, a dodge, or a shot during it changes nothing.
	if is_fight_near then
		return
	end

	local context_before = resolved_context
	is_hit_now = true
	recompute(mod)
	is_hit_now = false

	-- A fight brings many hits, dodges, and shots a second, so only the one that starts combat is logged.
	if resolved_context == "combat" and context_before ~= "combat" then
		log_detail("[fight] started by " .. describe())
	end
end

-- ###########################################################################
-- Public API
-- ###########################################################################

-- The listener receives (new_context, old_context, boss_breed_or_nil) whenever the resolved context changes.
-- The breed is only given when the new context is boss.
function Context.on_change(listener)
	change_listeners[#change_listeners + 1] = listener
end

function Context.current()
	return resolved_context
end

-- Why no context resolves now, for the debug overlay: "unknown_state", else nil.
function Context.idle_reason()
	if resolved_context then
		return nil
	end

	local is_combat_unknown = music_combat ~= nil and not KNOWN_COMBAT_STATES[music_combat]
	local is_game_state_unknown = music_game_state ~= nil and not KNOWN_GAME_STATES[music_game_state]
	return (is_combat_unknown or is_game_state_unknown) and "unknown_state" or nil
end

-- The name of the hold that keeps the current context, such as "combat", its seconds left, and its full length, or nil.
function Context.hold()
	if not active_hold then
		return nil
	end
	local hold = hold_named[active_hold]
	return active_hold, hold.remaining, hold.length or hold.remaining
end

-- The skipped contexts whose state is active, highest first, as a new list.
function Context.skipped()
	return { unpack(skipped_now) }
end

-- The conditions that hold for `context_name`'s override folders right now, most specific first.
-- They are the moment's kind, the event's or the horde's intensity, the mission's code, its circumstances' names, and the game mode.
-- A context the catalog marks as belonging to no one mission gets only the moment's kind.
-- Menu gets the open views that declare the menu's state, topmost first, the menu's state, and the situation underneath.
-- situation_folders.lua ranks the folders by them, through override_folders.lua.
function Context.override_keys(mod, context_name)
	local keys = {}

	-- Menu's folders are named after the open views, the menu's state, and the situation underneath, in that order.
	if Contexts.is_on_top(context_name) then
		if is_menu_open() then
			for _, view_name in ipairs(menu_views()) do
				keys[#keys + 1] = view_name
			end
			keys[#keys + 1] = menu_state
			-- An open menu can have a folder for the situation underneath before Menu has any songs to take over with.
			keys[#keys + 1] = without_menu
		else
			keys[#keys + 1] = under_menu
		end
		return keys
	end

	keys[#keys + 1] = moment_kind(mod, context_name)

	local context = Contexts.get(context_name)
	if context and context.mission_overrides == false then
		return keys
	end

	for _, intensity in pairs(INTENSITIES) do
		if intensity.value and intensity.situations[context_name] then
			keys[#keys + 1] = intensity.value .. "_intensity"
		end
	end

	if mission_name and not mission_is_hub then
		keys[#keys + 1] = mission_name
	else
		keys[#keys + 1] = upcoming_mission
	end

	-- Only one of the two lists ever holds names, since a mission is no longer upcoming once its level names it.
	for _, names in ipairs({ circumstance_names, upcoming_circumstance_names }) do
		for _, name in ipairs(names) do
			keys[#keys + 1] = name
		end
	end
	keys[#keys + 1] = mission_mode or upcoming_mode

	return keys
end

-- What folder_names.lua needs from this module to list every override folder name:
--	* modes: the game modes' names, as a list.
--	* template_modes: the game mode's name by the game_mode_name of its mission templates.
--	* moments: the names of moments the mod knows without reading the game's files, as a set for each situation.
--	* cutscene_states: the game states of a cutscene, as a set.
--	* meat_grinder_mission: the Meat Grinder's mission code.
function Context.folder_names()
	local moments = {}
	local function add(situation, name)
		moments[situation] = moments[situation] or {}
		moments[situation][name] = true
	end

	for situation, states in pairs(MOMENT_GAME_STATES) do
		for state in pairs(states) do
			add(situation, state)
		end
	end
	for state in pairs(EXPEDITION_FIGHT_STATES) do
		add("expedition_combat", state)
	end
	for _, intensity in pairs(INTENSITIES) do
		for situation in pairs(intensity.situations) do
			add(situation, "high_intensity")
			add(situation, "low_intensity")
		end
	end

	local modes = { HAVOC_MODE }
	for _, mode in pairs(TEMPLATE_MODES) do
		modes[#modes + 1] = mode
	end

	return {
		modes = modes,
		template_modes = TEMPLATE_MODES,
		moments = moments,
		cutscene_states = CUTSCENE_GAME_STATES,
		meat_grinder_mission = MEAT_GRINDER_MISSION,
	}
end

-- True while the game shows a menu, such as the Esc menu, the Operative Menu, the Mission Terminal, or a vendor.
-- The score screen counts as none, since no player opens or closes it, and so does a cutscene video.
function Context.menu_open()
	return is_menu_open()
end

-- The situation Menu plays over while it has taken over, or nil.
function Context.under_menu()
	return under_menu
end

-- `listener(context_name)` is called when the situation under Menu changes while Menu stays.
function Context.on_under_menu_change(listener)
	under_menu_listeners[#under_menu_listeners + 1] = listener
end

-- The intensity named `name`, "horde" or "event": "high" or "low" while its situations play and the game has reported one, else nil.
function Context.intensity(name)
	return INTENSITIES[name].value
end

-- `listener(name, value)` is called with an intensity's name and its new value whenever Context.intensity() changes.
function Context.on_intensity_change(listener)
	intensity_listeners[#intensity_listeners + 1] = listener
end

-- Resolves again after a setting change.
function Context.refresh(mod)
	recompute(mod)
end

-- Makes the next value the game sets for every state group count as a change, so this module and its listeners catch up.
-- It is for when the hook missed changes, as while the mod is turned off, since DMF disables a mod's hooks then.
-- The next change it resolves is reported even if it matches the context from before.
function Context.relearn()
	learned_groups = {}
	resolved_context = nil
end

-- Register a function to call with the mission's name and template whenever the mission changes, before the context follows it.
-- Both are nil while no level is loaded.
function Context.on_mission_change(listener)
	mission_listeners[#mission_listeners + 1] = listener
end

-- Register a function to call, with no arguments, whenever one of the listeners above fails.
-- The failure and its error are already logged when it is called.
function Context.on_failure(listener)
	failure_listeners[#failure_listeners + 1] = listener
end

-- Register a function to call with the error when the game's boss events could not be registered, which nothing has logged yet.
function Context.on_boss_event_failure(listener)
	boss_event_failure_listeners[#boss_event_failure_listeners + 1] = listener
end

-- Register a function to call on every real transition of a music state group, after context.lua has tracked it.
-- The listener receives (group_name, new_state) for music_combat, music_zone, music_game_state, music_objective, and expeditions_intensity.
function Context.on_state_change(listener)
	state_listeners[#state_listeners + 1] = listener
end

-- Call once from the main mod file's top level.
-- `hook(class_name, method, handler)` installs the hooks, as DMF's mod:hook does.
-- `detail_logger`, if given, receives a line for every raw state transition and boss event.
-- `logger`, if given, receives the important lines, such as a music_combat value the mod does not know.
function Context.init(mod, hook, detail_logger, logger)
	log_detail = detail_logger or log_detail
	log = logger or log

	hook("WwiseStateGroupCombat", "_default_wwise_state", function(func, self)
		local state = func(self)
		track_combat_under_boss(mod, state == "boss" and check_without_boss(func, self) or nil)
		return state
	end)

	hook("WwiseGameSyncManager", "_set_state", function(func, self, group_name, new_state)
		local current = self._wwise_state_group_states and self._wwise_state_group_states[group_name]
		local is_transition = current ~= new_state or not learned_groups[group_name]

		return after_set_state(mod, group_name, current, new_state, is_transition, func(self, group_name, new_state))
	end)

	-- The game sends its boss extension with both events, so both lines can name the breed.
	local function breed_name_of(boss_extension)
		local breed = boss_extension and boss_extension._breed
		return breed and breed.name or "<unknown>"
	end

	local function is_weakened(boss_extension)
		return boss_extension ~= nil and boss_extension.is_weakened ~= nil and boss_extension:is_weakened() == true
	end

	-- Managers.event:register needs the callback as a string method name, looked up on the registered object.
	-- Passing a function registers without error, then crashes the game when the event fires.
	-- Several bosses can be open at once, so each unit has a window of its own.
	-- A window stays open until its own end event, which can come a few seconds after the boss has died.
	-- A repeated start for an open unit keeps its window as it is, and is not logged.
	-- The Meat Grinder's boss dummies repeat their start over and over.
	function mod:on_boss_start(unit, boss_extension)
		if unit and open_bosses[unit] then
			return
		end

		local breed_name = breed_name_of(boss_extension)
		local weakened = is_weakened(boss_extension)
		log_detail(string.format("[raw] boss_encounter_start breed=%s%s", breed_name, weakened and ", weakened" or ""))

		if unit then
			boss_open_order = boss_open_order + 1
			local kind = BossKinds.of(boss_extension and boss_extension._breed)
			open_bosses[unit] = { breed = breed_name, kind = kind, order = boss_open_order, weakened = weakened }
		end

		recompute(mod)
	end

	function mod:on_boss_end(unit, boss_extension)
		log_detail(string.format("[raw] boss_encounter_end breed=%s", breed_name_of(boss_extension)))

		if unit then
			open_bosses[unit] = nil
			near_bosses[unit] = nil
			finished_bosses[unit] = true
		end

		recompute(mod)
	end
end

-- The end is registered first, so a failure in between never leaves a boss fight that starts and cannot end.
local function register_boss_events(mod)
	Managers.event:register(mod, "boss_encounter_end", "on_boss_end")
	Managers.event:register(mod, "boss_encounter_start", "on_boss_start")
end

-- Call from the main mod file's mod.update.
-- Managers.event does not exist at mod-load time, so the boss callbacks are registered on the first tick where it does.
-- That is tried once, since a game update that broke it breaks it on every tick.
function Context.update(mod, dt)
	local current_mission_name, current_mission_is_hub, current_mission_is_operation, template = read_mission()

	-- The game stops reporting the mission once the score screen opens, and Victory and Defeat play on until the loading screen.
	-- No other mission can start before then, so the mission stays as it was, for the override folders of Victory and Defeat.
	if mission_outcome and mission_name then
		current_mission_name, current_mission_is_hub = mission_name, mission_is_hub
		current_mission_is_operation = mission_is_operation
	end

	-- The game mode and the circumstances are read once per mission.
	-- Leaving a mission clears the mechanism data while its level is still up, so a later read would drop both too early.
	if current_mission_name ~= mission_name then
		local is_in_mission = current_mission_name ~= nil and not current_mission_is_hub
		circumstance_names = is_in_mission and Circumstances.folder_names(read_mechanism_data()) or {}

		local current_mode = is_in_mission and read_mode(template) or nil
		if current_mode ~= mission_mode then
			log_detail(string.format("[mission] game mode: %s", tostring(current_mode or "ordinary")))
			mission_mode = current_mode
		end
	end

	if matchmaking_pass_seconds > 0 then
		matchmaking_pass_seconds = math.max(matchmaking_pass_seconds - dt, 0)
		if matchmaking_pass_seconds == 0 and heading_to_mission then
			heading_to_mission = false
			log_detail("[mission] matchmaking ended without a mission")
		end
	end

	-- The upcoming mission is only read on the way into a mission, before its level names it.
	local next_mission, next_template = nil, nil
	if heading_to_mission and (current_mission_name == nil or current_mission_is_hub) then
		next_mission, next_template = read_upcoming_mission()
	end

	local next_mode = next_mission and read_mode(next_template) or nil
	local next_circumstance_names = next_mission and Circumstances.folder_names(read_mechanism_data()) or {}
	local names_text = table.concat(next_circumstance_names, ", ")
	if next_mission ~= upcoming_mission or next_mode ~= upcoming_mode
		or names_text ~= table.concat(upcoming_circumstance_names, ", ") then
		upcoming_mission = next_mission
		upcoming_mode = next_mode
		upcoming_circumstance_names = next_circumstance_names

		if next_mission then
			log_detail(string.format("[mission] heading to %s, game mode: %s, circumstance names: %s",
				next_mission, upcoming_mode or "ordinary", names_text ~= "" and names_text or "none"))
		end
	end

	if current_mission_name ~= mission_name then
		for _, listener in ipairs(mission_listeners) do
			local ok, err = pcall(listener, current_mission_name, template)
			if not ok then
				listener_failed("could not follow a change of mission", err)
			end
		end
	end

	if current_mission_name ~= mission_name or current_mission_is_hub ~= mission_is_hub
		or current_mission_is_operation ~= mission_is_operation then
		mission_name = current_mission_name
		mission_is_hub = current_mission_is_hub
		mission_is_operation = current_mission_is_operation
		recompute(mod)
	end

	-- Moving between views of one kind of menu, such as from the Esc menu to the Operative Menu, changes no state.
	-- So the view is read on every update, and a new one resolves again, since its override folder decides whether Menu has songs.
	-- With no menu open, there is nothing to read.
	local views = is_menu_open() and table.concat(menu_views(), " ") or ""
	if views ~= named_menu_views then
		named_menu_views = views
		recompute(mod)
	end

	-- A hold only counts down once its state is inactive.
	-- resolve() sets it to its full length whenever it runs while the state is active, so it must not also drain then.
	-- Each hold is capped by its setting on every tick, so a lowered setting also shortens a hold that is already running.
	for _, hold in ipairs(HOLDS) do
		if hold.remaining > 0 and not hold.is_active(mod) then
			hold.remaining = math.max(math.min(hold.remaining, mod:get(hold.setting_id)) - dt, 0)

			if hold.remaining == 0 then
				recompute(mod)
			end
		end
	end

	-- The drop waits through the game's own drop-outs too, since a horde that thins out keeps its last report until it ends.
	-- Capped by its setting on every tick, as the holds are.
	for _, intensity in pairs(INTENSITIES) do
		if intensity.drop_seconds then
			intensity.drop_seconds = math.max(math.min(intensity.drop_seconds, mod:get(intensity.hold_setting_id) or 0) - dt, 0)
			if intensity.drop_seconds == 0 then
				recompute(mod)
			end
		end
	end

	if state_moment_grace > 0 then
		state_moment_grace = state_moment_grace - dt
		if state_moment_grace <= 0 then
			state_moment_grace = 0
			state_moment = nil
		end
	end

	if has_tried_boss_events or not (Managers and Managers.event) then
		return
	end

	has_tried_boss_events = true
	local ok, err = pcall(register_boss_events, mod)
	if not ok then
		for _, listener in ipairs(boss_event_failure_listeners) do
			listener(err)
		end
	end
end

-- Call with each read from Bosses.update, which lists every boss alive and its distance from the player.
-- A boss comes near within its distance setting, and stays near until it is farther than its let-go distance or gone.
-- A daemonhost has a distance of its own, since it sleeps where it is put, and some levels keep the player near one for long.
-- A boss whose fight has ended stays gone, and a distance the engine refused to measure leaves the boss as it was.
function Context.on_bosses(mod, bosses)
	local alive = {}
	local changed = false

	for _, boss in ipairs(bosses) do
		alive[boss.unit] = true
		local near_boss = near_bosses[boss.unit]
		local near_meters = mod:get(boss.kind == "witch" and "daemonhost_near_meters" or "boss_near_meters")
		local let_go_meters = near_meters + LET_GO_MARGIN_METERS

		if boss.distance and not finished_bosses[boss.unit] then
			if not near_boss and boss.distance <= near_meters then
				boss_near_order = boss_near_order + 1
				local entry = { breed = boss.breed, kind = boss.kind, order = boss_near_order, weakened = boss.weakened }
				near_bosses[boss.unit] = entry
				changed = true
				-- A boss whose setting is off is still followed, so turning the setting on mid-fight takes effect at once.
				local left_out = ""
				if entry.kind == "lord" then
					left_out = ", a lord, for which the game reports no boss while it lives"
				elseif not counts_as_boss(mod, entry) then
					left_out = ", which does not count as a boss by its setting"
				end
				log_detail(string.format("[boss] %s near, %.0f m away%s", boss.breed, boss.distance, left_out))
			elseif near_boss and boss.distance > let_go_meters then
				near_bosses[boss.unit] = nil
				changed = true
				log_detail(string.format("[boss] %s let go, %.0f m away", boss.breed, boss.distance))
			end
		end
	end

	for unit in pairs(near_bosses) do
		if not alive[unit] then
			near_bosses[unit] = nil
			changed = true
		end
	end
	for unit in pairs(finished_bosses) do
		if not alive[unit] then
			finished_bosses[unit] = nil
		end
	end

	if changed then
		recompute(mod)
	end
end

-- Call with each read from Enemies.update: the enemies after the team, or false while there is nothing to read.
-- Each enemy's `kind` is that of its group, as Hordes.kind_of names it, or nil for an enemy in no group with a sound.
-- The settings apply at the next read, so moving a slider mid-fight takes effect at once.
function Context.on_enemies(mod, enemies)
	-- The hub has a level and a player unit, so the reader counts there too, but no enemy is ever after the team in it.
	if music_zone == "hub" then
		enemies = false
	end

	local is_horde_changed = follow_horde_near(mod, enemies)
	local is_event_horde_changed = follow_event_hordes_near(mod, enemies)
	local is_fight_changed = follow_fight_near(mod, enemies)
	if is_horde_changed or is_event_horde_changed or is_fight_changed then
		recompute(mod)
	end
end

-- Call every update with whether you spectate, as Spectating.update reads it.
function Context.on_spectating(mod, spectating)
	if spectating == is_spectating then
		return
	end

	is_spectating = spectating
	recompute(mod)
end

-- Call with each hit that Hits.read reads, as { kind, distance, on_you }.
-- With Hits Start Combat on, a hit of its kind starts combat, as start_combat_at describes.
-- `distance` is that of the enemy that dealt it.
-- Damage of neither kind, such as burning, counts with either kind.
function Context.on_hit(mod, hit)
	local wanted_kind = mod:get("combat_hits")
	if wanted_kind == "off" or (hit.kind ~= "other" and wanted_kind ~= "both" and wanted_kind ~= hit.kind) then
		return
	end

	start_combat_at(mod, hit.on_you, hit.distance, function()
		return string.format("a %s hit on %s by an enemy %d m away", hit.kind, hit.on_you and "you" or "a teammate", math.floor(hit.distance + 0.5))
	end)
end

-- Call with each dodge that Hits.read_dodge reads, as { distance, on_you }.
-- With Dodges Start Combat on, a dodge of an enemy's attack starts combat, as start_combat_at describes.
-- The game does not name the enemy of a dodge, so `distance` is that of the teammate who dodged.
function Context.on_dodge(mod, dodge)
	if not mod:get("combat_dodges") then
		return
	end

	start_combat_at(mod, dodge.on_you, dodge.distance, function()
		return string.format("a dodge by %s", dodge.on_you and "you" or string.format("a teammate %d m away", math.floor(dodge.distance + 0.5)))
	end)
end

-- Call with each suppressing shot that Hits.read_suppression reads, as { distance, on_you }.
-- With Suppression Starts Combat on, a shot that leaves a player suppressed starts combat, as start_combat_at describes.
-- The game does not name the enemy that suppresses, so `distance` is that of the teammate suppressed.
function Context.on_suppression(mod, suppression)
	if not mod:get("combat_suppression") then
		return
	end

	start_combat_at(mod, suppression.on_you, suppression.distance, function()
		return string.format("suppression of %s",
			suppression.on_you and "you" or string.format("a teammate %d m away", math.floor(suppression.distance + 0.5)))
	end)
end

-- Call at each read of the enemies with the players an enemy holds, as Hits.read_held reads them, or an empty list.
-- With Disables Start Combat on, combat plays for as long as an enemy holds the player, outside an Expedition.
-- Nothing else keeps combat while a player is held alone, so the combat hold only starts once they are free.
-- A held teammate counts when within Combat Distance and Counts For is Your Team.
-- The settings apply at the next read, so changing one while held takes effect at once.
function Context.on_held(mod, held)
	local is_held_now = false
	local held_name = nil
	if mod:get("combat_disables") and music_zone ~= "hub" and mission_mode ~= "expeditions" then
		local is_only_you = mod:get("combat_counts_for") == "you"
		local combat_distance = mod:get("combat_distance_meters")
		for _, held_player in ipairs(held) do
			if held_player.on_you or (not is_only_you and held_player.distance <= combat_distance) then
				is_held_now = true
				held_name = string.format("%s, %s", held_player.on_you and "you" or "a teammate", held_player.disabling_type)
				if held_player.on_you then
					break
				end
			end
		end
	end
	if is_held_now == is_held then
		return
	end

	is_held = is_held_now
	log_detail(is_held and ("[fight] an enemy holds " .. held_name) or "[fight] no enemy holds anyone anymore")
	recompute(mod)
end

-- The enemies after the team within Combat Distance at the last read, for the debug overlay.
-- Returns { count, after_you, nearest, meters }, or nil while there is nothing to read.
-- after_you counts those whose target is the player.
-- nearest is the nearest one's distance in meters, or nil while none is within Combat Distance.
function Context.enemies_near()
	return enemies_near
end

-- `borrows(context_name)` returns true while that context's own folders have no songs, so it borrows its fallback's.
-- Its choice then follows its fallback's, Skip included, which this module resolves.
function Context.set_borrowing(borrows)
	borrows_folders = borrows
end

-- `songs_to_play(context_name)` returns true while one of that context's folders has songs to play, which decides whether Menu takes over.
function Context.set_has_songs(songs_to_play)
	has_songs = songs_to_play
end

-- Call from the main mod file's mod.on_unload.
function Context.shutdown(mod)
	if has_tried_boss_events and Managers and Managers.event then
		Managers.event:unregister(mod, "boss_encounter_start")
		Managers.event:unregister(mod, "boss_encounter_end")
	end

	has_tried_boss_events = false
end

return Context
