# darktide-music-replacer

Music Replacer is a mod for Warhammer 40,000: Darktide that plays your own music in place of the game's, chosen by what is happening, whether you are browsing a menu, walking around the hub, or fighting a boss. You put audio files into folders, one folder per situation, and the mod picks the right one as you play. Wherever you add no songs, the game's music plays as usual.

Download it from [Nexus Mods](https://www.nexusmods.com/warhammer40kdarktide/mods/1464).

![How Music Replacer works: the game says what is happening, the mod names the situation and plays the next song from that situation's folder, and the new song crossfades in while the game's music stays silent. Each situation can be set to Custom, Vanilla, Silence, or Skip.](docs/images/how-it-works.png)

## Quickstart

1. Install Music Replacer like any other Darktide mod, by hand or through a mod manager such as Vortex. It needs [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19) and [DMF](https://www.nexusmods.com/warhammer40kdarktide/mods/8) 26.10.22 or newer. If you install it by hand, add a line with `MusicReplacer` to `mod_load_order.txt` in the game's `mods` folder.
2. Start the game. The mod makes one folder per situation inside the **installed** mod folder: `...\Warhammer 40,000 DARKTIDE\mods\MusicReplacer\audio\`.
3. Put your songs into the folders you want music for, while the game runs. The mod finds them by itself, and an amber notice in the bottom left corner says how many. Add some to `hub` while you are in the hub, and one starts playing within seconds. Most people start with `hub`, `explore`, `combat`, `horde`, and `boss`. Wherever you add no songs, the game's music plays as usual.

That is all it takes. A few things to know:

* The formats that work are `.mp3`, `.m4a`, `.aac`, `.wav`, `.flac`, and `.wma`. Audio in other formats, such as `.ogg` and `.opus`, is skipped, and a notice says how many files were skipped, so convert those to a supported format first. File names in any language work.
* You can add, remove, or replace files while the game runs, and the mod picks them up by itself 3 seconds after files stop changing. To replace a song, delete its old file first, since [Windows does not let you overwrite](docs/troubleshooting.md#windows-says-a-songs-file-is-in-use) a song the mod keeps open. A song that is playing finishes, even if you remove its file, and if it was a folder's only song, it keeps looping until the music changes.
* Put songs directly inside the folders. Folders inside them are [override folders](docs/override-folders.md), which are optional. If a situation's folder goes missing, the mod creates it again when the game starts or when you press Rescan Audio Folders.
* Every folder and when it plays is listed under [Where your music plays](#where-your-music-plays).

Everything below is optional detail.

## Common setups

| I want to… | Do this |
|---|---|
| …see which song is playing. | It shows by default: each new song's name appears for a few seconds in the bottom left corner. The On-Screen Messages group in the mod options turns it off, and its Look setting, set to Custom, changes its size, colors, and position. |
| …skip a song, or never hear it again. | Bind Next Song or Remove from Rotation under Playback Controls in the mod options. |
| …make my songs louder or quieter. | Change Custom Music Volume in the Volume group, or bind Lower Volume and Raise Volume under Playback Controls to change it in game. |
| …make one situation louder or quieter. | Pick it under Music per Situation and change its Volume. |
| …keep the game's music in one situation. | Leave its folder empty, or set it to Vanilla under Music per Situation in the mod options. |
| …hear the game's music now and then among my songs. | Put an empty file named `vanilla` into the folder, a [Vanilla marker](#the-vanilla-marker). |
| …keep the game's music for one mission or one boss, and my songs everywhere else. | Make the override folder for that mission or boss, such as `event\spillway\`, and put only an empty file named `vanilla` into it. |
| …hear one situation with reverb, as if it played in a large hall. | Pick it under Music per Situation and set its Effects to Profile 1, which starts as a hall. |
| …hear all my music with reverb. | Show Global under Profile in the Effects group and turn on its Use Reverb. [Effects](docs/settings.md#effects) explains the settings that shape the sound. |
| …have no music at all in one situation. | Set it to Silence under Music per Situation. |
| …have no music for one mission or one boss, and my songs everywhere else. | Make the override folder for that mission or boss, such as `boss\chaos_spawn\`, and put only an empty file named `silence` into it, a [Silence marker](#the-silence-marker). |
| …hear combat music in more fights, or only in bigger ones. | Change Combat Enemies or Combat Distance in the Combat Music group, 3 enemies within 30 m by default. |
| …hear boss music only once the fight starts. | Set Boss Near to Skip under Music per Situation. Your `boss` songs then start with the boss's HP bar. |
| …hear boss music sooner or later as a boss comes near. | Change Boss Distance in the Boss Music group, 80 m by default. |
| …hear no boss music, only what plays around it. | Set Boss and Boss Near to Skip under Music per Situation. Skip works for the other mission situations too, as [Choosing what plays](#choosing-what-plays) lists. |
| …hear my own music in cutscenes. | Put songs into `cutscene` and set Cutscene to Custom under Music per Situation, since cutscenes keep the game's music by default. |
| …hear my own music in menus. | Put songs into `menu`, which plays in every menu without a folder of its own. |
| …hear my own music at the vendors, or at one of them. | Put songs into `menu\vendor_menu\` for every vendor, or into a folder such as `menu\crafting_view\` for the Shrine of the Omnissiah alone. [Menus](docs/override-folders.md#menus) lists the names. |
| …find out which folder plays right now. | Turn on Debug Overlay in the mod options, or bind Toggle Debug Overlay to show it with a key. It shows the folder that plays, and the override names the moment looks for. |
| …try out my songs without starting a mission. | Under Music per Situation, set Meat Grinder Music to One Situation and pick the situation in Meat Grinder Situation. |
| …share my song setup with a friend. | Zip your `audio` folder, as [Share your setup](#share-your-setup) explains. Its settings travel with it, in `settings.txt`. |
| …hear one song through a whole mission without it starting over. | Put a copy of that one file, and nothing else, into each folder you want it in, such as `explore`, `combat`, `horde`, `boss`, `event`, and `last_stand`. Leave none of these out, since a new horde, boss fight, event, or last stand [starts the song over](docs/settings.md#one-song-in-several-situations) when other music played right before it. |
| …give one kind of boss its own music. | Make a folder named after the boss inside `boss`, such as `boss\chaos_spawn\`. [Override folders](docs/override-folders.md#folder-names) lists every name. |
| …give one mission its own music. | Make a folder named after the mission's code inside the folders you want, such as `explore\spillway\` and `combat\spillway\`. [Override folders](docs/override-folders.md#missions) lists every mission's code. |
| …give one Operation its own music. | Make `event\op_train\` for Rolling Steel or `event\op_no_mans_land\` for No Man's Land, since Operations play `event` all the way through. |
| …give one live event its own music. | Make a folder named after the event inside the folders you want, such as `explore\rotten_armor\` for Rotten Armour. [Live events](docs/override-folders.md#live-events) lists the names. |
| …give one boss its own music in one mode, or one mission its own music under one circumstance. | Join the names with `+`, such as `boss\chaos_spawn+havoc\` or `explore\spillway+darkness_01\`. [Combining names](docs/override-folders.md#combining-names) explains how. |
| …find out why my songs do not play. | [Troubleshooting](docs/troubleshooting.md) lists the common causes and their fixes. |

## What it does

* Plays your songs by situation: the title screen, character select, the hub, loading screens, the screens and intro before a mission, exploring, combat, hordes, bosses, events, last stands, spectating, victory, defeat, cutscenes, Mortis Trials, Expeditions, and the Meat Grinder.
* Plays your songs in menus and at vendors too, over any situation, with a folder for each kind of menu or each vendor if you like.
* Starts your boss music as a boss comes near, and plays it on through the fight.
* Plays a folder's songs in a random order, each once before any song repeats, or in name order with Shuffle off.
* Loops a folder's only song with no gap, and any song with Repeat Song on.
* Keeps a folder's only song playing when the next situation's folder also holds only that song, instead of starting it over. After other music in between, such as a horde's, [it continues](docs/settings.md#one-song-in-several-situations) where it last stopped.
* Crossfades when the situation changes, and fades a song out at its end.
* Continues a song from where it stopped once its situation comes back, such as Explore after a fight.
* Can let a song play to its end before a less urgent situation takes over.
* Follows the game's master and music volume sliders at once, without restarting the song.
* Lets you choose Custom, Vanilla, or Silence for each situation, or Skip one, such as Boss, so the next less urgent situation plays on.
* Mixes the game's music into a folder's songs, or keeps it in one folder, with a Vanilla marker file, and does the same with silence through a Silence marker file.
* Lets you give each situation its own volume, shuffle, repeat, and fade length.
* Lets you try out any situation's songs in the Meat Grinder, or play a folder of its own there.
* Has optional keys to skip to the next or previous song, restart or remove the song playing now, pause all music, turn Shuffle and Repeat Song on or off, and lower or raise the volume.
* Names each new song and what each key did, and says when something went wrong, in short messages in a corner of the screen, on every screen, loading screens included.
* Evens out the loudness of your songs, without changing your files.
* Can play your songs through a reverb, an EQ, and an echo, or faster or slower, in all situations or only the ones you choose.
* Can play the game's own music quieter than its music volume slider sets it.
* Lowers the music of the situation underneath while a menu is open. Optional settings also lower your songs while someone speaks in the game's dialogue, or while another player speaks in voice chat.
* Has a debug overlay that shows which situation the mod sees and what it plays.
* Picks up added, removed, and replaced files while the game runs.

## What it does not do

* It does not change sound effects or voice lines, only the music.
* It does not affect your squadmates. They hear their own game's music.
* It keeps the game's music in cutscenes, unless you set Cutscene to Custom or Silence.
* It does not download or stream anything. It plays only the files in its own audio folders.

## Requirements

* [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19).
* [Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8) (DMF), version 26.10.22 or newer.

Windows "N" editions leave out Media Foundation, so on one, install Microsoft's free Media Feature Pack, which adds it. Without it, the mod cannot play your songs, and the game's music plays as usual.

## Where your music plays

The folders most people fill first are in bold. Each folder plays in one situation.

In a mission, the most urgent situation going on plays. From the most urgent down:

1. Spectating.
2. Last Stand.
3. Event, Mortis Trials Wave, and Expedition Extraction.
4. Boss.
5. Boss Near.
6. Horde.
7. Combat and Expedition Combat.
8. Explore, Mortis Trials Break, and Expedition Safe Room.

Victory and Defeat take over from all of them.

Menu plays over every situation, in or out of a mission, while a menu is open. Once the menu closes, the situation underneath plays again.

| Folder | When it plays |
|---|---|
| `menu` | While a menu or a vendor is open, such as the Esc menu, the Operative Menu, the Shrine of the Omnissiah, or the Barber-Chirurgeon. [Menus](docs/override-folders.md#menus) lists them all. |
| `title_screen` | On the title screen, before character select. |
| `character_select` | On the character select screen, also while you create a character, and while you pick a mission or wait for one from there, as some mods allow. |
| **`hub`** | In the Mourningstar. |
| `loading` | On every loading screen, wherever it leads: after starting the game, into a mission and out of one, and on the way to the Meat Grinder. |
| `mission_preparation` | On the mission preparation screen of every game mode, where the party gathers before a mission and can still change loadouts. |
| `mission_briefing` | In the briefing after the preparation screen (or when you join a mission in progress). |
| `mission_intro` | In the cutscene that opens a mission, before you can move. With your songs or Silence there, the game's intro stinger is stopped as it starts. |
| **`explore`** | In a mission while nothing threatens you. |
| **`combat`** | In a mission while enemies near you are after your team, outside a horde or a boss fight. [Combat Music](docs/settings.md#combat-music) sets whose fight counts, how many enemies and how near, and whether hits, dodges, suppression, or being held start it too. |
| **`horde`** | During a horde, outside a boss fight. [Horde Detection](docs/settings.md#horde-detection) can make it follow the horde's enemies near you instead of the game. |
| `boss_near` | While a boss is near you, before its fight starts. [Boss Distance](docs/settings.md#boss-music) sets how near, 80 m by default. With this folder empty, your `boss` songs start here and play on into the fight. |
| **`boss`** | In a boss fight, from the moment the boss's HP bar shows until the game reports the boss gone. Captains, daemonhosts, and weakened monstrosities count only with their [settings](docs/settings.md#boss-music) on. |
| `event` | While the game reports a mission event, such as a holdout, a hacking event, an escape, or a scripted boss fight like those in Spillway. [Event Music](docs/settings.md#event-music) sets which kinds of events play it. |
| `last_stand` | While only one character of the team is left alive, and every other player and bot is dead or waits to be rescued. |
| `spectating` | While you spectate after you die, also while you wait to be rescued. Spectating is set to Skip by default, so the music follows the character the camera shows, a teammate or you. |
| `victory`, `defeat` | From the moment a mission is won (`victory`) or lost (`defeat`) until the loading screen or a cutscene. It covers the closing shot of the mission and the score screen after it. |
| `cutscene` | In a cutscene, such as a story mission's cutscene or a scene in the Mourningstar, like those on the Path of Trust. Cutscene is set to Vanilla by default, so set it to Custom to hear your songs. |
| `mortis_trials_wave` | In Mortis Trials, during a wave or an objective round, through to the final win. |
| `mortis_trials_break` | In Mortis Trials, between waves. |
| `expedition_combat` | During a fight in an Expedition. Expeditions play this folder in place of `combat` and `horde`. |
| `expedition_safe_room` | In an Expedition's safe room. |
| `expedition_extraction` | While an Expedition's extraction runs, until the mission is won or lost. |
| `meat_grinder` | In the Meat Grinder training area, with Meat Grinder Folder chosen, as [its section](#meat-grinder) explains. |

### More about the situations

* With `menu` and its override folders empty, the situation underneath plays on, lowered as [Lower for Menus](docs/settings.md#lower-for-menus) sets.
* With Resume Songs on, the song of the situation under a menu continues where it stopped once the menu closes.
* With `boss_near` empty, Boss Near also does what Boss is set to, such as Skip or Silence.
* A Chaos Spawn, a Beast of Nurgle, or a Plague Ogryn shows its HP bar once it is first hurt, and an Ogryn Houndmaster once it notices you.
* The fight with Rodin Karnak in Spillway plays `event`, and neither Boss Near nor Boss, since the game reports no boss while he is alive.
* Unless it is set to Skip, Spectating plays from the moment the camera leaves your body until you control your character again. Then the mission's music takes over at once, even with Let Songs Finish on. [While you are dead](docs/settings.md#while-you-are-dead) explains whom the camera shows.
* For Cutscene, Custom and Silence stop only the cutscene's music, and its voices and sounds stay. The mission's intro, victory, and defeat have situations of their own.

### Operations, Mortis Trials, and Expeditions

| Where | What plays |
|---|---|
| Operations, such as Rolling Steel and No Man's Land | `event`, for the whole mission. |
| The prologue, Tancred Bastion | Mostly `event`, since the game reports events through most of it. |
| Mortis Trials | `mortis_trials_wave` and `mortis_trials_break`, in place of the folders from `explore` to `event`. |
| Expeditions | The three Expedition folders, and `explore` in quiet moments. |

* Bosses, hordes, and fights do not interrupt a Mortis Trials wave, since nearly every wave brings bosses.
* Neither boss folder plays in an Expedition.
* The game reports no last stand in Mortis Trials or Expeditions, so `last_stand` never plays there.
* Spectating takes over in both. It is the only mission situation that takes over from an Expedition's extraction.

### When the music switches

The music switches about half a second after the situation changes, so a moment that flickers does not restart the song. Around a loading screen, it waits 3 seconds instead:

* Into a loading screen, other than the briefing after the preparation screen.
* Into the first situation after a loading screen, other than the hub, the preparation screen, and the mission's intro.

When your songs or Silence are about to play, the mod silences the game's music for the new situation through that wait too, unless the folder holds a [Vanilla marker](#the-vanilla-marker). So with Hub set to Vanilla, a loading screen with your songs starts with up to 3 seconds without music.

Combat Music Hold, Horde Music Hold, and Event Music Hold keep combat, horde, and event music going for a few seconds, so a short lull does not switch the music at once.

## Choosing what plays

The Music per Situation group has a Situation dropdown that lists every folder above except `meat_grinder`. Below it, the chosen situation's Music offers the first three choices below, and the mission situations that are more urgent than another also offer Skip. Each situation also has a Volume, its own Shuffle, Repeat Song, Fade Length, and Effects, and a Restore Removed Songs button, which [docs/settings.md](docs/settings.md#music-per-situation) explains:

| Choice | What plays |
|---|---|
| Custom | Your songs from the situation's folder. With an empty folder, the game's music plays, and for Menu the situation underneath plays on. |
| Vanilla | Always the game's music, even with songs in the folder, so you can turn one situation off without moving files. |
| Silence | Nothing. The game's music is silenced too. |
| Skip | The next less urgent situation, as if this one were not going on, such as Explore through fights with Combat skipped. |

* Custom is the default for every situation but Cutscene, which is set to Vanilla, and Spectating, which is set to Skip.
* A changed choice applies at once, even to the situation that is playing.
* Skip is offered for Combat, Horde, Boss Near, Boss, Event, Last Stand, Spectating, Mortis Trials Wave, Expedition Combat, and Expedition Extraction.
* While your songs or silence play in place of a skipped situation, its own game music stays silenced. When the situation that plays instead is set to Vanilla, the game's music plays as the game picks it.

### The Vanilla marker

A Vanilla marker is an empty file named `vanilla` in a folder. A new text document named `vanilla` works too, which Windows saves as `vanilla.txt`. It puts the game's music into that folder:

* Among songs, the game's music is one more pick in the folder's rotation. Once it is picked, it plays until the situation changes, and the message says `Now playing: the game's music`.
* Alone in a folder, it keeps the game's music there. In an override folder, that keeps the game's music for one moment while the rest of the situation plays your songs. For example, `event\spillway\vanilla` keeps the game's music during Spillway's events, while other missions' events play your `event` songs.

While the game's music plays as the pick among songs, the playback keys do this:

* **Next Song** moves on to a song.
* **Previous Song** goes back to the song before the pick at any time, since the pick has no start to go back to. With no song before it, such as when the marker is the situation's first pick and Shuffle is on, it says `The game's music is playing` and does nothing else.
* **Remove from Rotation** takes the marker out of the folder's rotation.
* **Restart Song** says `The game's music is playing` and does nothing else, since the game's music is not the mod's to start over.
* **Pause / Resume** silences the game's music, and the next press brings it back.

With Resume Songs on, a situation that comes back plays the game's music again if the marker was its pick, the way a song continues, such as Explore after a fight. The notice of how many songs the mod found does not count markers.

### The Silence marker

A Silence marker is an empty file named `silence` in a folder. A new text document named `silence` works too, which Windows saves as `silence.txt`. It works as a Vanilla marker does, with silence in place of the game's music. These things differ:

* Once silence is picked among songs, the message says `Now playing: silence`.
* Alone in a folder, it keeps that folder silent. For example, `boss\chaos_spawn\silence` plays nothing while a Chaos Spawn is the boss, and other bosses play your `boss` songs.
* The keys that say `The game's music is playing` for a Vanilla marker say `No song of yours is playing` instead.
* The debug overlay's tag says `Silence, marker`.

## Meat Grinder

The Meat Grinder is a good place to try out your songs, so Music per Situation starts with a Meat Grinder Music setting of its own, above the Situation dropdown. It offers four choices:

| Choice | What plays |
|---|---|
| Silence | Nothing. This is the default. |
| Meat Grinder Folder | Your songs from the `meat_grinder` folder, through every fight with the dummies, so trying out loadouts does not switch the song. With an empty folder, the mod leaves the music to the game. |
| One Situation | The situation you pick under Meat Grinder Situation, as if it were happening, to try out its songs. |
| Like a Mission | The mission situations, as in a mission: Explore, Combat while enough enemies near you are after your team, and Boss while a boss dummy is alive. |

* With One Situation, the situation plays by its own choice in Music per Situation, and one set to Skip gives way to what Like a Mission plays. With Boss, a boss dummy plays the `boss` override folder named after its boss type.
* Since Darktide 1.13.0, the boss dummies stand in the Meat Grinder from the start, so Like a Mission plays Boss for as long as one of them is still alive. That choice works best with a mod that gives you control over the dummies.

## Settings

The settings are in the in-game mod options under Music Replacer, in twelve groups: Your Songs, Playback, Playback Controls, Volume, Effects, Music per Situation, Combat Music, Horde Music, Boss Music, Event Music, On-Screen Messages, and Debug. Every setting and its default is explained in [docs/settings.md](docs/settings.md).

## Override folders

Override folders are optional and for advanced use. A folder can hold folders of its own, which play for a moment inside its situation, such as a kind of boss or the score screen, for a mission, its circumstance, a live event, or a game mode. They are explained in [docs/override-folders.md](docs/override-folders.md), and `folder-names.txt` in your `audio` folder lists every name they can have.

## Share your setup

All your songs live in your `audio` folder, override folders included. To share your setup, zip that folder and send it. A player who puts it in place of their own `audio` folder hears the same songs in the same situations.

The folder also holds `settings.txt`, the mod options that go with your songs, so the other player's mod plays them as yours does, with your choices such as Skip or Silence for a situation. The settings in Playback Controls and Debug stay each player's own. It holds `removed.txt` too, so songs you took out with Remove from Rotation stay out in the copy, and `loudness.txt`, so Even Out Loudness needs no measuring on the other player's PC.

## How it plays your music

Music Replacer needs no FFmpeg, no extra program, and no other mod beyond the mod loader and DMF. It plays your songs inside the game itself, through two parts of Windows: Media Foundation, Windows' own media framework, decodes the files, and XAudio2, the audio engine Windows provides for games, plays them. That is what lets it crossfade, follow the volume sliders, and lower the music in menus without ever restarting a song. The [development notes](docs/development.md#why-the-mod-uses-windows-own-audio) explain why.

A song that can continue stays open, so it continues exactly where it stopped. That uses about 2 to 7 MB of memory for each such song, depending on its format, and more for some songs with a large cover image. The memory is freed once the song can no longer continue, at the latest at the next loading screen. [Memory](docs/settings.md#memory) in the settings page lists how much each format uses.

## Safe by design

* **No game files are changed.** The mod creates its own audio folders, writes `loudness.txt`, `removed.txt`, `settings.txt`, and `folder-names.txt` into its `audio` folder, and writes its log only to its own folder in `%APPDATA%`.
* **No extra programs or DLLs.** The mod uses the audio decoder and audio engine that come with Windows.
* **The game's music is the fallback.** The game's music plays wherever the mod has no songs, cannot play them, or cannot start Windows audio at all. It also plays when a game update reports a music state the mod does not know yet, instead of your songs silencing something new. The game's music is only silenced once one of your songs is ready to play, or where you chose Silence.
* **Broken files are skipped.** A file Windows cannot decode is skipped once the mod has checked it, shortly after launch, and `diagnostic.log` names it. If three songs in a row from one folder fail to play, that folder gives way to the game's music until the game restarts or the folders are listed again. An override folder gives way to its parent folder instead.
* **Easy to turn off.** You can turn the mod off in the mod options at any time, and the game's music comes back at once.
* **Your music files are never changed.** The mod only reads them.
* **It stops with the game.** The music plays inside the game itself, so it stops when the game closes, even after a crash.

What the mod writes where, and how it handles a lost audio device, are covered in [docs/troubleshooting.md](docs/troubleshooting.md).

## Updating and uninstalling

Your songs survive updates, even through Vortex, since the mod archive holds only the empty audio folders, never songs, and Vortex only removes files it deployed itself. To update by hand, extract the new version over the old mod folder instead of deleting it first.

* Deleting only the `scripts` folder first is fine, and removes any script an older version left behind, such as the scripts of 1.3.0 and earlier, which sat in one folder before 1.4.0 moved them into folders by area. A script left behind is never loaded and does no harm.
* Renaming the mod folder leaves your songs behind, so move `audio\` across by hand if that ever happens.

Uninstalling the mod leaves its logs in `%APPDATA%\Fatshark\Darktide\MusicReplacer\` behind. Delete that folder by hand if you want them gone. Check `mods\MusicReplacer\audio\` in the game folder too, since your songs were never part of the mod archive.

## Compatibility

* One player reports [Audio Replacer](https://www.nexusmods.com/warhammer40kdarktide/mods/499), which replaces sound effects, working alongside Music Replacer. Running Music Replacer alongside other music mods has not been tested.
* One player reports the mod working on Linux, on EndeavourOS with Steam and Proton Hotfix. There, MP3 and WAV files play, FLAC files do not, and symbolic links in the audio folders work like the files they point to. If your FLAC songs do not play on Linux, convert them to MP3 or WAV. On Linux, the game runs through Proton, which brings its own stand-ins for the Windows audio decoder and audio engine the mod uses. If the mod cannot start them, the game's music plays as usual. The mod has not been tested on Steam Deck.
* The mod writes `diagnostic.log` to your `%APPDATA%` folder, and finds it through Windows' "Language for non-Unicode programs" setting. If your Windows username has letters outside that language, such as Japanese letters on an English Windows, the log cannot be written. Your music still plays, and `loudness.txt`, `removed.txt`, `settings.txt`, and `folder-names.txt` still work, since they live in the `audio` folder.

## Troubleshooting

Fixes for common problems are in [docs/troubleshooting.md](docs/troubleshooting.md). The mod writes every error and notice to `diagnostic.log` in `%APPDATA%\Fatshark\Darktide\MusicReplacer\`, with the details its on-screen message leaves out, also while that kind of message is turned off. To report a problem, open an [issue](https://github.com/Lempki/darktide-music-replacer/issues) and attach the two log files that [Reporting a problem](docs/troubleshooting.md#reporting-a-problem) names.

## Contributing

* Fixes and bug reports are welcome, as pull requests or [issues](https://github.com/Lempki/darktide-music-replacer/issues). For a bug, attach the files listed under [Reporting a problem](docs/troubleshooting.md#reporting-a-problem).
* Translations are very welcome too, as pull requests. [docs/development.md](docs/development.md) explains where the texts live and how to add a language.

## Credits

* [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19) and [Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8), which this mod builds on.
* [Audio Plugin](https://www.nexusmods.com/warhammer40kdarktide/mods/196) and [Darktide Local Server](https://www.nexusmods.com/warhammer40kdarktide/mods/211), which early versions of this mod played their music through.
* [Simple Audio](https://www.nexusmods.com/warhammer40kdarktide/mods/929) and [Darktide DJ - Music Picker and Shuffler](https://www.nexusmods.com/warhammer40kdarktide/mods/1118), whose takes on custom and situational music inspired this mod.

## More documentation

* For players:
  * [Settings](docs/settings.md): every setting and its default.
  * [Override folders](docs/override-folders.md): songs for a moment inside a situation, such as a kind of boss or the score screen, for a mission, its circumstance, a live event, or a game mode.
  * [Debug overlay](docs/debug-overlay.md): what each row of the overlay on the screen means.
  * [Troubleshooting](docs/troubleshooting.md): fixes for common problems, reporting one, and the files the mod writes.
* For reading `diagnostic.log`:
  * [Wwise music states and events](docs/wwise-events.md): the game's music states, how the mod silences them, and tracing a sound.
  * [Game missions and modes](docs/game-internals.md): how the game reports its missions and modes.
* For developers:
  * [Development](docs/development.md): building, testing, how playback works, the project structure, and the roadmap.
  * [Game parts](docs/game-parts.md): every part of the game that the mod relies on, and the steps after a game update.
