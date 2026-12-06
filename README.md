# TapeMyDesk

Record the screen you’re working on from a small control pinned to its bottom-right corner. To record a pair of monitors, select both and get a separate 4K MP4 for each. You can also ask Codex, Claude Code, or another local MCP client to operate the recorder and control OBS scenes, sources, audio, and outputs.

TapeMyDesk is an independent macOS project built on **OBS Studio** and **obs-websocket**. Their contributors created the recording engine, editor, streaming features, and WebSocket protocol. TapeMyDesk adds the per-display workflow, native automation bridge, and MCP server. [Upstream projects and credits](CREDITS.md)

<img src="docs/images/compact.png" width="278" alt="Compact recorder with Record, screenshot, Finder, storage used and expand controls">

## Record with the buttons

1. Open **TapeMyDesk**. Each connected display gets a pinned control. Click **Record** on the monitor you want, or expand the control and choose **Record together…**. Tick your displays and click **Record N screens**.
2. Click the running timer to pause. **Saving…** changes to **Saved** after the drive acknowledges the checkpoint. Click **Saved** to resume in the same files. The stop square finishes the recording. In a group, any participating monitor controls the whole group.
3. Click the **folder** to reveal the latest saved clip in Finder. Click the **camera** to capture a lossless, full-resolution PNG of that monitor. TapeMyDesk excludes its floating controls from its monitor recordings and screenshots.

| Recording options | Choosing two of three displays |
| --- | --- |
| <img src="docs/images/options.png" width="365" alt="Expanded panel showing source resolution, estimated MB per minute, microphone, system audio and three cleanup buttons"> | <img src="docs/images/displays.png" width="365" alt="Display picker with left and center selected, right unselected, and a combined size estimate"> |

- **Picture and audio.** The monitor recorder writes 3840 × 2160 H.264 video with AAC audio. The panel shows the actual source pixel dimensions and estimated MB per minute. Lower-resolution sources are scaled to fit. Choose a microphone or **Off**, and toggle system audio independently. All screens in a recording group share that mix.
- **Storage.** Clips and PNGs go into one folder per local start date on the external drive. By default that is `/Volumes/External SSD/OBS Recordings/YYYY-MM-DD/`. The compact panel displays a cached storage total. Cleanup previews the file count and size before moving videos from today, all other dates, or all dates to Trash.
- **Interrupted recordings.** OBS Hybrid MP4 writes recoverable fragments while recording. TapeMyDesk adds the explicit save-on-pause checkpoint. A crash can still lose the current fragment or writes the drive has yet to commit. [Storage, recovery, HiDPI and drive setup](docs/recordings.md)

## Build and open the app

This is a source release for **Apple Silicon Macs**. The screenshot feature requires macOS 14 or newer. Building this OBS revision requires full Xcode 26.5 or newer with the macOS 26.5 SDK or newer, CMake 3.28+, Git, and Python 3.9+. The MCP server requires Node.js 22+ and npm. The first build downloads the pinned upstream sources and build dependencies. [Upstream macOS build guide](https://github.com/obsproject/obs-studio/wiki/Build-Instructions-For-Mac)

```sh
git clone https://github.com/rohitf1/TapeMyDesk.git
cd TapeMyDesk
./scripts/build-macos.sh
open -R "$PWD/obs-studio/build_macos/frontend/RelWithDebInfo/TapeMyDesk.app"
```

In Finder, copy **TapeMyDesk.app** to **Applications**, then open it. Grant **Screen & System Audio Recording** when macOS prompts and **Microphone** if you want to record a mic. Complete the OBS first-run dialogs. For the full editor, choose **Show** from the cassette icon in the menu bar. A local development build uses ad-hoc signing by default, so macOS may request permission again after a rebuild.

The public build has its own app identity and configuration folder. It starts its password-authenticated WebSocket listener on `127.0.0.1:4456` by default. If your drive has a different name, set it once before recording. [Drive setup](docs/recordings.md#choose-the-external-drive)

## Connect an AI assistant

Run the following from the **TapeMyDesk repository root**. Keep the checkout at that location so your MCP client can find the server.

```sh
npm ci --prefix mcp
```

**Codex**

```sh
codex mcp add tapemydesk -- "$(command -v node)" "$PWD/mcp/server.js"
codex mcp get tapemydesk
```

Open a new Codex session and ask it to list the connected displays. [Codex MCP guide](https://developers.openai.com/codex/mcp/)

**Claude Code**

```sh
claude mcp add --transport stdio --scope user tapemydesk -- "$(command -v node)" "$PWD/mcp/server.js"
claude mcp get tapemydesk
```

Open Claude Code and use `/mcp` to check the connection. [Claude Code MCP guide](https://code.claude.com/docs/en/mcp)

**Other local MCP clients.** Select the **stdio** transport. Set the command to the absolute Node path printed by `command -v node` and the single argument to the absolute path printed by `echo "$PWD/mcp/server.js"`. The server reads the port and password from TapeMyDesk’s local settings. For an example JSON configuration and connection troubleshooting, see the [MCP setup guide](docs/mcp.md).

### Things to ask

> “Open TapeMyDesk and list my monitors from left to right with their source pixel dimensions.”
>
> “Record the left and center monitors into separate files with system audio and the microphone off. Stop after ten seconds and show me the paths.”
>
> “Pause the monitor recording and tell me when the footage is saved to disk.”
>
> “Create a scene called Standby, add a color source, and show me a preview.”

### What MCP can control

| Workflow | Tools and capabilities |
| --- | --- |
| Monitor recorder | `obs_monitor_controls` lists displays and microphones, starts one or several recordings, pauses, resumes, stops, takes PNGs, opens Finder and requests a cleanup confirmation. |
| Scenes and sources | Create and switch scenes, manage scene collections, select capture sources and their devices or windows, transform scene items, and edit filters. `obs_source_properties` discovers the choices exposed by each source. |
| Audio and video | Mute inputs, change levels, sync and monitoring, inspect encoders, and read or update supported OBS video settings. The monitor buttons use their own fixed 4K output. |
| Outputs | Manage standard OBS recording, streaming, replay buffers and available virtual-camera output. Streaming requires a configured destination. Virtual camera on macOS uses an already activated OBS camera extension. |
| Inspection and automation | Launch the app, read performance and output status, preview a source, inspect native menus and Qt dialogs, trigger available controls, batch requests and subscribe to events. |

The server advertises **171 tools**, including 151 typed requests from the pinned obs-websocket dispatcher and 20 additional tools. Loaded plugins, device permissions and current output state determine what works on a particular Mac. [Full tool list](mcp/MCP-TOOLS.md) · [Request and event inventory](mcp/CAPABILITIES.md)

## Source, tests and license

`obs-studio` is a Git submodule pointing to the official OBS Studio commit, which in turn pins obs-websocket. The `patches/` directory contains the changes to existing upstream files. `native/` holds the added native source and artwork, and `mcp/` holds the local server and tests. The build script assembles them into a working source tree.

After preparing or building the app, run the tests with `npm test --prefix mcp`. They check tool coverage against the pinned C++ dispatcher and exercise disk-usage and cleanup rules in a temporary directory. [Build and live-test notes](docs/development.md)

TapeMyDesk is licensed under **GPL-2.0-or-later**. Upstream copyright notices and third-party licenses remain with their respective works. Codex assisted with implementation, tests, and documentation. Please report TapeMyDesk issues in this repository. [License](LICENSE) · [Credits and source revisions](CREDITS.md) · [Issue tracker](https://github.com/rohitf1/TapeMyDesk/issues)
