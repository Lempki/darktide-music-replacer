-- Pins the parts of situation_folders.lua that music_replacer_spec.lua does not reach.
-- The library and the context are stand-ins, and Boss Near is the situation with a fallback, Boss.

local FakeEngine = require("tests.helpers.fake_engine")

-- Returns the module over `overrides`, which maps a situation to its override folders, where every one of them applies.
-- `with_files` lists the folders that hold files, and `with_skipped_files`, if given, those with files the scan skipped.
local function new_situation_folders(overrides, with_files, with_skipped_files)
	local has_files = {}
	local has_skipped_files = {}
	for _, folder in ipairs(with_files) do
		has_files[folder] = true
	end
	for _, folder in ipairs(with_skipped_files or {}) do
		has_skipped_files[folder] = true
	end

	local engine = FakeEngine.new()
	local SituationFolders = engine:load("modules/songs/situation_folders")
	SituationFolders.init(engine.mod, {
		library = {
			override_folder_names = function(folder) return overrides[folder] or {} end,
			has_files = function(folder) return has_files[folder] == true end,
			has_skipped_files = function(folder) return has_skipped_files[folder] == true end,
		},
		context = { override_keys = function() return { "chaos_spawn", "havoc" } end },
	})
	return SituationFolders
end

local function give_up(SituationFolders, folder)
	for _ = 1, SituationFolders.MAX_QUICK_ENDS do
		SituationFolders.count_quick_end(folder)
	end
end

describe("situation_folders.lua", function()
	it("starts only the folder's own count over once a track from it played", function()
		local SituationFolders = new_situation_folders({}, {})
		for _ = 1, SituationFolders.MAX_QUICK_ENDS - 1 do
			SituationFolders.count_quick_end("hub")
			SituationFolders.count_quick_end("boss")
		end

		SituationFolders.reset_quick_ends("hub")

		assert_equal(SituationFolders.count_quick_end("hub"), false)
		assert_equal(SituationFolders.count_quick_end("boss"), true)
	end)

	it("leaves out an override folder with no songs left until every folder gets another try", function()
		local SituationFolders = new_situation_folders({ boss = { "chaos_spawn", "havoc" } }, { "boss", "boss/chaos_spawn", "boss/havoc" })

		SituationFolders.leave_out_empty("boss/chaos_spawn")
		assert_deep_equal(SituationFolders.folders_for("boss"), { "boss/havoc", "boss" })

		SituationFolders.retry_all()
		assert_deep_equal(SituationFolders.folders_for("boss"), { "boss/chaos_spawn", "boss/havoc", "boss" })
	end)

	it("counts from the start again once every folder gets another try", function()
		local SituationFolders = new_situation_folders({}, { "hub" })
		give_up(SituationFolders, "hub")

		SituationFolders.retry_all()

		assert_equal(SituationFolders.gave_up("hub"), false)
		assert_equal(SituationFolders.count_quick_end("hub"), false)
	end)

	it("borrows no folders while an override folder of its own has songs", function()
		local SituationFolders = new_situation_folders({ boss_near = { "havoc" } }, { "boss", "boss_near/havoc" })

		assert_equal(SituationFolders.borrows("boss_near"), false)
		assert_deep_equal(SituationFolders.folders_for("boss_near"), { "boss_near/havoc", "boss_near" })
	end)

	it("borrows the fallback's folders once the songs of its own would not play, while the fallback has some that do", function()
		local SituationFolders = new_situation_folders({}, { "boss", "boss_near" })
		assert_equal(SituationFolders.borrows("boss_near"), false)

		give_up(SituationFolders, "boss_near")
		assert_equal(SituationFolders.borrows("boss_near"), true)
		assert_deep_equal(SituationFolders.folders_for("boss_near"), { "boss" })

		give_up(SituationFolders, "boss")
		assert_equal(SituationFolders.borrows("boss_near"), false)
	end)

	it("tells an override name whose folder's songs would not play from one without a folder", function()
		local SituationFolders = new_situation_folders({ boss = { "chaos_spawn" } }, { "boss", "boss/chaos_spawn" })

		give_up(SituationFolders, "boss/chaos_spawn")

		assert_deep_equal(SituationFolders.override_names("boss", "boss"), {
			{ name = "chaos_spawn", state = "faulty" },
			{ name = "havoc", state = "none" },
		})
	end)

	it("tells an override name whose folder has only skipped files from an empty folder, and from one that has a song too", function()
		local SituationFolders = new_situation_folders(
			{ boss = { "chaos_spawn", "havoc" } }, { "boss" }, { "boss/chaos_spawn" })
		assert_deep_equal(SituationFolders.override_names("boss", "boss"), {
			{ name = "chaos_spawn", state = "faulty" },
			{ name = "havoc", state = "none" },
		})

		SituationFolders = new_situation_folders({ boss = { "chaos_spawn" } }, { "boss", "boss/chaos_spawn" }, { "boss/chaos_spawn" })
		assert_equal(SituationFolders.override_names("boss", "boss")[1].state, "folder")
	end)

	it("names an override as one with a folder while another folder of its name still plays", function()
		local SituationFolders = new_situation_folders(
			{ boss = { "chaos_spawn", "chaos_spawn+havoc" } }, { "boss", "boss/chaos_spawn", "boss/chaos_spawn+havoc" })

		give_up(SituationFolders, "boss/chaos_spawn")

		assert_deep_equal(SituationFolders.override_names("boss", "boss"), {
			{ name = "chaos_spawn", state = "folder" },
			{ name = "havoc", state = "folder" },
		})
	end)
end)
