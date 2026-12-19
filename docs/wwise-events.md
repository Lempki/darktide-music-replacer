# Wwise music states and events

How Darktide's music reaches the player through Wwise, how Music Replacer silences it, and how to find out where a sound comes from. This page describes Darktide 1.14.3. It is a reference for reading `diagnostic.log` with Detailed Logging on. In the log, each situation from the README is a context, named after its audio folder, such as `explore` or `mission_briefing`. Which mission or game mode is running is covered in [game-internals.md](game-internals.md).

## Where the game's music comes from

The game's music has two sources, and the mod handles each differently.

### State groups

The game sets Wwise state groups all the time, and Wwise picks the music from them. With Detailed Logging on, every change shows up as a `[raw]` line, such as `[raw] music_zone: None -> hub`. After the mod loads or is turned back on, it reads each group once more, which shows up as a line such as `[raw] music_game_state: mission, read again`. Four groups matter for music:

| Group | Values |
|---|---|
| `music_combat` | `None`, `normal`, `horde_low`, `horde_high`, `boss`, and in Expeditions `no_combat`, `low_combat`, `med_combat`, `high_combat`, `safe_room`, `extraction` |
| `music_zone` | `None`, `prologue`, `hub`, `zone_1`, `zone_2`, `zone_2_depths`, `zone_twins`, `zone_3`, `zone_4`, `zone_5`, `zone_6`, `zone_8`, `operations`, `horde_mode`, `expeditions` |
| `music_game_state` | `title`, `main_menu`, `character_creation`, `loading`, `mission_loading`, `mission`, `mission_board`, `mission_ready`, `loadout`, `loadout_ready`, `mission_briefing`, `mission_intro`, `victory`, `defeat`, `game_score_win`, `game_score_lose`, `cinematic`, `cinematic_pot`, `None` |
| `music_objective` | `None`, `last_man_standing`, in the prologue `prologue_explore`, `prologue_combat`, `prologue_end_event`, in missions `kill_event`, `kill_event_2`, `kill_event_3`, `twins_event`, `fortification_event`, `hacking_event`, `scanning_event`, `collect_event`, `demolition_event`, `escape_event`, `gauntlet_event`, `progression_stage_1` to `_4`, `progression2_stage_1` to `_4`, in Rolling Steel `operation_stage_1` to `_4`, in No Man's Land `operation_2_stage_1` to `_4`, and in Mortis Trials `horde_mode_wave`, `horde_mode_objective`, `horde_mode_wave_last`, `horde_mode_win` |

The game also sets `music_game_state` to `credits` while its credits roll, which the Esc menu opens. Its settings list `game_start`, `mission_start`, and `mission_outro` too, which its Lua code never sets, and `game_score`, which the score screen replaces with `game_score_win` or `game_score_lose`. None of them has a situation of its own, so the game's music plays, unless Menu takes over.

Wwise reports "no value" as the word `None`.

* `music_combat` is `normal` while an enemy attacks or targets you, however far away it is. It flips back to `None` every few seconds in a fight. The mod's Combat follows the enemies near you instead, as [Combat Music](settings.md#combat-music) describes. `horde_high` and `horde_low` mean a horde is within 80 m, `horde_high` with 10 or more enemies in the level after the team and `horde_low` with 5 to 9. With fewer, the game reports no horde, and the Horde Music Hold setting bridges the moments it drops out. With Horde Detection set to Enemies Near, the mod's Horde follows the enemies of the hordes near you instead, as [Horde Music](settings.md#horde-music) describes. `boss` means a monstrosity that is not weakened has come within 80 m, and the game then keeps it, in place of the other values, for as long as more monstrosities than daemonhosts are alive, wherever they are. So the mod asks the game's own combat check again without its boss check, and hordes follow that answer under it. The boss situations follow the bosses themselves: Boss Near their distance, and Boss their encounter windows. In an Expedition, the group carries the Expedition values in place of the others while the Expedition's heat is on, and the ordinary values while it is off. The Expedition values follow how alert the enemy is, not how hard the fight is. The mod resolves `low_combat`, `med_combat`, and `high_combat` as `expedition_combat`, `safe_room` as `expedition_safe_room`, `extraction` as `expedition_extraction`, and `no_combat` as `explore`. The Combat Music Hold setting covers `expedition_combat` too.
* `music_zone` names the hub or the mission's area. It arrives before the music can start. The hub zone arrives about 10 seconds before the loading screen ends, and a mission zone partway through the briefing.
* `music_game_state` says where the player is, as the table below lays out.
* `music_objective` carries the last stand and mission event music. Some events set it to `None` for a few seconds between their stages, which the Event Music Hold setting bridges.

A `music_combat` value outside the table is unknown to the mod, so below Spectating, the last stand, Mortis Trials, the Expedition extraction, and events, the mod hands that moment to the game's music. It always logs the value once, such as `[context] music_combat has a value the mod does not know, new_state, so the game's music plays`.

What each `music_game_state` value plays, by the dropdowns in Music per Situation:

| `music_game_state` | What plays |
|---|---|
| `title` | The Title Screen music. |
| `main_menu`, `character_creation` | The Character Select music. Character creation is a step inside character select. |
| `mission`, `mission_board`, `mission_ready` | What the game plays in the hub and in missions, picked by the other groups. It plays in these states only. `mission_board` is the screen of the Mission Terminal and of the Expeditions Menu, and `mission_ready` is matchmaking, from choosing a mission until it starts. |
| `loadout`, `loadout_ready` | The Mission Preparation music. These states are the mission preparation screen. The game also sets `loadout` on the screen that presents a Havoc reward. |
| `mission_briefing` | The Mission Briefing music. |
| `loading`, `mission_loading` | The Loading music, wherever the loading screen leads. |
| `mission_intro` | The Mission Intro music. This state is the cutscene that opens a mission. |
| `victory`, `game_score_win` | The Victory music, until the loading screen. `game_score_win` is the score screen. |
| `defeat`, `game_score_lose` | The Defeat music, until the loading screen. `game_score_lose` is the score screen. |
| `cinematic`, `cinematic_pot` | The Cutscene music, which is the game's music unless Cutscene is set to Custom or Silence. Story cutscenes use `cinematic`, and the hub's own, such as Path of Trust and the hub location intros, use `cinematic_pot`. The prologue's opening cutscene reports `mission_intro`, the mission outros report `victory` and `defeat`, and Spillway's wizard intro reports `mission`, so those play their own situations. |

Joining a mission in progress goes from `loading` to `mission_briefing` and then straight to `mission`, with no preparation screen and no intro. From `mission_ready` on, the mod names the upcoming mission for the override folders, as [game-internals.md](game-internals.md#game-modes-and-early-mission-names) explains. Matchmaking that finds a mission goes back to `mission` for about a second before the loading screen. When `mission` lasts 5 seconds after `mission_ready`, the matchmaking ended without a mission, and with Detailed Logging on the log says `[mission] matchmaking ended without a mission`. After a mission, a story mission can go straight from `game_score_win` to `cinematic`.

Two more groups matter to the mod. The `options` group says which kind of menu is open. It is `ingame_menu` in the Esc menu and its settings, the Operative Menu, the Mission Terminal, the Social Menu, the Party Finder, the Expeditions Menu, and on the score screen after a mission, which the mod counts as no menu. It is `vendor_menu` at the Shrine of the Omnissiah, the Armoury Exchange, Sire Melk's Requisitorium, the Commissary, the Barber-Chirurgeon, the Shrine Penitentax, Dukane's Havoc Terminal, and the Psykhanium, `appearance_menu` in the Barber-Chirurgeon's appearance editor, and `credit_store_menu` in the Commodore's Vestures. It is `credits` while the credits roll. The game also sets it to `cinematic` or `cinematic_pot` while a cutscene video plays. It is `None` the rest of the time. The game's settings also list `story_mission_menu`, which its Lua code never sets. While a menu is open, the Menu situation takes over when it has songs or is set to Vanilla or Silence, and with Lower for Menus on, the mod lowers the songs of the situation underneath to the Lowered Volume setting. The game sets the group from the open views, each of which declares its kind of menu, and the mod names Menu's override folders after the same views. It logs the group's changes as `[raw] options` lines.

The `expeditions_intensity` group always holds the same value as `music_combat`, in every mission and in Expeditions. While a custom song plays, the mod forces both groups to `None`. Unlike `music_combat`, it only shows up as a `[raw]` line when it moves to or from an Expedition value.

The `[raw]` lines also show `event_category`, which tells mid events from end events for the Event Music settings, and `event_intensity` and `circumstance`, which name override folders. The event's intensity also picks Event's effects. The mod does not use `music_objective_progression`, which they show too.

### Events

Wwise events start sounds. These play as part of the game's music or alongside it.

* `wwise/events/music/play_exploration_music` and `wwise/events/music/play_exploration_the_machine_spiri_1`, `_3`, and `_4` fire during hordes and around mission event sequences, such as holding a position or minigames.
* `wwise/events/cinematics/play_outro_win_generic_01` and `wwise/events/ui/play_ui_eor_start_stinger` fire during a mission's victory. Neither has "music" in its name.
* `wwise/events/cinematics/play_mission_intro_stinger_generic` fires at the start of a mission's intro, together with the `mission_intro` game state.
* Events under `wwise/events/cinematics/` whose name starts with `play_` and has `music` in it, such as `play_cs01_cs02_music_combat` or `play_cs03_music_116bpm`, start a cutscene's music. Their stop events, such as `stop_cs07_music`, are left alone.

## How the mod silences it

The mod only silences the game's music once it has a custom song for the current context, so a context with no songs keeps the game's music. A context set to Silence is the one exception. It silences the game's music with no song at all, by forcing the same groups as a custom song for that context does. A context set to Vanilla never silences the game's music.

A new context's song waits until the change has settled, as [the README](../README.md#where-your-music-plays) explains. The game's music for that context is silenced through the wait too. The mod forces the one group that carries the context as soon as the context changes: `music_game_state`, `music_zone`, or `music_objective`, as the table below lists, or `music_combat` for hordes, bosses, Combat, and the Expedition contexts. So the `forcing` line follows the `[context]` line at once, and the `[playback]` line follows after the wait. Whatever else the game plays goes on until the song starts, as when a menu opens in the hub. When the context changes back before the song starts, the group is restored at once. A folder that holds a Vanilla marker is the exception. Its pick is only drawn after the wait, so the game's music plays until then.

Each line below shows up in the log with Detailed Logging on.

| Log line | What it means |
|---|---|
| `[suppress] forcing music_combat normal -> None` | What the game plays by `music_combat`, such as its horde and boss music, is off. It shows when the silencing starts while `music_combat` has a value other than `None`. It stays off through every later change of `music_combat` until the custom song stops. |
| `[suppress] forcing expeditions_intensity normal -> None` | The same for `expeditions_intensity`. The mod forces and restores it together with `music_combat`, in every context. |
| `[suppress] forcing music_zone hub -> None` | The game's hub music is off while a custom `hub` song plays. |
| `[suppress] forcing music_game_state victory -> None` | The game's music for `title_screen`, `character_select`, `loading`, `mission_preparation`, `mission_briefing`, `mission_intro`, `victory`, `defeat`, or `cutscene` is off while a custom song for that context plays. |
| `[suppress] forcing music_objective fortification_event -> None` | The game's music for `event`, `last_stand`, or `mortis_trials_wave` is off while a custom song for any mission context plays. Each of them is more urgent than the other mission contexts but `spectating`, so another one plays during them only while you spectate, while they are set to Skip, or during an event whose kind is turned off in Event Music. |
| `[suppress] stopped the game's music event: wwise/events/music/play_exploration_music` | The mod stopped one of the `play_exploration` events as it started, since a custom song plays. It stops every event whose name contains `events/music/play_exploration`. |
| `[suppress] stopped the cutscene's music event: wwise/events/cinematics/play_cs03_music_116bpm` | A custom song or silence took over during or after a cutscene, so the mod stopped that cutscene's music event, which can run on after the cutscene ends. While Cutscene itself plays your songs or Silence, or waits to, each cutscene music event is stopped as it starts too. The intro's stinger, `play_mission_intro_stinger_generic`, is stopped the same way for Mission Intro and logs the same line. It shows for each of the current level's last 8 cutscene music events, even one that had already ended. When a level ends, or the mod is turned off, the mod forgets its cutscene music, since the game stops it and its Wwise world goes away. |
| `[suppress] restoring music_zone to hub` | The group is back at the game's value, and the game's music with it. It shows when the custom song stops, when the next context does not silence that group, or when the context changes back before its song starts. Each restored group logs its own line. |

A silenced state does not show up as a `[raw]` line, since the `[raw]` lines always show the game's values. A `play_exploration` event that fires while the mod is not silencing the game's music is not stopped, so the game's music plays as usual.

## How the mod sets its volume

The game's Music slider sets the global Wwise parameter `options_music_slider`, from 0 to 100, as the slider moves and once at launch from the saved slider. At 0 the game's music is silent. Wwise takes a new value on its next update.

While the mod is on, it holds the parameter at the slider's value times [Vanilla Music Volume](settings.md#volume), also while your songs or silence play. The game's music fades out under a song that takes over, so its tail keeps that level instead of jumping up. The mod reads the slider from the game's settings, and plays your songs by that value, so the parameter changes only the game's music. Each update compares the parameter Wwise holds with the value it should have, so a value the game sets itself, as when the slider moves, is replaced on the mod's next update. Turning the mod off, or reloading it, sets the parameter back to the slider's value.

With Detailed Logging on, `[vanilla] the game's music plays at 50% of the Music slider` shows after the mod starts to lower the game's music, and after each change of Vanilla Music Volume. The line waits until the setting has stayed the same for a second, so a drag logs the value it ends on, not every percent it passes.

## Holds and bosses

These lines also show up with Detailed Logging on:

| Log line | What it means |
|---|---|
| `[fight] started, 3 enemies within 30 m are after the team` | Combat can play, since Combat Enemies of the enemies after your team are within Combat Distance. With Counts For set to Only You, the line ends in `after you`. `quiet` follows once none are left within it, and the Combat Music Hold starts. |
| `[fight] started by …` | A hit, a dodge, or suppression started Combat, named by the rest of the line. |
| `[fight] an enemy holds you, netted` | An enemy holds you or a teammate, and Disables Start Combat keeps Combat playing until `[fight] no enemy holds anyone anymore`. |
| `[horde] started, 5 enemies of one horde within 30 m are after the team` | With Horde Detection set to Enemies Near, Horde can play. `quiet` follows once none of them are left within Horde Distance. |
| `[event] hordes near, 4 enemies of the event's hordes within 30 m are after the team` | With Event Hordes Keep Event on, the event's hordes can keep Event playing. `hordes gone` follows once none are left within Event Horde Distance. |
| `[event] intensity high`, `[horde] intensity low` | The intensity that picks the effects and the `high_intensity` and `low_intensity` folders changed, after Intensity Hold. `nil` means the event or horde is over. |
| `[hold] combat quiet, holding combat for 8.0s more` | The state for that context went quiet, and its music hold setting keeps the context for the seconds shown. |
| `[raw] music_combat under boss: None -> normal` | What the game's combat check reports with its boss check left out, while `music_combat` is `boss`. Hordes follow it. |
| `[boss] chaos_spawn near, 78 m away` | A boss came within its distance, so Boss Near can play. `which plays no boss music by its setting` follows for a captain, daemonhost, or weakened monstrosity whose setting is off. |
| `[boss] chaos_spawn let go, 121 m away` | That boss got more than 40 m farther away than its distance. |
| `[raw] boss_encounter_start breed=chaos_spawn` | A boss's encounter window opened with its HP bar, named by its breed, and Boss starts if the boss counts. `weakened` follows for a weakened monstrosity. A breed that counts as a boss names the `boss` override folder. |
| `[raw] boss_encounter_end breed=chaos_spawn` | That window closed, once the boss died or despawned, so its Boss ends and it is no longer near. After a death, it can come a few seconds after the boss probe's `gone` line. |

The groups of enemies and the horns are logged with Detailed Logging off too:

| Log line | What it means |
|---|---|
| `[hordes] warning horn, play_signal_horde_poxwalkers_2d` | The game played a horde's horn, named by its sound. It is `warning` before a horde spawns, `arrival` as it spawns, and `event` for an event's horde. |
| `[hordes] new group 12: horde, from …` | The game started the sound of a group of enemies. Its kind is `horde`, `event_horde`, `patrol`, `hounds`, or `other` for a sound the mod does not know. |
| `[hordes] group 12 ended: horde` | The last enemy of that group is gone. |

With Detailed Logging on, each line of dialogue is logged as `[dialogue] …`, with its speaker, the line's ID, its category, its voice route, whether you can hear it, and whether Lower for Dialogue lowers the music for it.

With Detailed Logging on, the log also says when another player starts and stops speaking in the game's voice chat, as `[voice] …`, with how long they spoke and how long the pause before it was. Your own voice and players you have muted are left out, and the lines never say who spoke.

With Detailed Logging on, the log also says when you start and stop spectating, as `[spectate] …`. You spectate from the moment the camera leaves your body after you die until you control your character again, or the level ends. That covers waiting to be rescued too. The lines say whom the camera shows, `you` or `a teammate`, and never a name. A switch to another player while you spectate is logged as `now watching …`, and the line at the end says how long you spectated.

## The boss probe

With Detailed Logging on, the mod also logs every boss alive in the level, reading it 4 times a second, without changing anything. A boss here is any enemy the game tags as a monstrosity, captain, daemonhost, or lord. Each boss gets a number for the level, such as `#1`. Distances are to you. Other players are never named, only called a teammate or a bot.

| Log line | What it means |
|---|---|
| `[boss] #1 chaos_spawn appeared: monster, 60 m away, targets nobody` | A boss the game has just sent, with its kind, how far it is, and whom it targets. `weakened` follows the kind for a boss with less health than normal, which the game's boss music leaves out. |
| `[boss] #1 chaos_spawn targets you, 20 m away, 12.5s after it appeared` | The boss picked a target, or lost one, which shows when it noticed the players. The target is `you`, `a teammate`, `a bot`, another enemy's breed, `nobody`, or `unknown` when the game sends none for it. |
| `[boss] #1 chaos_spawn gone after 80.2s, it had targeted someone` | The boss died or despawned, and whether it ever targeted anyone. |

## The event probe

With Detailed Logging on, the mod also logs the game's sound events, without changing or silencing any of them.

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

Everything else is logged, such as the rest of `events/ui/`, `events/cinematics/`, `events/vo/`, and `events/npc/`. The victory events above have no "music" in their names, which is why `events/ui/` and `events/cinematics/` are only partly left out.

## Tracing a sound

1. Turn on Detailed Logging in the Debug group of the mod options, and play until you hear the sound.
2. Read `diagnostic.log` around that moment. The `[context]` and `[playback]` lines show which music the mod chose and why.
3. Look for `[probe] music event:` lines first, then for `[probe] new event:` lines from shortly before the sound.
4. If no probe line fits, look for a `[raw] music_*` change at that moment, since the game's music also follows its state groups.
5. If the game's music plays under a custom song, check for the matching `[suppress]` line from the table above. Its absence, or a `restoring` line, explains why the game's music came back.

A sound that turns out to be the game's music, but that the mod does not silence, is worth a bug report with the log attached.
