// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#import "MonitorHiDPI.hpp"
#include <obs.h>
#include <cmath>
#include <cstring>
#include <dlfcn.h>

static NSString *const Targets = @"OBSMonitorHiDPIDisplays";

bool MonitorHiDPIEnabled(NSString *uuid)
{
    return [NSUserDefaults.standardUserDefaults dictionaryForKey:Targets][uuid] != nil;
}

// WindowServer's full mode catalog also contains same-size 2× modes that
// CGDisplayCopyAllDisplayModes omits on standard-density external displays.
// Validate the descriptor layout against the active, publicly reported mode.
struct ModeDescription {
    uint32_t mode, flags, width, height, depth;
    uint32_t reserved[42];
    uint16_t reserved16, hz;
    uint32_t reserved32[4];
    float density;
};
static_assert(sizeof(ModeDescription) == 0xd4);

NSString *ConfigureMonitorHiDPI(NSScreen *screen, NSString *uuid, bool enroll)
{
    CGDirectDisplayID display = [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
    if (!CGDisplayIsActive(display) || CGDisplayIsBuiltin(display) || CGDisplayIsInMirrorSet(display))
        return @"HiDPI setup requires an independent external monitor.";
    id original = CFBridgingRelease(CGDisplayCopyDisplayMode(display));
    CGDisplayModeRef before = (__bridge CGDisplayModeRef)original;
    if (!before) return @"The monitor disconnected.";
    size_t w = CGDisplayModeGetWidth(before), h = CGDisplayModeGetHeight(before);
    double hz = CGDisplayModeGetRefreshRate(before);
    if (!w || !h || hz <= 0) return @"Cannot identify a fixed display mode and refresh rate.";
    NSArray *geometry = @[@(w), @(h), @(lround(hz * 100))];
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSMutableDictionary *saved = [[prefs dictionaryForKey:Targets] mutableCopy] ?: [NSMutableDictionary dictionary];
    bool remembered = [saved[uuid] isEqual:geometry];
    if (!enroll && !remembered) return nil;
    bool already = CGDisplayModeGetPixelWidth(before) == 2*w && CGDisplayModeGetPixelHeight(before) == 2*h;
    if (already && remembered) return nil;

    using Count = void (*)(CGDirectDisplayID, int *);
    using Describe = void (*)(CGDirectDisplayID, int, ModeDescription *, int);
    using Set = CGError (*)(CGDisplayConfigRef, CGDirectDisplayID, int);
    static auto count = reinterpret_cast<Count>(dlsym(RTLD_DEFAULT, "CGSGetNumberOfDisplayModes"));
    static auto describe = reinterpret_cast<Describe>(dlsym(RTLD_DEFAULT, "CGSGetDisplayModeDescriptionOfLength"));
    static auto set = reinterpret_cast<Set>(dlsym(RTLD_DEFAULT, "CGSConfigureDisplayMode"));
    if (!count || !describe || !set) return @"This macOS version does not expose the required display modes.";
    int current = CGDisplayModeGetIODisplayModeID(before), total = 0, target = -1;
    count(display, &total);
    if (current < 0 || current >= total || total > 65536) return @"Cannot verify the current display mode.";
    ModeDescription active{};
    describe(display, current, &active, sizeof(active));
    if (active.mode != (uint32_t)current || active.width != w || active.height != h ||
        active.hz != lround(hz) || std::abs(active.density * w - CGDisplayModeGetPixelWidth(before)) > 0.5)
        return @"This monitor's mode catalog does not match its active desktop.";

    if (already) target = current;
    for (int i = 0; target < 0 && i < total; ++i) {
        ModeDescription m{};
        describe(display, i, &m, sizeof(m));
        if (m.mode == (uint32_t)i && (m.flags & kDisplayModeValidFlag) &&
            !(m.flags & (kDisplayModeInterlacedFlag | kDisplayModeStretchedFlag)) &&
            m.width == w && m.height == h && m.hz == active.hz && m.depth == active.depth && m.density == 2.0f)
            target = i;
    }
    if (target < 0) return @"No 2× mode matches this monitor's current desktop size and refresh rate.";

    auto apply = [&](int mode, CGConfigureOption scope) {
        CGDisplayConfigRef config = nullptr;
        CGError err = CGBeginDisplayConfiguration(&config);
        if (err != kCGErrorSuccess) return err;
        err = set(config, display, mode);
        if (err != kCGErrorSuccess) { CGCancelDisplayConfiguration(config); return err; }
        return CGCompleteDisplayConfiguration(config, scope);
    };
    CGRect bounds = CGDisplayBounds(display);
    bool main = CGDisplayIsMain(display);
    auto matches = [&] {
        id value = CFBridgingRelease(CGDisplayCopyDisplayMode(display));
        CGDisplayModeRef m = (__bridge CGDisplayModeRef)value;
        return m && CGRectEqualToRect(CGDisplayBounds(display), bounds) && CGDisplayIsMain(display) == main &&
               !CGDisplayIsInMirrorSet(display) && CGDisplayModeGetWidth(m) == w && CGDisplayModeGetHeight(m) == h &&
               CGDisplayModeGetPixelWidth(m) == 2*w && CGDisplayModeGetPixelHeight(m) == 2*h &&
               std::abs(CGDisplayModeGetRefreshRate(m) - hz) < .02;
    };
    if (!already) {
        if (apply(target, kCGConfigureForSession) != kCGErrorSuccess) return @"macOS declined the HiDPI mode.";
        if (!matches()) {
            if (apply(current, kCGConfigureForSession) != kCGErrorSuccess)
                return @"macOS changed the display unexpectedly and could not restore its previous mode.";
            return @"The requested mode changed desktop geometry or timing. The previous mode was restored.";
        }
    }
    if (enroll) {
        if (apply(target, kCGConfigurePermanently) != kCGErrorSuccess || !matches()) {
            apply(current, kCGConfigurePermanently);
            return @"macOS could not save the verified HiDPI mode.";
        }
        saved[uuid] = geometry;
        [prefs setObject:saved forKey:Targets];
    }
    blog(LOG_INFO, "[Monitor recorder] HiDPI %s: display %s, desktop %zux%zu at %.2f Hz, framebuffer %zux%zu, mirror off",
         enroll ? "saved" : "restored", uuid.UTF8String, w, h, hz, 2*w, 2*h);
    return nil;
}
