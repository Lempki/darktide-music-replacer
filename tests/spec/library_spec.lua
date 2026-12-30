-- Pins how library.lua lists the audio folders through audio_folders.lua and picks a file for a context.

local FakeEngine = require("tests.helpers.fake_engine")

local ROOT = "./../mods/MusicReplacer/audio"

-- A fake audio_folders.lua over `disk`, which maps a context to its file names, and `lengths`, which maps a file path to seconds.
-- `missing` lists file paths that are listed but gone from disk, and `broken` maps a file path Windows cannot open to why.
-- Setting `changes` to true makes the watcher report a change on its next check, and `watch_error` makes watching fail.
-- `watches` counts the watchers made, and `closed` is true once any was closed.
-- `other_formats` maps a folder key to the names of its audio files in a format the mod does not play.
local function new_audio_folders(disk, lengths, missing, broken)
	local folders = { created = {}, measured = {}, missing = missing or {}, broken = broken or {}, changes = false, closed = false, watches = 0, other_formats = {} }

	function folders.available() return true end
	-- Each file's stamp is its name and how many times the folder was listed, as if every file changed between listings.
	folders.listings = 0
	-- `extra_names` keeps the other file names the last listing asked for.
	function folders.list(folder, extra_names)
		folders.extra_names = extra_names
		local names = disk[folder:sub(#ROOT + 2)]
		if not names then
			return nil
		end
		local stamps = {}
		for _, name in ipairs(names) do
			stamps[name] = name .. "@" .. folders.listings
		end
		return { unpack(names) }, stamps, { unpack(folders.other_formats[folder:sub(#ROOT + 2)] or {}) }
	end
	-- An override folder is a key with a slash, such as "boss/chaos_spawn", listed under its context.
	function folders.subfolders(folder)
		local context_name = folder:sub(#ROOT + 2)
		local names = {}
		for key in pairs(disk) do
			local name = key:match("^" .. context_name .. "/(.+)$")
			if name then
				names[#names + 1] = name
			end
		end
		table.sort(names)
		return names
	end
	function folders.exists(path)
		return not folders.missing[path:sub(#ROOT + 2)]
	end
	function folders.create(folder)
		folders.created[#folders.created + 1] = folder
		return "made"
	end
	function folders.remove_empty(folder) folders.removed = folder end
	function folders.watch(folder)
		if folders.watch_error then
			return nil, folders.watch_error
		end
		folders.watched = folder
		folders.watches = folders.watches + 1
		return {
			changed = function()
				local changed = folders.changes
				folders.changes = false
				return changed
			end,
			close = function() folders.closed = true end,
		}
	end
	function folders.duration(path)
		local file_path = path:sub(#ROOT + 2)
		folders.measured[#folders.measured + 1] = file_path
		if folders.broken[file_path] then
			return nil, folders.broken[file_path]
		end
		return lengths[file_path]
	end

	return folders
end

-- The folder's first usable song as file_path, duration, and is_only_file, or nil.
local function first_file(Library, folder_key)
	local entries = Library.usable_entries(folder_key)
	if not entries then
		return nil
	end
	return entries[1].file_path, entries[1].duration, #entries == 1
end

-- Returns a library.lua that has listed `disk`, the fake folders, the logged lines, and the lines only Detailed Logging writes.
local function listed_library(disk, lengths, missing, broken)
	local engine = FakeEngine.new()
	local Library = engine:load("modules/songs/library")
	local folders = new_audio_folders(disk, lengths or {}, missing, broken)
	local lines, details = {}, {}
	Library.init(function(line) lines[#lines + 1] = line end, folders, { detail = function(line) details[#details + 1] = line end })
	Library.update(0.016)

	return Library, folders, lines, details
end

describe("library.lua listing", function()
	it("creates the audio folder and every context folder", function()
		local _, folders = listed_library({})

		assert_equal(folders.created[1], ROOT)
		assert_equal(folders.created[2], ROOT .. "/menu")
		assert_equal(folders.created[26], ROOT .. "/meat_grinder")
		assert_equal(#folders.created, 26)
	end)

	it("creates the folders again when Rescan Audio Folders is pressed, so one deleted while the game runs comes back", function()
		local Library, folders = listed_library({})
		folders.created = {}

		Library.request_rescan()

		assert_equal(folders.created[1], ROOT)
		assert_equal(folders.created[4], ROOT .. "/character_select")
		assert_equal(#folders.created, 26)
	end)

	it("leaves the folders alone on a listing the watcher asks for", function()
		local Library, folders = listed_library({})
		folders.created = {}

		folders.changes = true
		Library.update(0.016)
		Library.update(3.1)

		assert_deep_equal(folders.created, {})
	end)

	it("lists every folder on the first update, and logs how many files each has", function()
		local Library, _, lines = listed_library({ hub = { "a.mp3" }, boss = { "b.mp3", "c.mp3" } })

		assert_equal(first_file(Library, "hub"), "hub/a.mp3")
		assert_equal(lines[1]:find("[library] listed the audio folders: menu=0 title_screen=0 character_select=0 hub=1 ", 1, true) ~= nil, true, lines[1])
		assert_equal(lines[1]:find("boss=2", 1, true) ~= nil, true, lines[1])
	end)

	it("passes every listing on, with each file's stamp, in context order", function()
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		local folders = new_audio_folders({ hub = { "a.mp3" }, boss = { "b.mp3" } }, {})
		local listings = {}
		Library.on_listed(function(entries) listings[#listings + 1] = entries end)
		Library.init(nil, folders)

		Library.update(0.016)
		folders.listings = 1
		Library.request_rescan()
		Library.update(0.016)

		assert_deep_equal(listings, {
			{ { file_path = "hub/a.mp3", stamp = "a.mp3@0" }, { file_path = "boss/b.mp3", stamp = "b.mp3@0" } },
			{ { file_path = "hub/a.mp3", stamp = "a.mp3@1" }, { file_path = "boss/b.mp3", stamp = "b.mp3@1" } },
		})
	end)

	it("reports its first listing as finished, so a context that resolved before it can start its song", function()
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		Library.init(nil, new_audio_folders({ title_screen = { "t.mp3" } }, {}))

		assert_equal(Library.update(0.016), true)
		assert_equal(first_file(Library, "title_screen"), "title_screen/t.mp3")
		assert_equal(Library.update(0.016), false)
	end)

	it("takes two files for one song when they share a name and a size", function()
		local disk = { title_screen = { "a.mp3" }, character_select = { "a.mp3", "b.mp3" }, hub = { "a.mp3" } }
		local sizes = { ["title_screen/a.mp3"] = "100:1:2", ["character_select/a.mp3"] = "100:3:4", ["character_select/b.mp3"] = "100:1:2", ["hub/a.mp3"] = "200:1:2" }
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		local folders = new_audio_folders(disk, {})
		local list = folders.list
		function folders.list(folder)
			local names = list(folder)
			local key = folder:match("([^/]+)$")
			local stamps = {}
			for _, name in ipairs(names or {}) do
				stamps[name] = sizes[key .. "/" .. name]
			end
			return names, names and stamps
		end
		Library.init(nil, folders)
		Library.update(0.016)

		assert_equal(Library.same_song("title_screen/a.mp3", "character_select/a.mp3"), true)
		assert_equal(Library.same_song("title_screen/a.mp3", "character_select/b.mp3"), false)
		assert_equal(Library.same_song("title_screen/a.mp3", "hub/a.mp3"), false)
		assert_equal(Library.same_song("title_screen/a.mp3", nil), false)

		-- The song playing now can be the copy whose file was just deleted.
		disk.title_screen = {}
		Library.request_rescan()
		Library.update(0.016)
		assert_equal(Library.same_song("title_screen/a.mp3", "character_select/a.mp3"), true)
		assert_equal(Library.same_song("title_screen/a.mp3", "hub/a.mp3"), false)

		Library.request_rescan()
		Library.update(0.016)
		assert_equal(Library.same_song("title_screen/a.mp3", "character_select/a.mp3"), false)
	end)

	it("lists nothing before the first update", function()
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		Library.init(nil, new_audio_folders({ hub = { "a.mp3" } }, {}))

		assert_equal(first_file(Library, "hub"), nil)
	end)

	it("lists nothing without a working audio_folders.lua", function()
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		Library.init(nil, { available = function() return false end })
		Library.update(0.016)

		assert_equal(first_file(Library, "hub"), nil)
		assert_equal(Library.update(0.016), false)
	end)

	it("measures one file's duration per update, and serves it once measured", function()
		local Library, folders, lines = listed_library(
			{ hub = { "a.mp3" }, combat = { "b.mp3" } },
			{ ["hub/a.mp3"] = 245.5, ["combat/b.mp3"] = 120 }
		)
		assert_deep_equal({ first_file(Library, "hub") }, { "hub/a.mp3", nil, true })

		Library.update(0.016)
		assert_deep_equal(folders.measured, { "hub/a.mp3" })
		assert_deep_equal({ first_file(Library, "hub") }, { "hub/a.mp3", 245.5, true })

		Library.update(0.016)
		assert_deep_equal(folders.measured, { "hub/a.mp3", "combat/b.mp3" })
		assert_equal(lines[#lines]:find("[library] measured every file's duration", 1, true) ~= nil, true, lines[#lines])
	end)

	it("serves a file that opens but reports no duration with no duration", function()
		local Library = listed_library({ hub = { "a.mp3" } })

		Library.update(0.016)

		assert_deep_equal({ first_file(Library, "hub") }, { "hub/a.mp3", nil, true })
	end)

	it("skips a file Windows cannot open once it is measured, and logs why once", function()
		local Library, _, lines = listed_library(
			{ hub = { "bad.mp3", "good.mp3" } },
			{ ["hub/good.mp3"] = 100 },
			{},
			{ ["hub/bad.mp3"] = "opening the file failed with 0xC00D36C4" }
		)
		Library.update(0.016)

		for _ = 1, 10 do
			assert_deep_equal({ first_file(Library, "hub") }, { "hub/good.mp3", nil, true })
		end
		assert_equal(Library.find_file("hub", "hub/bad.mp3"), nil)

		local bad_lines = {}
		for _, line in ipairs(lines) do
			if line:find("bad.mp3", 1, true) then
				bad_lines[#bad_lines + 1] = line
			end
		end
		assert_deep_equal(bad_lines, { "[library] hub/bad.mp3 cannot be played, skipping it: opening the file failed with 0xC00D36C4" })
	end)

	it("returns nil when Windows can open none of a folder's files, so the game's music plays", function()
		local Library = listed_library({ hub = { "bad.mp3" } }, {}, {}, { ["hub/bad.mp3"] = "unsupported" })

		assert_equal(first_file(Library, "hub"), "hub/bad.mp3")
		Library.update(0.016)
		assert_equal(first_file(Library, "hub"), nil)
	end)

	it("tries a skipped file again on a rescan, in case it was replaced", function()
		local Library, folders = listed_library({ hub = { "a.mp3" } }, { ["hub/a.mp3"] = 100 }, {}, { ["hub/a.mp3"] = "unsupported" })
		Library.update(0.016)
		assert_equal(first_file(Library, "hub"), nil)

		folders.broken = {}
		Library.request_rescan()
		Library.update(0.016)
		Library.update(0.016)

		assert_deep_equal({ first_file(Library, "hub") }, { "hub/a.mp3", 100, true })
	end)

	it("picks up an added file on a rescan, and measures every file again", function()
		local disk = { hub = { "a.mp3" } }
		local Library, folders = listed_library(disk, { ["hub/a.mp3"] = 100, ["hub/b.mp3"] = 200 })
		Library.update(0.016)

		disk.hub = { "a.mp3", "b.mp3" }
		Library.request_rescan()

		assert_equal(Library.update(0.016), true)
		assert_equal(Library.find_file("hub", "hub/b.mp3"), "hub/b.mp3")

		Library.update(0.016)
		Library.update(0.016)
		assert_deep_equal(folders.measured, { "hub/a.mp3", "hub/a.mp3", "hub/b.mp3" })
	end)

	it("reports no finished rescan when none was requested", function()
		local Library = listed_library({ hub = { "a.mp3" } })

		for _ = 1, 5 do
			assert_equal(Library.update(0.016), false)
		end
	end)
end)

describe("library.lua markers", function()
	it("asks the listing for both names of each marker", function()
		local _, folders = listed_library({ hub = {} })

		assert_deep_equal(folders.extra_names, { vanilla = "vanilla", ["vanilla.txt"] = "vanilla", silence = "silence", ["silence.txt"] = "silence" })
	end)

	it("knows each marker by either name in any letter case, and nothing else", function()
		local Library = listed_library({})

		assert_equal(Library.marker("hub/vanilla"), "vanilla")
		assert_equal(Library.marker("boss/chaos_spawn/Vanilla.TXT"), "vanilla")
		assert_equal(Library.marker("vanilla"), "vanilla")
		assert_equal(Library.marker("hub/silence"), "silence")
		assert_equal(Library.marker("boss/chaos_spawn/Silence.TXT"), "silence")
		assert_equal(Library.marker("hub/vanilla.mp3"), nil)
		assert_equal(Library.marker("hub/vanilla.txt.bak"), nil)
		assert_equal(Library.marker("hub/my vanilla"), nil)
		assert_equal(Library.marker("hub/silence.mp3"), nil)
	end)

	it("lists a marker as one more pick, so a folder holding only a marker has files", function()
		local Library = listed_library({ hub = { "a.mp3", "vanilla" }, ["event/spillway"] = { "vanilla.txt" } }, { ["hub/a.mp3"] = 200 })

		assert_deep_equal(Library.usable_entries("hub"), { { file_path = "hub/a.mp3", duration = nil }, { file_path = "hub/vanilla", duration = nil } })
		assert_equal(Library.has_files("event/spillway"), true)
		assert_deep_equal({ Library.find_file("event/spillway", "event/spillway/vanilla.txt") }, { "event/spillway/vanilla.txt", nil, true })
	end)

	it("counts a folder holding only markers as having no songs", function()
		local Library = listed_library({ hub = { "a.mp3", "vanilla" }, ["event/spillway"] = { "vanilla.txt", "silence" } }, { ["hub/a.mp3"] = 200 })

		assert_equal(Library.has_songs("hub"), true)
		assert_equal(Library.has_songs("event/spillway"), false)
		assert_equal(Library.has_songs("explore"), false)
	end)

	it("tells a folder with a Vanilla marker from one with only songs or a Silence marker", function()
		local Library = listed_library({ hub = { "a.mp3", "vanilla" }, event = { "a.mp3", "silence" } }, { ["hub/a.mp3"] = 200, ["event/a.mp3"] = 200 })

		assert_equal(Library.has_vanilla_marker("hub"), true)
		assert_equal(Library.has_vanilla_marker("event"), false)
		assert_equal(Library.has_vanilla_marker("explore"), false)
	end)

	it("never measures a marker, and leaves it out of what the listeners are told was listed", function()
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		local folders = new_audio_folders({ hub = { "a.mp3", "vanilla" } }, { ["hub/a.mp3"] = 200 })
		local listings = {}
		Library.on_listed(function(entries) listings[#listings + 1] = entries end)
		Library.init(nil, folders)

		for _ = 1, 3 do
			Library.update(0.016)
		end

		assert_deep_equal(folders.measured, { "hub/a.mp3" })
		assert_deep_equal(listings, { { { file_path = "hub/a.mp3", stamp = "a.mp3@0" } } })
	end)
end)

describe("library.lua checking a listing", function()
	-- Returns a library.lua that has listed `disk`, the fake folders, and every count its on_checked listener was called with.
	local function checked_library(disk, lengths, broken)
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		local folders = new_audio_folders(disk, lengths or {}, {}, broken)
		local checks = {}
		Library.on_checked(function(counts) checks[#checks + 1] = counts end)
		Library.init(nil, folders)
		Library.update(0.016)
		return Library, folders, checks
	end

	it("reports the songs and the folders that hold them once every file is measured, override folders included", function()
		local Library, _, checks = checked_library({ hub = { "a.mp3" }, boss = { "b.mp3", "c.mp3" }, ["boss/chaos_spawn"] = { "d.mp3" } })

		for _ = 1, 3 do
			Library.update(0.016)
		end
		assert_deep_equal(checks, {})

		Library.update(0.016)
		assert_deep_equal(checks, { { songs = 4, folders = 3, other_formats = 0, unopenable = 0 } })
	end)

	it("leaves out a file Windows cannot open, and a folder with no song it can play", function()
		local Library, _, checks = checked_library({ hub = { "bad.mp3" }, combat = { "good.mp3" } }, {}, { ["hub/bad.mp3"] = "unsupported" })

		Library.update(0.016)
		Library.update(0.016)

		assert_deep_equal(checks, { { songs = 1, folders = 1, other_formats = 0, unopenable = 1 } })
	end)

	it("counts no Vanilla marker as a song, and no folder that holds only one", function()
		local Library, _, checks = checked_library({ hub = { "a.mp3", "vanilla" }, combat = { "vanilla.txt" } })

		Library.update(0.016)
		Library.update(0.016)

		assert_deep_equal(checks, { { songs = 1, folders = 1, other_formats = 0, unopenable = 0 } })
	end)

	it("tells a folder with a skipped file, one Windows cannot open or one in another format, until the file is gone", function()
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		local disk = { hub = { "bad.mp3" }, combat = {}, ["boss/havoc"] = {}, explore = { "a.mp3" } }
		local folders = new_audio_folders(disk, {}, {}, { ["hub/bad.mp3"] = "unsupported" })
		folders.other_formats = { ["boss/havoc"] = { "b.ogg" } }
		Library.init(nil, folders)
		for _ = 1, 3 do
			Library.update(0.016)
		end

		assert_equal(Library.has_skipped_files("hub"), true)
		assert_equal(Library.has_skipped_files("boss/havoc"), true)
		assert_equal(Library.has_skipped_files("boss"), false)
		assert_equal(Library.has_skipped_files("combat"), false)
		assert_equal(Library.has_skipped_files("explore"), false)
		assert_equal(Library.has_skipped_files("no_such_folder"), false)

		disk.hub = {}
		folders.other_formats = {}
		Library.request_rescan()
		Library.update(0.016)
		assert_equal(Library.has_skipped_files("hub"), false)
		assert_equal(Library.has_skipped_files("boss/havoc"), false)
	end)

	it("leaves out a song that failed to play until the folders are listed again, and tells nobody that Windows cannot open it", function()
		local Library, _, lines = listed_library({ hub = { "a.mp3", "b.mp3" } })
		Library.update(0.016)
		Library.update(0.016)

		Library.leave_out("hub/a.mp3")
		assert_equal(first_file(Library, "hub"), "hub/b.mp3")
		assert_equal(Library.has_files("hub"), true)
		assert_equal(Library.has_skipped_files("hub"), true)
		assert_equal(lines[#lines], "[library] hub/a.mp3 would not play, skipping it until the folders are listed again")

		Library.leave_out("hub/b.mp3")
		assert_equal(Library.has_files("hub"), false)
		assert_equal(Library.has_songs("hub"), false)
		assert_equal(first_file(Library, "hub"), nil)

		local counted
		Library.on_checked(function(counts) counted = counts end)
		Library.request_rescan()
		for _ = 1, 4 do
			Library.update(0.016)
		end
		assert_equal(counted.unopenable, 0)
		assert_equal(first_file(Library, "hub"), "hub/a.mp3")
		assert_equal(Library.has_skipped_files("hub"), false)
	end)

	it("counts and logs each audio file in a format the mod does not play, apart from the files Windows cannot open", function()
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		local folders = new_audio_folders({ hub = { "a.mp3" }, combat = {} }, {}, {}, {})
		folders.other_formats = { hub = { "b.ogg" }, combat = { "c.opus" } }
		local checks, lines = {}, {}
		Library.on_checked(function(counts) checks[#checks + 1] = counts end)
		Library.init(function(line) lines[#lines + 1] = line end, folders)

		Library.update(0.016)
		Library.update(0.016)

		assert_deep_equal(checks, { { songs = 1, folders = 1, other_formats = 2, unopenable = 0 } })
		local skipped = {}
		for _, line in ipairs(lines) do
			if line:find("format the mod does not play", 1, true) then
				skipped[#skipped + 1] = line
			end
		end
		assert_deep_equal(skipped, {
			"[library] combat/c.opus is in a format the mod does not play, skipping it",
			"[library] hub/b.ogg is in a format the mod does not play, skipping it",
		})
	end)

	it("reports no songs on the update after a listing of empty folders", function()
		local Library, _, checks = checked_library({})

		Library.update(0.016)

		assert_deep_equal(checks, { { songs = 0, folders = 0, other_formats = 0, unopenable = 0 } })
	end)

	it("reports a listing with nothing new to measure on the update after it, marked as one after a restore", function()
		local Library, folders, checks = checked_library({ hub = { "a.mp3" } })
		Library.update(0.016)
		folders.measured = {}

		Library.request_listing()
		Library.update(0.016)
		Library.update(0.016)

		assert_deep_equal(folders.measured, {})
		assert_deep_equal(checks, {
			{ songs = 1, folders = 1, other_formats = 0, unopenable = 0 },
			{ songs = 1, folders = 1, other_formats = 0, unopenable = 0, after_restore = true },
		})
	end)

	it("reports only the newer listing when one comes before the measuring finishes", function()
		local disk = { hub = { "a.mp3", "b.mp3" } }
		local Library, _, checks = checked_library(disk)
		Library.update(0.016)

		disk.hub = { "a.mp3", "b.mp3", "c.mp3" }
		Library.request_rescan()
		for _ = 1, 10 do
			Library.update(0.016)
		end

		assert_deep_equal(checks, { { songs = 3, folders = 1, other_formats = 0, unopenable = 0 } })
	end)
end)

describe("library.lua watching the folders", function()
	it("watches the audio folder once it has created the folders", function()
		local _, folders = listed_library({})

		assert_equal(folders.watched, ROOT)
	end)

	it("lists the folders again once changes have stopped for 3 seconds", function()
		local disk = { hub = { "a.mp3" } }
		local Library, folders, lines = listed_library(disk)
		disk.hub = { "a.mp3", "b.mp3" }

		folders.changes = true
		assert_equal(Library.update(1), false)
		assert_equal(Library.update(2), false)
		folders.changes = true
		assert_equal(Library.update(1), false)
		assert_equal(Library.update(2.5), false)
		assert_equal(Library.update(0.6), true)

		assert_equal(Library.find_file("hub", "hub/b.mp3"), "hub/b.mp3")
		assert_equal(lines[#lines]:find("[library] listed the audio folders again", 1, true) ~= nil, true, lines[#lines])
	end)

	-- loudness.txt and removed.txt are in the audio folder, so the mod's own writes make the watcher report a change.
	it("reports nothing, and logs only with Detailed Logging, when the watcher lists the folders again and no song changed", function()
		local Library, folders, lines, details = listed_library({ hub = { "a.mp3" } }, { ["hub/a.mp3"] = 100 })
		local list = folders.list
		function folders.list(folder)
			local names, stamps, others = list(folder)
			for name in pairs(stamps or {}) do
				stamps[name] = "same"
			end
			return names, stamps, others
		end
		local listed = 0
		Library.on_listed(function() listed = listed + 1 end)
		Library.request_rescan()
		Library.update(0.016)
		listed = 0

		folders.changes = true
		Library.update(0.016)

		assert_equal(Library.update(3.1), false)
		assert_equal(listed, 0)
		assert_equal(details[#details], "[library] a file changed in the audio folder, but no song did")
		assert_equal(lines[#lines]:find("no song did", 1, true), nil)

		Library.request_rescan()
		assert_equal(Library.update(0.016), true)
		assert_equal(listed, 1)
	end)

	it("measures only the new and changed files when the watcher lists the folders again", function()
		local disk = { hub = { "a.mp3", "b.mp3" } }
		local Library, folders = listed_library(disk, { ["hub/a.mp3"] = 100, ["hub/b.mp3"] = 200, ["hub/c.mp3"] = 300 })
		Library.update(0.016)
		Library.update(0.016)
		assert_deep_equal(folders.measured, { "hub/a.mp3", "hub/b.mp3" })

		-- b.mp3 is replaced, which changes its stamp, and c.mp3 is added.
		disk.hub = { "a.mp3", "b.mp3", "c.mp3" }
		local list = folders.list
		function folders.list(folder)
			local names, stamps = list(folder)
			if stamps and stamps["b.mp3"] then
				stamps["b.mp3"] = "replaced"
			end
			return names, stamps
		end
		folders.changes = true
		Library.update(0.016)
		Library.update(3.1)
		Library.update(0.016)
		Library.update(0.016)

		assert_deep_equal(folders.measured, { "hub/a.mp3", "hub/b.mp3", "hub/b.mp3", "hub/c.mp3" })
		assert_equal(select(2, Library.find_file("hub", "hub/a.mp3")), 100)
	end)

	it("does not list the folders again while nothing changes", function()
		local Library = listed_library({ hub = { "a.mp3" } })

		for _ = 1, 10 do
			assert_equal(Library.update(1), false)
		end
	end)

	it("says so in the log when Windows cannot watch the folders, and still lists them", function()
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		local folders = new_audio_folders({ hub = { "a.mp3" } }, {})
		folders.watch_error = "Windows cannot report changes in the audio folders"
		local lines = {}
		Library.init(function(line) lines[#lines + 1] = line end, folders)
		Library.update(0.016)

		assert_equal(lines[1], "[library] Windows cannot report changes in the audio folders, so changed files need Rescan Audio Folders")
		assert_equal(first_file(Library, "hub"), "hub/a.mp3")
		assert_equal(Library.update(5), false)
	end)

	it("watches the audio folder anew on a rescan, in case it was deleted and made again", function()
		local disk = { hub = { "a.mp3" } }
		local Library, folders = listed_library(disk)
		assert_equal(folders.watches, 1)

		Library.request_rescan()
		Library.update(0.016)
		assert_equal(folders.closed, true)
		assert_equal(folders.watches, 2)

		disk.hub = { "a.mp3", "b.mp3" }
		folders.changes = true
		Library.update(0.016)
		assert_equal(Library.update(3.1), true)
		assert_equal(Library.find_file("hub", "hub/b.mp3"), "hub/b.mp3")
	end)

	it("stops watching on shutdown", function()
		local Library, folders = listed_library({})

		Library.shutdown()

		assert_equal(folders.closed, true)
	end)
end)

describe("library.lua file selection", function()
	it("returns nil for an empty or missing folder, and for a context it does not know", function()
		local Library = listed_library({ hub = {} })

		assert_equal(first_file(Library, "hub"), nil)
		assert_equal(first_file(Library, "horde"), nil)
		assert_equal(first_file(Library, "not_a_context"), nil)
	end)

	it("skips a listed file that has since been deleted, whatever its name, and logs it once", function()
		local missing = {}
		local Library, _, lines = listed_library({ hub = { "Mötley.mp3", "kept.mp3" } }, {}, missing)
		missing["hub/Mötley.mp3"] = true

		for _ = 1, 10 do
			assert_deep_equal({ first_file(Library, "hub") }, { "hub/kept.mp3", nil, true })
		end

		local missing_lines = 0
		for _, line in ipairs(lines) do
			if line:find("Mötley", 1, true) then
				missing_lines = missing_lines + 1
			end
		end
		assert_equal(missing_lines, 1)
	end)

	it("returns nil when every listed file is missing on disk", function()
		local Library = listed_library({ hub = { "gone.mp3" } }, {}, { ["hub/gone.mp3"] = true })

		assert_equal(first_file(Library, "hub"), nil)
	end)

	it("finds a specific file with the same values as a pick, or nil once the folder no longer has it", function()
		local Library = listed_library({ explore = { "a.mp3", "b.mp3" } }, {}, { ["explore/c.mp3"] = true })

		assert_deep_equal({ Library.find_file("explore", "explore/b.mp3") }, { "explore/b.mp3", nil, false })
		assert_equal(Library.find_file("explore", "explore/gone.mp3"), nil)
	end)
end)

describe("library.lua songs removed from rotation", function()
	-- Returns a library that has listed `disk` with `removed` as its removed songs, the fake folders, and every listing it passed on.
	local function library_with_removed(disk, removed)
		local engine = FakeEngine.new()
		local Library = engine:load("modules/songs/library")
		local folders = new_audio_folders(disk, { ["hub/a.mp3"] = 100, ["hub/b.mp3"] = 100 })
		local listings = {}
		Library.on_listed(function(entries) listings[#listings + 1] = entries end)
		Library.init(nil, folders, { is_removed = function(file_path) return removed[file_path] == true end })
		Library.update(0.016)
		return Library, folders, listings
	end

	it("leaves a removed song out of the listing, the picks, and what it passes on", function()
		local Library, folders, listings = library_with_removed({ hub = { "a.mp3", "b.mp3" } }, { ["hub/a.mp3"] = true })

		for _ = 1, 5 do
			assert_equal(first_file(Library, "hub"), "hub/b.mp3")
		end
		assert_equal(Library.find_file("hub", "hub/a.mp3"), nil)
		assert_equal(#listings[1], 1)
		assert_equal(listings[1][1].file_path, "hub/b.mp3")

		Library.update(0.016)
		Library.update(0.016)
		assert_deep_equal(folders.measured, { "hub/b.mp3" })
	end)

	-- Removing a song writes removed.txt in the audio folder, which the watcher reports as a change.
	it("makes an override folder along with the folders above it, and takes an empty one back", function()
		local Library, folders = listed_library({})
		folders.created = {}

		assert_equal(Library.make_folder("boss/chaos_spawn"), "made")
		assert_deep_equal(folders.created, { ROOT, ROOT .. "/boss", ROOT .. "/boss/chaos_spawn" })

		Library.remove_empty_folder("boss/chaos_spawn")
		assert_equal(folders.removed, ROOT .. "/boss/chaos_spawn")
	end)

	it("makes no override folder without a way to reach the disk", function()
		local Library = FakeEngine.new():load("modules/songs/library")

		assert_equal(Library.make_folder("boss/chaos_spawn"), "failed")
		Library.remove_empty_folder("boss/chaos_spawn")
	end)

	it("stays quiet when an empty folder is made, yet knows its name", function()
		local disk = { boss = {} }
		local Library, folders, lines = listed_library(disk)
		Library.update(0.016)
		local listings = 0
		Library.on_listed(function() listings = listings + 1 end)
		local lines_before = #lines

		disk["boss/chaos_spawn"] = {}
		folders.changes = true
		Library.update(0.016)

		assert_equal(Library.update(3), false)
		assert_equal(listings, 0)
		assert_equal(#lines, lines_before)
		assert_deep_equal(Library.override_folder_names("boss"), { "chaos_spawn" })
	end)

	it("stays quiet when the watcher lists the folders again after a song was removed", function()
		local disk = { hub = { "a.mp3", "b.mp3" } }
		local removed = {}
		local Library, folders, listings = library_with_removed(disk, removed)
		local listed = #listings

		removed["hub/a.mp3"] = true
		Library.remove_file("hub/a.mp3")
		folders.changes = true
		Library.update(0.016)

		assert_equal(Library.update(3.1), false)
		assert_equal(#listings, listed)
	end)

	it("leaves a folder whose every song is removed with no files", function()
		local Library = library_with_removed({ hub = { "a.mp3" } }, { ["hub/a.mp3"] = true })

		assert_equal(Library.has_files("hub"), false)
		assert_equal(first_file(Library, "hub"), nil)
	end)

	it("takes a removed song out of its folder at once, before the next listing", function()
		local Library = library_with_removed({ hub = { "a.mp3", "b.mp3" } }, {})

		Library.remove_file("hub/a.mp3")

		for _ = 1, 5 do
			assert_equal(first_file(Library, "hub"), "hub/b.mp3")
		end
	end)

	it("brings a song back on the next listing once it is no longer removed, keeping what was measured", function()
		local removed = { ["hub/a.mp3"] = true }
		local Library, folders = library_with_removed({ hub = { "a.mp3", "b.mp3" } }, removed)
		Library.update(0.016)
		local measured = #folders.measured

		removed["hub/a.mp3"] = nil
		Library.request_listing()
		assert_equal(Library.update(0.016), true)
		Library.update(0.016)

		assert_equal(Library.find_file("hub", "hub/a.mp3"), "hub/a.mp3")
		assert_deep_equal({ unpack(folders.measured, measured + 1) }, { "hub/a.mp3" })
	end)
end)
