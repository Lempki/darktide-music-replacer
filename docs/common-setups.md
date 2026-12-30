# Common setups

What to change to get the music you want. Your songs already play without any of this, once they are in their folders.

* [Your songs](#your-songs) covers their volume and sound, skipping one, and sharing them.
* [The game's music, or none](#the-games-music-or-none) keeps your songs out of a situation, a mission, or a boss fight.
* [Combat and bosses](#combat-and-bosses) sets when their music starts.
* [Menus and cutscenes](#menus-and-cutscenes) brings your songs there too.
* [One boss, mission, or live event](#one-boss-mission-or-live-event) gives each one music of its own, with [override folders](override-folders.md).
* [Trying out and finding out](#trying-out-and-finding-out) helps you check what plays, and why.

The settings named here are in the mod options, under Music Replacer, and [Settings](settings.md) explains each of them.

## Your songs

| I want to… | Do this |
|---|---|
| …see which song is playing. | It shows by default: each new song's name appears for a few seconds in the bottom left corner. The On-Screen Messages group in the mod options turns it off, and its Look setting, set to Custom, changes its size, colors, and position. |
| …skip a song, or never hear it again. | Bind Next Song or Remove from Rotation under Playback Controls in the mod options. |
| …make my songs louder or quieter. | Change Custom Music Volume in the Volume group, or bind Lower Volume and Raise Volume under Playback Controls to change it in game. |
| …make one situation louder or quieter. | Pick it under Music per Situation and change its Volume. |
| …hear one situation with reverb, as if it played in a large hall. | Pick it under Music per Situation and set its Effects to Profile 1, which starts as a hall. |
| …hear all my music with reverb. | Show Global under Profile in the Effects group and turn on its Use Reverb. [Effects](settings.md#effects) explains the settings that shape the sound. |
| …hear one song through a whole mission without it starting over. | Put a copy of that one file, and nothing else, into each folder you want it in, such as `explore`, `combat`, `horde`, `boss`, `event`, and `last_stand`. Leave none of these out, since a new horde, boss fight, event, or last stand [starts the song over](settings.md#one-song-in-several-situations) when other music played right before it. |
| …share my song setup with a friend. | Zip your `audio` folder, as [Share your setup](../README.md#share-your-setup) explains. Its settings travel with it, in `settings.txt`. |

## The game's music, or none

| I want to… | Do this |
|---|---|
| …keep the game's music in one situation. | Leave its folder empty, or set it to Vanilla under Music per Situation in the mod options. |
| …hear the game's music now and then among my songs. | Put an empty file named `vanilla` into the folder, a [Vanilla marker](situations.md#the-vanilla-marker). |
| …keep the game's music for one mission or one boss, and my songs everywhere else. | Make the override folder for that mission or boss, such as `event\spillway\`, and put only an empty file named `vanilla` into it. |
| …have no music at all in one situation. | Set it to Silence under Music per Situation. |
| …have no music for one mission or one boss, and my songs everywhere else. | Make the override folder for that mission or boss, such as `boss\chaos_spawn\`, and put only an empty file named `silence` into it, a [Silence marker](situations.md#the-silence-marker). |

## Combat and bosses

| I want to… | Do this |
|---|---|
| …hear combat music in more fights, or only in bigger ones. | Change Combat Enemies or Combat Distance in the Combat Music group, 3 enemies within 30 m by default. |
| …keep my `explore` music playing through fights. | Set Combat to Skip under Music per Situation. Hordes, bosses, and events still play their own music, unless you set those to Skip too. |
| …hear boss music only once the fight starts. | Set Boss Near to Skip under Music per Situation. Your `boss` songs then start with the boss's HP bar. |
| …hear boss music sooner or later as a boss comes near. | Change Boss Distance in the Boss Music group, 80 m by default. |
| …hear no boss music, only what plays around it. | Set Boss and Boss Near to Skip under Music per Situation. Skip works for the other mission situations too, as [Choosing what plays](situations.md#choosing-what-plays) lists. |

## Menus and cutscenes

| I want to… | Do this |
|---|---|
| …hear my own music in menus. | Put songs into `menu`, which plays in every menu without a folder of its own. |
| …hear my own music at the vendors, or at one of them. | Put songs into `menu\vendor_menu\` for every vendor, or into a folder such as `menu\crafting_view\` for the Shrine of the Omnissiah alone. [Menus](override-folders.md#menus) lists the names. |
| …hear my own music in cutscenes. | Put songs into `cutscene` and set Cutscene to Custom under Music per Situation, since cutscenes keep the game's music by default. |

## One boss, mission, or live event

| I want to… | Do this |
|---|---|
| …give one kind of boss its own music. | Make a folder named after the boss inside `boss`, such as `boss\chaos_spawn\`. [Override folders](override-folders.md#folder-names) lists every name. |
| …give one mission its own music. | Make a folder named after the mission's code inside the folders you want, such as `explore\spillway\` and `combat\spillway\`. [Override folders](override-folders.md#missions) lists every mission's code. |
| …give one Operation its own music. | Make `event\op_train\` for Rolling Steel or `event\op_no_mans_land\` for No Man's Land, since Operations play `event` all the way through. |
| …give one live event its own music. | Make a folder named after the event inside the folders you want, such as `explore\rotten_armor\` for Rotten Armour. [Live events](override-folders.md#live-events) lists the names. |
| …give one boss its own music in one mode, or one mission its own music under one circumstance. | Join the names with `+`, such as `boss\chaos_spawn+havoc\` or `explore\spillway+darkness_01\`. [Combining names](override-folders.md#combining-names) explains how. |

## Trying out and finding out

| I want to… | Do this |
|---|---|
| …find out which folder plays right now. | Turn on Debug Overlay in the mod options, or bind Toggle Debug Overlay to show it with a key. It shows the folder that plays, and the override names the moment looks for. |
| …try out my songs without starting a mission. | Under Music per Situation, set Meat Grinder Music to One Situation and pick the situation in Meat Grinder Situation. |
| …find out why my songs do not play. | [Troubleshooting](troubleshooting.md) lists the common causes and their fixes. |
