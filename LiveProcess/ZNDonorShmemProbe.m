#import "ZNDonorShmemProbe.h"
#import "StrataRAMDonorTest.h"
#import "../Shared/ZNDonorShmemEnvelope.h"
#import <mach/mach.h>
#import <os/proc.h>
#import <sys/mman.h>
#import <sys/statvfs.h>
#import <fcntl.h>
#import <unistd.h>

static uint64_t ZNProbeFootprint(void) {
    task_vm_info_data_t info = {0};
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    return task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) == KERN_SUCCESS
        ? info.phys_footprint : 0;
}

static void ZNProbeSave(NSURL *url, NSArray *results, BOOL complete) {
    NSDictionary *report = @{@"testName":@"ZN Donor XPC Shmem Probe",
        @"timestamp":@(NSDate.date.timeIntervalSince1970), @"complete":@(complete), @"results":results};
    NSData *data = [NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:nil];
    [data writeToURL:url options:NSDataWritingAtomic error:nil];
}

static BOOL ZNProbeWait(dispatch_semaphore_t done) {
    return dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC)) == 0;
}

void ZNRunDonorShmemProbe(NSXPCListenerEndpoint *endpoint, NSString *appGroupID) {
    NSURL *root = [NSFileManager.defaultManager containerURLForSecurityApplicationGroupIdentifier:appGroupID];
    if (!endpoint || !root) return;
    NSURL *directory = [root URLByAppendingPathComponent:@"Library/StrataDiagnostics" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *url = [directory URLByAppendingPathComponent:@"donor-shmem-probe.json"];

    NSXPCConnection *connection = [[NSXPCConnection alloc] initWithListenerEndpoint:endpoint];
    connection.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(ZNDonorGuestBridgeV1)];
    ZNDonorAllowShmemClasses(connection.remoteObjectInterface);
    [connection resume];

    NSArray<NSString *> *names = @[@"file-backed", @"anonymous", @"anonymous-library-touched", @"memory-entry-library-touched"];
    NSMutableArray *results = [NSMutableArray array];
    for (NSUInteger variant = 0; variant < names.count; variant++) {
        @autoreleasepool {
            NSMutableDictionary *result = [@{@"name":names[variant], @"ok":@NO} mutableCopy];
            [results addObject:result];
            // Saved before each step: if iOS kills the process, this shows where.
            ZNProbeSave(url, results, NO);
            if (os_proc_available_memory() < 600ull * 1024ull * 1024ull) {
                result[@"error"] = @"LiveProcess headroom is too low for the probe."; continue;
            }
            dispatch_semaphore_t prepared = dispatch_semaphore_create(0);
            __block ZNDonorShmemEnvelope *envelope = nil;
            __block uint64_t hostBefore = 0;
            __block NSString *failure = nil;
            id<ZNDonorGuestBridgeV1> proxy = [connection remoteObjectProxyWithErrorHandler:^(NSError *error) {
                failure = error.localizedDescription;
                dispatch_semaphore_signal(prepared);
            }];
            [proxy prepareShmemProbeVariant:variant reply:^(ZNDonorShmemEnvelope *value, uint64_t footprint, NSString *message) {
                envelope = value; hostBefore = footprint; failure = message;
                dispatch_semaphore_signal(prepared);
            }];
            if (!ZNProbeWait(prepared) || !envelope) { result[@"error"] = failure ?: @"Prepare timed out."; continue; }

            uint64_t guestBefore = ZNProbeFootprint();
            void *mapping = NULL;
            size_t size = [envelope mapRegion:&mapping];
            if (!size) { result[@"error"] = @"xpc_shmem_map failed."; continue; }
            arc4random_buf(mapping, size);
            uint64_t nonce = ((uint64_t *)mapping)[0];
            uint64_t guestAfter = ZNProbeFootprint();

            dispatch_semaphore_t finished = dispatch_semaphore_create(0);
            __block BOOL same = NO;
            __block uint64_t hostAfter = 0;
            id<ZNDonorGuestBridgeV1> finisher = [connection remoteObjectProxyWithErrorHandler:^(NSError *error) {
                (void)error; dispatch_semaphore_signal(finished);
            }];
            [finisher finishShmemProbeWithNonce:nonce reply:^(BOOL matched, uint64_t footprint) {
                same = matched; hostAfter = footprint; dispatch_semaphore_signal(finished);
            }];
            BOOL answered = ZNProbeWait(finished);
            munmap(mapping, size);
            result[@"ok"] = @(answered && same);
            result[@"sizeBytes"] = @(size);
            result[@"guestFootprintDeltaBytes"] = @((int64_t)guestAfter - (int64_t)guestBefore);
            result[@"libraryFootprintDeltaBytes"] = @((int64_t)hostAfter - (int64_t)hostBefore);
        }
    }
    ZNProbeSave(url, results, YES);
    [connection invalidate];
}

static void ZNStressSave(NSURL *url, NSMutableDictionary *report) {
    report[@"timestamp"] = @(NSDate.date.timeIntervalSince1970);
    NSData *data = [NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:nil];
    [data writeToURL:url options:NSDataWritingAtomic error:nil];
}

void ZNRunDonorFileStress(NSString *appGroupID) {
    NSURL *root = [NSFileManager.defaultManager containerURLForSecurityApplicationGroupIdentifier:appGroupID];
    if (!root) return;
    NSURL *directory = [root URLByAppendingPathComponent:@"Library/StrataDiagnostics" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *url = [directory URLByAppendingPathComponent:@"donor-file-stress.json"];

    const size_t step = 256u * 1024u * 1024u, total = 4 * step, page = (size_t)getpagesize();
    NSMutableArray *steps = [NSMutableArray array];
    NSMutableDictionary *report = [@{@"testName":@"ZN Donor File-backed Stress", @"complete":@NO,
        @"targetBytes":@(total), @"steps":steps} mutableCopy];
    // Replaces any older result first, so an early stop is never read as a new pass.
    ZNStressSave(url, report);
    // Disarm first: if iOS kills the process here, the next launch must not repeat the test.
    NSUserDefaults *shared = [[NSUserDefaults alloc] initWithSuiteName:appGroupID];
    [shared setBool:NO forKey:@"ZN_RAM_DONOR_TEST_ARMED"];
    [shared synchronize];

    struct statvfs disk;
    if (statvfs(directory.fileSystemRepresentation, &disk) != 0 ||
        (uint64_t)disk.f_bavail * disk.f_frsize < 2ull * total) {
        report[@"error"] = @"Less than 2 GiB of free storage."; ZNStressSave(url, report); return;
    }
    NSString *path = [directory URLByAppendingPathComponent:@"donor-file-stress.bin"].path;
    unlink(path.fileSystemRepresentation);
    int fd = open(path.fileSystemRepresentation, O_CREAT | O_EXCL | O_RDWR | O_NOFOLLOW, 0600);
    if (fd < 0) { report[@"error"] = @"Could not create the stress file."; ZNStressSave(url, report); return; }
    // Unlinked right away: the storage is reclaimed even if iOS kills this process.
    unlink(path.fileSystemRepresentation);
    uint8_t *mapping = ftruncate(fd, (off_t)total) == 0
        ? mmap(NULL, total, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0) : MAP_FAILED;
    close(fd);
    if (mapping == MAP_FAILED) { report[@"error"] = @"Could not map the stress file."; ZNStressSave(url, report); return; }

    uint64_t footprintStart = ZNProbeFootprint();
    NSTimeInterval started = NSProcessInfo.processInfo.systemUptime;
    size_t written = 0;
    while (written < total) {
        if (os_proc_available_memory() < 400ull * 1024ull * 1024ull) {
            report[@"error"] = @"Stopped: process headroom fell below 400 MiB."; break;
        }
        if (NSProcessInfo.processInfo.systemUptime - started > 60) {
            report[@"error"] = @"Stopped: 60 second time budget used."; break;
        }
        NSTimeInterval begin = NSProcessInfo.processInfo.systemUptime;
        // Random data so memory compression cannot hide the cost.
        arc4random_buf(mapping + written, step);
        for (size_t offset = written; offset < written + step; offset += page)
            *(uint64_t *)(mapping + offset) = offset;
        written += step;
        [steps addObject:@{@"writtenBytes":@(written),
            @"writeSeconds":@(NSProcessInfo.processInfo.systemUptime - begin),
            @"footprintDeltaBytes":@((int64_t)ZNProbeFootprint() - (int64_t)footprintStart),
            @"availableBytes":@(os_proc_available_memory())}];
        // Saved after each step: if iOS kills the process, this shows how far it got.
        ZNStressSave(url, report);
    }

    NSTimeInterval begin = NSProcessInfo.processInfo.systemUptime;
    uint64_t mismatches = 0;
    for (size_t offset = 0; offset < written; offset += page)
        if (*(volatile uint64_t *)(mapping + offset) != offset) mismatches++;
    report[@"rereadSeconds"] = @(NSProcessInfo.processInfo.systemUptime - begin);
    report[@"mismatchedPages"] = @(mismatches);
    report[@"complete"] = @(written == total && mismatches == 0);
    munmap(mapping, total);
    ZNStressSave(url, report);
}
