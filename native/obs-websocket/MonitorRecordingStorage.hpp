// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#import <Foundation/Foundation.h>

// The local date is taken when the user starts a clip.
NSURL *MonitorRecordingRoot();
NSURL *MonitorScreenshotFile(NSDate *at, NSString *displayName);
NSURL *MonitorRecordingFile(NSDate *startedAt, NSString *displayName);

typedef NS_ENUM(NSInteger, MonitorCleanupScope) { MonitorCleanupToday, MonitorCleanupExceptToday, MonitorCleanupAll, MonitorUsageOnly };

// A scan pins the identities of the files shown in the confirmation.
@interface MonitorRecordingInventory : NSObject
@property (readonly) unsigned long long bytesOnDisk;
@property (readonly) NSUInteger clipCount;
@property (readonly) unsigned long long clipBytes;
@property (readonly, copy) NSString *day;
- (instancetype)initWithRoot:(NSURL *)root date:(NSDate *)date scope:(MonitorCleanupScope)scope;
- (NSArray<NSURL *> *)trashConfirmedClips;
- (NSURL *)newestVideoExceptPaths:(NSSet<NSString *> *)excluded;
@end
NSURL *MountedMonitorRecordingRoot();
NSURL *EnsureMonitorRecordingRoot();
