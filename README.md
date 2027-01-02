<h1 align="center">
  <img src="docs/images/header.jpg" alt="Music Replacer: your music, every mission.">
</h1>

<p align="center">
  <a href="https://github.com/Lempki/darktide-music-replacer/releases/latest"><img src="https://img.shields.io/github/v/release/Lempki/darktide-music-replacer" alt="Latest release"></a>
  <a href="https://github.com/Lempki/darktide-music-replacer/actions/workflows/ci.yml"><img src="https://github.com/Lempki/darktide-music-replacer/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/Lempki/darktide-music-replacer" alt="License"></a>
</p>

<p align="center">
  <a href="https://www.nexusmods.com/warhammer40kdarktide/mods/1464"><b>Download on Nexus Mods</b></a> ·
  <a href="docs/how-it-works.md">How it works</a> ·
  <a href="docs/common-setups.md">Common setups</a> ·
  <a href="docs/settings.md">Settings</a> ·
  <a href="docs/troubleshooting.md">Troubleshooting</a>
</p>

Music Replacer is a mod for Warhammer 40,000: Darktide that plays your own music in place of the game's, chosen by what is happening, whether you are browsing a menu, hanging around the hub, or fighting a boss in a mission. You put audio files into folders, one folder per situation, and the mod picks the right one as you play. **Wherever you add no songs, the game's music plays as usual.**

## Requirements

* [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19).
* [Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8) (DMF), version 26.10.22 or newer.
* On a Windows "N" edition, Microsoft's free Media Feature Pack. It adds Media Foundation, which the mod needs to play your songs.

## Quickstart

1. Install Music Replacer like any other Darktide mod, by hand or through a mod manager such as Vortex. If you install it by hand, open `mod_load_order.txt` in the game's `mods` folder and type `MusicReplacer` on a new line.
2. Start the game. The mod makes one folder per situation inside the **installed** mod folder: `...\Warhammer 40,000 DARKTIDE\mods\MusicReplacer\audio\`.
3. Put your songs into the folders you want music for, while the game runs. The mod finds them by itself, and an amber notice in the bottom left corner says how many. Add some to `hub` while you are in the hub, and one starts playing within seconds.

That is all it takes. Two things to know about the files:

* The formats that work are `.mp3`, `.m4a`, `.aac`, `.wav`, `.flac`, and `.wma`. If your songs are in another format, such as `.ogg` or `.opus`, convert them to one of these first. File names in any language work.
* To replace a song, delete its old file first, since [Windows does not let you overwrite](docs/troubleshooting.md#windows-says-a-songs-file-is-in-use) a song the mod keeps open.

## Where your music plays

Each folder plays in one situation, and most people start with the folders in bold:

| Where | Folders |
|---|---|
| Outside missions | `title_screen`, `character_select`, **`hub`** |
| Before a mission | `mission_preparation`, `mission_briefing`, `mission_intro` |
| In a mission | **`explore`**, **`combat`**, **`horde`**, `boss_near`, **`boss`**, `event`, `last_stand`, `spectating` |
| At the end of a mission | `victory`, `defeat` |
| In Mortis Trials | `mortis_trials_wave`, `mortis_trials_break` |
| In Expeditions | `expedition_combat`, `expedition_safe_room`, `expedition_extraction` |
| In the Meat Grinder | `meat_grinder` |
| Anywhere | `loading`, `menu`, `cutscene` |

[Situations](docs/situations.md) says exactly when each folder plays, and which situation takes over when several go on at once.

Under Music per Situation in the mod options, you choose whether each situation plays your songs, the game's music, or silence. The more urgent mission situations can also be skipped, so the next less urgent one plays instead. [Choosing what plays](docs/situations.md#choosing-what-plays) explains the choices.

A folder can also hold [override folders](docs/override-folders.md), with music for one boss, mission, circumstance, vendor, or live event. For example, songs in `boss\chaos_spawn\` play while a Chaos Spawn is the boss. `folder-names.txt` in your `audio` folder lists every name an override folder can have.

## Good to know

Four things can surprise you at first. You can change each of them in the mod options, under Music per Situation:

* **Boss music starts before the fight,** as soon as a boss is within 80 m. If you want it to wait for the boss's HP bar, choose Boss Near in the Situation dropdown and set it to Skip.
* **Cutscenes play the game's music,** even if you add songs to `cutscene`. To hear your songs, choose Cutscene in the dropdown and set it to Custom.
* **While you spectate, the music follows the player you watch,** even if you add songs to `spectating`. To hear those songs instead, choose Spectating in the dropdown and set it to Custom.
* **The Meat Grinder is silent.** It has a setting of its own, [Meat Grinder Music](docs/situations.md#meat-grinder). Set it to Meat Grinder Folder to hear your songs from `meat_grinder`, or to One Situation to try out the songs of any situation.

## Common setups

| I want to… | Do this |
|---|---|
| …skip a song, or never hear it again. | Bind Next Song or Remove from Rotation under Playback Controls in the mod options. |
| …make my songs louder or quieter. | Change Custom Music Volume in the Volume group. |
| …keep my `explore` music playing through fights. | Set Combat to Skip under Music per Situation. |
| …hear the game's music now and then among my songs. | Put an empty file named `vanilla` into the folder. |
| …keep the game's music in one situation. | Leave its folder empty, or set it to Vanilla under Music per Situation. |
| …have no music at all in one situation. | Set it to Silence under Music per Situation. |
| …give one mission its own music. | Make a folder named after the mission's code inside the folders you want, such as `explore\spillway\`. |

[Common setups](docs/common-setups.md) has many more, such as music for one vendor, reverb and other effects, and your own music in menus.

## What it does

* Crossfades when the situation changes, and continues a song from where it stopped once its situation comes back.
* Plays a folder's songs in a random order, each once before any repeats, or in name order.
* Gives each situation its own volume, shuffle, repeat, and fade length if you like.
* Has optional keys to skip, restart, or remove a song, pause all music, change the volume, and make a folder for the moment you are in.
* Shows each new song's name in a corner of the screen.
* Evens out the loudness of your songs, without changing your files.
* Can add reverb, an EQ, and an echo to your songs, or play them faster or slower.
* Can lower your songs in menus, and while someone speaks in the game's dialogue or in voice chat.
* Follows the game's master and music volume sliders.

It changes only the music, not sound effects or voice lines, and only for you, not for your squadmates. It plays only the files in its own audio folders, and downloads or streams nothing.

[Settings](docs/settings.md) explains every setting and its default.

## Share your setup

All your songs live in your `audio` folder, override folders included. To share your setup, zip that folder and send it. A player who puts it in place of their own `audio` folder while the game is closed hears the same songs in the same situations. They should keep a copy of their own folder first, since yours replaces their songs and settings.

Three text files in the folder make the copy play the way yours does:

* `settings.txt` has your mod options, such as which situations you set to Skip or Silence. It leaves out your keys, Key Fade Length, and the Debug settings, so each player keeps their own.
* `removed.txt` lists the songs you took out with Remove from Rotation, so they stay out.
* `loudness.txt` holds how loud each of your songs is, so Even Out Loudness does not have to measure them again.

## How it works

The mod reads what the game tells its sound engine about the moment, and plays your songs inside the game with the audio decoder and audio engine that come with Windows.

* **No game files are changed,** and your music files are only read.
* **No extra programs or DLLs** come with the mod.
* **The game's music is the fallback** wherever the mod has no songs or cannot play them.
* **You can turn it off at any time** in the mod options, and the game's music comes back at once.

[How it works](docs/how-it-works.md) explains the rest in plain words, such as its memory use, the files it writes, and what happens when something fails.

## Updating and uninstalling

Your songs survive updates, even through Vortex. To update by hand, extract the new version over the old mod folder instead of deleting it first. If you rename the mod folder, move your `audio` folder across by hand.

Uninstalling leaves your songs and the mod's logs behind. If you want them gone, delete `mods\MusicReplacer\audio\` in the game folder and `%APPDATA%\Fatshark\Darktide\MusicReplacer\`.

## Compatibility

Music Replacer silences the game's music through the game's own music states and events, and reads the same states to tell which situation is on. A mod that plays or swaps the game's music through them collides with it.

* Running Music Replacer alongside other music mods has not been tested.
* One player reports [Audio Replacer](https://www.nexusmods.com/warhammer40kdarktide/mods/499), which replaces sound effects, working alongside Music Replacer.
* One player reports the mod working [on Linux](docs/troubleshooting.md#your-songs-do-not-play-on-linux) through Proton, with MP3 and WAV files but not FLAC.
* Music Replacer has not been tested on Steam Deck.

## Troubleshooting

Turn on Debug Overlay in the mod options to see which situation the mod sees and what it plays, which explains most surprises. [Troubleshooting](docs/troubleshooting.md) has fixes for common problems, and [Reporting a problem](docs/troubleshooting.md#reporting-a-problem) says which log files to attach to an [issue](https://github.com/Lempki/darktide-music-replacer/issues).

## More documentation

For players:

* [Situations](docs/situations.md): when each folder plays, and what you can set it to play.
* [Common setups](docs/common-setups.md): what to change to get the music you want.
* [Settings](docs/settings.md): every setting and its default.
* [Override folders](docs/override-folders.md): music for one boss, mission, vendor, or other moment.
* [Debug overlay](docs/debug-overlay.md): what each row of the overlay on the screen means.
* [Troubleshooting](docs/troubleshooting.md): fixes for common problems, reporting one, and the files the mod writes.

For the curious, [How it works](docs/how-it-works.md) says in plain words what the mod does behind the scenes. It also leads to the technical pages, which are for reading `diagnostic.log` or working on the mod:

* [Development](docs/development.md): building, testing, how playback works, the project structure, and the roadmap.
* [Wwise states and events](docs/wwise-states-and-events.md): the game's music states, how the mod silences them, and tracing a sound.
* [Missions and modes](docs/missions-and-modes.md): how the game reports its missions and modes.
* [Game parts](docs/game-parts.md): every part of the game that the mod relies on, and the steps after a game update.

## Contributing

* Fixes are welcome as pull requests, and bug reports as [issues](https://github.com/Lempki/darktide-music-replacer/issues).
* Translations are very welcome too, as pull requests. [Development](docs/development.md#translations) explains where the texts live and how to add a language.

## Credits

* [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19) and [Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8), which this mod builds on.
* [Audio Plugin](https://www.nexusmods.com/warhammer40kdarktide/mods/196) and [Darktide Local Server](https://www.nexusmods.com/warhammer40kdarktide/mods/211), which early versions of this mod played their music through.
* [Simple Audio](https://www.nexusmods.com/warhammer40kdarktide/mods/929) and [Darktide DJ - Music Picker and Shuffler](https://www.nexusmods.com/warhammer40kdarktide/mods/1118), whose takes on custom and situational music inspired this mod.
* Thanks to [Zebale](https://www.nexusmods.com/profile/Zebale) for all the help testing the mod.
