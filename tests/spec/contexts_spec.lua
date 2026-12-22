-- Pins the context catalog against the places that cannot read it, and its own consistency.

local FakeEngine = require("tests.helpers.fake_engine")

local function load_contexts()
	return FakeEngine.new():load("modules/situations/contexts")
end

describe("contexts.lua", function()
	it("lists the same audio folders as tools/build.ps1 puts in the release zip, in the same order", function()
		local Contexts = load_contexts()
		local folders = {}
		for _, context in ipairs(Contexts.list) do
			folders[#folders + 1] = context.id
		end

		local file = assert(io.open("tools/build.ps1", "r"))
		local script = file:read("*a")
		file:close()
		local list = assert(script:match("%$AudioContexts = @%(([^)]*)%)"), "no $AudioContexts list in tools/build.ps1")
		local built = {}
		for name in list:gmatch("'([^']+)'") do
			built[#built + 1] = name
		end

		assert_deep_equal(built, folders)
	end)

	it("names every context once, and finds each by its name", function()
		local Contexts = load_contexts()
		local seen = {}

		for _, context in ipairs(Contexts.list) do
			assert_equal(seen[context.id], nil, "listed twice: " .. context.id)
			seen[context.id] = true
			assert_equal(Contexts.get(context.id), context)
		end

		assert_equal(Contexts.get("not_a_context"), nil)
		assert_equal(Contexts.get(nil), nil)
	end)

	it("shows every situation but the Meat Grinder under one Situation dropdown, and offers each but Menu to the Meat Grinder's One Situation", function()
		local engine = FakeEngine.new()
		local Contexts = engine:load("modules/situations/contexts")
		local data = engine:load("MusicReplacer_data")
		local groups = {}
		for _, group in ipairs(data.options.widgets) do
			groups[group.setting_id] = group
		end

		-- Each choice of the Situation dropdown shows that situation's own settings, and only those.
		local meat_grinder_dropdown = groups.music_per_situation.sub_widgets[1]
		local situation_dropdown = groups.music_per_situation.sub_widgets[2]
		local shown = {}
		for _, option in ipairs(situation_dropdown.options) do
			local ids = {}
			for _, index in ipairs(option.show_widgets) do
				ids[#ids + 1] = situation_dropdown.sub_widgets[index].setting_id
			end
			shown[option.value] = ids
		end
		local situations = {}
		for _, option in ipairs(meat_grinder_dropdown.sub_widgets[1].options) do
			situations[#situations + 1] = option.value
		end

		local expected_shown = {}
		local expected_situations = {}
		local expected_situation_count = 0
		for _, context in ipairs(Contexts.list) do
			if context.id ~= "meat_grinder" then
				expected_shown[context.id] = {
					"source_" .. context.id, "volume_" .. context.id, "own_fade_" .. context.id, "shuffle_" .. context.id, "repeat_" .. context.id,
					"effects_" .. context.id, "restore_removed_" .. context.id,
				}
				expected_situation_count = expected_situation_count + 1
				if not context.on_top then
					expected_situations[#expected_situations + 1] = context.id
				end
			end
		end

		assert_equal(groups.meat_grinder, nil)
		assert_equal(meat_grinder_dropdown.setting_id, "source_meat_grinder")
		assert_equal(#groups.music_per_situation.sub_widgets, 2)
		assert_equal(situation_dropdown.setting_id, "shown_situation")
		assert_deep_equal(shown, expected_shown)
		assert_equal(#situation_dropdown.sub_widgets, 7 * expected_situation_count)
		assert_deep_equal(situations, expected_situations)
	end)

	it("ranks every context that resumes, but Menu, which plays over the ranked ones, since the resume rules compare ranks", function()
		for _, context in ipairs(load_contexts().list) do
			if context.resume and not context.on_top then
				assert_equal(type(context.priority), "number", "no priority for " .. context.id)
			end
		end
	end)
end)
