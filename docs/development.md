# Build and test

Run commands from the repository root on an Apple Silicon Mac with full Xcode 26.5+ and the matching SDK, CMake 3.28+, Python 3.9+, and Git. Install Node 22+ for MCP. If more than one Xcode is installed, select the intended one for this shell, for example with `export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"`. The initial native build needs internet access.

```sh
./scripts/build-macos.sh
npm ci --prefix mcp
npm test --prefix mcp
```

`scripts/prepare.py` initializes the pinned submodules, applies the two source patches and copies the added source and branding into the OBS tree. It can be run on its own for the MCP tests. The main repo will report a modified submodule worktree after preparation. In this layout, commit native changes in `native/` or `patches/` and keep the gitlink pinned to the intended upstream revision. Re-running preparation detects existing patches and reports conflicts with edited source copies.

CMake uses the upstream Xcode preset with an explicit version for shallow checkouts. The build produces `obs-studio/build_macos/frontend/RelWithDebInfo/TapeMyDesk.app`. To limit concurrent build jobs, set `BUILD_JOBS=2`. To run directly from the build directory, open that application and set the MCP subprocess’s `TAPEMYDESK_APP_PATH` to its absolute path.

The default build is a developer build. Sparkle’s official OBS update feed is disabled. Provider logins that require application credentials depend on your own build configuration. Ordinary OBS server-and-stream-key settings remain available. The virtual-camera output can use an existing system-published OBS camera, installed and activated through the official signed host. The build does not install a camera extension.

## Test coverage

`npm test --prefix mcp` compares the registered tools with the upstream C++ dispatcher over a real MCP stdio session. The macOS storage test compiles the same Objective-C++ code as the app and checks cleanup boundaries, dates, links, and disk usage in a temporary directory.

With the built app running, these opt-in tests exercise a live instance from the repository root.

```sh
node mcp/test/live.js "$PWD/mcp/server.js"
node mcp/test/live-inventory.js "$PWD/mcp/server.js"
```

The first creates a temporary scene and color source, tests edits and preview, then removes its fixtures. The second reads live inventory and requires a macOS Screen Capture source in the current collection.

For an actual recording and pause test, connect the recording volume, install `ffmpeg` and `ffprobe`, and supply one or more UUIDs from `obs_monitor_controls` status.

```sh
node mcp/test/live-monitor-pause.js DISPLAY_UUID_1 DISPLAY_UUID_2
```

This records the supplied displays, verifies a paused file is readable and checks resume/finalization, then removes the test clips. It captures whatever is visible on those screens.
