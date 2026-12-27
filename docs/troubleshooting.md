# Troubleshooting

Find your problem in this list. If it is not here, or the fix does not help, see [Reporting a problem](#reporting-a-problem).

* Songs that do not play:
  * [None of your songs play](#none-of-your-songs-play).
  * [No music plays at all, not even the game's](#no-music-plays-at-all-not-even-the-games).
  * [A notice says "No songs found"](#a-notice-says-no-songs-found).
  * [A notice says "Skipped 1 file", or a song never plays](#a-notice-says-skipped-1-file-or-a-song-never-plays).
  * [New or changed files are not picked up](#new-or-changed-files-are-not-picked-up).
  * [Windows says a song's file is in use](#windows-says-a-songs-file-is-in-use).
  * [A situation plays the game's music although its folder has songs](#a-situation-plays-the-games-music-although-its-folder-has-songs).
  * [Cutscenes play the game's music](#cutscenes-play-the-games-music).
  * [Songs in `spectating` do not play](#songs-in-spectating-do-not-play).
  * [Your music stops after you unplug your headset](#your-music-stops-after-you-unplug-your-headset).
* Music at the wrong time:
  * [The same song plays every time](#the-same-song-plays-every-time).
  * [Boss music starts before the boss shows up](#boss-music-starts-before-the-boss-shows-up).
  * [Combat music does not start in a small fight](#combat-music-does-not-start-in-a-small-fight).
* Error messages:
  * ["Windows audio playback could not start"](#windows-audio-playback-could-not-start).
  * ["diagnostic.log could not be opened"](#diagnosticlog-could-not-be-opened).
  * ["settings.txt could not be written"](#settingstxt-could-not-be-written).
  * ["The music could not follow a change in the game"](#the-music-could-not-follow-a-change-in-the-game).
  * ["The game no longer has something this mod relies on"](#the-game-no-longer-has-something-this-mod-relies-on).
  * ["This mod's on-screen messages or overlay cannot show"](#this-mods-on-screen-messages-or-overlay-cannot-show).

[Files the mod writes](#files-the-mod-writes) says what is in the logs, in `settings.txt`, and in the mod's other files.

## Songs that do not play

### None of your songs play

1. Check that Music Replacer appears in the mod options. If you installed the mod by hand and it does not appear, check that `mod_load_order.txt` has a line with `MusicReplacer`.
2. Check that the mod is turned on there.
3. Check that your files sit directly inside the audio folders, in a [supported format](../README.md#quickstart).

### No music plays at all, not even the game's

Turn on Debug Overlay in the Debug group of the mod options, and read the tag beside the situation:

| Tag | What to do |
|---|---|
| One that ends in `paused` | Press your [Pause / Resume](settings.md#pause--resume) key. |
| `Silence` | Set the situation to Custom or Vanilla under Music per Situation. |
| `Silence, marker` | Take the [Silence marker](../README.md#the-silence-marker) out of the folder. |
| `Custom` or `Vanilla` | Raise the game's Master and Music sliders, and the volumes in the mod's [Volume](settings.md#volume) group. |

* A pause lasts through fights, menus, and loading screens, until you end it. The keys also work while you type in chat, so a letter bound to Pause / Resume pauses the music there too.
* The Meat Grinder is silent by default. Its own setting, [Meat Grinder Music](settings.md#meat-grinder), comes first under Music per Situation.

### A notice says "No songs found"

Check that your songs are in the `audio` folder of the installed mod, `...\Warhammer 40,000 DARKTIDE\mods\MusicReplacer\audio\` in the game folder. The mod reads only that folder, and not a downloaded copy of the mod or a mod manager's own folder.

### A notice says "Skipped 1 file", or a song never plays

Convert the file to a [supported format](../README.md#quickstart), and the mod picks up the new file by itself. `diagnostic.log` names each skipped file, and says what is wrong with it when the mod can tell, such as an Ogg file named `.flac`.

The mod skips a file in a format it does not play, such as `.ogg` or `.opus`, and one that Windows cannot decode.

It also skips a song whose whole path, from the drive letter to the end of the file name, is longer than 259 characters, since Windows does not open it. `diagnostic.log` shows the error `0x80070003` for such a song. Give the file a shorter name.

### New or changed files are not picked up

Wait a moment first, since the mod lists the folders again 3 seconds after files stop changing. Press Rescan Audio Folders in these cases:

* Your songs are on a drive where Windows cannot report changes, such as some network drives.
* You deleted the whole `audio` folder and made it again while the game runs. The mod notices no changes in the new folder until then.

### Windows says a song's file is in use

* To replace the song, delete its old file or move it out of the folder first, and then add the new one.
* To rename a folder, move its songs out first.

Both work while the game runs. The mod keeps a song's file open while the song plays, and for as long as it [can continue](settings.md#memory). Windows lets you delete, move, and rename an open file, but not overwrite it, and not rename the folder it is in.

### A situation plays the game's music although its folder has songs

Turn on Debug Overlay in the Debug group of the mod options, and read the tag beside the situation. [The tag](debug-overlay.md#the-tag) explains what each one means, and this is what to do about it:

| Tag | What to do |
|---|---|
| `Vanilla` | Set the situation to Custom under Music per Situation. |
| `Vanilla, no songs` | Check that the folder's songs sit directly inside it, and that [none were skipped](#a-notice-says-skipped-1-file-or-a-song-never-plays). |
| `Vanilla, its songs would not play` | Press Rescan Audio Folders to have the mod try the songs again. |
| `Vanilla, no audio output` | See [Your music stops after you unplug your headset](#your-music-stops-after-you-unplug-your-headset). |
| `Vanilla, cannot be silenced` | See ["The game no longer has something this mod relies on"](#the-game-no-longer-has-something-this-mod-relies-on). |
| `Vanilla, marker` | Take the [Vanilla marker](../README.md#the-vanilla-marker) out of the folder, unless you want the game's music there. |

### Cutscenes play the game's music

1. Put songs into the `cutscene` folder.
2. Set Cutscene to Custom under Music per Situation.

Cutscene is set to Vanilla by default. For no music at all in cutscenes, set it to Silence instead.

### Songs in `spectating` do not play

Set Spectating to Custom under Music per Situation. It is set to Skip by default, so the music follows the character the camera shows while you spectate.

### Your music stops after you unplug your headset

1. Connect an audio output, and your music comes back by itself. The song that played continues from where it stopped if its situation still plays. While Windows has none at all, the game's music takes over, and the mod tries again every 5 seconds.
2. If your music does not come back, press Rescan Audio Folders, or turn the mod off and on, to let the mod try again.

The second step is for when the mod has given up. If an audio device is lost in a way Windows cannot recover from by itself, the mod restarts its audio and continues the song where it was. If it still fails after three restarts in a row, the mod gives up and the game's music plays.

## Music at the wrong time

### The same song plays every time

Add more songs to the folder that plays, which the debug overlay's [Folder row](debug-overlay.md#situation) names. A folder with only one song loops that song.

With more than one song in the folder, turn off [Repeat Song](settings.md#repeat-song), which loops the song playing now.

### Boss music starts before the boss shows up

Set Boss Near to Skip under Music per Situation, and boss music starts with the boss's HP bar. To have it start only a little later, lower [Boss Distance](settings.md#boss-distance) in the Boss Music group instead.

Boss Near plays once a boss is within Boss Distance, 80 m by default, and with its folder empty it plays your `boss` songs.

### Combat music does not start in a small fight

Lower Combat Enemies or raise Combat Distance in the [Combat Music](settings.md#combat-music) group, or set Hits Start Combat there. By default, Combat starts once 3 enemies within 30 m are after your team.

These settings do not apply in an Expedition, whose fights play Expedition Combat.

## Error messages

### "Windows audio playback could not start"

1. If Windows had no audio output at that moment, connect one. The mod keeps trying, and starts once there is one.
2. On a Windows "N" edition, install the [Media Feature Pack](../README.md#requirements).
3. Otherwise, look for the reason in `diagnostic.log`, on its `[player] unavailable` line.

The mod could not start Windows' audio decoder or audio engine, so the game's music plays as usual.

### "diagnostic.log could not be opened"

Your music still plays, and only this launch is not logged. The reason is in the game's console log, the newest file in `%APPDATA%\Fatshark\Darktide\console_logs\`.

The mod could not write `diagnostic.log` in `%APPDATA%\Fatshark\Darktide\MusicReplacer\`. One cause is a Windows username with letters outside the language that Windows uses for older programs, as [Compatibility](../README.md#compatibility) explains.

### "settings.txt could not be written"

Check whether `settings.txt` in the `audio` folder is read-only, and if so, turn that off in the file's properties. The mod writes your changes to the file once it can.

The mod options keep your changes meanwhile, also after a restart. Only a copy of the `audio` folder lacks them until then. The message shows once, and again only after a write has worked in between.

### "The music could not follow a change in the game"

Report it with your log files, as [Reporting a problem](#reporting-a-problem) says. A part of the mod failed as the game changed, and `diagnostic.log` has the error. The message shows once per launch, and the log has each time it happened.

### "The game no longer has something this mod relies on"

1. Install the newest version of the mod from [Nexus Mods](https://www.nexusmods.com/warhammer40kdarktide/mods/1464).
2. If the message still shows, report it with your log files, as [Reporting a problem](#reporting-a-problem) says.

A game update has removed or renamed something the mod uses, and the `[check]` lines in `diagnostic.log` name each part. The rest of the mod keeps working, but where the mod can no longer silence the game's music, that music plays in place of your songs and Silence. The message shows at most once per launch, at startup, in the first level you enter, or as you leave it, and the hub counts as a level too.

### "This mod's on-screen messages or overlay cannot show"

1. Install the newest version of the mod from [Nexus Mods](https://www.nexusmods.com/warhammer40kdarktide/mods/1464).
2. If the message still shows, report it with your log files, as [Reporting a problem](#reporting-a-problem) says.

The mod could not add its text to the game's screen, and the `could not be shown` lines in `diagnostic.log` say why. Your music still plays. The Darktide Mod Framework shows this message, once per launch, as a notification and in the chat by its default settings.

## Reporting a problem

Open an [issue](https://github.com/Lempki/darktide-music-replacer/issues) on GitHub and attach these two files:

| File | Where it is |
|---|---|
| `diagnostic.log` | `%APPDATA%\Fatshark\Darktide\MusicReplacer\` |
| The newest console log | `%APPDATA%\Fatshark\Darktide\console_logs\` |

`diagnostic.log` covers the current or last game session. If the problem happened in the session before that, attach `diagnostic-prev.log` from the same folder instead.

A bug report on the mod's Nexus Mods page works too, but its form takes no files, so share them through a link instead.

If you are asked for more detail, turn on [Detailed Logging](settings.md#detailed-logging) in the Debug group of the mod options, and play until the problem happens again. [wwise-events.md](wwise-events.md) and [game-internals.md](game-internals.md) explain what the detailed lines mean.

Without it, the mod already logs the important events: which music plays and why, any file it could not play, and every error and notice, with the details its on-screen message leaves out.

## Files the mod writes

The logs are in `%APPDATA%\Fatshark\Darktide\MusicReplacer\`:

| File | What it holds |
|---|---|
| `diagnostic.log` | The log of the current or last game session. |
| `diagnostic-prev.log` | The log of the session before that. |

Every launch starts a fresh log. A runaway log stops growing at 10 MB.

The other files are in the `audio` folder itself, so a copy of the folder brings them along:

| File | What it holds |
|---|---|
| `loudness.txt` | What Even Out Loudness measured, so each song is measured only once, and again after its file changes. |
| `removed.txt` | The songs that Remove from Rotation took out of their folder's rotation, one per line, such as `hub/Song.mp3`. |
| [`settings.txt`](#settingstxt) | The mod options that go with your songs. |
| `folder-names.txt` | Every name an [override folder](override-folders.md#folder-names) can have, with the in-game names beside them. |

To measure every song again, delete `loudness.txt` while the game is closed. While the game runs, the mod keeps its measurements and writes the file back.

To put a removed song back, delete its line in `removed.txt`, or the whole file for all of them, and press Rescan Audio Folders. The song files themselves stay where they are all along.

`folder-names.txt` is only for looking names up. The mod brings it up to date at every launch, so changes made in it are lost.

Versions before 1.3.0 kept `loudness.txt` and `removed.txt` in `%APPDATA%`. The first launch after updating moves them into the `audio` folder, unless the `audio` folder already has one.

### settings.txt

The file holds one setting per line as `setting_id = value`, such as `shuffle = false`. These mod options are not in it:

* Everything in Playback Controls and Debug.
* Profile in Effects and Situation in Music per Situation, which only choose what the menu shows.

A setting you change in game is written to the file. To change one by hand, edit the file, and press Rescan Audio Folders or restart the game, since that is when the mod applies the file to the mod options.

* A line the mod does not know, or a value outside its setting's range or choices, is left out and logged, and the setting keeps its value.
* Comments in the file are not kept, since the mod writes it again in full.
* Without the file, the mod writes it from the mod options.
* A file that [could not be written](#settingstxt-could-not-be-written) lacks your latest changes, so the mod writes it again from the mod options instead of applying it, unless you have edited the file since.
