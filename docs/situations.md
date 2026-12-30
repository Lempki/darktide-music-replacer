# Situations

A situation is a moment the mod tells apart, such as Explore, Boss, or Menu. Each one has a folder in `audio`, and this page says when it plays and what you can set it to play.

* [When each folder plays](#when-each-folder-plays) lists every folder.
* [Which situation is more urgent](#which-situation-is-more-urgent) says which one plays when several go on at once.
* [More about the situations](#more-about-the-situations) covers menus, bosses, and cutscenes.
* [While you are dead](#while-you-are-dead) says whom the music follows then, and when Spectating plays.
* [Operations, Mortis Trials, and Expeditions](#operations-mortis-trials-and-expeditions) says which folders those play.
* [When the music switches](#when-the-music-switches) says how long a switch takes.
* [Choosing what plays](#choosing-what-plays) covers Custom, Vanilla, Silence, and Skip, and the [Vanilla](#the-vanilla-marker) and [Silence](#the-silence-marker) markers.
* [Meat Grinder](#meat-grinder) covers trying out your songs there.

## When each folder plays

Each folder plays in one situation. The folders most people fill first are in bold.

| Folder | When it plays |
|---|---|
| `title_screen` | On the title screen, before character select. |
| `character_select` | On the character select screen, also while you create a character, and while you pick a mission or wait for one from there, as some mods allow. |
| **`hub`** | In the Mourningstar. |
| `mission_preparation` | On the mission preparation screen of every game mode, where the party gathers before a mission and can still change loadouts. |
| `mission_briefing` | In the briefing after the preparation screen (or when you join a mission in progress). |
| `mission_intro` | In the cutscene that opens a mission, before you can move. With your songs or Silence there, the game's intro stinger is stopped as it starts. |
| **`explore`** | In a mission while nothing threatens you. |
| **`combat`** | In a mission while enemies near you are after your team, outside a horde or a boss fight. [Combat Music](settings.md#combat-music) sets whose fight counts, how many enemies and how near, and whether hits, dodges, suppression, or being held start it too. |
| **`horde`** | During a horde, outside a boss fight. [Horde Detection](settings.md#horde-detection) can make it follow the horde's enemies near you instead of the game. |
| `boss_near` | While a boss is near you, before its fight starts. [Boss Distance](settings.md#boss-music) sets how near, 80 m by default. With this folder empty, your `boss` songs start here and play on into the fight. |
| **`boss`** | In a boss fight, from the moment the boss's HP bar shows until the game reports the boss gone. Captains, daemonhosts, and weakened monstrosities count only with their [settings](settings.md#boss-music) on. |
| `event` | While the game reports a mission event, such as a holdout, a hacking event, an escape, or a scripted boss fight like those in Spillway. [Event Music](settings.md#event-music) sets which kinds of events play it. |
| `last_stand` | While only one character of the team is left alive, and every other player and bot is dead or waits to be rescued. |
| `spectating` | While you spectate after you die, also while you wait to be rescued. Spectating is set to Skip by default, so the music follows the character the camera shows, a teammate or you. |
| `victory`, `defeat` | From the moment a mission is won (`victory`) or lost (`defeat`) until the loading screen or a cutscene. It covers the closing shot of the mission and the score screen after it. |
| `mortis_trials_wave` | In Mortis Trials, during a wave or an objective round, through to the final win. |
| `mortis_trials_break` | In Mortis Trials, between waves. |
| `expedition_combat` | During a fight in an Expedition. Expeditions play this folder in place of `combat` and `horde`. |
| `expedition_safe_room` | In an Expedition's safe room. |
| `expedition_extraction` | While an Expedition's extraction runs, until the mission is won or lost. |
| `meat_grinder` | In the Meat Grinder training area, with Meat Grinder Folder chosen, as [its section](#meat-grinder) explains. |
| `loading` | On every loading screen, wherever it leads: after starting the game, into a mission and out of one, and on the way to the Meat Grinder. |
| `menu` | While a menu or a vendor is open, such as the Esc Menu, the Operative Menu, the Shrine of the Omnissiah, or the Barber-Chirurgeon. [Menus](override-folders.md#menus) lists them all. |
| `cutscene` | In a cutscene, such as a story mission's cutscene or a scene in the Mourningstar, like those on the Path of Trust. Cutscene is set to Vanilla by default, so set it to Custom to hear your songs. |

## Which situation is more urgent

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

## More about the situations

* With `menu` and its override folders empty, the situation underneath plays on, lowered as [Lower for Menus](settings.md#lower-for-menus) sets.
* With Resume Songs on, the song of the situation under a menu continues where it stopped once the menu closes.
* With `boss_near` empty, or with songs that would not play while Boss has some that do, Boss Near plays Boss's songs. It then also does what Boss is set to, such as Skip or Silence.
* A Chaos Spawn, a Beast of Nurgle, or a Plague Ogryn shows its HP bar once it is first hurt, and an Ogryn Houndmaster once it notices you.
* The fight with Rodin Karnak in Spillway plays `event`, and neither Boss Near nor Boss, since the game reports no boss while he is alive.
* For Cutscene, Custom and Silence stop only the cutscene's music, and its voices and sounds stay. The mission's intro, victory, and defeat have situations of their own.

## While you are dead

While you are dead or waiting to be rescued, the music follows the character the camera shows:

| When | Whom the camera shows |
|---|---|
| After you die | Your body, until the game removes it, and then a teammate. |
| Once you are back and wait for a rescue | You, until you switch to a teammate. |

While it shows a teammate, every distance in the mod options is measured from that teammate, and Only You counts the enemies after them.

This is the music while Spectating is set to Skip, its default. With any other choice, Spectating plays from the moment the camera leaves your body until you control your character again. Then the mission's music takes over at once, even with Let Songs Finish on.

## Operations, Mortis Trials, and Expeditions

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

## When the music switches

The music switches about half a second after the situation changes, so a moment that flickers does not restart the song. Around a loading screen, it waits 3 seconds instead:

* Into a loading screen, other than the briefing after the preparation screen.
* Into the first situation after a loading screen, other than the hub, the preparation screen, and the mission's intro.

When your songs or Silence are about to play, the mod silences the game's music for the new situation through that wait too, unless the folder holds a [Vanilla marker](#the-vanilla-marker). So with Hub set to Vanilla, a loading screen with your songs starts with up to 3 seconds without music.

Combat Music Hold, Horde Music Hold, and Event Music Hold keep combat, horde, and event music going for a few seconds, so a short lull does not switch the music at once.

## Choosing what plays

In the mod options, open Music per Situation, pick a situation in the Situation dropdown, and choose what its Music setting plays:

| Choice | What plays |
|---|---|
| Custom | Your songs from the situation's folder. With an empty folder, the game's music plays, and for Menu the situation underneath plays on. |
| Vanilla | Always the game's music, even with songs in the folder, so you can turn one situation off without moving files. |
| Silence | Nothing. The game's music is silenced too. |
| Skip | The next less urgent situation, as if this one were not going on, such as Explore through fights with Combat skipped. |

* Custom is the default for every situation but Cutscene, which is set to Vanilla, and Spectating, which is set to Skip.
* A changed choice applies at once, even to the situation that is playing.
* Only the mission situations that are more urgent than another offer Skip: Combat, Horde, Boss Near, Boss, Event, Last Stand, Spectating, Mortis Trials Wave, Expedition Combat, and Expedition Extraction.
* While your songs or silence play in place of a skipped situation, its own game music stays silenced. When the situation that plays instead is set to Vanilla, the game's music plays as the game picks it.
* The Meat Grinder is not in the dropdown, since it has [a setting of its own](#meat-grinder).

Each situation also has its own volume, shuffle, fade length, and more, which [Music per Situation](settings.md#music-per-situation) explains.

### The Vanilla marker

A Vanilla marker is an empty file named `vanilla` in a folder. A new text document named `vanilla` works too, which Windows saves as `vanilla.txt`. It puts the game's music into that folder:

* Among songs, the game's music is one more pick in the folder's rotation. Once it is picked, it plays until the situation changes, and the message says `Now playing: the game's music`.
* Alone in a folder, it keeps the game's music there. In an override folder, that keeps the game's music for one moment while the rest of the situation plays your songs. For example, `event\spillway\vanilla` keeps the game's music during Spillway's events, while other missions' events play your `event` songs.

While the game's music plays as the pick among songs, the playback keys do this:

* **Next Song** moves on to a song.
* **Previous Song** goes back to the song before the pick at any time, since the pick has no start to go back to. With no song before it, such as when the marker is the situation's first pick and Shuffle is on, it says `The game's music is playing` and does nothing else.
* **Remove from Rotation** takes the marker out of the folder's rotation.
* **Restart Song** says `The game's music is playing` and does nothing else, since the game's music is not the mod's to start over.
* **Pause / Resume** pauses the game's music, and the next press continues it where it stopped.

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
