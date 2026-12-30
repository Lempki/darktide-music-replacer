# Override folders

An override folder gives one moment its own songs, such as one boss, one mission, or Havoc. It sits inside a situation's folder, and takes over from it while that moment lasts. Override folders are optional and for advanced use. Your music works without them.

* [Examples](#examples) shows folders you can copy.
* [Folder names](#folder-names) says which names each folder can hold, with a list of the [bosses](#bosses).
* [Combining names](#combining-names) narrows a folder down, such as to one boss in Havoc only.
* [Which folder plays](#which-folder-plays) explains what happens when several folders apply.
* [Trying out a folder](#trying-out-a-folder) helps you check that yours works.
* The longer lists of names are [Missions](#missions), [Circumstances](#circumstances), [Event kinds](#event-kinds), [Cutscenes](#cutscenes), and [Menus](#menus).

## Examples

To give the Chaos Spawn its own songs, make a folder named `chaos_spawn` inside `boss`, and put the songs into it:

```
audio\
└── boss\                 Your songs for every other boss.
    └── chaos_spawn\      Your songs for the Chaos Spawn.
```

Other moments work the same way:

| Your songs play | Folder to make |
|---|---|
| While you explore Spillway. | `explore\spillway\` |
| While you explore in a Havoc run. | `explore\havoc\` |
| While you explore in an Expedition. | `explore\expeditions\` |
| During an escape. | `event\escape_event\` |
| On the score screen after a win. | `victory\game_score_win\` |
| At the vendors, such as the Armoury Exchange. | `menu\vendor_menu\` |
| While a Chaos Spawn is the boss in a Havoc run. | `boss\chaos_spawn+havoc\` |

Good to know when you make one:

* A folder covers only the situation it sits in. For a whole mission, make one in each folder you want, such as `explore\spillway\` and `combat\spillway\`.
* The mod does not create these folders by itself, so make the ones you want, or press [Make Override Folder](settings.md#make-override-folder) in the moment a folder is for.
* Upper and lower case make no difference in their names.
* Folders inside an override folder are not read.

## Folder names

A folder is named after what the game reports, so use the names on this page.

The key [Make Override Folder](settings.md#make-override-folder) makes a folder with the right name for the moment you are in.

`folder-names.txt` in your `audio` folder lists the names too, by the folder they go into. Beside most of them is the in-game name in your game's language, or a few words in English where the game shows no name. The mod reads them from the game at every launch, so the file also has the missions, circumstances, live events, and bosses that a game update adds.

### Names for a mission

| Name | When the folder plays |
|---|---|
| The mission's code, such as `spillway` | In that mission. [Missions](#missions) lists every code. |
| The mission's circumstance, such as `darkness_01` | In a mission with that circumstance, or a Havoc run with that condition. [Circumstances](#circumstances) explains their names. |
| A live event, such as `rotten_armor` | In that [live event's](#live-events) missions. |
| `havoc`, `expeditions`, or `mortis_trials` | In that game mode. |

These names work in every folder except `menu`, `title_screen`, `character_select`, `hub`, `loading`, and `cutscene`. Those six belong to no one mission, so the mod never looks for these names in them, even while the game already or still names a mission.

### Names for a moment

Some folders can also hold a name for a moment inside their situation:

| Inside | Name | When the folder plays |
|---|---|---|
| `boss` | The boss, such as `chaos_spawn` | While that [boss](#bosses) is in the fight. |
| `boss_near` | The boss, such as `chaos_spawn` | While that [boss](#bosses) is near. |
| `event` | The kind of event, such as `escape_event` | During that [kind of event](#event-kinds). |
| `event`, `mortis_trials_wave` | `high_intensity`, `low_intensity` | While the [event's intensity](settings.md#event-intensity) is high or low. |
| `horde` | `high_intensity`, `low_intensity` | While the [horde's intensity](settings.md#horde-detection) is high or low. |
| `mortis_trials_wave` | `horde_mode_wave` | During a wave. |
| `mortis_trials_wave` | `horde_mode_objective` | During an objective round. |
| `mortis_trials_wave` | `horde_mode_wave_last` | During the last wave. |
| `mortis_trials_wave` | `horde_mode_win` | During the final win. |
| `expedition_combat` | `low_combat`, `med_combat`, `high_combat` | At that fight level, which follows how alert the enemy is. |
| `victory` | `game_score_win` | Once the score screen opens. |
| `defeat` | `game_score_lose` | Once the score screen opens. |
| `hub` | `mission_ready` | While your party is matchmaking, from choosing a mission until it starts. |
| `character_select` | `character_creation` | While you create a character. |
| `cutscene` | The cutscene, such as `path_of_trust_01` | During that [cutscene](#cutscenes). |
| `menu` | The menu, such as `vendor_menu` | While that [menu](#menus) is open. |

* The fight level can change during a fight, which switches the song. A level that comes back continues its song.
* With songs in `game_score_win` or `game_score_lose`, the `victory` or `defeat` folder around it plays only the closing shot of the mission.

### Bosses

| Boss | Folder name | Setting it needs |
|---|---|---|
| Chaos Spawn | `chaos_spawn` | None |
| Beast of Nurgle | `chaos_beast_of_nurgle` | None |
| Plague Ogryn | `chaos_plague_ogryn` | None |
| Ogryn Houndmaster | `chaos_ogryn_houndmaster` | None |
| Captains | `renegade_captain`, `cultist_captain` | Boss Music for Captains |
| The Karnak Twins | `renegade_twin_captain`, `renegade_twin_captain_two` | Boss Music for Captains |
| Daemonhosts | `chaos_daemonhost`, `chaos_daemonhost_torment`, `chaos_mutator_daemonhost` | Boss Music for Daemonhosts |

These names work in both `boss` and `boss_near`. With `boss_near` empty, the mod looks for the same names inside `boss` while a boss is near, such as `boss\chaos_spawn\`.

With several bosses, `boss` follows the one that came first, until it dies or despawns. So bosses that come back to back do not change the music each time. `boss_near` follows the one that came near first, until it is gone or far enough away, and then another one that is still near.

## Combining names

Join names with `+` to narrow a folder down. The folder then plays only while every one of its names applies:

| Folder | When it plays |
|---|---|
| `boss\chaos_spawn+havoc\` | While a Chaos Spawn is the boss in a Havoc run. |
| `explore\havoc+cm_habs\` | While you explore Hab Dreyko in a Havoc run. |
| `explore\spillway+darkness_01\` | While you explore Spillway with Power Supply Interruption. |
| `event\kill_event+high_intensity\` | While a kill event runs at high intensity. |
| `horde\spillway+low_intensity\` | While a horde in Spillway is at low intensity. |

You can join any of the names that the same folder can hold, in any order.

## Which folder plays

When several folders apply at once, the most specific one that has songs plays. For example, a Chaos Spawn is the boss in a Havoc run of Hab Dreyko, whose code is `cm_habs`. If all of these folders have songs, the first one plays. Without it, the second one does, and so on:

1. `boss\chaos_spawn+cm_habs\`, for a Chaos Spawn in Hab Dreyko.
2. `boss\chaos_spawn+havoc\`, for a Chaos Spawn in Havoc.
3. `boss\chaos_spawn\`, for any Chaos Spawn.
4. `boss\cm_habs\`, for any boss in Hab Dreyko.
5. `boss\havoc\`, for any boss in Havoc.
6. `boss\`, for any boss.

The exact rules:

1. A folder that combines more names wins over one with fewer.
2. Between folders with the same number of names, the one with the more specific name wins. From the most specific down, the names are:
   1. The moment, such as the boss or the kind of event.
   2. The event's or the horde's intensity.
   3. The mission's code.
   4. The circumstance's code.
   5. The live event.
   6. The circumstance's shared name.
   7. The game mode.
3. Between combined folders with the same number of names, their most specific names are compared first, then the next ones.

The names inside `menu` have an order of their own, which [Menus](#menus) explains.

### Empty folders and markers

An override folder with no songs is skipped. The next one that applies plays, or else its parent folder, or else the game's music.

A [Vanilla marker](situations.md#the-vanilla-marker) or a [Silence marker](situations.md#the-silence-marker) counts as a song here. So an override folder that holds only a marker keeps the game's music, or silence, for its moment.

### When the music switches

| What changes | What the music does |
|---|---|
| Another override folder applies, such as when an event moves on to its escape. | It switches within half a second. |
| The situation switches back to a folder it already played. | That folder's song continues where it stopped, with Resume Songs on. |
| The situation changes, and later comes back. | Each of its folders continues or starts fresh by the same rule as the situation's own song. |
| Matchmaking, character creation, or the score screen ends. | Its folder plays for 2 more seconds, while the game passes through another state. |

For example, Rolling Steel goes back and forth between its first two stages, and each stage's folder keeps its own song going. [Resume Songs](settings.md#resume-songs) lists which situations continue their songs.

### On the way into a mission

The mission's code, its circumstance's names, and its game mode already apply on the preparation screen and in the briefing:

| Folder | When it plays |
|---|---|
| `mission_preparation\havoc\` | On Havoc's preparation screen. |
| `mission_briefing\mortis_trials\` | During the Mortis Trials briefing. |
| `mission_briefing\darkness_01\` | During the briefing of a mission with Power Supply Interruption. |

## Trying out a folder

Turn on Debug Overlay in the mod options. Its Folder row shows the folder that plays, and its [Looks for](debug-overlay.md#looks-for) row shows the names that the moment looks for.

To try out a boss folder in the Meat Grinder, set Meat Grinder Music to One Situation and pick Boss. While a boss dummy is alive, the folder named after that boss plays, such as `boss\chaos_spawn\`.

The Meat Grinder runs no events, waves, or score screens, and belongs to no game mode, so the override folders for those never play there. A folder named after the Meat Grinder's own mission code, `tg_shooting_range`, does.

## Missions

A mission's folder is named after its code, which the game uses for it internally. For example, `explore\cm_habs\` plays while you explore Hab Dreyko. It plays in a Havoc run of that mission too.

For all of Havoc, Mortis Trials, or Expeditions, the game mode folders `havoc`, `mortis_trials`, and `expeditions` are simpler.

Rolling Steel and No Man's Land play `event` all the way through, so use `event\op_train\` and `event\op_no_mans_land\`.

| Mission | Area | Folder name |
|---|---|---|
| Hab Dreyko | Chasm Terminus | `cm_habs` |
| Ascension Riser 31 | Chasm Terminus | `dm_rise` |
| Chasm Station HL-16-11 | Chasm Terminus | `km_station` |
| Chasm Logistratum | Chasm Terminus | `lm_rails` |
| Silo Cluster 18-66/a | The Torrent | `dm_stockpile` |
| Vigil Station Oblivium | The Torrent | `hm_cartel` |
| Magistrati Oubliette TM8-707 | The Torrent | `km_enforcer` |
| The Orthus Offensive | The Torrent | `km_enforcer_twins` |
| Spillway | The Depths | `spillway` |
| Smelter Complex HL-17-36 | Metalfab 36 | `dm_forge` |
| Consignment Yard HL-17-36 | Metalfab 36 | `fm_cargo` |
| Power Matrix HL-17-36 | Metalfab 36 | `lm_cooling` |
| Relay Station TRS-150 | Hourglass | `dm_propaganda` |
| Refinery Delta-17 | Hourglass | `hm_strain` |
| Excise Vault Spireside-13 | Hourglass | `lm_scavenge` |
| Archivum Sycorax | Throneside | `cm_archives` |
| Enclavum Baross | Throneside | `fm_resurgence` |
| Comms-Plex 154/2f | Throneside | `hm_complex` |
| Warren 6-19 | The Carnival | `cm_raid` |
| Mercantile HL-70-04 | The Carnival | `fm_armoury` |
| Dark Communion | The Carnival | `km_heresy` |
| Clandestium Gloriana | Void Sector Omega-12 | `core_research` |
| Rolling Steel | Operations | `op_train` |
| No Man's Land | Operations | `op_no_mans_land` |
| Tancred Bastion, the prologue | | `prologue` |
| Mortis Trials | | `psykhanium` |
| Expeditions | | `exp_wastes` |
| The Meat Grinder | | `tg_shooting_range` |
| Basic Training and Advanced Training in the Psykhanium | | `om_basic_combat_01` |

## Circumstances

A mission's circumstance is the condition that the Mission Terminal or Dukane's Havoc Terminal shows for it, such as Power Supply Interruption. Which name to use depends on what you want music for:

| You want music for | Where to look up the name | Example |
|---|---|---|
| A common condition | [Shared names](#shared-names) | `explore\darkness_01\` for Power Supply Interruption. |
| A live event | [Live events](#live-events) | `explore\rotten_armor\` for Rotten Armour. |
| A condition of a Havoc run | [Havoc](#havoc) | `explore\mutator_havoc_enraged\` for Enraging Elites. |
| Any other circumstance, or exactly one | [Codes](#codes) | `explore\toxic_gas_01\` for Pox Gas, without Ventilation Purge. |

With Debug Overlay on, the Looks for row shows the names that apply. When folders for several of them do, the code comes first, then the live event, and then the shared name.

### Shared names

Circumstances that have the same name in the game's music share a folder, so one folder covers a condition and its variants:

| In game | Folder name |
|---|---|
| Power Supply Interruption | `darkness_01` |
| Hunting Grounds | `hunting_grounds_01` |
| Ventilation Purge and Pox Gas | `ventilation_purge_01` |
| Inferno | `ember_01` |
| Heretical Disruption | `nurgle_manifestation_01` |
| Assault | `assault_01` |

* A circumstance has at most one shared name. When Hunting Grounds comes together with Power Supply Interruption, Pox Gas, or Inferno, the other one's name applies. So Hunting Grounds (Power Supply Interruption) has the shared name `darkness_01`.
* A live event's mission has the shared name of the condition it comes with. For example, Rotten Armour has `darkness_01` in its missions with Power Supply Interruption.
* A Maelstrom mission has several conditions at once. It has a shared name only when one of them is Power Supply Interruption, Ventilation Purge, or Pox Gas, and the name is that condition's.
* Some conditions in Expeditions have the shared name `darkness_01` or `dawn_01`.
* Some circumstances have no shared name, such as Shock Troop Gauntlet and Hi-Intensity Engagement Zone, so only a folder named after their code plays for them.

### Codes

The game has a code for every circumstance, such as `toxic_gas_01` for Pox Gas. A folder named after it plays for that one circumstance only. So `explore\toxic_gas_01\` plays with Pox Gas, and `explore\ventilation_purge_01\` with both Pox Gas and Ventilation Purge.

The shared names are codes too, such as `darkness_01` for Power Supply Interruption. A folder with such a name still plays for every circumstance that shares it.

`folder-names.txt` lists the code of every circumstance, with the in-game name where it has one. Most of them are at its end, under Other circumstances.

### Live events

A live event's missions come with different conditions, and each of those has a code of its own. Most events' codes start with the game's name for the event. For example, `rotten_armor_darkness` is Rotten Armour with Power Supply Interruption, and a folder named `rotten_armor` plays in all of the event's missions. These events have such a folder:

| In game | Folder name |
|---|---|
| Admonition Ascendant | `skulls` |
| Arcane Ruin | `torment` |
| Blighted Hordes | `endless_hordes_grudge` |
| Cartel's Favours | `broker_stimms` |
| Communication Breakdown | `communication_hack` |
| Dark Rites | `skulls_guns` |
| Defend the Faithful | `saints_grudge` |
| Heretic Raiders | `barren` |
| Heretical Artefacts | `leftover` |
| Heretical Might | `barren_elites` |
| Light the fuse! | `barrel_grounds` |
| Nurgle's Might | `elite_army` |
| Rotten Armour | `rotten_armor` |
| Shambling Horrors | `endless_hordes` |
| Smuggled Munitions | `plasma_smugglers` |
| The Day of Atonement | `saints` |
| The Grandfather's Gifts | `nurgle_explosion`, `nurgle_explosion_2026` |
| The Rumbling Giants | `abhuman_explosions` |
| The Waking Giants | `abhuman` |

Two events have codes that start with something else: Stolen Rations, such as `rations_core`, and Unrelenting Hordes, such as `moebian_21st_01`. They need a folder for each code.

### Havoc

Each condition of a Havoc run gives its names too:

| Folder | When it plays |
|---|---|
| `explore\mutator_havoc_rotten_armor\` | In a Havoc run with Rotten Armour. |
| `explore\darkness_01\` | With Power Supply Interruption, in a Havoc run or an ordinary mission. |
| `explore\havoc+darkness_01\` | With Power Supply Interruption, in a Havoc run only. |

A Havoc run has several conditions at once. When more than one of them has a folder named after its code, the condition that the game lists first wins.

These are Havoc's conditions:

| In game | Folder name |
|---|---|
| Contaminated Stimms | `mutator_stimmed_minions` |
| Cranial Corruption | `mutator_havoc_enemies_parasite_headshot` |
| Enraging Elites | `mutator_havoc_enraged` |
| Heinous Rituals | `mutator_havoc_chaos_rituals` |
| Heretical Disruption | `mutator_havoc_duplicating_enemies` |
| Hunting Grounds (Power Supply Interruption) | `darkness_hunting_grounds_01` |
| Marked Healers | `mutator_encroaching_garden` |
| Moebian 21st | `mutator_havoc_armored_infected` |
| Power Supply Interruption | `darkness_01` |
| Pox Gas | `toxic_gas_01` |
| Pox Gas (Tox Bomber) | `toxic_gas_cultist_grenadier` |
| Poxwalker Spewers | `mutator_havoc_poxwalker_spewers` |
| Pus-hardened Skin | `mutator_havoc_tougher_skin` |
| Rampaging Enemies | `bolstering_minions_01` |
| Rotten Armour | `mutator_havoc_rotten_armor` |
| Shambling Pyres | `common_minion_on_fire` |
| Sniper Gauntlet (Ventilation Purge) | `ventilation_purge_with_snipers_01` |
| The Blight Spreads | `mutator_havoc_enemies_corrupted` |
| The Emperor's Fading light (I) | `mutator_increased_difficulty` |
| The Emperor's Fading light (II) | `mutator_highest_difficulty` |
| The Garden Encroaches | `mutator_havoc_thorny_armor` |
| Ventilation Purge | `ventilation_purge_01` |

## Event kinds

A mission's events are of different kinds, such as hacking a terminal. These kinds come in several missions:

| Folder name | Missions with such an event |
|---|---|
| `kill_event` | Chasm Station HL-16-11, Magistrati Oubliette TM8-707, Spillway, and Dark Communion. |
| `fortification_event` | Silo Cluster 18-66/a, Magistrati Oubliette TM8-707, Smelter Complex HL-17-36, Consignment Yard HL-17-36, Enclavum Baross, Mercantile HL-70-04, Dark Communion, and Clandestium Gloriana. |
| `hacking_event` | Hab Dreyko, Chasm Station HL-16-11, Chasm Logistratum, Vigil Station Oblivium, Consignment Yard HL-17-36, Power Matrix HL-17-36, Refinery Delta-17, Excise Vault Spireside-13, and Comms-Plex 154/2f. |
| `scanning_event` | Hab Dreyko, Vigil Station Oblivium, and Archivum Sycorax. |
| `collect_event` | Ascension Riser 31, Chasm Logistratum, Power Matrix HL-17-36, Relay Station TRS-150, and Excise Vault Spireside-13. |
| `demolition_event` | Ascension Riser 31, Silo Cluster 18-66/a, Smelter Complex HL-17-36, and Refinery Delta-17. |
| `gauntlet_event` | Archivum Sycorax, Warren 6-19, and Mercantile HL-70-04. |

For the music of one mission's events alone, add its code, such as `event\hacking_event+cm_habs\` for Hab Dreyko.

The other kinds belong to one mission or moment, or to a few:

| Folder name | Where the event is |
|---|---|
| `escape_event` | The escape at the end of a mission or an Operation. |
| `twins_event` | The fights with the Twins in The Orthus Offensive before the final one. |
| `twins_event` | An ambush by one of the Twins in another mission. |
| `kill_event_2` | The final fight with both Twins in The Orthus Offensive. |
| `kill_event_3` | The end event of Spillway. |
| `progression_stage_1` to `progression_stage_4` | The stages of an event in Warren 6-19, Relay Station TRS-150, and Clandestium Gloriana. |
| `progression_stage_3b` | The third stage in Clandestium Gloriana, in place of `progression_stage_3`. |
| `progression2_stage_1` to `progression2_stage_4` | The stages of the end event in Dark Communion. |
| `end_event` | One objective in Excise Vault Spireside-13. |
| `control_mission` | One objective in Dark Communion, and three that every mission shares. |
| `prologue_explore`, `prologue_combat`, `prologue_end_event` | The parts of the prologue. |
| `operation_stage_1` to `operation_stage_4` | The stages of Rolling Steel. |
| `operation_2_stage_1` to `operation_2_stage_4` | The stages of No Man's Land. |

Both Operations end with an `escape_event`, the same kind every mission's escape has. So `event\escape_event\` plays at the end of Rolling Steel and No Man's Land too, ahead of `event\op_train\` and `event\op_no_mans_land\`.

## Cutscenes

| Cutscene | Folder name |
|---|---|
| The story cutscenes | `cutscene_2` to `cutscene_5`, `cutscene_5_hub`, `cutscene_7`, and `cutscene_9` |
| The scene before the final fight with the Twins | `traitor_captain_intro` |
| The Path of Trust | `path_of_trust_01` to `path_of_trust_09` |

A cutscene video, such as a debriefing or the first visit to a vendor, has no name of its own, so it plays the `cutscene` folder itself.

## Menus

The `menu` folder plays while a menu or a vendor is open, over whatever situation plays. A folder inside it can be named after three things:

| Named after | Example | When it plays |
|---|---|---|
| The screen that is open | `menu\crafting_view\` | At the Shrine of the Omnissiah. |
| The kind of menu | `menu\vendor_menu\` | At the vendors, such as the Armoury Exchange. |
| The situation underneath | `menu\hub\` | In any menu opened while Hub plays. |

The game calls its screens views, which is why their names end in `_view`. The tables below list the screens by their kind. The situation underneath goes by its folder's name, such as `hub` or `explore`.

When folders for several of them apply, the screen comes first, then the kind, then the situation underneath. Each name works alone or joined with others by `+`. So `menu\ingame_menu+hub\` plays only in the menus of the Esc Menu's kind while Hub plays.

A screen opened from another, such as the Operative Menu from the Esc Menu, leaves the other one open. Both names then apply, and the one on top comes first. The menus inside some vendors are screens of their own too, such as `credits_goods_vendor_view` for Brunt's Armoury in the Armoury Exchange. So a folder named after the vendor's main screen, such as `credits_vendor_background_view`, plays in all of its menus, and one named after a menu plays in that menu instead.

Good to know about menus:

* When `menu` itself has no songs, but folders inside it do, the other menus leave the situation underneath playing.
* The score screen after a mission and cutscene videos, such as mission debriefings, count as no menu. The score screen keeps the `victory` and `defeat` folders, and a video keeps the `cutscene` folder.
* With Debug Overlay on, the Looks for row lists the names of the menu open now, and the Underneath row names the situation underneath.

### The Esc Menu and its kind: `ingame_menu`

| Menu | Folder name |
|---|---|
| The Esc Menu, which stays open under the menus opened from it | `system_view` |
| The game's settings | `options_view` |
| The screen that some settings open, such as brightness | `custom_settings_view` |
| The News, which also opens on its own at character select | `news_view` |
| The Operative Menu and its menus | `inventory_background_view` |
| Your equipment or your cosmetics in the Operative Menu | `inventory_view` |
| The choice of a cosmetic in the Operative Menu | `inventory_cosmetics_view` |
| The choice of a weapon or a curio in the Operative Menu | `inventory_weapons_view` |
| A weapon's marks | `inventory_weapon_marks_view` |
| A weapon's cosmetics | `inventory_weapon_cosmetics_view` |
| The inspection of a weapon or a cosmetic, also from a vendor or the Commodore's Vestures | `inventory_weapon_details_view`, `cosmetics_inspect_view` |
| The weapon masteries in the Operative Menu | `masteries_overview_view` |
| The mastery of one weapon | `mastery_view` |
| The options for another player in the Mourningstar | `player_character_options_view` |
| The Social Menu | `social_menu_view` |
| The Party Finder | `group_finder_view` |
| The Mission Terminal | `mission_board_view` |
| The Expeditions Menu | `expedition_view` |

### Vendors: `vendor_menu`

| Menu | Folder name |
|---|---|
| The Shrine of the Omnissiah and its menus | `crafting_view` |
| The Armoury Exchange and its menus | `credits_vendor_background_view` |
| Requisition Weapons and Curios in the Armoury Exchange | `credits_vendor_view` |
| Brunt's Armoury in the Armoury Exchange | `credits_goods_vendor_view` |
| Sire Melk's Requisitorium and its menus | `contracts_background_view` |
| View Contracts in Sire Melk's Requisitorium | `contracts_view` |
| Limited Time Acquisitions in Sire Melk's Requisitorium | `marks_vendor_view` |
| Mystery Acquisitions in Sire Melk's Requisitorium | `marks_goods_vendor_view` |
| Events in Sire Melk's Requisitorium | `live_events_view` |
| The Commissary and its menus | `cosmetics_vendor_background_view` |
| Operative Cosmetics and Weapon Cosmetics in the Commissary | `cosmetics_vendor_view` |
| The Barber-Chirurgeon and its menus | `barber_vendor_background_view` |
| The Shrine Penitentax | `penance_overview_view` |
| Dukane's Havoc Terminal | `havoc_background_view` |
| The Psykhanium | `training_grounds_view` |

### Other kinds

| Menu | Kind | Folder name |
|---|---|---|
| The Barber-Chirurgeon's appearance editor, which opens over it | `appearance_menu` | `character_appearance_view` |
| The Commodore's Vestures | `credit_store_menu` | `store_view` |
| One item in the Commodore's Vestures | `credit_store_menu` | `store_item_detail_view` |
| The purchase of Aquilas | `credit_store_menu` | `premium_currency_purchase_view` |
| The Credits | `credits` | `credits_view` |
