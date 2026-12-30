local mod = get_mod("MusicReplacer")

-- Returns `text` in the color the game itself uses for highlighted terms, and raises an error when the game no longer has what that takes.
local function color_as_game_does(text)
	local InputUtils = require("scripts/managers/input/input_utils")
	local colored = InputUtils.apply_color_to_input_text(text, Color.terminal_text_warning_light(255, true))
	if type(colored) ~= "string" then
		error("apply_color_to_input_text returned no text")
	end
	return colored
end

-- DMF loads no part of the mod when this file fails, so a change in the game's files costs only the color of the tooltips.
-- The mod's own log is not open yet, so MusicReplacer.lua logs the reason.
local can_color, color_error = pcall(color_as_game_does, "")
mod.tooltip_color_error = not can_color and tostring(color_error) or nil

-- The choices, the values, and the names of other settings in the tooltips.
-- Situations and groups stay plain, except where a situation is itself a choice.
local function highlight(text)
	if can_color then
		return color_as_game_does(text)
	end
	return text
end

-- Each tooltip says what its setting does, then gives the notes that matter in a second paragraph.
-- docs/settings.md keeps the full explanations.

-- Builds the English tooltip of a situation dropdown, since every one offers the same choices.
-- `note`, if given, is one more sentence about that situation.
-- `skipped`, given for a situation that offers Skip, says what plays while it is skipped.
-- `empty`, if given, says what an empty folder plays instead of the game's music.
-- A translation writes its own full text instead, since the sentence order differs between languages.
local function source_tooltip(when, note, skipped, empty)
	return "What plays " .. when .. ".\n\n" ..
		highlight("Custom") .. " plays your songs from its folder. " ..
		highlight("Vanilla") .. " always plays the game's music, and " .. highlight("Silence") .. " plays nothing." ..
		(skipped and " " .. highlight("Skip") .. " passes it over, so " .. skipped .. "." or "") ..
		(note and " " .. note or "") ..
		"\n\nWith " .. highlight("Custom") .. ", an empty folder plays " .. (empty or "the game's music") .. "."
end

local strings = {
	your_songs = {
		en = "Your Songs",
	},
	rescan_audio = {
		en = "Rescan Audio Folders",
	},
	rescan_audio_button = {
		en = "Rescan",
	},
	rescan_audio_tooltip = {
		en = "Applies settings.txt in the audio folder to the mod options, so an edit by hand takes effect, " ..
			"then lists the audio folders again at once, and checks again whether every song plays.\n\n" ..
			"The mod notices added, removed, and replaced files by itself, 3 seconds after files stop changing. " ..
			"This button is for drives where Windows cannot report changes, such as some network drives, " ..
			"for retrying a song that would not play, and for bringing back a situation's folder that went missing.",
	},
	make_override_folder_keybind = {
		en = "Make Override Folder",
	},
	make_override_folder_keybind_tooltip = {
		en = "A key that makes the override folder for what is happening right now, " ..
			"such as " .. highlight("boss\\chaos_spawn") .. " while a Chaos Spawn is the boss. " ..
			"The songs you put into it play in that moment instead of the situation's own.\n\n" ..
			"While a menu is open, the key makes that menu's folder.\n\n" ..
			"When several names fit, press the key again while its message shows to get the next one instead.",
	},
	restore_removed_songs = {
		en = "Restore All Removed Songs",
	},
	restore_removed_songs_button = {
		en = "Restore",
	},
	restore_removed_songs_tooltip = {
		en = "Puts every song that " .. highlight("Remove from Rotation") .. " took out back into its folder's rotation, and a message says how many came back.",
	},

	playback = {
		en = "Playback",
	},
	shuffle = {
		en = "Shuffle",
	},
	shuffle_tooltip = {
		en = "Plays each folder's songs in a random order, each once before any song repeats.\n\n" ..
			highlight("Off") .. " plays each folder in the order File Explorer sorts it by name, and continues after the song it played last.",
	},
	repeat_song = {
		en = "Repeat Song",
	},
	repeat_song_tooltip = {
		en = "Loops the song playing now with no gap, and every song after it. " ..
			highlight("Next Song") .. " and a new situation still change the song, and the new one loops too.\n\n" ..
			"A folder's only song always loops.",
	},
	let_songs_finish = {
		en = "Let Songs Finish",
	},
	let_songs_finish_tooltip = {
		en = "When the music would switch to a situation that is no more urgent, such as from Combat back to Explore, " ..
			"the song playing now plays to its end first. A looping song plays to the end of the pass it is in.\n\n" ..
			"A switch to a more urgent situation, to the game's music, to silence, or to a situation with no songs still happens at once, " ..
			"and so does the end of Spectating, once you control your character again. " ..
			highlight("Next Song") .. " moves on right away.",
	},
	resume_songs = {
		en = "Resume Songs",
	},
	resume_songs_tooltip = {
		en = "Continues a song where it stopped when its situation comes back, such as Explore after a fight.\n\n" ..
			"Explore, Combat, Mortis Trials Wave and Break, Expedition Combat, Expedition Safe Room, and Menu songs always do. " ..
			"Horde, Boss Near, Boss, and Event songs do as long as that horde, boss fight, or event lasts. " ..
			"Any song that a menu interrupts does once the menu closes. " ..
			"Every mission and hub visit starts with fresh songs.",
	},
	fade_seconds = {
		en = "Fade Length",
	},
	fade_seconds_tooltip = {
		en = "How long the music crossfades when the situation changes, and how long a song fades out at its end. " ..
			"A switch to the game's music always takes half a second.\n\n" ..
			"Set to " .. highlight("0") .. " to switch at once.",
	},
	seconds_unit = {
		en = "s",
	},

	playback_controls = {
		en = "Playback Controls",
	},
	next_song_keybind = {
		en = "Next Song",
	},
	next_song_keybind_tooltip = {
		en = "Crossfades to another song from the folder playing now. " ..
			"With one song in the folder, that song keeps playing, and a paused one resumes where it stopped.\n\n" ..
			"The next situation still starts its own pick, and the skipped song does not continue later. " ..
			"Keys also work while you type in chat, so a key that is not a letter, such as one on the numpad or an F-key, works best.",
	},
	previous_song_keybind = {
		en = "Previous Song",
	},
	previous_song_keybind_tooltip = {
		en = "Within the first 3 seconds of a song, crossfades back to the song that played before it in this situation, " ..
			"and each further press goes back one more.\n\n" ..
			"Later into a song, or with no earlier song, it starts the song playing now over.",
	},
	restart_song_keybind = {
		en = "Restart Song",
	},
	restart_song_keybind_tooltip = {
		en = "Jumps back to the start of the song playing now.",
	},
	pause_song_keybind = {
		en = "Pause / Resume",
	},
	pause_song_keybind_tooltip = {
		en = "Silences all music, your songs and the game's, until you press it again. " ..
			"The pause lasts through fights, menus, and loading screens.\n\n" ..
			"The next press plays the music of the situation you are in then. In the paused song's own situation, that song continues where it stopped. " ..
			highlight("Next Song") .. ", " .. highlight("Previous Song") .. ", and " .. highlight("Restart Song") .. " also end the pause.",
	},
	remove_song_keybind = {
		en = "Remove from Rotation",
	},
	remove_song_keybind_tooltip = {
		en = "Press twice to stop the song playing now from ever being picked in its folder again, and move on to another song. " ..
			"The file stays where it is.\n\n" ..
			highlight("Restore All Removed Songs") .. " puts every removed song back, " ..
			"and a situation's own " .. highlight("Restore Removed Songs") .. " puts back the ones removed from it.",
	},
	shuffle_keybind = {
		en = "Toggle Shuffle",
	},
	shuffle_keybind_tooltip = {
		en = "Turns " .. highlight("Shuffle") .. " on or off, and the message says which.\n\n" ..
			"While the situation playing now has its own " .. highlight("Shuffle") .. " set to " .. highlight("On") .. " or " .. highlight("Off") .. ", " ..
			"it changes that one instead, and the message names the situation.",
	},
	repeat_song_keybind = {
		en = "Toggle Repeat Song",
	},
	repeat_song_keybind_tooltip = {
		en = "Turns " .. highlight("Repeat Song") .. " on or off, and the message says which.\n\n" ..
			"While the situation playing now has its own " .. highlight("Repeat Song") .. " set to " .. highlight("On") .. " or " .. highlight("Off") .. ", " ..
			"it changes that one instead, and the message names the situation.",
	},
	lower_volume_keybind = {
		en = "Lower Volume",
	},
	lower_volume_keybind_tooltip = {
		en = "Lowers " .. highlight("Custom Music Volume") .. " by 5%%, and the message says the new volume.",
	},
	raise_volume_keybind = {
		en = "Raise Volume",
	},
	raise_volume_keybind_tooltip = {
		en = "Raises " .. highlight("Custom Music Volume") .. " by 5%%, and the message says the new volume.",
	},
	key_fade_seconds = {
		en = "Key Fade Length",
	},
	key_fade_seconds_tooltip = {
		en = "How long the music crossfades when one of these keys changes the song, pauses it, or resumes it. " ..
			highlight("Fade Length") .. " still sets the fades when the situation changes and when a song ends by itself.\n\n" ..
			"Set to " .. highlight("0") .. " to switch at once.",
	},

	volume = {
		en = "Volume",
	},
	meters_unit = {
		en = "m",
	},
	-- DMF formats this string, since the mod names it, so it shows as a single percent sign.
	percent_unit = {
		en = "%%",
	},
	normalize_loudness = {
		en = "Even Out Loudness",
	},
	normalize_loudness_tooltip = {
		en = "Plays every song at about the same loudness, without changing your files.\n\n" ..
			"Each song is measured once in the background and remembered. " ..
			"A song not measured yet plays at its own level, and a quiet song is only raised as far as it can go without distorting.",
	},
	custom_music_volume = {
		en = "Custom Music Volume",
	},
	custom_music_volume_tooltip = {
		en = "How loud your songs play, on top of the game's master and music volume.\n\n" ..
			highlight("100%%") .. " plays them as loud as the files themselves. The game's music is not affected.",
	},
	vanilla_music_volume = {
		en = "Vanilla Music Volume",
	},
	vanilla_music_volume_tooltip = {
		en = "How loud the game's own music plays, as a share of the game's music volume, whenever it plays: " ..
			"in a situation set to " .. highlight("Vanilla") .. ", for a Vanilla marker, or with an empty folder.\n\n" ..
			highlight("100%%") .. " plays it as loud as the game's music volume sets it. Your songs are not affected.",
	},
	lowered_volume = {
		en = "Lowered Volume",
	},
	lowered_volume_tooltip = {
		en = "How loud your songs play while a menu is open with " .. highlight("Lower for Menus") .. " on, while someone speaks with " .. highlight("Lower for Dialogue") .. " on, " ..
			"and while another player speaks with " .. highlight("Lower for Voice Chat") .. " on.\n\n" ..
			"It is a share of the " .. highlight("Custom Music Volume") .. ". " .. highlight("100%%") .. " keeps the music at full volume.",
	},
	lower_for_menus = {
		en = "Lower for Menus",
	},
	lower_for_menus_tooltip = {
		en = "Lowers your songs to the " .. highlight("Lowered Volume") .. " while a menu is open, such as the Esc Menu, the Operative Menu, the Mission Terminal, or a vendor.\n\n" ..
			"Songs from the Menu situation's own folders play at full volume in menus.",
	},
	lower_for_dialogue = {
		en = "Lower for Dialogue",
	},
	lower_for_dialogue_tooltip = {
		en = "Lowers your songs to the " .. highlight("Lowered Volume") .. " while someone speaks. " ..
			"That covers the mission giver and other vox lines, the people of the Mourningstar, the NPCs in missions, " ..
			"a boss's story lines, and the voices in cutscenes.\n\n" ..
			"The operatives' lines, such as for an ability, a tag, or their talk between themselves, and the enemies' shouts leave the music as it is.",
	},
	lower_for_voice_chat = {
		en = "Lower for Voice Chat",
	},
	lower_for_voice_chat_tooltip = {
		en = "Lowers your songs to the " .. highlight("Lowered Volume") .. " while another player speaks in the game's voice chat.\n\n" ..
			"Your own voice and players you have muted leave the music as it is.",
	},
	voice_chat_hold_seconds = {
		en = "Voice Chat Hold",
	},
	voice_chat_hold_seconds_tooltip = {
		en = "How long your songs stay lowered after the other players stop speaking, so the pauses in a conversation do not raise them.\n\n" ..
			"Set to " .. highlight("0") .. " to raise them as soon as the game stops showing the players as speaking, " ..
			"which is a moment after their last word.",
	},

	audio_effects = {
		en = "Effects",
	},
	profile_title = {
		en = "Profile",
	},
	shown_profile_tooltip = {
		en = "The effect profile whose settings show below.\n\n" ..
			highlight("Global") .. " plays for every situation, so turning on one of its effects puts it on all your songs. " ..
			"A situation that should sound different picks another profile, or " .. highlight("None") .. ", with its own " .. highlight("Effects") ..
			" under Music per Situation.\n\n" ..
			highlight("Profile 1") .. " to " .. highlight("Profile 3") .. " start as examples, a hall, a cave with an echo, and a faster speed, " ..
			"and are yours to change. The game's own music always plays without effects.",
	},
	profile_global = {
		en = "Global",
	},
	reset_profile = {
		en = "Reset Profile",
	},
	reset_profile_tooltip = {
		en = "Puts every setting of the profile shown back to that profile's own default, and a message says so.\n\n" ..
			highlight("Global") .. " goes back to every effect off, " .. highlight("Profile 1") .. " to a hall, " ..
			highlight("Profile 2") .. " to a cave with an echo, and " .. highlight("Profile 3") .. " to playing half again as fast.",
	},
	reset_profile_button = {
		en = "Reset",
	},
	profile_1 = {
		en = "Profile 1",
	},
	profile_2 = {
		en = "Profile 2",
	},
	profile_3 = {
		en = "Profile 3",
	},
	use_reverb = {
		en = "Use Reverb",
	},
	use_reverb_tooltip = {
		en = "Plays the songs of every situation whose " .. highlight("Effects") .. " picks this profile through the reverb, which makes them sound as if they played in a place such as a large hall.",
	},
	reverb_room = {
		en = "Reverb Room",
	},
	reverb_room_tooltip = {
		en = "The place the reverb makes your songs sound as if they played in, from a small room to a large hall or the open air.",
	},
	reverb_mix = {
		en = "Reverb Mix",
	},
	reverb_mix_tooltip = {
		en = "How much of the reverb you hear in place of the plain song.\n\n" ..
			highlight("0%%") .. " plays your songs without reverb, and " .. highlight("100%%") .. " plays only the reverb.",
	},
	reverb_strength = {
		en = "Reverb Strength",
	},
	reverb_strength_tooltip = {
		en = "Makes the reverb louder or quieter than the room itself has it, in decibels, while the plain song stays as loud as " .. highlight("Reverb Mix") .. " sets.\n\n" ..
			highlight("0") .. " plays the room as it is. Large rooms, such as " .. highlight("Large Hall") .. ", have a soft reverb of their own.",
	},
	reverb_decay = {
		en = "Reverb Decay",
	},
	reverb_decay_tooltip = {
		en = "How long the reverb takes to fade out, as a share of the room's own.\n\n" ..
			highlight("100%%") .. " plays the room as it is. " .. highlight("200%%") .. " makes its reverb last twice as long.",
	},
	reverb_pre_delay = {
		en = "Reverb Pre-Delay",
	},
	reverb_pre_delay_tooltip = {
		en = "How much longer the first echo of the reverb waits after the song, in milliseconds, on top of the room's own wait.\n\n" ..
			highlight("0") .. " plays the room as it is. A longer wait keeps the song clearer in front of its reverb.",
	},
	reverb_damping = {
		en = "Reverb Damping",
	},
	reverb_damping_tooltip = {
		en = "Makes the high notes in the reverb fade faster than the room has them, in decibels, so the reverb sounds softer and darker. " ..
			"A negative value makes them fade more slowly, as far as the rest of the reverb.\n\n" ..
			highlight("0") .. " plays the room as it is.",
	},
	use_eq = {
		en = "Use EQ",
	},
	use_eq_tooltip = {
		en = "Plays the songs of every situation whose " .. highlight("Effects") .. " picks this profile through the EQ, which raises or lowers their bass, middle, and treble.",
	},
	-- The EQ's four bands, each named by the part of the music it raises or lowers.
	eq_bass = {
		en = "EQ Bass",
	},
	eq_bass_tooltip = {
		en = "Raises or lowers the bass of your songs, around 100 Hz, in decibels.\n\n" .. highlight("0") .. " leaves it as it is.",
	},
	eq_low_mids = {
		en = "EQ Low Mids",
	},
	eq_low_mids_tooltip = {
		en = "Raises or lowers the low middle of your songs, around 800 Hz, in decibels.\n\n" .. highlight("0") .. " leaves it as it is.",
	},
	eq_high_mids = {
		en = "EQ High Mids",
	},
	eq_high_mids_tooltip = {
		en = "Raises or lowers the high middle of your songs, around 2,000 Hz, in decibels.\n\n" .. highlight("0") .. " leaves it as it is.",
	},
	eq_treble = {
		en = "EQ Treble",
	},
	eq_treble_tooltip = {
		en = "Raises or lowers the treble of your songs, around 10,000 Hz, in decibels.\n\n" .. highlight("0") .. " leaves it as it is.",
	},
	use_echo = {
		en = "Use Echo",
	},
	use_echo_tooltip = {
		en = "Plays the songs of every situation whose " .. highlight("Effects") .. " picks this profile through the echo, which repeats them a moment later, each repeat quieter than the last.",
	},
	echo_mix = {
		en = "Echo Mix",
	},
	echo_mix_tooltip = {
		en = "How much of the echo you hear in place of the plain song.\n\n" ..
			highlight("0%%") .. " plays your songs without echo, and " .. highlight("100%%") .. " plays only the echo.",
	},
	echo_feedback = {
		en = "Echo Feedback",
	},
	echo_feedback_tooltip = {
		en = "How much of each repeat comes back as the next one, so a higher value repeats the song for longer.\n\n" ..
			highlight("0%%") .. " plays a single repeat.",
	},
	echo_delay = {
		en = "Echo Delay",
	},
	echo_delay_tooltip = {
		en = "How long the echo waits between repeats, in milliseconds, from 1 to 2,000.",
	},
	use_speed = {
		en = "Use Playback Speed",
	},
	use_speed_tooltip = {
		en = "Plays the songs of every situation whose " .. highlight("Effects") .. " picks this profile at " .. highlight("Playback Speed") .. " below.",
	},
	playback_speed = {
		en = "Playback Speed",
	},
	playback_speed_tooltip = {
		en = "How fast your songs play, as a share of their own speed. The pitch moves with it, as on a tape, so a faster song also sounds higher.\n\n" ..
			highlight("100%%") .. " plays them as recorded, " .. highlight("200%%") .. " twice as fast and an octave higher, and " ..
			highlight("50%%") .. " half as fast and an octave lower.",
	},
	-- The unit of Reverb Strength, Reverb Damping, and the EQ's bands.
	decibels_unit = {
		en = "dB",
	},
	-- The unit of Reverb Pre-Delay and Echo Delay.
	milliseconds_unit = {
		en = "ms",
	},
	-- The rooms of Reverb Room, from small rooms to large halls and the open air.
	reverb_room_padded_cell = { en = "Padded Cell" },
	reverb_room_room = { en = "Room" },
	reverb_room_bathroom = { en = "Bathroom" },
	reverb_room_living_room = { en = "Living Room" },
	reverb_room_small_room = { en = "Small Room" },
	reverb_room_medium_room = { en = "Medium Room" },
	reverb_room_large_room = { en = "Large Room" },
	reverb_room_stone_room = { en = "Stone Room" },
	reverb_room_carpeted_hallway = { en = "Carpeted Hallway" },
	reverb_room_hallway = { en = "Hallway" },
	reverb_room_stone_corridor = { en = "Stone Corridor" },
	reverb_room_medium_hall = { en = "Medium Hall" },
	reverb_room_large_hall = { en = "Large Hall" },
	reverb_room_auditorium = { en = "Auditorium" },
	reverb_room_concert_hall = { en = "Concert Hall" },
	reverb_room_arena = { en = "Arena" },
	reverb_room_hangar = { en = "Hangar" },
	reverb_room_cave = { en = "Cave" },
	reverb_room_sewer_pipe = { en = "Sewer Pipe" },
	reverb_room_underwater = { en = "Underwater" },
	reverb_room_alley = { en = "Alley" },
	reverb_room_parking_lot = { en = "Parking Lot" },
	reverb_room_city = { en = "City" },
	reverb_room_forest = { en = "Forest" },
	reverb_room_mountains = { en = "Mountains" },
	reverb_room_quarry = { en = "Quarry" },
	reverb_room_plain = { en = "Plain" },
	reverb_room_plate = { en = "Plate Reverb" },
	reverb_room_generic = { en = "Generic" },

	on_screen_messages = {
		en = "On-Screen Messages",
	},
	key_press_messages = {
		en = "For Key Presses",
	},
	key_press_messages_tooltip = {
		en = "Shows a message in " .. highlight("Message Color") .. " when you press a Playback Controls key, " ..
			highlight("Make Override Folder") .. ", or a Restore or " .. highlight("Reset Profile") .. " button, " ..
			"such as the song that plays next.\n\n" ..
			highlight("Off") .. " shows none for them, and the keys still work.",
	},
	song_change_messages = {
		en = "For Song Changes",
	},
	song_change_messages_tooltip = {
		en = "Shows a message in " .. highlight("Message Color") .. " when one of your songs starts by itself, such as when a situation starts its music. " ..
			"With " .. highlight("For Key Presses") .. " off, it also names the song a key starts.\n\n" ..
			highlight("Off") .. " shows none for them, and the songs still play.",
	},
	notice_messages = {
		en = "For Notices",
	},
	notice_messages_tooltip = {
		en = "Shows a message in " .. highlight("Notice Color") .. " when there is something you need to know, such as how many songs the mod found.\n\n" ..
			highlight("Off") .. " shows none for them, and each is still written to diagnostic.log.",
	},
	error_messages = {
		en = "For Errors",
	},
	error_messages_tooltip = {
		en = "Shows a message in " .. highlight("Error Color") .. " when something goes wrong, such as Windows audio playback failing to start.\n\n" ..
			highlight("Off") .. " shows none for them, and each is still written to diagnostic.log.",
	},
	message_seconds = {
		en = "Message Duration",
	},
	message_seconds_tooltip = {
		en = "How long a message stays at full opacity before it fades out. An error message stays twice as long.\n\n" ..
			"With " .. highlight("Message Fade Out") .. ", it also sets how long a second press of " .. highlight("Remove from Rotation") ..
			" or " .. highlight("Make Override Folder") .. " counts, even with " .. highlight("For Key Presses") .. " off.",
	},
	message_fade_out_seconds = {
		en = "Message Fade Out",
	},
	message_fade_out_seconds_tooltip = {
		en = "How long a message takes to fade out.\n\n" ..
			"Set to " .. highlight("0") .. " to hide it at once.",
	},
	-- %s is the name of the song file, or vanilla_pick_name below.
	song_now_playing = {
		en = "Now playing: %s",
	},
	-- Stands in for a song's name in the messages when a Vanilla marker, a file named vanilla in a folder, is the pick.
	-- It fills the %s of messages such as "Now playing: %s" and "Next song: %s".
	vanilla_pick_name = {
		en = "the game's music",
	},
	silence_pick_name = {
		en = "silence",
	},
	-- The error messages stay short, since a message shows for a few seconds, and the details go to diagnostic.log.
	error_audio_unavailable = {
		en = "Windows audio playback could not start, so the game's music plays. Details in diagnostic.log.",
	},
	-- DMF shows this one, in the game's notifications and the chat, since the mod's own messages cannot show then.
	error_elements_unavailable = {
		en = "This mod's on-screen messages or overlay cannot show. Details in diagnostic.log.",
	},
	error_game_change = {
		en = "The music could not follow a change in the game. Details in diagnostic.log.",
	},
	error_game_updated = {
		en = "The game no longer has something this mod relies on. Details in diagnostic.log.",
	},
	error_log_unavailable = {
		en = "diagnostic.log could not be opened, so nothing is logged this launch.",
	},
	error_settings_unsaved = {
		en = "settings.txt could not be written, but your changes are kept. Details in diagnostic.log.",
	},
	message_look = {
		en = "Look",
	},
	message_look_tooltip = {
		en = "How the on-screen messages look.\n\n" ..
			highlight("Default") .. " keeps their default size, colors, and corner. " ..
			highlight("Custom") .. " shows the settings to change them, and your changes stay saved while " .. highlight("Default") .. " is chosen.",
	},
	look_default = {
		en = "Default",
	},
	look_custom = {
		en = "Custom",
	},
	-- The notices say what the mod found once it has listed and checked the audio folders, at launch and whenever they change.
	-- Its songs and folders count every folder, so a song in two folders counts twice.
	notice_no_songs = {
		en = "No songs found. Put them in the folders in mods\\MusicReplacer\\audio.",
	},
	notice_found_song = {
		en = "Found 1 song.",
	},
	-- %s is the number of songs, two or more.
	notice_found_songs_in_folder = {
		en = "Found %s songs in 1 folder.",
	},
	-- The first %s is the number of songs, and the second the number of folders, two or more of each.
	notice_found_songs = {
		en = "Found %s songs in %s folders.",
	},
	-- The skipped files follow the songs found, and their names and reasons are in diagnostic.log.
	notice_skipped_format_file = {
		en = "Skipped 1 file in a format the mod does not play. Details in diagnostic.log.",
	},
	-- %s is the number of files, two or more.
	notice_skipped_format_files = {
		en = "Skipped %s files in formats the mod does not play. Details in diagnostic.log.",
	},
	notice_skipped_unopenable_file = {
		en = "Skipped 1 file Windows cannot open. Details in diagnostic.log.",
	},
	-- %s is the number of files, two or more.
	notice_skipped_unopenable_files = {
		en = "Skipped %s files Windows cannot open. Details in diagnostic.log.",
	},
	-- The first %s is the number of files skipped.
	-- The second is those in a format the mod does not play, and the third those Windows cannot open.
	notice_skipped_files = {
		en = "Skipped %s files: %s in other formats, %s Windows cannot open. Details in diagnostic.log.",
	},
	-- Shown once Even Out Loudness has measured every song that needed it.
	notice_measured_song = {
		en = "Even Out Loudness measured 1 song.",
	},
	-- %s is the number of songs, two or more.
	notice_measured_songs = {
		en = "Even Out Loudness measured %s songs.",
	},
	message_scale = {
		en = "Message Size",
	},
	message_scale_tooltip = {
		en = "How big the on-screen messages are, on top of the game's HUD Scale setting.\n\n" ..
			highlight("100%%") .. " is their normal size at that HUD Scale.",
	},
	message_color = {
		en = "Message Color",
	},
	message_color_tooltip = {
		en = "The color of the messages that " .. highlight("For Key Presses") .. " and " .. highlight("For Song Changes") .. " show. Its opacity sets how see-through they are.",
	},
	notice_color = {
		en = "Notice Color",
	},
	notice_color_tooltip = {
		en = "The color of the messages that " .. highlight("For Notices") .. " shows. Its opacity sets how see-through they are.",
	},
	error_color = {
		en = "Error Color",
	},
	error_color_tooltip = {
		en = "The color of the messages that " .. highlight("For Errors") .. " shows. Its opacity sets how see-through they are.",
	},
	pixels_unit = {
		en = "px",
	},
	message_backdrop_opacity = {
		en = "Message Backdrop Opacity",
	},
	message_backdrop_opacity_tooltip = {
		en = "How dark the backdrop behind the on-screen messages is. It fades out toward the middle of the screen, and with the message.\n\n" ..
			highlight("0%%") .. " leaves out the backdrop.",
	},
	message_corner = {
		en = "Message Corner",
	},
	message_corner_tooltip = {
		en = "The corner of the screen the on-screen messages show in. " ..
			"They align to its side, so in a right corner they are right-aligned.",
	},
	corner_bottom_left = {
		en = "Bottom Left",
	},
	corner_bottom_right = {
		en = "Bottom Right",
	},
	corner_top_left = {
		en = "Top Left",
	},
	corner_top_right = {
		en = "Top Right",
	},
	message_offset_x = {
		en = "Message Offset X",
	},
	message_offset_x_tooltip = {
		en = "Moves the on-screen messages sideways, away from their corner toward the middle of the screen, in pixels.\n\n" ..
			highlight("0") .. " puts their backdrop right at the corner's side.",
	},
	message_offset_y = {
		en = "Message Offset Y",
	},
	message_offset_y_tooltip = {
		en = "Moves the on-screen messages up or down, away from their corner toward the middle of the screen, in pixels.\n\n" ..
			highlight("0") .. " puts their backdrop right at the corner's top or bottom edge.",
	},
	-- Where a song from an override folder plays, in the key messages below.
	-- The first %s is the situation's name, such as "Boss", and the second is the override folder's name, such as "chaos_spawn".
	override_folder_label = {
		en = "%s (%s)",
	},
	-- The messages a key press shows. %s is the name of the song file unless a comment below says otherwise.
	control_next_song = {
		en = "Next song: %s",
	},
	control_previous_song = {
		en = "Previous song: %s",
	},
	control_restart_song = {
		en = "Restarted: %s",
	},
	control_paused = {
		en = "Paused: %s",
	},
	control_resumed = {
		en = "Resumed: %s",
	},
	-- Shown for the Pause / Resume key while none of your songs plays, and after a loading screen during a pause.
	music_paused = {
		en = "Music paused",
	},
	control_no_song = {
		en = "No song of yours is playing",
	},
	-- Shown for a key that cannot act while a Vanilla marker, a file named vanilla in a folder, plays the game's music.
	control_game_music_playing = {
		en = "The game's music is playing",
	},
	-- The first %s is where the song plays, such as "Hub" or "Boss (chaos_spawn)", and the second is the song.
	control_only_song = {
		en = "Only song in %s: %s",
	},
	-- Restart Song and Previous Song show this when the song's file left the folder while the song played on.
	control_song_gone = {
		en = "No longer in %s: %s",
	},
	-- %s is where the song plays, such as "Hub" or "Boss (chaos_spawn)".
	control_no_songs_left = {
		en = "No songs left in %s",
	},
	control_remove_confirm = {
		en = "Press again to remove from %s: %s",
	},
	control_removed_song = {
		en = "Removed from %s: %s",
	},
	control_restored_song = {
		en = "Restored 1 song in every situation",
	},
	-- %s is the number of songs, always more than one.
	control_restored_songs = {
		en = "Restored %s songs in every situation",
	},
	control_nothing_removed = {
		en = "No songs are removed",
	},
	-- The %s is the situation's name, such as "Boss", whose own Restore Removed Songs was pressed.
	control_restored_song_in = {
		en = "Restored 1 song in %s",
	},
	-- The first %s is how many songs, and the second the situation's name.
	control_restored_songs_in = {
		en = "Restored %s songs in %s",
	},
	-- Shown for the Make Override Folder key. The %s is the folder, such as "boss\chaos_spawn", or folder_of_several with it.
	control_folder_made = {
		en = "Made folder: %s",
	},
	control_folder_exists = {
		en = "Folder already there: %s",
	},
	control_folder_failed = {
		en = "Could not make folder: %s",
	},
	-- The first %s is the folder, and the others say which one of how many names it is, such as 1 of 3.
	folder_of_several = {
		en = "%s (%s of %s)",
	},
	-- The %s is the situation's name, such as "Hub".
	control_folder_no_name = {
		en = "No override folder fits %s right now",
	},
	-- The first %s is the situation's name, and the second what it is set to, "Vanilla" or "Silence".
	control_folder_not_custom = {
		en = "%s is set to %s, so no folder was made",
	},
	control_folder_no_situation = {
		en = "No situation is playing, so no folder was made",
	},
	control_profile_reset = {
		en = "Reset %s",
	},
	control_nothing_removed_in = {
		en = "No songs are removed in %s",
	},
	control_shuffle_on = {
		en = "Shuffle on",
	},
	control_shuffle_off = {
		en = "Shuffle off",
	},
	control_repeat_song_on = {
		en = "Repeat song on",
	},
	control_repeat_song_off = {
		en = "Repeat song off",
	},
	-- The %s is Custom Music Volume after the key press, such as 75.
	control_volume = {
		en = "Volume %s%%",
	},
	-- The %s is the situation's name, such as "Boss", whose own choice the key changed.
	control_shuffle_on_for = {
		en = "Shuffle on for %s",
	},
	control_shuffle_off_for = {
		en = "Shuffle off for %s",
	},
	control_repeat_song_on_for = {
		en = "Repeat song on for %s",
	},
	control_repeat_song_off_for = {
		en = "Repeat song off for %s",
	},

	music_per_situation = {
		en = "Music per Situation",
	},
	situation_title = {
		en = "Situation",
	},
	shown_situation_tooltip = {
		en = "The situation whose settings show below. Each situation keeps its own settings, whichever one is shown.",
	},
	situation_music = {
		en = "Music",
	},
	situation_volume = {
		en = "Volume",
	},
	situation_volume_tooltip = {
		en = "How loud this situation's songs play, as a share of " .. highlight("Custom Music Volume") .. ".\n\n" ..
			highlight("100%%") .. " plays them at the full " .. highlight("Custom Music Volume") .. ".",
	},
	situation_own_fade = {
		en = "Own Fade Length",
	},
	situation_own_fade_tooltip = {
		en = "Gives this situation a " .. highlight("Fade Length") .. " of its own, set below, in place of " .. highlight("Fade Length") .. " in the Playback group.\n\n" ..
			highlight("Off") .. " follows that setting.",
	},
	situation_fade_seconds = {
		en = "Fade Length",
	},
	situation_fade_seconds_tooltip = {
		en = "How long the music crossfades as this situation takes over, and how long its songs fade out at their end.\n\n" ..
			"Set to " .. highlight("0") .. " to switch at once.",
	},
	situation_shuffle = {
		en = "Shuffle",
	},
	situation_shuffle_tooltip = {
		en = "Whether this situation's songs play in a random order, as " .. highlight("Shuffle") .. " in the Playback group does for all of them.\n\n" ..
			highlight("Global") .. " follows that setting. " .. highlight("On") .. " and " .. highlight("Off") .. " decide for this situation alone.",
	},
	situation_repeat = {
		en = "Repeat Song",
	},
	situation_repeat_tooltip = {
		en = "Whether this situation's song loops, as " .. highlight("Repeat Song") .. " in the Playback group does for all of them.\n\n" ..
			highlight("Global") .. " follows that setting. " .. highlight("On") .. " and " .. highlight("Off") .. " decide for this situation alone.",
	},
	situation_global = {
		en = "Global",
	},
	situation_on = {
		en = "On",
	},
	situation_off = {
		en = "Off",
	},
	situation_effects = {
		en = "Effects",
	},
	situation_effects_tooltip = {
		en = "The effect profile in the Effects group that this situation's songs play through.\n\n" ..
			highlight("Global") .. " plays the profile every situation shares, and " .. highlight("None") .. " plays them without effects.",
	},
	situation_effects_none = {
		en = "None",
	},
	situation_restore_removed = {
		en = "Restore Removed Songs",
	},
	situation_restore_removed_tooltip = {
		en = "Puts the songs that " .. highlight("Remove from Rotation") .. " took out of this situation's folder and its override folders back into their rotation, " ..
			"and a message says how many came back.",
	},
	source_custom = {
		en = "Custom",
	},
	source_game = {
		en = "Vanilla",
	},
	source_silence = {
		en = "Silence",
	},
	source_skip = {
		en = "Skip",
	},
	source_menu = {
		en = "Menu",
	},
	source_menu_tooltip = {
		en = source_tooltip("while a menu or a vendor is open, over any situation", nil, nil, "the situation underneath, as if no menu were open"),
	},
	source_title_screen = {
		en = "Title Screen",
	},
	source_title_screen_tooltip = {
		en = source_tooltip("on the title screen, before character select"),
	},
	source_character_select = {
		en = "Character Select",
	},
	source_character_select_tooltip = {
		en = source_tooltip("on the character select screen, also while creating a character, and while picking a mission or waiting for one from there, as some mods allow"),
	},
	source_hub = {
		en = "Hub",
	},
	source_hub_tooltip = {
		en = source_tooltip("in the Mourningstar"),
	},
	source_loading = {
		en = "Loading",
	},
	source_loading_tooltip = {
		en = source_tooltip("on every loading screen, such as the ones after starting the game, into a mission and out of one, and to the Meat Grinder"),
	},
	source_mission_preparation = {
		en = "Mission Preparation",
	},
	source_mission_preparation_tooltip = {
		en = source_tooltip("on the mission preparation screen, where the party gathers before a mission and can still change loadouts"),
	},
	source_mission_briefing = {
		en = "Mission Briefing",
	},
	source_mission_briefing_tooltip = {
		en = source_tooltip("in the briefing after the preparation screen, and when joining a mission in progress"),
	},
	source_mission_intro = {
		en = "Mission Intro",
	},
	source_mission_intro_tooltip = {
		en = source_tooltip("in the cutscene that opens a mission, before you can move"),
	},
	source_explore = {
		en = "Explore",
	},
	source_explore_tooltip = {
		en = source_tooltip("in a mission while nothing threatens you"),
	},
	source_combat = {
		en = "Combat",
	},
	source_combat_tooltip = {
		en = source_tooltip("in a mission while enemies near you are after your team, outside a horde or a boss fight", nil,
			"Explore plays through fights"),
	},
	source_horde = {
		en = "Horde",
	},
	source_horde_tooltip = {
		en = source_tooltip("during a horde", nil, "Combat plays through hordes"),
	},
	source_boss_near = {
		en = "Boss Near",
	},
	source_boss_near_tooltip = {
		en = source_tooltip("while a boss is near you, before its fight starts", nil,
			"Horde, Combat, or Explore plays until the fight starts",
			"whatever Boss is set to, " .. highlight("Skip") .. " included, " ..
				"and Boss's songs go on playing once the fight starts"),
	},
	source_boss = {
		en = "Boss",
	},
	source_boss_tooltip = {
		en = source_tooltip("in a boss fight, from the moment the boss's HP bar shows until the boss is gone", nil,
			"Boss Near, Horde, Combat, or Explore, whichever is going on, plays through boss fights"),
	},
	source_event = {
		en = "Event",
	},
	source_event_tooltip = {
		en = source_tooltip("while the game reports a mission event, and through a whole Operation", nil,
			"whatever is less urgent, such as Combat or Explore, plays through events"),
	},
	source_last_stand = {
		en = "Last Stand",
	},
	source_last_stand_tooltip = {
		en = source_tooltip("while only one character of the team is left alive", nil,
			"whatever is less urgent, such as Boss or Combat, plays through a last stand"),
	},
	source_spectating = {
		en = "Spectating",
	},
	source_spectating_tooltip = {
		en = source_tooltip("while you spectate, from the moment the camera leaves your body after you die " ..
			"until you control your character again, also while you wait to be rescued",
			highlight("Skip") .. " is the default, so the music follows the character the camera shows.",
			"whatever is less urgent, such as Last Stand or Combat, plays while you spectate"),
	},
	source_victory = {
		en = "Victory",
	},
	source_victory_tooltip = {
		en = source_tooltip("after a mission is won, until the loading screen or a cutscene"),
	},
	source_defeat = {
		en = "Defeat",
	},
	source_defeat_tooltip = {
		en = source_tooltip("after a mission is lost, until the loading screen or a cutscene"),
	},
	source_cutscene = {
		en = "Cutscene",
	},
	source_cutscene_tooltip = {
		en = source_tooltip("in a cutscene, such as a story mission's cutscene or a scene in the Mourningstar", "With " ..
			highlight("Custom") .. " or " .. highlight("Silence") .. ", only the cutscene's music stops, and its voices and sounds stay. " ..
			highlight("Vanilla") .. " is the default, so cutscenes keep the game's music."),
	},
	source_mortis_trials_wave = {
		en = "Mortis Trials Wave",
	},
	source_mortis_trials_wave_tooltip = {
		en = source_tooltip("in Mortis Trials, during a wave or an objective round, through to the final win", nil, "Mortis Trials Break plays through waves"),
	},
	source_mortis_trials_break = {
		en = "Mortis Trials Break",
	},
	source_mortis_trials_break_tooltip = {
		en = source_tooltip("between Mortis Trials waves"),
	},
	source_expedition_combat = {
		en = "Expedition Combat",
	},
	source_expedition_combat_tooltip = {
		en = source_tooltip("during a fight in an Expedition", nil, "Explore plays through an Expedition's fights"),
	},
	source_expedition_safe_room = {
		en = "Expedition Safe Room",
	},
	source_expedition_safe_room_tooltip = {
		en = source_tooltip("in an Expedition's safe room"),
	},
	source_expedition_extraction = {
		en = "Expedition Extraction",
	},
	source_expedition_extraction_tooltip = {
		en = source_tooltip("while an Expedition's extraction runs", nil,
			"whatever is less urgent, such as Expedition Combat or Explore, plays through the extraction"),
	},

	-- The situation's name, which the debug overlay shows.
	source_meat_grinder = {
		en = "Meat Grinder",
	},
	-- It shares Music per Situation with the situations' own settings, so its title names the Meat Grinder.
	meat_grinder_music = {
		en = "Meat Grinder Music",
	},
	source_meat_grinder_tooltip = {
		en = "What plays in the Meat Grinder training area.\n\n" ..
			highlight("Silence") .. " plays nothing. " ..
			highlight("Meat Grinder Folder") .. " plays your songs from its folder all through the visit, whatever the dummies do. " ..
			highlight("One Situation") .. " plays the situation you choose, to try out its songs. " ..
			highlight("Like a Mission") .. " follows the game as a mission does, with Explore, Combat, and Boss.\n\n" ..
			"The boss dummies stand there from the start, so " .. highlight("Like a Mission") ..
			" plays Boss for as long as one of them is still alive.",
	},
	meat_grinder_folder = {
		en = "Meat Grinder Folder",
	},
	meat_grinder_one_situation = {
		en = "One Situation",
	},
	meat_grinder_like_a_mission = {
		en = "Like a Mission",
	},
	meat_grinder_situation = {
		en = "Meat Grinder Situation",
	},
	meat_grinder_situation_tooltip = {
		en = "The situation that " .. highlight("One Situation") .. " plays in the Meat Grinder, as if it were happening.\n\n" ..
			"It plays by its choice in Music per Situation. With " .. highlight("Boss") .. ", a boss dummy plays the override folder named after its boss type, " ..
			"a folder inside Boss's folder such as boss\\chaos_spawn.",
	},

	combat_music = {
		en = "Combat Music",
	},
	combat_counts_for = {
		en = "Counts For",
	},
	combat_counts_for_tooltip = {
		en = "Whose fight Combat follows.\n\n" ..
			highlight("Your Team") .. " counts the enemies within " .. highlight("Combat Distance") .. " that are after any of you. " ..
			highlight("Only You") .. " counts only those that are after you, so a teammate's fight beside you leaves your music as it is.",
	},
	combat_counts_for_team = {
		en = "Your Team",
	},
	combat_counts_for_you = {
		en = "Only You",
	},
	combat_hits = {
		en = "Hits Start Combat",
	},
	combat_hits_tooltip = {
		en = "Whether a hit by an enemy starts Combat, even with fewer enemies near than " .. highlight("Combat Enemies") .. ".\n\n" ..
			highlight("Melee") .. " counts blows, grabs, pounces, and shoves. " ..
			highlight("Ranged") .. " counts shots, explosions, and nets. " ..
			"Damage of neither kind, such as burning, counts with " .. highlight("Melee") .. " and with " .. highlight("Ranged") .. " alike. A blocked hit counts. " ..
			"Damage from the level, such as a mission's gas or an exploding barrel, never counts.\n\n" ..
			"With " .. highlight("Counts For") .. " set to " .. highlight("Your Team") .. ", a hit on a teammate counts when the enemy that dealt it is within " ..
			highlight("Combat Distance") .. ". " ..
			"Combat then plays for " .. highlight("Combat Music Hold") .. ", so at " .. highlight("0 seconds") .. " a hit starts none.",
	},
	combat_hits_off = {
		en = "Off",
	},
	combat_hits_melee = {
		en = "Melee",
	},
	combat_hits_ranged = {
		en = "Ranged",
	},
	combat_hits_both = {
		en = "Melee and Ranged",
	},
	combat_dodges = {
		en = "Dodges Start Combat",
	},
	combat_dodges_tooltip = {
		en = "Whether dodging an enemy's attack starts Combat, even with fewer enemies near than " .. highlight("Combat Enemies") .. ". " ..
			"A dodge counts once the attack misses, melee and ranged alike.\n\n" ..
			"With " .. highlight("Counts For") .. " set to " .. highlight("Your Team") .. ", a teammate's dodge counts when the teammate is within " ..
			highlight("Combat Distance") .. ". " ..
			"Combat then plays for " .. highlight("Combat Music Hold") .. ", so at " .. highlight("0 seconds") .. " a dodge starts none.",
	},
	combat_suppression = {
		en = "Suppression Starts Combat",
	},
	combat_suppression_tooltip = {
		en = "Whether being suppressed by enemy fire starts Combat, even with fewer enemies near than " .. highlight("Combat Enemies") .. ". " ..
			"You are suppressed once enough shots land near you that your aim sways, and each shot from then on counts. " ..
			"A few stray shots passing by do not.\n\n" ..
			"With " .. highlight("Counts For") .. " set to " .. highlight("Your Team") .. ", a teammate's suppression counts when the teammate is within " ..
			highlight("Combat Distance") .. ". " ..
			"Combat then plays for " .. highlight("Combat Music Hold") .. ", so at " .. highlight("0 seconds") .. " suppression starts none.",
	},
	combat_disables = {
		en = "Disables Start Combat",
	},
	combat_disables_tooltip = {
		en = "Whether being disabled by an enemy starts Combat, even with fewer enemies near than " .. highlight("Combat Enemies") .. ", " ..
			"as when a Trapper nets you, a Hound pounces on you, or a Mutant grabs you. " ..
			"Combat plays for as long as the enemy holds you, and " .. highlight("Combat Music Hold") .. " starts once you are free.\n\n" ..
			"With " .. highlight("Counts For") .. " set to " .. highlight("Your Team") .. ", a teammate held within " .. highlight("Combat Distance") .. " counts too.",
	},
	combat_enemies = {
		en = "Combat Enemies",
	},
	combat_enemies_tooltip = {
		en = "How many enemies after your team have to be within " .. highlight("Combat Distance") .. " for " ..
			"Combat to start. An enemy is after your team once it has picked one of you as its target. " ..
			"Once started, Combat plays until no enemy within " .. highlight("Combat Distance") .. " is after your team.\n\n" ..
			"The default, " .. highlight("3") .. ", leaves out the one or two stray enemies that often linger near you with nothing going on.",
	},
	combat_distance_meters = {
		en = "Combat Distance",
	},
	combat_distance_meters_tooltip = {
		en = "How close the enemies after your team have to be to count for " .. highlight("Combat Enemies") .. ". " ..
			"A fight your teammates have farther away leaves your music as it is.",
	},
	combat_hold_seconds = {
		en = "Combat Music Hold",
	},
	combat_hold_seconds_tooltip = {
		en = "How long Combat keeps playing once no enemy near you is after your team. " ..
			"Enemies come and go between attacks, so a short lull does not switch to Explore.\n\n" ..
			"Set to " .. highlight("0") .. " to switch to Explore at once.",
	},

	horde_music = {
		en = "Horde Music",
	},
	horde_follows = {
		en = "Horde Detection",
	},
	horde_follows_tooltip = {
		en = "How the mod tells when Horde plays, and at which intensity.\n\n" ..
			highlight("Like the Game") .. " plays Horde while the game reports a horde. " ..
			"The game reports it at high intensity with 10 or more enemies in the level after your team, and at low intensity with 5 to 9. " ..
			"It drops that report for a moment mid-horde, which " .. highlight("Horde Music Hold") .. " covers.\n\n" ..
			highlight("Enemies Near") .. " plays Horde while enough enemies of a horde near you are after your team, " ..
			"at high intensity from " .. highlight("High Intensity Enemies") .. " of them, " ..
			"and shows the settings for how many, how near, and which groups count.",
	},
	horde_follows_game = {
		en = "Like the Game",
	},
	horde_follows_near = {
		en = "Enemies Near",
	},
	horde_counts_for = {
		en = "Counts For",
	},
	horde_counts_for_tooltip = {
		en = "Whose horde Horde follows.\n\n" ..
			highlight("Your Team") .. " counts the horde's enemies within " .. highlight("Horde Distance") .. " that are after any of you. " ..
			highlight("Only You") .. " counts only those that are after you, so a horde on a teammate beside you leaves your music as it is.",
	},
	horde_hound_packs = {
		en = "Hound Packs Count",
	},
	horde_hound_packs_tooltip = {
		en = "Whether a pack of Hounds counts as a horde, as the ones some circumstances send, such as Hunting Grounds. " ..
			"A pack counts on its own, so its Hounds do not add up with a horde's enemies toward " .. highlight("Horde Enemies") .. ".\n\n" ..
			highlight("Off") .. " follows the game, which reports no horde for a pack.",
	},
	horde_patrols = {
		en = "Patrols Count",
	},
	horde_patrols_tooltip = {
		en = "Whether a patrol of elites counts as a horde. " ..
			"A patrol counts on its own, so its enemies do not add up with a horde's toward " .. highlight("Horde Enemies") .. ".\n\n" ..
			highlight("Off") .. " follows the game, which reports no horde for a patrol.",
	},
	horde_enemies = {
		en = "Horde Enemies",
	},
	horde_enemies_tooltip = {
		en = "How many enemies of a horde after your team have to be within " .. highlight("Horde Distance") .. " for " ..
			"Horde to start. The mod knows a horde's enemies by the sound the game starts for each of its groups. " ..
			"Once started, Horde plays until none of them within " .. highlight("Horde Distance") .. " are after your team.\n\n" ..
			"The default, " .. highlight("5") .. ", is the number of enemies after your team that the game needs to report a horde.",
	},
	horde_high_enemies = {
		en = "High Intensity Enemies",
	},
	horde_high_enemies_tooltip = {
		en = "How many enemies of a horde after your team have to be within " .. highlight("Horde Distance") .. " for " ..
			"Horde to play at high intensity, for " .. highlight("Effects at High Intensity") .. " and the " ..
			"high_intensity folder. With fewer, it plays at low intensity.\n\n" ..
			"The default, " .. highlight("10") .. ", is the number of enemies the game reports a horde at high intensity from.",
	},
	horde_distance_meters = {
		en = "Horde Distance",
	},
	horde_distance_meters_tooltip = {
		en = "How close a horde's enemies after your team have to be to count for " .. highlight("Horde Enemies") .. " and " ..
			highlight("High Intensity Enemies") .. ". " ..
			"A horde on your teammates farther away leaves your music as it is.",
	},
	horde_effects_high = {
		en = "Effects at High Intensity",
	},
	horde_effects_high_tooltip = {
		en = "The effect profile in the Effects group that Horde's songs play through while the horde is at high intensity. " ..
			"Under " .. highlight("Like the Game") .. ", that is with 10 or more enemies in the level after your team. " ..
			"Under " .. highlight("Enemies Near") .. ", it is from " .. highlight("High Intensity Enemies") .. " near you.\n\n" ..
			highlight("Same as Horde") .. " plays Horde's own " .. highlight("Effects") .. " in Music per Situation.",
	},
	horde_effects_low = {
		en = "Effects at Low Intensity",
	},
	horde_effects_low_tooltip = {
		en = "The effect profile in the Effects group that Horde's songs play through while the horde is at low intensity. " ..
			"Under " .. highlight("Like the Game") .. ", that is with 5 to 9 enemies in the level after your team, as the horde thins out. " ..
			"Under " .. highlight("Enemies Near") .. ", it is with fewer than " .. highlight("High Intensity Enemies") .. " near you. " ..
			"Horde keeps the last intensity until it is over.\n\n" ..
			highlight("Same as Horde") .. " plays Horde's own " .. highlight("Effects") .. " in Music per Situation.",
	},
	horde_effects_same = {
		en = "Same as Horde",
	},
	horde_intensity_hold_seconds = {
		en = "Intensity Hold",
	},
	horde_intensity_hold_seconds_tooltip = {
		en = "How long a horde has to be at low intensity before Horde turns low. " ..
			"A horde turns high again at once. " ..
			"Around the high intensity count, the enemies flip it between high and low every second or two, " ..
			"so a hold keeps the music from switching back and forth.\n\n" ..
			"Set to " .. highlight("0") .. " to follow every flip.",
	},
	horde_intensity_fade_seconds = {
		en = "Intensity Fade",
	},
	horde_intensity_fade_seconds_tooltip = {
		en = "How long the song playing takes to move from one intensity's effects to the other's. " ..
			"The effects crossfade, and the speed glides like a tape speeding up or slowing down.\n\n" ..
			"Between no effects and a profile, the effects switch at once if your audio output runs faster than 48,000 Hz.\n\n" ..
			"Set to " .. highlight("0") .. " to switch at once.",
	},
	horde_hold_seconds = {
		en = "Horde Music Hold",
	},
	horde_hold_seconds_tooltip = {
		en = "How long Horde keeps playing once the horde is over. " ..
			"The game drops its report of a horde while fewer than 5 enemies in the level are after your team, " ..
			"and a horde arrives in several groups a few seconds apart, so a hold keeps the song from switching away and back.\n\n" ..
			"Set to " .. highlight("0") .. " to end Horde at once.",
	},

	boss_music = {
		en = "Boss Music",
	},
	boss_near_meters = {
		en = "Boss Distance",
	},
	boss_near_meters_tooltip = {
		en = "How close a boss has to be for Boss Near to play. " ..
			"It lets go once the boss is 40 m farther away than that, so moving back and forth at the edge keeps the music steady.\n\n" ..
			"The default, " .. highlight("80 m") .. ", is the distance within which the game reports a boss. " ..
			"Daemonhosts use " .. highlight("Daemonhost Distance") .. " instead.",
	},
	captain_boss_music = {
		en = "Boss Music for Captains",
	},
	captain_boss_music_tooltip = {
		en = "Counts captains as bosses, for Boss Near while one is near " ..
			"and Boss from its HP bar until it is gone. " ..
			"A captain that comes as part of a mission event, such as the Karnak Twins, plays Event instead.\n\n" ..
			highlight("Off") .. " follows the game, which reports no boss for a captain.",
	},
	weakened_boss_music = {
		en = "Boss Music for Weakened Monstrosities",
	},
	weakened_boss_music_tooltip = {
		en = "Counts weakened monstrosities as bosses, for Boss Near and Boss. " ..
			"A weakened monstrosity is one the game spawns with less than its full health.\n\n" ..
			highlight("Off") .. " follows the game, which reports no boss for a weakened monstrosity.",
	},
	daemonhost_boss_music = {
		en = "Boss Music for Daemonhosts",
	},
	daemonhost_boss_music_tooltip = {
		en = "Counts daemonhosts as bosses, for Boss Near while one is within " ..
			highlight("Daemonhost Distance") .. " and Boss from its HP bar until it is gone.\n\n" ..
			highlight("Off") .. " follows the game, which reports no boss for a daemonhost.",
	},
	daemonhost_near_meters = {
		en = "Daemonhost Distance",
	},
	daemonhost_near_meters_tooltip = {
		en = "How close a daemonhost has to be for Boss Near to play. " ..
			"It lets go once the daemonhost is 40 m farther away than that.\n\n" ..
			"The default, " .. highlight("20 m") .. ", is shorter than " .. highlight("Boss Distance") ..
			", since some levels keep you near a sleeping daemonhost for a long time.",
	},

	event_music = {
		en = "Event Music",
	},
	mid_event_music = {
		en = "Event Music for Mid Events",
	},
	mid_event_music_tooltip = {
		en = "Plays Event through the events partway through a mission, such as holding a position or hacking a terminal.\n\n" ..
			highlight("Off") .. " plays whatever else is going on, such as Horde, Combat, or Explore.",
	},
	end_event_music = {
		en = "Event Music for End Events",
	},
	end_event_music_tooltip = {
		en = "Plays Event through the event a mission ends with, before any escape.\n\n" ..
			highlight("Off") .. " plays whatever else is going on, such as Horde, Combat, or Explore.",
	},
	escape_event_music = {
		en = "Event Music for Escapes",
	},
	escape_event_music_tooltip = {
		en = "Plays Event while the team runs for the exit after a mission's end event.\n\n" ..
			highlight("Off") .. " plays whatever else is going on, such as Horde, Combat, or Explore.",
	},
	operation_event_music = {
		en = "Event Music for Operations",
	},
	operation_event_music_tooltip = {
		en = "Plays Event through a whole Operation, its stages and its escape included.\n\n" ..
			highlight("Off") .. " plays no Event anywhere in an Operation, so Horde, Combat, Explore, and the rest play as in a mission with no events.",
	},
	event_effects_high = {
		en = "Effects at High Intensity",
	},
	event_effects_high_tooltip = {
		en = "The effect profile in the Effects group that Event's songs play through while the game reports the event at high intensity. " ..
			"Kill, demolition, and carrying objectives start high, and most objectives turn high again as they move on.\n\n" ..
			highlight("Same as Event") .. " plays Event's own " .. highlight("Effects") .. " in Music per Situation.",
	},
	event_effects_low = {
		en = "Effects at Low Intensity",
	},
	event_effects_low_tooltip = {
		en = "The effect profile in the Effects group that Event's songs play through while the game reports the event at low intensity. " ..
			"Hacking, scanning, and collecting objectives start low, and every objective turns low a while after its intensity last rose, " ..
			"sooner while a decoder is blocked. " ..
			"Event keeps the last intensity until it is over.\n\n" ..
			highlight("Same as Event") .. " plays Event's own " .. highlight("Effects") .. " in Music per Situation.",
	},
	event_effects_same = {
		en = "Same as Event",
	},
	event_intensity_hold_seconds = {
		en = "Intensity Hold",
	},
	event_intensity_hold_seconds_tooltip = {
		en = "How long the game has to report an event at low intensity before Event turns low. " ..
			"An event turns high again at once. " ..
			"The game can flip between high and low within seconds, so a hold keeps the music from switching back and forth. " ..
			"Mortis Trials waves follow it too.\n\n" ..
			"Set to " .. highlight("0") .. " to follow every flip.",
	},
	event_intensity_fade_seconds = {
		en = "Intensity Fade",
	},
	event_intensity_fade_seconds_tooltip = {
		en = "How long the song playing takes to move from one intensity's effects to the other's. " ..
			"The effects crossfade, and the speed glides like a tape speeding up or slowing down.\n\n" ..
			"Between no effects and a profile, the effects switch at once if your audio output runs faster than 48,000 Hz.\n\n" ..
			"Set to " .. highlight("0") .. " to switch at once.",
	},
	event_hordes_keep_event = {
		en = "Event Hordes Keep Event",
	},
	event_hordes_keep_event_tooltip = {
		en = "Keeps Event playing after the game stops reporting an event, " ..
			"while the event's hordes within " .. highlight("Event Horde Distance") .. " are still after your team. " ..
			highlight("Event Music Hold") .. " starts once none are left within it.\n\n" ..
			highlight("Off") .. " follows the game, which stops reporting an event between its objectives when it has several in a row.",
	},
	event_horde_counts_for = {
		en = "Counts For",
	},
	event_horde_counts_for_tooltip = {
		en = "Whose fight with an event's hordes keeps Event playing.\n\n" ..
			highlight("Your Team") .. " counts the enemies of the event's hordes within " .. highlight("Event Horde Distance") ..
			" that are after any of you. " ..
			highlight("Only You") .. " counts only those that are after you, so a teammate's fight with them leaves your music as it is.",
	},
	event_horde_distance_meters = {
		en = "Event Horde Distance",
	},
	event_horde_distance_meters_tooltip = {
		en = "How close enemies of the event's hordes after your team have to be to keep Event playing.",
	},
	event_hold_seconds = {
		en = "Event Music Hold",
	},
	event_hold_seconds_tooltip = {
		en = "How long Event keeps playing after the game stops reporting an event. " ..
			"Some events drop that signal for a few seconds between their stages.\n\n" ..
			"Set to " .. highlight("0") .. " to follow the game exactly.",
	},

	debug = {
		en = "Debug",
	},
	diagnostic_mode = {
		en = "Detailed Logging",
	},
	diagnostic_mode_tooltip = {
		en = "Writes much more to diagnostic.log. The extra lines show every change in the game's music, " ..
			"each time the mod silences it, the game's sound events, the bosses in the level, the fights and hordes near you, the dialogue, " ..
			"when another player speaks in voice chat, and when you spectate and whom the camera shows.\n\n" ..
			"The important events are always logged, which is enough for most bug reports. " ..
			"The extra lines add up quickly, so turn this on only while tracking down a problem.",
	},
	debug_overlay = {
		en = "Debug Overlay",
	},
	debug_overlay_tooltip = {
		en = "Shows, in the top left corner of the screen, which situation the mod sees, the song playing, and how loud it plays. " ..
			"It shows on every screen, loading screens included.\n\n" ..
			"It is useful for checking which music a moment counts as.",
	},
	debug_overlay_situation = {
		en = "Show Situation",
	},
	debug_overlay_situation_tooltip = {
		en = "Shows the situation's name and what plays there, its folder, " ..
			"the override folders it looks for, the situation under a menu, and what the music waits for before it changes.",
	},
	debug_overlay_song = {
		en = "Show Song",
	},
	debug_overlay_song_tooltip = {
		en = "Shows the song's name and time, the level meter, the fades, " ..
			"and how many songs " .. highlight("Even Out Loudness") .. " has measured.",
	},
	debug_overlay_mission = {
		en = "Show Mission",
	},
	debug_overlay_mission_tooltip = {
		en = "Shows a table of the enemies near you that are after your team, each kind of horde, and the horn of the horde under way.",
	},
	debug_overlay_scale = {
		en = "Overlay Size",
	},
	debug_overlay_scale_tooltip = {
		en = "How big the debug overlay is, on top of the game's HUD Scale setting. It grows and shrinks away from the corner.\n\n" ..
			highlight("100%%") .. " is its normal size at that HUD Scale.",
	},
	debug_overlay_opacity = {
		en = "Backdrop Opacity",
	},
	debug_overlay_opacity_tooltip = {
		en = "How dark the backdrop behind the debug overlay is. The text always stays fully visible.\n\n" ..
			highlight("0%%") .. " leaves out the backdrop.",
	},
	debug_overlay_keybind = {
		en = "Toggle Debug Overlay",
	},
	debug_overlay_keybind_tooltip = {
		en = "Shows or hides the debug overlay, the same as turning " .. highlight("Debug Overlay") .. " on or off.",
	},
}

return strings
