-- The mod options, grouped and ordered by how often players need them.
-- Their songs, how they play, the keys, how loud, and the effects come first.
-- What plays where follows, then what counts as combat, a horde, a boss, and an event.
-- The on-screen messages, which most players leave as they are, and troubleshooting come last.
-- Every setting names its tooltip: DMF formats named strings, turning "%%" into "%", but shows an implicit description's "%%" as it is.

local Contexts = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/situations/contexts")
local Reverb = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/reverb")
local EffectProfiles = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/playback/effect_profiles")
local OldSettings = get_mod("MusicReplacer"):io_dofile("MusicReplacer/scripts/mods/MusicReplacer/modules/interface/old_settings")

-- Renamed settings keep the player's value, which only works here, before DMF writes the defaults of the new IDs.
OldSettings.rename(get_mod("MusicReplacer"), {
	{ from = "menu_volume", to = "lowered_volume" },
})

-- The Reverb Room dropdown's options, made anew for every dropdown.
-- DMF keeps a dropdown's options table and replaces each option's text with its translation in place.
-- So a table that two dropdowns share is translated twice, and shows the translation's translation, which DMF wraps in angle brackets.
local function reverb_room_options()
	local options = {}
	for _, room in ipairs(Reverb.ROOMS) do
		options[#options + 1] = { text = "reverb_room_" .. room.id, value = room.id }
	end
	return options
end

-- What a context plays. Custom keeps the mod's plain behavior: custom songs where there are files, the game's music elsewhere.
-- A ranked situation with one below it also offers Skip, which lets that one play instead.
local function source_widget(context)
	local context_name = context.id
	local options = {
		{ text = "source_custom", value = "custom" },
		{ text = "source_game", value = "game" },
		{ text = "source_silence", value = "silence" },
	}
	if Contexts.can_skip(context_name) then
		options[#options + 1] = { text = "source_skip", value = "skip" }
	end

	return {
		setting_id = "source_" .. context_name,
		-- The Situation dropdown above it names the situation, so its own title only says what it sets.
		title = "situation_music",
		type = "dropdown",
		tooltip = "source_" .. context_name .. "_tooltip",
		default_value = context.default_source or "custom",
		options = options,
	}
end

-- A situation's own choice of a Playback setting: Global follows the Playback group, and On and Off decide for it alone.
-- Its value stays "default", as 1.3.0 saved it, so the choices players made then still hold.
local function own_choice_widget(setting_id, title)
	return {
		setting_id = setting_id,
		title = title,
		type = "dropdown",
		tooltip = title .. "_tooltip",
		default_value = "default",
		options = {
			{ text = "situation_global", value = "default" },
			{ text = "situation_on", value = "on" },
			{ text = "situation_off", value = "off" },
		},
	}
end

-- A situation's own settings, which show below its Music choice.
local function situation_settings(context)
	return {
		source_widget(context),
		{
			setting_id = "volume_" .. context.id,
			title = "situation_volume",
			type = "numeric",
			tooltip = "situation_volume_tooltip",
			default_value = 100,
			range = { 0, 100 },
			decimals_number = 0,
			unit_text = "percent_unit",
		},
		{
			setting_id = "own_fade_" .. context.id,
			title = "situation_own_fade",
			type = "checkbox",
			tooltip = "situation_own_fade_tooltip",
			default_value = false,
			-- A checkbox shows its sub-settings only while it is on, so the slider shows only for a situation with its own fade.
			sub_widgets = {
				{
					setting_id = "fade_seconds_" .. context.id,
					title = "situation_fade_seconds",
					type = "numeric",
					tooltip = "situation_fade_seconds_tooltip",
					default_value = 2,
					range = { 0, 10 },
					decimals_number = 1,
					unit_text = "seconds_unit",
				},
			},
		},
		own_choice_widget("shuffle_" .. context.id, "situation_shuffle"),
		own_choice_widget("repeat_" .. context.id, "situation_repeat"),
		{
			setting_id = "effects_" .. context.id,
			title = "situation_effects",
			type = "dropdown",
			tooltip = "situation_effects_tooltip",
			default_value = "global",
			options = {
				{ text = "profile_global", value = "global" },
				{ text = "profile_1", value = "profile_1" },
				{ text = "profile_2", value = "profile_2" },
				{ text = "profile_3", value = "profile_3" },
				{ text = "situation_effects_none", value = "none" },
			},
		},
		{
			setting_id = "restore_removed_" .. context.id,
			title = "situation_restore_removed",
			type = "button",
			tooltip = "situation_restore_removed_tooltip",
			button_text = "restore_removed_songs_button",
			function_name = "restore_removed_" .. context.id,
		},
	}
end

-- The widgets of every list given, in order, as one new list.
local function joined(...)
	local widgets = {}
	for _, list in ipairs({ ... }) do
		for _, widget in ipairs(list) do
			widgets[#widgets + 1] = widget
		end
	end
	return widgets
end

-- The effects `situation` plays with at the game's high or low intensity, as `intensity` names it.
-- Same as the situation plays its own Effects choice from Music per Situation.
local function intensity_effects_widget(situation, intensity)
	return {
		setting_id = situation .. "_effects_" .. intensity,
		type = "dropdown",
		tooltip = situation .. "_effects_" .. intensity .. "_tooltip",
		default_value = "same",
		options = {
			{ text = situation .. "_effects_same", value = "same" },
			{ text = "profile_global", value = "global" },
			{ text = "profile_1", value = "profile_1" },
			{ text = "profile_2", value = "profile_2" },
			{ text = "profile_3", value = "profile_3" },
			{ text = "situation_effects_none", value = "none" },
		},
	}
end

-- The settings of `situation`'s intensity, "horde" or "event": its effects at high and at low, its hold, and its fade.
-- Their ids start with the situation, such as horde_intensity_hold_seconds.
local function intensity_settings(situation)
	return {
		intensity_effects_widget(situation, "high"),
		intensity_effects_widget(situation, "low"),
		{
			setting_id = situation .. "_intensity_hold_seconds",
			type = "numeric",
			tooltip = situation .. "_intensity_hold_seconds_tooltip",
			-- Longer than the game's flips between high and low, which last a second or two.
			default_value = 5,
			range = { 0, 30 },
			decimals_number = 0,
			unit_text = "seconds_unit",
		},
		{
			setting_id = situation .. "_intensity_fade_seconds",
			type = "numeric",
			tooltip = situation .. "_intensity_fade_seconds_tooltip",
			-- Short enough for a big change of speed, which sounds comical when it glides for longer.
			default_value = 0.5,
			range = { 0, 10 },
			decimals_number = 1,
			unit_text = "seconds_unit",
		},
	}
end

-- One effect profile's settings, whose ids end in the profile's number, such as reverb_room_2, or reverb_room_0 for Global.
-- Every profile shares its titles and tooltips, so the texts exist once, and effect_profiles.lua gives each profile its defaults.
-- The Reset button comes first, so it is in reach without scrolling past the profile's settings.
local function profile_settings(profile)
	return {
		{
			setting_id = "reset_profile_" .. profile,
			title = "reset_profile",
			type = "button",
			tooltip = "reset_profile_tooltip",
			button_text = "reset_profile_button",
			function_name = "reset_profile_" .. profile,
		},
		{
			setting_id = "use_reverb_" .. profile,
			title = "use_reverb",
			type = "checkbox",
			tooltip = "use_reverb_tooltip",
			default_value = EffectProfiles.default("use_reverb", profile),
		},
		{
			setting_id = "reverb_room_" .. profile,
			title = "reverb_room",
			type = "dropdown",
			tooltip = "reverb_room_tooltip",
			default_value = EffectProfiles.default("reverb_room", profile),
			options = reverb_room_options(),
		},
		{
			setting_id = "reverb_mix_" .. profile,
			title = "reverb_mix",
			type = "numeric",
			tooltip = "reverb_mix_tooltip",
			default_value = EffectProfiles.default("reverb_mix", profile),
			range = { 0, 100 },
			decimals_number = 0,
			unit_text = "percent_unit",
		},
		{
			setting_id = "reverb_strength_" .. profile,
			title = "reverb_strength",
			type = "numeric",
			tooltip = "reverb_strength_tooltip",
			default_value = EffectProfiles.default("reverb_strength", profile),
			range = { -20, 20 },
			decimals_number = 0,
			unit_text = "decibels_unit",
		},
		{
			setting_id = "reverb_decay_" .. profile,
			title = "reverb_decay",
			type = "numeric",
			tooltip = "reverb_decay_tooltip",
			default_value = EffectProfiles.default("reverb_decay", profile),
			range = { 25, 400 },
			decimals_number = 0,
			unit_text = "percent_unit",
		},
		{
			setting_id = "reverb_pre_delay_" .. profile,
			title = "reverb_pre_delay",
			type = "numeric",
			tooltip = "reverb_pre_delay_tooltip",
			default_value = EffectProfiles.default("reverb_pre_delay", profile),
			range = { 0, 200 },
			decimals_number = 0,
			unit_text = "milliseconds_unit",
		},
		{
			setting_id = "reverb_damping_" .. profile,
			title = "reverb_damping",
			type = "numeric",
			tooltip = "reverb_damping_tooltip",
			default_value = EffectProfiles.default("reverb_damping", profile),
			range = { -8, 8 },
			decimals_number = 0,
			unit_text = "decibels_unit",
		},
		{
			setting_id = "use_eq_" .. profile,
			title = "use_eq",
			type = "checkbox",
			tooltip = "use_eq_tooltip",
			default_value = EffectProfiles.default("use_eq", profile),
		},
		-- The EQ's bands, as equalizer.lua lists them, from the lowest frequencies to the highest.
		{
			setting_id = "eq_bass_" .. profile,
			title = "eq_bass",
			type = "numeric",
			tooltip = "eq_bass_tooltip",
			default_value = EffectProfiles.default("eq_bass", profile),
			range = { -18, 18 },
			decimals_number = 0,
			unit_text = "decibels_unit",
		},
		{
			setting_id = "eq_low_mids_" .. profile,
			title = "eq_low_mids",
			type = "numeric",
			tooltip = "eq_low_mids_tooltip",
			default_value = EffectProfiles.default("eq_low_mids", profile),
			range = { -18, 18 },
			decimals_number = 0,
			unit_text = "decibels_unit",
		},
		{
			setting_id = "eq_high_mids_" .. profile,
			title = "eq_high_mids",
			type = "numeric",
			tooltip = "eq_high_mids_tooltip",
			default_value = EffectProfiles.default("eq_high_mids", profile),
			range = { -18, 18 },
			decimals_number = 0,
			unit_text = "decibels_unit",
		},
		{
			setting_id = "eq_treble_" .. profile,
			title = "eq_treble",
			type = "numeric",
			tooltip = "eq_treble_tooltip",
			default_value = EffectProfiles.default("eq_treble", profile),
			range = { -18, 18 },
			decimals_number = 0,
			unit_text = "decibels_unit",
		},
		{
			setting_id = "use_echo_" .. profile,
			title = "use_echo",
			type = "checkbox",
			tooltip = "use_echo_tooltip",
			default_value = EffectProfiles.default("use_echo", profile),
		},
		{
			setting_id = "echo_mix_" .. profile,
			title = "echo_mix",
			type = "numeric",
			tooltip = "echo_mix_tooltip",
			default_value = EffectProfiles.default("echo_mix", profile),
			range = { 0, 100 },
			decimals_number = 0,
			unit_text = "percent_unit",
		},
		-- A feedback of 100% would repeat every echo at full level forever, so the setting stops short of it.
		{
			setting_id = "echo_feedback_" .. profile,
			title = "echo_feedback",
			type = "numeric",
			tooltip = "echo_feedback_tooltip",
			default_value = EffectProfiles.default("echo_feedback", profile),
			range = { 0, 90 },
			decimals_number = 0,
			unit_text = "percent_unit",
		},
		{
			setting_id = "echo_delay_" .. profile,
			title = "echo_delay",
			type = "numeric",
			tooltip = "echo_delay_tooltip",
			default_value = EffectProfiles.default("echo_delay", profile),
			range = { 1, 2000 },
			decimals_number = 0,
			unit_text = "milliseconds_unit",
		},
		{
			setting_id = "use_speed_" .. profile,
			title = "use_speed",
			type = "checkbox",
			tooltip = "use_speed_tooltip",
			default_value = EffectProfiles.default("use_speed", profile),
		},
		-- XAudio2 makes every voice for at most twice its speed, so the setting stops at 200%, and its lowest is as far down.
		{
			setting_id = "playback_speed_" .. profile,
			title = "playback_speed",
			type = "numeric",
			tooltip = "playback_speed_tooltip",
			default_value = EffectProfiles.default("playback_speed", profile),
			range = { 50, 200 },
			decimals_number = 0,
			unit_text = "percent_unit",
		},
	}
end

-- One Profile dropdown, whose choice shows only that profile's settings, as the Situation dropdown does.
-- Every profile's settings exist all along, hidden while another is chosen, so their saved values stay as they are.
-- Global comes first, then the numbered profiles.
local profile_widgets = {}
local profile_options = {}
for profile = EffectProfiles.GLOBAL, EffectProfiles.COUNT do
	local shown = {}
	for _, widget in ipairs(profile_settings(profile)) do
		profile_widgets[#profile_widgets + 1] = widget
		shown[#shown + 1] = #profile_widgets
	end
	local text = profile == EffectProfiles.GLOBAL and "profile_global" or "profile_" .. profile
	profile_options[#profile_options + 1] = { text = text, value = profile, show_widgets = shown }
end

-- One Situation dropdown, whose choice shows only that situation's settings, so the menu does not grow by a row per situation.
-- Every situation's settings exist all along, hidden while another is chosen, so their saved values stay as they are.
-- The Meat Grinder's situations to choose from come from the same list.
local situation_widgets = {}
local situation_options = {}
local meat_grinder_situations = {}
for _, context in ipairs(Contexts.list) do
	if not context.own_settings then
		local shown = {}
		for _, widget in ipairs(situation_settings(context)) do
			situation_widgets[#situation_widgets + 1] = widget
			shown[#shown + 1] = #situation_widgets
		end
		situation_options[#situation_options + 1] = { text = "source_" .. context.id, value = context.id, show_widgets = shown }
		if not context.on_top then
			meat_grinder_situations[#meat_grinder_situations + 1] = { text = "source_" .. context.id, value = context.id }
		end
	end
end

return {
	name = "Music Replacer",
	description = "Plays your own music in the hub and missions, chosen by what is happening in the game, and keeps the game's music wherever you add none.",
	is_togglable = true,
	options = {
		widgets = {
			{
				setting_id = "your_songs",
				type = "group",
				sub_widgets = {
					{
						setting_id = "rescan_audio",
						type = "button",
						tooltip = "rescan_audio_tooltip",
						button_text = "rescan_audio_button",
						function_name = "rescan_audio",
					},
					{
						setting_id = "make_override_folder_keybind",
						type = "keybind",
						tooltip = "make_override_folder_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "make_override_folder",
					},
					{
						setting_id = "restore_removed_songs",
						type = "button",
						tooltip = "restore_removed_songs_tooltip",
						button_text = "restore_removed_songs_button",
						function_name = "restore_removed_songs",
					},
				},
			},
			{
				setting_id = "playback",
				type = "group",
				sub_widgets = {
					{
						setting_id = "shuffle",
						type = "checkbox",
						tooltip = "shuffle_tooltip",
						default_value = true,
					},
					{
						setting_id = "repeat_song",
						type = "checkbox",
						tooltip = "repeat_song_tooltip",
						default_value = false,
					},
					{
						setting_id = "let_songs_finish",
						type = "checkbox",
						tooltip = "let_songs_finish_tooltip",
						default_value = false,
					},
					{
						setting_id = "resume_songs",
						type = "checkbox",
						tooltip = "resume_songs_tooltip",
						default_value = true,
					},
					{
						setting_id = "fade_seconds",
						type = "numeric",
						tooltip = "fade_seconds_tooltip",
						default_value = 2,
						range = { 0, 10 },
						decimals_number = 1,
						unit_text = "seconds_unit",
					},
				},
			},
			{
				-- An empty default leaves a key unbound, since DMF does not check whether another mod already uses a key.
				-- DMF calls each key's function once per press.
				setting_id = "playback_controls",
				type = "group",
				sub_widgets = {
					{
						setting_id = "next_song_keybind",
						type = "keybind",
						tooltip = "next_song_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "next_song",
					},
					{
						setting_id = "previous_song_keybind",
						type = "keybind",
						tooltip = "previous_song_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "previous_song",
					},
					{
						setting_id = "restart_song_keybind",
						type = "keybind",
						tooltip = "restart_song_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "restart_song",
					},
					{
						setting_id = "pause_song_keybind",
						type = "keybind",
						tooltip = "pause_song_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "pause_song",
					},
					{
						setting_id = "remove_song_keybind",
						type = "keybind",
						tooltip = "remove_song_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "remove_song",
					},
					{
						setting_id = "shuffle_keybind",
						type = "keybind",
						tooltip = "shuffle_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "toggle_shuffle",
					},
					{
						setting_id = "repeat_song_keybind",
						type = "keybind",
						tooltip = "repeat_song_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "toggle_repeat_song",
					},
					{
						setting_id = "lower_volume_keybind",
						type = "keybind",
						tooltip = "lower_volume_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "lower_volume",
					},
					{
						setting_id = "raise_volume_keybind",
						type = "keybind",
						tooltip = "raise_volume_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "raise_volume",
					},
					{
						setting_id = "key_fade_seconds",
						type = "numeric",
						tooltip = "key_fade_seconds_tooltip",
						default_value = 0.5,
						range = { 0, 10 },
						decimals_number = 1,
						unit_text = "seconds_unit",
					},
				},
			},
			{
				setting_id = "volume",
				type = "group",
				sub_widgets = {
					{
						setting_id = "normalize_loudness",
						type = "checkbox",
						tooltip = "normalize_loudness_tooltip",
						default_value = true,
					},
					{
						setting_id = "custom_music_volume",
						type = "numeric",
						tooltip = "custom_music_volume_tooltip",
						default_value = 100,
						range = { 0, 100 },
						decimals_number = 0,
						unit_text = "percent_unit",
					},
					{
						setting_id = "vanilla_music_volume",
						type = "numeric",
						tooltip = "vanilla_music_volume_tooltip",
						default_value = 100,
						range = { 0, 100 },
						decimals_number = 0,
						unit_text = "percent_unit",
					},
					{
						setting_id = "lowered_volume",
						type = "numeric",
						tooltip = "lowered_volume_tooltip",
						default_value = 50,
						range = { 0, 100 },
						decimals_number = 0,
						unit_text = "percent_unit",
					},
					{
						setting_id = "lower_for_menus",
						type = "checkbox",
						tooltip = "lower_for_menus_tooltip",
						default_value = true,
					},
					{
						setting_id = "lower_for_dialogue",
						type = "checkbox",
						tooltip = "lower_for_dialogue_tooltip",
						default_value = false,
					},
					{
						setting_id = "lower_for_voice_chat",
						type = "checkbox",
						tooltip = "lower_for_voice_chat_tooltip",
						default_value = false,
						sub_widgets = {
							{
								setting_id = "voice_chat_hold_seconds",
								type = "numeric",
								tooltip = "voice_chat_hold_seconds_tooltip",
								default_value = 4,
								range = { 0, 10 },
								decimals_number = 0,
								unit_text = "seconds_unit",
							},
						},
					},
				},
			},
			{
				-- The effect profiles, while each situation's own Effects choice picks the profile its songs play through.
				setting_id = "audio_effects",
				type = "group",
				sub_widgets = {
					{
						setting_id = "shown_profile",
						title = "profile_title",
						type = "dropdown",
						tooltip = "shown_profile_tooltip",
						default_value = EffectProfiles.GLOBAL,
						options = profile_options,
						sub_widgets = profile_widgets,
					},
				},
			},
			{
				setting_id = "music_per_situation",
				type = "group",
				sub_widgets = {
					-- The Meat Grinder is no situation to pick in the dropdown below, so it has a dropdown of its own, first.
					-- Players who try out One Situation pick the situation here, and adjust that situation's settings right below.
					{
						-- Its id fits source_of() in situation_playback.lua, which reads "silence" and "custom" as for any context.
						setting_id = "source_meat_grinder",
						title = "meat_grinder_music",
						type = "dropdown",
						tooltip = "source_meat_grinder_tooltip",
						-- It starts silent, so no songs play there until the player chooses something else.
						default_value = "silence",
						options = {
							{ text = "source_silence", value = "silence" },
							{ text = "meat_grinder_folder", value = "custom" },
							{ text = "meat_grinder_one_situation", value = "situation", show_widgets = { 1 } },
							{ text = "meat_grinder_like_a_mission", value = "mission" },
						},
						sub_widgets = {
							{
								setting_id = "meat_grinder_situation",
								type = "dropdown",
								tooltip = "meat_grinder_situation_tooltip",
								default_value = "explore",
								options = meat_grinder_situations,
							},
						},
					},
					{
						setting_id = "shown_situation",
						title = "situation_title",
						type = "dropdown",
						tooltip = "shown_situation_tooltip",
						default_value = "explore",
						options = situation_options,
						sub_widgets = situation_widgets,
					},
				},
			},
			{
				setting_id = "combat_music",
				type = "group",
				sub_widgets = {
					{
						setting_id = "combat_counts_for",
						type = "dropdown",
						tooltip = "combat_counts_for_tooltip",
						default_value = "team",
						options = {
							{ text = "combat_counts_for_team", value = "team" },
							{ text = "combat_counts_for_you", value = "you" },
						},
					},
					{
						setting_id = "combat_hits",
						type = "dropdown",
						tooltip = "combat_hits_tooltip",
						default_value = "off",
						options = {
							{ text = "combat_hits_off", value = "off" },
							{ text = "combat_hits_melee", value = "melee" },
							{ text = "combat_hits_ranged", value = "ranged" },
							{ text = "combat_hits_both", value = "both" },
						},
					},
					{
						setting_id = "combat_dodges",
						type = "checkbox",
						tooltip = "combat_dodges_tooltip",
						default_value = false,
					},
					{
						setting_id = "combat_suppression",
						type = "checkbox",
						tooltip = "combat_suppression_tooltip",
						default_value = false,
					},
					{
						setting_id = "combat_disables",
						type = "checkbox",
						tooltip = "combat_disables_tooltip",
						default_value = false,
					},
					{
						setting_id = "combat_enemies",
						type = "numeric",
						tooltip = "combat_enemies_tooltip",
						-- One or two stray enemies near the team often linger for many seconds with nothing going on.
						default_value = 3,
						range = { 1, 20 },
						decimals_number = 0,
					},
					{
						setting_id = "combat_distance_meters",
						type = "numeric",
						tooltip = "combat_distance_meters_tooltip",
						-- The game counts the enemies near a player within 30 m for its own music.
						default_value = 30,
						range = { 10, 60 },
						decimals_number = 0,
						unit_text = "meters_unit",
					},
					{
						setting_id = "combat_hold_seconds",
						type = "numeric",
						tooltip = "combat_hold_seconds_tooltip",
						default_value = 8,
						range = { 0, 30 },
						decimals_number = 0,
						unit_text = "seconds_unit",
					},
				},
			},
			{
				setting_id = "horde_music",
				type = "group",
				sub_widgets = joined({
					{
						setting_id = "horde_follows",
						type = "dropdown",
						tooltip = "horde_follows_tooltip",
						default_value = "game",
						options = {
							{ text = "horde_follows_game", value = "game" },
							{ text = "horde_follows_near", value = "near", show_widgets = { 1, 2, 3, 4, 5, 6 } },
						},
						sub_widgets = {
							{
								setting_id = "horde_counts_for",
								type = "dropdown",
								tooltip = "horde_counts_for_tooltip",
								default_value = "team",
								options = {
									{ text = "combat_counts_for_team", value = "team" },
									{ text = "combat_counts_for_you", value = "you" },
								},
							},
							{
								setting_id = "horde_hound_packs",
								type = "checkbox",
								tooltip = "horde_hound_packs_tooltip",
								default_value = false,
							},
							{
								setting_id = "horde_patrols",
								type = "checkbox",
								tooltip = "horde_patrols_tooltip",
								default_value = false,
							},
							{
								setting_id = "horde_enemies",
								type = "numeric",
								tooltip = "horde_enemies_tooltip",
								-- The game reports a horde from 5 aggroed enemies.
								default_value = 5,
								range = { 1, 30 },
								decimals_number = 0,
							},
							{
								setting_id = "horde_high_enemies",
								type = "numeric",
								tooltip = "horde_high_enemies_tooltip",
								-- The game reports a high horde from 10 aggroed enemies.
								default_value = 10,
								range = { 1, 60 },
								decimals_number = 0,
							},
							{
								setting_id = "horde_distance_meters",
								type = "numeric",
								tooltip = "horde_distance_meters_tooltip",
								default_value = 30,
								range = { 10, 60 },
								decimals_number = 0,
								unit_text = "meters_unit",
							},
						},
					},
				}, intensity_settings("horde"), {
					{
						setting_id = "horde_hold_seconds",
						type = "numeric",
						tooltip = "horde_hold_seconds_tooltip",
						-- As long as the combat and event holds, which covers the gaps between a horde's groups under Enemies Near.
						default_value = 8,
						range = { 0, 30 },
						decimals_number = 0,
						unit_text = "seconds_unit",
					},
				}),
			},
			{
				setting_id = "boss_music",
				type = "group",
				sub_widgets = {
					{
						setting_id = "boss_near_meters",
						type = "numeric",
						tooltip = "boss_near_meters_tooltip",
						-- The game reports a boss within 80 m.
						default_value = 80,
						range = { 20, 160 },
						decimals_number = 0,
						unit_text = "meters_unit",
					},
					{
						setting_id = "captain_boss_music",
						type = "checkbox",
						tooltip = "captain_boss_music_tooltip",
						default_value = false,
					},
					{
						setting_id = "weakened_boss_music",
						type = "checkbox",
						tooltip = "weakened_boss_music_tooltip",
						default_value = false,
					},
					{
						setting_id = "daemonhost_boss_music",
						type = "checkbox",
						tooltip = "daemonhost_boss_music_tooltip",
						default_value = false,
						-- A checkbox shows its sub-settings only while it is on, so the distance shows only while daemonhosts count.
						sub_widgets = {
							{
								setting_id = "daemonhost_near_meters",
								type = "numeric",
								tooltip = "daemonhost_near_meters_tooltip",
								default_value = 20,
								range = { 5, 80 },
								decimals_number = 0,
								unit_text = "meters_unit",
							},
						},
					},
				},
			},
			{
				setting_id = "event_music",
				type = "group",
				sub_widgets = joined({
					{
						setting_id = "mid_event_music",
						type = "checkbox",
						tooltip = "mid_event_music_tooltip",
						default_value = true,
					},
					{
						setting_id = "end_event_music",
						type = "checkbox",
						tooltip = "end_event_music_tooltip",
						default_value = true,
					},
					{
						setting_id = "escape_event_music",
						type = "checkbox",
						tooltip = "escape_event_music_tooltip",
						default_value = true,
					},
					{
						setting_id = "operation_event_music",
						type = "checkbox",
						tooltip = "operation_event_music_tooltip",
						default_value = true,
					},
				}, intensity_settings("event"), {
					{
						setting_id = "event_hordes_keep_event",
						type = "checkbox",
						tooltip = "event_hordes_keep_event_tooltip",
						default_value = false,
						-- A checkbox shows its sub-settings only while it is on, so they show only while event hordes count.
						sub_widgets = {
							{
								setting_id = "event_horde_counts_for",
								type = "dropdown",
								tooltip = "event_horde_counts_for_tooltip",
								default_value = "team",
								options = {
									{ text = "combat_counts_for_team", value = "team" },
									{ text = "combat_counts_for_you", value = "you" },
								},
							},
							{
								setting_id = "event_horde_distance_meters",
								type = "numeric",
								tooltip = "event_horde_distance_meters_tooltip",
								default_value = 30,
								range = { 10, 60 },
								decimals_number = 0,
								unit_text = "meters_unit",
							},
						},
					},
					{
						setting_id = "event_hold_seconds",
						type = "numeric",
						tooltip = "event_hold_seconds_tooltip",
						default_value = 8,
						range = { 0, 30 },
						decimals_number = 0,
						unit_text = "seconds_unit",
					},
				}),
			},
			{
				setting_id = "on_screen_messages",
				type = "group",
				sub_widgets = {
					{
						setting_id = "key_press_messages",
						type = "checkbox",
						tooltip = "key_press_messages_tooltip",
						default_value = true,
					},
					{
						setting_id = "song_change_messages",
						type = "checkbox",
						tooltip = "song_change_messages_tooltip",
						default_value = true,
					},
					{
						setting_id = "notice_messages",
						type = "checkbox",
						tooltip = "notice_messages_tooltip",
						default_value = true,
					},
					{
						setting_id = "error_messages",
						type = "checkbox",
						tooltip = "error_messages_tooltip",
						default_value = true,
					},
					{
						setting_id = "message_seconds",
						type = "numeric",
						tooltip = "message_seconds_tooltip",
						default_value = 4,
						range = { 1, 10 },
						decimals_number = 1,
						unit_text = "seconds_unit",
					},
					{
						setting_id = "message_fade_out_seconds",
						type = "numeric",
						tooltip = "message_fade_out_seconds_tooltip",
						default_value = 1,
						range = { 0, 3 },
						decimals_number = 1,
						unit_text = "seconds_unit",
					},
					{
						-- Default draws the default look and hides the look's settings, which keep their values for when Custom is chosen again.
						setting_id = "message_look",
						type = "dropdown",
						tooltip = "message_look_tooltip",
						default_value = "default",
						options = {
							{ text = "look_default", value = "default" },
							{ text = "look_custom", value = "custom", show_widgets = { 1, 2, 3, 4, 5, 6, 7, 8 } },
						},
						sub_widgets = {
							{
								setting_id = "message_scale",
								type = "numeric",
								tooltip = "message_scale_tooltip",
								default_value = 100,
								range = { 50, 200 },
								decimals_number = 0,
								unit_text = "percent_unit",
							},
							{
								-- ARGB. The alpha, 217, is 85% opacity.
								setting_id = "message_color",
								type = "color",
								tooltip = "message_color_tooltip",
								default_value = { 217, 200, 200, 195 },
								has_alpha = true,
							},
							{
								-- ARGB, an amber at the same 85% opacity as Message Color.
								setting_id = "notice_color",
								type = "color",
								tooltip = "notice_color_tooltip",
								default_value = { 217, 235, 180, 80 },
								has_alpha = true,
							},
							{
								-- ARGB, a red at the same 85% opacity as Message Color.
								setting_id = "error_color",
								type = "color",
								tooltip = "error_color_tooltip",
								default_value = { 217, 240, 100, 90 },
								has_alpha = true,
							},
							{
								setting_id = "message_backdrop_opacity",
								type = "numeric",
								tooltip = "message_backdrop_opacity_tooltip",
								default_value = 70,
								range = { 0, 100 },
								decimals_number = 0,
								unit_text = "percent_unit",
							},
							{
								setting_id = "message_corner",
								type = "dropdown",
								tooltip = "message_corner_tooltip",
								default_value = "bottom_left",
								options = {
									{ text = "corner_bottom_left", value = "bottom_left" },
									{ text = "corner_bottom_right", value = "bottom_right" },
									{ text = "corner_top_left", value = "top_left" },
									{ text = "corner_top_right", value = "top_right" },
								},
							},
							{
								-- The range is wide enough for any screen, so it assumes no resolution or aspect ratio.
								-- DMF lets a player type the exact number.
								setting_id = "message_offset_x",
								type = "numeric",
								tooltip = "message_offset_x_tooltip",
								default_value = 0,
								range = { 0, 10000 },
								decimals_number = 0,
								unit_text = "pixels_unit",
							},
							{
								setting_id = "message_offset_y",
								type = "numeric",
								tooltip = "message_offset_y_tooltip",
								default_value = 0,
								range = { 0, 10000 },
								decimals_number = 0,
								unit_text = "pixels_unit",
							},
						},
					},
				},
			},
			{
				setting_id = "debug",
				type = "group",
				sub_widgets = {
					{
						setting_id = "diagnostic_mode",
						type = "checkbox",
						tooltip = "diagnostic_mode_tooltip",
						default_value = false,
					},
					{
						setting_id = "debug_overlay",
						type = "checkbox",
						tooltip = "debug_overlay_tooltip",
						default_value = false,
						sub_widgets = {
							{
								setting_id = "debug_overlay_situation",
								type = "checkbox",
								tooltip = "debug_overlay_situation_tooltip",
								default_value = true,
							},
							{
								setting_id = "debug_overlay_song",
								type = "checkbox",
								tooltip = "debug_overlay_song_tooltip",
								default_value = true,
							},
							{
								setting_id = "debug_overlay_mission",
								type = "checkbox",
								tooltip = "debug_overlay_mission_tooltip",
								default_value = false,
							},
							{
								setting_id = "debug_overlay_scale",
								type = "numeric",
								tooltip = "debug_overlay_scale_tooltip",
								default_value = 100,
								range = { 50, 200 },
								decimals_number = 0,
								unit_text = "percent_unit",
							},
							{
								setting_id = "debug_overlay_opacity",
								type = "numeric",
								tooltip = "debug_overlay_opacity_tooltip",
								default_value = 70,
								range = { 0, 100 },
								decimals_number = 0,
								unit_text = "percent_unit",
							},
						},
					},
					{
						-- It sits outside Debug Overlay's own settings, so it shows while the overlay is off.
						setting_id = "debug_overlay_keybind",
						type = "keybind",
						tooltip = "debug_overlay_keybind_tooltip",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "toggle_debug_overlay",
					},
				},
			},
		},
	},
}
