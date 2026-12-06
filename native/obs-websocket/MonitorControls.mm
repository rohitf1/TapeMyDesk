// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <AVFoundation/AVFoundation.h>
#include "MonitorControls.hpp"
#include "MonitorRecorder.hpp"
#import "MonitorHiDPI.hpp"
#include "MonitorRecordingStorage.hpp"
#import "MonitorScreenshot.hpp"
#include <obs-frontend-api.h>
#include <memory>

using Json = nlohmann::json;

static NSString *DisplayUUID(CGDirectDisplayID display)
{
    CFUUIDRef uuid = CGDisplayCreateUUIDFromDisplayID(display);
    if (!uuid)
        return nil;
    NSString *text = CFBridgingRelease(CFUUIDCreateString(nullptr, uuid));
    CFRelease(uuid);
    return text;
}

static NSColor *RGB(unsigned rgb)
{
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0 green:((rgb >> 8) & 255) / 255.0
                                blue:(rgb & 255) / 255.0
                               alpha:1];
}

static NSTextField *Label(NSRect frame, NSString *value, CGFloat size, NSFontWeight weight, NSColor *color)
{
    NSTextField *field = [NSTextField labelWithString:value];
    field.frame = frame;
    field.font = [NSFont systemFontOfSize:size weight:weight];
    field.textColor = color;
    field.lineBreakMode = NSLineBreakByTruncatingTail;
    return field;
}

static NSButton *Button(NSRect frame, NSString *title, id target, SEL action)
{
    NSButton *b = [NSButton buttonWithTitle:title target:target action:action];
    b.frame = frame;
    b.bordered = NO;
    b.font = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
    b.contentTintColor = NSColor.whiteColor;
    b.focusRingType = NSFocusRingTypeNone;
    return b;
}

static NSImage *Symbol(NSString *name)
{
    return [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
}

@interface MonitorFinderButton : NSButton
@end
@implementation MonitorFinderButton
- (BOOL)acceptsFirstMouse:(NSEvent *)event
{
    return YES;
}
@end

static int VideoKbps(bool highFps) { return highFps ? 68000 : 45000; }
static double MBPerMinute(bool highFps) { return (VideoKbps(highFps) + MonitorRecorder::AudioBitrateKbps) * 60.0 / 8000.0; }

static NSString *FileSize(unsigned long long bytes)
{
    return bytes ? [NSByteCountFormatter stringFromByteCount:bytes countStyle:NSByteCountFormatterCountStyleDecimal] : @"0 bytes";
}

static bool HighFrameRate()
{
    obs_video_info video{};
    return obs_get_video_info(&video) && video.fps_den && video.fps_num > 30ULL * video.fps_den;
}

@interface MonitorPanel : NSPanel
@property (copy) NSString *displayID;
@property (strong) NSScreen *monitor;
@property (copy) NSString *displayName;
@property (strong) NSTextField *storage;
@property BOOL takingScreenshot;
@property (copy) NSString *screenshotPath;
@property (copy) NSString *captureError;
@property double screenshotSavedUntil;
@property (strong) NSButton *camera;
@property (strong) NSButton *finderButton;
@property BOOL expanded;
@property (strong) NSButton *primary;
@property (strong) NSButton *stopButton;
@end
@implementation MonitorPanel

- (BOOL)canBecomeKeyWindow
{
    return NO;
}

- (BOOL)canBecomeMainWindow
{
    return NO;
}

@end

@interface MonitorControls : NSObject {
      @public
    std::unique_ptr<MonitorRecordingGroup> recorder, pendingRecorder;
}
@property (strong) NSMutableDictionary<NSString *, MonitorPanel *> *panels;
@property (strong) NSMutableSet<NSString *> *pendingDisplaySetup;
@property (copy) NSString *activeID;
@property (copy) NSString *microphone;
@property (strong) NSNumber *storageBytes;
@property (copy) NSString *storageText;
@property double nextStorageScan;
@property BOOL scanning;
@property BOOL reviewing;
@property BOOL shutDown;
@property BOOL stopping;
@property BOOL awaitingPause;
@property BOOL preparing;
@property double prepareDeadline;
@property (copy) NSDictionary<NSString *, NSString *> *activePaths;
@property (copy) NSDictionary<NSString *, NSString *> *lastFiles;
@property (copy) NSString *pickerID;
@property (strong) NSMutableSet<NSString *> *selection;
@property double resumeDeadline;
@property double saveDeadline;
@property BOOL systemAudioEnabled;
@property BOOL highFps;
@property (copy) NSString *lastPath;
@property (copy) NSString *lastScreenshot;
@property (copy) NSString *screenshotError;
@property (strong) MonitorPanel *finderRequest;
@property BOOL revealAfterSave;
@property (copy) NSString *finderError;
@property (copy) NSString *lastError;
@property (copy) NSString *errorDisplay;
@property (strong) NSTimer *timer;
@property double startedAt;
@property double pausedAt;
@property double pausedTime;
- (void)syncScreens;
- (void)draw:(MonitorPanel *)panel;
- (void)tick;
- (void)teardown;
- (void)reviewCleanup:(MonitorCleanupScope)scope panel:(MonitorPanel *)p;
- (void)refreshStorage;
@end

static MonitorControls *controls;
static NSString *const MicKey = @"OBSMonitorRecorderMicrophone";
static NSString *const SystemAudioKey = @"OBSMonitorRecorderSystemAudio";

static bool OtherOutputsActive()
{
    return obs_frontend_recording_active() || obs_frontend_streaming_active() ||
           obs_frontend_replay_buffer_active() || obs_frontend_virtualcam_active();
}

@implementation MonitorControls

- (instancetype)init
{
    if (!(self = [super init]))
        return nil;
    _panels = [NSMutableDictionary dictionary];
    _pendingDisplaySetup = [NSMutableSet set];
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    _microphone = [prefs stringForKey:MicKey] ?: @"";
    [prefs registerDefaults:@{SystemAudioKey: @YES}];
    _systemAudioEnabled = [prefs boolForKey:SystemAudioKey];
    _highFps = HighFrameRate();
    _storageText = @"Checking…";
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(screensChanged:)
                                               name:NSApplicationDidChangeScreenParametersNotification
                                             object:nil];
    [self syncScreens];
    [self refreshStorage];
    __weak MonitorControls *weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *) {
        [weakSelf tick];
    }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    return self;
}

- (void)screensChanged:(NSNotification *)notification
{
    (void) notification;
    [self syncScreens];
}

- (void)syncScreens
{
    NSMutableSet *connected = [NSMutableSet set];
    for (NSScreen *screen in NSScreen.screens) {
        CGDirectDisplayID display = [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        NSString *uid = DisplayUUID(display);
        if (!uid)
            continue;
        [connected addObject:uid];
        MonitorPanel *p = _panels[uid];
        if (!p) {
            p = [[MonitorPanel alloc]
                initWithContentRect:NSMakeRect(0, 0, 136, 40)
                          styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                            backing:NSBackingStoreBuffered
                              defer:NO];
            p.title = [@"OBS Monitor Controls " stringByAppendingString:uid];
            p.identifier = @"OBSMonitorRecordingControls";
            p.displayID = uid;
            p.floatingPanel = YES;
            p.level = NSStatusWindowLevel;
            p.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                   NSWindowCollectionBehaviorFullScreenAuxiliary |
                                   NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
            p.hidesOnDeactivate = NO;
            p.canHide = NO;
            p.movable = NO;
            p.movableByWindowBackground = NO;
            p.releasedWhenClosed = NO;
            p.excludedFromWindowsMenu = YES;
            p.opaque = NO;
            p.backgroundColor = NSColor.clearColor;
            p.hasShadow = YES;
            p.sharingType = NSWindowSharingNone;
            p.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
            _panels[uid] = p;
            if (MonitorHiDPIEnabled(uid)) [_pendingDisplaySetup addObject:uid];
        }
        p.displayName = screen.localizedName;
        p.monitor = screen;
        [self draw:p];
        [p orderFrontRegardless];
    }
    for (NSString *uid in _panels.allKeys) {
        if ([connected containsObject:uid])
            continue;
        if (_activePaths[uid]) {
            [self stop:nil];
            MonitorPanel *remaining = nil;
            for (NSString *other in connected) {
                if (_activePaths[other]) { remaining = _panels[other]; break; }
            }
            [self showError:[NSString stringWithFormat:@"%@ disconnected. Recording stopped.", _panels[uid].displayName]
                         on:remaining ?: _panels[connected.anyObject ?: @""]];
        }
        [_selection removeObject:uid];
        if ([_pickerID isEqual:uid]) _pickerID = nil;
        [_panels[uid] close];
        [_pendingDisplaySetup removeObject:uid];
        [_panels removeObjectForKey:uid];
    }
    if (_pickerID) [self draw:_panels[_pickerID]];
}

- (NSArray<NSDictionary *> *)microphones
{
    NSMutableArray *items = [NSMutableArray
        arrayWithObjects:@{@"id": @"", @"name": @"Off"}, @{@"id": @"default", @"name": @"System default"}, nil];
    obs_properties_t *props = obs_get_source_properties("coreaudio_input_capture");
    obs_property_t *devices = props ? obs_properties_get(props, "device_id") : nullptr;
    for (size_t i = 0; devices && i < obs_property_list_item_count(devices); ++i) {
        const char *uid = obs_property_list_item_string(devices, i);
        const char *name = obs_property_list_item_name(devices, i);
        if (uid && *uid && strcmp(uid, "default") && name)
            [items addObject:@{@"id": @(uid), @"name": @(name)}];
    }
    obs_properties_destroy(props);
    return items;
}

- (void)redraw
{
    for (MonitorPanel *p in _panels.allValues)
        [self draw:p];
}

- (NSArray<MonitorPanel *> *)orderedPanels
{
    return [_panels.allValues sortedArrayUsingComparator:^NSComparisonResult(MonitorPanel *a, MonitorPanel *b) {
        NSPoint x = a.monitor.frame.origin, y = b.monitor.frame.origin;
        if (x.x != y.x) return x.x < y.x ? NSOrderedAscending : NSOrderedDescending;
        if (x.y != y.y) return x.y > y.y ? NSOrderedAscending : NSOrderedDescending;
        return [a.displayID compare:b.displayID];
    }];
}

- (NSString *)pickerLabel:(MonitorPanel *)p ordered:(NSArray<MonitorPanel *> *)ordered
{
    NSUInteger index = [ordered indexOfObject:p];
    BOOL row = YES;
    for (NSUInteger i = 1; i < ordered.count; i++)
        if (NSMinX(ordered[i-1].monitor.frame) == NSMinX(ordered[i].monitor.frame)) row = NO;
    if (row && (ordered.count == 2 || ordered.count == 3)) {
        NSString *position = index == 0 ? @"Left" : index == ordered.count-1 ? @"Right" : @"Center";
        return [NSString stringWithFormat:@"%@ · %@", position, p.displayName];
    }
    return [NSString stringWithFormat:@"%lu · %@", (unsigned long)index + 1, p.displayName];
}

- (void)togglePicker:(NSButton *)sender
{
    MonitorPanel *p = (MonitorPanel *)sender.window;
    if (_preparing || recorder || _reviewing) return;
    _pickerID = [_pickerID isEqual:p.displayID] ? nil : p.displayID;
    _selection = [NSMutableSet setWithObject:p.displayID];
    [self redraw];
}

- (void)toggleMember:(NSButton *)sender
{
    if (sender.state == NSControlStateValueOn) [_selection addObject:sender.identifier];
    else [_selection removeObject:sender.identifier];
    [self draw:(MonitorPanel *)sender.window];
}

- (void)recordSelection:(NSButton *)sender
{
    if (_selection.count < 2) return;
    NSMutableArray *members = [NSMutableArray array];
    for (MonitorPanel *panel in [self orderedPanels])
        if ([_selection containsObject:panel.displayID]) [members addObject:panel];
    if (members.count == _selection.count) [self startPanels:members from:(MonitorPanel *)sender.window];
}

- (void)draw:(MonitorPanel *)p
{
    BOOL own = _activePaths[p.displayID] != nil, busy = (recorder || _preparing) && !own;
    BOOL paused = own && recorder && recorder->paused();
    NSString *err = [_errorDisplay isEqual:p.displayID] ? _lastError : nil;
    BOOL grouped = own && _activePaths.count > 1;
    BOOL picking = [_pickerID isEqual:p.displayID];
    CGFloat listHeight = 24 * MIN(_panels.count, 5UL);
    CGFloat groupHeight = picking ? 66 + listHeight : 34;
    CGFloat w = p.expanded ? 365 : own ? 330 : 278;
    CGFloat h = p.expanded ? (err.length ? 281 : 244) + groupHeight : 40;
    NSRect usable = p.monitor.visibleFrame;
    [p setFrame:NSMakeRect(NSMaxX(usable) - w - 14, NSMinY(usable) + 14, w, h) display:NO];
    NSView *v = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
    v.wantsLayer = YES;
    v.layer.backgroundColor = RGB(0x20242B).CGColor;
    v.layer.cornerRadius = 14;
    v.layer.borderWidth = 1;
    v.layer.borderColor = (own ? (paused ? RGB(0xB68D3B) : RGB(0xCF5E62)) : RGB(0x505761)).CGColor;
    p.contentView = v;

    CGFloat mainW = p.expanded ? 123 : (own ? 113 : 85);
    p.primary = Button(NSMakeRect(5, 3, mainW - 5, 34), busy ? @"In use" : @"Record", self, @selector(primary:));
    p.primary.image = Symbol(own ? (paused ? @"play.fill" : @"pause.fill") : @"record.circle");
    p.primary.imagePosition = NSImageLeading;

    p.primary.contentTintColor = busy ? RGB(0xA2A8AF) : own ? (paused ? RGB(0xFFCA62) : RGB(0xFF8488)) : RGB(0x86E5CA);
    p.primary.enabled = !busy && !_preparing && !_stopping && !_reviewing && !_awaitingPause && !_resumeDeadline;
    p.primary.toolTip = busy  ? @"Another monitor is recording"
                        : own ? (paused ? (grouped ? @"Resume all" : @"Resume recording") : (grouped ? @"Pause all" : @"Pause recording"))
                              : [@"Record " stringByAppendingString:p.displayName];
    [p.primary setAccessibilityLabel:p.primary.toolTip];
    [v addSubview:p.primary];
    p.camera = Button(NSMakeRect(mainW, 3, 29, 34), @"", self, @selector(snapshot:));
    BOOL saved = p.screenshotSavedUntil > NSProcessInfo.processInfo.systemUptime;
    p.camera.image = Symbol(saved ? @"checkmark" : @"camera");
    p.camera.contentTintColor = saved ? RGB(0x86E5CA) : NSColor.whiteColor;
    p.camera.enabled = !p.takingScreenshot && !_preparing;
    p.camera.toolTip = [@"Save a lossless PNG of " stringByAppendingString:p.displayName ?: @"this monitor"];
    [p.camera setAccessibilityLabel:p.camera.toolTip];
    [v addSubview:p.camera];
    mainW += 30;
    p.finderButton = [MonitorFinderButton buttonWithImage:Symbol(_finderRequest ? @"hourglass" : @"folder")
                                                   target:self action:@selector(revealButton:)];
    p.finderButton.frame = NSMakeRect(mainW, 0, 35, 40);
    p.finderButton.bordered = NO;
    p.finderButton.toolTip = @"Show latest recording in Finder";
    [p.finderButton setAccessibilityLabel:p.finderButton.toolTip];
    // Dispatch on the initial press, even if a recorder state change rebuilds this row before mouse-up.
    [p.finderButton sendActionOn:NSEventMaskLeftMouseDown];
    [v addSubview:p.finderButton];
    mainW += 36;
    CGFloat storageRight = w - (own ? 71 : 36);
    p.storage = Label(NSMakeRect(mainW + 1, 11, storageRight - mainW - 2, 17), _storageText, 11, NSFontWeightMedium, RGB(0xD3D8DF));
    p.storage.alignment = NSTextAlignmentCenter;
    p.storage.toolTip = @"Space used by the recording folder";
    [p.storage setAccessibilityLabel:@"Recording folder space used"];
    [v addSubview:p.storage];
    if (own) {
        p.stopButton = Button(NSMakeRect(w - 69, 3, 30, 34), @"", self, @selector(stop:));
        p.stopButton.image = Symbol(@"stop.fill");
        p.stopButton.contentTintColor = RGB(0xFF8488);
        p.stopButton.enabled = !_stopping && !_awaitingPause;
        p.stopButton.toolTip = grouped ? @"Stop all and save" : @"Stop and save";
        [p.stopButton setAccessibilityLabel:p.stopButton.toolTip];
        [v addSubview:p.stopButton];
    } else
        p.stopButton = nil;
    NSBox *divider = [[NSBox alloc] initWithFrame:NSMakeRect(w - 35, 10, 1, 20)];
    divider.boxType = NSBoxSeparator;
    [v addSubview:divider];
    NSButton *expand = Button(NSMakeRect(w - 33, 3, 29, 34), @"", self, @selector(expand:));
    expand.image = Symbol(p.expanded ? @"chevron.down" : @"chevron.up");
    expand.toolTip = p.expanded ? @"Collapse recording options" : @"Recording options";
    [expand setAccessibilityLabel:expand.toolTip];
    [v addSubview:expand];
    if (p.expanded) {
        [v addSubview:Label(NSMakeRect(16, h - 34, w - 58, 20), p.displayName, 14, NSFontWeightSemibold,
                            NSColor.whiteColor)];
        NSImageView *pin = [NSImageView imageViewWithImage:Symbol(@"pin.fill")];
        pin.frame = NSMakeRect(w - 33, h - 30, 14, 14);
        pin.contentTintColor = RGB(0xA7B1BC);
        pin.toolTip = @"Pinned to this monitor";
        [v addSubview:pin];
        CGDirectDisplayID did = [p.monitor.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        CGDisplayModeRef mode = CGDisplayCopyDisplayMode(did);
        size_t sw = mode ? CGDisplayModeGetPixelWidth(mode) : 0, sh = mode ? CGDisplayModeGetPixelHeight(mode) : 0;
        if (mode) CGDisplayModeRelease(mode);
        NSString *format = [NSString stringWithFormat:@"%zu×%zu source  ·  %@  ·  ≈ %.0f MB/min", sw, sh,
                            (sw < 3840 && sh < 2160) ? @"Upscaled to 4K" : @"4K output", MBPerMinute(_highFps)];
        [v addSubview:Label(NSMakeRect(16, h - 58, w - 32, 19), format, 12, NSFontWeightMedium, RGB(0x86E5CA))];
        [v addSubview:Label(NSMakeRect(16, h - 92, 89, 18), @"Microphone", 12, NSFontWeightRegular, RGB(0xD3D8DF))];
        NSPopUpButton *mic = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(105, h - 96, w - 120, 26) pullsDown:NO];
        for (NSDictionary *m in [self microphones]) {
            NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:m[@"name"] action:NULL keyEquivalent:@""];
            item.representedObject = m[@"id"];
            [mic.menu addItem:item];
            if ([_microphone isEqual:m[@"id"]])
                [mic selectItem:item];
        }
        [mic setAccessibilityLabel:@"Microphone"];
        mic.target = self;
        mic.action = @selector(selectMic:);
        mic.enabled = !busy && !_stopping;
        [v addSubview:mic];
        [v addSubview:Label(NSMakeRect(16, h - 125, 89, 18), @"System audio", 12, NSFontWeightRegular, RGB(0xD3D8DF))];
        NSButton *sound = [NSButton checkboxWithTitle:@"Include" target:self action:@selector(changeSystemAudio:)];
        sound.frame = NSMakeRect(108, h - 128, w - 127, 24);
        sound.state = _systemAudioEnabled ? NSControlStateValueOn : NSControlStateValueOff;
        sound.enabled = !busy && !_stopping;
        [sound setAccessibilityLabel:@"Include system audio"];
        [v addSubview:sound];
        NSString *groupTitle = grouped ? [NSString stringWithFormat:@"%lu screens · Pause and stop together", (unsigned long)_activePaths.count]
                                       : picking ? @"Cancel selection" : @"Record together…";
        NSButton *groupButton = [NSButton buttonWithTitle:groupTitle target:self action:@selector(togglePicker:)];
        groupButton.frame = NSMakeRect(14, h - 163, w - 28, 28);
        groupButton.enabled = !recorder && !_preparing && !_reviewing && _panels.count > 1;
        [v addSubview:groupButton];
        if (picking) {
            NSArray<MonitorPanel *> *ordered = [self orderedPanels];
            NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(18, h - 163 - listHeight, w - 36, listHeight)];
            scroll.drawsBackground = NO;
            scroll.hasVerticalScroller = ordered.count > 5;
            NSView *list = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, w - 52, 24 * ordered.count)];
            for (NSUInteger i = 0; i < ordered.count; i++) {
                MonitorPanel *member = ordered[i];
                NSButton *check = [NSButton checkboxWithTitle:[self pickerLabel:member ordered:ordered] target:self action:@selector(toggleMember:)];
                check.frame = NSMakeRect(0, 24 * (ordered.count - i - 1), w - 56, 24);
                check.identifier = member.displayID;
                check.state = [_selection containsObject:member.displayID] ? NSControlStateValueOn : NSControlStateValueOff;
                [list addSubview:check];
            }
            scroll.documentView = list;
            [list scrollPoint:NSMakePoint(0, NSHeight(list.frame) - listHeight)];
            [v addSubview:scroll];
            NSString *title = [NSString stringWithFormat:@"Record %lu screens", (unsigned long)_selection.count];
            NSButton *start = [NSButton buttonWithTitle:title target:self action:@selector(recordSelection:)];
            start.frame = NSMakeRect(14, h - 195 - listHeight, 146, 28);
            start.enabled = !_reviewing && _selection.count >= 2;
            [v addSubview:start];
            NSString *estimate = [NSString stringWithFormat:@"≈ %.0f MB/min total", _selection.count * MBPerMinute(_highFps)];
            [v addSubview:Label(NSMakeRect(166, h - 189 - listHeight, w - 178, 18), estimate, 12, NSFontWeightRegular, RGB(0xD3D8DF))];
        }
        [v addSubview:Label(NSMakeRect(16, h - 151 - groupHeight, w - 32, 17), @"Delete recordings", 12, NSFontWeightSemibold, RGB(0xD3D8DF))];
        NSArray *titles = @[@"Today…", @"Everything except today…", @"All…"];
        NSArray *labels = @[@"Delete today’s recordings", @"Delete everything except today", @"Delete all recordings"];
        CGFloat x = 14;
        for (NSInteger i = 0; i < (NSInteger)titles.count; ++i) {
            CGFloat width = i == 1 ? w - 173 : (i == 0 ? 76 : 63);
            NSButton *button = [NSButton buttonWithTitle:titles[i] target:self action:@selector(selectCleanup:)];
            button.bezelStyle = NSBezelStyleRounded;
            button.frame = NSMakeRect(x, h - 185 - groupHeight, width, 28);
            button.tag = i;
            button.enabled = !recorder && !_preparing && !_reviewing;
            button.toolTip = labels[i];
            [button setAccessibilityLabel:labels[i]];
            [v addSubview:button];
            x += width + 3;
        }
        if (err.length) {
            NSTextField *message = Label(NSMakeRect(16, 44, w - 32, 33), err, 11, NSFontWeightRegular, RGB(0xFFB6A3));
            message.maximumNumberOfLines = 2;
            message.lineBreakMode = NSLineBreakByWordWrapping;
            message.toolTip = err;
            [v addSubview:message];
        }
        NSBox *line = [[NSBox alloc] initWithFrame:NSMakeRect(12, 40, w - 24, 1)];
        line.boxType = NSBoxSeparator;
        [v addSubview:line];
    }
    if (own)
        [self updateTime];
}

- (void)updateTime
{
    double now = NSProcessInfo.processInfo.systemUptime;
    int seconds = MAX(0, (int) ((_pausedAt ? _pausedAt : now) - _startedAt - _pausedTime));
    NSString *time = [NSString stringWithFormat:@"%02d:%02d", seconds / 60, seconds % 60];
    for (NSString *uid in _activePaths) {
        MonitorPanel *p = _panels[uid];
        BOOL group = _activePaths.count > 1;
        p.primary.title = (_preparing || _resumeDeadline) ? @"Starting" : (_stopping || _awaitingPause) ? @"Saving…" :
            (recorder && recorder->paused()) ? [@"Saved " stringByAppendingString:time] :
            group ? [NSString stringWithFormat:@"%@ · %lu", time, (unsigned long)_activePaths.count] : time;
        p.primary.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightSemibold];
    }
}

- (void)showError:(NSString *)error on:(MonitorPanel *)p
{
    _lastError = [error copy];
    _errorDisplay = p.displayID;
    p.expanded = YES;
    [self redraw];
    blog(LOG_WARNING, "[Monitor recorder] %s", error.UTF8String);
}

- (void)expand:(NSButton *)sender
{
    MonitorPanel *p = (MonitorPanel *) sender.window;
    p.expanded = !p.expanded;
    if (!p.expanded && [_pickerID isEqual:p.displayID]) _pickerID = nil;
    [self draw:p];
}

- (void)snapshot:(NSButton *)sender
{
    MonitorPanel *p = (MonitorPanel *)sender.window;
    if (p.takingScreenshot || _preparing) return;
    CGDirectDisplayID display = [p.monitor.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
    NSURL *file;
    try {
        file = MonitorScreenshotFile(NSDate.date, p.displayName);
    } catch (const std::exception &e) {
        _screenshotError = @(e.what());
        [self showError:_screenshotError on:p];
        return;
    }
    p.captureError = nil;
    p.takingScreenshot = YES;
    _screenshotError = nil;
    p.camera.enabled = NO;
    CaptureMonitorPNG(display, file, ^(NSString *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            p.takingScreenshot = NO;
            if (self.shutDown) return;
            p.captureError = error;
            self.screenshotError = error;
            if (error) { [self showError:error on:p]; return; }
            p.screenshotPath = file.path;
            self.lastScreenshot = file.path;
            self.nextStorageScan = 0;
            p.screenshotSavedUntil = NSProcessInfo.processInfo.systemUptime + 2;
            [self draw:p];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                if (!self.shutDown && self.panels[p.displayID] == p) [self draw:p];
            });
        });
    });
}

- (void)refreshStorage
{
    if (_scanning || _shutDown) return;
    _scanning = YES;
    _nextStorageScan = NSProcessInfo.processInfo.systemUptime + 1800;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSNumber *bytes = nil;
        NSString *value;
        try {
            MonitorRecordingInventory *scan = [[MonitorRecordingInventory alloc] initWithRoot:MountedMonitorRecordingRoot()
                                                    date:NSDate.date scope:MonitorUsageOnly];
            bytes = @(scan.bytesOnDisk);
            value = [FileSize(scan.bytesOnDisk) stringByAppendingString:@" used"];
        } catch (const std::exception &) {
            value = @"Unavailable";
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.scanning = NO;
            self.storageBytes = bytes;
            self.storageText = value;
            for (MonitorPanel *panel in self.panels.allValues)
                panel.storage.stringValue = value;
        });
    });
}

- (void)revealButton:(NSButton *)sender
{
    [self revealLatest:(MonitorPanel *)sender.window];
}

- (void)revealLatest:(MonitorPanel *)panel
{
    if (!panel || _finderRequest) return;
    _finderRequest = panel;
    _finderError = nil;
    for (MonitorPanel *p in _panels.allValues) p.finderButton.image = Symbol(@"hourglass");
    if (_stopping || _awaitingPause) {
        _revealAfterSave = YES;
        return;
    }
    [self openLatestInFinder];
}

- (void)finishReveal:(NSString *)error
{
    MonitorPanel *panel = _finderRequest;
    _finderRequest = nil;
    _finderError = error;
    for (MonitorPanel *p in _panels.allValues) p.finderButton.image = Symbol(@"folder");
    if (error && !_shutDown) [self showError:error on:panel];
}

- (void)openLatestInFinder
{
    NSSet *active = _activePaths && (_preparing || (recorder && !recorder->paused()))
        ? [NSSet setWithArray:_activePaths.allValues] : nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        try {
            NSURL *root = EnsureMonitorRecordingRoot();
            MonitorRecordingInventory *scan = [[MonitorRecordingInventory alloc] initWithRoot:root date:NSDate.date scope:MonitorCleanupAll];
            NSURL *latest = [scan newestVideoExceptPaths:active];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.shutDown) return;
                NSRunningApplication *finder = [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.finder"].firstObject;
                if (finder.hidden) [finder unhide];
                if (@available(macOS 14.0, *)) [NSApp yieldActivationToApplicationWithBundleIdentifier:@"com.apple.finder"];
                NSWorkspace *workspace = NSWorkspace.sharedWorkspace;
                BOOL hasClip = latest && [NSFileManager.defaultManager fileExistsAtPath:latest.path];
                BOOL opened = hasClip ? [workspace selectFile:latest.path inFileViewerRootedAtPath:@""]
                                      : [workspace selectFile:nil inFileViewerRootedAtPath:root.path];
                if (hasClip && !opened)
                    opened = [workspace selectFile:latest.path inFileViewerRootedAtPath:latest.URLByDeletingLastPathComponent.path];
                if (opened && finder && !finder.active) [finder activateWithOptions:0];
                [self finishReveal:opened ? nil : @"Finder could not open the recordings folder. Click the folder to try again."];
            });
        } catch (const std::exception &e) {
            NSString *error = @(e.what());
            dispatch_async(dispatch_get_main_queue(), ^{ [self finishReveal:error]; });
        }
    });
}

- (void)selectCleanup:(NSButton *)sender
{
    [self reviewCleanup:(MonitorCleanupScope)sender.tag panel:(MonitorPanel *)sender.window];
}

- (void)finishCleanup:(NSString *)error panel:(MonitorPanel *)p
{
    _reviewing = NO;
    _nextStorageScan = 0;
    [self refreshStorage];
    if (error)
        [self showError:error on:p];
    else {
        _lastError = nil;
        _errorDisplay = nil;
        [self redraw];
    }
}

- (void)reviewCleanup:(MonitorCleanupScope)scope panel:(MonitorPanel *)p
{
    if (_reviewing || _preparing || recorder || obs_frontend_recording_active() || obs_frontend_replay_buffer_active()) {
        [self showError:@"Finish the active recording, replay buffer or cleanup first." on:p];
        return;
    }
    _reviewing = YES;
    [self redraw];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        MonitorRecordingInventory *scan;
        try {
            scan = [[MonitorRecordingInventory alloc] initWithRoot:MountedMonitorRecordingRoot() date:NSDate.date scope:scope];
        } catch (const std::exception &e) {
            NSString *error = @(e.what());
            dispatch_async(dispatch_get_main_queue(), ^{ [self finishCleanup:error panel:p]; });
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.shutDown) return;
            NSArray *titles = @[@"Delete today’s recordings?", @"Delete everything except today’s recordings?", @"Delete all recordings?"];
            NSAlert *alert = [NSAlert new];
            alert.alertStyle = NSAlertStyleWarning;
            alert.messageText = titles[scope];
            if (scan.clipCount) {
                NSString *range = scope == MonitorCleanupAll ? @"All dates" :
                    [NSString stringWithFormat:(scope == MonitorCleanupToday ? @"Only %@" : @"All dates except %@"), scan.day];
                alert.informativeText = [NSString stringWithFormat:@"%@. Move %lu recording%@ (%@) from the recording folder to Trash?",
                                          range, (unsigned long)scan.clipCount, scan.clipCount == 1 ? @"" : @"s", FileSize(scan.clipBytes)];
                [alert addButtonWithTitle:@"Cancel"].keyEquivalent = @"\r";
                NSButton *remove = [alert addButtonWithTitle:@"Move to Trash"];
                remove.hasDestructiveAction = YES;
                remove.keyEquivalent = @"";
            } else {
                alert.informativeText = @"There are no recordings in this selection.";
                [alert addButtonWithTitle:@"OK"];
            }
            [alert layout];
            NSWindow *window = alert.window;
            window.title = @"OBS Monitor Controls Cleanup";
            window.level = NSStatusWindowLevel + 1;
            NSRect screen = p.monitor.visibleFrame, frame = window.frame;
            [window setFrameOrigin:NSMakePoint(NSMidX(screen) - NSWidth(frame)/2, NSMidY(screen) - NSHeight(frame)/2)];
            [NSApp activateIgnoringOtherApps:YES];
            NSModalResponse answer = [alert runModal];
            if (answer != NSAlertSecondButtonReturn || !scan.clipCount || self.shutDown) {
                [self finishCleanup:nil panel:p];
                return;
            }
            if (obs_frontend_recording_active() || obs_frontend_replay_buffer_active()) {
                [self finishCleanup:@"Finish the active OBS recording or replay buffer before deleting footage." panel:p];
                return;
            }
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                NSString *error = nil;
                try {
                    [scan trashConfirmedClips];
                } catch (const std::exception &e) {
                    error = @(e.what());
                }
                dispatch_async(dispatch_get_main_queue(), ^{ [self finishCleanup:error panel:p]; });
            });
        });
    });
}

- (void)applySystemAudio:(BOOL)enabled
{
    if (auto *session = recorder ? recorder.get() : pendingRecorder.get())
        session->setSystemAudio(enabled);
    _systemAudioEnabled = enabled;
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:SystemAudioKey];
    [self redraw];
}

- (void)changeSystemAudio:(NSButton *)sender
{
    [self applySystemAudio:sender.state == NSControlStateValueOn];
}

- (void)applyMic:(NSString *)uid panel:(MonitorPanel *)p
{
    try {
        if (auto *session = recorder ? recorder.get() : pendingRecorder.get())
            session->setMicrophone(uid.UTF8String);
        _microphone = [uid copy];
        [NSUserDefaults.standardUserDefaults setObject:uid forKey:MicKey];
        _lastError = nil;
        [self redraw];
    } catch (const std::exception &e) {
        [self showError:@(e.what()) on:p];
    }
}

- (void)selectMic:(NSPopUpButton *)sender
{
    NSString *uid = sender.selectedItem.representedObject;
    MonitorPanel *p = (MonitorPanel *) sender.window;
    if (!uid.length ||
        [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusAuthorized) {
        [self applyMic:uid panel:p];
        return;
    }
    [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (granted)
                [self applyMic:uid panel:p];
            else
                [self showError:@"Allow OBS microphone access in System Settings to use this device." on:p];
        });
    }];
}

- (void)startPanels:(NSArray<MonitorPanel *> *)members from:(MonitorPanel *)p
{
    if (recorder || _preparing || _reviewing)
        return;
    NSDate *startedAt = NSDate.date;
    try {
        if (!CGPreflightScreenCaptureAccess())
            throw std::runtime_error("Allow OBS screen recording in System Settings.");
        if (_microphone.length &&
            [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized)
            throw std::runtime_error("Choose an available microphone or select Off.");
        _highFps = HighFrameRate();
        auto next = std::make_unique<MonitorRecordingGroup>();
        NSMutableDictionary *paths = [NSMutableDictionary dictionary];
        for (MonitorPanel *member in members) {
            CGDirectDisplayID display = [member.monitor.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
            NSString *path = MonitorRecordingFile(startedAt, member.displayName).path;
            CGDisplayModeRef mode = CGDisplayCopyDisplayMode(display);
            if (!mode) throw std::runtime_error("A selected monitor disconnected.");
            unsigned width = (unsigned)CGDisplayModeGetPixelWidth(mode), height = (unsigned)CGDisplayModeGetPixelHeight(mode);
            CGDisplayModeRelease(mode);
            next->add(member.displayID.UTF8String, width, height, path.UTF8String, _microphone.UTF8String,
                      _systemAudioEnabled, VideoKbps(_highFps), members.count > 1);
            paths[member.displayID] = path;
        }
        pendingRecorder = std::move(next);
        _pickerID = nil;
        _activeID = paths[p.displayID] ? p.displayID : members.firstObject.displayID;
        _activePaths = paths;
        _preparing = YES;
        _prepareDeadline = NSProcessInfo.processInfo.systemUptime + 6;
        _lastError = nil;
        _errorDisplay = nil;
        [self redraw];
    } catch (const std::exception &e) {
        [self showError:@(e.what()) on:p];
    }
}

- (void)finishPreparation
{
    MonitorPanel *p = _panels[_activeID];
    try {
        if (!pendingRecorder->hasFrame()) {
            if (NSProcessInfo.processInfo.systemUptime < _prepareDeadline) return;
            throw std::runtime_error("No frames arrived from the selected monitor. Check screen capture access.");
        }
        if (!pendingRecorder->started) {
            pendingRecorder->startOutput();
            _prepareDeadline = NSProcessInfo.processInfo.systemUptime + 6;
        }
        if (pendingRecorder->anyFinished()) throw std::runtime_error("A selected output stopped during startup.");
        if (!pendingRecorder->hasPackets()) {
            if (NSProcessInfo.processInfo.systemUptime < _prepareDeadline) return;
            throw std::runtime_error("A selected monitor did not encode video before the startup deadline.");
        }
        blog(LOG_INFO, "[Monitor recorder] Verified 4K video on %lu selected display(s)", (unsigned long)_activePaths.count);
        recorder = std::move(pendingRecorder);
        _lastFiles = _activePaths;
        _lastPath = _lastFiles[_activeID];
        _preparing = NO;
        _lastError = nil;
        _errorDisplay = nil;
        _startedAt = NSProcessInfo.processInfo.systemUptime;
        _pausedAt = 0;
        _pausedTime = 0;
        _stopping = NO;
        [self redraw];
    } catch (const std::exception &e) {
        _activeID = nil;
        _activePaths = nil;
        _preparing = NO;
        pendingRecorder.reset();
        [self showError:@(e.what()) on:p];
    }
}

- (void)pause:(BOOL)value
{
    if (!recorder || _stopping || _awaitingPause || _resumeDeadline || recorder->paused() == value)
        return;
    if (!recorder->pause(value)) {
        [self stop:nil];
        [self showError:@"Could not change the pause state on every recording. Saving the files." on:_panels[_activeID]];
        return;
    }
    double now = NSProcessInfo.processInfo.systemUptime;
    if (value) {
        _awaitingPause = YES;
        _saveDeadline = now + 12;
        _pausedAt = now;
    } else {
        _resumeDeadline = now + 6;
        _pausedTime += now - _pausedAt;
        _pausedAt = 0;
    }
    [self redraw];
}

- (void)primary:(NSButton *)sender
{
    MonitorPanel *p = (MonitorPanel *) sender.window;
    if (!recorder)
        [self startPanels:@[p] from:p];
    else if (_activePaths[p.displayID])
        [self pause:!recorder->paused()];
}

- (void)stop:(id)sender
{
    (void) sender;
    if (_preparing) {
        _preparing = NO;
        _activePaths = nil;
        _activeID = nil;
        pendingRecorder.reset();
        [self redraw];
        return;
    }
    if (!recorder || _stopping)
        return;
    _stopping = YES;
    _saveDeadline = NSProcessInfo.processInfo.systemUptime + 12;
    _resumeDeadline = 0;
    recorder->stop();
    [self redraw];
}

- (void)tick
{
    if (_revealAfterSave && !_stopping && !_awaitingPause) {
        _revealAfterSave = NO;
        [self openLatestInFinder];
    }
    if (_pendingDisplaySetup.count && !recorder && !_preparing && !OtherOutputsActive()) {
        // Attach/relaunch only. The recording buttons never reconfigure displays.
        NSString *uid = _pendingDisplaySetup.anyObject;
        [_pendingDisplaySetup removeObject:uid];
        MonitorPanel *p = _panels[uid];
        if (p) {
            NSString *error = ConfigureMonitorHiDPI(p.monitor, uid, false);
            if (error) [self showError:error on:p];
        }
    }
    if (!recorder && !_preparing && NSProcessInfo.processInfo.systemUptime >= _nextStorageScan)
        [self refreshStorage];
    if (_preparing) {
        [self finishPreparation];
        return;
    }
    if (!recorder) {
        const bool highFps = HighFrameRate();
        if (highFps != _highFps) {
            _highFps = highFps;
            [self redraw];
        }
        return;
    }
    if ((_stopping || _awaitingPause) && _saveDeadline && NSProcessInfo.processInfo.systemUptime >= _saveDeadline) {
        _saveDeadline = 0;
        recorder->forceIfActive();
        if (!_stopping) [self stop:nil];
        [self showError:@"A recording did not finish saving in time. Check the saved files." on:_panels[_activeID]];
    }
    if (_resumeDeadline) {
        if (recorder->hasPackets()) {
            _resumeDeadline = 0;
            [self redraw];
        } else if (NSProcessInfo.processInfo.systemUptime >= _resumeDeadline) {
            [self stop:nil];
            [self showError:@"A monitor failed to resume. Saving the recordings." on:_panels[_activeID]];
        }
    }
    if (!_stopping && (recorder->anyFinished() || !recorder->hasFrame())) {
        [self stop:nil];
        [self showError:@"A monitor stopped unexpectedly. Saving the recordings." on:_panels[_activeID]];
    }
    if (!recorder->finished()) {
        if (_awaitingPause && recorder->paused()) {
            _awaitingPause = NO;
            _saveDeadline = 0;
            [self redraw];
        }
        [self updateTime];
        return;
    }
    MonitorPanel *owner = _panels[_activeID];
    _awaitingPause = NO;
    auto error = recorder->stopError();
    recorder.reset();
    pendingRecorder.reset();
    _nextStorageScan = 0;
    _activeID = nil;
    _activePaths = nil;
    _stopping = NO;
    if (!error.empty())
        [self showError:@(error.c_str()) on:owner];
    else
        [self redraw];
}

- (void)teardown
{
    _shutDown = YES;
    [_timer invalidate];
    _timer = nil;
    [NSNotificationCenter.defaultCenter removeObserver:self];
    recorder.reset();
    pendingRecorder.reset();
    for (NSPanel *p in _panels.allValues)
        [p close];
    [_panels removeAllObjects];
}

@end

static void MonitorEvent(enum obs_frontend_event event, void *)
{
    if (event == OBS_FRONTEND_EVENT_FINISHED_LOADING) {
        if (!controls)
            controls = [[MonitorControls alloc] init];
        else
            [controls syncScreens];
    }
    if (event == OBS_FRONTEND_EVENT_SCRIPTING_SHUTDOWN || event == OBS_FRONTEND_EVENT_EXIT) {
        [controls teardown];
        controls = nil;
    }
}

void InstallMonitorControls()
{
    if (NSThread.isMainThread)
        controls = [[MonitorControls alloc] init];
    obs_frontend_add_event_callback(MonitorEvent, nullptr);
}

void RemoveMonitorControls()
{
    obs_frontend_remove_event_callback(MonitorEvent, nullptr);
    [controls teardown];
    controls = nil;
}

static std::string Text(NSString *s)
{
    return s ? s.UTF8String : "";
}

Json MonitorControlsRequest(obs_data_t *args)
{
    if (!controls)
        throw std::runtime_error("Monitor controls are not ready.");
    [controls tick];
    NSString *op = @(obs_data_get_string(args, "action"));
    NSString *uid = @(obs_data_get_string(args, "displayUuid"));
    MonitorPanel *p = uid.length ? controls.panels[uid] : nil;
    if (uid.length && !p)
        throw std::runtime_error("Display is disconnected.");
    if ([op isEqual:@"enableHiDPI"]) {
        if (!p || controls.preparing || controls->recorder || OtherOutputsActive())
            throw std::runtime_error("Select a display and finish active outputs before setting up HiDPI.");
        NSString *error = ConfigureMonitorHiDPI(p.monitor, uid, true);
        if (error) throw std::runtime_error(Text(error));
        [controls draw:p];
    } else if ([op isEqual:@"configure"]) {
        if (obs_data_has_user_value(args, "folder"))
            throw std::runtime_error("Monitor recordings use a fixed folder on the recording volume.");
        if (obs_data_has_user_value(args, "resolution") || obs_data_has_user_value(args, "quality"))
            throw std::runtime_error("The monitor recorder uses fixed 4K High.");
        bool mic = obs_data_has_user_value(args, "microphone");
        bool systemAudio = obs_data_has_user_value(args, "systemAudio");
        if (mic == systemAudio)
            throw std::runtime_error("Choose one audio setting per configure request.");
        if (systemAudio) {
            [controls applySystemAudio:obs_data_get_bool(args, "systemAudio")];
        } else {
            NSString *device = @(obs_data_get_string(args, "microphone"));
            if (![[[controls microphones] valueForKey:@"id"] containsObject:device])
                throw std::runtime_error("Choose a connected microphone from status.");
            if (device.length &&
                [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized)
                throw std::runtime_error("Select the microphone in the panel to authorize OBS.");
            [controls applyMic:device panel:controls.panels[controls.activeID ?: controls.panels.allKeys.firstObject]];
            if (controls.lastError.length)
                throw std::runtime_error(Text(controls.lastError));
        }
    } else if ([op isEqual:@"screenshot"]) {
        if (!p || p.takingScreenshot || controls.preparing)
            throw std::runtime_error("Choose an available monitor for the screenshot.");
        [controls snapshot:p.camera];
        if (controls.screenshotError) throw std::runtime_error(Text(controls.screenshotError));
    } else if ([op isEqual:@"revealLatest"]) {
        [controls revealLatest:p ?: controls.panels.allValues.firstObject];
    } else if ([op isEqual:@"reviewCleanup"]) {
        NSString *scope = @(obs_data_get_string(args, "scope"));
        NSArray *scopes = @[@"today", @"exceptToday", @"all"];
        NSUInteger index = [scopes indexOfObject:scope];
        if (index == NSNotFound || !p)
            throw std::runtime_error("Choose a displayUuid and cleanup scope.");
        [controls reviewCleanup:(MonitorCleanupScope)index panel:p];
    } else if ([op isEqual:@"startTogether"]) {
        if (controls.preparing || controls->recorder || controls.reviewing)
            throw std::runtime_error("Finish the current recording or cleanup first.");
        OBSDataArrayAutoRelease list = obs_data_get_array(args, "members");
        NSMutableArray *members = [NSMutableArray array];
        for (size_t i = 0; i < obs_data_array_count(list); i++) {
            OBSDataAutoRelease item = obs_data_array_item(list, i);
            MonitorPanel *member = controls.panels[@(obs_data_get_string(item, "displayUuid"))];
            if (!member || [members containsObject:member]) throw std::runtime_error("Select distinct connected monitors.");
            [members addObject:member];
        }
        if (members.count < 2) throw std::runtime_error("Select at least two monitors.");
        [controls startPanels:members from:members.firstObject];
        if (!controls.preparing) throw std::runtime_error(Text(controls.lastError));
    } else if ([op isEqual:@"start"] || [op isEqual:@"expand"] || [op isEqual:@"collapse"]) {
        if (!p)
            throw std::runtime_error("Select a displayUuid from status.");
        if ([op isEqual:@"start"]) {
            if (controls.reviewing) throw std::runtime_error("Finish the cleanup confirmation first.");
            if (controls.preparing || controls->recorder)
                throw std::runtime_error("A monitor is already recording.");
            [p.primary performClick:nil];
            if (!controls.preparing && !controls->recorder)
                throw std::runtime_error(Text(controls.lastError));
        } else {
            p.expanded = [op isEqual:@"expand"];
            if (!p.expanded && [controls.pickerID isEqual:p.displayID]) controls.pickerID = nil;
            [controls draw:p];
        }
    } else if ([op isEqual:@"stop"] || [op isEqual:@"pause"] || [op isEqual:@"resume"]) {
        if ((!controls->recorder && !(controls.preparing && [op isEqual:@"stop"])) || (uid.length && !controls.activePaths[uid]))
            throw std::runtime_error("No recording on this monitor.");
        MonitorPanel *active = p ?: controls.panels[controls.activeID];
        if (controls.awaitingPause && ![op isEqual:@"pause"])
            throw std::runtime_error("The pause is saving to the SSD. Wait for Saved before continuing.");
        if ([op isEqual:@"stop"])
            [active.stopButton performClick:nil];
        else if (controls->recorder->paused() != [op isEqual:@"pause"])
            [active.primary performClick:nil];
    } else if (![op isEqual:@"status"] && op.length)
        throw std::runtime_error("Unknown monitor action.");
    Json displays = Json::array();
    NSArray<MonitorPanel *> *ordered = [controls orderedPanels];
    for (MonitorPanel *panel in ordered) {
        CGDirectDisplayID did = [panel.monitor.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        CGDisplayModeRef mode = CGDisplayCopyDisplayMode(did);
        CGRect desktop = CGDisplayBounds(did);
        displays.push_back({{"displayUuid", Text(panel.displayID)}, {"name", Text(panel.displayName)}, {"expanded", bool(panel.expanded)},
                            {"selectionLabel", Text([controls pickerLabel:panel ordered:ordered])},
                            {"desktopX", desktop.origin.x}, {"desktopY", desktop.origin.y},
                            {"sourceWidth", mode ? CGDisplayModeGetPixelWidth(mode) : 0},
                            {"sourceHeight", mode ? CGDisplayModeGetPixelHeight(mode) : 0},
                            {"desktopWidth", mode ? CGDisplayModeGetWidth(mode) : 0},
                            {"desktopHeight", mode ? CGDisplayModeGetHeight(mode) : 0},
                            {"hiDPIConfigured", MonitorHiDPIEnabled(panel.displayID)}});
        if (mode) CGDisplayModeRelease(mode);
    }
    Json response = {
        {      "state", controls.preparing ? "starting" : !controls->recorder ? "idle"
 : controls.stopping            ? "stopping"
 : controls.resumeDeadline ? "resuming"
 : controls.awaitingPause ? "pausing"
 : controls->recorder->paused() ? "paused"
 : "recording"                                                },
        {"displayUuid",                                       Text(controls.activeID)},
        {   "displays",                                                      displays},
        {     "folder",                                    Text(MonitorRecordingRoot().path)},
        { "microphone",                                     Text(controls.microphone)},
        {"systemAudio",                             bool(controls.systemAudioEnabled)},
        {   "lastFile",                                       Text(controls.lastPath)},
        {      "error",                                      Text(controls.lastError)}
    };
    response["activeDisplayUuids"] = Json::array();
    response["lastFiles"] = Json::object();
    for (NSString *key in controls.activePaths) response["activeDisplayUuids"].push_back(Text(key));
    for (NSString *key in controls.lastFiles) response["lastFiles"][Text(key)] = Text(controls.lastFiles[key]);
    response["resolution"] = "4k";
    response["quality"] = "high";
    response["captureMode"] = "currentDisplayMode";
    response["screenshotPending"] = bool(p.takingScreenshot);
    response["finderPending"] = controls.finderRequest != nil;
    response["finderError"] = Text(controls.finderError);
    response["lastScreenshot"] = Text(p ? p.screenshotPath : controls.lastScreenshot);
    response["screenshotError"] = Text(p ? p.captureError : controls.screenshotError);
    response["storageBytes"] = controls.storageBytes ? Json(controls.storageBytes.unsignedLongLongValue) : Json(nullptr);
    response["cleanupPending"] = bool(controls.reviewing);
    response["estimatedMBPerMinute"] = MBPerMinute(controls.highFps);
    if (!op.length || [op isEqual:@"status"]) {
        auto &devices = response["microphones"] = Json::array();
        for (NSDictionary *device in [controls microphones])
            devices.push_back({
                {  "id",   Text(device[@"id"])},
                {"name", Text(device[@"name"])}
            });
        response["microphoneAuthorized"] = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] ==
                                           AVAuthorizationStatusAuthorized;
    }
    return response;
}
