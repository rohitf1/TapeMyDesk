// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#import <AppKit/AppKit.h>

// Restore only modes explicitly enrolled on this Mac, and only at the saved desktop size and refresh rate.
NSString *ConfigureMonitorHiDPI(NSScreen *screen, NSString *uuid, bool enroll);
bool MonitorHiDPIEnabled(NSString *uuid);
