# Monitor recordings

## Choose the external drive

The default mount point is `/Volumes/External SSD`. For a differently named drive, quit TapeMyDesk, run the command below with its **volume name** as Finder displays it, then reopen TapeMyDesk. To restore the default, use `defaults delete io.github.rohitf1.tapemydesk RecordingVolumeName`.

```sh
defaults write io.github.rohitf1.tapemydesk RecordingVolumeName -string "My Video SSD"
```

TapeMyDesk requires the volume to be mounted and writable. It creates the **OBS Recordings** folder itself. Each recording uses the Mac’s local date when it starts. A clip that crosses midnight, including after pause and resume, stays in its original folder. Grouped recordings share a start time and each has a unique suffix.

```text
OBS Recordings/
├── 2026-12-02/
│   ├── Display A 2026-12-02 09.12.04 A1B2C3D4.mp4
│   ├── Display B 2026-12-02 09.12.04 E5F6A7B8.mp4
│   └── Screenshot Display A 2026-12-02 11.28.30 1234ABCD.png
└── 2026-12-03/
    └── Display A 2026-12-03 08.06.59 9876ABCD.mp4
```

## Quality and size

The MP4 canvas is 3840 × 2160. The source is the physical monitor’s macOS framebuffer. The recorder scales proportionally, adding bars when the aspect ratios differ. The expanded panel reports the source size. A 1920 × 1080 source encoded at 4K still contains 1080p source detail.

At up to 30 fps the target is 45 Mb/s H.264 plus 160 kb/s AAC, about 339 MB/min per display. Above 30 fps it is 68 Mb/s plus audio, about 511 MB/min. The group picker adds the estimates together. Actual file size varies. Additional displays can use software encoding and increase CPU load. Screenshots use the display’s full source resolution and lossless PNG.

If your independent external monitor exposes a matching 2× HiDPI mode, you can ask the assistant to call `obs_monitor_controls` with `enableHiDPI` and that monitor’s UUID while outputs are idle. Setup checks the logical size, geometry and refresh rate and saves the selection. Recording starts and stops in the current mode. HiDPI enrollment uses private macOS display APIs, so support varies by display and system version. To stop restoring enrolled modes, quit TapeMyDesk, run `defaults delete io.github.rohitf1.tapemydesk OBSMonitorHiDPIDisplays`, and choose the desired mode in macOS Displays settings.

## Pause and recovery

Click the timer to pause all participating files. **Saving…** means the recorder is finishing packets, closing the partial MP4 fragment, and flushing the writes. **Saved** means the drive acknowledged the flush for the group. Resume appends to the same files and omits paused time. Stop finishes the files for editing.

During an unplanned shutdown, completed fragments already on disk may be recoverable. Keep the interrupted file. If an editor cannot open it, try **File → Remux Recordings** in the full editor with a new destination, and verify the recovered copy. [OBS Hybrid MP4 documentation](https://obsproject.com/kb/hybrid-mp4)

## Finder, folder size and cleanup

The folder button selects the latest saved video from any monitor. While a save is pending it waits for completion. During active capture it can reveal the previous saved clip. An empty library opens in Finder.

The storage figure counts allocated space under **OBS Recordings**, including screenshots. It updates after a save or cleanup and periodically while idle, at most once per 30 minutes for outside changes. The estimate stays available during capture.

**Today…**, **Everything except today…**, and **All…** preview the selected **video files** and their total size. Confirm **Move to Trash** in the app to proceed. Screenshots and unrelated files stay in place. Date folders determine the recording day. For legacy clips outside date folders, the recorder uses local creation date. Finish recording and replay buffering before cleanup. The external volume’s Trash continues to use disk space until emptied in Finder.
