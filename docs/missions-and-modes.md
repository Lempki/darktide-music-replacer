# Missions and modes

How Darktide reports which mission or game mode is running, as Music Replacer sees it. It is a reference for reading `diagnostic.log`, next to [wwise-states-and-events.md](wwise-states-and-events.md), which covers the music states and events.

In the log, each [situation](situations.md) is a context, named after its audio folder, such as `explore` or `event`.

* [The mission line](#the-mission-line) is what the log says about each mission.
* [Zones](#zones) lists the values of `music_zone`, and the area each one names.
* [Missions](#missions) lists the code, name, type, and zone of each mission.
* [Missions and modes with notes](#missions-and-modes-with-notes) covers the hub, the prologue, the training areas, Mortis Trials, Expeditions, The Orthus Offensive, and Operations.
* [Game modes and early mission names](#game-modes-and-early-mission-names) says how the mod knows the game mode and the circumstance, and the mission before its level loads.
* [Moving between the hub, missions, and menus](#moving-between-the-hub-missions-and-menus) covers the states the game passes through on the way, and how long the mod waits.
* [Reading the game's source](#reading-the-games-source) names the files that most of this comes from.

## The mission line

Every time the current mission changes, including on entering the hub, the log gets one line:

```
[mission] name=<mission name> type=<mission type> | <key>=<value>, <key>=<value>, ...
```

The name and the rest of the line come from the game's own mission template. The part after the bar lists every field of the template that holds plain text, a number, or true or false, sorted by name. The template's `wwise_state` field is what the game reports as `music_zone`.

These lines are always logged, so every bug report says which mission it came from.

## Zones

`music_zone` names the area a mission takes place in.

An asterisk (\*) after a value means that the game sets it but leaves it out of its own list of values, as in the tables of [wwise-states-and-events.md](wwise-states-and-events.md#the-games-state-groups).

| `music_zone` | Area |
|---|---|
| `prologue` | Tancred Bastion, the prologue |
| `hub` | The Mourningstar, also in the prologue |
| `zone_1` | Transit Hub HL-16-11, "Chasm Terminus" |
| `zone_2` | Habzone HL-18-66, "The Torrent" |
| `zone_2_depths`\* | Spillway's area |
| `zone_twins`\* | The Torrent, for The Orthus Offensive |
| `zone_3` | Manufactory HL-17-36, "Metalfab 36" |
| `zone_4` | Freight Port HL-32-2, "Hourglass" |
| `zone_5` | Habzone HL-19-24, "Throneside" |
| `zone_6` | Habzone HL-70-04, "The Carnival" |
| `zone_7` | None, since the game lists this value but its Lua code never sets it |
| `zone_8`\* | Inter-Zone Void Sector Omega-12 |
| `operations`\* | No Man's Land, and not Rolling Steel, the other Operation |
| `horde_mode`\* | Mortis Trials |
| `expeditions`\* | Expeditions |
| `shooting_range`\* | The Meat Grinder, where the `[raw]` lines show `None`, as [its section](#the-meat-grinder) explains |

## Missions

The mission line names a mission by its code. These are the in-game names of the missions, by area. The game's Havoc settings list all of them but The Orthus Offensive, Spillway, Dark Communion, and the two Operations. The hub, the prologue, the training areas, Mortis Trials, and Expeditions have [notes](#missions-and-modes-with-notes) of their own.

| Code | In-game name | `mission_type` | `music_zone` |
|---|---|---|---|
| `cm_habs` | Hab Dreyko | `investigation` | `zone_1` |
| `dm_rise` | Ascension Riser 31 | `strike` | `zone_1` |
| `km_station` | Chasm Station HL-16-11 | `assassination` | `zone_1` |
| `lm_rails` | Chasm Logistratum | `raid` | `zone_1` |
| `dm_stockpile` | Silo Cluster 18-66/a | `strike` | `zone_2` |
| `hm_cartel` | Vigil Station Oblivium | `espionage` | `zone_2` |
| `km_enforcer` | Magistrati Oubliette TM8-707 | `assassination` | `zone_2` |
| `km_enforcer_twins` | The Orthus Offensive | `assassination` | `zone_twins` |
| `spillway` | Spillway | `assassination` | `zone_2_depths` |
| `dm_forge` | Smelter Complex HL-17-36 | `repair` | `zone_3` |
| `fm_cargo` | Consignment Yard HL-17-36 | `raid` | `zone_3` |
| `lm_cooling` | Power Matrix HL-17-36 | `repair` | `zone_3` |
| `dm_propaganda` | Relay Station TRS-150 | `disruption` | `zone_4` |
| `hm_strain` | Refinery Delta-17 | `disruption` | `zone_4` |
| `lm_scavenge` | Excise Vault Spireside-13 | `investigation` | `zone_4` |
| `cm_archives` | Archivum Sycorax | `espionage` | `zone_5` |
| `fm_resurgence` | Enclavum Baross | `strike` | `zone_5` |
| `hm_complex` | Comms-Plex 154/2f | `espionage` | `zone_5` |
| `cm_raid` | Warren 6-19 | `disruption` | `zone_6` |
| `fm_armoury` | Mercantile HL-70-04 | `raid` | `zone_6` |
| `km_heresy` | Dark Communion | `investigation` | `zone_6` |
| `core_research` | Clandestium Gloriana | `repair` | `zone_8` |
| `op_train` | Rolling Steel | `operations` | none |
| `op_no_mans_land` | No Man's Land | `operations` | `operations` |

## Missions and modes with notes

The sections below cover these missions. An empty cell means that the mission has none.

| Where | Code | `mission_type` | `game_mode_name` | `music_zone` |
|---|---|---|---|---|
| [The prologue](#the-prologue) | `prologue` | | `prologue` | `prologue` |
| [The Mourningstar](#the-mourningstar) | `hub_ship` | | `hub` | `hub` |
| The Mourningstar in the prologue | `om_hub_01`, `om_hub_02` | | `prologue_hub` | `hub` |
| [The Meat Grinder](#the-meat-grinder) | `tg_shooting_range` | | `shooting_range` | `shooting_range` |
| [Basic Training and Advanced Training](#basic-training-and-advanced-training) | `om_basic_combat_01` | | `training_grounds` | |
| [Mortis Trials](#mortis-trials) | `psykhanium` | `horde` | `survival` | `horde_mode` |
| [The Orthus Offensive](#the-orthus-offensive) | `km_enforcer_twins` | `assassination` | `coop_complete_objective` | `zone_twins` |
| [Expeditions](#expeditions) | `exp_wastes` | `expeditions` | `expedition` | `expeditions` |
| [Rolling Steel](#operations) | `op_train` | `operations` | `coop_complete_objective` | |
| [No Man's Land](#operations) | `op_no_mans_land` | `operations` | `coop_complete_objective` | `operations` |

### The prologue

Tancred Bastion is the prologue that a new character plays. Its objectives set `music_objective` to `prologue_explore`, `prologue_combat`, and `prologue_end_event`, so most of it resolves to `event`. The `event\prologue\` override folder covers every event in the prologue, and `event\prologue_explore\`, `event\prologue_combat\`, and `event\prologue_end_event\` cover its parts. Its cutscenes start music events of their own, which the mod stops once a custom song takes over after one.

### The Mourningstar

The prologue has two versions of the Mourningstar with codes of their own. Their zone is `hub` as in the ordinary one, so they resolve to `hub` too.

### The Meat Grinder

The code names the training area that the Meat Grinder runs in. Its template has `mechanism_name = "onboarding"` and no `wwise_state`. The game sets the zone to `shooting_range` there, but sends it straight to Wwise, so the `[raw]` lines show `None`.

The mod tells the Meat Grinder apart from a mission by its code. Its [Meat Grinder settings](settings.md#meat-grinder) then decide what it resolves: `meat_grinder`, the situation One Situation picks, or the mission situations.

### Basic Training and Advanced Training

The Psykhanium's Basic Training and Advanced Training load one and the same mission, each with a starting scenario of its own. Its template has `mechanism_name = "onboarding"`, and it runs in the same level as the Meat Grinder. It reports no zone, so it counts as a zoneless mission, and the `explore` and `combat` folders play, not `meat_grinder`.

### Mortis Trials

The mod recognizes Mortis Trials by its zone, which is `horde_mode` from the briefing until after the win, and by `game_mode_name` for the `mortis_trials` override folders. `music_objective` follows the waves:

| `music_objective` | When | Resolves to |
|---|---|---|
| `horde_mode_wave` | A wave | `mortis_trials_wave` |
| `horde_mode_objective` | An objective round | `mortis_trials_wave` |
| `horde_mode_wave_last` | The last wave | `mortis_trials_wave` |
| `horde_mode_win` | The win | `mortis_trials_wave` |
| `None` | Between them | `mortis_trials_break` |

### The Orthus Offensive

The Karnak Twins mission has a zone of its own. Each fight with the Twins sets `music_objective` to `twins_event`, and the final fight with both of them to `kill_event_2`. All of them resolve to `event`. A short cutscene before the final fight, `traitor_captain_intro`, resolves to `cutscene`.

### Expeditions

While its heat is on, an Expedition reports combat states of its own, which resolve to `expedition_combat`, `expedition_safe_room`, and `expedition_extraction`, and no horde or boss. While its heat is off, it reports the ordinary combat states. None of its objectives sets `music_objective`, which stays `None`.

### Operations

The mod treats the whole mission as one `event`, which it tells by the `mission_type`. The stages differ:

* Rolling Steel sets `music_objective` to `operation_stage_1` to `_4`. It goes back and forth between stages 1 and 2, sometimes within a second, before it moves on to 3 and 4.
* No Man's Land sets `operation_2_stage_1` to `_4`, one after another, several minutes each.
* Both end with `escape_event`, the same value an ordinary mission's escape sets.

## Game modes and early mission names

### Havoc

Havoc plays the ordinary missions and reports the same music states, so the mission line and the zone are the same as in an ordinary run. The game's mechanism data holds Havoc's own data in `havoc_data`, which is how the mod tells a Havoc run apart for the `havoc` override folders.

A Havoc run's own conditions are part of that data too, as the codes of circumstances. The game reads them with `Havoc.parse_data`, and so does the mod, for the [override folders](override-folders.md#havoc). The `circumstance` group does not read them, since it only takes the circumstance that the mission itself has.

### The circumstance's names

The mechanism data also names the mission's circumstance, in `circumstance_name`. That is the game's internal name, or code, such as `toxic_gas_01` for Pox Gas. It is `default` for a mission without a circumstance.

The circumstance's template gives the name for the music in `wwise_state`, such as `ventilation_purge_01`, which is the value the `circumstance` group gets. The mod takes the shared name for the [override folders](override-folders.md#circumstances) from the template too. A template with no `wwise_state`, or with `None`, gives no shared name.

Nothing in the mechanism data names the live event. The mod finds it by its ID in the game's `live_events` settings, since most events' circumstances have codes that start with it, such as `rotten_armor_darkness`. The longest ID that fits wins, so `saints_grudge_core` belongs to `saints_grudge` and not to `saints`. The events `darkness` and `ember` are left out, since ordinary circumstances such as `darkness_01` start with their IDs too.

### Before the level loads

The mod reads the mission, its circumstances, and its game mode twice, so override folders apply [on the preparation screen and in the briefing](override-folders.md#on-the-way-into-a-mission) too:

| When | Where the mod reads them |
|---|---|
| Once the client has joined the mission server, before the level loads | From the game's mechanism data. |
| Once the level names its mission, seconds before the briefing ends | The mission from the level, and the circumstances and the game mode once more. |

The mod then keeps the circumstances and the game mode until the mission is over, the score screen included. The game lets go of them earlier: it sets the `circumstance` group back to `None` before the score screen, and clears the mechanism data when the player leaves a mission, while its level is still up.

### What the log says

These lines show up with Detailed Logging on:

| Log line | When it shows |
|---|---|
| `[mission] heading to fm_cargo, game mode: ordinary, circumstance names: toxic_gas_01, ventilation_purge_01` | On the way into a mission, once the mechanism data names it. |
| `[mission] game mode: havoc` | When the mode changes. |

The mode is `havoc` once a Havoc run starts, `expeditions` in an Expedition, `mortis_trials` in Mortis Trials, and `ordinary` after any of them.

## Moving between the hub, missions, and menus

On the way from one place to another, the game passes through states that last only a moment:

* Leaving the hub for a mission clears the hub zone a moment before it switches the game state to `loading`. The game then reports a loading screen for 1 to 2 seconds before the preparation screen.
* The prologue reports `mission` for about two seconds after its loading screen, before its intro starts.
* After a victory or defeat, the game state goes back to `mission` for a few seconds before the score screen. The mod keeps the `victory` or `defeat` music through it.
* Leaving the hub for character select clears the zone and unloads the hub at once. The game state stays on `mission` for a few seconds before it switches to `main_menu`. The mod plays no music in between.

### Waits around a loading screen

The first two of these are why the mod waits longer around a loading screen before it switches the music:

| Change | Wait |
|---|---|
| To a loading screen | 3 seconds |
| From the preparation screen into the briefing | The usual 0.6 seconds |
| From a loading screen to the hub, the preparation screen, or the mission's intro | The usual 0.6 seconds |
| From a loading screen to any other situation | 3 seconds |

* The wait before a loading screen lets the hub song carry straight on into the preparation screen's song.
* The wait after a loading screen lets an intro or cutscene that begins in that time take the situation's place.
* The hub, the preparation screen, and the mission's intro need no long wait, since nothing replaces them a moment after they arrive. The intro lasts about 5 seconds, so the long wait would leave its song almost no time.

### Missions with no zone

Some missions never report a zone, such as Rolling Steel and Basic Training. There, the mod treats the `mission` game state with a mission loaded as being in a mission. With Detailed Logging on, the log then says `[zoneless] music_zone=None with music_game_state=mission, treating as a mission`.

## Reading the game's source

The public repository `Aussiemon/Darktide-Source-Code` holds the game's Lua, which is where most fields and values above come from. The rest, such as the in-game names and how long a state lasts, are observations from play.

* `scripts/managers/wwise_game_sync/wwise_game_sync_manager.lua` sets each music state group on every tick.
* `scripts/managers/wwise_game_sync/wwise_state_groups/` holds one file per state group. `wwise_state_group_zone.lua` takes the current mission's `wwise_state`, and `wwise_state_group_game.lua` maps the game's state to the `music_game_state` values.
* `scripts/managers/mission/mission_manager.lua` holds the current mission and its template.
* `scripts/managers/mechanism/mechanism_manager.lua` holds the mechanism data that names a mission before its level loads.
* `scripts/settings/mission/mission_types.lua` lists the mission types.

[game-parts.md](game-parts.md) lists every part of the game that the mod relies on, file by file.
