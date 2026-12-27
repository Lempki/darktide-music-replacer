# Settings

Every setting of Music Replacer, with its default. The settings are in the in-game mod options under Music Replacer, in twelve groups, and this page follows their order.

* [Your Songs](#your-songs) lists your folders again, and brings back songs you removed.
* [Playback](#playback) sets the order of your songs, and how one follows another.
* [Playback Controls](#playback-controls) are keys for the next song, pause, volume, and more.
* [Volume](#volume) sets how loud your songs and the game's music play, and what lowers your songs.
* [Effects](#effects) are a reverb, an EQ, an echo, and a playback speed for your songs.
* [Music per Situation](#music-per-situation) sets what each situation plays, and how.
* [Combat Music](#combat-music) sets what starts Combat, and how long it lasts.
* [Horde Music](#horde-music) sets what counts as a horde, and when it is at high intensity.
* [Boss Music](#boss-music) sets what counts as a boss, and how near it has to be.
* [Event Music](#event-music) sets which events play Event, and for how long.
* [On-Screen Messages](#on-screen-messages) says which messages show, and how they look.
* [Debug](#debug) has the detailed log and the debug overlay.

A change in Playback, Volume, Effects, or Music per Situation applies to the song playing now at once. Only [Shuffle](#shuffle) waits for the next song.

Every setting is also kept in `settings.txt` in the `audio` folder, so a copy of the folder brings them along. Only Playback Controls, Debug, and the two pickers that choose what the menu shows, Profile and Situation, are left out. [Files the mod writes](troubleshooting.md#files-the-mod-writes) explains that file.

## Your Songs

| Button | What it does |
|---|---|
| [Rescan Audio Folders](#rescan-audio-folders) | Lists the audio folders again, and checks again whether every song plays. |
| [Restore All Removed Songs](#restore-all-removed-songs) | Puts every song you removed back into its folder's rotation. |

### Rescan Audio Folders

The mod notices added, removed, and replaced files by itself, and lists the folders again 3 seconds after files stop changing. A song that is playing finishes, even if you remove its file. If it was its folder's only song, it keeps looping until the music changes.

Press the button in these cases:

* Your songs are on a drive where Windows cannot report changes, such as some network drives.
* A song would not play, and you want the mod to try it again.
* You edited `settings.txt` in the `audio` folder by hand, and want the edit to take effect.
* The mod has given up on playback, and you want it to try again.
* A situation's folder went missing, and you want the mod to create it again.
* You deleted the whole `audio` folder and made it again. The mod then notices changed files again.

The button first applies `settings.txt` to the mod options. Then it lists the audio folders again at once, and checks again whether every song plays. Even Out Loudness keeps what it has measured, and tries the songs it could not measure again.

### Restore All Removed Songs

The button brings back every song that [Remove from Rotation](#remove-from-rotation) took out, and a message says how many came back. A situation left with no songs plays them again at once. To bring back only one situation's songs, use that situation's own [Restore Removed Songs](#music-per-situation).

## Playback

![Shuffle plays every song once before any repeats, or in name order when off. Repeat Song loops the song playing now with no gap. Let Songs Finish lets a song play to its end before Explore takes over after a fight.](images/playback-settings.png)

| Setting | Default | What it does |
|---|---|---|
| [Shuffle](#shuffle) | On | Plays each folder's songs in a random order. |
| [Repeat Song](#repeat-song) | Off | Loops the song playing now, and every song that starts after it. |
| [Let Songs Finish](#let-songs-finish) | Off | Lets a song play to its end before a situation that is no more urgent takes over, such as Explore after a fight. |
| [Resume Songs](#resume-songs) | On | Continues a song where it stopped when its situation comes back, such as Explore after a fight. |
| [Fade Length](#fade-length) | 2 seconds | How long the music crossfades when the situation changes. |

Each situation in [Music per Situation](#music-per-situation) can have a Shuffle, a Repeat Song, and a Fade Length of its own, which then decide in place of the settings here.

### Shuffle

| Shuffle | The order of a folder's songs |
|---|---|
| On | Random, and each song plays once before any repeats. |
| Off | By name, as File Explorer sorts them, with `2.mp3` before `10.mp3`. After the last one, it starts over. |

* With Shuffle on, a new round never starts with the song that ended the last one. A folder's round lasts until the game closes, so a short visit to a situation does not start it over.
* With Shuffle off, a folder continues after the song it played last.
* A change takes effect at the next song. Turning Shuffle on also starts [Previous Song](#previous-song) with no earlier songs, as a new situation does.

### Repeat Song

With Repeat Song on, songs loop with no gap added between their end and their start. Next Song, Previous Song, and a new situation still change the song. A folder's only song loops whether Repeat Song is on or off.

Turned off, the song playing now plays to the end of the pass it is in, and then another song follows. Turned on in a song's last 4 seconds, the song starts over once it ends, and loops from then on.

### Let Songs Finish

When the music would switch to a situation that is no more urgent, such as from Combat back to Explore, the song playing now plays to its end first, and then that situation takes over. A looping song plays to the end of the pass it is in. [Which situation is more urgent](situations.md#which-situation-is-more-urgent) lists a mission's situations from the most urgent down.

These switches still happen at once:

* To a more urgent situation.
* To the game's music, to silence, or to a situation with no songs.
* From Spectating, once you control your character again.
* To or from a situation outside that list, such as Victory, a cutscene, or Menu.
* From one [override folder](override-folders.md) to another within the same situation.

If the song's own situation comes back before the song ends, the song plays on as before. Next Song ends the wait at once, and so does turning the setting off. The debug overlay's [Waiting](debug-overlay.md#waiting) row shows the situation that waits, such as `explore after this song`.

### Resume Songs

How long a song is kept depends on its situation:

| Songs of | When they continue |
|---|---|
| Explore, Combat, Mortis Trials Wave and Break, Expedition Combat, Expedition Safe Room, and Menu | Whenever their music comes back. |
| Horde, Boss Near, Boss, and Event | After more urgent music, as long as that horde, boss, or event lasts. |
| Any situation that Menu interrupts | Once the menu closes. |
| Any other situation's folders | When the music switches back to that folder before another situation comes. |

Good to know about songs that continue:

* More urgent music is, for example, a boss during a horde or a last stand during an event. A new horde, boss fight, or event gets a new pick.
* Each [override folder](override-folders.md) keeps its own song by the same rules, whichever of the situation's folders play in between. So `menu` continues its song after a vendor with a folder of its own, and each stage of an Operation continues its own.
* Every mission and hub visit starts with fresh songs, and a new song is picked once one ends on its own.
* A song that stopped in its last 10 seconds is not continued, unless it loops. A looping song starts over from its beginning instead when less than a second of it would be left after its fade-in.

#### One song in several situations

A song that is the only one in the folders of several situations has one place for all of them. After other music in between, it continues where it last stopped, whichever of them played it:

* Explore, Combat, Mortis Trials Wave and Break, Expedition Combat, Expedition Safe Room, and Menu continue it even when they have not played it yet.
* A new horde, boss fight, or event starts it over, and so does a last stand. The other situations then continue it from where that one stopped it.
* Once the song has played to its end in one situation, the others start it over too.

Copies count as one song when their file name and size are the same. In folders with several songs, each folder keeps its own place. Boss Near and Boss share one while Boss Near plays from Boss's folder.

#### Memory

The mod keeps a song open for as long as it can continue, so it continues exactly where it stopped. Each song kept open uses memory, and how much depends on its format:

| Format | Memory per song |
|---|---|
| `.mp3`, `.flac`, `.wav`, and `.wma` | About 2 MB |
| `.m4a` | 2 to 4 MB |
| `.aac` | About 7 MB |

* A `.flac` song with a cover image over 4 MB inside, or an `.aac` song with one over 2 KB, uses more, since the mod holds the whole song in memory. That adds about twice the song's size, not counting the cover. For example, a 30 MB `.flac` song uses about 62 MB, its usual 2 MB and 60 MB on top.
* The memory is freed once the song can no longer continue, at the latest at the next loading screen.
* Every folder whose song can continue adds one, such as each folder in `menu` whose menu you opened.
* At most 12 songs wait at once. Beyond that, the mod closes the one that has waited longest, and opens it again if it continues. Some songs then continue seconds away from where they stopped.
* With Resume Songs off, the mod keeps only a song you paused and the song that played when Windows lost its audio output.

### Fade Length

The Fade Length goes from 0 to 10 seconds, and 0 switches at once. A song that does not loop also fades out over it at its end, starting that long before the song ends. A song loops when it is alone in its folder or [Repeat Song](#repeat-song) is on.

Some fades differ:

* A song shorter than two fades fades in over its first half and out over its second.
* A song that gives way to silence fades out over the Fade Length, with nothing coming in.
* A song that gives way to the game's music always fades out over half a second.

## Playback Controls

These keys control the song playing now. Every key starts unbound.

![Previous Song, Restart Song, and Next Song move through the folder. Pause / Resume silences all music, and the next press resumes the song where it stopped. Remove from Rotation asks on the first press and removes the song on the second.](images/playback-controls.png)

| Setting | What it does |
|---|---|
| [Next Song](#next-song) | Crossfades to another song from the folder playing now. |
| [Previous Song](#previous-song) | Goes back to the song before, or starts the song playing now over. |
| [Restart Song](#restart-song) | Jumps back to the start of the song playing now. |
| [Pause / Resume](#pause--resume) | Silences all music, your songs and the game's, until you end the pause. |
| [Remove from Rotation](#remove-from-rotation) | Press it twice to stop the song playing now from ever being picked in its folder again. |
| [Toggle Shuffle](#toggle-shuffle-and-toggle-repeat-song) | Turns Shuffle on or off. |
| [Toggle Repeat Song](#toggle-shuffle-and-toggle-repeat-song) | Turns Repeat Song on or off. |
| Lower Volume | Lowers [Custom Music Volume](#custom-music-volume) by 5%, down to 0%. |
| Raise Volume | Raises [Custom Music Volume](#custom-music-volume) by 5%, up to 100%. |
| [Key Fade Length](#key-fade-length) | How long the music crossfades when one of these keys changes the song, 0.5 seconds by default. |

Good to know about the keys:

* Keys also work while you type in chat, so a key that is not a letter, such as one on the numpad or an F-key, works best.
* Each press shows a short [message](#on-screen-messages), such as the name of the next song or the new volume.
* While none of your songs plays, as in a situation set to Vanilla or Silence or with an empty folder, a key that acts on the song says so and changes nothing.
* Pause / Resume, Toggle Shuffle, Toggle Repeat Song, Lower Volume, and Raise Volume work whatever plays. The mod options keep what the last four change.

### Next Song

Next Song changes only the song of the situation playing now. The next situation still starts its own pick, and the skipped song does not continue later.

After Previous Song, with Shuffle on, Next Song first returns to the songs that Previous Song went back past.

* With one song in the folder, that song keeps playing, or resumes where it stopped while it is paused. The message says it is the folder's only song, such as `Only song in Boss (chaos_spawn): x.mp3`.
* With no song left in the folder, such as after you delete its files while the game runs, the song playing now keeps playing. The message says `No songs left in Hub`.

### Previous Song

Within the first 3 seconds of a song, Previous Song crossfades back to the song that played before it in this situation, and each further press goes back one more. Later into a song, or with no earlier song, it starts the song playing now over.

With Shuffle off, it goes to the song before in name order instead, and from the folder's first song to its last.

The 3 seconds count as real time at any [Playback Speed](#playback-speed), so a faster song leaves as long to press. A song that could not play or that a rescan removed is passed over.

In these cases, there are no earlier songs to go back to:

* A new situation has started.
* The music has switched to an override folder.
* The situation has started its music again after a rescan or a changed setting.
* You have turned Shuffle on.

### Restart Song

A song whose file you deleted or moved while it played keeps playing instead of starting over, and the message says so, such as `No longer in Hub: a.mp3`. Previous Song does the same when it would start such a song over.

### Pause / Resume

For example, you pause the Explore song, a fight starts and ends, and you open a menu. All of it is silent. Press the key again back in Explore, and the song continues where it stopped.

The pause silences your songs and the game's music in every situation, also in one set to Vanilla, until you end it. It lasts through loading screens, and a message says `Music paused` after each. Turning the mod off or restarting the game ends it. The game's music plays on unheard during the pause, so it does not continue where you paused it, and a track can be over by then.

What the next press plays depends on where you are then:

| You are in | What plays |
|---|---|
| The paused song's own situation | The song continues exactly where it stopped, also with Resume Songs off. |
| Another situation | Its music starts as usual, and the message names it, such as `Now playing: song.mp3` or `Now playing: the game's music`. |
| A new horde, boss fight, or event after the one you paused in | Its music starts with a new pick. |
| Any situation after a loading screen | Its music starts with a new pick. |

When the pause ends in another situation, the paused song continues later by the rules of [Resume Songs](#resume-songs). The situations that came and went during the pause used up none of their songs.

The other keys do this during a pause:

* Next Song, Previous Song, and Restart Song end the pause. In the paused song's own situation they act on that song, and in any other they start its music.
* Remove from Rotation removes the paused song in its own situation, and the music stays paused. The next press of Pause / Resume then plays another song. In any other situation, it says `No song of yours is playing`.
* The toggles and the volume keys change their settings, and the music stays paused.

The debug overlay's tag shows what the situation is set to and the pause, such as `Vanilla, paused`.

### Remove from Rotation

The first press asks, and a second press removes the song and moves on to another one, except during a [pause](#pause--resume). Both messages name the song and where it plays, such as `Hub`, or `Boss (chaos_spawn)` for an override folder.

* The second press counts while the question shows, through its fade in, the Message Duration, and the Message Fade Out. The same time counts with For Key Presses off, when no question shows.
* The file stays where it is, and a copy of the song in another folder still plays there.
* After a folder's last song, the situation plays as if the folder were empty.
* The removed songs are listed in `removed.txt`, see [Files the mod writes](troubleshooting.md#files-the-mod-writes). [Restore All Removed Songs](#restore-all-removed-songs) puts them back.

### Toggle Shuffle and Toggle Repeat Song

Each key changes the setting that decides for the situation playing now. That is the situation's own Shuffle or Repeat Song in [Music per Situation](#music-per-situation) while it is On or Off, and otherwise the one in [Playback](#playback).

The message says whether it is now on or off. It names the situation when the key changed the situation's own setting, such as `Shuffle off for Boss` or `Repeat song on for Boss`.

### Key Fade Length

The Key Fade Length goes from 0 to 10 seconds, and 0 switches at once. It also sets the fades when a key pauses or resumes the song. These fades differ:

* The game's music fades out and in over half a second for a pause.
* A key that starts the song playing now over, as Restart Song does, jumps to its start in a tenth of a second, so two copies of the song never play over each other. While the song is paused, it fades in from its start over the Key Fade Length instead.
* [Fade Length](#fade-length) still sets the fades when the situation changes and when a song ends by itself. Next Song changes the situation too when it ends a wait of [Let Songs Finish](#let-songs-finish), so the Fade Length applies there.

## Volume

| Setting | Default | Range | What it does |
|---|---|---|---|
| [Even Out Loudness](#even-out-loudness) | On | | Plays every song at about the same loudness, without changing your files. |
| [Custom Music Volume](#custom-music-volume) | 100% | 0% to 100% | How loud your songs play. |
| [Vanilla Music Volume](#vanilla-music-volume) | 100% | 0% to 100% | How loud the game's own music plays. |
| [Lowered Volume](#lowered-volume) | 50% | 0% to 100% | How loud your songs play while one of the next three settings lowers them. |
| [Lower for Menus](#lower-for-menus) | On | | Lowers your songs while a menu is open. |
| [Lower for Dialogue](#lower-for-dialogue) | Off | | Lowers your songs while someone speaks, such as the mission giver. |
| [Lower for Voice Chat](#lower-for-voice-chat) | Off | | Lowers your songs while another player speaks in the game's voice chat. |
| [Voice Chat Hold](#lower-for-voice-chat) | 4 seconds | 0 to 10 seconds | How long your songs stay lowered after the other players stop speaking. |

### Even Out Loudness

Loud songs are turned down. A quiet song is only raised as far as it can go without distorting, and a very quiet one only partway, since raising it further mostly raises its hiss.

Each song is measured once in the background and remembered, starting with the folder that plays. A song not measured yet plays at its own level, and a song measured while it plays changes level at its next start.

### Custom Music Volume

This comes on top of the game's master and music volume sliders. At 100%, your songs play as loud as the files themselves. The game's music is not affected.

### Vanilla Music Volume

This is a share of the game's music volume slider. At 100%, the game's music plays as loud as the slider sets it, and at 0% it is silent. Your songs are not affected. A change applies at once, and so does a change of the slider. Turning the mod off puts the game's music back at the level its slider sets.

It applies whenever the game's music plays while the mod is on:

* In a situation set to Vanilla, and for a Vanilla marker.
* In a situation with no songs, or whose songs would not play.
* While Windows has no audio output.
* While no situation applies.

That includes the title screen, character select, the Menu situation, and cutscenes while they play the game's music.

### Lowered Volume

This is a share of the Custom Music Volume, and 100% keeps your songs at full volume. It applies to your songs only, never to the game's music. They fade down over half a second, and back up over half a second:

| Setting | Which songs it lowers | When they come back up |
|---|---|---|
| Lower for Menus | Those of the situation under the menu. | Once no menu has been open for half a second. |
| Lower for Dialogue | Whichever song plays, Menu's own included. | Once no one has spoken for two seconds. |
| Lower for Voice Chat | Whichever song plays, Menu's own included. | Once the Voice Chat Hold has passed. |

The short waits keep the music from rising while you move between menus, or in the pauses of a conversation.

### Lower for Menus

The Menu situation's own songs play at full volume. The menus are the ones the game reports to its audio, which are those that [Menus](override-folders.md#menus) lists, such as the Esc menu and its settings, the Operative Menu, the Mission Terminal, the vendors, and the Commodore's Vestures. The score screen after a mission and cutscene videos, such as the debriefings, count as no menu.

### Lower for Dialogue

These lines lower the music:

* The mission giver and other vox lines.
* The people of the Mourningstar, and the NPCs in missions.
* A boss's story lines.
* The voices in cutscenes that play out in the game's world, such as those of the Path of Trust.
* The voices in cutscene videos, such as the debriefings. Each line lowers the music for as long as its subtitle lasts, even with the game's subtitles turned off.

These leave the music as it is:

* The operatives' own lines, such as for an ability, a tag, an enemy seen, or their talk between themselves.
* The enemies' shouts.
* The servitor of a medicae station.

### Lower for Voice Chat

Your own voice and players you have muted leave the music as it is. Voice Chat Hold shows while Lower for Voice Chat is on. Set it to 0 to raise your songs as soon as the game stops showing the players as speaking, which is a moment after their last word.

## Effects

Your songs can play through a [reverb](#reverb) that makes them sound as if they played in a place such as a large hall, an [EQ](#eq) that raises or lowers their bass, middle, and treble, and an [echo](#echo) that repeats them. They can also play [faster or slower](#playback-speed). The game's own music always plays without effects.

An effect you turn on under the Global profile plays on all your songs. To give one situation a sound of its own, pick another profile, or None, with that situation's own [Effects](#music-per-situation). So the hub can play through a hall while boss fights play faster and with an echo, or only the hub plays with reverb.

### Profiles

| Setting | Default | What it does |
|---|---|---|
| Profile | Global | Picks the profile whose settings show below it: Global, Profile 1, Profile 2, or Profile 3. |
| Reset Profile | (button) | Puts every setting of the profile shown back to that profile's own default, and a message says so. |

Every profile has each of the settings below, and keeps its own values whichever profile is shown. A situation plays Global unless its own Effects picks another.

Profiles 1 to 3 start as examples, so a situation that picks one sounds different at once. They are yours to change.

| Profile | What it starts as | Settings that differ from Global |
|---|---|---|
| Global | Every effect off | |
| Profile 1 | A hall | Use Reverb on, with Concert Hall as its Reverb Room. |
| Profile 2 | A cave with an echo | Use Reverb on in the Cave room, and Use Echo on at 25% mix, 35% feedback, and 350 ms delay. |
| Profile 3 | Faster | Use Playback Speed on, at 150%. |

The tables below give Global's defaults.

### Reverb

| Setting | Default | Range | What it does |
|---|---|---|---|
| Use Reverb | Off | | Makes your songs sound as if they played in a place such as a large hall. |
| Reverb Room | Large Hall | 29 places | The place they sound as if they played in. |
| Reverb Mix | 30% | 0% to 100% | How much of the reverb you hear in place of the plain song. |
| Reverb Strength | 0 dB | -20 to +20 dB | Makes the reverb louder or quieter. |
| Reverb Decay | 100% | 25% to 400% | Makes the reverb fade out sooner or later. |
| Reverb Pre-Delay | 0 ms | 0 to 200 ms | The higher it is, the clearer the song stays in front of its reverb. |
| Reverb Damping | 0 dB | -8 to +8 dB | The higher it is, the softer and darker the reverb sounds. |

The places go from a padded cell and small rooms through halls, an arena, and a hangar, to a cave, a sewer pipe, underwater, and outdoor places such as a forest or mountains. Plate Reverb is the bright reverb of a vibrating metal plate, as studios use.

The defaults of the last four settings play the room as it is. This is what each number means:

* At 0%, Reverb Mix plays your songs without reverb, and at 100% it plays only the reverb.
* Reverb Strength changes how loud the room's own reverb is, while the plain song stays as loud as Reverb Mix sets. Large rooms, such as Large Hall, have a soft reverb of their own, and small ones, such as Bathroom, a loud one.
* Reverb Decay is a share of the time the room's own reverb takes to fade out, so 200% makes it last twice as long.
* Reverb Pre-Delay is how much longer the reverb's first echo waits after the song. It comes on top of the room's own wait, up to 300 ms in all.
* Reverb Damping is how much faster the high notes in the reverb fade than the room has them. Below 0 dB, they fade more slowly, as far as the rest of the reverb.

### EQ

| Setting | Default | Range | What it does |
|---|---|---|---|
| Use EQ | Off | | Raises or lowers the parts of your songs that the four settings below set. |
| EQ Bass | 0 dB | -18 to +18 dB | The bass, around 100 Hz. |
| EQ Low Mids | 0 dB | -18 to +18 dB | The low middle, around 800 Hz. |
| EQ High Mids | 0 dB | -18 to +18 dB | The high middle, around 2,000 Hz. |
| EQ Treble | 0 dB | -18 to +18 dB | The treble, around 10,000 Hz. |

A positive number raises that part, a negative one lowers it, and 0 dB leaves it as it is.

### Echo

| Setting | Default | Range | What it does |
|---|---|---|---|
| Use Echo | Off | | Repeats your songs a moment later. |
| Echo Mix | 30% | 0% to 100% | How much of the echo you hear in place of the plain song. |
| Echo Feedback | 30% | 0% to 90% | The higher it is, the longer the echo repeats the song. |
| Echo Delay | 500 ms | 1 to 2,000 ms | How long the echo waits between repeats. |

* At 0%, Echo Mix plays your songs without echo, and at 100% it plays only the echo.
* Echo Feedback is how much of each repeat comes back as the next one. At 0%, the echo plays a single repeat.
* Moving Echo Delay while a song plays can crackle for a moment, since the echo jumps straight to its new delay.

### Playback Speed

| Setting | Default | Range | What it does |
|---|---|---|---|
| Use Playback Speed | Off | | Plays your songs at the Playback Speed. |
| Playback Speed | 100% | 50% to 200% | How fast your songs play, as a share of their own speed. |

The pitch moves with the speed, as on a tape: 200% plays a song twice as fast and an octave higher, and 50% half as fast and an octave lower. A song still ends and continues where its file says, and its fades take as long as they always do.

### How effects play together

The effects play in this order: the EQ, then the echo, then the reverb. So the echo repeats the song as the EQ shapes it, and the reverb places the song and its echoes in the room.

When the music crossfades between two situations with different effects, each song keeps its own effects as it fades, so the reverb fades out with the song that had it.

## Music per Situation

Every situation has settings of its own. Pick one in the Situation dropdown, and only its settings show below. Each situation keeps its settings, whichever one is shown. The dropdown lists every situation but the Meat Grinder, whose [own settings](#meat-grinder) come first in the group. [Situations](situations.md) says when each one plays.

| Setting | Default | Range | What it does |
|---|---|---|---|
| Situation | Explore | Every situation but the Meat Grinder | Picks the situation whose settings show below it. |
| [Music](#music) | Custom for most | Custom, Vanilla, Silence, or Skip | What the situation plays. |
| Volume | 100% | 0% to 100% | How loud the situation's songs play, as a share of the [Custom Music Volume](#custom-music-volume). |
| Own Fade Length | Off | | Gives the situation a Fade Length of its own, in place of [Fade Length](#fade-length) in Playback. |
| Fade Length | 2 seconds | 0 to 10 seconds | How long the music crossfades as the situation takes over, and how long its songs fade out at their end. |
| Shuffle | Global | Global, On, or Off | Whether the situation's songs play in a random order, as [Shuffle](#shuffle) in Playback sets for all. |
| Repeat Song | Global | Global, On, or Off | Whether the situation's songs loop, as [Repeat Song](#repeat-song) in Playback sets for all. |
| Effects | Global | Global, Profile 1 to 3, or None | The [effect profile](#profiles) the situation's songs play through. |
| Restore Removed Songs | (button) | | Puts back the songs that [Remove from Rotation](#remove-from-rotation) took out of the situation's folder and its override folders. |

Good to know about these settings:

* For Shuffle and Repeat Song, Global follows the setting in Playback, and On and Off decide for this situation alone.
* For Effects, Global plays the profile that every situation shares, and None plays the songs without effects.
* Fade Length shows while Own Fade Length is on. The playback keys keep their [Key Fade Length](#key-fade-length), and a switch to the game's music still takes half a second.
* A song that plays on into another situation, such as from Boss Near into Boss, takes that situation's effects, and loops or stops looping by that situation's Repeat Song.
* A song fading out keeps the volume of the situation it played for.
* The message of Restore Removed Songs says how many came back, such as `Restored 3 songs in Boss`.

### Music

Music is Custom by default, but Vanilla for Cutscene and Skip for Spectating. [Choosing what plays](situations.md#choosing-what-plays) explains each choice.

Only the mission situations that are more urgent than another offer Skip. A change to or from Skip applies at once, without the short wait that a situation change takes.

### Meat Grinder

These two come first in the group, above the Situation dropdown. [Meat Grinder](situations.md#meat-grinder) on the page about situations explains each choice.

| Setting | Default | Range | What it does |
|---|---|---|---|
| Meat Grinder Music | Silence | Silence, Meat Grinder Folder, One Situation, or Like a Mission | What plays in the Meat Grinder training area. |
| Meat Grinder Situation | Explore | Every situation but the Meat Grinder and Menu | The situation that One Situation plays. |

Meat Grinder Situation shows while One Situation is chosen. The settings of the situation it plays are right below, under the Situation dropdown.

## Combat Music

Combat starts once enough enemies near you are after your team, which is 3 within 30 m by default. It stops once no enemy that near is after your team and the [Combat Music Hold](#combat-music-hold) has passed. An enemy is after your team once it has picked one of you as its target. An enemy far away that targets you leaves the music as it is, and so does a fight your teammates have farther away than Combat Distance.

In an Expedition, fights play Expedition Combat instead, which follows the game's own report of a fight. Of the settings here, only the Combat Music Hold applies there.

| Setting | Default | Range | What it does |
|---|---|---|---|
| [Counts For](#counts-for) | Your Team | Your Team or Only You | Whose fight Combat follows. |
| [Hits Start Combat](#hits-start-combat) | Off | Off, Melee, Ranged, or Melee and Ranged | Starts Combat when an enemy hits you. |
| [Dodges Start Combat](#other-ways-to-start-combat) | Off | | Starts Combat when you dodge an enemy's attack. |
| [Suppression Starts Combat](#other-ways-to-start-combat) | Off | | Starts Combat when enemy fire suppresses you. |
| [Disables Start Combat](#other-ways-to-start-combat) | Off | | Starts Combat when an enemy disables you, such as a Trapper with its net. |
| Combat Enemies | 3 | 1 to 20 | How many enemies after your team it takes to start Combat. |
| Combat Distance | 30 m | 10 m to 60 m | How close those enemies have to be to count. |
| [Combat Music Hold](#combat-music-hold) | 8 seconds | 0 to 30 seconds | How long Combat keeps playing once no enemy near you is after your team. |

The default of Combat Enemies leaves out the one or two stray enemies that often linger near you with nothing going on.

### Counts For

Combat, Horde, and Event each have a Counts For of their own, with the same two choices:

| Choice | Which enemies count |
|---|---|
| Your Team | Those near you that are after any of you. |
| Only You | Those near you that are after you, so a teammate's fight beside you leaves your music as it is. |

Near you means within the group's own distance: Combat Distance, Horde Distance, or Event Horde Distance.

### Other ways to start Combat

A hit, a dodge, suppression, and being disabled each have a setting that lets them start Combat, even with fewer enemies near than Combat Enemies:

| What happens | When it counts |
|---|---|
| A hit | When an enemy hits you with a kind of hit that [Hits Start Combat](#hits-start-combat) counts. |
| A dodge | Once the attack you dodge misses, melee and ranged alike. |
| Suppression | Once enough shots land near you that your aim sways, and with each shot from then on. |
| Being disabled | While an enemy holds you, as when a Trapper nets you, a Hound pounces on you, or a Mutant grabs you. |

* A few stray shots passing by do not suppress you.
* After a hit, a dodge, or a suppressing shot, Combat plays for the Combat Music Hold, so at 0 seconds they start none.
* While an enemy holds you, Combat plays for as long as that lasts, and the Combat Music Hold starts once you are free.
* With [Counts For](#counts-for) set to Your Team, the same things count when they happen to a teammate. For a hit, the enemy that dealt it has to be within Combat Distance, and for the other three, the teammate has to be.

### Hits Start Combat

| Choice | Which hits count |
|---|---|
| Melee | Blows, grabs, pounces, and shoves. |
| Ranged | Shots, explosions, and nets. |
| Melee and Ranged | All of these. |

* A blocked hit counts too.
* Damage of neither kind, such as burning, counts with each of the three.
* Damage from the level, such as a mission's gas or an exploding barrel, never counts.

### Combat Music Hold

Enemies come and go between attacks, so the hold keeps a short lull from switching to Explore. It also covers Expedition Combat after the game stops reporting an Expedition fight.

### While you are dead

While you are dead or waiting to be rescued, the music follows the character the camera shows:

| When | Whom the camera shows |
|---|---|
| After you die | Your body, until the game removes it, and then a teammate. |
| Once you are back and wait for a rescue | You, until you switch to a teammate. |

While it shows a teammate, every distance in the mod options is measured from that teammate, and Only You counts the enemies after them.

This is the music while Spectating is set to Skip, its default. With any other choice, Spectating plays its own music instead, as [More about the situations](situations.md#more-about-the-situations) explains.

## Horde Music

Horde plays while the game reports a horde. With [Horde Detection](#horde-detection) set to Enemies Near, it plays while enough enemies of a horde near you are after your team instead. Hordes that an event sends play Event.

| Setting | Default | Range | What it does |
|---|---|---|---|
| [Horde Detection](#horde-detection) | Like the Game | Like the Game or Enemies Near | How the mod tells when Horde plays, and at which intensity. |
| [Effects at High Intensity](#high-and-low-intensity) | Same as Horde | Same as Horde, a profile, or None | The effect profile Horde's songs play through while the horde is at high intensity. |
| [Effects at Low Intensity](#high-and-low-intensity) | Same as Horde | Same as Horde, a profile, or None | The effect profile Horde's songs play through while the horde is at low intensity. |
| [Intensity Hold](#high-and-low-intensity) | 5 seconds | 0 to 30 seconds | How long a horde has to be at low intensity before Horde turns low. |
| [Intensity Fade](#high-and-low-intensity) | 0.5 seconds | 0 to 10 seconds | How long the song takes to move from one intensity's effects to the other's. |
| [Horde Music Hold](#horde-music-hold) | 8 seconds | 0 to 30 seconds | How long Horde keeps playing once the horde is over. |

### Horde Detection

| | Like the Game | Enemies Near |
|---|---|---|
| Horde plays | While the game reports a horde. | While enough enemies of a horde near you are after your team. |
| High intensity | With 10 or more enemies in the level after your team. | With as many of them as High Intensity Enemies sets, or more. |
| Low intensity | With 5 to 9, as the horde thins out. | With fewer. |
| The horde is over | With fewer than 5, when the game drops its report. | Once none of them near you are after your team. |

The enemies after your team also fall below 5 for a moment mid-horde, which the [Horde Music Hold](#horde-music-hold) covers.

Enemies Near shows six more settings:

| Setting | Default | Range | What it does |
|---|---|---|---|
| [Counts For](#counts-for) | Your Team | Your Team or Only You | Whose horde Horde follows. |
| Hound Packs Count | Off | | Counts a pack of Hounds as a horde, such as those that circumstances like Hunting Grounds send. |
| Patrols Count | Off | | Counts a patrol of elites as a horde. |
| Horde Enemies | 5 | 1 to 30 | How many enemies of a horde after your team it takes to start Horde. |
| High Intensity Enemies | 10 | 1 to 60 | How many of them it takes for Horde to play at high intensity. |
| Horde Distance | 30 m | 10 m to 60 m | How close a horde's enemies have to be to count for the two settings above. |

* The defaults of Horde Enemies and High Intensity Enemies are the numbers of enemies from which the game reports a horde, and a horde at high intensity.
* A pack or a patrol counts on its own, so its enemies do not add up with a horde's toward Horde Enemies.
* With Hound Packs Count or Patrols Count off, Horde follows the game, which reports no horde for a pack or a patrol.
* The mod knows a horde's enemies by the sound the game starts for each of its groups.

### High and low intensity

A horde and an event are each at high or low intensity. [Horde Detection](#horde-detection) says when a horde is, and [Event intensity](#event-intensity) when an event is. The intensity picks the effects, and the `high_intensity` and `low_intensity` [override folders](override-folders.md#names-for-a-moment). Horde Music and Event Music each have their own four settings for it, which work alike:

* Same as Horde and Same as Event play the situation's own Effects in [Music per Situation](#music-per-situation).
* The music turns high at once, but low only after the Intensity Hold. It then keeps the last intensity until the horde or event is over.
* The Intensity Hold keeps the music from switching back and forth, since an event can flip between high and low within seconds, and a horde does every second or two around the high intensity count. Set it to 0 to follow every flip.
* Over the Intensity Fade, the effects crossfade, and the speed glides like a tape speeding up or slowing down. Set it to 0 to switch at once.
* Between no effects and a profile, the effects switch at once if your audio output runs faster than 48,000 Hz.

Mortis Trials waves follow Event Music's Intensity Hold too, for their `high_intensity` and `low_intensity` folders.

### Horde Music Hold

A horde arrives in several groups a few seconds apart, and the game drops its report while fewer than 5 enemies in the level are after your team. The hold keeps the song from switching away and back. Its default is as long as those of the Combat Music Hold and the Event Music Hold.

## Boss Music

Boss Near plays while a boss is near you, and Boss from its HP bar until the game reports it gone.

| Setting | Default | Range | What it does |
|---|---|---|---|
| [Boss Distance](#boss-distance) | 80 m | 20 m to 160 m | How close a boss has to be for Boss Near to play. |
| [Boss Music for Captains](#which-bosses-count) | Off | | Counts captains as bosses. |
| [Boss Music for Weakened Monstrosities](#which-bosses-count) | Off | | Counts weakened monstrosities as bosses. |
| [Boss Music for Daemonhosts](#which-bosses-count) | Off | | Counts daemonhosts as bosses. |
| [Daemonhost Distance](#boss-distance) | 20 m | 5 m to 80 m | How close a daemonhost has to be for Boss Near to play. |

### Boss Distance

Boss Near lets go once the boss is 40 m farther away than its distance setting, so moving back and forth at the edge keeps the music steady. The default is the distance within which the game reports a boss.

Daemonhosts use Daemonhost Distance instead, which shows while Boss Music for Daemonhosts is on. Its default is shorter, since some levels keep you near a sleeping daemonhost for a long time.

### Which bosses count

The game reports no boss for a captain, a weakened monstrosity, or a daemonhost, and the mod follows it while their settings are off. With its setting on, each of them plays Boss Near and Boss as any other boss does.

* A captain that comes as part of a mission event, such as the Karnak Twins, plays Event instead, which is more urgent than Boss.
* A weakened monstrosity is one the game spawns with less than its full health.

## Event Music

Event plays while the game reports an event for an objective, and through the [Event Music Hold](#event-music-hold) after it. The first four settings choose which events play it.

| Setting | Default | Range | What it does |
|---|---|---|---|
| [Event Music for Mid Events](#which-events-play-event) | On | | Plays Event through the events partway through a mission, such as holding a position or hacking a terminal. |
| [Event Music for End Events](#which-events-play-event) | On | | Plays Event through the event a mission ends with, before any escape. |
| [Event Music for Escapes](#which-events-play-event) | On | | Plays Event while the team runs for the exit after a mission's end event. |
| [Event Music for Operations](#which-events-play-event) | On | | Plays Event through a whole Operation, its stages and its escape included. |
| [Effects at High Intensity](#high-and-low-intensity) | Same as Event | Same as Event, a profile, or None | The effect profile Event's songs play through while the event is at high intensity. |
| [Effects at Low Intensity](#high-and-low-intensity) | Same as Event | Same as Event, a profile, or None | The effect profile Event's songs play through while the event is at low intensity. |
| [Intensity Hold](#high-and-low-intensity) | 5 seconds | 0 to 30 seconds | How long an event has to be at low intensity before Event turns low. |
| [Intensity Fade](#high-and-low-intensity) | 0.5 seconds | 0 to 10 seconds | How long the song takes to move from one intensity's effects to the other's. |
| [Event Hordes Keep Event](#event-hordes-keep-event) | Off | | Keeps Event playing while an event's hordes near you are still after your team. |
| [Event Music Hold](#event-music-hold) | 8 seconds | 0 to 30 seconds | How long Event keeps playing after the game stops reporting an event. |

### Which events play Event

* The game marks each objective as a mid event or an end event, and an objective it marks as neither counts as a mid event.
* An end event stays one through its last stage and the Event Music Hold.
* With one of the four settings off, its events play whatever else is going on, such as Horde, Combat, or Explore.
* With Event Music for Operations off, no Event plays anywhere in an Operation, so Horde, Combat, Explore, and the rest play as in a mission with no events.

### Event intensity

The game reports an event's intensity too, and where it starts depends on the objective:

| Objective | Starts at |
|---|---|
| Hacking, scanning, and collecting | Low intensity. |
| Any other, such as kill, demolition, or carrying | High intensity. |

The intensity turns low a while after it last rose, sooner while a decoder is blocked. These raise it again:

* Hacking, each time a decoder starts to run.
* Scanning, as the servo-skull moves on and as it reaches the next place.
* Collecting, demolition, carrying, and holding out for a set time, as their progress moves on.

[High and low intensity](#high-and-low-intensity) says what the music does with it.

### Event Hordes Keep Event

Some events are several objectives in a row, such as Warren 6-19's gauntlet, and the game stops reporting an event between them. With this setting on, Event keeps playing while the event's hordes near you are still after your team, and the Event Music Hold starts once none are. Off follows the game.

It shows two more settings while it is on:

| Setting | Default | Range | What it does |
|---|---|---|---|
| [Counts For](#counts-for) | Your Team | Your Team or Only You | Whose fight with an event's hordes keeps Event playing. |
| Event Horde Distance | 30 m | 10 m to 60 m | How close the hordes' enemies have to be to count. |

### Event Music Hold

Some events drop their report for a few seconds between their stages, so the hold keeps the event's song from starting over at every stage. Set it to 0 to follow the game exactly.

## On-Screen Messages

A message is one line of text on a backdrop in a corner of the screen. The messages are drawn in the game's always-visible layer, so they also show on loading screens and the mission briefing.

| Setting | Default | Range | What it does |
|---|---|---|---|
| For Key Presses | On | | Shows a message for each press of a Playback Controls key, such as `Next song: song.mp3`. |
| [For Song Changes](#for-song-changes) | On | | Shows `Now playing:` and the song's name when one of your songs starts by itself. |
| [For Notices](#for-notices) | On | | Shows a message when there is something you need to know. |
| For Errors | On | | Shows a message when something goes wrong, such as Windows audio playback failing to start. |
| Message Duration | 4 seconds | 1 to 10 seconds | How long a message stays at full opacity before it fades out. An error message stays twice as long. |
| Message Fade Out | 1 second | 0 to 3 seconds | How long a message takes to fade out. |
| [Look](#look) | Default | Default or Custom | Keeps the default look, or shows the settings to change it. |

Good to know about the messages:

* For Key Presses also shows a message for each press of a Restore or Reset Profile button. With it off, the keys still work.
* Every message shown is also written to `diagnostic.log`. Notices and errors are written there even while For Notices or For Errors is off.
* A Message Fade Out of 0 hides a message at once.
* Message Duration and Message Fade Out also set how long a second press of [Remove from Rotation](#remove-from-rotation) counts.
* With For Key Presses, For Song Changes, For Notices, and For Errors all off, no message shows.

### For Song Changes

The message shows in these cases:

* A situation starts its music.
* A song ends and the next one plays.
* A song resumes where it stopped.

A song that keeps playing into the next situation shows nothing.

While For Key Presses is off, For Song Changes also names the song that Next Song, Previous Song, or Remove from Rotation starts, since no key message names it then.

### For Notices

| Notice | What it says |
|---|---|
| Songs found | How many songs the mod found and in how many folders, or where to put songs when there are none. |
| Files skipped | How many files were skipped and why, right after Songs found. |
| Songs measured | How many songs Even Out Loudness measured, once it has measured every song that needed it. |
| Music paused | That [Pause / Resume](#pause--resume) still silences the music, after each loading screen. |

The first two show once the mod has checked the audio folders: at launch, after Rescan Audio Folders, and after files change. Files skipped shows only when files were skipped.

### Look

Default draws the messages with the defaults below. Custom shows these settings and draws the messages as they set. Your changes stay saved while Default is chosen.

| Setting | Default | Range | What it does |
|---|---|---|---|
| Message Size | 100% | 50% to 200% | How big the messages are, on top of the game's HUD Scale setting. |
| Message Color | Grey, 85% opacity | | The color of the messages for key presses and song changes. |
| Notice Color | Amber, 85% opacity | | The color of the messages that For Notices shows. |
| Error Color | Red, 85% opacity | | The color of the messages that For Errors shows. |
| Message Backdrop Opacity | 70% | 0% to 100% | How dark the backdrop behind the messages is. |
| Message Corner | Bottom Left | The four corners | The corner of the screen the messages show in. |
| Message Offset X | 0 px | 0 to 10,000 px | Moves the messages sideways, toward the middle of the screen. |
| Message Offset Y | 0 px | 0 to 10,000 px | Moves the messages up or down, toward the middle of the screen. |

* At a Message Size of 100% and the game's default HUD Scale, both lines fit below the player portrait in the bottom left corner.
* A color's opacity sets how see-through its messages are.
* The backdrop is the same as the debug overlay's: a dark box behind the text that fades out toward the middle of the screen. Each message has its own, which fits its text and fades and shrinks with it. At 0%, there is no backdrop.
* The messages align to the side of their corner, so in a right corner they are right-aligned and grow to the left.
* At offsets of 0, the backdrop touches the corner's two edges, and the text sits a few pixels inside it. To set an exact offset, type the number into the field.

### How a message shows

A message fades in over 0.4 seconds, stays for the Message Duration, and fades out over the Message Fade Out. A new message that comes while another one shows takes its place in two steps, so the eye follows the old message away before the new one appears where it was:

1. The new message pushes the old one away from the corner over 0.3 seconds, upward in a bottom corner and downward in a top corner, where it shrinks to three quarters of its size.
2. The new message fades in at the corner over 0.3 seconds.

The pushed message keeps its own Message Duration, so it fades out when it would have, and the two lines show together only while messages come close together. A message pushed out of that second place fades out there over 0.3 seconds, so pressing keys quickly never makes the text flicker.

An error message, red by default, works differently, so there is time to notice it and read it:

* It keeps the corner until its time is up. Messages that come meanwhile show in the smaller second place and replace only each other.
* Error messages that come together show one after another.

The text itself follows three rules:

* A message that names a song, such as `Now playing: Song.mp3`, draws its own words in a darker shade of Message Color, so the song's name stands out.
* A message wider than a third of the screen, such as one with a long song name, is cut there and ends with `…`.
* The same message again, such as a second Restart Song press's, keeps its line and stays another Message Duration, unless it is an error message.

## Debug

| Setting | Default | Range | What it does |
|---|---|---|---|
| [Detailed Logging](#detailed-logging) | Off | | Writes much more to `diagnostic.log`. |
| [Debug Overlay](#the-overlays-settings) | Off | | Shows which situation the mod sees, the song playing, and how loud it plays. |
| Show Situation | On | | Shows the overlay's rows about the situation. |
| Show Song | On | | Shows the overlay's rows about the song playing. |
| Show Mission | Off | | Shows the overlay's rows about the mission. |
| Overlay Size | 100% | 50% to 200% | How big the overlay is, on top of the game's HUD Scale setting. |
| Backdrop Opacity | 70% | 0% to 100% | How dark the backdrop behind the overlay is. |
| Toggle Debug Overlay | Unbound | | A key that shows or hides the overlay, the same as turning Debug Overlay on or off. |

### Detailed Logging

The important events are always logged, which is enough for most bug reports. Turn Detailed Logging on only while tracking down a problem, since the extra lines add up quickly. The log then also shows:

* Every change in the music states that the mod follows.
* Each time the mod silences the game's music.
* The game's sound events.
* The fights and hordes near you.
* The dialogue, and when another player speaks in voice chat.
* When you spectate, and whom the camera shows.
* When each boss appears, picks or loses a target, and is gone.

[wwise-events.md](wwise-events.md) explains these lines.

### The overlay's settings

The overlay is useful for checking which music a moment counts as. [Debug overlay](debug-overlay.md) explains every row that it shows.

* It shows in the top left corner of every screen, loading screens and the preparation screen included.
* The settings from Show Situation to Backdrop Opacity show while Debug Overlay is on. Turning it off and on again, with its key too, keeps the sections you chose.
* The overlay grows and shrinks away from its corner.
* The text always stays fully visible, and a Backdrop Opacity of 0% leaves out the backdrop.
* With the key, you can check the overlay in a mission without opening the mod options, which keep the new choice.
