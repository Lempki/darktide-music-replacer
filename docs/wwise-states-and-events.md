# Wwise states and events

This page explains how Darktide's music reaches the player through Wwise, how Music Replacer follows, silences, and lowers it, and how to find out where a sound comes from. It describes Darktide 1.14.3, and is a reference for reading `diagnostic.log`.

In the log, each [situation](situations.md) is a context, named after its audio folder, such as `explore` or `mission_briefing`.

* [Tracing a sound](#tracing-a-sound) finds out where a sound you hear comes from.
* [Where the game's music comes from](#where-the-games-music-comes-from) names its two sources.
* [The game's state groups](#the-games-state-groups) lists every value of each group, and when the game sets it.
* [The game's music events](#the-games-music-events) lists the events that start music.
* [How the mod resolves the states](#how-the-mod-resolves-the-states) says which situation plays for which value.
* [How the mod silences the game's music](#how-the-mod-silences-the-games-music) says what is silenced, and when.
* [How the mod sets its volume](#how-the-mod-sets-its-volume) explains Vanilla Music Volume.
* [Log lines](#log-lines) explains the lines of `diagnostic.log` about all of these.

Which mission or game mode is running is covered in [missions-and-modes.md](missions-and-modes.md).

## Tracing a sound

1. Turn on Detailed Logging in the Debug group of the mod options, and play until you hear the sound.
2. Read `diagnostic.log` around that moment. The `[context]` and `[playback]` lines, under [States and silencing](#states-and-silencing), show which music the mod chose and why.
3. Look for `[probe] music event:` lines first, then for `[probe] new event:` lines from shortly before the sound. [Sound events](#sound-events) lists the events that are left out.
4. If no probe line fits, look for a `[raw] music_*` change at that moment, since the game's music also follows its [state groups](#the-games-state-groups).
5. If the game's music plays under a custom song, check for the matching `[suppress]` line from [States and silencing](#states-and-silencing). Its absence, or a `restoring` line, explains why the game's music came back.

A sound that turns out to be the game's music, but that the mod does not silence, is worth a bug report with the log attached.

## Where the game's music comes from

The game's music has two sources, and the mod handles each differently: the [state groups](#the-games-state-groups), and the [events](#the-games-music-events) that start a sound.

## The game's state groups

The game sets Wwise state groups all the time, and Wwise picks the music from them. Every change of a group that the mod follows shows up in the log as a `[raw]` line, as [States and silencing](#states-and-silencing) explains.

Four groups matter most for music: `music_game_state`, `music_zone`, `music_combat`, and `music_objective`. Wwise reports "no value" as the word `None`.

The tables below list every value of each group:

* The game has its own list of values, in `scripts/settings/wwise_game_sync/wwise_game_sync_settings.lua`.
* An asterisk (\*) after a value, or after a range of values, means that the game sets it but leaves it out of that list.
* Where the list has values that the game's Lua code never sets, the last row of the table names them.

### `music_game_state`

Where the player is.

| Value | When the game sets it |
|---|---|
| `title` | The title screen. |
| `main_menu` | Character select. |
| `character_creation` | Character creation, which is a step inside character select. |
| `loading` | A loading screen, and the first moments in a level, until you have joined it and its cutscenes are loaded. |
| `mission` | The hub and missions, while none of the other values applies, and Spillway's wizard intro. |
| `mission_board` | The Mission Terminal and the Expeditions Menu. |
| `mission_ready` | Matchmaking, from choosing a mission until it starts. It replaces every other value. |
| `loadout` | The mission preparation screen, and the reward screen at Dukane's Havoc Terminal. |
| `mission_briefing` | The mission briefing. |
| `mission_intro` | The cutscene that opens a mission, and the prologue's opening cutscene. |
| `cinematic` | A story cutscene, or a cutscene video such as a debriefing. |
| `cinematic_pot`\* | The hub's own cutscenes, such as Path of Trust, and some cutscene videos, such as those on first visits in the Mourningstar. |
| `victory`, `defeat` | The end of a mission, with its closing cutscene. |
| `game_score_win`, `game_score_lose` | The score screen. |
| `game_score` | Never on its own. The game starts from it on the score screen, and replaces it with `game_score_win`, `game_score_lose`, or `None` before Wwise gets it. |
| `credits` | The credits, which the Esc Menu opens. |
| `None` | A mission that ended as neither won nor lost, or a cutscene that names no music state. |
| `loadout_ready`, `mission_loading`, `game_start`, `mission_start`, `mission_outro` | Listed, but never set by the game's Lua code. |

Joining a mission in progress goes from `loading` to `mission_briefing` and then straight to `mission`, with no preparation screen and no intro. Matchmaking that finds a mission goes back to `mission` for about a second before the loading screen. After a mission, a story mission can go straight from `game_score_win` to `cinematic`.

### `music_zone`

The hub or the mission's area. [missions-and-modes.md](missions-and-modes.md#zones) names the areas, and the zone of each mission.

| Value | When the game sets it |
|---|---|
| `hub` | The hub, the prologue's version of it included. |
| `prologue` | The prologue. |
| `zone_1`, `zone_2`, `zone_3`, `zone_4`, `zone_5`, `zone_6`, `zone_8`\* | The areas of the ordinary missions. |
| `zone_2_depths`\* | Spillway. |
| `zone_twins`\* | The Orthus Offensive. |
| `operations`\* | No Man's Land. |
| `horde_mode`\* | Mortis Trials. |
| `expeditions`\* | Expeditions. |
| `shooting_range`\* | The Meat Grinder. The game sends it to Wwise past its own list of states, so the `[raw]` lines show `None` there. |
| `None` | Outside a level, and in Rolling Steel, Basic Training, and Advanced Training. |
| `zone_7` | Listed, but never set by the game's Lua code. |

The zone arrives before the music can start. The hub zone arrives about 10 seconds before the loading screen ends, and a mission zone partway through the briefing.

### `music_combat`

How the fight around you goes, as the game sees it.

| Value | When the game sets it |
|---|---|
| `normal` | An enemy attacks or targets you, however far away it is. It flips back to `None` every few seconds in a fight. |
| `horde_low` | A horde is within 80 m, and 5 to 9 enemies in the level are after the team. |
| `horde_high` | A horde is within 80 m, and 10 or more enemies in the level are after the team. |
| `boss` | A monstrosity that is not weakened has come within 80 m. |
| `None` | None of the above applies. With a horde within 80 m and fewer than 5 enemies after the team, the value is `None` even while they attack you. |

* Once the value is `boss`, the game keeps it, in place of the other values, for as long as more monstrosities than daemonhosts are alive, wherever they are.
* While Rodin Karnak in Spillway is alive, the game does not set `boss`.
* Only hordes of the game's types `ambush_horde` and `far_vector_horde` count for these values, so its trickle hordes do not.

In an Expedition, the group has values of its own while the Expedition's heat is on, and the ordinary values while it is off. The game lists them under the name `music_expedition_combat`. The fight levels follow how alert the enemy is, which is the stage of the heat, not how hard the fight is. A fight here means that 3 or more enemies are after the team and that an enemy attacks or targets you.

| Value | When the game sets it |
|---|---|
| `no_combat` | No fight goes on, and the heat is at any stage but `safe_room`, or a fight goes on at that stage. |
| `low_combat` | A fight goes on, and the heat is at its stage `none`. |
| `med_combat` | A fight goes on, and the heat is at its stage `undetected` or `alert`. |
| `high_combat` | A fight goes on, and the heat is at its stage `detected` or `max`. |
| `safe_room` | The heat is at its stage `safe_room`, and no fight goes on. |
| `extraction` | The extraction has started. It replaces the other Expedition values. |

The `expeditions_intensity` group always holds the same value as `music_combat`, in every mission and in Expeditions. The game's settings do not list the group. Unlike `music_combat`, it only shows up as a `[raw]` line when it moves to or from an Expedition value.

### `music_objective`

The last stand and the mission's events. Each objective of a mission can name a value. With several objectives active, the one with the highest priority counts. The missions are named by their codes, which [missions-and-modes.md](missions-and-modes.md#missions) lists with their in-game names.

| Value | When the game sets it |
|---|---|
| `last_man_standing` | One member of the team is left who is neither dead nor waiting to be rescued, in an ordinary mission or an Operation. It replaces the objectives' values. |
| `kill_event` | Killing a target, in `km_enforcer`, `km_heresy`, `km_station`, and `spillway`. |
| `kill_event_2`\* | The final fight with both Twins, in `km_enforcer_twins`. |
| `kill_event_3`\* | The end event of `spillway`. |
| `twins_event`\* | Each of the other fights with the Twins in `km_enforcer_twins`, and an ambush by one of them in another mission. |
| `fortification_event` | Events in `core_research`, `dm_forge`, `dm_stockpile`, `fm_armoury`, `fm_cargo`, `fm_resurgence`, `km_enforcer`, and `km_heresy`. |
| `hacking_event` | Events in `cm_habs`, `fm_cargo`, `hm_cartel`, `hm_complex`, `hm_strain`, `km_station`, `lm_cooling`, `lm_rails`, and `lm_scavenge`. |
| `scanning_event`\* | Events in `cm_archives`, `cm_habs`, and `hm_cartel`. |
| `collect_event` | Events in `dm_propaganda`, `dm_rise`, `lm_cooling`, `lm_rails`, and `lm_scavenge`. |
| `demolition_event` | Events in `dm_forge`, `dm_rise`, `dm_stockpile`, and `hm_strain`. |
| `gauntlet_event`\* | Events in `cm_archives`, `cm_raid`, and `fm_armoury`. |
| `escape_event` | The escape at the end of a mission or an Operation. |
| `end_event`\* | One objective in `lm_scavenge`. |
| `control_mission`\* | One objective in `km_heresy`, and three that every mission shares. |
| `progression_stage_1`\*, `progression_stage_2`\*, `progression_stage_4`\* | The stages of an event in `cm_raid`, `core_research`, and `dm_propaganda`. |
| `progression_stage_3`\* | The third stage in `cm_raid` and `dm_propaganda`. |
| `progression_stage_3b`\* | The third stage in `core_research`. |
| `progression2_stage_1` to `_4`\* | The stages of the end event in `km_heresy`. |
| `last_stand`\*, `purge_mission`\*, `kill_mission`\* | Objectives that every mission shares. No mission has an objective of its own with these values. |
| `prologue_explore`\*, `prologue_combat`, `prologue_end_event`\* | The parts of the prologue. |
| `operation_stage_1` to `_4`\* | The stages of Rolling Steel. |
| `operation_2_stage_1` to `_4`\* | The stages of No Man's Land. |
| `horde_mode_wave`\*, `horde_mode_objective`\*, `horde_mode_wave_last`\*, `horde_mode_win`\* | A wave, an objective round, the last wave, and the win in Mortis Trials. |
| `None` | None of the above applies. |
| `control_event` | Listed, but never set by the game's Lua code. |

The game keeps an objective's value for 2 seconds after the objective ends, unless another one takes over. Some events set the group to `None` for a few seconds between their stages.

### `options`

The kind of menu that is open. The game sets the group from the open views, its name for screens, each of which declares its kind of menu. The topmost view that declares one counts. A cutscene video is a view too, and sets the group to its cutscene state instead.

| Value | When the game sets it |
|---|---|
| `ingame_menu` | The Esc Menu and its settings, the Operative Menu, the weapon mastery screens, the Mission Terminal, the Social Menu, the Party Finder, the Expeditions Menu, and the score screen after a mission. |
| `vendor_menu` | The Shrine of the Omnissiah, the Armoury Exchange, Sire Melk's Requisitorium with its tab for live events, the Commissary, the Barber-Chirurgeon, the Shrine Penitentax, Dukane's Havoc Terminal, and the Psykhanium. |
| `appearance_menu` | The Barber-Chirurgeon's appearance editor. |
| `credit_store_menu` | The Commodore's Vestures. |
| `credits` | The credits. |
| `cinematic`\*, `cinematic_pot`\* | A cutscene video plays. The game sets `music_game_state` to the same value, or to `mission_ready` during matchmaking, and sets both groups back when the video ends. |
| `None` | None of the above applies. |
| `story_mission_menu` | Listed, but never set by the game's Lua code. |

### `circumstance`

The mission's condition, which the game calls a circumstance. The game lists only `None` for the group, under the name `music_circumstance`. [override-folders.md](override-folders.md#circumstances) covers the folders named after these values.

| Value | When the game sets it |
|---|---|
| `darkness_01`\* | Power Supply Interruption, and some Expedition conditions. |
| `hunting_grounds_01`\* | Hunting Grounds. |
| `ventilation_purge_01`\* | Ventilation Purge and Pox Gas. |
| `ember_01`\* | Inferno. |
| `nurgle_manifestation_01`\* | Heretical Disruption. |
| `assault_01`\* | Assault. |
| `dawn_01`\* | Two Expedition conditions, `exps_dawn` and `exps_dawn_au` in the game's code. |
| `more_hordes_01`\*, `more_monsters_01`\*, `more_specials_01`\*, `more_witches_01`\*, `noir_01`\* | The conditions that have the same names in the game's code. |
| `none`\* | The hub's conditions `hub_skulls` and `hub_anniversary`. It is in lower case, unlike `None`. |
| `None` | Any other condition, no condition, and outside a level. |

When Hunting Grounds comes together with Power Supply Interruption, Pox Gas, or Inferno, the game sets the other one's value. A live event's mission sets the value of the condition it comes with, such as `darkness_01` for Rotten Armour with Power Supply Interruption.

### `event_category`

Whether a mission event is a mid event or an end event, as its objective says. The game's settings do not list the group.

| Value | When the game sets it |
|---|---|
| `mid_event` | A mid event is active. |
| `end_event` | An end event is active. |
| `None` | No active objective belongs to either. |

### `event_intensity`

How intense a mission's objectives are. The game raises it as an objective moves on, and lowers it over time. [settings.md](settings.md#event-intensity) says which objectives start high and which start low.

| Value | When the game sets it |
|---|---|
| `high` | The intensity is above zero. |
| `low` | In a level, the rest of the time, also while no event runs. |
| `None` | Outside a level. |

### Groups the mod does not use

| Group | Values |
|---|---|
| `music_objective_progression` | How far the active mid or end event is: `one` below 33%, `two` below 66%, `three` below 100%, and `None` at 100%. |
| `minion_aggro_intensity` | How many enemies within 30 m are after the team: `None` for 4 or fewer, `low` for 5 to 7, `medium` for 8 to 15, and `high` for 16 or more. |
| `player_state` | What happens to the player, such as `knocked_down` or `netted`, or `None`. |
| `suppression_state` | How suppressed the player is: `low`, `high`, or `None`. |
| `music_character_create` | The class of the character in character creation and in the appearance editor, by the game's name for it, such as `veteran`. |

* `music_objective_progression` is `one` in a level while no event runs, and `None` outside a level. The `[raw]` lines show this group, and none of the others in this table.
* `player_state` can also be `catapulted`, `consumed`, `dead`, `hanging` from a ledge, `auspex_scanner` while scanning or in a minigame, `mutant_charged`, `pounced`, `vortex_grabbed`, `warp_grabbed`, `psyker_shield`\* inside a dome-shaped force field, or `last_wound`.
* `music_character_create` is `none` once the screen closes. The game's settings do not list the group.

## The game's music events

Wwise events start sounds. These play as part of the game's music or alongside it.

* `wwise/events/music/play_exploration_music` and `wwise/events/music/play_exploration_the_machine_spiri_1`, `_3`, and `_4` fire during hordes and around mission event sequences, such as holding a position or minigames.
* `wwise/events/cinematics/play_outro_win_generic_01` and `wwise/events/ui/play_ui_eor_start_stinger` fire during a mission's victory. Neither has "music" in its name.
* `wwise/events/cinematics/play_mission_intro_stinger_generic` fires at the start of a mission's intro, together with the `mission_intro` game state.
* Events under `wwise/events/cinematics/` whose name starts with `play_` and has `music` in it, such as `play_cs01_cs02_music_combat` or `play_cs03_music_116bpm`, start a cutscene's music. Their stop events, such as `stop_cs07_music`, are left alone.

## How the mod resolves the states

### Game states

What each `music_game_state` value plays, by the dropdowns in Music per Situation:

| `music_game_state` | What plays |
|---|---|
| `title` | The Title Screen music. |
| `main_menu`, `character_creation` | The Character Select music. |
| `mission`, `mission_board`, `mission_ready` | The situations of the hub and of missions, picked by the other groups. |
| `loadout`, `loadout_ready` | The Mission Preparation music, but the Hub music in the hub. |
| `mission_briefing` | The Mission Briefing music. |
| `loading`, `mission_loading` | The Loading music, wherever the loading screen leads. |
| `mission_intro` | The Mission Intro music. |
| `victory`, `game_score_win` | The Victory music, until the loading screen or a cutscene. |
| `defeat`, `game_score_lose` | The Defeat music, until the loading screen or a cutscene. |
| `cinematic`, `cinematic_pot` | The Cutscene music. |
| `credits`, `game_start`, `mission_start`, `mission_outro`, `game_score` | The game's music, unless Menu takes over, since none of them has a situation of its own. |

* The situations of missions play only in `mission`, `mission_board`, and `mission_ready`. With no level loaded, `mission_board` and `mission_ready` play the Character Select music.
* The game reports `loadout` in the hub on Havoc's reward screen, which is no preparation screen. The mod tells it apart by the `hub` zone, and the Hub music plays on.
* The Cutscene music is the game's music unless Cutscene is set to Custom or Silence. The cutscenes that report another state play the situation of that state.

### Combat, hordes, and bosses

Combat and Horde do not simply follow `music_combat`:

* Combat follows the enemies near you, as [Combat Music](settings.md#combat-music) describes.
* Horde follows `horde_high` and `horde_low`, and the [Horde Music Hold](settings.md#horde-music-hold) bridges the moments the game reports no horde. With [Horde Detection](settings.md#horde-detection) set to Enemies Near, it follows the enemies of the hordes near you instead.
* While the value is `boss`, the mod asks the game's own combat check again without its boss check, and hordes follow that answer.

Boss Near and Boss follow the bosses themselves:

* Boss Near follows the distance of every enemy that the game tags as a monstrosity, captain, daemonhost, or lord.
* Boss follows each boss's encounter window, which the game opens as the boss's HP bar shows, and closes once the boss has died or despawned.

The game reports no boss while an enemy it tags as a lord is alive, such as Rodin Karnak in Spillway, so the mod counts a lord for neither Boss Near nor Boss. [Which bosses count](settings.md#which-bosses-count) explains the settings for captains, daemonhosts, and weakened monstrosities.

### Expeditions

| `music_combat` | What it resolves to |
|---|---|
| `low_combat`, `med_combat`, `high_combat` | `expedition_combat` |
| `safe_room` | `expedition_safe_room` |
| `extraction` | `expedition_extraction` |
| `no_combat` | `explore` |

The [Combat Music Hold](settings.md#combat-music-hold) covers `expedition_combat` too. Boss Near and Boss never play in an Expedition.

### Events and the last stand

The groups about the mission and its events do this:

* `music_objective` carries the last stand and the events. The [Event Music Hold](settings.md#event-music-hold) bridges the seconds that some events spend at `None` between their stages.
* `event_category` tells mid events from end events, for the settings that choose [which events play Event](settings.md#which-events-play-event).
* `event_intensity` names override folders and picks Event's effects.
* `circumstance` is only logged. The mod takes the same name for the override folders from the game's mechanism data, which has it before the level loads, as [missions-and-modes.md](missions-and-modes.md#game-modes-and-early-mission-names) explains.

### Menus

While a menu is open, the Menu situation takes over when it has songs or is set to Vanilla or Silence. Otherwise the situation underneath plays on, and with [Lower for Menus](settings.md#lower-for-menus) on, the mod lowers its songs to the Lowered Volume setting.

The mod counts the score screen and a cutscene video as no menu. It names Menu's override folders after the open views that declare the kind of menu.

### On the way into a mission

* From `mission_ready` on, the mod names the upcoming mission for the override folders, as [missions-and-modes.md](missions-and-modes.md#game-modes-and-early-mission-names) explains.
* When `mission` lasts 5 seconds after `mission_ready`, the matchmaking ended without a mission, and the mod stops naming one.
* Joining a mission in progress plays the Loading music, then the Mission Briefing music, and then the mission's situations, with no Mission Preparation and no Mission Intro.

### Unknown values

A game update can add values that the mod does not know. The mod logs each one once, even with Detailed Logging off:

| Group | What an unknown value does |
|---|---|
| `music_combat` | Below Spectating, the last stand, Mortis Trials, the Expedition extraction, and events, the mod hands that moment to the game's music. |
| `music_game_state` | It names no situation. After a mission's end, Victory or Defeat plays on through it. Otherwise the game's music plays, unless [Menu](#menus) takes over. |

The `music_game_state` values `game_score`, `game_start`, `mission_start`, and `mission_outro` count as unknown too, since the game never sets them.

## How the mod silences the game's music

What the mod silences depends on what the context is set to:

| Set to | What the mod does |
|---|---|
| Custom | It silences the game's music only once it has a custom song for the context, so a context with no songs keeps the game's music. |
| Silence | It silences the game's music with no song at all, by forcing the same groups as a custom song for that context does. |
| Vanilla | It never silences the game's music. |

A Silence marker's pick works as a context set to Silence does.

Silencing a state group means that the mod sets it to `None` in Wwise, and again after each change by the game. `music_zone` is the exception, which the mod sets once, since it stays until the game's next zone. The game's own values do not change, so the mod goes on following them.

### What is silenced

While a custom song or Silence plays, the mod silences:

* `music_combat` and `expeditions_intensity`, which it always sets together.
* The group that carries the context, as the table below lists. While Menu plays, that is the group of the situation underneath.
* `music_game_state` in `hub` too, while Havoc's reward screen sets it to `loadout`.
* `music_objective`, in every context that [Which situation is more urgent](situations.md#which-situation-is-more-urgent) lists from the most urgent down.
* Every event whose name contains `events/music/play_exploration`, which it stops as the event starts. One that starts while the mod is not silencing the game's music plays as usual.
* The music events of cutscenes and the intro's stinger, as [Cutscene music](#cutscene-music) explains.

| Group | Contexts it carries |
|---|---|
| `music_game_state` | `title_screen`, `character_select`, `loading`, `mission_preparation`, `mission_briefing`, `mission_intro`, `victory`, `defeat`, and `cutscene`. |
| `music_zone` | `hub`. |
| `music_combat` | `combat`, `horde`, `boss_near`, `boss`, `expedition_combat`, `expedition_safe_room`, and `expedition_extraction`. |
| `music_objective` | `event`, `last_stand`, and `mortis_trials_wave`. |

`event`, `last_stand`, and `mortis_trials_wave` are more urgent than most of the other contexts. So another one plays during them, with `music_objective` silenced for it, only in these cases:

* You spectate.
* They are set to Skip, or have not taken over yet.
* The event is of a kind that is turned off in Event Music.

### Cutscene music

The mod remembers the music events of the current level's cutscenes, up to the last 8, and the intro's stinger, `play_mission_intro_stinger_generic`:

| When | What the mod does |
|---|---|
| A song or Silence takes over | It stops the events it remembers, since they can run on after the cutscene ends. |
| Cutscene itself plays your songs or Silence, or waits to | It also stops each cutscene music event as it starts. |
| Mission Intro plays your songs or Silence, or waits to | It also stops the stinger as it starts. |
| A level ends, or the mod is turned off | It forgets the events, since the game stops them and their Wwise world goes away. |

### While a change waits

A new context's song waits until the change has settled, as [When the music switches](situations.md#when-the-music-switches) explains. The mod silences the one group that carries the context as soon as the context changes, and the rest once the song starts:

* The game's music for that context is silent through the wait too.
* Whatever else the game plays goes on until the song starts, as when a menu opens in the hub.
* When the context changes back before the song starts, the group is restored at once.
* A folder that holds a Vanilla marker is the exception. Its pick is only drawn after the wait, so the game's music plays until then.

## How the mod sets its volume

The game's Music slider sets the global Wwise parameter `options_music_slider`, from 0 to 100, as the slider moves and once at launch from the saved slider. At 0 the game's music is silent. While the mod is on, it holds the parameter at the slider's value times [Vanilla Music Volume](settings.md#vanilla-music-volume). The mod reads the slider from the game's settings, and plays your songs by that value, so the parameter changes only the game's music.

| When | What the mod does with the parameter |
|---|---|
| Your songs or silence play | It holds the parameter too. The game's music fades out under a song that takes over, so its tail keeps that level instead of jumping up. |
| You pause the music | It fades the parameter to 0 over half a second, and back once the pause ends. |
| The game sets a value itself, as when the slider moves | It replaces the value on its next update, since each update compares the parameter Wwise holds with the value it should have. |
| The mod is turned off or reloaded | It sets the parameter back to the slider's value. |

Wwise takes a new value on its next update.

For a pause, the mod also pauses the game's music with `WwiseWorld.pause_event` once it has faded out, and continues it with `WwiseWorld.resume_event` when the pause ends:

* The states only choose what the event `play_music_manager` plays. The game triggers that event once, as the first one of a launch, so its playing ID is 1. The mod pauses it only while `WwiseWorld.is_playing` says that ID 1 plays.
* The music continues from the same spot. When the states changed during the pause, the new states' music plays, and nothing of the paused music is heard.
* Music from an event of its own, such as a cutscene's or `play_exploration`, plays on unheard, and the mod does not stop it for the pause.

In a situation with your songs or silence, the mod silences the game's music as usual during the pause too.

## Log lines

These lines show up in `diagnostic.log` with Detailed Logging on. Where a table has an Always logged column, the lines marked Yes show up with it off too. [missions-and-modes.md](missions-and-modes.md) explains the other lines about missions and zones.

No line names another player. In the lines about fights, hordes, and bosses, `you` is the player the camera follows, and distances are to that player. So while you spectate, it is the teammate you watch.

### States and silencing

| Log line | Always logged | What it means |
|---|---|---|
| `[raw] music_zone: None -> hub` | | The game changed a group that the mod follows. |
| `[raw] music_game_state: mission, read again` | | The mod read the group once more, after it loaded or was turned back on. |
| `[context] explore -> combat` | Yes | The situation changed. |
| `[context] music_combat has a value the mod does not know, new_state, so the game's music plays` | Yes | The game set a value outside the tables of [`music_combat`](#music_combat). |
| `[context] music_game_state has a value the mod does not know, new_state, so it names no situation` | Yes | The game set one of the [unknown values](#unknown-values). |
| `[playback] hub: no file available, playing the game's music` | Yes | What the context plays, once its wait is over. |
| `[mission] matchmaking ended without a mission` | | `mission` has lasted 5 seconds after `mission_ready`. |
| `[suppress] forcing music_combat normal -> None` | | The group is silenced, and what the game plays by it is off. |
| `[suppress] stopped the game's music event: wwise/events/music/play_exploration_music` | | The mod stopped one of the `play_exploration` events as it started. |
| `[suppress] stopped the cutscene's music event: wwise/events/cinematics/play_cs03_music_116bpm` | | The mod stopped a cutscene's music event, or the intro's stinger. |
| `[suppress] restoring music_zone to hub` | | The group is back at the game's value, and what the game plays by it is back too. |

* The `[raw]` lines always show the game's values, so a silenced group does not show up in them.
* When the new situation is `boss`, the `[context]` line ends in the boss's breed, such as `(breed=chaos_spawn)`.
* The `[context]` lines about a value the mod does not know show once for each such value of a group.
* Other `[playback]` lines name the song, or say that the context is set to the game's music or to silence.
* As a song or Silence takes over, the line about a cutscene's music event shows for each event the mod remembers, even one that had already ended.

A `[suppress] forcing` line shows when the silencing starts while the group has a value other than `None`. It follows the `[context]` line at once when the group carries the context, and shows when the song starts otherwise. Later changes by the game are silenced without a line of their own.

A `[suppress] restoring` line shows for each restored group, in these cases:

* The custom song or Silence ends.
* The next context does not silence that group.
* The context changes back before its song starts.

### Holds and intensity

| Log line | What it means |
|---|---|
| `[hold] combat quiet, holding combat for 8.0s more` | The state for that context went quiet, and its music hold setting keeps the context for the seconds shown. |
| `[event] intensity high`, `[horde] intensity low` | The event's or the horde's intensity changed. |

* The holds are `event`, `horde`, `combat`, and `expedition_combat`.
* The intensity picks the effects and the `high_intensity` and `low_intensity` folders, as [High and low intensity](settings.md#high-and-low-intensity) explains. Its line shows a rise at once, and a drop after Intensity Hold.
* `[event] intensity nil` and `[horde] intensity nil` mean that the event or horde is over.
* With Horde Detection set to Enemies Near, the horde's line also counts the horde's enemies.

### Fights and hordes

| Log line | Always logged | What it means |
|---|---|---|
| `[fight] started, 3 enemies within 30 m are after the team` | | At least as many enemies as Combat Enemies are after your team within Combat Distance, so Combat can play. |
| `[fight] started by a melee hit on you by an enemy 2 m away` | | A hit, a dodge, or suppression started Combat. |
| `[fight] an enemy holds you, netted` | | An enemy holds you or a teammate, and Disables Start Combat keeps Combat playing. |
| `[horde] started, 5 enemies of one horde within 30 m are after the team` | | With Horde Detection set to Enemies Near, Horde can play. |
| `[event] hordes near, 4 enemies of the event's hordes within 30 m are after the team` | | With Event Hordes Keep Event on, the event's hordes can keep Event playing. |
| `[raw] music_combat under boss: None -> normal` | | What the game's combat check reports with its boss check left out, while `music_combat` is `boss`. |
| `[hordes] warning horn, play_signal_horde_poxwalkers_2d` | Yes | The game started a horde's horn, named by its sound. |
| `[hordes] new group 12: horde, from play_horde_group_sfx_poxwalkers` | Yes | The game started the sound of a group of enemies. |
| `[hordes] a group's sound the mod does not know: <name>` | Yes | The sound behind a group of the kind `other`. |
| `[hordes] group 12 ended: horde` | Yes | The last enemy of that group is gone. |

Four of these lines have another one that follows when it is over:

| Log line | What follows | When it follows |
|---|---|---|
| `[fight] started, …` | `[fight] quiet, …` | Once none are left within Combat Distance. |
| `[fight] an enemy holds …` | `[fight] no enemy holds anyone anymore` | Once the enemy no longer holds anyone. |
| `[horde] started, …` | `[horde] quiet, …` | Once none of them are left within Horde Distance. |
| `[event] hordes near, …` | `[event] hordes gone, …` | Once none are left within Event Horde Distance. |

* With [Counts For](settings.md#counts-for) set to Only You, the lines that count enemies end in `after you`.
* A dodge reads `started by a dodge by you`, and suppression `started by suppression of you`. When a teammate dodged or was suppressed, the line says how far away the teammate is.
* Hordes follow the value of `music_combat under boss`, which is `nil` before and after `music_combat` is `boss`.
* The horn is `warning` before a horde spawns, `arrival` as it spawns, and `event` for an event's horde.
* A group's kind is `horde`, `event_horde`, `patrol`, `hounds`, or `other` for a sound the mod does not know. The line that names such a sound shows once for each.

### Bosses

The mod reads the bosses in the level 4 times a second. The log gives each boss a number, such as `#1`, which counts up until the mod loads again.

| Log line | What it means |
|---|---|
| `[boss] #1 chaos_spawn appeared: monster, 60 m away, targets nobody` | A boss that has no number yet, with its kind, how far it is, and whom it targets. |
| `[boss] #1 chaos_spawn targets you, 20 m away, 12.5s after it appeared` | The boss picked a target, or lost one, which shows when it noticed the players. |
| `[boss] #1 chaos_spawn gone after 80.2s, it had targeted someone` | The boss died or despawned, and whether it ever targeted anyone. |
| `[boss] chaos_spawn near, 78 m away` | The boss came within Boss Distance, or Daemonhost Distance for a daemonhost, so Boss Near can play. |
| `[boss] chaos_spawn let go, 121 m away` | That boss got more than 40 m farther away than its distance. |
| `[raw] boss_encounter_start breed=chaos_spawn` | The boss's encounter window opened, and Boss starts if the boss counts. |
| `[raw] boss_encounter_end breed=chaos_spawn` | The boss died or despawned, so its window is closed, its Boss ends, and it is no longer near. |

* The kind is the game's tag: `monster`, `captain`, `cultist_captain`, `witch` for a daemonhost, or `lord`. `weakened` follows the kind for a boss with less health than normal.
* The target is `you`, `a teammate`, `a bot`, another enemy's breed, `nobody`, or `unknown` when the game sends none for it.
* On a `near` line, `which does not count as a boss by its setting` follows for a captain, daemonhost, or weakened monstrosity whose setting is off.
* On a `near` line for a lord, such as Rodin Karnak, `a lord, for which the game reports no boss while it lives` follows instead.
* On a `boss_encounter_start` line, `weakened` follows for a boss with less health than normal. A breed that counts as a boss names the `boss` override folder.
* The `boss_encounter_end` line shows for a boss whose window never opened too. After a death, it can come a few seconds after the `gone` line.

### Dialogue, voice chat, and spectating

| Log line | What it means |
|---|---|
| `[dialogue] <speaker> says <line>, category <category>, route <route>, heard, lowers the music` | A line of dialogue started, with its speaker, the line's ID, its category, and its voice route. |
| `[voice] another player speaks, 4.2s after the last speech` | Another player started speaking in the game's voice chat, with how long the pause before it was. |
| `[voice] no other player speaks now, after 3.1s of speech` | The other players stopped speaking, with how long they spoke. |
| `[spectate] spectating started, watching a teammate` | You started spectating, with whom the camera shows. |
| `[spectate] now watching another teammate` | The camera switched to another player while you spectate. |
| `[spectate] spectating ended, after 25.0s` | You stopped spectating, with how long you spectated. |

* In a `[dialogue]` line, `heard` or `out of earshot` says whether you can hear it, and `lowers the music` or `leaves the music` whether Lower for Dialogue lowers the music for it.
* A cutscene video's lines have no category and no voice route, so both show as `nil`.
* After a pause, a line of dialogue that lowers the music also says how long ago the last such line was.
* The `[voice]` lines leave out your own voice and players you have muted.
* The `[spectate]` lines call the character that the camera shows `you` or `a teammate`. When it switches from one teammate to the next, the line says `another teammate`. The game never switches the camera to a bot.
* A `could not read` line, such as `[voice] could not read the voice chat`, gives the error when the mod cannot read the game. It shows once for each error, with Detailed Logging off too.

You spectate from the moment the camera leaves your body after you die until you control your character again, or the level ends. That covers waiting to be rescued too.

### Volume

| Log line | What it means |
|---|---|
| `[vanilla] the game's music plays at 50% of the Music slider` | The mod started to lower the game's music, or Vanilla Music Volume changed. A pause logs 0%. |
| `[vanilla] the game's music is paused` | The game's music has faded out for a pause, and Wwise holds it where it is. |
| `[vanilla] the game's music continues where it was paused` | The pause ended, or the mod was turned off or reloaded during it. |

The first line waits until the setting has stayed the same for a second, so a drag logs the value it ends on, not every percent it passes.

### Sound events

The mod logs the game's sound events without changing or silencing any of them.

| Log line | What it means |
|---|---|
| `[probe] music event: <name> (extra args: N)` | An event whose name contains "music". It is logged every time it fires. |
| `[probe] new event: <name>` | Any other event, logged the first time it fires after the game starts. |

The probe starts once every mod has loaded, so it cannot see events from before that, such as the title screen's first sounds.

Most sound events are too frequent to log, so these are left out unless their name contains "music":

| Left out | Covers |
|---|---|
| `events/minions/` | Enemy movement, voice, and footstep sounds. |
| `events/weapon/` | Weapon swings, shots, hits, and impacts. |
| `events/player/` | The player's own gear, footsteps, voice, pickups, and hits. |
| `events/world/` | Doors, chests, elevators, destructibles, and mission sequence sounds. |
| `events/ui/play_hud_` | HUD notification and popup sounds. |
| `events/ui/play_smart_tag` | Smart tag sounds. |
| `events/ui/play_ui_mouseover`, `play_ui_click`, `play_ui_enter`, `play_ui_back` | Menu hover, click, enter, and back sounds. |
| `events/ui/play_ui_popup_` | Popup open and close sounds. |
| `events/ui/play_ui_mission_` | Mission Terminal and lobby sounds. |
| `events/ui/play_ui_npc_interacts` | Hub NPC interaction sounds. |
| `events/ui/play_ui_character_loadout` | Loadout equip sounds. |

Everything else is logged, such as the rest of `events/ui/`, `events/cinematics/`, `events/vo/`, and `events/npc/`. The victory events under [The game's music events](#the-games-music-events) have no "music" in their names, which is why `events/ui/` and `events/cinematics/` are only partly left out.
