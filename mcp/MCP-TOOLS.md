# OBS MCP tools

The `tapemydesk` server exposes 171 tools over stdio. Names below are the exact MCP tool names.

## Additional tools (20)

| MCP tool | What it does |
|---|---|
| `obs_batch` | Run ordered, frame-synchronized or parallel OBS requests. Each executed step has an OBS status. Serial failures can leave earlier edits applied. |
| `obs_call` | Call an exact WebSocket request by name, including newer requests advertised by the connected app. Use obs_search for documented field names. |
| `obs_status` | Inspect program and preview scenes, inputs, video, active outputs and performance in one read. |
| `obs_preview` | Show the current program scene or a named source as an MCP image. The default is a 960-pixel-wide JPEG. |
| `obs_search` | Search protocol requests, event names, categories, descriptions and enums offline. An exact name returns all fields and restrictions. |
| `obs_subscribe_events` | Replace this MCP session’s event subscription. Ordinary groups are enabled initially. Add InputVolumeMeters or SceneItemTransformChanged for high-rate updates. An empty list pauses events. |
| `obs_read_events` | Read up to 512 buffered events from this MCP session. Pass nextCursor as after on the next call. missed indicates overwritten history. |
| `obs_source_properties` | Discover editable property names, ranges and device choices for a source, optionally a named filter. |
| `obs_encoder_types` | List available encoder IDs, display names and codecs. |
| `obs_monitor_controls` | Set up an independent 2× HiDPI desktop, inspect its actual source size, record one screen or use `startTogether` with `displayUuids` to record several into separate 4K MP4s with linked controls, pause and flush the footage to the SSD, resume in the same MP4, or reveal the newest saved clip in Finder. Save a full-resolution PNG, configure audio, read cached folder usage and open a scoped Trash confirmation. Recordings use daily folders on the configured recording volume. |
| `obs_frontend_state` | Inspect preview visibility and paths to the last recording, replay and screenshot. |
| `obs_set_preview` | Set frontend preview visibility. |
| `obs_save_collection` | Ask OBS to persist the current scene collection. |
| `obs_list_menu_actions` | Find currently available native OBS menu actions and their enabled and checked states. |
| `obs_trigger_menu_action` | Queue an exact visible menu action from obs_list_menu_actions. A modal dialog may require interaction in OBS. |
| `obs_list_dialog_controls` | Inspect visible OBS Qt dialogs, labels, tabs, choices, buttons and editable fields. IDs last for the lifetime of each widget. Inspect again after navigating. |
| `obs_set_dialog_control` | Operate a visible enabled OBS dialog control by its inspected ID. Click a button, choose an indexed option, or set a text or numeric value. Apply or Cancel with the dialog’s own button. |
| `obs_create_canvas` | Create an additional program canvas with even pixel dimensions. |
| `obs_remove_canvas` | Remove an additional frontend canvas by UUID. |
| `obs_launch` | Open the installed TapeMyDesk.app on this Mac and wait for its authenticated WebSocket server. |

## Canvases (1)

| MCP tool | What it does |
|---|---|
| `obs_get_canvas_list` | Gets an array of canvases in OBS. |

## Config (17)

| MCP tool | What it does |
|---|---|
| `obs_get_persistent_data` | Gets the value of a "slot" from the selected persistent data realm. |
| `obs_set_persistent_data` | Sets the value of a "slot" from the selected persistent data realm. |
| `obs_get_scene_collection_list` | Gets an array of all scene collections |
| `obs_set_current_scene_collection` | Switches to a scene collection. |
| `obs_create_scene_collection` | Creates a new scene collection, switching to it in the process. |
| `obs_get_profile_list` | Gets an array of all profiles |
| `obs_set_current_profile` | Switches to a profile. |
| `obs_create_profile` | Creates a new profile, switching to it in the process |
| `obs_remove_profile` | Removes a profile. If the current profile is chosen, it will change to a different profile first. |
| `obs_get_profile_parameter` | Gets a parameter from the current profile's configuration. |
| `obs_set_profile_parameter` | Sets the value of a parameter in the current profile's configuration. |
| `obs_get_video_settings` | Gets the current video settings. |
| `obs_set_video_settings` | Sets the current video settings. |
| `obs_get_stream_service_settings` | Gets the current stream service settings (stream destination). |
| `obs_set_stream_service_settings` | Sets the current stream service settings (stream destination). |
| `obs_get_record_directory` | Gets the current directory that the record output is set to. |
| `obs_set_record_directory` | Sets the current directory that the record output writes files to. |

## Filters (10)

| MCP tool | What it does |
|---|---|
| `obs_get_source_filter_kind_list` | Gets an array of all available source filter kinds. |
| `obs_get_source_filter_list` | Gets an array of all of a source's filters. |
| `obs_get_source_filter_default_settings` | Gets the default settings for a filter kind. |
| `obs_create_source_filter` | Creates a new filter, adding it to the specified source. |
| `obs_remove_source_filter` | Removes a filter from a source. |
| `obs_set_source_filter_name` | Sets the name of a source filter (rename). |
| `obs_get_source_filter` | Gets the info for a specific source filter. |
| `obs_set_source_filter_index` | Sets the index position of a filter on a source. |
| `obs_set_source_filter_settings` | Sets the settings of a source filter. |
| `obs_set_source_filter_enabled` | Sets the enable state of a source filter. |

## General (8)

| MCP tool | What it does |
|---|---|
| `obs_get_version` | Gets data about the current plugin and RPC version. |
| `obs_get_stats` | Gets statistics about OBS, obs-websocket, and the current session. |
| `obs_broadcast_custom_event` | Broadcasts a `CustomEvent` to all WebSocket clients. Receivers are clients which are identified and subscribed. |
| `obs_call_vendor_request` | Call a request registered to a vendor. |
| `obs_get_hotkey_list` | Gets an array of all hotkey names in OBS. |
| `obs_trigger_hotkey_by_name` | Triggers a hotkey using its name. See `GetHotkeyList`. |
| `obs_trigger_hotkey_by_key_sequence` | Triggers a hotkey using a sequence of keys. |
| `obs_sleep` | Sleeps for a time duration or number of frames. Only available in request batches with types `SERIAL_REALTIME` or `SERIAL_FRAME`. |

## Inputs (28)

| MCP tool | What it does |
|---|---|
| `obs_get_input_list` | Gets an array of all inputs in OBS. |
| `obs_get_input_kind_list` | Gets an array of all available input kinds in OBS. |
| `obs_get_special_inputs` | Gets the names of all special inputs. |
| `obs_create_input` | Creates a new input, adding it as a scene item to the specified scene. |
| `obs_remove_input` | Removes an existing input. |
| `obs_set_input_name` | Sets the name of an input (rename). |
| `obs_get_input_default_settings` | Gets the default settings for an input kind. |
| `obs_get_input_settings` | Gets the settings of an input. |
| `obs_set_input_settings` | Sets the settings of an input. |
| `obs_get_input_mute` | Gets the audio mute state of an input. |
| `obs_set_input_mute` | Sets the audio mute state of an input. |
| `obs_toggle_input_mute` | Toggles the audio mute state of an input. |
| `obs_get_input_volume` | Gets the current volume setting of an input. |
| `obs_set_input_volume` | Sets the volume setting of an input. |
| `obs_get_input_audio_balance` | Gets the audio balance of an input. |
| `obs_set_input_audio_balance` | Sets the audio balance of an input. |
| `obs_get_input_audio_sync_offset` | Gets the audio sync offset of an input. |
| `obs_set_input_audio_sync_offset` | Sets the audio sync offset of an input. |
| `obs_get_input_audio_monitor_type` | Gets the audio monitor type of an input. |
| `obs_set_input_audio_monitor_type` | Sets the audio monitor type of an input. |
| `obs_get_input_audio_tracks` | Gets the enable state of all audio tracks of an input. |
| `obs_set_input_audio_tracks` | Sets the enable state of audio tracks of an input. |
| `obs_get_input_deinterlace_mode` | Gets the deinterlace mode of an input. |
| `obs_set_input_deinterlace_mode` | Sets the deinterlace mode of an input. |
| `obs_get_input_deinterlace_field_order` | Gets the deinterlace field order of an input. |
| `obs_set_input_deinterlace_field_order` | Sets the deinterlace field order of an input. |
| `obs_get_input_properties_list_property_items` | Gets the items of a list property from an input's properties. |
| `obs_press_input_properties_button` | Presses a button in the properties of an input. |

## Media inputs (4)

| MCP tool | What it does |
|---|---|
| `obs_get_media_input_status` | Gets the status of a media input. |
| `obs_set_media_input_cursor` | Sets the cursor position of a media input. |
| `obs_offset_media_input_cursor` | Offsets the current cursor position of a media input by the specified value. |
| `obs_trigger_media_input_action` | Triggers an action on a media input. |

## Outputs (17)

| MCP tool | What it does |
|---|---|
| `obs_get_virtual_cam_status` | Gets the status of the virtualcam output. |
| `obs_toggle_virtual_cam` | Toggles the state of the virtualcam output. |
| `obs_start_virtual_cam` | Starts the virtualcam output. |
| `obs_stop_virtual_cam` | Stops the virtualcam output. |
| `obs_get_replay_buffer_status` | Gets the status of the replay buffer output. |
| `obs_toggle_replay_buffer` | Toggles the state of the replay buffer output. |
| `obs_start_replay_buffer` | Starts the replay buffer output. |
| `obs_stop_replay_buffer` | Stops the replay buffer output. |
| `obs_save_replay_buffer` | Saves the contents of the replay buffer output. |
| `obs_get_last_replay_buffer_replay` | Gets the filename of the last replay buffer save file. |
| `obs_get_output_list` | Gets the list of available outputs. |
| `obs_get_output_status` | Gets the status of an output. |
| `obs_toggle_output` | Toggles the status of an output. |
| `obs_start_output` | Starts an output. |
| `obs_stop_output` | Stops an output. |
| `obs_get_output_settings` | Gets the settings of an output. |
| `obs_set_output_settings` | Sets the settings of an output. |

## Record (9)

| MCP tool | What it does |
|---|---|
| `obs_get_record_status` | Gets the status of the record output. |
| `obs_toggle_record` | Toggles the status of the record output. |
| `obs_start_record` | Starts the record output. |
| `obs_stop_record` | Stops the record output. |
| `obs_toggle_record_pause` | Toggles pause on the record output. |
| `obs_pause_record` | Pauses the record output. |
| `obs_resume_record` | Resumes the record output. |
| `obs_split_record_file` | Splits the current file being recorded into a new file. |
| `obs_create_record_chapter` | Adds a new chapter marker to the file currently being recorded. |

## Scene items (19)

| MCP tool | What it does |
|---|---|
| `obs_get_scene_item_list` | Gets a list of all scene items in a scene. |
| `obs_get_group_scene_item_list` | Basically GetSceneItemList, but for groups. |
| `obs_get_scene_item_id` | Searches a scene for a source, and returns its id. |
| `obs_get_scene_item_source` | Gets the source associated with a scene item. |
| `obs_create_scene_item` | Creates a new scene item using a source. |
| `obs_remove_scene_item` | Removes a scene item from a scene. |
| `obs_duplicate_scene_item` | Duplicates a scene item, copying all transform and crop info. |
| `obs_get_scene_item_transform` | Gets the transform and crop info of a scene item. |
| `obs_set_scene_item_transform` | Sets the transform and crop info of a scene item. |
| `obs_get_scene_item_enabled` | Gets the enable state of a scene item. |
| `obs_set_scene_item_enabled` | Sets the enable state of a scene item. |
| `obs_get_scene_item_locked` | Gets the lock state of a scene item. |
| `obs_set_scene_item_locked` | Sets the lock state of a scene item. |
| `obs_get_scene_item_index` | Gets the index position of a scene item in a scene. |
| `obs_set_scene_item_index` | Sets the index position of a scene item in a scene. |
| `obs_get_scene_item_blend_mode` | Gets the blend mode of a scene item. |
| `obs_set_scene_item_blend_mode` | Sets the blend mode of a scene item. |
| `obs_get_scene_item_private_settings` | Read internal settings on an existing SceneItem. |
| `obs_set_scene_item_private_settings` | Merge private settings into an existing SceneItem. |

## Scenes (11)

| MCP tool | What it does |
|---|---|
| `obs_get_scene_list` | Gets an array of scenes in OBS. |
| `obs_get_group_list` | Gets an array of all groups in OBS. |
| `obs_get_current_program_scene` | Gets the current program scene. |
| `obs_set_current_program_scene` | Sets the current program scene. |
| `obs_get_current_preview_scene` | Gets the current preview scene. |
| `obs_set_current_preview_scene` | Sets the current preview scene. |
| `obs_create_scene` | Creates a new scene in OBS. |
| `obs_remove_scene` | Removes a scene from OBS. |
| `obs_set_scene_name` | Sets the name of a scene (rename). |
| `obs_get_scene_scene_transition_override` | Gets the scene transition overridden for a scene. |
| `obs_set_scene_scene_transition_override` | Sets the scene transition overridden for a scene. |

## Sources (5)

| MCP tool | What it does |
|---|---|
| `obs_get_source_active` | Gets the active and show state of a source. |
| `obs_get_source_screenshot` | Gets a Base64-encoded screenshot of a source. |
| `obs_save_source_screenshot` | Saves a screenshot of a source to the filesystem. |
| `obs_get_source_private_settings` | Read internal settings on an existing Source. |
| `obs_set_source_private_settings` | Merge private settings into an existing Source. |

## Stream (5)

| MCP tool | What it does |
|---|---|
| `obs_get_stream_status` | Gets the status of the stream output. |
| `obs_toggle_stream` | Toggles the status of the stream output. |
| `obs_start_stream` | Starts the stream output. |
| `obs_stop_stream` | Stops the stream output. |
| `obs_send_stream_caption` | Sends CEA-608 caption text over the stream output. |

## Transitions (9)

| MCP tool | What it does |
|---|---|
| `obs_get_transition_kind_list` | Gets an array of all available transition kinds. |
| `obs_get_scene_transition_list` | Gets an array of all scene transitions in OBS. |
| `obs_get_current_scene_transition` | Gets information about the current scene transition. |
| `obs_set_current_scene_transition` | Sets the current scene transition. |
| `obs_set_current_scene_transition_duration` | Sets the duration of the current scene transition, if it is not fixed. |
| `obs_set_current_scene_transition_settings` | Sets the settings of the current scene transition. |
| `obs_get_current_scene_transition_cursor` | Gets the cursor position of the current scene transition. |
| `obs_trigger_studio_mode_transition` | Triggers the current scene transition. Same functionality as the `Transition` button in studio mode. |
| `obs_set_tbar_position` | Sets the position of the TBar. |

## User interface (8)

| MCP tool | What it does |
|---|---|
| `obs_get_studio_mode_enabled` | Gets whether studio is enabled. |
| `obs_set_studio_mode_enabled` | Enables or disables studio mode |
| `obs_open_input_properties_dialog` | Opens the properties dialog of an input. |
| `obs_open_input_filters_dialog` | Opens the filters dialog of an input. |
| `obs_open_input_interact_dialog` | Opens the interact dialog of an input. |
| `obs_get_monitor_list` | Gets a list of connected monitors and information about them. |
| `obs_open_video_mix_projector` | Opens a projector for a specific output video mix. |
| `obs_open_source_projector` | Opens a projector for a source. |
