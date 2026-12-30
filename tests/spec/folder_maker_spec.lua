-- Pins folder_maker.lua, the Make Override Folder key, over a stand-in for the disk.
-- music_replacer_spec.lua presses the key in the whole mod.

local FakeEngine = require("tests.helpers.fake_engine")

local SECONDS_SHOWN = 5

-- Returns the module and the moment it reads, whose fields a test changes.
-- `moment.folders` maps each folder on the disk to true, or to "songs" for one that is not empty.
-- `moment.messages` lists the messages shown, each as its text's id and values joined by "|".
local function new_folder_maker(fields)
	local moment = { sources = {}, borrowed = {}, folders = {}, messages = {}, names = {}, menu_open = false, is_disk_broken = false }
	for field, field_value in pairs(fields) do
		moment[field] = field_value
	end

	local settings = {}
	for context_name, source in pairs(moment.sources) do
		settings["source_" .. context_name] = source
	end
	local engine = FakeEngine.new({ settings = settings })
	engine.mod.localize = function(_, text_id, ...) return table.concat({ text_id, ... }, " ") end

	local FolderMaker = engine:load("modules/songs/folder_maker")
	FolderMaker.init(engine.mod, {
		log = function() end,
		notify_control = function(...) moment.messages[#moment.messages + 1] = table.concat({ ... }, "|") end,
		context = { menu_open = function() return moment.menu_open end },
		library = {
			make_folder = function(folder)
				if moment.is_disk_broken then
					return "failed"
				elseif moment.folders[folder] then
					return "exists"
				end
				moment.folders[folder] = true
				return "made"
			end,
			remove_empty_folder = function(folder)
				if moment.folders[folder] ~= "songs" then
					moment.folders[folder] = nil
				end
			end,
		},
		situation_folders = {
			main_folder = function(context_name) return moment.borrowed[context_name] or context_name end,
			names_now = function(context_name) return moment.names[context_name] or {} end,
		},
		situation_playback = {
			current_context = function() return moment.situation end,
			source_of = function(context_name)
				return moment.sources[moment.borrowed[context_name] or context_name] or moment.sources[context_name] or "custom"
			end,
		},
		on_screen_message = { seconds_shown = function() return SECONDS_SHOWN end },
	})
	return FolderMaker, moment
end

local function last_message(moment)
	return moment.messages[#moment.messages]
end

local HAVOC_BOSS = { "chaos_spawn", "spillway", "havoc" }

describe("folder_maker.lua", function()
	it("makes the folder for the first name", function()
		local FolderMaker, moment = new_folder_maker({ situation = "boss", names = { boss = { "chaos_spawn" } } })

		FolderMaker.make_folder()

		assert_deep_equal(moment.folders, { ["boss/chaos_spawn"] = true })
		assert_equal(last_message(moment), "control_folder_made|boss\\chaos_spawn")
	end)

	it("moves on to the next name while the message shows, and takes back the folder it made", function()
		local FolderMaker, moment = new_folder_maker({ situation = "boss", names = { boss = HAVOC_BOSS } })

		FolderMaker.make_folder()
		assert_equal(last_message(moment), "control_folder_made|folder_of_several boss\\chaos_spawn 1 3")
		FolderMaker.make_folder()
		FolderMaker.make_folder()

		assert_deep_equal(moment.folders, { ["boss/havoc"] = true })
		assert_equal(last_message(moment), "control_folder_made|folder_of_several boss\\havoc 3 3")
	end)

	it("starts over after the last name", function()
		local FolderMaker, moment = new_folder_maker({ situation = "boss", names = { boss = HAVOC_BOSS } })

		for _ = 1, 4 do
			FolderMaker.make_folder()
		end

		assert_deep_equal(moment.folders, { ["boss/chaos_spawn"] = true })
	end)

	it("keeps a folder that was there before, and one that has songs by now", function()
		local FolderMaker, moment = new_folder_maker({ situation = "boss", names = { boss = HAVOC_BOSS }, folders = { ["boss/chaos_spawn"] = true } })

		FolderMaker.make_folder()
		assert_equal(last_message(moment), "control_folder_exists|folder_of_several boss\\chaos_spawn 1 3")
		FolderMaker.make_folder()
		moment.folders["boss/spillway"] = "songs"
		FolderMaker.make_folder()

		assert_deep_equal(moment.folders, { ["boss/chaos_spawn"] = true, ["boss/spillway"] = "songs", ["boss/havoc"] = true })
	end)

	it("keeps the only name's folder when the key is pressed again", function()
		local FolderMaker, moment = new_folder_maker({ situation = "boss", names = { boss = { "chaos_spawn" } } })

		FolderMaker.make_folder()
		FolderMaker.make_folder()

		assert_deep_equal(moment.folders, { ["boss/chaos_spawn"] = true })
		assert_equal(last_message(moment), "control_folder_exists|boss\\chaos_spawn")
	end)

	it("keeps to the names of the first press while the message shows, and reads the moment anew after it", function()
		local FolderMaker, moment = new_folder_maker({ situation = "boss", names = { boss = HAVOC_BOSS, explore = { "spillway" } } })
		FolderMaker.make_folder()
		moment.situation = "explore"

		FolderMaker.update(SECONDS_SHOWN - 1)
		FolderMaker.make_folder()
		assert_deep_equal(moment.folders, { ["boss/spillway"] = true })

		-- Each press shows a new message, so the time starts over with it.
		FolderMaker.update(SECONDS_SHOWN - 1)
		FolderMaker.update(1)
		FolderMaker.make_folder()
		assert_deep_equal(moment.folders, { ["boss/spillway"] = true, ["explore/spillway"] = true })
	end)

	it("makes the open menu's folder while the situation underneath plays on", function()
		local FolderMaker, moment = new_folder_maker({ situation = "boss", menu_open = true, names = { boss = HAVOC_BOSS, menu = { "crafting_view" } } })

		FolderMaker.make_folder()

		assert_deep_equal(moment.folders, { ["menu/crafting_view"] = true })
	end)

	it("makes the folder where the situation's songs come from while it borrows them", function()
		local FolderMaker, moment = new_folder_maker({ situation = "boss_near", borrowed = { boss_near = "boss" }, names = { boss_near = { "chaos_spawn" } } })

		FolderMaker.make_folder()

		assert_deep_equal(moment.folders, { ["boss/chaos_spawn"] = true })
	end)

	it("makes no folder that would not play, and names the situation whose setting is why", function()
		local names = { hub = { "mission_ready" }, boss_near = { "chaos_spawn" } }
		for _, case in ipairs({
			{ situation = "hub", sources = { hub = "game" }, message = "source_hub|source_game" },
			{ situation = "hub", sources = { hub = "silence" }, message = "source_hub|source_silence" },
			{ situation = "boss_near", sources = { boss = "silence" }, borrowed = { boss_near = "boss" }, message = "source_boss|source_silence" },
			{ situation = "boss_near", sources = { boss_near = "game" }, borrowed = { boss_near = "boss" }, message = "source_boss_near|source_game" },
		}) do
			local FolderMaker, moment = new_folder_maker({ situation = case.situation, sources = case.sources, borrowed = case.borrowed, names = names })

			FolderMaker.make_folder()

			assert_deep_equal(moment.folders, {})
			assert_equal(last_message(moment), "control_folder_not_custom|" .. case.message)
		end
	end)

	it("says so when no name fits, no situation applies, or Windows refuses", function()
		local FolderMaker, moment = new_folder_maker({ situation = "hub" })
		FolderMaker.make_folder()
		assert_equal(last_message(moment), "control_folder_no_name|source_hub")

		moment.situation = nil
		FolderMaker.make_folder()
		assert_equal(last_message(moment), "control_folder_no_situation")

		moment.situation, moment.names.boss, moment.is_disk_broken = "boss", { "chaos_spawn" }, true
		FolderMaker.make_folder()
		assert_equal(last_message(moment), "control_folder_failed|boss\\chaos_spawn")
	end)
end)
