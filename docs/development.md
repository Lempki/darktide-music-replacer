# Development

How to build, test, and work on Music Replacer. How the game's music works is covered in [wwise-states-and-events.md](wwise-states-and-events.md), and how the game reports its missions and modes in [missions-and-modes.md](missions-and-modes.md). Every part of the game that the mod relies on is listed in [game-parts.md](game-parts.md).

* [Building and testing](#building-and-testing) has the commands, and what they need.
* [Deploying](#deploying) copies a build straight into the game.
* [Logs](#logs) says where the logs are.
* [Conventions and CI](#conventions-and-ci) covers the hooks, the checks on GitHub, and the changelog.
* [Contributing](#contributing) covers pull requests and translations.
* [Why the mod uses Windows' own audio](#why-the-mod-uses-windows-own-audio) compares it with the way early versions played music.
* [How playback works](#how-playback-works) covers decoding, fades, lost audio devices, and measuring loudness.
* [Checking the game's code](#checking-the-games-code) says how the mod notices what a game update has removed.
* [Project structure](#project-structure) lists every file, with what it does.
* [Roadmap](#roadmap) says where planned work is listed.

## Building and testing

```powershell
tools\build.ps1           # Build dist\MusicReplacer.zip, for Vortex "Install from File".
tools\build.ps1 -Deploy   # Also copy the source straight into the installed mod folder.
tools\test.ps1            # Run the specs under tests\spec with LuaJIT.
luajit tools\player_demo.lua <file A> <file B> [--silent]   # Play two files through the mod's player outside the game.
luajit tools\check_folder_names.lua <folder-names.txt> [<game source>]   # Check the override folder names in the docs against the game's.
luajit tools\check_game_parts.lua <game source>   # Check that the game still has every part in docs\game-parts.md.
luacheck .                # Static analysis with the settings in .luacheckrc.
uvx pre-commit run --all-files   # The shared dev-standards hooks: prose rules, synced config files, and file hygiene.
```

The specs need [LuaJIT 2.1](https://luajit.org/) on `PATH`, the same Lua runtime the game uses. `tools\test.ps1` exits non-zero when any spec fails. The Windows calls themselves need real audio hardware, so they are checked with `tools\player_demo.lua` rather than in the specs.

Static analysis needs [luacheck](https://github.com/lunarmodules/luacheck) on `PATH`. The standalone `luacheck.exe` from its releases page is enough.

## Deploying

`-Deploy` is the fast iteration path, since a change can be tested by restarting the game rather than reinstalling through Vortex. The ZIP stays the real artifact, and a Vortex purge discards anything deployed this way.

* It copies the staged files over the installed ones, including `MusicReplacer.mod` and the stamped `info.json`.
* It only adds missing folders to `audio\`, and never touches their files.
* It never deletes a file, so remove a module that was deleted from the source by hand.

The build stamps the packaged `info.json` with the commit and build time, and the mod logs it at startup. A `-dirty` suffix means the packaged files had uncommitted changes.

`audio\` is not part of this repository. The ZIP carries its empty folders, and the mod creates any that are missing.

## Logs

* `%APPDATA%\Fatshark\Darktide\MusicReplacer\diagnostic.log`, with the previous launch's log beside it as `diagnostic-prev.log`. Detailed Logging adds the game's music state changes, the silencing, and the game's sound events.
* The game's console logs, in `%APPDATA%\Fatshark\Darktide\console_logs\`.

## Conventions and CI

The repository follows the shared conventions in [dev-standards](https://github.com/Lempki/dev-standards). Install its hooks once per clone with `uvx pre-commit install`. They do two things:

* They keep the managed blocks in `.editorconfig`, `.gitattributes`, and `.gitignore` in sync.
* They check comments and Markdown against the prose rules.

The hooks recognize this as a Lua repository by its `.luacheckrc`, so it needs no settings file.

CI runs on every push to `main` and every pull request:

* dev-standards' Lua workflow runs the hooks, luacheck, and the specs under LuaJIT.
* A job of its own runs `tools\build.ps1` on Windows PowerShell, so a package whose layout would install wrongly fails CI.

A change that players notice adds a line under Unreleased in [CHANGELOG.md](../CHANGELOG.md), in its commit. A release renames Unreleased to its version and date, and a short form of it goes to the mod's Nexus changelog.

## Contributing

Pull requests and [issues](https://github.com/Lempki/darktide-music-replacer/issues) are welcome. Before you open a pull request, run the checks under [Building and testing](#building-and-testing).

### Translations

The mod options and the on-screen messages take their text from `scripts/mods/MusicReplacer/MusicReplacer_localization.lua`. Each string is a table with one entry per language, keyed by the game's language ID, such as `en` for English and `de` for German. DMF shows a string in the game's language, and falls back to `en` when that language has none.

Two kinds of text stay in English: the debug overlay's own texts, since the overlay is a diagnostic tool read in bug reports, and the details of each error, which go to `diagnostic.log`.

* To add a language, add an entry next to `en` in every string, for example `de = "..."`.
* The situation dropdowns build their English tooltips with `source_tooltip()`. A translation writes each tooltip as its own full text instead, since the sentence order differs between languages.
* `highlight()` colors the key words in a tooltip, such as the names of the choices, so keep it around the translated words.
* DMF formats the strings the mod names, such as each setting's title and tooltip, so `%%` in them shows as a single percent sign.

## Why the mod uses Windows' own audio

Early versions of the mod played the music through ffplay, FFmpeg's player program. The [Audio Plugin](https://www.nexusmods.com/warhammer40kdarktide/mods/196) and [Darktide Local Server](https://www.nexusmods.com/warhammer40kdarktide/mods/211) mods started it as a process of its own. That route had limits the mod could not work around:

* Each song ran in its own ffplay process, which took its volume when it started.
* Lowering a volume slider could follow at once through that process's Windows audio session. Raising it past the starting volume meant restarting the song, with a brief cut.
* Without volume control at run time, there could be no true crossfades and no lowering of the music in menus.
* Every request went through the local server, which added a slight delay.
* The process outlived the game, so a hard crash could leave a song playing until it ended.
* The Audio Plugin fixed the folder layout at one level deep, so a folder could not hold override folders.
* Players needed two more mods.

Playing through Media Foundation and XAudio2 inside the game's own process removes every one of these limits. The mod needs no other mod beyond the mod loader and DMF, and it ships no program or DLL, its own or anyone else's. Windows keeps the decoders up to date itself.

The cost is Ogg and Opus, which Windows decodes only for Store apps, so the mod does not list them.

## How playback works

Music Replacer decodes the files with Media Foundation, Windows' own media framework, and plays them with XAudio2 2.9, the audio engine Windows provides for games.

It calls both from Lua through LuaJIT's ffi, which the mod loader exposes as `Mods.lua.ffi`. Media Foundation starts in its lite mode, which leaves its network support uninitialized, since the mod only opens local files.

### Decoding and streaming

`media_decoder.lua` asks Media Foundation for 16-bit PCM and reads it synchronously on the game's thread, a chunk at a time, so no Windows thread ever calls back into Lua. XAudio2 voice state is polled every update rather than reported through callbacks, since LuaJIT cannot safely take calls from XAudio2's thread.

`player.lua` streams each song through a fixed pool of buffers:

* A stream has 16 slots of 0.25 seconds each, on the Windows heap and outside the game's Lua memory. That keeps 4 seconds queued, so the music plays on through a stalled frame or a busy loading screen.
* The pool is allocated once per stream, about 0.7 MB for 44.1 kHz stereo, and grows with the rate and the channels.
* A stream queues 2 slots before it starts, and each update refills at most 2, so no single frame pays for a whole refill.
* A piece of a song that Windows has no memory for is left out, so the song skips ahead there instead of stopping. The first such piece of a launch is logged on a `[decoder]` line, with Detailed Logging off too.
* Each buffer's peaks are measured in 50 ms blocks as it is queued, for the debug overlay's [level meter](debug-overlay.md#level). The meter reads the block at the voice's play position, times the stream's volume, so it shows the music as you hear it.

#### Songs with a large cover image

Windows refuses a `.flac` file with more than about 4 MB in front of its audio, and an `.aac` file with more than about 2 KB, which a cover image inside the file easily exceeds. `song_file.lua` then reads the song into memory without its cover image and tags, and Media Foundation opens it from there. The whole song stays in memory while it plays, so a song over 512 MB is skipped.

#### Song lengths

A song's length is the one Windows gives, except in these cases:

| Song | Where its length comes from |
|---|---|
| FLAC | `song_file.lua` reads the exact length that the file states, since Windows rounds it down to a whole second. |
| An MP3 or `.aac` song that plays | `media_decoder.lua` counts it, since Windows only estimates the length of an `.aac` file, and of an MP3 file that states none, and it can be more than a minute off. |

* To count a length, `media_decoder.lua` opens the song a second time as it starts, reads its audio without decoding it, and adds up how long Windows says each piece plays.
* `player.lua` reads 20 pieces on each update, in less than a millisecond. So a 4-minute song's length is known within a second, and an hour-long one's within 8 seconds.
* A length more than a second off is logged on a `[decoder]` line.
* The counted length is wrong for an MP3 file that changes its sample rate partway. The song ends at the change, and the count goes on to the file's end.
* Windows opens no song past the length it gives itself, also when the file states a longer one, so `media_decoder.lua` refuses such a position without asking.

#### Loops

* A looping stream reads on from the file's start in the same buffer, so the loop adds no gap. Silence in the file itself, such as an MP3's encoder padding, still plays.
* It counts its position from the frame where the pass playing now began. Wrapping by an estimated length would drift further with each repeat. One whole pass also gives the real length of a song that could not be counted.
* Windows brings no audio after going back to the start of a FLAC song it gives 0 seconds, which is one under a second long or one whose file states no length. `media_decoder.lua` opens such a song again at each loop point. That takes about 1 to 3 ms, and about 13 ms for one of 33 MB that plays from memory.

### Fades and parked songs

* A context change is a crossfade on an equal-power curve, and so is a playback key's switch. The settings page says how long each fade takes, under [Fade Length](settings.md#fade-length) and [Key Fade Length](settings.md#key-fade-length).
* A song's end fade goes by the song's real end once the stream has queued it, up to 4 seconds ahead. A longer fade starts by the song's length, once that is counted, and moves to the real end once that is queued.
* The master and music sliders, Custom Music Volume, and the fade to and from the Lowered Volume set every stream's gain directly, so no volume change restarts a song.

#### Parked songs

A song that fades out is paused and parked rather than freed. If the mod resumes it, the same stream fades back in from exactly where it stopped, with nothing reopened or sought. A song opened again continues where Windows lands, which was more than 50 seconds away in the worst tested files. That happens with FLAC files without a seek table and MP3 files with a variable bit rate and no length.

* A parked song stays open for as long as it can resume. `situation_playback.lua` lists the songs that can, which are the resume points and the paused song, and `audio_client.lua` frees every other song once it has faded out.
* Each parked song keeps its buffer pool, its decoder, and its file open, with 15 to 31 Windows handles.
* Beyond 12 parked songs, the oldest is closed and logged. The situations of one mission leave at most 8 without override folders. Each override folder that has played adds one, so a player with songs in many folders of `menu` gets there.
* A parked song is taken off its effects, since XAudio2 runs an effects voice for as long as a stream sends to it, even a paused one.
* A looping song that stopped near its end starts over instead. For a parked song, the time left comes from the stream, which knows its end once that is queued or its real length is known. The length Windows gives counts only for a song that has to be opened again.

The memory of a parked song depends on its format:

| Format | Memory |
|---|---|
| MP3, FLAC, WAV, and WMA | 1.5 to 2.4 MB |
| ALAC in `.m4a` | 1.8 MB |
| AAC in `.m4a` | 3.4 MB |
| `.aac` | 6.8 MB |
| A song that `song_file.lua` reads into memory | About twice the size of its audio on top |

#### Resume points

`resume_points.lua` gives each song one place, which every situation that remembers the song shares:

* A situation remembers one song for each folder it played from. A stop in any of the situations moves the song's place for all.
* Copies in several folders are one song when each is alone in its folder and `Library.same_song` finds the same name and size, which it reads from the last listing and not from the files.
* The place also holds the path the song last played from, since `audio_client.lua` keeps the open stream under that path.
* The resume points go at a loading screen, when Resume Songs is turned off, and when their file is removed, replaced, or taken out of rotation. DMF disables the hooks while the mod is off, so the loading screen is also taken from the game's `StateLoading`, which DMF reports either way.

### Device recovery

The mastering voice is created with no device ID, so XAudio2 uses Windows' virtual audio client and follows a change of the default audio device by itself. When the device is lost in a way XAudio2 cannot follow, the mod rebuilds the engine and plays the song on, fading in.

These count as a lost device or a failed engine:

* A voice that has audio queued but plays nothing for 2 seconds, since XAudio2 does not report that stall itself.
* A voice whose count of played samples goes back before the song's last buffer has played. A paused song notices nothing of a lost device, and a voice that starts after one counts from 0 again, which a working engine's voice does only at the song's end. The song keeps the place it had.
* A voice refused with an error from XAudio2 itself or from the Windows audio client. The song is tried once more on the new engine, even during a crossfade, and one refused again counts as a file that cannot be played.

Open songs outlive the engine:

* Each gives up its voice and keeps its decoder and its buffer pool, so nothing is opened again, and a parked or paused song needs no engine while it waits.
* As it resumes, it gets a voice on the new engine and queues what its pool still holds from the sample it stopped at.
* A song that was fading out is parked at once.
* A song that has ended or whose own file failed is freed instead of kept.

After 3 rebuilds in a row without 30 seconds of good playback in between, the next failure gives up, and the game's music plays. Rescan Audio Folders, or turning the mod off and on, lets it try again. The song that kept failing is then opened again, since it can be the cause.

While Windows has no audio output at all, creating the engine fails. The game's music plays, and the mod tries again every 5 seconds without counting it as a failure, so a headset that stays unplugged never makes it give up. The song that played waits with the parked ones. `resume_points.lua` lists it with Resume Songs off too, until another situation than Menu comes, and the next loading screen frees it like any other.

### Evening out loudness

* `loudness_meter.lua` measures each song's integrated loudness in LUFS following ITU-R BS.1770 and EBU R128: 400 ms blocks every 100 ms, an absolute gate at -70 LUFS, and a relative gate 10 LU below.
* Every song plays at the level that brings it to -14 LUFS, the level most streaming services play music at.
* A quiet song is only raised until its loudest sample reaches full scale, so it never clips, and by at most 12 dB, since raising a very quiet recording further mostly raises its hiss.
* A song keeps the level it started with, so one measured while it plays changes level at its next start.

### Measuring in the background

`loudness.lua` measures only while Even Out Loudness is on. It decodes each whole song, in 50 ms chunks, for at most about a millisecond per update, in this order:

1. The song playing now.
2. The rest of the folder it plays from.
3. The rest of the situation's songs.
4. Everything else.

The debug overlay shows how many songs of the current batch are measured while songs are left to measure. The log says how long measuring took once every song is measured.

The results go to `loudness.txt` in the `audio` folder, keyed by each file's size and write time, so a song is measured once and again only after its file changes. The file is written every 10 songs, once measuring is done, and on unload.

A ZIP file rounds write times to 2 seconds and holds them in local time, so an `audio` folder shared as one arrives with other write times. A result from `loudness.txt` therefore also counts for a file at the same path and of the same size, when its write time is within 2 seconds of a whole number of quarter hours away, up to 26 hours. That covers the rounding and every time zone. An edited song of the same size, such as a WAV saved again at another volume, is measured again.

A copy of a measured song takes over its result:

* A song copied into several folders keeps its file name, size, and write time, so it is measured once and every copy takes over the result.
* A copy under another name, or with a new write time, has no result of its own yet. So before decoding a song, `loudness.lua` compares it byte for byte with every measured song of exactly its size, in 64 KB chunks within the same time limit.

Reading two files costs far less than decoding one, and only identical files share a result.

### File checks

* `library.lua` measures every file's duration in the background, one file per update. A file Media Foundation cannot open is left out of the picks until its file changes, or until Rescan Audio Folders.
* A song that Media Foundation opens but the player cannot play is left out of the picks until the folders are listed again. A folder with no other song left stops retrying until then.
* A track that ends within 3 seconds of starting, and before half its length, did not really play. After 3 in a row from one folder, that folder stops retrying until then too. A song that plays for 3 seconds starts the count over.
* An override folder that stops retrying gives way to the next folder, and a context's own folder to the game's music.

## Checking the game's code

After a game update, follow the steps in [After a game update](game-parts.md#after-a-game-update). They go through the [list of the game parts the mod relies on](game-parts.md), which says for each part what reports it when it is gone. The rest of this section covers the check that the mod runs by itself.

Every hook on the game goes through `game_check.lua`, with the class given by its name:

```lua
GameCheck.hook_safe("GroupSystem", "destroy", function()
	Hordes.forget()
end)
```

The engine functions that the mod calls go through `game_engine.lua`, which lists each one:

```lua
GameEngine.set_state("music_zone", "None") -- Calls Wwise.set_state.
```

So the hooks and that list are the functions to check, and a new one is covered with nothing else to add. luacheck reports `Wwise`, `WwiseWorld`, or `Application` anywhere else in the mod's code. When the game no longer has a function, the log names it, and the hook is left out or the call does nothing:

```
[check] the game no longer has GroupSystem.destroy, which the mod relies on
```

| What is checked | When |
|---|---|
| A function of a class that the game has loaded when the mod loads | At startup. |
| The engine functions in `game_engine.lua` | At startup. |
| Registering `boss_encounter_start` and `boss_encounter_end` | Once, as soon as the game has its event manager. |
| A function of a class that loads with a level, such as `GroupSystem` | In the first level, the hub included. |
| The level's `side_system`, `dialogue_system`, `mission_objective_system`, and `cinematic_scene_system` | In the first level too. |
| `Managers.event`, which the boss events need | In the first level too. |

The player gets one message per launch, however many parts are gone, and the mod runs on without them. The check in the first level waits for the game's `GameplayStateRun`, since the game adds a level's systems over several frames before it. When a game update has renamed that state, the check runs as the first level ends instead, and names `GameplayStateRun` too.

* Without an engine function, only what needs it stops, as the table below shows.
* When the boss events cannot be registered, the log has the error, and Boss never plays. Boss Near still does.
* When a class loads with a level but lacks the function, DMF shows an error of its own too.
* Without the game's `UIManager.ui_constant_elements`, the mod's own message cannot show either. The on-screen messages and the debug overlay each log that they could not be shown, and the player gets one DMF error for both.
* A game function that fails when the mod reads the dialogue, the voice chat, or the camera is logged once for each error, with Detailed Logging off too.
* A new level system that the mod reads goes into the list at the top of `game_check.lua`.
* The check does not see a function whose parameters changed, a renamed field, or an event the game no longer sends, such as `boss_encounter_start`.
* It does not cover the engine's functions for units, positions, and the network session, such as `Unit.alive`.
* A `music_game_state` or `music_combat` value the mod does not know is only logged, as [Unknown values](wwise-states-and-events.md#unknown-values) explains.

| Missing engine function | What the player hears |
|---|---|
| `Wwise.set_state` | The game's music everywhere, in place of songs and Silence, since it cannot be silenced. |
| `WwiseWorld.stop_event` or `WwiseWorld.trigger_resource_event` | The game's music in Cutscene and Mission Intro. Elsewhere songs play, and so do the `play_exploration` events and the rest of a cutscene's music. |
| `Wwise.set_parameter` | The game's music at its own Music slider, whatever Vanilla Music Volume says, and also during a pause in a situation set to Vanilla. |
| `WwiseWorld.get_global_parameter` | No difference, except that a value the game sets itself stays until the slider or Vanilla Music Volume changes. |
| `WwiseWorld.is_playing`, `WwiseWorld.pause_event`, or `WwiseWorld.resume_event` | The game's music somewhere else in the track after a pause, since it plays on unheard. |
| `Application.user_setting` | Songs as if the game's Master and Music sliders stood at 100, and the game's music at its own Music slider, also during a pause in a situation set to Vanilla. |

Without `WwiseWorld.trigger_resource_event`, the debug overlay shows no horde's horn either.

### Override folder names

The mod itself needs no change for a new mission, circumstance, live event, boss, event kind, cutscene, or menu. A new boss counts by the tags the game gives its breed, such as `captain`, or `witch` for a daemonhost. Two things do need a change: a tag that `boss_kinds.lua` does not list, and a mission in a new game mode, which goes into `TEMPLATE_MODES` in `context.lua`.

[override-folders.md](override-folders.md) lists the names by hand. After a game update, start the game once with the mod, and check the page against the `folder-names.txt` it wrote into the installed mod's `audio` folder:

```powershell
luajit tools\check_folder_names.lua <folder-names.txt> [<game source>]
```

The script names every folder name the page lacks, and every one on the page that the game no longer has. The names that the page leaves out on purpose are at the top of the script, with the reason for each. The script checks no names under Other circumstances, since the page only points to them.

`folder_words.lua` has the words that stand beside the names the game shows no text for, such as the menus. A new name is listed without words until it has some there, and the script names those that lack them.

The list holds the menus that other mods add too. With a folder of the game's Lua code as the second argument, the script leaves those out, and names them. A menu of the game's own among them means that the code is older than the game.

## Project structure

```
darktide-music-replacer/
├── .editorconfig                        # Its managed block is synced from dev-standards.
├── .gitattributes                       # Its managed block is synced from dev-standards.
├── .github/
│   ├── dependabot.yml                   # Weekly updates of the workflow and hook versions.
│   └── workflows/ci.yml                 # Calls dev-standards' Lua workflow, and builds the package on Windows.
├── .gitignore                           # Its managed block is synced from dev-standards.
├── .luacheckrc                          # luacheck settings: LuaJIT, and the globals the game and DMF provide.
├── .pre-commit-config.yaml              # The dev-standards hooks and file hygiene checks.
├── CHANGELOG.md                         # What changes for players in each release.
├── LICENSE                              # GPLv3. It stays in the repository and is not packaged into the ZIP.
├── MusicReplacer.mod
├── README.md                            # The player guide, with links to these docs.
├── info.json                            # Version and author metadata, read by DMF at mod init.
├── scripts/mods/MusicReplacer/
│   ├── MusicReplacer.lua                # Wires everything together, with the hooks and the callbacks DMF calls.
│   ├── MusicReplacer_data.lua           # DMF mod-options widgets.
│   ├── MusicReplacer_localization.lua   # Mod options and on-screen message strings.
│   └── modules/                         # Everything else, by area. DMF loads only the three files above by name.
│       ├── situations/
│       │   ├── contexts.lua             # The catalog of contexts: their settings group, silencing, priorities, resume rules, and loading screens.
│       │   ├── context.lua              # Tracks Wwise music state, boss encounters, and the fights and hordes near the player, resolves one context string.
│       │   ├── circumstances.lua        # Names the override folders of a mission's circumstances, its live event, and Havoc's conditions.
│       │   ├── boss_kinds.lua           # Tells what kind of boss a breed is, from the tags the game gives it.
│       │   ├── bosses.lua               # Reads the bosses alive in the level, with each one's distance and target.
│       │   ├── dialogue.lua             # Tells whether a line plays that the music lowers for, from the game's lists of playing lines and subtitles.
│       │   ├── enemies.lua              # Reads each enemy after the team: its distance, its group, and whether the player is its target.
│       │   ├── hits.lua                 # Reads the hits, dodges, suppression, and disables that can start Combat.
│       │   ├── hordes.lua               # Tells which groups of enemies are hordes, patrols, or hound packs, from the sounds the game starts for them.
│       │   ├── voice_chat.lua           # Tells whether another player speaks in the game's voice chat.
│       │   ├── spectating.lua           # Tells whether you spectate, from the game's camera, and whom it shows.
│       │   ├── watched_player.lua       # Finds the player whose fight the mod follows, which is the one the camera follows.
│       │   ├── situation_settings.lua   # Reads each situation's own volume, fade length, shuffle, and repeat, or what it follows without them.
│       │   ├── suppression.lua          # Silences the game's music while a custom track plays.
│       │   ├── game_engine.lua          # Calls the engine's functions for sound and settings, and lists them for game_check.lua.
│       │   ├── vanilla_volume.lua       # Sets how loud the game's music plays, through the Wwise parameter of its Music slider, and pauses it.
│       │   └── resume_points.lua        # Remembers where interrupted songs stopped, until the next loading screen.
│       ├── songs/
│       │   ├── library.lua              # Keeps each context's file list, and checks which files can play.
│       │   ├── playlist.lua             # Picks each folder's next song, and keeps the songs Previous Song and Next Song move between.
│       │   ├── override_folders.lua     # Ranks a situation's override folders, combined ones included, by the conditions that hold now.
│       │   ├── situation_folders.lua    # Decides which folders a situation can play from, and leaves out those whose songs would not play.
│       │   ├── folder_maker.lua         # Makes the override folder for the moment, for the Make Override Folder key.
│       │   ├── folder_names.lua         # Lists every name an override folder can have in folder-names.txt, from the game's own files.
│       │   ├── folder_words.lua         # The words beside the names in folder-names.txt that the game shows no text for.
│       │   ├── removed_songs.lua        # Keeps the songs removed from rotation in removed.txt, which the library leaves out.
│       │   ├── settings_file.lua        # Keeps every setting but the keys and Debug in settings.txt, and checks what it reads.
│       │   ├── settings_sync.lua        # Applies settings.txt to the mod options, and writes changed options back to it.
│       │   ├── loudness.lua             # Measures every song's loudness in the background and keeps the results in loudness.txt.
│       │   ├── loudness_meter.lua       # Measures loudness in LUFS following ITU-R BS.1770.
│       │   └── old_files.lua            # Moves loudness.txt and removed.txt from %APPDATA% into the audio folder once.
│       ├── playback/
│       │   ├── audio_client.lua         # Plays the music: crossfades, end fades, volumes, parked songs, and recovery.
│       │   ├── player.lua               # Streams one song through media_decoder.lua and xaudio.lua from a fixed buffer pool.
│       │   ├── lowering.lua             # Decides when a menu, dialogue, or voice chat lowers the music, and how far.
│       │   ├── situation_playback.lua   # Decides what plays as situations change, waits for each change to settle, and holds the keys that act on the song.
│       │   ├── situation_effects.lua    # Decides each situation's effects and speed, and gives every profile its reverb, EQ, and echo.
│       │   ├── reverb.lua               # The Reverb Room presets, and their conversion to XAudio2's reverb parameters.
│       │   ├── equalizer.lua            # The EQ's bands, and their gains as the parameters XAPOFX's EQ takes.
│       │   ├── echo.lua                 # The Echo settings as the parameters XAPOFX's echo takes.
│       │   └── effect_profiles.lua      # The effect profiles, and each one's default settings, which Reset Profile goes back to.
│       ├── windows/
│       │   ├── native_ffi.lua           # Shared ffi plumbing for Windows APIs: GUIDs, COM calls and setup, UTF-16 strings, heap memory, files.
│       │   ├── audio_folders.lua        # Lists, checks, creates, and removes the audio folders through Windows, and measures durations.
│       │   ├── song_file.lua            # Reads a FLAC or AAC song into memory without its cover image, for files Windows refuses, and a FLAC song's length.
│       │   ├── media_decoder.lua        # Decodes audio files to PCM with Windows Media Foundation.
│       │   └── xaudio.lua               # Plays PCM through XAudio2 voices with live volume control, and through one effects voice per profile and setup.
│       ├── interface/
│       │   ├── constant_element_slot.lua # Adds one of the mod's elements to the game's always-visible UI, and removes it.
│       │   ├── on_screen_message.lua    # Times the on-screen message, such as a playback key's, and keeps its element on screen.
│       │   ├── on_screen_message_element.lua # The on-screen message's element.
│       │   ├── messages.lua             # Builds each on-screen message from its localized text, and finds the song name it holds.
│       │   ├── interface_settings.lua   # Applies the settings of the debug overlay and the on-screen messages, and creates their elements.
│       │   ├── setting_controls.lua     # The keys and buttons that change a setting themselves or bring removed songs back.
│       │   ├── fonts.lua                # Gives the mod's texts fonts for every alphabet, loading the game's own as names need them.
│       │   ├── debug_overlay.lua        # Builds the debug overlay's text and keeps its element on screen.
│       │   ├── debug_overlay_element.lua # The debug overlay's on-screen element.
│       │   └── old_settings.lua         # Carries a renamed setting's saved value over to its new ID once.
│       └── diagnostics/
│           ├── diagnostic_log.lua       # Writes diagnostic.log, keeping the previous launch's, with detailed lines on request.
│           ├── event_probe.lua          # Logs the game's Wwise event names, and changes nothing.
│           ├── game_check.lua           # Hooks the game's functions, checks the engine's, and reports what a game update has removed.
│           ├── mission_probe.lua        # Logs the current mission's name and type, and changes nothing.
│           └── boss_probe.lua           # Logs each boss's arrival, targets, and departure, and changes nothing.
├── docs/
│   ├── images/                          # The banner, the diagrams, and the screenshot that the README and the docs show.
│   ├── common-setups.md                 # What to change to get the music you want, for players.
│   ├── debug-overlay.md                 # What each row of the debug overlay means, for players.
│   ├── development.md                   # This file.
│   ├── game-parts.md                    # The parts of the game the mod relies on, and the steps after a game update.
│   ├── how-it-works.md                  # What the mod does behind the scenes, in plain words, for players.
│   ├── missions-and-modes.md            # How the game reports its missions and modes, and the mission lines in the log.
│   ├── override-folders.md              # The optional override folders, for players.
│   ├── settings.md                      # Every setting and its default, for players.
│   ├── situations.md                    # When each folder plays, and what it can be set to play, for players.
│   ├── troubleshooting.md               # Common problems and their fixes, reporting one, and the files the mod writes, for players.
│   └── wwise-states-and-events.md       # The game's music states and events, how the mod silences them, and tracing a sound.
├── tests/
│   ├── run.lua                          # Minimal spec runner, needs only LuaJIT.
│   ├── helpers/
│   │   ├── boss_breeds.lua              # The game's boss breeds with their tags.
│   │   ├── context_harness.lua          # Replays the game's real state sequences through context.lua.
│   │   ├── fake_engine.lua              # Fakes the game and DMF globals so the mod's modules run outside the game.
│   │   └── main_harness.lua             # Runs MusicReplacer.lua with stand-ins for the library, the audio client, the loudness measurements, and the Windows modules.
│   └── spec/                            # Specs, one *_spec.lua file per subject.
└── tools/
    ├── build.ps1                        # Builds the ZIP and optionally deploys straight into the installed mod folder.
    ├── check_folder_names.lua           # Checks override-folders.md against a folder-names.txt that the mod wrote.
    ├── check_game_parts.lua             # Checks game-parts.md against the game's source.
    ├── player_demo.lua                  # Plays two files through player.lua outside the game.
    └── test.ps1                         # Runs the specs and exits non-zero on failure.
```

## Roadmap

Planned work lives on the [Music Replacer board](https://github.com/users/Lempki/projects/2), with an issue for each item, sorted by status into Next, Planned, and Ideas. What each release changed is in the [changelog](../CHANGELOG.md).
