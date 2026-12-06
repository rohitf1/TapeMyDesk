// Run on macOS, linking MonitorRecordingStorage.mm with Foundation and -fobjc-arc.
#import "../../obs-studio/plugins/obs-websocket/src/MonitorRecordingStorage.hpp"
#include <cassert>
#include <initializer_list>
#include <stdexcept>
#include <sys/stat.h>
#include <unistd.h>

static NSURL *Child(NSURL *parent, NSString *name) { return [parent URLByAppendingPathComponent:name]; }

static NSURL *Folder(NSURL *parent, NSString *name)
{
    NSURL *path = Child(parent, name);
    assert([NSFileManager.defaultManager createDirectoryAtURL:path withIntermediateDirectories:NO attributes:nil error:nil]);
    return path;
}

static NSURL *File(NSURL *parent, NSString *name)
{
    NSURL *path = Child(parent, name);
    assert([@"test recording" writeToURL:path atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    return path;
}

static bool Exists(NSURL *url) { return [NSFileManager.defaultManager fileExistsAtPath:url.path]; }

int main()
{
    @autoreleasepool {
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        for (NSString *volume in @[@"Video SSD", @"..", @"nested/path"]) {
            [defaults setVolatileDomain:@{@"RecordingVolumeName": volume} forName:NSArgumentDomain];
            NSString *expected = [volume isEqualToString:@"Video SSD"] ? @"/Volumes/Video SSD/OBS Recordings"
                                                                       : @"/Volumes/External SSD/OBS Recordings";
            assert([MonitorRecordingRoot().path isEqualToString:expected]);
        }
        [defaults removeVolatileDomainForName:NSArgumentDomain];
        NSFileManager *fm = NSFileManager.defaultManager;
        NSURL *temp = Folder(fm.temporaryDirectory, NSUUID.UUID.UUIDString);
        NSURL *outside = Folder(temp, @"Outside"), *protectedClip = File(outside, @"private.mp4");
        NSURL *library = Folder(temp, @"Finder");
        auto newest = ^(NSSet<NSString *> *excluded) {
            MonitorRecordingInventory *files = [[MonitorRecordingInventory alloc] initWithRoot:library date:NSDate.date scope:MonitorCleanupAll];
            return [files newestVideoExceptPaths:excluded].path;
        };
        NSURL *day = Folder(library, @"2026-01-01");
        NSURL *first = File(day, @"z-first.mp4");
        assert([fm setAttributes:@{NSFileCreationDate: [NSDate dateWithTimeIntervalSince1970:1700000000]}
                    ofItemAtPath:first.path error:nil]);
        NSURL *second = File(day, @"a-second.mp4");
        File(day, @"screenshot.png");
        assert([NSData.data writeToURL:Child(day, @"empty.mp4") atomically:YES]);
        assert(!symlink(protectedClip.fileSystemRepresentation, Child(day, @"external.mp4").fileSystemRepresentation));
        assert([newest(nil) isEqual:second.path]);
        assert([newest([NSSet setWithObject:second.path]) isEqual:first.path]);
        NSSet *both = [NSSet setWithArray:@[first.path, second.path]];
        assert(newest(both) == nil);
        assert([fm removeItemAtURL:second error:nil]);
        assert([newest(nil) isEqual:first.path]);
        assert(newest([NSSet setWithObject:first.path]) == nil);
        for (auto scope : {MonitorCleanupToday, MonitorCleanupExceptToday, MonitorCleanupAll}) {
            NSURL *root = Folder(temp, NSUUID.UUID.UUIDString);
            auto scan = ^{return [[MonitorRecordingInventory alloc] initWithRoot:root date:NSDate.date scope:scope];};
            NSURL *today = File(Folder(root, scan().day), @"today.mp4");
            NSURL *old = File(Folder(root, @"2000-01-01"), @"old.MKV");
            NSURL *legacy = File(Folder(root, @"Previous runs"), @"legacy.mov");
            NSURL *note = File(root, @"notes.txt");
            assert(!symlink(outside.fileSystemRepresentation, Child(root, @"outside").fileSystemRepresentation));
            assert(!symlink(protectedClip.fileSystemRepresentation, Child(root, @"linked.mp4").fileSystemRepresentation));
            MonitorRecordingInventory *review = scan();
            assert(review.clipCount == (scope == MonitorCleanupToday ? 2 : scope == MonitorCleanupAll ? 3 : 1));
            unsigned long long bytes = 0;
            for (NSURL *url in @[today, old, legacy, note]) {
                struct stat info{}; assert(!stat(url.fileSystemRepresentation, &info)); bytes += info.st_blocks * 512;
            }
            assert(bytes == review.bytesOnDisk);
            NSURL *late = File(root, @"new-after-confirmation.mp4");
            NSArray *trashed = [review trashConfirmedClips];
            assert(trashed.count == review.clipCount);
            for (NSURL *testClip in trashed) {
                assert([[NSString stringWithContentsOfURL:testClip encoding:NSUTF8StringEncoding error:nil] isEqual:@"test recording"]);
                assert([fm removeItemAtURL:testClip error:nil]);
            }
            assert(Exists(note) && Exists(late) && Exists(protectedClip));
            assert(Exists(today) == (scope == MonitorCleanupExceptToday));
            assert(Exists(legacy) == (scope == MonitorCleanupExceptToday));
            assert(Exists(old) == (scope == MonitorCleanupToday));
        }
        NSURL *root = Folder(temp, @"Changed");
        NSURL *clip = File(root, @"in-progress.mp4");
        auto review = [[MonitorRecordingInventory alloc] initWithRoot:root date:NSDate.date scope:MonitorCleanupAll];
        assert([@"longer recording" writeToURL:clip atomically:NO encoding:NSUTF8StringEncoding error:nil]);
        bool refused = false;
        try { [review trashConfirmedClips]; } catch (const std::exception &) { refused = true; }
        assert(refused && Exists(clip));
        assert([fm removeItemAtURL:temp error:nil]);
        puts("Passed all three cleanup scopes, disk usage, legacy clips, symlinks, changed and newly added files.");
    }
}
