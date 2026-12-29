# Debug overlay

The debug overlay shows, in the top left corner of the screen, which situation the mod sees, the song playing, and how loud it plays. It is useful for checking which music a moment counts as.

Turn on Debug Overlay in the Debug group of the mod options, or bind a key to Toggle Debug Overlay there, which shows and hides it in a mission too. While the mod is turned off, the overlay is hidden. The other settings in [Debug](settings.md#debug) change its size and backdrop.

![The debug overlay at the Barber-Chirurgeon: Menu with a green Custom tag, the menu/vendor_menu folder, Looks for with vendor_menu bright and barber_vendor_background_view and hub dimmed, Underneath naming Hub with a green Custom tag, and a greyed-out Waiting row. Below a line come the song with its bar and time, the Level meter with Lowered unlit, Loudness lit, and -7.3 dB, Fade in and Fade out during a crossfade, with the name of the outgoing song, and Measuring at 19 / 54.](images/debug-overlay.png)

Its rows come in three sections, each with a setting that shows or hides it:

| Section | Setting | What it tells you |
|---|---|---|
| [Situation](#situation) | Show Situation | Which situation and folder play, and what the music waits for. |
| [Song](#song) | Show Song | Which song plays, how loud it is, and how it fades. |
| [Mission](#mission) | Show Mission, off by default | Which enemies are after your team. |

Good to know about the rows:

* A row that does not apply right now is greyed out, and says `none` or shows dashes.
* Only the song's progress bar and its Level row go away, while none of your songs plays.
* The overlay keeps one width, so a name too long for its row is cut short with `...`.

## Situation

| Row | What it shows |
|---|---|
| The situation | Its name in the mod options, with a [tag](#the-tag) for what plays there. |
| Folder | The folder that plays. |
| [Looks for](#looks-for) | The override folder names that the moment looks for, best first. |
| Underneath | The situation under the menu while Menu plays, with a tag for what that situation is set to. |
| [Waiting](#waiting) | What the music waits for before it changes. |

While no situation applies, the first row names the reason instead. `Unknown Music State` means the game reports a music state the mod does not know, and `No situation` covers everything else.

### The tag

The tag is green for Custom, gold for Vanilla, and red for Silence. It also gives the reason when there is one:

| Tag | What it means |
|---|---|
| `Custom` | Your songs play. |
| `Custom, paused` | You paused the music with the Pause / Resume key. `Vanilla, paused` and `Silence, paused` show it in a situation set to those. |
| `Vanilla` | The situation is set to Vanilla, or no situation applies. |
| `Vanilla, marker` | The folder's [Vanilla marker](situations.md#the-vanilla-marker) is the pick. |
| `Vanilla, no songs` | The mod found no playable file in the folder. |
| `Vanilla, its songs would not play` | None of the folder's songs played, or three in a row ended right after they started. |
| `Vanilla, no audio output` | Windows audio is not available, or the mod gave up on it after repeated failures. |
| `Vanilla, cannot be silenced` | A game update has removed what the mod silences the game's music with. |
| `Silence` | The situation is set to Silence. |
| `Silence, marker` | The folder's [Silence marker](situations.md#the-silence-marker) is the pick. |

The tag also names a skipped situation that is going on, such as `Custom, boss skipped`.

### Looks for

The row lists the names that an [override folder](override-folders.md) can have right now. The color of a name shows whether it has a folder:

| Name | What it means |
|---|---|
| Bright | It is a name of the folder that plays. |
| Plain | It has a folder with songs. |
| Red | It has a folder with files, but none of them can play. [This section](troubleshooting.md#a-notice-says-skipped-1-file-or-a-song-never-plays) says why. |
| Dimmed | It has no folder with songs. |

### Waiting

A bar shows how much of the wait is left, and the text says what the music waits for:

| Example | What the music waits for |
|---|---|
| `combat hold 5.2s` | The end of a hold, here Combat Music Hold with 5.2 seconds left. |
| `explore in 0.4s` | The short wait before the next situation's music starts, here Explore's. |
| `explore after this song` | The end of the song, before Explore takes over, with [Let Songs Finish](settings.md#let-songs-finish) on. |

While the music waits for a song to end, the bar shows how much of the song is left.

## Song

| Row | What it shows |
|---|---|
| The song | Its name, or what plays instead while no song of yours does. |
| The progress bar | How far the song has played, with its time and length, such as `1:23 / 4:25`. A `~` in front of the length means that it is Windows' estimate, until the mod has counted the real one. |
| [Level](#level) | How loud the music is as you hear it. |
| [Fade in and Fade out](#fade-in-and-fade-out) | The level of each fade under way, with a bar and its seconds left. |
| Measuring | How many songs Even Out Loudness has measured, with a bar and a count such as `12 / 40`. |

Measuring counts only the songs that need measuring, not those measured before. With no songs left to measure, it is greyed out and says `all measured`, or `off` while Even Out Loudness is off.

### Level

The meter moves with the music as you hear it, so it also follows the volume sliders, fades, and Lowered Volume. These show beside it:

| Beside the meter | What it means |
|---|---|
| Lowered | It lights up blue while the music is lowered, and says why: Menu, Dialogue, or Voice for voice chat. |
| Loudness | It lights up gold while Even Out Loudness is on. |
| A level, such as `-6.1 dB` | The song's level, while Even Out Loudness is on. |
| `not measured` | It stands in for the level of a song that was not yet measured when it started. |

When more than one thing lowers the music, the marker shows the first of them in the order Menu, Dialogue, Voice. It keeps the reason while the music fades back up.

### Fade in and Fade out

Fade in is the song playing now as it comes in. Fade out names the song going out, and how many more fade out with it, such as `(+2 more)` after quick key presses.

| What happens | Rows that fill |
|---|---|
| The music crossfades. | Both. |
| A song starts from silence. | Fade in. |
| A song fades out at its own end, or you pause it. | Fade out. |

The rows follow whichever fade applies: [Fade Length](settings.md#fade-length), [Key Fade Length](settings.md#key-fade-length), or the short fade of a stop.

## Mission

The section is a table of the enemies after your team, with these rows:

| Row | Which enemies it counts |
|---|---|
| Within 30 m | The ones within your Combat Distance that Combat counts. |
| Horde | The ones in a horde. |
| Event horde | The ones in a horde that an event sends. |
| Patrol | The ones in a patrol. |
| Hound pack | The ones in a pack of Hounds. |

The first row is named after your Combat Distance, 30 m by default. The mod tells the other four apart by the sound the game starts for each group.

The Enemies column shows how many there are, Nearest how far away the nearest one is, and After you how many of them are after you. [Horn](#horn) shows the horn of the horde under way.

An empty cell shows a dim `–`, and a row with nothing after your team has its label greyed out.

### Horn

The Horde and Event horde rows show the horn and how long ago the game sent it, such as `warning, 3s ago`:

| Horn | Row | When the game sends it |
|---|---|---|
| `warning` | Horde | A few seconds before an ambush or a horde from far away spawns. |
| `arrival` | Horde | As that horde spawns. |
| `event` | Event horde | For a horde that an event sends. |

Before a horde spawns, its row shows only its horn. A horde's horn clears once the last of that horde's enemies is gone, and the horn of an event's horde once the event ends.
