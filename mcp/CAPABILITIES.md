# OBS control inventory

OBS Studio commit `6b65810` pins obs-websocket commit `e28f849`. The following inventory comes from its machine-readable protocol. Availability also depends on loaded plug-ins, macOS permissions, configuration, and active outputs.

## Operations

### Canvases

- `GetCanvasList` — Gets an array of canvases in OBS.

### Config

- `GetPersistentData` — Gets the value of a "slot" from the selected persistent data realm.
- `SetPersistentData` — Sets the value of a "slot" from the selected persistent data realm.
- `GetSceneCollectionList` — Gets an array of all scene collections
- `SetCurrentSceneCollection` — Switches to a scene collection.
- `CreateSceneCollection` — Creates a new scene collection, switching to it in the process.
- `GetProfileList` — Gets an array of all profiles
- `SetCurrentProfile` — Switches to a profile.
- `CreateProfile` — Creates a new profile, switching to it in the process
- `RemoveProfile` — Removes a profile. If the current profile is chosen, it will change to a different profile first.
- `GetProfileParameter` — Gets a parameter from the current profile's configuration.
- `SetProfileParameter` — Sets the value of a parameter in the current profile's configuration.
- `GetVideoSettings` — Gets the current video settings.
- `SetVideoSettings` — Sets the current video settings.
- `GetStreamServiceSettings` — Gets the current stream service settings (stream destination).
- `SetStreamServiceSettings` — Sets the current stream service settings (stream destination).
- `GetRecordDirectory` — Gets the current directory that the record output is set to.
- `SetRecordDirectory` — Sets the current directory that the record output writes files to.

### Filters

- `GetSourceFilterKindList` — Gets an array of all available source filter kinds.
- `GetSourceFilterList` — Gets an array of all of a source's filters.
- `GetSourceFilterDefaultSettings` — Gets the default settings for a filter kind.
- `CreateSourceFilter` — Creates a new filter, adding it to the specified source.
- `RemoveSourceFilter` — Removes a filter from a source.
- `SetSourceFilterName` — Sets the name of a source filter (rename).
- `GetSourceFilter` — Gets the info for a specific source filter.
- `SetSourceFilterIndex` — Sets the index position of a filter on a source.
- `SetSourceFilterSettings` — Sets the settings of a source filter.
- `SetSourceFilterEnabled` — Sets the enable state of a source filter.

### General

- `GetVersion` — Gets data about the current plugin and RPC version.
- `GetStats` — Gets statistics about OBS, obs-websocket, and the current session.
- `BroadcastCustomEvent` — Broadcasts a `CustomEvent` to all WebSocket clients. Receivers are clients which are identified and subscribed.
- `CallVendorRequest` — Call a request registered to a vendor.
- `GetHotkeyList` — Gets an array of all hotkey names in OBS.
- `TriggerHotkeyByName` — Triggers a hotkey using its name. See `GetHotkeyList`.
- `TriggerHotkeyByKeySequence` — Triggers a hotkey using a sequence of keys.
- `Sleep` — Sleeps for a time duration or number of frames. Only available in request batches with types `SERIAL_REALTIME` or `SERIAL_FRAME`.

### Inputs

- `GetInputList` — Gets an array of all inputs in OBS.
- `GetInputKindList` — Gets an array of all available input kinds in OBS.
- `GetSpecialInputs` — Gets the names of all special inputs.
- `CreateInput` — Creates a new input, adding it as a scene item to the specified scene.
- `RemoveInput` — Removes an existing input.
- `SetInputName` — Sets the name of an input (rename).
- `GetInputDefaultSettings` — Gets the default settings for an input kind.
- `GetInputSettings` — Gets the settings of an input.
- `SetInputSettings` — Sets the settings of an input.
- `GetInputMute` — Gets the audio mute state of an input.
- `SetInputMute` — Sets the audio mute state of an input.
- `ToggleInputMute` — Toggles the audio mute state of an input.
- `GetInputVolume` — Gets the current volume setting of an input.
- `SetInputVolume` — Sets the volume setting of an input.
- `GetInputAudioBalance` — Gets the audio balance of an input.
- `SetInputAudioBalance` — Sets the audio balance of an input.
- `GetInputAudioSyncOffset` — Gets the audio sync offset of an input.
- `SetInputAudioSyncOffset` — Sets the audio sync offset of an input.
- `GetInputAudioMonitorType` — Gets the audio monitor type of an input.
- `SetInputAudioMonitorType` — Sets the audio monitor type of an input.
- `GetInputAudioTracks` — Gets the enable state of all audio tracks of an input.
- `SetInputAudioTracks` — Sets the enable state of audio tracks of an input.
- `GetInputDeinterlaceMode` — Gets the deinterlace mode of an input.
- `SetInputDeinterlaceMode` — Sets the deinterlace mode of an input.
- `GetInputDeinterlaceFieldOrder` — Gets the deinterlace field order of an input.
- `SetInputDeinterlaceFieldOrder` — Sets the deinterlace field order of an input.
- `GetInputPropertiesListPropertyItems` — Gets the items of a list property from an input's properties.
- `PressInputPropertiesButton` — Presses a button in the properties of an input.

### Media Inputs

- `GetMediaInputStatus` — Gets the status of a media input.
- `SetMediaInputCursor` — Sets the cursor position of a media input.
- `OffsetMediaInputCursor` — Offsets the current cursor position of a media input by the specified value.
- `TriggerMediaInputAction` — Triggers an action on a media input.

### Outputs

- `GetVirtualCamStatus` — Gets the status of the virtualcam output.
- `ToggleVirtualCam` — Toggles the state of the virtualcam output.
- `StartVirtualCam` — Starts the virtualcam output.
- `StopVirtualCam` — Stops the virtualcam output.
- `GetReplayBufferStatus` — Gets the status of the replay buffer output.
- `ToggleReplayBuffer` — Toggles the state of the replay buffer output.
- `StartReplayBuffer` — Starts the replay buffer output.
- `StopReplayBuffer` — Stops the replay buffer output.
- `SaveReplayBuffer` — Saves the contents of the replay buffer output.
- `GetLastReplayBufferReplay` — Gets the filename of the last replay buffer save file.
- `GetOutputList` — Gets the list of available outputs.
- `GetOutputStatus` — Gets the status of an output.
- `ToggleOutput` — Toggles the status of an output.
- `StartOutput` — Starts an output.
- `StopOutput` — Stops an output.
- `GetOutputSettings` — Gets the settings of an output.
- `SetOutputSettings` — Sets the settings of an output.

### Record

- `GetRecordStatus` — Gets the status of the record output.
- `ToggleRecord` — Toggles the status of the record output.
- `StartRecord` — Starts the record output.
- `StopRecord` — Stops the record output.
- `ToggleRecordPause` — Toggles pause on the record output.
- `PauseRecord` — Pauses the record output.
- `ResumeRecord` — Resumes the record output.
- `SplitRecordFile` — Splits the current file being recorded into a new file.
- `CreateRecordChapter` — Adds a new chapter marker to the file currently being recorded.

### Scene Items

- `GetSceneItemList` — Gets a list of all scene items in a scene.
- `GetGroupSceneItemList` — Basically GetSceneItemList, but for groups.
- `GetSceneItemId` — Searches a scene for a source, and returns its id.
- `GetSceneItemSource` — Gets the source associated with a scene item.
- `CreateSceneItem` — Creates a new scene item using a source.
- `RemoveSceneItem` — Removes a scene item from a scene.
- `DuplicateSceneItem` — Duplicates a scene item, copying all transform and crop info.
- `GetSceneItemTransform` — Gets the transform and crop info of a scene item.
- `SetSceneItemTransform` — Sets the transform and crop info of a scene item.
- `GetSceneItemEnabled` — Gets the enable state of a scene item.
- `SetSceneItemEnabled` — Sets the enable state of a scene item.
- `GetSceneItemLocked` — Gets the lock state of a scene item.
- `SetSceneItemLocked` — Sets the lock state of a scene item.
- `GetSceneItemIndex` — Gets the index position of a scene item in a scene.
- `SetSceneItemIndex` — Sets the index position of a scene item in a scene.
- `GetSceneItemBlendMode` — Gets the blend mode of a scene item.
- `SetSceneItemBlendMode` — Sets the blend mode of a scene item.

### Scenes

- `GetSceneList` — Gets an array of scenes in OBS.
- `GetGroupList` — Gets an array of all groups in OBS.
- `GetCurrentProgramScene` — Gets the current program scene.
- `SetCurrentProgramScene` — Sets the current program scene.
- `GetCurrentPreviewScene` — Gets the current preview scene.
- `SetCurrentPreviewScene` — Sets the current preview scene.
- `CreateScene` — Creates a new scene in OBS.
- `RemoveScene` — Removes a scene from OBS.
- `SetSceneName` — Sets the name of a scene (rename).
- `GetSceneSceneTransitionOverride` — Gets the scene transition overridden for a scene.
- `SetSceneSceneTransitionOverride` — Sets the scene transition overridden for a scene.

### Sources

- `GetSourceActive` — Gets the active and show state of a source.
- `GetSourceScreenshot` — Gets a Base64-encoded screenshot of a source.
- `SaveSourceScreenshot` — Saves a screenshot of a source to the filesystem.

### Stream

- `GetStreamStatus` — Gets the status of the stream output.
- `ToggleStream` — Toggles the status of the stream output.
- `StartStream` — Starts the stream output.
- `StopStream` — Stops the stream output.
- `SendStreamCaption` — Sends CEA-608 caption text over the stream output.

### Transitions

- `GetTransitionKindList` — Gets an array of all available transition kinds.
- `GetSceneTransitionList` — Gets an array of all scene transitions in OBS.
- `GetCurrentSceneTransition` — Gets information about the current scene transition.
- `SetCurrentSceneTransition` — Sets the current scene transition.
- `SetCurrentSceneTransitionDuration` — Sets the duration of the current scene transition, if it is not fixed.
- `SetCurrentSceneTransitionSettings` — Sets the settings of the current scene transition.
- `GetCurrentSceneTransitionCursor` — Gets the cursor position of the current scene transition.
- `TriggerStudioModeTransition` — Triggers the current scene transition. Same functionality as the `Transition` button in studio mode.
- `SetTBarPosition` — Sets the position of the TBar.

### Ui

- `GetStudioModeEnabled` — Gets whether studio is enabled.
- `SetStudioModeEnabled` — Enables or disables studio mode
- `OpenInputPropertiesDialog` — Opens the properties dialog of an input.
- `OpenInputFiltersDialog` — Opens the filters dialog of an input.
- `OpenInputInteractDialog` — Opens the interact dialog of an input.
- `GetMonitorList` — Gets a list of connected monitors and information about them.
- `OpenVideoMixProjector` — Opens a projector for a specific output video mix.
- `OpenSourceProjector` — Opens a projector for a source.

## Additional operations in the OBS dispatcher

These four operations appear in the pinned C++ request handlers. They use the usual source or scene-item selectors. Setters merge the supplied object.

- `GetSourcePrivateSettings` and `SetSourcePrivateSettings` read and overlay `sourceSettings`.
- `GetSceneItemPrivateSettings` and `SetSceneItemPrivateSettings` read and overlay `sceneItemSettings`.

## Observable events

### Canvases

- `CanvasCreated` — A new canvas has been created.
- `CanvasRemoved` — A canvas has been removed.
- `CanvasNameChanged` — The name of a canvas has changed.

### Config

- `CurrentSceneCollectionChanging` — The current scene collection has begun changing.
- `CurrentSceneCollectionChanged` — The current scene collection has changed.
- `SceneCollectionListChanged` — The scene collection list has changed.
- `CurrentProfileChanging` — The current profile has begun changing.
- `CurrentProfileChanged` — The current profile has changed.
- `ProfileListChanged` — The profile list has changed.

### Filters

- `SourceFilterListReindexed` — A source's filter list has been reindexed.
- `SourceFilterCreated` — A filter has been added to a source.
- `SourceFilterRemoved` — A filter has been removed from a source.
- `SourceFilterNameChanged` — The name of a source filter has changed.
- `SourceFilterSettingsChanged` — An source filter's settings have changed (been updated).
- `SourceFilterEnableStateChanged` — A source filter's enable state has changed.

### General

- `ExitStarted` — OBS has begun the shutdown process.

### Inputs

- `InputCreated` — An input has been created.
- `InputRemoved` — An input has been removed.
- `InputNameChanged` — The name of an input has changed.
- `InputSettingsChanged` — An input's settings have changed (been updated).
- `InputActiveStateChanged` — An input's active state has changed.
- `InputShowStateChanged` — An input's show state has changed.
- `InputMuteStateChanged` — An input's mute state has changed.
- `InputVolumeChanged` — An input's volume level has changed.
- `InputAudioBalanceChanged` — The audio balance value of an input has changed.
- `InputAudioSyncOffsetChanged` — The sync offset of an input has changed.
- `InputAudioTracksChanged` — The audio tracks of an input have changed.
- `InputAudioMonitorTypeChanged` — The monitor type of an input has changed.
- `InputVolumeMeters` — A high-volume event providing volume levels of all active inputs every 50 milliseconds.

### Media Inputs

- `MediaInputPlaybackStarted` — A media input has started playing.
- `MediaInputPlaybackEnded` — A media input has finished playing.
- `MediaInputActionTriggered` — An action has been performed on an input.

### Outputs

- `StreamStateChanged` — The state of the stream output has changed.
- `RecordStateChanged` — The state of the record output has changed.
- `RecordFileChanged` — The record output has started writing to a new file. For example, when a file split happens.
- `ReplayBufferStateChanged` — The state of the replay buffer output has changed.
- `VirtualcamStateChanged` — The state of the virtualcam output has changed.
- `ReplayBufferSaved` — The replay buffer has been saved.

### Scene Items

- `SceneItemCreated` — A scene item has been created.
- `SceneItemRemoved` — A scene item has been removed.
- `SceneItemListReindexed` — A scene's item list has been reindexed.
- `SceneItemEnableStateChanged` — A scene item's enable state has changed.
- `SceneItemLockStateChanged` — A scene item's lock state has changed.
- `SceneItemSelected` — A scene item has been selected in the Ui.
- `SceneItemTransformChanged` — The transform/crop of a scene item has changed.

### Scenes

- `SceneCreated` — A new scene has been created.
- `SceneRemoved` — A scene has been removed.
- `SceneNameChanged` — The name of a scene has changed.
- `CurrentProgramSceneChanged` — The current program scene has changed.
- `CurrentPreviewSceneChanged` — The current preview scene has changed.
- `SceneListChanged` — The list of scenes has changed.

### Transitions

- `CurrentSceneTransitionChanged` — The current scene transition has changed.
- `CurrentSceneTransitionDurationChanged` — The current scene transition duration has changed.
- `SceneTransitionStarted` — A scene transition has started.
- `SceneTransitionEnded` — A scene transition has completed fully.
- `SceneTransitionVideoEnded` — A scene transition's video has completed fully.

### Ui

- `StudioModeStateChanged` — Studio mode has been enabled or disabled.
- `ScreenshotSaved` — A screenshot has been saved.

### General

- `VendorEvent` — An event has been emitted from a vendor.
- `CustomEvent` — Custom event emitted by `BroadcastCustomEvent`.

## Additional controls for an assistant

- Start the installed OBS app and inspect the current program scene, preview, audio/video inputs, output state, and performance.
- Look up request and event fields, discover live capabilities, and inspect the exact OBS status code when an operation fails.
- Compose ordered, frame-synchronized, or parallel request batches. Serial batches support timed waits and stopping on error.
- Return source and scene screenshots as MCP images. Save-to-disk uses OBS’s own screenshot request.
- Subscribe to ordinary events or opt into volume meters and high-frequency transform events. Read recent changes by cursor.
- Discover registered source properties, including filter properties and available device choices. Inspect encoder types.
- Create and remove additional program canvases by name, dimensions and UUID.
- Discover native menu actions by path, inspect enabled and checked state, and invoke available actions. Inspect visible Qt settings dialogs, navigate tabs and lists, select options, enter text and numbers, and click Apply or Cancel. Native macOS panels and third-party custom widgets can require local interaction.
- Inspect and toggle the frontend preview, save the scene collection, and find the last recording, replay, and screenshot.
- Forward installed plug-in vendor requests and future requests advertised by the running OBS server.

The WebSocket API provides the versioned remote-control contract. Native additions below that boundary expose specific frontend and libobs operations. OS authorization dialogs, hardware availability, private plug-in internals, and service-side account actions have separate requirements.
