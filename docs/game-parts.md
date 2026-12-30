# Game parts

The mod hooks, calls, and reads the game's own code, which a game update can change. This list names every such part, with the file that holds it. For example, the game sends the event `boss_encounter_start` in `boss_extension.lua`. An update that renames it keeps Boss from playing, and nothing reports it, so its row says Nothing under Noticed by.

The list matches version 1.14.3 of the game.

* [After a game update](#after-a-game-update) has the steps to go through.
* [How to read the tables](#how-to-read-the-tables) explains the columns.
* [The code the mod hooks, calls, or reads](#the-code-the-mod-hooks-calls-or-reads) says what stops when a part is gone.
* [The values the mod interprets](#the-values-the-mod-interprets) says where the mod keeps each list, and what a new value does.
* [The names it passes through](#the-names-it-passes-through) work as override folders with no change to the mod.

## After a game update

1. Start the game with [Detailed Logging](settings.md#detailed-logging) on, enter the Mourningstar, and play a mission.
2. Search `diagnostic.log` for `[check]`, `does not know`, `could not`, `failed`, `left out`, and `have no color`. These find the rows marked Message and Log.
3. Run `check_game_parts.lua` on the new version of the game's source, as below. It names every file in the tables that is gone, and every name that its file no longer has.
4. Compare the files in the tables between the two versions of the game's source, as below. Start with the rows marked Nothing, since the log does not report those.
5. Compare the `[probe] music event` lines in the log with the [sounds the mod stops](#the-engine-and-its-sounds).
6. Check the override folder names with `check_folder_names.lua`, as [development.md](development.md#override-folder-names) describes.
7. Bring the rows and the version above up to date.

The public repository `Aussiemon/Darktide-Source-Code` holds the game's Lua, and its commit messages name the game's version. With a clone of it at the new version, this checks the tables:

```powershell
luajit tools\check_game_parts.lua <game source>
```

A part it names can also have moved to another file, so search the game's source for the name first.

The script only looks for the names, so it does not see these changes:

* A function that takes other parameters or does something else, or a value with another meaning.
* A new value, such as a new game state.
* A part that is gone while its file still has the same word for something else, which is likeliest for common names such as `mission`, `name`, and `update`.
* The parts and sounds under [The engine and its sounds](#the-engine-and-its-sounds), which have no file.

The comparison in step 4 shows the first three. In the clone, this shows what changed in a file or folder:

```powershell
git diff <old commit> <new commit> -- scripts/settings/wwise_game_sync/
```

## How to read the tables

* Every path starts in the game's `scripts` folder. A path that ends in `/` is a folder, and the names are in the files inside it.
* Every name in code style under What the mod uses is in that file or folder, spelled the same way.
* When one is gone says what happens without the part, and also when it has another name.
* Message rows are about parts that are gone. The check does not see a function whose parameters changed.

Noticed by says what reports a missing part:

| Noticed by | What shows it |
|---|---|
| Message | A `[check]` line in the log, and one message on the player's screen, as [Checking the game's code](development.md#checking-the-games-code) explains. |
| Log | A line in the log, with Detailed Logging off too. |
| DMF error | An error that the Darktide Mod Framework shows. |
| Nothing | Nothing in the game or the log. Only steps 3 and 4 of [After a game update](#after-a-game-update) find it. |

## The code the mod hooks, calls, or reads

### Managers

| Game file | What the mod uses | Noticed by | When it is gone |
|---|---|---|---|
| `game_states/boot/boot_state_init_managers.lua` | `Managers.package` | Nothing | Song names in Japanese, Korean, or Chinese letters show as empty boxes. |
| `game_states/boot/boot_state_init_managers.lua` | `Managers.localization` | Log | `folder-names.txt` lacks the sections with the game's names. |
| `game_states/game/gameplay_sub_states/gameplay_init_step_states/gameplay_init_step_extensions.lua` | `Managers.state.extension` | Message | Everything under [Level systems and players](#level-systems-and-players) stops. |
| `game_states/game/gameplay_sub_states/gameplay_init_step_states/gameplay_init_step_game_session.lua` | `Managers.state.game_session` | Nothing | Enemies near you never start Combat. |
| `game_states/game/gameplay_sub_states/gameplay_init_step_states/gameplay_init_step_managers.lua` | `Managers.state.unit_spawner` | Nothing | Enemies near you never start Combat. |
| `game_states/game/gameplay_sub_states/gameplay_init_step_states/gameplay_init_step_managers.lua` | `Managers.state.player_unit_spawn` | Nothing | Spectating never plays, and fights are followed around your own character only. |
| `game_states/game/gameplay_sub_states/gameplay_init_step_states/gameplay_init_step_mission.lua` | `Managers.state.mission` | Nothing | The mod knows no mission, as for `mission_manager.lua` below. |
| `game_states/state_game.lua` | `Managers.event` | Message | Boss never plays. Boss Near still does. |
| `game_states/state_game.lua` | `Managers.player` | Log | Combat, Boss Near, and Spectating never play. |
| `game_states/state_game.lua` | `Managers.mechanism` | Nothing | No override folders for circumstances, Havoc, or the mission on the way in. |
| `game_states/state_game.lua` | `Managers.ui` | Nothing | No on-screen messages, no debug overlay, and no override folders for menus. |
| `game_states/state_game.lua` | `Managers.font` | Nothing | Song names show only the letters of the game's own fonts. |
| `game_states/state_game.lua` | `Managers.chat` | Nothing | Lower for Voice Chat stops. |
| `game_states/state_game.lua` | `Managers.wwise_game_sync` | Nothing | Vanilla Music Volume misses a value that the game sets itself, and the game's music plays on unheard during a pause. |

### Music states

| Game file | What the mod uses | Noticed by | When it is gone |
|---|---|---|---|
| `managers/wwise_game_sync/wwise_game_sync_manager.lua` | `WwiseGameSyncManager`, `_set_state` | Message | No situation resolves, so the game's music plays everywhere. |
| `managers/wwise_game_sync/wwise_game_sync_manager.lua` | `on_gameplay_shutdown` | Message | The mod remembers an ended level's cutscene music until the next loading screen. |
| `managers/wwise_game_sync/wwise_game_sync_manager.lua` | `_wwise_state_group_states` | Nothing | Every tick counts as a change of every group. |
| `managers/wwise_game_sync/wwise_game_sync_manager.lua` | `_wwise_world` | Nothing | Vanilla Music Volume misses a value that the game sets itself, and the game's music plays on unheard during a pause. |
| `managers/wwise_game_sync/wwise_game_sync_manager.lua` | `play_music_manager` as the first event of a launch | Nothing | The game's music plays on unheard during a pause. |
| `managers/wwise_game_sync/wwise_game_sync_manager.lua` | `music_combat`, `music_game_state`, `music_zone`, `music_objective`, `options` | Nothing | The situations that follow the group stop, and its music plays under songs. |
| `managers/wwise_game_sync/wwise_game_sync_manager.lua` | `event_category`, `event_intensity` | Nothing | Every event counts as a mid event, or Event has no intensity. |
| `managers/wwise_game_sync/wwise_game_sync_manager.lua` | `expeditions_intensity` | Nothing | The group is not silenced under songs. |
| `managers/wwise_game_sync/wwise_game_sync_manager.lua` | `circumstance`, `music_objective_progression` | Nothing | Only the log lacks its lines. |
| `managers/wwise_game_sync/wwise_state_groups/wwise_state_group_combat.lua` | `WwiseStateGroupCombat`, `_default_wwise_state` | Message | Horde does not follow the game while `music_combat` is `boss`. |
| `managers/wwise_game_sync/wwise_state_groups/wwise_state_group_combat.lua` | `_music_parameter_extension` | Log | The same. |
| `managers/wwise_game_sync/wwise_state_groups/wwise_state_group_combat.lua` | `boss_near` | Nothing | The same. |

### Missions and circumstances

| Game file | What the mod uses | Noticed by | When it is gone |
|---|---|---|---|
| `managers/mission/mission_manager.lua` | `mission_name`, `mission` | Nothing | No override folders for missions, and no songs in Rolling Steel, Basic Training, and the Meat Grinder. |
| `managers/mechanism/mechanism_manager.lua` | `mechanism_data` | Nothing | No override folders for circumstances, Havoc, or the mission on the way in. |
| `managers/mechanism/mechanisms/mechanism_adventure.lua` | `mission_name`, `circumstance_name`, `havoc_data` | Nothing | No override folders for what the field names. |
| `settings/mission/mission_templates.lua` | The missions by code | Log | No mission is known on the way in, and `folder-names.txt` lacks the sections about missions. |
| `settings/mission/templates/` | `is_hub`, `mission_type`, `game_mode_name` | Nothing | The hub, an Operation, an Expedition, or Mortis Trials counts as an ordinary mission. |
| `settings/circumstance/circumstance_templates.lua` | The circumstances by code | Log | No override folders for circumstances. |
| `settings/circumstance/templates/` | `wwise_state` | Nothing | No override folders for the names that circumstances share. |
| `settings/live_event/live_events.lua` | The live events by ID | Log | No override folders for live events. |
| `utilities/havoc.lua` | `parse_data`, `circumstances` | Nothing | No override folders for Havoc's own conditions. |

### Level systems and players

| Game file | What the mod uses | Noticed by | When it is gone |
|---|---|---|---|
| `extension_systems/extension_system_configuration.lua` | `side_system` | Message | Combat, Boss Near, and Spectating never play. |
| `extension_systems/extension_system_configuration.lua` | `dialogue_system` | Message | Lower for Dialogue stops for a level's lines. |
| `extension_systems/extension_system_configuration.lua` | `mission_objective_system` | Message | The mod learns an event's category a moment late. |
| `extension_systems/extension_system_configuration.lua` | `cinematic_scene_system` | Message | No override folders for single cutscenes. |
| `extension_systems/extension_system_configuration.lua` | `unit_data_system` | Nothing | Disables never start Combat, and Boss Near has no override folders for single bosses. |
| `extension_systems/extension_system_configuration.lua` | `boss_system` | Nothing | Boss Near counts a weakened monstrosity as any other. |
| `extension_systems/side/side_system.lua` | `side_by_unit`, `is_ally`, `is_enemy` | Log | Boss Near never plays, or Combat misses enemies or hits. |
| `extension_systems/side/side.lua` | `alive_units_by_tag`, `enemy`, `size` | Log | Boss Near never plays, and enemies near you never start Combat. |
| `foundation/managers/extension/extension_manager.lua` | `has_system`, `system` | Log | Combat, Boss Near, Spectating, and Lower for Dialogue stop. |
| `foundation/managers/player/player_manager.lua` | `local_player` | Log | Combat, Boss Near, and Spectating never play. |
| `foundation/managers/player/player_manager.lua` | `players` | Log | Disables never start Combat. |
| `foundation/managers/unit_spawner/unit_spawner_manager.lua` | `game_object_id`, `unit` | Log | Boss Near never plays, and enemies near you never start Combat. |
| `foundation/utilities/script_unit.lua` | `has_extension` | Log | Boss Near never plays, and disables never start Combat. |
| `game_states/game/gameplay_sub_states/gameplay_state_run.lua` | `GameplayStateRun` | Message | The check for missing parts runs as the first level ends instead. |
| `game_states/game/state_loading.lua` | `StateLoading` | Nothing | Songs that can continue stay open through loading screens while the mod is turned off. |
| `managers/multiplayer/game_session_manager.lua` | `game_session` | Log | Boss Near never plays, and enemies near you never start Combat. |
| `managers/player/human_player.lua` | `player_unit` | Nothing | Disables never start Combat, and nothing near you is read while the camera follows no player. |
| `managers/player/human_player.lua` | `is_human_controlled` | Log | Spectating never plays for a teammate, and bosses are not read while one targets a teammate. |
| `managers/player/player_game_states/camera_handler.lua` | `is_observing` | Log | Spectating never plays. |
| `managers/player/player_game_states/camera_handler.lua` | `camera_follow_unit` | Log | Combat, Boss Near, and Spectating never play. |
| `managers/player/player_game_states/human_gameplay.lua` | `camera_handler` | Nothing | Spectating never plays, and fights are followed around your own character only. |
| `managers/player/player_unit_spawn_manager.lua` | `is_player_unit` | Log | Combat, Boss Near, and Spectating never play. |
| `managers/player/player_unit_spawn_manager.lua` | `owner` | Log | Spectating never plays, and bosses are not read while one targets anyone but you. |
| `network_lookup/network_constants.lua` | `invalid_game_object_id` | Nothing | Enemies with no target count as after your team. |

### Bosses, enemies, and hits

| Game file | What the mod uses | Noticed by | When it is gone |
|---|---|---|---|
| `extension_systems/boss/boss_extension.lua` | `boss_encounter_start`, `boss_encounter_end` | Nothing | Boss never plays, or never ends. |
| `extension_systems/boss/boss_extension.lua` | `_breed` | Nothing | Boss plays for every kind of boss, and has no override folders for single bosses. |
| `extension_systems/boss/boss_extension.lua` | `is_weakened` | Log | Boss Near never plays, and Boss counts a weakened monstrosity as any other. |
| `managers/event/event_manager.lua` | `register` | Message | Boss never plays. Boss Near still does. |
| `managers/event/event_manager.lua` | `unregister` | Log | The mod stays registered for the boss events after it is unloaded. |
| `extension_systems/unit_data/minion_unit_data_extension.lua` | `breed` | Log | Boss Near never plays. |
| `settings/breed/breeds/` | `name` | Nothing | Boss and Boss Near have no override folders for single bosses. |
| `settings/breed/breeds/` | `tags` | Log | Boss Near never plays, and enemies near you never start Combat. |
| `extension_systems/unit_templates/minion_unit_template.lua` | `target_unit_id` | Nothing | Enemies near you never start Combat. |
| `extension_systems/unit_templates/minion_unit_template.lua` | `group_id` | Nothing | Horde never plays with Horde Detection set to Enemies Near. |
| `extension_systems/group/group_system.lua` | `GroupSystem`, `start_group_sfx` | Message | Horde never plays with Horde Detection set to Enemies Near. |
| `extension_systems/group/group_system.lua` | `_remove_group`, `destroy` | Message | The mod keeps the kinds of groups that are gone. |
| `managers/attack_report/attack_report_manager.lua` | `AttackReportManager`, `add_attack_result` | Message | Hits never start Combat. |
| `settings/damage/damage_profile_templates.lua` | `name` | Nothing | A barrel's damage counts as a hit. |
| `extension_systems/fx/player_unit_fx_extension.lua` | `PlayerUnitFxExtension`, `trigger_exclusive_wwise_event` | Message | Dodges never start Combat. |
| `extension_systems/fx/player_unit_fx_extension.lua` | `_unit` | Nothing | The same. |
| `extension_systems/suppression/player_suppression_extension.lua` | `PlayerSuppressionExtension`, `add_suppression`, `rpc_player_suppressed` | Message | Suppression never starts Combat where the game uses that function. |
| `extension_systems/suppression/player_suppression_extension.lua` | `_num_suppression_hits` | Log | Suppression never starts Combat. |
| `extension_systems/suppression/player_suppression_extension.lua` | `_unit` | Nothing | The same. |
| `extension_systems/unit_data/player_unit_data_extension.lua` | `read_component` | Log | Disables never start Combat for the players this machine runs. |
| `extension_systems/unit_data/player_husk_data_extension.lua` | `read_component` | Log | Disables never start Combat for the other players. |
| `extension_systems/unit_data/player_unit_data_component_config.lua` | `disabled_character_state` | Nothing | Disables never start Combat for the players this machine runs. |
| `extension_systems/unit_data/player_unit_data_component_config.lua` | `is_disabled`, `disabling_unit`, `disabling_type` | Log | The same. |
| `extension_systems/unit_data/player_husk_hud_data_component_config.lua` | `disabled_character_state` | Nothing | Disables never start Combat for the other players. |
| `extension_systems/unit_data/player_husk_hud_data_component_config.lua` | `is_disabled`, `disabling_unit`, `disabling_type` | Log | The same. |

### Menus, cutscenes, dialogue, and voice chat

| Game file | What the mod uses | Noticed by | When it is gone |
|---|---|---|---|
| `extension_systems/cinematic_scene/cinematic_scene_system.lua` | `current_cinematic_name` | Nothing | No override folders for single cutscenes. |
| `extension_systems/dialogue/dialogue_system.lua` | `playing_dialogues_array` | Log | Lower for Dialogue stops. |
| `extension_systems/dialogue/dialogue_system.lua` | `dialogue_system_subtitle` | Log | Lower for Dialogue stops on screens with lines of their own. |
| `extension_systems/dialogue/dialogue_system.lua` | `category`, `is_audible` | Nothing | Lower for Dialogue counts lines that it leaves out now. |
| `extension_systems/dialogue/dialogue_system.lua` | `dialogue_timer`, `speaker_name`, `currently_playing_subtitle`, `wwise_route` | Nothing | Only the `[dialogue]` lines in the log change. |
| `extension_systems/dialogue/dialogue_system_subtitle.lua` | `playing_audible_localized_dialogues_array` | Log | Lower for Dialogue stops on screens with lines of their own. |
| `extension_systems/mission_objective/mission_objective_system.lua` | `objective_event_type` | Nothing | The mod learns an event's category a moment late. |
| `managers/chat/chat_manager.lua` | `connected_voip_channels`, `participants` | Log | Lower for Voice Chat stops. |
| `managers/chat/chat_manager.lua` | `is_speaking` | Nothing | Lower for Voice Chat stops. |
| `managers/chat/chat_manager.lua` | `is_muted_for_me`, `is_current_user` | Nothing | Muted players, or you, lower the music too. |
| `managers/ui/ui_manager.lua` | `active_views` | Log | Lower for Dialogue stops, and Menu has no override folders for single menus. |
| `managers/ui/ui_manager.lua` | `view_instance` | Log | Lower for Dialogue stops while a menu is open. |
| `ui/views/base_view.lua` | `dialogue_system` | Log | Lower for Dialogue stops while a menu is open. |
| `ui/views/views.lua` | `wwise_states`, `options` | Nothing | Menu has no override folders for single menus. |

### The mod's texts on screen

| Game file | What the mod uses | Noticed by | When it is gone |
|---|---|---|---|
| `managers/ui/ui_manager.lua` | `ui_constant_elements` | Log | No on-screen messages and no debug overlay. The player gets one DMF error for both. |
| `managers/ui/ui_constant_elements.lua` | `_setup_visiblity_groups`, `_elements`, `_elements_array`, `_elements_hud_scale_lookup` | Log | The same. |
| `managers/ui/ui_constant_elements.lua` | `render_settings`, `scale` | Nothing | Long messages are cut at the wrong width when the HUD Scale is changed. |
| `managers/ui/ui_constant_elements.lua` | `ui_renderer` | DMF error | Turning the messages or the overlay off fails. |
| `managers/ui/ui_constant_elements.lua` | `_visibility_groups`, `visible_elements`, `_visibility_group_parameters` | Nothing | The mod's entries stay in the game's lists after a text is turned off. |
| `managers/ui/ui_constant_elements.lua` | `_current_group_name` | Nothing | A new text shows until the next change of screen, even where it is hidden otherwise. |
| `ui/constant_elements/constant_element_base.lua` | `ConstantElementBase`, `init`, `_widgets_by_name` | Log | No on-screen messages and no debug overlay. |
| `ui/constant_elements/constant_element_base.lua` | `update` | Nothing | The mod's call fails inside the game's own UI update. |
| `ui/constant_elements/constant_element_base.lua` | `destroy` | Nothing | The element is dropped without being cleaned up. |
| `ui/constant_elements/constant_element_base.lua` | `_update_scenegraph` | Nothing | The messages are placed as on a screen of 1920 by 1080. |
| `foundation/utilities/class.lua` | `class` | Log | No on-screen messages and no debug overlay. |
| `managers/ui/ui_widget.lua` | `create_definition` | Log | The same. |
| `managers/ui/ui_passes.lua` | `rect`, `texture_uv`, `text` | Log | The same. |
| `settings/ui/ui_workspace_settings.lua` | `screen` | Log | No debug overlay. For the messages, not tried. |
| `managers/ui/ui_renderer.lua` | `text_size` | Log | The on-screen messages stay empty. |
| `managers/ui/ui_renderer.lua` | `styled_text_size` | Log | The debug overlay is drawn only in part. |
| `global_tables.lua` | `RESOLUTION_LOOKUP`, `width` | Log | The on-screen messages stay empty. |
| `global_tables.lua` | `scale` | Nothing | No difference, since the game hands each element its scale. |
| `managers/ui/ui_font_manager.lua` | `data_by_type`, `_font_definitions`, `path` | Log | No on-screen messages and no debug overlay. |
| `managers/ui/ui_font_manager.lua` | `render_flags` | Nothing | Not tried. |
| `managers/ui/ui_fonts_definitions.lua` | The table of fonts | Log | Song names show only the letters of the game's own fonts. |
| `managers/ui/ui_fonts_definitions.lua` | `base_path`, `custom_font` | Log | No on-screen messages and no debug overlay. |
| `managers/ui/ui_fonts_definitions.lua` | `locale_specific_fonts`, `FontTypes` | Log | Song names in Japanese, Korean, or Chinese letters show as empty boxes. |
| `managers/ui/ui_fonts_definitions.lua` | `sans_serif`, `package` | Nothing | The same. |
| `managers/ui/ui_fonts_definitions.lua` | `proxima_nova_medium`, `proxima_nova_bold`, `machine_medium`, `mono_tide_medium` | Log | Drawing the texts in that font fails. |
| `foundation/managers/package/package_manager.lua` | `load` | Log | Song names in Japanese, Korean, or Chinese letters show as empty boxes. |
| `managers/input/input_utils.lua` | `apply_color_to_input_text` | Log | The tooltips in the mod options have no color. |
| `foundation/utilities/color.lua` | `terminal_text_warning_light` | Log | The same. |

### The list of folder names

These files feed only `folder-names.txt`. A row marked Log leaves out the names that come from the file, and `diagnostic.log` says which, such as Event kinds. A row marked Nothing leaves them incomplete.

| Game file | What the mod uses | Noticed by | When it is gone |
|---|---|---|---|
| `managers/localization/localization_manager.lua` | `exists`, `localize` | Log | Every group with the game's names is left out. |
| `settings/zones/zones.lua` | The zones by code | Log | Missions is left out. |
| `settings/zones/zones.lua` | `name` | Nothing | Missions stand under the zone's code. |
| `settings/mission/templates/` | `zone_id`, `objectives` | Log | Missions, or Event kinds and Mortis Trials, are left out. |
| `settings/mission/templates/` | `mission_name`, `cinematics`, `wwise_state` | Nothing | Missions have no names, no cutscene is listed, or the hub's own missions are listed. |
| `settings/circumstance/templates/` | `ui`, `display_name` | Nothing | Circumstances have no names. |
| `settings/circumstance/templates/havoc_circumstance_template.lua` | Havoc's conditions by code | Log | Havoc conditions is left out. |
| `settings/havoc_settings.lua` | `circumstances_per_theme` | Log | Havoc conditions is left out. |
| `settings/live_event/` | `name` | Nothing | Live events have no names. |
| `settings/breed/breeds.lua` | The breeds by code | Log | Bosses is left out. |
| `settings/breed/breeds/` | `tags` | Log | Bosses is left out. |
| `settings/breed/breeds/` | `is_boss`, `display_name` | Nothing | No boss is listed, or the bosses have no names. |
| `settings/mission_objective/mission_objective_templates.lua` | The objectives by group | Log | Event kinds and Mortis Trials are left out. |
| `settings/mission_objective/templates/` | `objectives` | Log | Event kinds and Mortis Trials are left out. |
| `settings/mission_objective/templates/` | `music_wwise_state` | Nothing | Event kinds and Mortis Trials lack the event kinds. |
| `settings/cinematic_scene/cinematic_scene_templates.lua` | The cutscenes by name | Log | Cutscenes is left out. |
| `settings/cinematic_scene/templates/` | `music` | Nothing | No cutscene is listed. |

### The engine and its sounds

These parts have no file in the game's source, since the engine and the sound files hold them.

| Part | Noticed by | When it is gone |
|---|---|---|
| `Application.user_setting`, `Wwise.set_state`, `Wwise.set_parameter`, `WwiseWorld.get_global_parameter`, `WwiseWorld.is_playing`, `WwiseWorld.pause_event`, `WwiseWorld.resume_event`, `WwiseWorld.stop_event`, `WwiseWorld.trigger_resource_event` | Message | What the player hears is in the [table in development.md](development.md#checking-the-games-code). |
| `GameSession.has_game_object_field`, `GameSession.game_object_field` | Log | Boss Near never plays, and enemies near you never start Combat. |
| `Unit.world_position`, `Vector3.distance` | Log | Boss Near never plays, or enemies near you and hits never start Combat. |
| `Unit.alive` | Log | Hits and disables never start Combat. |
| The material `content/ui/materials/gradients/gradient_horizontal` | Nothing | Not tried. |

The mod tells these sounds by their names, and keeps the names in the file given here:

| Sounds | Kept in | Noticed by | When one has a new name |
|---|---|---|---|
| `events/music/play_exploration` | `SUPPRESSED_MUSIC_EVENT_PATTERNS` in `suppression.lua` | Nothing | It plays under songs. |
| `events/cinematics/play_` with `music` in the name | `CUTSCENE_EVENT_PREFIX` in `suppression.lua` | Nothing | A cutscene's music plays under songs. |
| `events/cinematics/play_mission_intro_stinger` | `INTRO_STINGER_EVENT` in `suppression.lua` | Nothing | The stinger plays under the Mission Intro song. |
| The sounds left out of the log, such as `events/minions/` | `NOISE_PATTERNS` in `event_probe.lua` | Nothing | The log has more `[probe] new event` lines. |

## The values the mod interprets

The mod knows what each of these values means, so a new one needs a change to the list named under Kept in. Noticed by is about a new value. A value that the game no longer has, or has renamed, is not noticed. The two exceptions are the tags in `breed_settings.lua` and the groups in `constant_element_visibility_groups.lua`, whose absence is logged.

| Game file | What the mod uses | Kept in | Noticed by | What a new one does |
|---|---|---|---|---|
| `settings/wwise_game_sync/wwise_game_sync_settings.lua` | `None`, `title`, `main_menu`, `character_creation`, `loading`, `mission_loading`, `mission_briefing`, `mission_intro`, `mission`, `mission_board`, `mission_ready`, `loadout`, `loadout_ready`, `cinematic`, `victory`, `defeat`, `game_score_win`, `game_score_lose`, `credits` | `KNOWN_GAME_STATES` in `context.lua`, and the lists above it | Log | It names no situation, as [Unknown values](wwise-states-and-events.md#unknown-values) explains. |
| `settings/cinematic_scene/templates/` | `cinematic`, `cinematic_pot` | `CUTSCENE_GAME_STATES` in `context.lua` | Log | The same, so Cutscene does not play. |
| `settings/wwise_game_sync/wwise_game_sync_settings.lua` | `normal`, `horde_low`, `horde_high`, `boss`, `no_combat`, `low_combat`, `med_combat`, `high_combat`, `safe_room`, `extraction` | `KNOWN_COMBAT_STATES` in `context.lua` | Log | The game's music plays in place of the lower situations, as [Unknown values](wwise-states-and-events.md#unknown-values) explains. |
| `settings/wwise_game_sync/wwise_game_sync_settings.lua` | `last_man_standing`, `escape_event` | `LAST_MAN_STANDING` and `event_kind_plays` in `context.lua` | Nothing | It plays Event, as every other value of the group does. |
| `settings/wwise_game_sync/wwise_game_sync_settings.lua` | `hub` | `resolve` in `context.lua` | Nothing | A new zone counts as an ordinary mission. |
| `extension_systems/mission_objective/utilities/mission_objective_base.lua` | `end_event` | `event_is_end` in `context.lua` | Nothing | An event of any other category counts as a mid event. |
| `managers/wwise_game_sync/wwise_state_groups/wwise_state_group_event_intensity.lua` | `high`, `low` | `INTENSITIES` in `context.lua` | Nothing | Event plays with its own effects, not those for high or low intensity. |
| `settings/mission/templates/` | `operations` | `read_mission` in `context.lua` | Nothing | A new mission type counts as an ordinary mission. |
| `settings/mission/templates/` | `expedition`, `survival` | `TEMPLATE_MODES` in `context.lua` | Nothing | A new game mode counts as an ordinary mission, and has no override folder. |
| `settings/mission/templates/` | `horde_mode` | `MORTIS_TRIALS_ZONE` in `context.lua` | Nothing | Another zone does not play the Mortis Trials situations. |
| `settings/mission/templates/` | `tg_shooting_range` | `MEAT_GRINDER_MISSION` in `context.lua` | Nothing | Another training area plays Explore and Combat. |
| `settings/circumstance/templates/` | `default`, `hub_` | `NO_CIRCUMSTANCE` in `circumstances.lua` and `folder_names.lua`, `HUB_CODE_PREFIX` in `folder_names.lua` | Nothing | It counts as a circumstance, and `folder-names.txt` lists it. |
| `settings/circumstance/templates/` | `loc_circumstance_more_hordes_title`, `loc_circumstance_more_monsters_title`, `loc_circumstance_more_specials_title`, `loc_circumstance_more_witches_title` | `UNFINISHED_TEXTS` in `folder_names.lua` | Nothing | `folder-names.txt` shows an unfinished text of the game. |
| `settings/mission_objective/templates/` | `common` | `SHARED_OBJECTIVES` in `folder_names.lua` | Nothing | `folder-names.txt` lacks `(any mission)` beside the group's event kinds. |
| `settings/mission_objective/templates/` | `objective_`, then a mission's code | `OBJECTIVE_PREFIX` in `folder_names.lua` | Nothing | `folder-names.txt` names both missions beside an event kind of one of two missions that share their objectives. |
| `settings/cinematic_scene/templates/` | `hub_location_intro_` | `FIRST_VISIT_PREFIX` in `folder_names.lua` | Nothing | `folder-names.txt` lists cutscenes that never play. |
| `settings/cinematic_scene/cinematic_scene_settings.lua` | `none` | `cutscene_name` in `context.lua` | Nothing | It counts as a cutscene's name. |
| `settings/breed/breed_settings.lua` | `witch`, `lord`, `captain`, `cultist_captain`, `monster` | `TAGS` in `boss_kinds.lua`, `OPT_IN_BOSS_SETTINGS` in `context.lua` | Nothing | A boss with only a new tag plays Boss, but never Boss Near. |
| `settings/breed/breed_settings.lua` | `minion` | `read_enemies_from_game` in `enemies.lua` | Nothing | Enemies without this tag never start Combat. |
| `managers/pacing/horde_pacing/templates/` | `play_horde_group_sfx_` | `GROUP_KINDS` in `hordes.lua` | Log | The group counts as no horde with Horde Detection set to Enemies Near. |
| `managers/terror_event/terror_event_nodes.lua` | `play_minion_terror_event_group_sfx_` | `GROUP_KINDS` in `hordes.lua` | Log | The group counts as no event's horde. |
| `managers/pacing/monster_pacing/templates/` | `play_minion_group_sfx_elite_patrole_` | `GROUP_KINDS` in `hordes.lua` | Log | The log names the group `other`. |
| `settings/mutator/templates/` | `play_chaos_hound_group_sound` | `GROUP_KINDS` in `hordes.lua` | Log | The log names the group `other`. |
| `managers/pacing/horde_pacing/templates/` | `play_signal_horde_poxwalkers_2d`, `play_minion_horde_poxwalker_ambush_2d`, `play_signal_horde_poxwalkers_3d`, `play_minion_horde_poxwalker_ambush_3d` | `HORNS` in `hordes.lua` | Nothing | The debug overlay does not show the horn. |
| `settings/terror_event/terror_event_templates/` | `play_mid_event_horde_signal` | `HORNS` in `hordes.lua` | Nothing | The debug overlay does not show the horn. |
| `settings/damage/attack_settings.lua` | `melee`, `push`, `door_smash`, `shout`, `incapacitating_pounce`, `incapacitating_grab`, `ranged`, `explosion`, `arc`, `incapacitating_net` | `KINDS` in `hits.lua` | Nothing | The hit counts as both melee and ranged. |
| `settings/damage/attack_settings.lua` | `dodged` | `HARMLESS_RESULT` in `hits.lua` | Nothing | An attack with a new result counts as a hit. |
| `settings/damage/damage_profiles/` | `barrel_explosion`, `barrel_explosion_close`, `fire_barrel_explosion`, `fire_barrel_explosion_close`, `liquid_area_fire_burning_barrel`, `promethium_barrel_explosion`, `promethium_barrel_explosion_close` | `LEVEL_DAMAGE_PROFILES` in `hits.lua` | Nothing | A new barrel's damage counts as a hit. |
| `settings/sound/player_character_sound_event_aliases.lua` | `play_player_dodge_melee_success`, `play_player_dodge_melee_success_specials` | `DODGE_SOUNDS` in `hits.lua` | Nothing | A dodge with a new sound does not start Combat. |
| `extension_systems/suppression/player_suppression_extension.lua` | `NUM_HITS_FOR_LOW_SUPPRESSION` | `SUPPRESSED_HITS` in `hits.lua` | Nothing | With a new number, Combat starts before or after the game counts a player as suppressed. |
| `settings/dialogue/dialogue_category_config.lua` | `vox_prio_0`, `vox_prio_1`, `conversations_prio_0`, `chorus_vo_prio_1`, `npc_prio_0`, `enemy_story_vo`, `cutscene`, `cutscene_prio_high` | `LOWERING_CATEGORIES` in `dialogue.lua` | Nothing | Lines of a new category do not lower the music. |
| `settings/options/sound_settings.lua` | `sound_settings`, `options_music_slider`, `option_master_slider` | `MUSIC_SLIDER` in `vanilla_volume.lua`, `read_sliders` in `audio_client.lua` | Nothing | A renamed slider counts as 100, and Vanilla Music Volume has no effect. |
| `ui/constant_elements/constant_element_visibility_groups.lua` | `tactical_overlay`, `cutscene`, `mission_lobby`, `end_of_round`, `in_view`, `in_hub_view`, `in_hub`, `in_loading`, `skippable_cinematic`, `in_mission`, `default` | `VISIBILITY_GROUPS` in `constant_element_slot.lua` | Nothing | The mod's texts are hidden on the new kind of screen. |
| `managers/ui/ui_fonts_definitions.lua` | `ja`, `ko`, `zh-cn`, `zh-tw`, `proxima_nova_bold` | `SCRIPT_LOCALES` and `CYRILLIC_FONT` in `fonts.lua` | Nothing | Letters of a new language's fonts show as empty boxes. |

## The names it passes through

The mod uses these names as they are, so a new one works as an override folder with no change to the mod. Only the docs that list them go out of date, and `check_folder_names.lua` finds what they lack.

| Game file | Names | Example | Listed in |
|---|---|---|---|
| `settings/mission/templates/` | Mission codes | `fm_cargo` | [Missions](override-folders.md#missions) |
| `settings/circumstance/templates/` | Codes of circumstances | `toxic_gas_01` | [Codes](override-folders.md#codes) |
| `settings/circumstance/templates/` | Names that circumstances share | `ventilation_purge_01` | [Shared names](override-folders.md#shared-names) |
| `settings/circumstance/templates/havoc_circumstance_template.lua` | Havoc's conditions | `mutator_havoc_enraged` | [Havoc](override-folders.md#havoc) |
| `settings/havoc_settings.lua` | Havoc's conditions with a theme | `darkness_hunting_grounds_01` | [Havoc](override-folders.md#havoc) |
| `settings/live_event/` | Live events | `rotten_armor` | [Live events](override-folders.md#live-events) |
| `settings/breed/breeds/` | Bosses | `chaos_spawn` | [Bosses](override-folders.md#bosses) |
| `settings/mission_objective/templates/` | Event kinds | `kill_event` | [Event kinds](override-folders.md#event-kinds) |
| `settings/mission_objective/templates/` | The waves of Mortis Trials | `horde_mode_wave` | [Names for a moment](override-folders.md#names-for-a-moment) |
| `settings/cinematic_scene/templates/` | Cutscenes | `path_of_trust_01` | [Cutscenes](override-folders.md#cutscenes) |
| `ui/views/views.lua` | Menus | `mission_board_view` | [Menus](override-folders.md#menus) |
| `settings/wwise_game_sync/wwise_game_sync_settings.lua` | Kinds of menu | `vendor_menu` | [Menus](override-folders.md#menus) |

Two of them still need a change when they come with a new value: a mission in a new game mode needs the mode in `TEMPLATE_MODES`, and a boss with only new tags needs its tag in `TAGS`.
