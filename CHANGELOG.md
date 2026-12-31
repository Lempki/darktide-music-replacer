# Changelog

What changes for players in each release of Music Replacer. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the version numbers follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.9.0] - 2026-12-31

### Features

* Make Override Folder, a new key under Your Songs, makes the override folder for the moment you are in, such as `boss\chaos_spawn\` while a Chaos Spawn is the boss. Press it again while its message shows to get the next name that fits, such as `boss\cm_habs\` in Hab Dreyko. The key is unbound by default.
* `folder-names.txt` lists the names by the folder they go into, so everything a folder such as `event` can hold stands together. The names that work in every folder of a mission come after those.
* `folder-names.txt` says what the menus, cutscenes, and other moments stand for, such as The Mission Terminal beside `mission_board_view`.

### Fixes

* Rescan Audio Folders now brings Menu's songs back in the menu you have open, after none of them would play. Before, they stayed silent until you opened another menu.
* Changing what Menu plays right after its last song failed or was removed now takes effect at once. Before, no music played until the menu closed.
* An empty folder that you make while the game runs no longer brings up the message that says how many songs the mod found.
* `folder-names.txt` no longer lists the `hub_location_intro_` cutscenes, since a folder named after one of them never plays.
* Even Out Loudness no longer measures every song again after you share your `audio` folder as a ZIP file. The measurements in `loudness.txt` now count on the other player's PC too.
* `diagnostic.log` no longer says that the song playing now changes its effects or speed while no song plays, such as during a pause.
* The text files in the `audio` folder now all start the same way, with what the file holds, what happens to your edits, and what deleting it does.

## [1.8.0] - 2026-12-29

### Features

* Pause / Resume continues the game's music where it stopped, the way it continues your songs, such as Hub set to Vanilla. Before, the game's music played on unheard during the pause.

### Fixes

* With Let Songs Finish on, Pause / Resume now plays the right music when you press it after your audio output was lost, such as when you unplug your headset. Before, the end of the pause could play the song of a situation that was already over, such as Combat's after the fight, and the mod could fail with an error.
* Reloading your mods no longer crashes the game after a song name in Japanese, Korean, or Chinese letters has been shown on screen.
* Dragging a slider in the mod options no longer writes `settings.txt` and the log many times a second while the value stays the same.
* Lower for Dialogue no longer lowers your songs for announcements and other lines that you cannot hear while a menu is open. The vendors' own lines still lower them.
* Boss Near plays Boss's songs once its own would not play. Before, the game's music played.
* With Let Songs Finish on, a situation whose songs would not play takes over at once with the game's music. Before, it waited for the song playing to end.
* Your other songs in a folder keep playing when some of them fail to play. Before, the game's music could play in place of the whole folder after three failures, until you restarted the game or pressed Rescan Audio Folders.
* A song plays on evenly when you delete, move, or rename its file while it plays and another folder with the same song takes over. Before, it crossfaded with its own copy, which sounded doubled or louder.
* The debug overlay's Looks for row shows the name of a folder in red when none of its files can play. Before, the name showed as if the folder could play, or as if there were no folder.
* `loudness.txt`, `removed.txt`, `settings.txt`, and `folder-names.txt` say at the top what deleting them does, and when the mod writes over your edits. Your measurements, removed songs, and settings are kept.
* `folder-names.txt` no longer names The Orthus Offensive beside `kill_event` and `fortification_event`, nor Magistrati Oubliette TM8-707 beside `kill_event_2`, since those events are not in these missions.
* `folder-names.txt` puts `(any mission)` in brackets beside an event kind that any mission can have, so it does not look like the name of a mission.
* `folder-names.txt` lists the names for Mortis Trials and Expeditions under the folder they go into, the same way as the other moments.

## [1.7.0] - 2026-12-27

### Features

* `folder-names.txt`, a new file in the `audio` folder, lists every name an override folder can have, such as each mission's code, with the in-game name in your game's language beside it. The mod reads the names from the game at every launch, so a mission, a circumstance, a live event, or a boss that a game update adds is listed without an update of the mod.
* Override folders can be named after one circumstance alone, by the game's code for it, such as `explore\toxic_gas_01\` for Pox Gas. Before, only the names that several circumstances share worked, such as `ventilation_purge_01`, and circumstances without one had no folder.
* Override folders can be named after a whole live event, such as `explore\rotten_armor\`, which plays in every mission of that event.
* Override folders follow the conditions of a Havoc run too, such as `explore\mutator_havoc_rotten_armor\`. A folder you already have for a circumstance, such as `explore\darkness_01\`, now also plays in a Havoc run with that condition, and `explore\havoc+darkness_01\` plays only there.
* The debug overlay shows a `~` in front of a song's length while that is only an estimate, such as `~3:32`.

### Changes

* Songs that can continue stay open until the next loading screen at the latest, which uses more memory, about 2 to 7 MB for each song by its format. A FLAC or AAC song with a large cover image uses about twice its size on top of that. Before, at most 4 songs stayed open, for a minute each.
* Pause / Resume now silences all music, your songs and the game's, until you press it again or press Next Song, Previous Song, or Restart Song. The pause lasts through fights, menus, and loading screens, also when you remove the paused song, and a message after each loading screen says that the music is paused. The next press plays the music of the situation you are in, and the paused song continues where it stopped if its own situation is back. The key now also works while the game's music plays. Before, any new situation ended the pause, such as a fight or a menu.
* The On-Screen Messages group in the mod options comes near the end now, right before Debug, so the groups about the music itself come one after another. Your settings stay as they are.
* The debug overlay hides while the mod is turned off, and shows again once the mod is turned on. Before, it stayed and said `Turned off`, and its key could not hide it.

### Fixes

* The mod still loads when a game update removes the text coloring that the tooltips in the mod options use. The tooltips then show without color. Before, no part of the mod would have loaded.
* A captain or daemonhost that a game update adds now follows Boss Music for Captains or Boss Music for Daemonhosts from the start. Before, it would have played Boss Near and Boss with those settings off too.
* An error message now says when the mod's on-screen messages or the Debug Overlay cannot show, such as after a game update. Before, they were missing without a message.
* `diagnostic.log` now says when the mod cannot read the game's dialogue, voice chat, or camera, with Detailed Logging off too. Before, it said so only with Detailed Logging on.
* The check for parts that a game update has removed now also runs when the update renamed the game state that the check waits for. Before, the parts that load with a level were not checked then.
* The mod keeps working when a game update removes one of the engine functions it uses for sound and settings, and an error message says so. Where the game's music can no longer be silenced, it plays in place of your songs and Silence. Before, the mod would have failed over and over without that message.
* An error message now says when the mod cannot follow the game's boss fights after a game update, and the rest of the mod keeps working. Before, the mod would have failed over and over.
* With Detailed Logging on, `diagnostic.log` says that a boss appeared before it says that the boss is near. Before, the two lines came the other way around.
* A song that repeats keeps its right position, however many times it has repeated. Before, it drifted further off with each repeat, by up to a second for a FLAC file and by more for some MP3 files with a variable bit rate.
* A looping song that stopped near its end now also starts over from its beginning when its situation comes back within a minute. Before, it continued in its last seconds, so its ending faded in and the loop brought its start in loud.
* A song that continues where it stopped, such as when its situation comes back or after a pause, continues exactly there, however long it was away. Before, some songs continued seconds away after more than a minute, most of all FLAC files without a seek table, `.aac` files, and MP3 files with a variable bit rate.
* A song that is the only one in the folders of several situations continues where it last stopped, whichever of them played it. Before, each situation went back to where it had last played the song itself, such as Explore after a fight that a horde interrupted.
* Each override folder continues its own song when its situation comes back. Before, a song started over when another folder of the same situation had played first, such as the `menu` folder's song after a menu with a folder of its own.
* Songs continue exactly where they stopped after your audio output was lost, such as when you unplug your headset. So do paused songs and songs that wait for their situation. Before, some continued seconds away.
* The mod gives up on an audio device that keeps failing, and the game's music plays, also when your music had played for a while before. Before, it restarted its audio again and again.
* `diagnostic.log` now says when Windows has no memory for a piece of a song, which makes the song skip ahead, or for measuring a song's loudness. Before, the first was not logged at all, and the second only with Detailed Logging on.
* A FLAC song whose file does not state its length now fades in and out like any other song. Before, it started and ended at full volume.
* A FLAC song that is under a second long, or whose file does not state its length, now loops. Before, it broke off up to 4 seconds before its end or did not play at all, and the game's music played after three tries when it was the only song in its folder.
* A song that does not loop no longer goes silent long before its end with a Fade Length above 4 seconds. This happened to songs whose length Windows gives too short, such as some MP3 files with a variable bit rate.
* The mod now finds out the real length of an MP3 or `.aac` song within seconds of its start, so a song that stopped in its last 10 seconds gets a new pick at the right place, and the debug overlay shows the right length. Before, it went by the length Windows gives, which was more than a minute off for some MP3 files with a variable bit rate and seconds off for `.aac` files.
* The game's music follows the mission's zone after you turn the mod off in the hub and on again in a mission. Before, the mod kept that zone silenced for the rest of the mission.

## [1.6.0] - 2026-12-24

### Features

* Lower for Voice Chat, off by default, lowers your songs to the Lowered Volume while another player speaks in the game's voice chat. Your own voice and players you have muted leave the music as it is. Voice Chat Hold, 4 seconds by default, sets how long your songs stay lowered after the other players stop speaking.
* Spectating is a new situation, with its own `spectating` folder, for while you spectate after you die, from the moment the camera leaves your body until you control your character again, also while you wait to be rescued. It is more urgent than every other mission situation, Last Stand included, in Mortis Trials and Expeditions too, and starts a new song each time. Once you control your character again, the mission's music takes over at once, even with Let Songs Finish on. It is set to Skip by default, so the music stays as before until you set it to Custom, Vanilla, or Silence under Music per Situation.
* Vanilla Music Volume, in the Volume group, sets how loud the game's own music plays whenever it plays, from 0% to 100% of the game's music volume slider. It is 100% by default, so the game's music plays as before.
* `havoc` override folders now apply on the preparation screen and through the whole briefing, as `expeditions` and `mortis_trials` folders do. So `mission_preparation\havoc\` plays on Havoc's preparation screen, and `mission_briefing\havoc\` from the start of the briefing. Before, they applied only once the mission had loaded, seconds before the briefing ended.
* Override folders named after a mission's circumstance, such as `mission_preparation\darkness_01\` and `mission_briefing\darkness_01\` for Power Supply Interruption, now apply on the preparation screen and through the whole briefing too.
* An error message now says when a game update has removed something the mod relies on, and `diagnostic.log` names what is gone. The rest of the mod keeps working.

### Fixes

* Lower for Dialogue lowers your songs in the mission briefing and on the vendors' screens too. Before, the lines there did not lower the music.
* The game's own music no longer plays for a moment before your songs or Silence take over, such as on a loading screen, in the mission briefing, at Victory, or when an event, a horde, or a boss starts. The intro's stinger and a cutscene's music no longer do either. With Hub set to Vanilla, a loading screen with your songs now starts with up to 3 seconds without music. In a folder that mixes songs with a Vanilla marker, the game's music still plays until the pick is made.
* A circumstance folder inside `victory` or `defeat`, such as `victory\darkness_01\`, keeps playing on the score screen. Before, the mod stopped looking for the circumstance once the score screen opened.
* A cutscene that plays as a video, such as a debriefing after a mission, no longer counts as an open menu. Cutscene plays through it as you set it, and Lower for Menus leaves its songs at full volume. Before, Menu took over when it had songs or was set to Vanilla or Silence.
* Lower for Dialogue lowers your songs for the voices in cutscene videos too, such as the debriefings after a mission. Before, the lines there did not lower the music.
* With Resume Songs on, the Mission Preparation song continues where it stopped after the first menu you open on the preparation screen too, such as the Esc menu. Before, closing the first menu there started a new song.
* Boss Near no longer plays for Rodin Karnak in Spillway, since the game reports no boss while he is alive. Boss already left him out. Before, Boss Near played while he was within Boss Distance and no more urgent situation played, such as with Event set to Skip, or for a moment after his event ended.
* With Boss Music for Daemonhosts on, Havoc's ritual daemonhost plays Boss from its HP bar until the game reports it gone, as the other daemonhosts do. Before, it had only Boss Near, while it was within Daemonhost Distance.
* With Boss Music for Captains or Boss Music for Daemonhosts on, a captain or daemonhost that the game spawns with less than its full health plays Boss Near and Boss too. Before, it also needed Boss Music for Weakened Monstrosities.
* Horde's and Event's songs change to Effects at High Intensity or Effects at Low Intensity also when the intensity changes while another situation starts and ends within a moment. Before, the song kept the old effects until the next change of intensity.
* Hub plays on through the reward screen at Dukane's Havoc Terminal, which shows a change of your Havoc rank or charges, or your weekly rewards. Before, the Mission Preparation song played there, since the game reports the preparation screen.
* An error message, red by default, keeps its place in the corner and stays for twice the Message Duration, and other messages show beside it. Before, the messages that followed it pushed it away, at launch within about a second.
* FLAC and AAC songs with a large cover image inside them now play. Before, the mod skipped them, since Windows does not open a `.flac` file with more than about 4 MB in front of its audio, or an `.aac` file with more than about 2 KB. The mod never changes your files.
* `diagnostic.log` says why a skipped file cannot be played when the file is empty, a web page, or an Ogg or AIFF file with another format's name, such as an Ogg file named `.flac`.
* A song now fades out right before its real end when Windows gives it a wrong length, as it does for FLAC files, `.aac` files, and some MP3 files with a variable bit rate. Before, such a song faded out too early or ended without its whole fade.
* `settings.txt` is now written at the first launch after an install through Vortex too. Before, it was missing from the `audio` folder until the next launch or until you changed a setting.

## [1.5.0] - 2026-12-13

### Features

* The `audio` folder keeps the mod options that go with your songs in `settings.txt`, so a copy of the folder plays as yours does. Keys and Debug stay each player's own. A setting changed in game is written to the file, and Rescan Audio Folders applies edits made by hand. The first launch after updating writes the file from your current mod options.
* Lower Volume and Raise Volume, in Playback Controls, lower and raise Custom Music Volume by 5% in game, and the message says the new volume. Both start unbound.
* Lower for Dialogue, off by default, lowers your songs to the Lowered Volume while someone speaks: the mission giver and other vox lines, the people of the Mourningstar, the NPCs in missions, a boss's story lines, and the voices in cutscenes. The operatives' own lines and the enemies' shouts leave the music as it is.
* Lower for Menus, on by default, lowers your songs to the Lowered Volume while a menu is open, as the mod always did. Turn it off to keep your songs at full volume in menus while Lower for Dialogue still lowers them.
* The debug overlay's new Mission section is a table of the enemies after your team: those within Combat Distance, then each horde, event horde, patrol, and hound pack, with how many enemies each has, the nearest one's distance, how many are after you, and the horn of the horde under way.
* Hits Start Combat, in Combat Music, lets a melee hit, a ranged hit, or both by an enemy start Combat, even with fewer enemies near than Combat Enemies.
* Dodges Start Combat, in Combat Music, lets a dodge of an enemy's attack start Combat too.
* Suppression Starts Combat, in Combat Music, lets being suppressed by enemy fire start Combat too.
* Disables Start Combat, in Combat Music, plays Combat for as long as an enemy holds you, as a Trapper's net or a Hound's pounce does.
* Effects at High Intensity and Effects at Low Intensity, in Horde Music, play Horde through another effect profile as the game reports the horde at full strength or thinning out. Intensity Hold waits out the game's quick flips before Horde turns low, and Intensity Fade crossfades the effects and glides the speed instead of switching at once. Horde's override folders can be named `high_intensity` and `low_intensity` too, as Event's already can.
* Event Music has the same four settings for the event's intensity: Effects at High Intensity, Effects at Low Intensity, Intensity Hold, and Intensity Fade.
* Event Hordes Keep Event, in Event Music, off by default, keeps Event playing after the game stops reporting an event while the event's hordes within Event Horde Distance, 30 m by default, are still after your team. Counts For and Event Horde Distance set what counts, and show while it is on. Some events are several objectives in a row with no event music between them, such as Warren 6-19's gauntlet.
* Event Music for Mid Events, End Events, Escapes, and Operations, in Event Music, choose which kinds of events play Event. Each is on by default, as the game plays its event music for all of them. Turn one off, and that kind plays whatever else is going on, such as Horde, Combat, or Explore.
* Counts For, in Combat Music, chooses whose fight Combat follows: Your Team, as before, or Only You, which counts only the enemies after you.
* The debug overlay comes in three sections, the situation, the song, and the mission, which Show Situation, Show Song, and Show Mission under Debug Overlay each show or hide. Show Mission starts off, so the overlay shows the situation and the song as before. Its key and Debug Overlay still hide all of it, and keep the sections you chose. The Waiting row now sits with the situation.

### Changes

* Event's `high_intensity` and `low_intensity` override folders turn low only once the game's low has lasted Intensity Hold, 5 seconds by default, and keep the last intensity until the event is over. Before, the folder switched with every flip of the game's intensity.
* Combat starts once enemies near you are after your team, 3 within 30 m by default, which Combat Enemies and Combat Distance in the new Combat Music group change, and plays until none of them are left. Before, Combat followed the game's combat state, which turns on for an enemy far away that targets you, as while you wait at the start for your team, and drops out in the lulls of a fight, which switched to Explore and back.
* Horde Detection, in the new Horde Music group, can make Horde follow the enemies of a horde near you instead of the game's horde state, 5 within 30 m by default. Counts For, Hound Packs Count, Patrols Count, Horde Enemies, High Intensity Enemies, and Horde Distance set what counts, and show while Enemies Near is chosen. High Intensity Enemies, 10 by default, sets how many make the horde's intensity high. Like the Game, the default, plays Horde as before.
* Combat Music Hold, Horde Music Hold, and Event Music Hold are now at the end of Combat Music, Horde Music, and the new Event Music, and keep the values you set. The Music Holds group is gone. Horde Music Hold's default is now 8 seconds, as long as the other holds, so Horde no longer switches away and back between a horde's groups. If you already have the mod, your setting stays as it is.
* Boss Distance now comes first in Boss Music, since it applies to every boss. Daemonhost Distance now sits under Boss Music for Daemonhosts and shows only while that is on. Both keep the values you set.
* Menu Volume is now Lowered Volume, and keeps the value you set. The debug overlay's Ducked marker is now Lowered, the same as the setting. It lights up blue, apart from the gold Loudness marker, and says why the music is lowered: Menu or Dialogue.
* A song fades out over Fade Length when Silence takes over, the same as a switch to another song, and over Key Fade Length when a key picks a Silence marker. Before, it always faded out over half a second. A switch to the game's music still takes half a second.

### Fixes

* A looping song that would have less than a second left after its fade-in starts over from its beginning when its situation comes back. Before, it continued in its last seconds, where many songs fade to near silence, so its fade-in passed unheard and its start came in at full volume as it looped.
* The override folder docs say which events start at high intensity and which at low: kill, demolition, and carrying objectives start high, and hacking and collecting objectives start low. Before, they said every event starts high.
* With Let Songs Finish on, a switch to a situation whose folder holds only a Vanilla or Silence marker happens at once. Before, the song playing now played to its end first.
* Remove from Rotation on the Menu situation's last song stops that song at once. Before, it played on until the situation underneath took over.
* Even Out Loudness shows its `Even Out Loudness measured 12 songs.` notice and saves `loudness.txt` when the song it measured last is removed from rotation or deleted partway through. Before, the notice did not show, `loudness.txt` waited until the next batch or the game closed, and the next batch's notice counted the songs of both.
* A song that Lowered Volume lowers stays lowered as it fades out for the Menu situation's own songs, such as when you open a vendor with songs of its own from the Esc menu. Before, it rose back to full volume while it faded out.
* Boss Near follows the teammate you watch while you are dead or wait to be rescued, as the game's own music does. Before, it stopped following bosses once your character was gone, so a boss that came near did not start it, and one already near kept it playing after moving away.
* A game mode folder inside `victory` or `defeat`, such as `victory\havoc\` or `victory\mortis_trials\game_score_win\`, keeps playing on the score screen. Before, the mod stopped looking for the game mode once the score screen opened.

## [1.4.0] - 2026-11-29

### Features

* An Effects group plays your songs through a reverb, XAudio2's own, with a Reverb Room of 29 places, from a padded cell to a large hall, a hangar, or a cave, and a Reverb Mix, a Reverb Strength, a Reverb Decay, a Reverb Pre-Delay, and a Reverb Damping.
* The Effects group also plays them through an EQ, whose EQ Bass, EQ Low Mids, EQ High Mids, and EQ Treble raise or lower those parts of the music by up to 18 dB, and through an echo, with an Echo Mix, an Echo Feedback, and an Echo Delay.
* Playback Speed plays your songs from 50% to 200% of their own speed, with the pitch moving along, as on a tape.
* The Effects group holds four effect profiles, each with its own Use Reverb, Use EQ, Use Echo, and Use Playback Speed, and its own settings for each. Global plays for every situation and starts with every effect off. Profiles 1 to 3 start as examples, a hall, a cave with an echo, and half again as fast, and are yours to change. A Reset Profile button puts a profile back to its own defaults.
* Each situation's own Effects under Music per Situation picks Global, another profile, or None, so only the hub can play with reverb, or boss fights can play faster and with an echo. The game's own music always plays without effects.
* An override folder's name can combine conditions with `+`, such as `boss\chaos_spawn+havoc\` for a Chaos Spawn in a Havoc run, which plays only while all of them apply. A folder with more conditions wins over one with fewer.
* Override folders can be named after a mission's circumstance, such as `darkness_01` for Power Supply Interruption or `hunting_grounds_01` for Hunting Grounds, and, in `event` and `mortis_trials_wave`, after the event's intensity, `high_intensity` or `low_intensity`.
* A Vanilla marker, an empty file named `vanilla` or `vanilla.txt`, puts the game's music into any folder. Among songs, the game's music is one more pick in the rotation, and it plays until the situation changes. Alone in a folder, it keeps the game's music there, so `event\spillway\vanilla` keeps Spillway's own event music while other missions' events play your songs. Next Song, Previous Song, and Remove from Rotation work on it as on a song, and Restart Song and Pause / Resume say `The game's music is playing`. With Resume Songs on, a situation that comes back plays the game's music again if the marker was its pick. The debug overlay's tag says `Vanilla, marker`.
* A Menu situation plays songs of its own while a menu or a vendor is open, over any situation, in the hub, at character select, or in a mission. With Resume Songs on, the situation's song continues where it stopped once the menu closes. Folders inside `menu` are named after the open screen, such as `menu\crafting_view\` for the Shrine of the Omnissiah, after the kind of menu, such as `menu\vendor_menu\` for every vendor, and after the situation underneath, such as `menu\hub\`. With its folders empty, menus leave the music as before.
* A Silence marker, an empty file named `silence` or `silence.txt`, puts silence into any folder the same way. Among songs, silence is one more pick, and alone in a folder, it keeps that moment silent, so `boss\chaos_spawn\silence` plays nothing while a Chaos Spawn is the boss and other bosses play your songs. The debug overlay's tag says `Silence, marker`.

### Changes

* Meat Grinder's settings moved to the top of Music per Situation, as Meat Grinder Music and Meat Grinder Situation, above the Situation dropdown, so trying out a situation's songs there needs no switching between groups. Your choices stay as they were.
* Menu Volume no longer lowers the music on the score screen after a mission, which the game reports as a menu, and leaves the Menu situation's own songs at full volume.
* The debug overlay keeps one width, so long names no longer stretch it, and cuts a long song or folder name short to fit. Its Folder row is labeled, a Looks for row lists the override names the moment looks for and shows which have folders, and an Underneath row names the situation under a menu. These rows always show, and a line sets them apart from the song's rows. The Menu marker beside the meter is now Ducked, which lights only while the music is lowered.
* Under Music per Situation, each situation's Shuffle and Repeat Song offer Global in place of Default, which follows the Playback group's setting as before. Your choices stay as they were.
* A message that names a song, such as `Now playing: Song.mp3`, draws its own words in a darker shade of Message Color, so the song's name stands out.
* The mod's scripts sit in folders by area, under `scripts\mods\MusicReplacer\modules\`. If you update by hand, extracting over 1.3.0 leaves its scripts in `scripts\mods\MusicReplacer\` beside the new folders. Nothing loads them, so they do no harm, and deleting the `scripts` folder before you extract the new version removes them while your songs in `audio` stay.
* Even Out Loudness measures no copy of a measured song again, even one with another file name or a new write time, such as a song copied in with a new name. A file that has no measurement yet is first compared with the measured songs of exactly its size, and an identical file takes over that song's measurement.

### Fixes

* A song that continues after the mod restarts its audio, such as after a headset drops out, keeps its situation's Volume and Fade Length, instead of playing at the full Custom Music Volume and fading out over the Playback group's Fade Length.
* A song that plays on into another situation, such as from Boss Near into Boss, follows the new situation's Repeat Song. Before, it kept looping or kept moving on as the situation before had it.
* Losing the audio device while one song fades into another restarts the mod's audio and plays the new song. Before, the new song and the next ones counted as files that would not play, so the situation played the game's music until Rescan Audio Folders.
* Rescan Audio Folders makes the mod notice changed files again after the whole `audio` folder was deleted and made again while the game runs. Before, files added after that went unnoticed until the game restarted.
* The debug overlay's tag says `Vanilla, no audio output` as soon as the audio output is lost, such as when you unplug your only headset. Before, it went on saying `Custom` until the situation changed.
* With Let Songs Finish on, a looping song ends with the pass it is in when the situation changes in its last 4 seconds, and the waiting situation takes over. Before, the song faded out and the music stayed silent for one more length of the song.
* A song that continues where it stopped, such as when its situation comes back or after the mod restarts its audio, starts exactly there. Before, it started where Windows' decoder landed, which for some files is earlier, so a bit of it played twice and its end fade ended before the song did.

## [1.3.0] - 2026-11-21

### Features

* Notice Color and Error Color settings in the On-Screen Messages group color the messages about something you need to know and about something that went wrong, amber and red by default.
* For Notices and For Errors settings in the On-Screen Messages group, both on by default, turn each of those kinds of message off on its own. A notice or error that does not show is still written to `diagnostic.log`.
* A Look setting in the On-Screen Messages group, Default or Custom, keeps the group short. Custom shows the settings for the messages' size, colors, backdrop, corner, and offsets, and Default draws the default look while your changes stay saved. If you changed the look before, choose Custom to get it back.
* A notice says how many songs the mod found and in how many folders, such as `Found 128 songs in 9 folders.`, once it has checked them at launch, after Rescan Audio Folders, and after your files change. With no songs, it says where to put them. When files were skipped, a second notice says how many and why: a format the mod does not play, such as `.ogg` or `.opus`, or a file Windows cannot open. `diagnostic.log` names each one.
* A notice says how many songs Even Out Loudness measured once it has measured every song that needed it, such as `Even Out Loudness measured 12 songs.` Nothing shows when no song needed measuring.
* A Toggle Debug Overlay key in the Debug group shows or hides the debug overlay, so you can check it in a mission without opening the mod options. It starts unbound.
* Boss Near is a situation of its own, with a `boss_near` folder, for a boss that is near before its fight starts. It plays once the boss is within the new Boss Distance, 80 m by default, the distance the game's own boss music uses. It stops once the boss is 40 m farther away than that. It is more urgent than Horde, as the game's own boss music is. With its folder empty, it does what Boss is set to, so your boss songs start as the boss comes near and go on playing into the fight.
* Daemonhost Distance, 20 m by default, does the same for daemonhosts, with Boss Music for Daemonhosts on. Boss Music for Weakened Monstrosities, off by default, counts the weakened monstrosities the game's own boss music leaves out.
* Music per Situation shows one Situation dropdown, and below it only the chosen situation's settings, so the menu no longer grows by a row per situation. Your choices for each situation stay as they were.
* Each situation has a Volume, as a share of Custom Music Volume, and its own Shuffle, Repeat Song, and Fade Length, which follow the Playback group until you set them. Toggle Shuffle and Toggle Repeat Song change the situation's own choice while it has one, and the message names the situation.
* Each situation has a Restore Removed Songs button that puts back only its own removed songs. The Your Songs button is now named Restore All Removed Songs.
* Cutscene is a situation of its own, with a `cutscene` folder, for story cutscenes and the Mourningstar's scenes. It is set to Vanilla, so cutscenes keep the game's music unless you choose Custom or Silence, which stop only the cutscene's music and leave its voices and sounds. Each cutscene's name is an override folder too, such as `cutscene\path_of_trust_03\`.
* Mission Intro is a situation of its own, with a `mission_intro` folder and the choice of Custom, Vanilla, or Silence in Music per Situation. With your songs or Silence, the game's intro music and its stinger stop. With the folder empty, the intro keeps the game's music as before.

### Changes

* The mod's errors show as on-screen messages in Error Color instead of in the chat, where the game and other mods post too. Each says what went wrong and that the details are in `diagnostic.log`, where the full reason goes.
* An on-screen message wider than a third of the screen, such as one with a long song name, is cut there and ends with `…`, instead of reaching across the screen. `diagnostic.log` keeps the whole text.
* Every on-screen message is also written to `diagnostic.log`, since a message shows for only a few seconds.
* A new on-screen message waits for the message it pushes to slide away before it fades in, so the pushed message no longer seems to stay where it was.
* Even Out Loudness is on by default, so songs from different sources play at about the same loudness from the start. If you already have the mod, your setting stays as it is.
* `loudness.txt` and `removed.txt` live in the `audio` folder instead of `%APPDATA%`, so a copy of the folder brings its loudness measurements and removed songs along, and they work whatever letters your Windows username has. The first launch moves the old files there. `diagnostic.log` stays in `%APPDATA%`.
* Event Music Hold is 8 seconds by default, up from 5, so an event's song plays on through the longer pauses between its stages, such as the prologue's. If you already have the mod, your setting stays as it is.
* Boss plays from the moment a boss's HP bar shows until the game reports the boss gone, which never drops while the boss lives, so the Boss Music Hold setting is gone. A weakened monstrosity plays no boss music by default, as in the game, and Expeditions keep to their own situations, with no boss music for captains or daemonhosts there either.
* With Boss set to Skip, Horde and Combat play through a boss fight for as long as a horde or fight goes on. Before, the game's boss state hid them, so they played only for as long as Combat Music Hold or Horde Music Hold kept them, and Explore after that.
* A new on-screen message pushes the one showing away from the corner, where it shrinks to three quarters of its size and stays for the rest of its own Message Duration, instead of crossfading it away. Two messages close together are now both readable.
* The on-screen messages are 15% smaller at the same Message Size, so at 100% both lines fit below the player portrait in the bottom left corner.

### Fixes

* Song and folder names in Japanese, Chinese, Korean, or Cyrillic letters draw in full in the on-screen messages and the debug overlay, whatever language the game runs in, instead of as empty boxes. The game's own fonts for those languages load the first time a name needs them.

## [1.2.0] - 2026-11-12

### Features

* A Shuffle setting, on by default, in the Playback group. Turned off, each folder plays in the order File Explorer sorts it by name, and continues after the song it played last. Previous Song then goes to the song before in that order, and from the first song to the last.
* A Toggle Shuffle key turns Shuffle on or off, and the message says which. It starts unbound.
* A Repeat Song setting, off by default, in the Playback group. Turned on, the song playing now loops with no gap, and so does every song after it, until you turn it off. A Toggle Repeat Song key turns it on or off, and the message says which. It starts unbound.
* A Let Songs Finish setting, off by default, in the Playback group. Turned on, a song plays to its end before a situation that ranks the same or lower takes over, such as explore after a fight. A switch to a situation that ranks higher, to the game's music, or to silence still happens at once, and Next Song ends the wait.
* A Skip choice joins Custom, Vanilla, and Silence for the mission situations that rank above another, such as Combat, Boss, and Event. A skipped situation lets the one ranked below it play on, such as explore through fights with Combat skipped. The skipped situation's own game music stays silenced while your songs play, and the debug overlay's tag names it, such as `Custom, boss skipped`.
* The debug overlay has Fade in and Fade out rows, with each fade's level and seconds left while the music fades, and the name of the song fading out.
* With Detailed Logging on, the log names each boss in the level when it appears, picks or loses a target, and is gone, with its distance from you.

### Changes

* A folder plays each of its songs once before any song repeats, instead of only avoiding the song that just played.
* Next Song returns to the songs Previous Song went back past before it moves on to a new one, and so does a song that ends by itself.
* The debug overlay's Waiting and Measuring rows always show, so the overlay keeps its height. While nothing counts down or needs measuring, they are greyed out and say so, such as `none` or `all measured`.
* With several bosses in the fight, the boss override folder of the one that came first plays until that boss dies or despawns, so bosses that come back to back no longer change the music each time. Before, the boss that came last took over.
* Character select keeps its music while you pick a mission or wait for one from there, as some mods allow. Before, the game's music played.
* Every loading screen plays the Loading folder, wherever it leads, and Mission Briefing plays only in the briefing, also when you join a mission in progress. Before, the loading screen back to the hub after leaving the preparation screen played Mission Briefing, and so did a loading screen on the way into a mission that lasted over 3 seconds.

### Fixes

* Windows no longer fades your music out while Windows Media Player plays.
* Next Song keeps the song playing and says `No songs left in` the folder when you deleted the folder's songs while the game runs. Before, it said that no song of yours was playing.
* Restart Song and Previous Song keep a song playing whose file you deleted or moved while it played, and say so. Before, they tried to open the file again, and the music fell back to the game's or jumped to another song.
* Restart Song loops a song that became its folder's only one while it played, as such a song does when it starts by itself.
* With a mod that returns you to character select after a mission instead of to the Mourningstar, victory and defeat music no longer plays again from its start once you leave character select.
* A mission or game mode folder inside `title_screen`, `character_select`, `hub`, or `loading` never plays, as the override folder docs say. Before, one inside `loading` played on the first loading screen of a trip into that mission.

## [1.1.0] - 2026-11-06

### Features

* A Next Song key, in the new Playback Controls group of the mod options, crossfades to another song from the folder playing now and shows the song's name. In a folder with only one song, it keeps that song playing, or resumes it while it is paused, and says so. It starts unbound.
* Previous Song and Restart Song keys join Next Song. Within a song's first 3 seconds, Previous Song goes back to the song that played before it in the same situation, and later it starts the song over, as most music players do.
* A Pause / Resume key pauses your song while the game's music stays silent, and resumes it where it stopped.
* A Key Fade Length setting, 0.5 seconds by default, sets how long the playback keys crossfade, apart from the Fade Length that situation changes use. A key that starts the song playing now over jumps to its start instead of crossfading the song with itself.
* A Remove from Rotation key takes the song playing now out of its folder's rotation on a second press while its question shows, and moves on to another song. The file stays on disk, and the removed songs are listed in `removed.txt` beside `loudness.txt`. A Restore Removed Songs button puts them all back.
* On-Screen Messages show what each playback key did, and the name of each song the mod starts by itself, as one calm line in a corner of the screen that fades out after a few seconds. They show on every screen, loading screens and the mission briefing included. Settings in the new On-Screen Messages group turn them off for key presses or song changes, and set how long they stay, how long they fade out, their size on top of the game's HUD Scale, their color, corner, and position, and the opacity of the dark backdrop behind them. The color setting needs DMF from August 2026 or newer.
* The debug overlay shows a Measuring row while Even Out Loudness has songs left to measure, with a bar and a count such as `12 / 40`. It counts only the songs that need measuring, not those measured before.
* The debug overlay's Level row shows `not measured` instead of the song's level while Even Out Loudness is on and the song was not yet measured when it started. Such a song plays at its own level until its next start.

### Changes

* The mod options have three new groups and a new order: Your Songs, Playback, Playback Controls, Volume, On-Screen Messages, Music per Situation, Meat Grinder, Boss Music, Music Holds, and Debug. Rescan Audio Folders moved from Playback to Your Songs. Every setting keeps its value.
* Rescan Audio Folders creates any situation's folder that went missing while the game runs, so it no longer takes a restart.
* A situation that switches back to an override folder it already played continues that folder's song where it stopped, with Resume Songs on. Rolling Steel goes back and forth between its first two stages, so stage folders no longer start their songs over each time.
* Even Out Loudness measures a song copied into several folders only once, so measuring a library with shared songs takes less time.
* Even Out Loudness measures the song playing now first, then the rest of the folder it plays from, such as an override folder, then the rest of the situation's songs. Before, it measured all of the situation's songs, override folders included, in the order they were listed.
* The debug overlay's label column is a little wider, so the Level row's meter and markers sit further right.
* The debug overlay follows the game's HUD Scale setting, with Overlay Size on top of it.
* The debug overlay's backdrop touches the top and left edges of the screen, as the on-screen messages' does, instead of sitting a little in from them.

### Fixes

* A song that resumes after it was started over, or picked again within a minute of fading out, continues from where it stopped, instead of from where its earlier play faded out.
* A song that Even Out Loudness could not get the memory to measure is tried again once its file changes, or on Rescan Audio Folders, instead of at every listing of the folders.
* When drawing the debug overlay fails, the log says why, once for each failure, instead of the overlay freezing with nothing in the log.
* Rescan Audio Folders lets Even Out Loudness measure a song again that it could not measure before, such as a file that was locked at the time. Before, it tried such a song again only once the file changed.
* Even Out Loudness keeps no level for a song whose reading fails partway, instead of the level of only its first part. Such a song is measured again once its file changes, or on Rescan Audio Folders.

## [1.0.0] - 2026-10-30

First public release.

[Unreleased]: https://github.com/Lempki/darktide-music-replacer/compare/v1.9.0...HEAD
[1.9.0]: https://github.com/Lempki/darktide-music-replacer/compare/v1.8.0...v1.9.0
[1.8.0]: https://github.com/Lempki/darktide-music-replacer/compare/v1.7.0...v1.8.0
[1.7.0]: https://github.com/Lempki/darktide-music-replacer/compare/v1.6.0...v1.7.0
[1.6.0]: https://github.com/Lempki/darktide-music-replacer/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/Lempki/darktide-music-replacer/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/Lempki/darktide-music-replacer/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/Lempki/darktide-music-replacer/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/Lempki/darktide-music-replacer/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/Lempki/darktide-music-replacer/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/Lempki/darktide-music-replacer/releases/tag/v1.0.0
