# Settings

Every setting of Music Replacer, with its default. The settings are in the in-game mod options under Music Replacer, in twelve groups, in the order the menu shows them. Every setting except those in Playback Controls and Debug is also kept in `settings.txt` in the `audio` folder, so a copy of the folder brings them along, as [Files the mod writes](troubleshooting.md#files-the-mod-writes) explains.

## Your Songs

| Setting | Default | What it does |
|---|---|---|
| Rescan Audio Folders | (button) | Applies `settings.txt`, lists the audio folders again, and checks again whether every song plays. The mod notices changed files by itself. [Rescan Audio Folders](#rescan-audio-folders) below says when the button helps. |
| Restore All Removed Songs | (button) | Puts every song that Remove from Rotation took out back into its folder's rotation, and a message says how many came back. Each situation's own [Restore Removed Songs](#music-per-situation) puts back only that situation's songs. A situation left with no songs plays them again at once. |

### Rescan Audio Folders

The mod notices added, removed, and replaced files by itself, and lists the folders again 3 seconds after files stop changing. Press the button in these cases:

* Your songs are on a drive where Windows cannot report changes, such as some network drives.
* A song would not play, and you want the mod to try it again.
* You edited `settings.txt` in the `audio` folder by hand, and want the edit to take effect.
* The mod has given up on playback, and you want it to try again.
* A situation's folder went missing, and you want the mod to create it again.
* You deleted the whole `audio` folder and made it again. The mod then notices changed files again.

The button first applies `settings.txt` to the mod options. Then it lists the audio folders again at once, and checks again whether every song plays. Even Out Loudness keeps what it has measured, and tries the songs it could not measure again.

## Playback

![Shuffle plays every song once before any repeats, or in name order when off. Repeat Song loops the song playing now with no gap. Let Songs Finish lets a song play to its end before Explore takes over after a fight.](images/playback-settings.png)

| Setting | Default | What it does |
|---|---|---|
| Shuffle | On | Plays each folder's songs in a random order, each once before any song repeats. Turned off, each folder plays in order of name. [Shuffle](#shuffle) below explains both orders. |
| Repeat Song | Off | Loops the song playing now, and every song that starts after it, with no gap. A folder's only song always loops. [Repeat Song](#repeat-song) below says what a change does to the song playing now. |
| Let Songs Finish | Off | Lets the song playing now play to its end before a situation that is no more urgent takes over, such as Explore after a fight. [Let Songs Finish](#let-songs-finish) below says which switches still happen at once. |
| Resume Songs | On | Continues a song where it stopped when its situation comes back, such as Explore after a fight. Every mission and hub visit starts with fresh songs. [Resume Songs](#resume-songs) below says which situations do this. |
| Fade Length | 2 seconds | How long the music crossfades when the situation changes, and how long a song fades out at its end, from 0 to 10 seconds. Set it to 0 to switch at once. [Fade Length](#fade-length) below has the details. |

Each situation in [Music per Situation](#music-per-situation) can have a Shuffle, a Repeat Song, and a Fade Length of its own, which then decide in place of the settings here.

### Shuffle

With Shuffle on, each folder plays its songs in a random order, each once before any song repeats. A new round never starts with the song that ended the last one. A folder's round lasts until the game closes, so a short visit to a situation does not start it over.

With Shuffle off, each folder plays in the order File Explorer sorts it by name, where `2.mp3` comes before `10.mp3`, and starts over after its last song. A folder continues after the song it played last.

A change takes effect at the next song. Turning Shuffle on also starts [Previous Song](#previous-song) with no earlier songs, as a new situation does.

### Repeat Song

With Repeat Song on, the song playing now loops with no gap added between its end and its start, and so does every song that starts after it. Next Song, Previous Song, and a new situation still change the song. A folder's only song loops whether Repeat Song is on or off.

A change takes effect on the song playing now. Turned off, the song plays to the end of the pass it is in, and then another song follows. Turned on in a song's last 4 seconds, the song starts over once it ends, and loops from then on.

### Let Songs Finish

When the music would switch to a situation that is no more urgent, such as from Combat back to Explore, the song playing now plays to its end first, and then that situation takes over. A looping song plays to the end of the pass it is in. [Where your music plays](../README.md#where-your-music-plays) lists a mission's situations from the most urgent down.

These switches still happen at once:

* To a more urgent situation.
* To the game's music, to silence, or to a situation with no songs.
* From Spectating, once you control your character again.
* To or from a situation outside that list, such as Victory, a cutscene, or Menu.
* From one [override folder](override-folders.md) to another within the same situation.

If the song's own situation comes back before the song ends, the song plays on as before. Next Song ends the wait at once, and so does turning the setting off. The debug overlay's Waiting row shows the situation that waits, such as `explore after this song`.

### Resume Songs

With Resume Songs on, a song continues where it stopped when its situation comes back. How long it is kept depends on the situation:

* Explore, Combat, Mortis Trials Wave and Break, Expedition Combat, Expedition Safe Room, and Menu songs continue whenever their music comes back.
* Horde, Boss Near, Boss, and Event songs continue after an interruption by more urgent music, such as a boss during a horde or a last stand during an event, as long as that horde, boss, or event lasts. A new horde, boss fight, or event gets a new pick.
* In any situation, a song that Menu interrupts continues once the menu closes.
* In any situation, a song from an override folder continues when the music switches back to that folder within the same situation, such as an Operation's stage or an Expedition's fight level.

Every mission and hub visit starts with fresh songs, and a new song is picked once one ends on its own.

A song that stopped in its last 10 seconds is not continued, unless it loops. A looping song starts over from its beginning instead when less than a second of it would be left after its fade-in.

### Fade Length

The music crossfades over the Fade Length when the situation changes. A song that does not loop also fades out over it at its end, starting that long before the song ends. A song loops when it is alone in its folder or [Repeat Song](#repeat-song) is on.

Some fades differ:

* A song shorter than two fades fades in over its first half and out over its second.
* A song that gives way to silence fades out over the Fade Length, with nothing coming in.
* A song that gives way to the game's music always fades out over half a second.

## Playback Controls

Keys that control the song playing now, and the setting that goes with them. Every key starts unbound. DMF runs keybinds even while you type in chat, so a key that is not a letter, such as one on the numpad or an F-key, works best. Each press shows a short message, see [On-Screen Messages](#on-screen-messages). While none of your songs plays, as in a situation set to Vanilla or Silence or with an empty folder, a key that acts on the song says so and changes nothing. Toggle Shuffle, Toggle Repeat Song, Lower Volume, and Raise Volume work whatever plays.

![Previous Song, Restart Song, and Next Song move through the folder. Pause / Resume pauses the song and resumes it where it stopped. Remove from Rotation asks on the first press and removes the song on the second.](images/playback-controls.png)

| Setting | Default | What it does |
|---|---|---|
| Next Song | Unbound | Crossfades to another song from the folder playing now, and the message names it. [Next Song](#next-song) below says what happens in a folder with one song or none. |
| Previous Song | Unbound | Within the first 3 seconds of a song, crossfades back to the song before it. Later into a song, it starts that song over. [Previous Song](#previous-song) below says how far back it goes. |
| Restart Song | Unbound | Jumps back to the start of the song playing now. A song whose file you deleted or moved while it played keeps playing instead, and the message says so, such as `No longer in Hub: a.mp3`. Previous Song does the same when it would start such a song over. |
| Pause / Resume | Unbound | Pauses the song playing now, and the next press resumes it where it stopped. The game's music stays silent while it is paused, and the debug overlay's status reads `Custom, paused`. Next Song, Previous Song, Restart Song, and removing the song with Remove from Rotation also end the pause. A new situation ends it too, and the paused song continues later like any song that was playing. |
| Remove from Rotation | Unbound | Press it twice to stop the song playing now from ever being picked in its folder again, and move on to another song. The file stays where it is. [Remove from Rotation](#remove-from-rotation) below has the details. |
| Toggle Shuffle | Unbound | Turns Shuffle on or off where it is decided for the situation playing now: the situation's own [Shuffle](#music-per-situation) while it is On or Off, and otherwise [Shuffle](#shuffle) in the Playback group. The message says which, and names the situation when it changed the situation's own, such as `Shuffle off for Boss`. It works whatever plays, and the mod options keep the new choice. |
| Toggle Repeat Song | Unbound | Turns Repeat Song on or off where it is decided for the situation playing now: the situation's own [Repeat Song](#music-per-situation) while it is On or Off, and otherwise [Repeat Song](#repeat-song) in the Playback group. The message says which, and names the situation when it changed the situation's own, such as `Repeat song on for Boss`. It works whatever plays, and the mod options keep the new choice. |
| Lower Volume | Unbound | Lowers [Custom Music Volume](#volume) by 5%, down to 0%. The message says the new volume. It works whatever plays, and the mod options keep the new volume. |
| Raise Volume | Unbound | Raises [Custom Music Volume](#volume) by 5%, up to 100%. The message says the new volume. It works whatever plays, and the mod options keep the new volume. |
| Key Fade Length | 0.5 seconds | How long the music crossfades when one of these keys changes the song, pauses it, or resumes it, from 0 to 10 seconds. Set it to 0 to switch at once. [Key Fade Length](#key-fade-length) below has the exceptions. |

### Next Song

Next Song changes only the song of the situation playing now. The next situation still starts its own pick, and the skipped song does not continue later.

After Previous Song, with Shuffle on, Next Song first returns to the songs that Previous Song went back past.

* With one song in the folder, that song keeps playing, or resumes where it stopped while it is paused. The message says it is the folder's only song, such as `Only song in Boss (chaos_spawn): x.mp3`.
* With no song left in the folder, such as after you delete its files while the game runs, the song playing now keeps playing. The message says `No songs left in Hub`.

### Previous Song

Within the first 3 seconds of a song, Previous Song crossfades back to the song that played before it in this situation, and each further press goes back one more. Later into a song, or with no earlier song, it starts the song playing now over.

With Shuffle off, it goes to the song before in name order instead, and from the folder's first song to its last.

The 3 seconds count as real time at any [Playback Speed](#effects), so a faster song leaves as long to press. A song that could not play or that a rescan removed is passed over.

In these cases, there are no earlier songs to go back to:

* A new situation has started.
* The music has switched to an override folder.
* The situation has started its music again after a rescan or a changed setting.
* You have turned Shuffle on.

### Remove from Rotation

The first press asks, and a second press removes the song while the question shows, through its fade in, the Message Duration, and the Message Fade Out. The same time counts with For Key Presses off, when no question shows. Both messages name the song and where it plays, such as `Hub`, or `Boss (chaos_spawn)` for an override folder.

The file stays where it is, and a copy of the song in another folder still plays there. After a folder's last song, the situation plays as if the folder were empty.

The removed songs are listed in `removed.txt`, see [Files the mod writes](troubleshooting.md#files-the-mod-writes). Restore All Removed Songs in [Your Songs](#your-songs) puts them back.

### Key Fade Length

[Fade Length](#fade-length) still sets the fades when the situation changes and when a song ends by itself. Next Song changes the situation too when it ends a wait of [Let Songs Finish](#let-songs-finish), so the Fade Length applies there.

A key that starts the song playing now over, as Restart Song does, jumps to its start in a tenth of a second, so two copies of the song never play over each other. While the song is paused, it fades in from its start over the Key Fade Length instead.

## Volume

| Setting | Default | What it does |
|---|---|---|
| Even Out Loudness | On | Plays every song at about the same loudness, without changing your files. [Even Out Loudness](#even-out-loudness) below says how it measures your songs, and how far it raises quiet ones. |
| Custom Music Volume | 100% | How loud your songs play, on top of the game's master and music volume sliders. At 100%, they play as loud as the files themselves. The game's music is not affected. |
| Vanilla Music Volume | 100% | How loud the game's own music plays, from 0% to 100% of the game's music volume slider. Your songs are not affected. [Vanilla Music Volume](#vanilla-music-volume) below says when it applies. |
| Lowered Volume | 50% | How loud your songs play while a menu is open with Lower for Menus on, while someone speaks with Lower for Dialogue on, and while another player speaks with Lower for Voice Chat on, as a share of the Custom Music Volume. 100% keeps the music at full volume. |
| Lower for Menus | On | Lowers your songs to the Lowered Volume while a menu is open, such as the Esc menu, the Operative Menu, or a vendor. [Lower for Menus](#lower-for-menus) below says which menus count. |
| Lower for Dialogue | Off | Lowers your songs to the Lowered Volume while someone speaks, such as the mission giver or the people of the Mourningstar. [Lower for Dialogue](#lower-for-dialogue) below lists whose lines count. |
| Lower for Voice Chat | Off | Lowers your songs to the Lowered Volume while another player speaks in the game's voice chat. Your own voice and players you have muted leave the music as it is. It lowers whichever song plays, the Menu situation's own songs included. The music fades down over half a second, and back up over half a second once Voice Chat Hold has passed. |
| Voice Chat Hold | 4 seconds | How long your songs stay lowered after the other players stop speaking, from 0 to 10 seconds, so the pauses in a conversation do not raise them. Set it to 0 to raise them as soon as the game stops showing the players as speaking, which is a moment after their last word. Shown while Lower for Voice Chat is on. |

### Even Out Loudness

Loud songs are turned down. A quiet song is only raised as far as it can go without distorting, and a very quiet one only partway, since raising it further mostly raises its hiss.

Each song is measured once in the background and remembered, starting with the folder that plays. A song not measured yet plays at its own level, and a song measured while it plays changes level at its next start.

### Vanilla Music Volume

At 100%, the game's music plays as loud as the game's music volume slider sets it, and at 0% it is silent. A change applies at once, and so does a change of the slider. Turning the mod off puts the game's music back at the level its slider sets.

It applies whenever the game's music plays while the mod is on:

* In a situation set to Vanilla, and for a Vanilla marker.
* In a situation with no songs, or whose songs would not play.
* While Windows has no audio output.
* While no situation applies.

That includes the title screen, character select, the Menu situation, and cutscenes while they play the game's music. Lower for Menus, Lower for Dialogue, and Lower for Voice Chat lower only your songs.

### Lower for Menus

Lower for Menus lowers the songs of the situation under the menu, and the Menu situation's own songs play at full volume.

The menus are the ones the game reports to its audio, which are those that [Menus](override-folders.md#menus) lists, such as the Esc menu and its settings, the Operative Menu, the Mission Terminal, the vendors, and the Commodore's Vestures. The score screen after a mission and cutscene videos, such as the debriefings, count as no menu.

The music fades down over half a second. It fades back up once no menu has been open for half a second, so moving between menus does not raise it.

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

Lower for Dialogue lowers whichever song plays, the Menu situation's own songs included. The music fades down over half a second, and back up once no one has spoken for two seconds, so the pauses in a conversation do not raise it.

## Effects

Effects that your songs play through: a reverb that makes them sound as if they played in a place such as a large hall, an EQ that raises or lowers their bass, middle, and treble, an echo that repeats them, and a speed that plays them faster or slower. The group holds four effect profiles. Global plays for every situation, so an effect turned on there plays on all your songs. A situation that should sound different picks Profile 1, 2, or 3, or None, with its own [Effects](#music-per-situation), so the hub can play through a hall while boss fights play faster and with an echo, or only the hub plays with reverb. Profiles 1 to 3 start as examples, a hall, a cave with an echo, and a faster speed, and are yours to change. The game's own music always plays without effects.

| Setting | Default | What it does |
|---|---|---|
| Profile | Global | The profile whose settings show below it: Global, Profile 1, Profile 2, or Profile 3. Every profile has each of the settings below, and keeps its own values whichever profile is shown. A situation plays Global unless its own Effects picks another. |
| Reset Profile | (button) | Puts every setting of the profile shown back to that profile's own default, and a message says so. |
| Use Reverb | Off | Plays the songs of every situation whose Effects picks this profile through the reverb. A change applies at once to the song playing now. |
| Reverb Room | Large Hall | The place the reverb makes your songs sound as if they played in: 29 places, from a padded cell and small rooms through halls, an arena, and a hangar, to a cave, a sewer pipe, underwater, and outdoor places such as a forest or mountains. Plate Reverb is the bright reverb of a vibrating metal plate, as studios use. |
| Reverb Mix | 30% | How much of the reverb you hear in place of the plain song, from 0% to 100%. 0% plays your songs without reverb, and 100% plays only the reverb. A change applies at once. |
| Reverb Strength | 0 dB | Makes the reverb louder or quieter than the room itself has it, from -20 to +20 dB, while the plain song stays as loud as Reverb Mix sets. 0 dB plays the room as it is. Large rooms, such as Large Hall, have a soft reverb of their own, and small ones, such as Bathroom, a loud one. A change applies at once. |
| Reverb Decay | 100% | How long the reverb takes to fade out, from 25% to 400% of the room's own. 100% plays the room as it is, and 200% makes its reverb last twice as long. A change applies at once. |
| Reverb Pre-Delay | 0 ms | How much longer the reverb's first echo waits after the song, from 0 to 200 ms, on top of the room's own wait, up to 300 ms in all. 0 ms plays the room as it is. A longer wait keeps the song clearer in front of its reverb. A change applies at once. |
| Reverb Damping | 0 dB | Makes the high notes in the reverb fade faster than the room has them, from 0 to 8 dB more, so the reverb sounds softer and darker. Down to -8 dB, it makes them fade more slowly, as far as the rest of the reverb. 0 dB plays the room as it is. A change applies at once. |
| Use EQ | Off | Plays the songs of every situation whose Effects picks this profile through the EQ. A change applies at once to the song playing now. |
| EQ Bass | 0 dB | Raises or lowers the bass of your songs, around 100 Hz, from -18 to +18 dB. 0 dB leaves it as it is. A change applies at once. |
| EQ Low Mids | 0 dB | Raises or lowers the low middle of your songs, around 800 Hz, from -18 to +18 dB. 0 dB leaves it as it is. A change applies at once. |
| EQ High Mids | 0 dB | Raises or lowers the high middle of your songs, around 2,000 Hz, from -18 to +18 dB. 0 dB leaves it as it is. A change applies at once. |
| EQ Treble | 0 dB | Raises or lowers the treble of your songs, around 10,000 Hz, from -18 to +18 dB. 0 dB leaves it as it is. A change applies at once. |
| Use Echo | Off | Plays the songs of every situation whose Effects picks this profile through the echo. A change applies at once to the song playing now. |
| Echo Mix | 30% | How much of the echo you hear in place of the plain song, from 0% to 100%. 0% plays your songs without echo, and 100% plays only the echo. A change applies at once. |
| Echo Feedback | 30% | How much of each repeat comes back as the next one, from 0% to 90%, so a higher value repeats the song for longer. 0% plays a single repeat. A change applies at once. |
| Echo Delay | 500 ms | How long the echo waits between repeats, from 1 to 2,000 ms. A change applies at once. Moving it while a song plays can crackle for a moment, since the echo jumps straight to its new delay. |
| Use Playback Speed | Off | Plays the songs of every situation whose Effects picks this profile at Playback Speed. A change applies at once to the song playing now. |
| Playback Speed | 100% | How fast your songs play, from 50% to 200% of their own speed. The pitch moves with it, as on a tape: 200% plays a song twice as fast and an octave higher, and 50% half as fast and an octave lower. A song still ends and continues where its file says, and its fades take as long as they always do. A change applies at once. |

The Default column gives Global's defaults, which start with every effect off. Each numbered profile starts from its own, so a situation that picks one sounds different at once:

* Profile 1 starts as a hall: Use Reverb is on, with Concert Hall as its Reverb Room.
* Profile 2 starts as a cave with an echo: Use Reverb is on, with Cave as its Reverb Room, and Use Echo is on, with an Echo Mix of 25%, an Echo Feedback of 35%, and an Echo Delay of 350 ms.
* Profile 3 starts faster: Use Playback Speed is on, with a Playback Speed of 150%.

The effects play in this order: the EQ, then the echo, then the reverb. So the echo repeats the song as the EQ shapes it, and the reverb places the song and its echoes in the room.

When the music crossfades between two situations with different effects, each song keeps its own effects as it fades, so the reverb fades out with the song that had it.

## On-Screen Messages

A message is one line of text on a backdrop in the corner of the screen that Message Corner sets. The messages are drawn in the game's always-visible layer, so they also show on loading screens and the mission briefing. Every message shown is also written to `diagnostic.log`, and so is every notice and error while For Notices or For Errors is off. [How a message shows](#how-a-message-shows), below the table, describes how messages fade, move, and make room for each other.

| Setting | Default | What it does |
|---|---|---|
| For Key Presses | On | Shows a message in Message Color for each press of a Playback Controls key, such as `Next song: song.mp3`, and for each press of a Restore or Reset Profile button. Off shows none for them, and the keys still work. |
| For Song Changes | On | Shows a message in Message Color, `Now playing:` and the song's name, when one of your songs starts by itself. [For Song Changes](#for-song-changes) below says when that is. |
| For Notices | On | Shows a message in Notice Color when there is something you need to know, such as how many songs the mod found. Off shows none for them, and each is still written to `diagnostic.log`. [For Notices](#for-notices) below lists them. |
| For Errors | On | Shows a message in Error Color when something goes wrong, such as Windows audio playback failing to start. Off shows none for them, and each is still written to `diagnostic.log`. |
| Message Duration | 4 seconds | How long a message stays at full opacity before it fades out, from 1 to 10 seconds. With Message Fade Out, it also sets how long a second press of Remove from Rotation counts. |
| Message Fade Out | 1 second | How long a message takes to fade out, from 0 to 3 seconds. Set it to 0 to hide a message at once. |
| Look | Default | Default draws the messages in the default look below. Custom shows the settings below, from Message Size to Message Offset Y, and draws the messages as they set. Your changes stay saved while Default is chosen. |
| Message Size | 100% | How big the messages are, from 50% to 200%, on top of the game's HUD Scale setting. At 100% and the game's default HUD Scale, both lines fit below the player portrait in the bottom left corner. |
| Message Color | Grey, 85% opacity | The color of the messages that For Key Presses and For Song Changes show. Its opacity sets how see-through they are. |
| Notice Color | Amber, 85% opacity | The color of the messages that For Notices shows. Its opacity sets how see-through they are. |
| Error Color | Red, 85% opacity | The color of the messages that For Errors shows. Its opacity sets how see-through they are. |
| Message Backdrop Opacity | 70% | How dark the backdrop behind the messages is, from 0% to 100%. The backdrop is the same as the debug overlay's: a dark box behind the text that fades out toward the middle of the screen. Each message has its own, which fits its text and fades and shrinks with it. 0% leaves out the backdrop. |
| Message Corner | Bottom Left | The corner of the screen the messages show in: Bottom Left, Bottom Right, Top Left, or Top Right. They align to its side, so in a right corner they are right-aligned and grow to the left. |
| Message Offset X | 0 px | Moves the messages sideways, away from their corner toward the middle of the screen, from 0 to 10000. Type the exact number into the field. |
| Message Offset Y | 0 px | Moves the messages up or down, away from their corner toward the middle of the screen, from 0 to 10000. |

### For Song Changes

The message shows in these cases:

* A situation starts its music.
* A song ends and the next one plays.
* A song resumes where it stopped.

A song that keeps playing into the next situation shows nothing.

While For Key Presses is off, For Song Changes also names the song that Next Song, Previous Song, or Remove from Rotation starts, since no key message names it then.

### For Notices

These notices show:

* **Songs found.** How many songs the mod found and in how many folders, or where to put songs when there are none.
* **Files skipped.** How many files were skipped and why, right after Songs found. It shows only when files were skipped.
* **Songs measured.** How many songs Even Out Loudness measured, once it has measured every song that needed it.

The first two show once the mod has checked the audio folders: at launch, after Rescan Audio Folders, and after files change.

### How a message shows

At offsets of 0 the backdrop touches the corner's two edges, and the text sits a few pixels inside it. A message fades in over 0.4 seconds, stays for the Message Duration, and fades out over the Message Fade Out. A new message first pushes the one showing away from the corner over 0.3 seconds, upward in a bottom corner and downward in a top corner, where it shrinks to three quarters of its size. Then the new message fades in at the corner over 0.3 seconds, so the eye follows the pushed message away before the new one appears where it was. The pushed message keeps its own Message Duration, so it fades out when it would have, and the two lines show together only while messages come close together. A message pushed out of that second place fades out there over 0.3 seconds, so pressing keys quickly never makes the text flicker.

A message that names a song, such as `Now playing: Song.mp3`, draws its own words in a darker shade of Message Color, so the song's name stands out. A message wider than a third of the screen, such as one with a long song name, is cut there and ends with `…`. The same message again, such as a second Restart Song press's, keeps its line and stays another Message Duration. With For Key Presses, For Song Changes, For Notices, and For Errors all off, no message shows.

## Music per Situation

The group starts with the Meat Grinder's own settings, then one Situation dropdown, Explore by default, which lists every situation but the Meat Grinder. Below it show only the chosen situation's settings. Every situation keeps its own settings, whichever one is shown. [Where your music plays](../README.md#where-your-music-plays) lists the situations from the most urgent down.

| Setting | Default | What it does |
|---|---|---|
| Music | Custom, Vanilla for Cutscene, Skip for Spectating | What the situation plays: Custom, Vanilla, or Silence, and Skip for the mission situations that are more urgent than another. Changing a choice to or from Skip applies at once, without the short wait a situation change takes. See [Choosing what plays](../README.md#choosing-what-plays) in the README for what each choice does. |
| Volume | 100% | How loud the situation's songs play, from 0% to 100% of the Custom Music Volume. A song fading out keeps the volume of the situation it played for. A change applies at once to the song playing now. |
| Own Fade Length | Off | On shows a Fade Length below it for this situation alone, in place of [Fade Length](#fade-length) in the Playback group. |
| Fade Length | 2 seconds | Shown while Own Fade Length is on. How long the music crossfades as the situation takes over, and how long its songs fade out at their end, from 0 to 10 seconds. The playback keys keep their Key Fade Length, and a switch to the game's music still takes half a second. |
| Shuffle | Global | Global follows [Shuffle](#shuffle) in the Playback group. On and Off decide for this situation alone. |
| Repeat Song | Global | Global follows [Repeat Song](#repeat-song) in the Playback group. On and Off decide for this situation alone. A song keeps looping or stops looping by the setting of the situation it plays for. |
| Effects | Global | The [effect profile](#effects) this situation's songs play through. Global plays the profile every situation shares, Profile 1, 2, and 3 play those, and None plays the songs without effects. A song that plays on into another situation, such as from Boss Near into Boss, takes that situation's effects. |
| Restore Removed Songs | (button) | Puts the songs that Remove from Rotation took out of this situation's folder and its override folders back into their rotation, and a message says how many came back, such as `Restored 3 songs in Boss`. |

### Meat Grinder

These two come first in the group, above the Situation dropdown.

| Setting | Default | What it does |
|---|---|---|
| Meat Grinder Music | Silence | What plays in the Meat Grinder training area: Silence, Meat Grinder Folder, One Situation, or Like a Mission. [Meat Grinder](../README.md#meat-grinder) in the README explains each one. |
| Meat Grinder Situation | Explore | The situation One Situation plays, shown while One Situation is chosen. Every situation but the Meat Grinder itself and Menu is offered. Its settings are right below, under the Situation dropdown. |

## Combat Music

Combat starts once enough enemies near you are after your team, and plays until none of them are left. An enemy is after your team once it has picked one of you as its target. An enemy far away that targets you leaves the music as it is, and so does a fight your teammates have farther away than Combat Distance.

While you are dead or waiting to be rescued, the music follows the character the camera shows. After you die, the camera stays on your body until the game removes it, and then shows a teammate. When you come back to wait for a rescue, it shows you again until you switch to a teammate. While it shows a teammate, every distance in the mod options is measured from that teammate, and Only You counts the enemies after them. That is the music while Spectating is set to Skip, its default. Set to Custom, Vanilla, or Silence, Spectating plays its own music instead, as [Where your music plays](../README.md#where-your-music-plays) explains.

| Setting | Default | What it does |
|---|---|---|
| Counts For | Your Team | Whose fight Combat follows. Your Team counts the enemies within Combat Distance that are after any of you. Only You counts only those that are after you, so a teammate's fight beside you leaves your music as it is. |
| Hits Start Combat | Off | Whether a hit by an enemy starts Combat, even with fewer enemies near than Combat Enemies. Choose Melee, Ranged, or both. [Hits Start Combat](#hits-start-combat) below lists which hits count. |
| Dodges Start Combat | Off | Whether dodging an enemy's attack starts Combat, even with fewer enemies near than Combat Enemies. A dodge counts once the attack misses, melee and ranged alike. With Counts For set to Your Team, a teammate's dodge counts when the teammate is within Combat Distance. Combat then plays for Combat Music Hold, so at 0 seconds a dodge starts none. |
| Suppression Starts Combat | Off | Whether being suppressed by enemy fire starts Combat, even with fewer enemies near than Combat Enemies. You are suppressed once enough shots land near you that your aim sways, and each shot from then on counts. A few stray shots passing by do not. With Counts For set to Your Team, a teammate's suppression counts when the teammate is within Combat Distance. Combat then plays for Combat Music Hold, so at 0 seconds suppression starts none. |
| Disables Start Combat | Off | Whether being disabled by an enemy starts Combat, even with fewer enemies near than Combat Enemies, as when a Trapper nets you, a Hound pounces on you, or a Mutant grabs you. Combat plays for as long as the enemy holds you, and Combat Music Hold starts once you are free. With Counts For set to Your Team, a teammate held within Combat Distance counts too. |
| Combat Enemies | 3 | How many enemies after your team have to be within Combat Distance for Combat to start, from 1 to 20. Once started, Combat plays until no enemy within Combat Distance is after your team. The default leaves out the one or two stray enemies that often linger near you with nothing going on. |
| Combat Distance | 30 m | How close the enemies after your team have to be to count for Combat Enemies, from 10 m to 60 m. |
| Combat Music Hold | 8 seconds | How long Combat keeps playing once no enemy near you is after your team, from 0 to 30 seconds. Enemies come and go between attacks, so a short lull does not switch to Explore. It also covers Expedition Combat after the game stops reporting an Expedition fight. |

### Hits Start Combat

Each choice counts its own kinds of hits:

* **Melee** counts blows, grabs, pounces, and shoves.
* **Ranged** counts shots, explosions, and nets.
* **Melee and Ranged** counts all of these.

Damage of neither kind, such as burning, counts with each of the three. A blocked hit counts too. Damage from the level, such as a mission's gas or an exploding barrel, never counts.

With Counts For set to Your Team, a hit on a teammate counts when the enemy that dealt it is within Combat Distance.

After a hit, Combat plays for Combat Music Hold, so at 0 seconds a hit starts none.

## Horde Music

By default, Horde plays while the game reports a horde. With Horde Detection set to Enemies Near, it plays while enough enemies of a horde near you are after your team instead. Hordes that an event sends play Event.

| Setting | Default | What it does |
|---|---|---|
| Horde Detection | Like the Game | How the mod tells when Horde plays, and at which intensity. Like the Game follows the game's report of a horde. Enemies Near follows a horde's enemies near you, and shows the six settings below. [Horde Detection](#horde-detection) below explains both. |
| Counts For | Your Team | Whose horde Horde follows. Your Team counts the horde's enemies within Horde Distance that are after any of you. Only You counts only those that are after you, so a horde on a teammate beside you leaves your music as it is. |
| Hound Packs Count | Off | Whether a pack of Hounds counts as a horde, as the ones some circumstances send, such as Hunting Grounds. A pack counts on its own, so its Hounds do not add up with a horde's enemies toward Horde Enemies. Off follows the game, which reports no horde for a pack. |
| Patrols Count | Off | Whether a patrol of elites counts as a horde. A patrol counts on its own, so its enemies do not add up with a horde's toward Horde Enemies. Off follows the game, which reports no horde for a patrol. |
| Horde Enemies | 5 | How many enemies of a horde after your team have to be within Horde Distance for Horde to start, from 1 to 30. Once started, Horde plays until none of them within Horde Distance are after your team. The default is the number of enemies after your team that the game needs to report a horde. |
| High Intensity Enemies | 10 | How many enemies of a horde after your team have to be within Horde Distance for Horde to play at high intensity, for Effects at High Intensity and the `high_intensity` folder, from 1 to 60. With fewer, it plays at low intensity. The default is the number of enemies the game reports a horde at high intensity from. |
| Horde Distance | 30 m | How close a horde's enemies after your team have to be to count for Horde Enemies and High Intensity Enemies, from 10 m to 60 m. |
| Effects at High Intensity | Same as Horde | The effect profile Horde's songs play through while the horde is at high intensity. Under Like the Game, that is with 10 or more enemies in the level after your team. Under Enemies Near, it is from High Intensity Enemies near you. Same as Horde plays Horde's own Effects in [Music per Situation](#music-per-situation). |
| Effects at Low Intensity | Same as Horde | The effect profile Horde's songs play through while the horde is at low intensity. Under Like the Game, that is with 5 to 9 enemies in the level after your team, as the horde thins out. Under Enemies Near, it is with fewer than High Intensity Enemies near you. Horde keeps the last intensity until it is over. Same as Horde plays Horde's own Effects in [Music per Situation](#music-per-situation). |
| Intensity Hold | 5 seconds | How long a horde has to be at low intensity before Horde turns low, from 0 to 30 seconds. A horde turns high again at once. Around the high intensity count, the enemies flip it between high and low every second or two, so a hold keeps the music from switching back and forth. Set it to 0 to follow every flip. |
| Intensity Fade | 0.5 seconds | How long the song playing takes to move from one intensity's effects to the other's, from 0 to 10 seconds. The effects crossfade, and the speed glides like a tape speeding up or slowing down. Between no effects and a profile, the effects switch at once if your audio output runs faster than 48,000 Hz. Set it to 0 to switch at once. |
| Horde Music Hold | 8 seconds | How long Horde keeps playing once the horde is over, from 0 to 30 seconds. The game drops its report of a horde while fewer than 5 enemies in the level are after your team, and a horde arrives in several groups a few seconds apart, so a hold keeps the song from switching away and back. The default is as long as Combat Music Hold and Event Music Hold. |

### Horde Detection

**Like the Game** plays Horde while the game reports a horde. The intensity follows how many enemies in the level are after your team:

* With 10 or more, the horde is at high intensity.
* With 5 to 9, it is at low intensity.
* With fewer than 5, the game drops its report of the horde. That happens for a moment mid-horde, which Horde Music Hold covers.

**Enemies Near** plays Horde while enough enemies of a horde near you are after your team. The intensity follows how many they are:

* With as many as High Intensity Enemies sets, or more, the horde is at high intensity.
* With fewer, it is at low intensity.

The mod knows a horde's enemies by the sound the game starts for each of its groups.

## Boss Music

| Setting | Default | What it does |
|---|---|---|
| Boss Distance | 80 m | How close a boss has to be for Boss Near to play, from 20 m to 160 m. It lets go once the boss is 40 m farther away than that, so moving back and forth at the edge keeps the music steady. The default is the distance within which the game reports a boss. Daemonhosts use Daemonhost Distance instead. |
| Boss Music for Captains | Off | Counts captains as bosses, for Boss Near while one is near and Boss from its HP bar until the game reports it gone. A captain that comes as part of a mission event, such as the Karnak Twins, plays Event instead, which is more urgent than Boss. Off follows the game, which reports no boss for a captain. |
| Boss Music for Weakened Monstrosities | Off | Counts weakened monstrosities as bosses, for Boss Near and Boss. A weakened monstrosity is one the game spawns with less than its full health. Off follows the game, which reports no boss for a weakened monstrosity. |
| Boss Music for Daemonhosts | Off | Counts daemonhosts as bosses, for Boss Near while one is within Daemonhost Distance and Boss from its HP bar, which shows once it is angered, until the game reports it gone. Off follows the game, which reports no boss for a daemonhost. |
| Daemonhost Distance | 20 m | How close a daemonhost has to be for Boss Near to play, from 5 m to 80 m. It shows while Boss Music for Daemonhosts is on. It lets go once the daemonhost is 40 m farther away than that. The default is shorter than Boss Distance, since some levels keep you near a sleeping daemonhost for a long time. |

## Event Music

Event plays while the game reports an event for an objective. The game reports an event's intensity too. Kill, demolition, and carrying objectives start high, and hacking and collecting objectives start low. Every objective turns high while its progress moves on, and low a while after its progress stops, sooner while a decoder is blocked. Effects at High Intensity and Effects at Low Intensity change Event's effects with it, and Intensity Hold and Intensity Fade smooth that change. Event Music Hold keeps Event through the moments the game stops reporting an event between its stages.

| Setting | Default | What it does |
|---|---|---|
| Event Music for Mid Events | On | Plays Event through the events partway through a mission, such as holding a position or hacking a terminal. The game marks each objective as a mid event or an end event, and an objective it marks as neither counts as a mid event. Off plays whatever else is going on, such as Horde, Combat, or Explore. |
| Event Music for End Events | On | Plays Event through the event a mission ends with, before any escape. An end event stays one through its last stage and Event Music Hold. Off plays whatever else is going on. |
| Event Music for Escapes | On | Plays Event while the team runs for the exit after a mission's end event. Off plays whatever else is going on. |
| Event Music for Operations | On | Plays Event through a whole Operation, its stages and its escape included. Off plays no Event anywhere in an Operation, so Horde, Combat, Explore, and the rest play as in a mission with no events. |
| Effects at High Intensity | Same as Event | The effect profile Event's songs play through while the game reports the event at high intensity. Same as Event plays Event's own Effects in [Music per Situation](#music-per-situation). |
| Effects at Low Intensity | Same as Event | The effect profile Event's songs play through while the game reports the event at low intensity. Event keeps the last intensity until it is over. Same as Event plays Event's own Effects in [Music per Situation](#music-per-situation). |
| Intensity Hold | 5 seconds | How long the game has to report an event at low intensity before Event turns low, from 0 to 30 seconds. An event turns high again at once. The game can flip between high and low within seconds, so a hold keeps the music from switching back and forth. Mortis Trials waves follow it too, for their `high_intensity` and `low_intensity` folders. Set it to 0 to follow every flip. |
| Intensity Fade | 0.5 seconds | How long the song playing takes to move from one intensity's effects to the other's, from 0 to 10 seconds. The effects crossfade, and the speed glides like a tape speeding up or slowing down. Between no effects and a profile, the effects switch at once if your audio output runs faster than 48,000 Hz. Set it to 0 to switch at once. |
| Event Hordes Keep Event | Off | Keeps Event playing after the game stops reporting an event, while the event's hordes within Event Horde Distance are still after your team. Event Music Hold starts once none are left within it. Some events are several objectives in a row, such as Warren 6-19's gauntlet. Off follows the game, which stops reporting an event between its objectives when it has several in a row. |
| Counts For | Your Team | Whose fight with an event's hordes keeps Event playing. It shows while Event Hordes Keep Event is on. Your Team counts the enemies of the event's hordes within Event Horde Distance that are after any of you. Only You counts only those that are after you, so a teammate's fight with them leaves your music as it is. |
| Event Horde Distance | 30 m | How close enemies of the event's hordes after your team have to be to keep Event playing, from 10 m to 60 m. It shows while Event Hordes Keep Event is on. |
| Event Music Hold | 8 seconds | How long Event keeps playing after the game stops reporting an event, from 0 to 30 seconds. Some events drop that signal for a few seconds between their stages, so a hold keeps the event's song from starting over at every stage. Set it to 0 to follow the game exactly. |

## Debug

| Setting | Default | What it does |
|---|---|---|
| Detailed Logging | Off | Writes much more to `diagnostic.log`. Turn it on only while tracking down a problem, since the extra lines add up quickly. [Detailed Logging](#detailed-logging) below says what they show. |
| Debug Overlay | Off | Shows, in the top left corner of the screen, which situation the mod sees, the song playing, and how loud it plays. It shows on every screen, loading screens and the preparation screen included. It is useful for checking which music a moment counts as. |
| Show Situation | On | Shows the debug overlay's rows about the situation, shown while the overlay is on. |
| Show Song | On | Shows the debug overlay's rows about the song playing, shown while the overlay is on. |
| Show Mission | Off | Shows the debug overlay's rows about the mission, shown while the overlay is on. Turning the overlay off and on again, with its key too, keeps the sections you chose. |
| Overlay Size | 100% | How big the debug overlay is, from 50% to 200% on top of the game's HUD Scale setting, shown while the overlay is on. It grows and shrinks away from the corner. |
| Backdrop Opacity | 70% | How dark the backdrop behind the debug overlay is, from 0% to 100%, shown while the overlay is on. The text always stays fully visible, and 0% leaves out the backdrop. |
| Toggle Debug Overlay | Unbound | Shows or hides the debug overlay, the same as turning Debug Overlay on or off, so the overlay can be checked in a mission without opening the mod options. The mod options keep the new choice. |

The debug overlay keeps one width, and a name too long for its row is cut short with `...`. Its rows come in three sections, which Show Situation, Show Song, and Show Mission each show or hide. A line sets apart each section shown from the one above it. The song's progress bar and its Level row show only while one of your songs plays. Every other row of a section shown always shows, and while it does not apply, it is greyed out and says `none`, or in the Mission table shows a dash in each cell.

![The debug overlay at the Barber-Chirurgeon: Menu with a green Custom tag, the menu/vendor_menu folder, Looks for with vendor_menu bright and barber_vendor_background_view and hub dimmed, Underneath naming Hub with a green Custom tag, and a greyed-out Waiting row. Below a line come the song with its bar and time, the Level meter with Lowered unlit, Loudness lit, and -7.3 dB, Fade in and Fade out during a crossfade, with the name of the outgoing song, and Measuring at 19 / 54.](images/debug-overlay.png)

### Situation

* **The situation,** by its name in the mod options, with a tag for what plays there. The tag is green for Custom, gold for Vanilla, and red for Silence. When the game's music plays for a reason, the tag says so, for example `Vanilla, no songs` or `Vanilla, its songs would not play`. It also names a skipped situation that is going on, such as `Custom, boss skipped`. While no situation applies, it names the reason instead. Unknown Music State means the game reports a music state the mod does not know, and No situation covers everything else.
* **Folder,** the folder that plays.
* **Looks for,** the [override folder](override-folders.md) names the moment looks for, best first. The names of the folder that plays are bright, names with a folder of songs are plain, and names with no folder are dimmed. They wrap onto a second and third line when they do not fit on one.
* **Underneath,** the situation under the menu while Menu plays, with a tag for what that situation is set to.
* **Waiting,** a bar and the seconds left of a hold, such as `combat hold 5.2s`, or of the short wait before the next situation's music starts, such as `explore in 0.4s`. With Let Songs Finish on, it also names the situation that waits for the song to end, such as `explore after this song`, and the bar shows how much of the song is left. While none of them counts down, it is greyed out and says `none`.

### Song

* **The song,** with a bar that shows how far it has played, and its time and length. While no song of yours plays, this line says what plays instead.
* **Level,** a meter that moves with the music as you hear it, so it also follows the volume sliders, fades, and Lowered Volume. Beside it, the Lowered marker lights up blue while the music is lowered, and says why: Menu, Dialogue, or Voice for voice chat. With more than one at a time, it shows the first of them in that order. It keeps the reason while the music fades back up. The Loudness marker lights up gold while Even Out Loudness is on. With Even Out Loudness on, the song's level shows after them, such as `-6.1 dB`. A song not yet measured when it started shows `not measured` there instead. The row only shows while one of your songs plays.
* **Fade in** and **Fade out,** a bar and the level of each fade under way, with its seconds left. Fade in is the song playing now as it comes in, and Fade out names the song going out, with how many more fade out with it, such as `(+2 more)` after quick key presses. Both rows always show, and while nothing fades they are greyed out and say `none`. A crossfade fills both, a song's own end fade and a pause fill only Fade out, and a song starting from silence fills only Fade in. They follow whichever fade applies: Fade Length, Key Fade Length, or the short fade of a stop.
* **Measuring,** a bar and the count of songs Even Out Loudness has measured, such as `12 / 40`. While no songs are left to measure, it is greyed out and says `all measured`, or `off` while Even Out Loudness is off. It counts only the songs that need measuring, not those measured before.

### Mission

The Mission section is a table of the enemies after your team. Its columns are Enemies, how many there are, Nearest, the nearest one's distance, After you, how many of them are after you, and Horn. The numbers align right and the horn aligns left. An empty cell shows a dim `–`, and a row with nothing after your team has its label greyed out.

* **Within 30 m,** named after your Combat Distance, the enemies within it that Combat counts.
* **Horde,** **Event horde,** **Patrol,** and **Hound pack,** each kind of group of enemies after your team. Event horde is the hordes an event sends. The mod tells the kinds apart by the sound the game starts for each group.
* **Horn,** in the Horde and Event horde rows, the horn of the horde under way and how long ago it sounded, such as `warning, 3s ago`. The game sends a warning a few seconds before an ambush or a horde from far away spawns, and an arrival as it spawns. A horde that an event sends has a horn of its own, which shows as `event`. A horde's horn clears once the last of that horde's enemies is gone, and the horn of an event's horde once the event ends. Before a horde spawns, its row shows only its horn.

### Detailed Logging

The important events are always logged, which is enough for most bug reports. With Detailed Logging on, the log also shows:

* Every change in the music states that the mod follows.
* Each time the mod silences the game's music.
* The game's sound events.
* The fights and hordes near you.
* The dialogue, and when another player speaks in voice chat.
* When you spectate, and whom the camera shows.
* When each boss appears, picks or loses a target, and is gone.

[wwise-events.md](wwise-events.md) explains these lines.
