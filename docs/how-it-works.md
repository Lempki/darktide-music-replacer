# How it works

What Music Replacer does behind the scenes, in plain words. You need none of this to use the mod.

* [From the game to your song](#from-the-game-to-your-song) follows one change of music, step by step.
* [Silencing the game's music](#silencing-the-games-music) says how the two never play over each other.
* [Playing your songs](#playing-your-songs) names the parts of Windows that do it.
* [Continuing a song](#continuing-a-song) says how a song picks up where it stopped, and what that costs in memory.
* [What it changes on your PC](#what-it-changes-on-your-pc) lists the files it writes.
* [When something goes wrong](#when-something-goes-wrong) says what you hear then.
* [Going deeper](#going-deeper) leads to the technical pages.

## From the game to your song

![How Music Replacer works: the game says what is happening, the mod names the situation and plays the next song from that situation's folder, and the new song crossfades in while the game's music stays silent. Each situation can be set to Custom, Vanilla, Silence, or Skip.](images/how-it-works.png)

1. **The game reports what is happening.** It tells its sound engine, Wwise, about a loading screen, a horde, an event, and more. The mod reads the same reports.
2. **The mod looks around for the rest.** For Combat, it counts the enemies near you that are after your team. For Boss Near and Boss, it follows the bosses themselves.
3. **It names the situation.** When several go on at once, the [most urgent](situations.md#which-situation-is-more-urgent) one wins. The mod waits about half a second first, and longer around loading screens, so a moment that flickers does not restart the music. [When the music switches](situations.md#when-the-music-switches) has the details.
4. **It picks a song.** The song comes from the situation's folder, or from an [override folder](override-folders.md) inside it that fits the moment better.
5. **The new song crossfades in** over the one before.

## Silencing the game's music

While your song plays, the mod sets the reports that carry the game's music to `None` inside Wwise, so that music stays silent. The game itself still knows what is happening, so the mod goes on following it. Once the game's music is due again, the mod puts the reports back.

The game starts some music directly instead, such as a cutscene's. Where your songs or Silence play, the mod stops that music as it starts.

The mod only silences the game's music where it has a song of yours to play, or where you chose Silence. Sound effects and voices are left alone.

## Playing your songs

The mod plays your songs inside the game itself, through two parts of Windows:

* **Media Foundation,** Windows' own media framework, decodes the files.
* **XAudio2,** the audio engine Windows provides for games, plays them.

So the mod needs no FFmpeg, no extra program or DLL, and no other mod beyond the mod loader and DMF. Playing inside the game is also what lets it crossfade, follow the volume sliders, and lower the music in menus without ever restarting a song. [Why the mod uses Windows' own audio](development.md#why-the-mod-uses-windows-own-audio) compares this with how its early versions played music.

## Continuing a song

A song that can continue, such as Explore's after a fight, is paused and kept open. So it continues exactly where it stopped.

Each song kept open uses memory, and how much depends on its format:

| Format | Memory per song |
|---|---|
| `.mp3`, `.flac`, `.wav`, and `.wma` | About 2 MB |
| `.m4a` | 2 to 4 MB |
| `.aac` | About 7 MB |

* The memory is freed once the song can no longer continue, at the latest at the next loading screen.
* At most 12 songs wait at once. Beyond that, the mod closes the one that has waited longest, and opens it again if it continues. Some songs then continue seconds away from where they stopped.
* A `.flac` song with a cover image over 4 MB inside, or an `.aac` song with one over 2 KB, uses about twice the song's size on top, since the mod holds the whole song in memory. For example, a 30 MB `.flac` song then uses about 62 MB.
* With [Resume Songs](settings.md#resume-songs) off, the mod keeps only a song you paused and the song that played when Windows lost its audio output.

## What it changes on your PC

* No game files are changed.
* Your music files are only read, never changed.
* The mod creates its audio folders, and writes `loudness.txt`, `removed.txt`, `settings.txt`, and `folder-names.txt` into its `audio` folder.
* It writes its log to its own folder in `%APPDATA%`.

[Files the mod writes](troubleshooting.md#files-the-mod-writes) says what each file holds.

## When something goes wrong

The game's music is the fallback for your songs:

| What happens | What the mod does |
|---|---|
| A file cannot be decoded. | It skips the file once it has checked it, shortly after launch, and names it in `diagnostic.log`. |
| A song fails to play, though Windows could open it. | It plays the folder's next song, names the failed one in `diagnostic.log`, and skips it until the game restarts or the folders are listed again. |
| None of a folder's songs play, or three in a row end right after they start. | It leaves that folder's situation to the game's music, until the game restarts or the folders are listed again. An override folder gives way to its parent folder instead, `boss_near` to Boss's songs, and `menu` to the situation underneath. |
| Windows' decoder or audio engine cannot start. | It leaves the music to the game, and an error message says so. |
| Windows has no audio output, such as after you unplug your only headset. | It tries again every 5 seconds, and your music comes back once there is one. |
| A game update reports a music state the mod does not know yet. | It leaves that moment to the game's music, instead of silencing something new. |
| A game update removes something the mod relies on. | It says so in an error message, and the rest of the mod keeps working. |
| The game closes or crashes. | The music stops with it, since it plays inside the game. |

You can turn the mod off in the mod options at any time, and the game's music comes back at once. [Troubleshooting](troubleshooting.md) has the fixes for these and other problems.

## Going deeper

These pages are technical, and written for reading the log or working on the mod:

* [Wwise states and events](wwise-states-and-events.md): the game's reports about its music, and how the mod silences each kind.
* [Missions and modes](missions-and-modes.md): how the game reports its missions and modes.
* [Development](development.md): how playback works in detail, building, and testing.
* [Game parts](game-parts.md): every part of the game that the mod relies on.
