// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#import "MonitorScreenshot.hpp"
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <ImageIO/ImageIO.h>

void CaptureMonitorPNG(CGDirectDisplayID displayID, NSURL *file, void (^completion)(NSString *))
{
    if (@available(macOS 14.0, *)) {
        [SCShareableContent getShareableContentExcludingDesktopWindows:NO onScreenWindowsOnly:YES
            completionHandler:^(SCShareableContent *content, NSError *error) {
                SCDisplay *target = nil;
                for (SCDisplay *display in content.displays)
                    if (display.displayID == displayID) { target = display; break; }
                if (!target) { completion(error.localizedDescription ?: @"This monitor is unavailable."); return; }
                NSMutableArray *excluded = [NSMutableArray array];
                for (SCWindow *window in content.windows)
                    if (window.owningApplication.processID == NSProcessInfo.processInfo.processIdentifier &&
                        [window.title hasPrefix:@"OBS Monitor Controls "]) [excluded addObject:window];
                SCContentFilter *filter = [[SCContentFilter alloc] initWithDisplay:target excludingWindows:excluded];
                CGDisplayModeRef mode = CGDisplayCopyDisplayMode(displayID);
                if (!mode) { completion(@"The monitor disconnected."); return; }
                SCStreamConfiguration *config = [SCStreamConfiguration new];
                config.width = CGDisplayModeGetPixelWidth(mode);
                config.height = CGDisplayModeGetPixelHeight(mode);
                CGDisplayModeRelease(mode);
                config.captureResolution = SCCaptureResolutionBest;
                config.showsCursor = NO;
                [SCScreenshotManager captureImageWithFilter:filter configuration:config completionHandler:^(CGImageRef image, NSError *failure) {
                    if (!image) { completion(failure.localizedDescription ?: @"No screenshot was returned."); return; }
                    NSMutableData *png = [NSMutableData data];
                    CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)png, CFSTR("public.png"), 1, nullptr);
                    if (!dest) { completion(@"Could not create the PNG."); return; }
                    CGImageDestinationAddImage(dest, image, nullptr);
                    bool saved = CGImageDestinationFinalize(dest);
                    CFRelease(dest);
                    NSError *writeError = nil;
                    if (!saved || ![png writeToURL:file options:NSDataWritingAtomic error:&writeError]) {
                        completion(writeError.localizedDescription ?: @"Could not save the PNG."); return;
                    }
                    completion(nil);
                }];
            }];
    } else {
        completion(@"Monitor screenshots require macOS 14 or later.");
    }
}
