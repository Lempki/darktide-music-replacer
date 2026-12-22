# Override folders

Override folders are optional and for advanced use. Your music works without them.

A folder can hold folders of its own, named after what the game reports, that take over from it while they apply. For example:

```
audio\
├── boss\
│   └── chaos_spawn\       While a Chaos Spawn is the boss.
├── event\
│   └── escape_event\      During an escape.
├── explore\
│   └── expeditions\       While you explore in an Expedition.
└── victory\
    └── game_score_win\    On the score screen after a win.
```

The mod does not create these folders, so make the ones you want. Their names are not case-sensitive, and folders inside an override folder are not read.

## Folder names

Every folder except `menu`, `title_screen`, `character_select`, `hub`, `loading`, and `cutscene` can hold these. Those six belong to no one mission, so the mod never looks for a mission's code or a game mode in them, even while the game already or still names a mission:

* The mission's code, such as `spillway` or `km_enforcer_twins`. [Missions](#missions) lists every mission with its in-game name and folder name.
* The mission's circumstance, by the name the game sets for it, which [Circumstances](#circumstances) lists.
* The event's intensity, `high_intensity` or `low_intensity`, in `event` and `mortis_trials_wave` only. [Event Music](settings.md#event-music) explains when an event is at high and at low intensity.
* The horde's intensity, `high_intensity` or `low_intensity`, in `horde` only. [Horde Detection](settings.md#horde-detection) explains when a horde is at high and at low intensity.
* The game mode: `havoc`, `expeditions`, or `mortis_trials`.

These folders can also hold the game's name for a moment inside them:

| Folder | Names | When they play |
|---|---|---|
| `event` | The kind of event, which [Event kinds](#event-kinds) lists. | During that kind of event. |
| `boss_near` | The same names as `boss`. With the folder empty, it looks for the same names inside `boss`, such as `boss\chaos_spawn\`. | While that boss is near. With several, the one that came near first, until it is gone or far enough away. |
| `boss` | `chaos_spawn`, `chaos_beast_of_nurgle`, `chaos_plague_ogryn`, `chaos_ogryn_houndmaster`. With Boss Music for Captains on, also `renegade_captain`, `cultist_captain`, `renegade_twin_captain`, `renegade_twin_captain_two`. With Boss Music for Daemonhosts on, also `chaos_daemonhost`, `chaos_daemonhost_torment`, `chaos_mutator_daemonhost`. | While that boss is in the fight. With several, the one that came first, until it dies or despawns, so bosses that come back to back do not change the music each time. |
| `hub` | `mission_ready` | While your party is matchmaking, from choosing a mission until it starts. |
| `character_select` | `character_creation` | While you create a character. |
| `victory`, `defeat` | `game_score_win`, `game_score_lose` | Once the score screen opens. The parent folder then plays only the closing shot of the mission. |
| `cutscene` | The cutscene's name: `cutscene_2` to `cutscene_10` and `cutscene_5_hub` for the story cutscenes, `traitor_captain_intro`, `path_of_trust_01` to `_09`, and `hub_location_intro_barber`, `_contracts`, `_crafting`, `_gun_shop`, `_mission_board`, and `_training_grounds` for the Mourningstar's first visits. | During that cutscene. Cutscenes belong to no one mission, so the mod looks for no mission's code or game mode in this folder. |
| `mortis_trials_wave` | `horde_mode_wave`, `horde_mode_objective`, `horde_mode_wave_last`, `horde_mode_win` | During a wave, an objective round, the last wave, or the final win. |
| `expedition_combat` | `low_combat`, `med_combat`, `high_combat` | At that fight level, which follows how alert the enemy is. The level can change during a fight, which switches the song, and a level that comes back continues its song. |

### Event kinds

| Folder name | Where the event is |
|---|---|
| `kill_event`, `fortification_event`, `hacking_event`, `scanning_event`, `collect_event`, `demolition_event`, `gauntlet_event` | Three or more missions each. |
| `escape_event` | The escape at the end of a mission or an Operation. |
| `twins_event` | The fights with the Twins in The Orthus Offensive before the final one, and an ambush by one of the Twins in another mission. |
| `kill_event_2` | The final fight with both Twins in The Orthus Offensive. |
| `kill_event_3` | The end event of Spillway. |
| `progression_stage_1` to `_4` | The stages of an event in Warren 6-19, Relay Station TRS-150, and Clandestium Gloriana, which has `progression_stage_3b` in place of `progression_stage_3`. |
| `progression2_stage_1` to `_4` | The stages of the end event in Dark Communion. |
| `end_event` | One objective in Excise Vault Spireside-13. |
| `control_mission` | One objective in Dark Communion, and three that every mission shares. |
| `prologue_explore`, `prologue_combat`, `prologue_end_event` | The parts of the prologue. |
| `operation_stage_1` to `_4` | The stages of Rolling Steel. |
| `operation_2_stage_1` to `_4` | The stages of No Man's Land. |

Both Operations end with an `escape_event`, the same kind every mission's escape has. So `event\escape_event\` plays at the end of Rolling Steel and No Man's Land too, ahead of `event\op_train\` and `event\op_no_mans_land\`.

## Which one plays

A folder's name can also join several names with `+`, such as `chaos_spawn+havoc`, as [Combining names](#combining-names) explains. When several folders apply, the most specific one that has songs wins:

1. A folder that combines more names wins over one with fewer, so `chaos_spawn+havoc` wins over both `chaos_spawn` and `havoc`.
2. Between folders with as many names, the one with the more specific name wins. The moment's name comes first, then the event's or the horde's intensity, the mission's code, the circumstance, and the game mode. So `chaos_spawn` wins over `spillway`, and `spillway` wins over `havoc`.
3. Between two combined folders with as many names, their most specific names are compared first, then the next ones. So `chaos_spawn+spillway` wins over `chaos_spawn+havoc`.

The names inside `menu` have an order of their own, which [Menus](#menus) lists.

An override folder with no songs is skipped, so the next one that applies plays, or else its parent folder, or else the game's music. A [Vanilla marker](../README.md#the-vanilla-marker) or a [Silence marker](../README.md#the-silence-marker) counts as a song here, so an override folder that holds only a marker keeps the game's music, or silence, for its moment.

### When the folder switches

The music switches within half a second once another override applies, for example when the first boss to come near is gone while another is still near, or when an event moves on to its escape.

When the situation switches back to a folder it already played, its song continues where it stopped, as long as Resume Songs is on. Rolling Steel goes back and forth between its first two stages, so each stage's folder keeps its own song going. Once the situation changes, other than to Menu, its other folders start with a fresh song the next time. The song that was playing continues as [Resume Songs](settings.md#resume-songs) explains.

A moment the game names by its screen, such as matchmaking, character creation, or the score screen, keeps its folder for 2 seconds after it ends, since the game passes through another state on the way out.

### On the way into a mission

The mission's code, its circumstance, and its game mode apply on the preparation screen and in the briefing. So `mission_preparation\havoc\` plays on Havoc's preparation screen, `mission_briefing\mortis_trials\` during the Mortis Trials briefing, and `mission_briefing\darkness_01\` during the briefing of a mission with Power Supply Interruption.

### Trying out a folder

With Debug Overlay on, its Folder row shows the folder that plays, and its Looks for row the override names the moment looks for.

To try out a boss override folder, set Meat Grinder Music to One Situation and pick Boss. While a boss dummy is alive, the folder named after its breed plays, such as `boss\chaos_spawn\`. The Meat Grinder runs no events, waves, or score screens, and belongs to no game mode, so the override folders for those never play there. A folder named after the Meat Grinder's own mission code, `tg_shooting_range`, does.

## Combining names

A folder's name can join several of the names on this page with `+`, such as `boss\chaos_spawn+havoc\`, which plays while a Chaos Spawn is the boss in a Havoc run. A combined folder plays only while every one of its names applies, and the order they are written in does not matter. Some more examples:

* `explore\spillway+darkness_01\` plays while you explore Spillway with Power Supply Interruption.
* `event\kill_event+high_intensity\` plays while a kill event runs at high intensity.
* `explore\havoc+cm_habs\` plays while you explore Hab Dreyko in a Havoc run.
* `horde\spillway+low_intensity\` plays while a horde in Spillway is at low intensity.

## Circumstances

A mission's circumstance is the condition that the Mission Terminal shows for it. These have a folder name:

| Folder name | In game |
|---|---|
| `darkness_01` | Power Supply Interruption |
| `hunting_grounds_01` | Hunting Grounds |
| `ventilation_purge_01` | Ventilation Purge and Pox Gas |
| `ember_01` | Inferno |
| `nurgle_manifestation_01` | Heretical Disruption |
| `assault_01` | Assault |

A mission has one of these names at a time. When Hunting Grounds comes together with Power Supply Interruption, Pox Gas, or Inferno, the other one's name applies. So Hunting Grounds (Power Supply Interruption) is `darkness_01`.

A live event's mission has the name of the condition it comes with. For example, Cartel's Favours is `ventilation_purge_01`, since its missions have Pox Gas. Some conditions in Expeditions have the name `darkness_01` or `dawn_01`.

Some circumstances have no name, such as Shock Troop Gauntlet and Hi-Intensity Engagement Zone, so no folder applies to them.

Havoc's own conditions give no folder name, even one that the table lists, such as Power Supply Interruption. The game keeps them apart from the mission's circumstance, and its music state reports only the mission's circumstance. The `havoc` folder applies in every Havoc run.

With Debug Overlay on, the Looks for row shows the name that applies.

## Menus

The `menu` folder plays while a menu or a vendor is open, over whatever situation plays. The folders inside it are named after three things. When folders for several of them apply, the one earliest in this list comes first:

1. The open screens of the menu, which the game calls views, such as `crafting_view` for the Shrine of the Omnissiah. A screen opened from another, such as the Operative Menu from the Esc menu, leaves the other one open, so both name the moment, and the one on top comes first.
2. The kind of menu, by the game's name for it: `ingame_menu`, `vendor_menu`, `appearance_menu`, `credit_store_menu`, or `credits`.
3. The situation underneath, such as `hub` or `explore`.

Each name works alone or joined with others by `+`. So `menu\hub\` plays in any menu opened while Hub plays, and `menu\ingame_menu+hub\` only in the menus of the Esc menu's kind there. With only such folders filled, the other menus leave the situation underneath playing.

| Folder name | Kind | Menu |
|---|---|---|
| `system_view` | `ingame_menu` | The Esc menu, which stays open under the menus opened from it |
| `options_view`, `custom_settings_view` | `ingame_menu` | The game's settings, and the screen that some of them open, such as brightness |
| `news_view` | `ingame_menu` | The news, which also opens on its own at character select |
| `credits_view` | `credits` | The credits |
| `inventory_background_view`, `inventory_view` | `ingame_menu` | The Operative Menu, your inventory |
| `inventory_cosmetics_view` | `ingame_menu` | The cosmetics in the Operative Menu |
| `inventory_weapons_view`, `inventory_weapon_marks_view`, `inventory_weapon_cosmetics_view` | `ingame_menu` | The weapons in the Operative Menu, with a weapon's marks and cosmetics |
| `inventory_weapon_details_view`, `cosmetics_inspect_view` | `ingame_menu` | The inspection of a weapon or a cosmetic, also when a vendor or the Commodore's Vestures opens it |
| `masteries_overview_view`, `mastery_view` | `ingame_menu` | The weapon masteries, and the mastery of one weapon |
| `player_character_options_view` | `ingame_menu` | The menu for another player in the Mourningstar |
| `social_menu_view` | `ingame_menu` | The Social Menu |
| `group_finder_view` | `ingame_menu` | The Party Finder |
| `mission_board_view` | `ingame_menu` | The Mission Terminal |
| `expedition_view` | `ingame_menu` | The Expeditions Menu |
| `crafting_view` | `vendor_menu` | The Shrine of the Omnissiah, through all its tabs |
| `credits_vendor_background_view` | `vendor_menu` | The Armoury Exchange, through all its tabs |
| `credits_vendor_view`, `credits_goods_vendor_view` | `vendor_menu` | The Armoury Exchange's two shops |
| `contracts_background_view` | `vendor_menu` | Sire Melk's Requisitorium, through all its tabs |
| `contracts_view`, `marks_vendor_view`, `marks_goods_vendor_view`, `live_events_view` | `vendor_menu` | Sire Melk's Requisitorium's contracts, two shops, and live events |
| `cosmetics_vendor_background_view` | `vendor_menu` | The Commissary, through all its tabs |
| `cosmetics_vendor_view` | `vendor_menu` | The Commissary's shop |
| `barber_vendor_background_view` | `vendor_menu` | The Barber-Chirurgeon |
| `character_appearance_view` | `appearance_menu` | The Barber-Chirurgeon's appearance editor, which opens over it |
| `penance_overview_view` | `vendor_menu` | The Shrine Penitentax |
| `havoc_background_view` | `vendor_menu` | Dukane's Havoc Terminal |
| `training_grounds_view` | `vendor_menu` | The Psykhanium |
| `store_view` | `credit_store_menu` | The Commodore's Vestures |
| `store_item_detail_view`, `premium_currency_purchase_view` | `credit_store_menu` | One item in the Commodore's Vestures, and the purchase of Aquilas |

Some vendors open their tabs as screens of their own, such as `credits_goods_vendor_view` in the Armoury Exchange, so those tabs name the moment too, and come first. With Debug Overlay on, the Looks for row lists the names of the menu open now, and the Underneath row names the situation underneath. The score screen after a mission counts as no menu, so it keeps the `victory` and `defeat` folders. A cutscene video, such as a mission debriefing, counts as none either, so it keeps the `cutscene` folder.

## Missions

A mission's folder is named after its code, which the game uses for it internally. For example, `explore\spillway\` plays while you explore Spillway.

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
| Spillway | The Torrent | `spillway` |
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

A mission's folder applies in a Havoc run of that mission too. For Havoc, Mortis Trials, and Expeditions as a whole, the game mode folders `havoc`, `mortis_trials`, and `expeditions` are simpler.
