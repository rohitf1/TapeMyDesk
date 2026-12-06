# Use the local MCP server

A client starts `mcp/server.js` as a Node subprocess and speaks MCP over stdio. The server opens an authenticated WebSocket to the app on the same Mac. The pinned protocol lets a client discover the tools even when the app is closed. Use `obs_launch` to open the installed app, then `obs_get_version` or `obs_status` to verify the connection.

## Configure a client

Follow the Codex or Claude Code commands in the [README](../README.md#connect-an-ai-assistant). A client that accepts the `mcpServers` configuration format can use the example below. Replace both paths with absolute paths on your Mac, merge the entry with any existing servers, and restart or reconnect the client.

```json
{
  "mcpServers": {
    "tapemydesk": {
      "command": "/opt/homebrew/bin/node",
      "args": ["/absolute/path/to/TapeMyDesk/mcp/server.js"]
    }
  }
}
```

Run `command -v node` and `node --version` to check your executable. Desktop clients often start with a different PATH from your shell. A space in a path belongs inside the same JSON string.

## Choose the right recorder

`obs_monitor_controls` drives the pinned buttons. Call it with `{"action":"status"}` to see the display UUIDs, labels, source dimensions, recording state, microphones, recording folder and cached disk usage. Use the UUID from this call when targeting a screen.

| Action | Arguments or result |
| --- | --- |
| `start` | Pass `displayUuid` for one monitor. |
| `startTogether` | Pass `displayUuids` containing at least two different UUIDs. Each monitor gets its own file. |
| `pause`, `resume`, `stop` | Control the active group. Pause waits for the disk checkpoint. After stop, poll status until idle and inspect `lastFiles`. |
| `screenshot`, `revealLatest` | Save a full-resolution monitor PNG or reveal the newest saved clip in Finder. |
| `reviewCleanup` | Pass a display UUID and `scope` of `today`, `exceptToday` or `all`. The app presents a confirmation. |

For a conventional composited OBS scene, use the standard recording and streaming tools such as `obs_set_current_program_scene`, `obs_start_record`, and `obs_stop_record`. The OBS profile governs that output. The monitor panel’s date folders and fixed 4K settings apply to its own recorder.

`obs_search` finds a request’s schema. `obs_source_properties` inspects available device and capture choices. `obs_preview` returns an image. `obs_list_menu_actions` and `obs_list_dialog_controls` discover additional native controls. Some operations depend on open dialogs or an idle output. [Exact tool names](../mcp/MCP-TOOLS.md)

## Troubleshooting

- **Server fails to start.** Install Node 22+ and run `npm ci --prefix mcp` from the repository root. Check the paths in the client’s configuration if you moved the clone.
- **Tools appear but the app cannot be reached.** Open TapeMyDesk and finish first-run setup. Choose **Show** from the menu bar, then **Tools → WebSocket Server Settings**. Check that the server and authentication are enabled. The public build’s default port is 4456.
- **Settings file missing.** The default is `~/Library/Application Support/TapeMyDesk/obs-studio/plugin_config/obs-websocket/config.json`. To connect to a different local instance, pass its absolute WebSocket settings file as the MCP subprocess environment variable `OBS_CONFIG_PATH`. Use `TAPEMYDESK_APP_PATH` to override the application opened by `obs_launch`. Each instance needs its own free TCP port.
- **Using stock OBS.** With its WebSocket server enabled and `OBS_CONFIG_PATH` pointed at its settings, standard requests work to the extent supported by that OBS version. The floating recorder and native menu, dialog and monitor tools require the TapeMyDesk build.
- **A request timed out.** Inspect current recording, scene or output state before retrying a mutating command. A call may have taken effect.
- **Capture is unavailable.** Check macOS **Privacy & Security → Screen & System Audio Recording** and grant microphone access when using one. The permissions belong to the built app.

Keep the password, OBS configuration, and captured previews private. Use a client you trust with control of your scenes, streaming outputs, and recordings. [Codex MCP](https://developers.openai.com/codex/mcp/) · [Claude Code MCP](https://code.claude.com/docs/en/mcp)
