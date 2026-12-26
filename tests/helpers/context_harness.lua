-- Drives context.lua through the fake engine and records every context it resolves.
-- The sequence methods set the music states in the order the game sets them, so the specs exercise real transitions.
-- Time only passes through wait() and tick(), and wait() splits its time into steps of at most FRAME_SECONDS.

local BOSS_BREEDS = require("tests.helpers.boss_breeds")
local FakeEngine = require("tests.helpers.fake_engine")

local Harness = {}
Harness.__index = Harness

-- The longest single step wait() takes, standing in for one game frame.
local FRAME_SECONDS = 0.1

-- Settings not given read as the mod's defaults, as in the game.
-- `logger`, if given, receives the important lines context.lua logs, and `detail_logger` those of Detailed Logging.
function Harness.new(settings, logger, detail_logger)
	local merged = settings or {}
	local engine = FakeEngine.new({ settings = merged })
	local Context = engine:load("modules/situations/context")
	Context.init(engine.mod, engine.hook, detail_logger, logger)

	local harness = setmetatable({ engine = engine, Context = Context, changes = {}, settings = merged,
		boss_kinds = engine:load("modules/situations/boss_kinds") }, Harness)

	Context.on_change(function(new_context)
		harness.changes[#harness.changes + 1] = tostring(new_context)
	end)

	-- The first update registers the boss event callbacks, as in the game.
	harness:tick(0)

	return harness
end

-- ###########################################################################
-- Single steps
-- ###########################################################################

function Harness:current()
	return (self.Context.current())
end

function Harness:state(group_name, value)
	self.engine:set_state(group_name, value)
end

function Harness:tick(dt)
	self.Context.update(self.engine.mod, dt)
end

function Harness:wait(seconds)
	local remaining = seconds
	while remaining > 1e-9 do
		local step = math.min(FRAME_SECONDS, remaining)
		self:tick(step)
		remaining = remaining - step
	end
end

-- Sets the mission name and lets an update read it, or removes the mission manager when the name is nil.
-- As in the game, the hub_ship template is the hub, an op_ mission is an Operation, and an exp_ mission is an Expedition.
function Harness:mission(name)
	local fields = nil
	if name == "hub_ship" then
		fields = { is_hub = true }
	elseif name and name:find("^op_") then
		fields = { mission_type = "operations" }
	elseif name and name:find("^exp_") then
		fields = { game_mode_name = "expedition" }
	end

	self.engine:set_mission(name, fields)
	self:tick(0)
end

-- Changes a setting and re-resolves, as the mod does from on_setting_changed.
function Harness:set_setting(setting_id, value)
	self.settings[setting_id] = value
	self.Context.refresh(self.engine.mod)
end

-- Returns a new fake boss unit for boss_start() and boss_end(), weakened when `options.weakened` is true.
-- A breed the game has gets its real tags, and `options.tags` gives those of any other.
function Harness:new_boss(breed_name, options)
	options = options or {}
	local weakened = options.weakened == true
	local breed = { name = breed_name, tags = options.tags or BOSS_BREEDS[breed_name] }
	return { extension = { _breed = breed, is_weakened = function() return weakened end } }
end

function Harness:boss_start(boss)
	self.engine:fire_event("boss_encounter_start", boss, boss.extension)
end

function Harness:boss_end(boss)
	self.engine:fire_event("boss_encounter_end", boss, boss.extension)
end

-- Runs one tick of the game's combat check with `parameters`, { boss_near, horde_near, intensity }, as FakeEngine:combat_tick does.
function Harness:combat(parameters)
	return self.engine:combat_tick(parameters)
end

-- Hands context.lua one read of the bosses alive, as bosses.lua does a few times a second.
-- Each boss is { unit, breed, distance }, and weakened when given.
-- Its kind comes from its real tags, or from `tags` for a breed the game does not have.
function Harness:bosses(bosses)
	for _, boss in ipairs(bosses) do
		boss.weakened = boss.weakened == true
		boss.kind = self.boss_kinds.of({ tags = boss.tags or BOSS_BREEDS[boss.breed] })
	end
	self.Context.on_bosses(self.engine.mod, bosses)
end

-- Hands context.lua one read of the enemies after the team, as enemies.lua does twice a second.
-- A fight is three enemies 5 m away, which the default Combat Enemies and Combat Distance count, and no fight is none.
function Harness:fight(is_fighting)
	self.Context.on_enemies(self.engine.mod, is_fighting and Harness.enemies_at(5, 5, 5) or {})
end

-- Hands context.lua one read with `horde_count` enemies of a wave horde and `other_count` other enemies, all after the team 5 m away.
-- A horde of 5 is what the default Horde Enemies counts, and it is a fight by the default Combat Enemies too.
function Harness:horde(horde_count, other_count)
	local enemies = Harness.enemies_at()
	for index = 1, horde_count + (other_count or 0) do
		enemies[index] = { distance = 5, targets_you = false, kind = index <= horde_count and "horde" or nil }
	end
	self.Context.on_enemies(self.engine.mod, enemies)
end

-- Hands context.lua whether you spectate, as spectating.lua reads it every update.
function Harness:spectate(is_spectating)
	self.Context.on_spectating(self.engine.mod, is_spectating)
end

-- Enemies after the team at the given distances, none of them after the player, as Enemies.update reads them.
function Harness.enemies_at(...)
	local enemies = {}
	for index = 1, select("#", ...) do
		enemies[index] = { distance = select(index, ...), targets_you = false }
	end
	return enemies
end

-- Forgets the contexts recorded so far, so a spec can check only what follows.
function Harness:clear_changes()
	self.changes = {}
end

-- ###########################################################################
-- Sequences in the game's order
-- ###########################################################################

-- First launch: title, main menu, loading, then the hub zone and the hub_ship mission.
function Harness:cold_start_to_hub()
	self:state("music_game_state", "title")
	self:state("music_game_state", "main_menu")
	self:state("music_game_state", "loading")
	self:wait(30)
	self:state("music_zone", "hub")
	self:mission("hub_ship")
	self:wait(10)
	self:state("music_game_state", "mission")
end

-- Uses the Mission Terminal, then leaves the hub for a loading screen.
-- The zone goes to "None" one step before the game state goes to loading.
function Harness:leave_hub()
	self:state("music_game_state", "mission_board")
	self:wait(5)
	self:state("music_game_state", "mission")
	self:state("music_game_state", "mission_ready")
	self:wait(2)
	self:state("music_game_state", "mission")
	self:state("music_zone", "None")
	self:state("music_game_state", "loading")
	self:mission(nil)
end

-- Loadout and briefing, up to the moment the intro starts.
-- A zone, when given, arrives during the briefing together with the mission name.
-- A zoneless mission gets its name during the briefing and keeps the zone at "None".
function Harness:enter_mission_until_intro(name, zone)
	self:wait(1)
	self:state("music_game_state", "loadout")
	self:wait(50)
	self:state("music_game_state", "loading")
	self:state("music_game_state", "mission_briefing")
	self:wait(30)
	if zone then
		self:state("music_zone", zone)
	end
	self:mission(name)
	self:wait(7)
end

-- Loadout, briefing, intro, then the mission itself.
function Harness:enter_mission(name, zone)
	self:enter_mission_until_intro(name, zone)
	self:state("music_game_state", "mission_intro")
	self:wait(5)
	self:state("music_game_state", "mission")
end

-- Victory, the transient return to "mission", the score screen, then the loading screen.
-- A zoneless mission has no zone line here.
function Harness:end_with_victory(zone)
	self:state("music_game_state", "victory")
	self:wait(7)
	self:state("music_game_state", "mission")
	if zone then
		self:state("music_zone", "None")
	end
	self:state("music_game_state", "game_score_win")
	self:wait(39)
	self:state("music_game_state", "None")
	self:state("music_game_state", "loading")
	self:mission(nil)
end

-- Defeat, the transient return to "mission", the score screen, then the loading screen.
function Harness:end_with_defeat()
	self:state("music_game_state", "defeat")
	self:wait(7)
	self:state("music_game_state", "mission")
	self:state("music_zone", "None")
	self:state("music_game_state", "game_score_lose")
	self:wait(35)
	self:state("music_game_state", "None")
	self:state("music_game_state", "loading")
	self:mission(nil)
end

-- The loading screen ends in the hub.
function Harness:arrive_in_hub()
	self:wait(9)
	self:state("music_zone", "hub")
	self:mission("hub_ship")
	self:wait(10)
	self:state("music_game_state", "mission")
end

-- A debrief cutscene after the loading screen, with the hub zone arriving partway through.
function Harness:debrief_cutscene_to_hub()
	self:state("music_game_state", "cinematic")
	self:wait(10)
	self:state("music_zone", "hub")
	self:mission("hub_ship")
	self:wait(45)
	self:state("music_game_state", "mission")
end

return Harness
