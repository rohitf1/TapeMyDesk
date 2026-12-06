// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#include "MonitorRecordingStorage.hpp"
#include <stdexcept>
#include <unordered_set>
#include <vector>
#include <memory>
#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

NSURL *MonitorRecordingRoot()
{
    NSString *name = [NSUserDefaults.standardUserDefaults stringForKey:@"RecordingVolumeName"];
    if (!name.length || [name containsString:@"/"] || [name isEqualToString:@"."] || [name isEqualToString:@".."])
        name = @"External SSD";
    NSURL *volumes = [NSURL fileURLWithPath:@"/Volumes" isDirectory:YES];
    NSURL *volume = [volumes URLByAppendingPathComponent:name isDirectory:YES];
    return [volume URLByAppendingPathComponent:@"OBS Recordings" isDirectory:YES];
}

static void EnsureDirectory(NSURL *directory)
{
    NSFileManager *files = NSFileManager.defaultManager;
    NSError *error = nil;
    if ([files createDirectoryAtURL:directory withIntermediateDirectories:NO attributes:nil error:&error])
        return;
    struct stat info{};
    if (error.code == NSFileWriteFileExistsError && lstat(directory.fileSystemRepresentation, &info) == 0 && S_ISDIR(info.st_mode))
        return;
    NSString *message = [NSString stringWithFormat:@"Cannot create %@. %@", directory.path, error.localizedDescription];
    throw std::runtime_error(message.UTF8String);
}

static NSDateFormatter *LocalStamp()
{
    NSDateFormatter *stamp = [[NSDateFormatter alloc] init];
    stamp.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    stamp.calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    stamp.timeZone = NSTimeZone.localTimeZone;
    stamp.dateFormat = @"yyyy-MM-dd";
    return stamp;
}

static NSURL *RecordingFileInRoot(NSURL *root, NSDate *startedAt, NSString *displayName, NSString *extension)
{
    NSDateFormatter *stamp = LocalStamp();
    NSString *day = [stamp stringFromDate:startedAt];
    NSURL *daily = [root URLByAppendingPathComponent:day isDirectory:YES];
    EnsureDirectory(root);
    EnsureDirectory(daily);

    stamp.dateFormat = @"HH.mm.ss";
    NSString *time = [stamp stringFromDate:startedAt];
    NSString *name = [displayName stringByReplacingOccurrencesOfString:@"/" withString:@"-"];
    NSURL *file;
    do {
        NSString *suffix = [NSUUID.UUID.UUIDString substringToIndex:8];
        NSString *filename = [NSString stringWithFormat:@"%@ %@ %@ %@.%@", name, day, time, suffix, extension];
        file = [daily URLByAppendingPathComponent:filename isDirectory:NO];
    } while ([NSFileManager.defaultManager fileExistsAtPath:file.path]);
    return file;
}

NSURL *MountedMonitorRecordingRoot()
{
    NSURL *root = MonitorRecordingRoot();
    NSURL *volume = root.URLByDeletingLastPathComponent;
    NSNumber *mounted = nil;
    if (![volume getResourceValue:&mounted forKey:NSURLIsVolumeKey error:nil] || !mounted.boolValue)
        throw std::runtime_error([[NSString stringWithFormat:@"Connect the recording volume %@.", volume.lastPathComponent] UTF8String]);

    return root;
}

NSURL *MonitorRecordingFile(NSDate *startedAt, NSString *displayName)
{
    return RecordingFileInRoot(MountedMonitorRecordingRoot(), startedAt, displayName, @"mp4");
}

NSURL *EnsureMonitorRecordingRoot()
{
    NSURL *root = MountedMonitorRecordingRoot();
    EnsureDirectory(root);
    return root;
}

NSURL *MonitorScreenshotFile(NSDate *at, NSString *displayName)
{
    return RecordingFileInRoot(MountedMonitorRecordingRoot(), at, [@"Screenshot " stringByAppendingString:displayName], @"png");
}

namespace {
struct FD {
    int value;
    explicit FD(int fd) : value(fd) {}
    ~FD() { if (value >= 0) close(value); }
    FD(const FD &) = delete;
};

struct Clip {
    NSArray<NSString *> *__strong parts;
    struct stat info;
};

static int OpenDirectory(int parent, const char *name)
{
    return openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
}

static void StorageError(NSString *operation)
{
    throw std::runtime_error([NSString stringWithFormat:@"%@. %s", operation, strerror(errno)].UTF8String);
}

static bool IsDateFolder(NSString *name, NSDateFormatter *formatter)
{
    if (name.length != 10)
        return false;
    NSDate *date = [formatter dateFromString:name];
    return date && [[formatter stringFromDate:date] isEqual:name];
}

static bool VideoFile(NSString *name)
{
    static NSSet *types = [NSSet setWithArray:@[@"mp4", @"mkv", @"mov", @"flv", @"ts", @"m2ts", @"webm", @"avi", @"m4v"]];
    return [types containsObject:name.pathExtension.lowercaseString];
}
}

@implementation MonitorRecordingInventory {
    NSURL *_root;
    struct stat _rootInfo;
    std::vector<Clip> _clips;
    std::unordered_set<ino_t> _countedLinks;
}

- (NSUInteger)clipCount { return _clips.size(); }

- (void)scan:(int)fd parts:(NSArray<NSString *> *)parts day:(NSString *)folderDay
       scope:(MonitorCleanupScope)scope formatter:(NSDateFormatter *)formatter
{
    DIR *listing = fdopendir(dup(fd));
    if (!listing)
        StorageError(@"Cannot list the recordings folder");
    std::unique_ptr<DIR, decltype(&closedir)> entries(listing, closedir);
    for (;;) {
        errno = 0;
        dirent *entry = readdir(listing);
        if (!entry) {
            if (errno) StorageError(@"Cannot finish listing recordings");
            break;
        }
        if (!strcmp(entry->d_name, ".") || !strcmp(entry->d_name, ".."))
            continue;
        struct stat info{};
        if (fstatat(fd, entry->d_name, &info, AT_SYMLINK_NOFOLLOW)) {
            if (errno == ENOENT) continue;
            StorageError(@"Cannot read a recording entry");
        }
        if (info.st_dev != _rootInfo.st_dev)
            continue;
        NSString *name = [NSFileManager.defaultManager stringWithFileSystemRepresentation:entry->d_name
                                                                                   length:strlen(entry->d_name)];
        if (S_ISDIR(info.st_mode)) {
            FD child(OpenDirectory(fd, entry->d_name));
            if (child.value < 0) {
                if (errno == ENOENT || errno == ENOTDIR || errno == ELOOP) continue;
                StorageError(@"Cannot read a recording subfolder");
            }
            NSString *day = !parts.count && IsDateFolder(name, formatter) ? name : folderDay;
            [self scan:child.value parts:[parts arrayByAddingObject:name] day:day scope:scope formatter:formatter];
        } else if (S_ISREG(info.st_mode)) {
            if (info.st_nlink == 1 || _countedLinks.insert(info.st_ino).second)
                _bytesOnDisk += (uint64_t)info.st_blocks * 512;
            if (scope == MonitorUsageOnly || !VideoFile(name)) continue;
            // Before date folders existed, OBS wrote into other directories under this root.
            NSString *day = folderDay ?: [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:info.st_birthtimespec.tv_sec]];
            bool today = [day isEqual:_day];
            if ((scope == MonitorCleanupToday && !today) || (scope == MonitorCleanupExceptToday && today))
                continue;
            _clips.push_back({[parts arrayByAddingObject:name], info});
            _clipBytes += info.st_size;
        }
    }
}

- (instancetype)initWithRoot:(NSURL *)root date:(NSDate *)date scope:(MonitorCleanupScope)scope
{
    if (!(self = [super init])) return nil;
    _root = root;
    NSDateFormatter *formatter = LocalStamp();
    _day = [formatter stringFromDate:date];
    FD dir(OpenDirectory(AT_FDCWD, root.fileSystemRepresentation));
    if (dir.value < 0) {
        if (errno == ENOENT) return self;
        StorageError(@"Cannot open the recordings folder");
    }
    if (fstat(dir.value, &_rootInfo)) StorageError(@"Cannot inspect the recordings folder");
    [self scan:dir.value parts:@[] day:nil scope:scope formatter:formatter];
    return self;
}

- (NSURL *)newestVideoExceptPaths:(NSSet<NSString *> *)excluded
{
    NSURL *latest = nil;
    std::pair<time_t, long> newest{};
    for (const auto &clip : _clips) {
        const auto &stamp = clip.info.st_birthtimespec;
        const auto time = std::make_pair(stamp.tv_sec, stamp.tv_nsec);
        if (!clip.info.st_size || (latest && time < newest)) continue;
        NSURL *file = [_root URLByAppendingPathComponent:[NSString pathWithComponents:clip.parts]];
        if ([excluded containsObject:file.path]) continue;
        if (latest && time == newest && [latest.path compare:file.path] != NSOrderedAscending) continue;
        latest = file;
        newest = time;
    }
    return latest;
}

- (NSArray<NSURL *> *)trashConfirmedClips
{
    NSMutableArray *trashed = [NSMutableArray array];
    if (_clips.empty()) return trashed;
    FD root(OpenDirectory(AT_FDCWD, _root.fileSystemRepresentation));
    struct stat rootInfo{};
    if (root.value < 0 || fstat(root.value, &rootInfo) || rootInfo.st_dev != _rootInfo.st_dev || rootInfo.st_ino != _rootInfo.st_ino)
        throw std::runtime_error("The recordings folder changed. Review the files again.");
    for (const auto &clip : _clips) {
        FD parent(dup(root.value));
        for (NSUInteger i = 0; i + 1 < clip.parts.count; ++i) {
            int child = OpenDirectory(parent.value, clip.parts[i].fileSystemRepresentation);
            if (child < 0) StorageError(@"A recording folder changed during cleanup");
            close(parent.value);
            parent.value = child;
        }
        const char *name = clip.parts.lastObject.fileSystemRepresentation;
        struct stat current{};
        if (fstatat(parent.value, name, &current, AT_SYMLINK_NOFOLLOW)) {
            if (errno == ENOENT) continue;
            StorageError(@"Cannot check a recording");
        }
        if (!S_ISREG(current.st_mode) || current.st_dev != clip.info.st_dev || current.st_ino != clip.info.st_ino ||
            current.st_size != clip.info.st_size || current.st_mtimespec.tv_sec != clip.info.st_mtimespec.tv_sec ||
            current.st_mtimespec.tv_nsec != clip.info.st_mtimespec.tv_nsec)
            throw std::runtime_error("A recording changed during cleanup. Review the remaining files again.");
        NSURL *url = [_root URLByAppendingPathComponent:[NSString pathWithComponents:clip.parts]];
        NSURL *ref = url.fileReferenceURL;
        struct stat target{};
        if (!ref || lstat(ref.fileSystemRepresentation, &target) || current.st_ino != target.st_ino || current.st_dev != target.st_dev)
            throw std::runtime_error("The recording moved. Review the remaining files again.");
        NSURL *destination = nil;
        NSError *error = nil;
        if (![NSFileManager.defaultManager trashItemAtURL:ref resultingItemURL:&destination error:&error])
            throw std::runtime_error(error.localizedDescription.UTF8String ?: "Could not move the recording to Trash.");
        if (destination) [trashed addObject:destination];
    }
    return trashed;
}
@end
