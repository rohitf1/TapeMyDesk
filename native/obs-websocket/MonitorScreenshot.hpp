// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#import <AppKit/AppKit.h>

void CaptureMonitorPNG(CGDirectDisplayID display, NSURL *file, void (^completion)(NSString *error));
