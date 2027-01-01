// Opt-in, per-guest file-backed memory. Included only by LCBootstrap.m, after litehook.h.
// File pages are not charged to phys_footprint, but iOS may write them to storage.
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <malloc/malloc.h>
#import <os/lock.h>
#import <sys/mman.h>
#import <sys/statvfs.h>
#import <sys/stat.h>
#import <os/proc.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <stdatomic.h>
#import <stdarg.h>
#import <dirent.h>
#import <unistd.h>

typedef NS_ENUM(NSInteger, ZNFileMemoryMode) {
    ZNFileMemoryOff = 0,
    ZNFileMemoryLogOnly = 1,   // count large allocations, change nothing
    ZNFileMemoryNxNative = 2,  // NxNative's own DM_GUEST_FILE mode
    ZNFileMemoryReplace = 3,   // experimental: back large anonymous mmaps with files
    ZNFileMemoryReplaceAll = 4, // Replace, plus large malloc, C++ new and vm_allocate
};

static const size_t ZNFMMinimumBytes = 16u * 1024u * 1024u;
static const uint64_t ZNFMMaximumBytes = 6144ull * 1024ull * 1024ull;
static const uint64_t ZNFMFreeReserveBytes = 2048ull * 1024ull * 1024ull;

static ZNFileMemoryMode znfmMode;
static _Atomic uint64_t znfmEligibleCalls, znfmEligibleBytes, znfmReplacedCalls,
    znfmFailures, znfmReservationCalls, znfmLargest, znfmSerial;
static _Atomic uint64_t znfmReservedBytes, znfmCommittedBytes, znfmShmOpens, znfmShmRedirects,
    znfmSharedShmBytes, znfmSharedFileBytes, znfmVMAllocateBytes, znfmLargestVMAllocate;
static const uint64_t ZNFMShmMinimumFreeBytes = 6144ull * 1024ull * 1024ull;
extern void *hook_dlsym(void *handle, const char *symbol);   // Tweaks/Dyld.m

// Live file-backed regions, kept so the HUD can measure them. Each record holds its own
// descriptor because the file is unlinked. A record without an address counts storage only.
#define ZNFM_REGIONS 256
static _Atomic uint64_t znfmReplacedBytes;
static struct { uintptr_t address; size_t length; int fd; dev_t device; ino_t inode; bool used, capped; } znfmRegions[ZNFM_REGIONS];
static os_unfair_lock znfmRegionLock = OS_UNFAIR_LOCK_INIT;

// Takes ownership of fd. capped: the bytes count toward ZNFMMaximumBytes. Call with the lock held.
static void ZNFMAddRegionLocked(uintptr_t address, size_t length, int fd, bool capped) {
    struct stat info;
    if (fd >= 0 && fstat(fd, &info) == 0) {
        for (int i = 0; i < ZNFM_REGIONS; i++) {
            if (znfmRegions[i].used) continue;
            znfmRegions[i].address = address; znfmRegions[i].length = length; znfmRegions[i].fd = fd;
            znfmRegions[i].device = info.st_dev; znfmRegions[i].inode = info.st_ino; znfmRegions[i].used = true;
            znfmRegions[i].capped = capped;
            return;
        }
    }
    if (fd >= 0) close(fd);
}

static void ZNFMAddRegion(void *address, size_t length, int fd) {
    os_unfair_lock_lock(&znfmRegionLock);
    ZNFMAddRegionLocked((uintptr_t)address, length, fd, true);
    os_unfair_lock_unlock(&znfmRegionLock);
}

// Forget the unmapped range. Call with the lock held.
static void ZNFMForgetRangeLocked(uintptr_t start, size_t length) {
    size_t page = (size_t)getpagesize();
    uintptr_t end = start + ((length + page - 1) & ~(page - 1));
    for (int i = 0; i < ZNFM_REGIONS; i++) {
        if (!znfmRegions[i].used || !znfmRegions[i].address) continue;
        uintptr_t first = znfmRegions[i].address, last = first + znfmRegions[i].length;
        if (end <= first || start >= last) continue;
        // Give unmapped bytes back to the cap, so games that reallocate do not run out.
        if (znfmRegions[i].capped)
            atomic_fetch_sub(&znfmReplacedBytes, (end < last ? end : last) - (start > first ? start : first));
        if (start <= first && end >= last) {
            close(znfmRegions[i].fd);
            znfmRegions[i].used = false;
        } else if (start <= first) {
            znfmRegions[i].address = end;
            znfmRegions[i].length = last - end;
        } else {
            znfmRegions[i].length = start - first;
            if (end < last) ZNFMAddRegionLocked(end, last - end, fcntl(znfmRegions[i].fd, F_DUPFD_CLOEXEC, 0), znfmRegions[i].capped);
        }
    }
}

// The lock spans the system call so a reused address cannot be registered in between.
static int ZNFMHookedMunmap(void *address, size_t length) {
    os_unfair_lock_lock(&znfmRegionLock);
    int result = munmap(address, length);
    if (result == 0) ZNFMForgetRangeLocked((uintptr_t)address, length);
    os_unfair_lock_unlock(&znfmRegionLock);
    return result;
}

static kern_return_t ZNFMHookedVMDeallocate(vm_map_t task, vm_address_t address, vm_size_t size) {
    os_unfair_lock_lock(&znfmRegionLock);
    kern_return_t result = vm_deallocate(task, address, size);
    if (result == KERN_SUCCESS && task == mach_task_self()) ZNFMForgetRangeLocked(address, size);
    os_unfair_lock_unlock(&znfmRegionLock);
    return result;
}

// Storage-only record of a redirected shared memory file, until it is unlinked.
static void ZNFMTrackShmFile(int fd) {
    struct stat info;
    if (fstat(fd, &info) != 0) return;
    os_unfair_lock_lock(&znfmRegionLock);
    bool known = false;
    for (int i = 0; i < ZNFM_REGIONS && !known; i++)
        known = znfmRegions[i].used && znfmRegions[i].device == info.st_dev && znfmRegions[i].inode == info.st_ino;
    if (!known) ZNFMAddRegionLocked(0, 0, fcntl(fd, F_DUPFD_CLOEXEC, 0), false);
    os_unfair_lock_unlock(&znfmRegionLock);
}

static void ZNFMForgetShmFile(const char *path) {
    struct stat info;
    if (stat(path, &info) != 0) return;
    os_unfair_lock_lock(&znfmRegionLock);
    for (int i = 0; i < ZNFM_REGIONS; i++) {
        if (!znfmRegions[i].used || znfmRegions[i].address ||
            znfmRegions[i].device != info.st_dev || znfmRegions[i].inode != info.st_ino) continue;
        close(znfmRegions[i].fd);
        znfmRegions[i].used = false;
    }
    os_unfair_lock_unlock(&znfmRegionLock);
}

// First view of a redirected shared memory file. Later mirrors are not counted twice.
static void ZNFMTrackShmView(void *address, size_t length, int fd, const struct stat *info) {
    os_unfair_lock_lock(&znfmRegionLock);
    bool redirected = false, viewed = false;
    for (int i = 0; i < ZNFM_REGIONS; i++) {
        if (!znfmRegions[i].used || znfmRegions[i].device != info->st_dev || znfmRegions[i].inode != info->st_ino) continue;
        if (znfmRegions[i].address) viewed = true; else redirected = true;
    }
    if (redirected && !viewed) ZNFMAddRegionLocked((uintptr_t)address, length, fcntl(fd, F_DUPFD_CLOEXEC, 0), false);
    os_unfair_lock_unlock(&znfmRegionLock);
}

// Used by the HUD in TweakLoader through dlsym. Returns the mode.
// disk: storage blocks allocated to the backing files. reserved: bytes mapped from them.
// resident: how much of that is in RAM right now.
__attribute__((visibility("default"), used))
int ZNFileMemoryStats(uint64_t *disk, uint64_t *reserved, uint64_t *resident) {
    uint64_t onDisk = 0, mapped = 0, inMemory = 0;
    uintptr_t addresses[ZNFM_REGIONS];
    size_t lengths[ZNFM_REGIONS];
    dev_t devices[ZNFM_REGIONS];
    ino_t inodes[ZNFM_REGIONS];
    int count = 0, files = 0;
    os_unfair_lock_lock(&znfmRegionLock);
    for (int i = 0; i < ZNFM_REGIONS; i++) {
        if (!znfmRegions[i].used) continue;
        bool counted = false;
        for (int j = 0; j < files && !counted; j++)
            counted = devices[j] == znfmRegions[i].device && inodes[j] == znfmRegions[i].inode;
        struct stat info;
        if (!counted && fstat(znfmRegions[i].fd, &info) == 0) {
            devices[files] = info.st_dev; inodes[files] = info.st_ino; files++;
            onDisk += (uint64_t)info.st_blocks * 512u;
        }
        if (znfmRegions[i].address) {
            addresses[count] = znfmRegions[i].address;
            lengths[count] = znfmRegions[i].length;
            mapped += lengths[count++];
        }
    }
    os_unfair_lock_unlock(&znfmRegionLock);
    // Measured outside the lock; a range unmapped meanwhile just fails and is skipped.
    char pages[4096];
    size_t page = (size_t)getpagesize(), chunk = page * sizeof(pages);
    for (int i = 0; i < count; i++) {
        for (size_t offset = 0; offset < lengths[i]; offset += chunk) {
            size_t size = lengths[i] - offset < chunk ? lengths[i] - offset : chunk;
            if (mincore((void *)(addresses[i] + offset), size, pages) != 0) continue;
            for (size_t n = 0; n < (size + page - 1) / page; n++)
                if (pages[n] & MINCORE_INCORE) inMemory += page;
        }
    }
    if (disk) *disk = onDisk;
    if (reserved) *reserved = mapped;
    if (resident) *resident = inMemory;
    return (int)znfmMode;
}

static void *ZNFMMapFile(size_t length, int prot, int flags) {
    const char *tmp = getenv("TMPDIR");
    if (!tmp) return MAP_FAILED;
    struct statvfs disk;
    if (statvfs(tmp, &disk) != 0 ||
        (uint64_t)disk.f_bavail * disk.f_frsize < ZNFMFreeReserveBytes + length) return MAP_FAILED;
    char path[1024];
    int written = snprintf(path, sizeof(path), "%s/zn-fm-%d-%llu", tmp, getpid(),
                           (unsigned long long)atomic_fetch_add(&znfmSerial, 1));
    if (written < 0 || (size_t)written >= sizeof(path)) return MAP_FAILED;
    int fd = open(path, O_CREAT | O_EXCL | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) return MAP_FAILED;
    unlink(path);
    void *result = ftruncate(fd, (off_t)length) == 0
        ? mmap(NULL, length, prot, (flags & ~(MAP_ANON | MAP_PRIVATE)) | MAP_SHARED, fd, 0)
        : MAP_FAILED;
    if (result != MAP_FAILED) ZNFMAddRegion(result, length, fd);
    else close(fd);
    return result;
}

// litehook's global rebind skips the image that holds this function, so mmap() below is the real one.
static void *ZNFMHookedMmap(void *address, size_t length, int prot, int flags, int fd, off_t offset) {
    if (length >= ZNFMMinimumBytes && !(flags & MAP_ANON) && (flags & MAP_SHARED) && fd >= 0) {
        // Tells whether shared mappings come from POSIX shm (charged) or regular files (not charged).
        struct stat info;
        if (fstat(fd, &info) == 0)
            atomic_fetch_add(S_ISREG(info.st_mode) ? &znfmSharedFileBytes : &znfmSharedShmBytes, length);
        void *view = mmap(address, length, prot, flags, fd, offset);
        if (view != MAP_FAILED) {
            if (flags & MAP_FIXED) {
                os_unfair_lock_lock(&znfmRegionLock);
                ZNFMForgetRangeLocked((uintptr_t)view, length);
                os_unfair_lock_unlock(&znfmRegionLock);
            }
            if (S_ISREG(info.st_mode)) ZNFMTrackShmView(view, length, fd, &info);
        }
        return view;
    }
    if (flags & MAP_FIXED) {
        os_unfair_lock_lock(&znfmRegionLock);
        void *fixed = mmap(address, length, prot, flags, fd, offset);
        if (fixed != MAP_FAILED) ZNFMForgetRangeLocked((uintptr_t)fixed, length);
        os_unfair_lock_unlock(&znfmRegionLock);
        return fixed;
    }
    if (length < ZNFMMinimumBytes || !(flags & MAP_ANON)) return mmap(address, length, prot, flags, fd, offset);
    if (prot == PROT_NONE) {
        atomic_fetch_add(&znfmReservationCalls, 1);
        atomic_fetch_add(&znfmReservedBytes, length);
    }
    // Fixed, JIT, executable and reserve-only mappings are never touched.
    if ((flags & (MAP_FIXED | MAP_JIT)) || prot != (PROT_READ | PROT_WRITE))
        return mmap(address, length, prot, flags, fd, offset);
    atomic_fetch_add(&znfmEligibleCalls, 1);
    atomic_fetch_add(&znfmEligibleBytes, length);
    uint64_t largest = atomic_load(&znfmLargest);
    while (length > largest && !atomic_compare_exchange_weak(&znfmLargest, &largest, length)) {}
    if (znfmMode >= ZNFileMemoryReplace) {
        // Cap on live bytes; ZNFMForgetRangeLocked credits them back.
        if (atomic_fetch_add(&znfmReplacedBytes, length) + length <= ZNFMMaximumBytes) {
            void *result = ZNFMMapFile(length, prot, flags);
            if (result != MAP_FAILED) { atomic_fetch_add(&znfmReplacedCalls, 1); return result; }
            atomic_fetch_add(&znfmFailures, 1);
        }
        atomic_fetch_sub(&znfmReplacedBytes, length);
    }
    return mmap(address, length, prot, flags, fd, offset);
}

static bool ZNFMShmPath(const char *name, char *path, size_t size) {
    const char *tmp = getenv("TMPDIR");
    if (!tmp || !name) return false;
    while (*name == '/') name++;
    if (!*name || strchr(name, '/')) return false;
    int written = snprintf(path, size, "%s/zn-shm-%s", tmp, name);
    return written > 0 && (size_t)written < size;
}

// Emulators keep guest RAM in POSIX shared memory, which counts toward the limit.
// In Replace mode the same name opens a regular file instead, so every later view shares it.
static int ZNFMHookedShmOpen(const char *name, int flags, ...) {
    mode_t mode = 0600;
    if (flags & O_CREAT) {
        va_list arguments; va_start(arguments, flags);
        mode = (mode_t)va_arg(arguments, int);
        va_end(arguments);
    }
    atomic_fetch_add(&znfmShmOpens, 1);
    char path[1024];
    struct statvfs disk;
    if (znfmMode >= ZNFileMemoryReplace && ZNFMShmPath(name, path, sizeof(path))) {
        bool exists = access(path, F_OK) == 0;
        bool room = statvfs(getenv("TMPDIR"), &disk) == 0 &&
            (uint64_t)disk.f_bavail * disk.f_frsize >= ZNFMShmMinimumFreeBytes;
        if (exists || ((flags & O_CREAT) && room)) {
            int fd = open(path, flags | O_NOFOLLOW | O_CLOEXEC, 0600);
            if (fd >= 0) { atomic_fetch_add(&znfmShmRedirects, 1); ZNFMTrackShmFile(fd); }
            return fd;
        }
        if (flags & O_CREAT) atomic_fetch_add(&znfmFailures, 1);
    }
    return shm_open(name, flags, mode);
}

static int ZNFMHookedShmUnlink(const char *name) {
    char path[1024];
    if (znfmMode >= ZNFileMemoryReplace && ZNFMShmPath(name, path, sizeof(path))) {
        ZNFMForgetShmFile(path);
        if (unlink(path) == 0) return 0;
    }
    return shm_unlink(name);
}

static int ZNFMHookedMprotect(void *address, size_t length, int prot) {
    int result = mprotect(address, length, prot);
    if (result == 0 && (prot & PROT_WRITE) && length >= 1024u * 1024u)
        atomic_fetch_add(&znfmCommittedBytes, length);
    return result;
}

// Returns a zeroed file mapping within the shared cap, or NULL.
static void *ZNFMMapBounded(size_t length) {
    if (atomic_fetch_add(&znfmReplacedBytes, length) + length <= ZNFMMaximumBytes) {
        void *result = ZNFMMapFile(length, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON);
        if (result != MAP_FAILED) { atomic_fetch_add(&znfmReplacedCalls, 1); return result; }
        atomic_fetch_add(&znfmFailures, 1);
    }
    atomic_fetch_sub(&znfmReplacedBytes, length);
    return NULL;
}

// A registered malloc zone, so free() and realloc() from any image, system ones
// included, find these blocks by asking each zone for the pointer's size.
#define ZNFM_BLOCKS 256
static struct { void *pointer; size_t length; } znfmBlocks[ZNFM_BLOCKS];
static os_unfair_lock znfmBlockLock = OS_UNFAIR_LOCK_INIT;
static _Atomic uint64_t znfmMallocCalls;
static malloc_zone_t znfmZone;
static struct malloc_introspection_t znfmIntrospection;

static size_t ZNFMBlockLength(const void *pointer, bool remove) {
    if (!pointer || ((uintptr_t)pointer & (uintptr_t)(getpagesize() - 1))) return 0;
    size_t length = 0;
    os_unfair_lock_lock(&znfmBlockLock);
    for (int i = 0; i < ZNFM_BLOCKS; i++) {
        if (znfmBlocks[i].pointer != pointer) continue;
        length = znfmBlocks[i].length;
        if (remove) znfmBlocks[i].pointer = NULL;
        break;
    }
    os_unfair_lock_unlock(&znfmBlockLock);
    return length;
}

static void *ZNFMBlockNew(size_t size) {
    if (size < ZNFMMinimumBytes || size > ZNFMMaximumBytes) return NULL;
    size_t page = (size_t)getpagesize(), length = (size + page - 1) & ~(page - 1);
    void *pointer = ZNFMMapBounded(length);
    if (!pointer) return NULL;
    int slot = -1;
    os_unfair_lock_lock(&znfmBlockLock);
    for (int i = 0; i < ZNFM_BLOCKS && slot < 0; i++)
        if (!znfmBlocks[i].pointer) { slot = i; znfmBlocks[i].pointer = pointer; znfmBlocks[i].length = length; }
    os_unfair_lock_unlock(&znfmBlockLock);
    if (slot < 0) { ZNFMHookedMunmap(pointer, length); return NULL; }
    atomic_fetch_add(&znfmMallocCalls, 1);
    return pointer;
}

static void ZNFMBlockFree(void *pointer) {
    size_t length = ZNFMBlockLength(pointer, true);
    if (!length) return;
    ZNFMHookedMunmap(pointer, length);
}

static void *ZNFMHookedMalloc(size_t size) {
    void *pointer = ZNFMBlockNew(size);
    return pointer ? pointer : malloc(size);
}

static void *ZNFMHookedCalloc(size_t count, size_t size) {
    size_t total;
    void *pointer = __builtin_mul_overflow(count, size, &total) ? NULL : ZNFMBlockNew(total);
    return pointer ? pointer : calloc(count, size);
}

static void *ZNFMHookedRealloc(void *old, size_t size) {
    size_t owned = ZNFMBlockLength(old, false);
    if (!owned && size < ZNFMMinimumBytes) return realloc(old, size);
    void *pointer = ZNFMHookedMalloc(size);
    if (!pointer) return NULL;
    if (old) {
        size_t available = owned ? owned : malloc_size(old);
        memcpy(pointer, old, available < size ? available : size);
        if (owned) ZNFMBlockFree(old); else free(old);
    }
    return pointer;
}

static int ZNFMHookedPosixMemalign(void **result, size_t alignment, size_t size) {
    if (alignment >= sizeof(void *) && !(alignment & (alignment - 1)) && alignment <= (size_t)getpagesize()) {
        void *pointer = ZNFMBlockNew(size);
        if (pointer) { *result = pointer; return 0; }
    }
    return posix_memalign(result, alignment, size);
}

static void *(*znfmNew)(size_t);
static void *(*znfmNewArray)(size_t);
static void *ZNFMHookedNew(size_t size) {
    void *pointer = ZNFMBlockNew(size);
    return pointer ? pointer : znfmNew(size);
}
static void *ZNFMHookedNewArray(size_t size) {
    void *pointer = ZNFMBlockNew(size);
    return pointer ? pointer : znfmNewArray(size);
}

static size_t ZNFMZoneSize(malloc_zone_t *zone, const void *p) { return ZNFMBlockLength(p, false); }
static void *ZNFMZoneMalloc(malloc_zone_t *zone, size_t size) { return ZNFMHookedMalloc(size); }
static void *ZNFMZoneCalloc(malloc_zone_t *zone, size_t n, size_t size) { return ZNFMHookedCalloc(n, size); }
static void *ZNFMZoneValloc(malloc_zone_t *zone, size_t size) { return valloc(size); }
static void ZNFMZoneFree(malloc_zone_t *zone, void *p) { ZNFMBlockFree(p); }
static void *ZNFMZoneRealloc(malloc_zone_t *zone, void *p, size_t size) { return ZNFMHookedRealloc(p, size); }
static void ZNFMZoneDestroy(malloc_zone_t *zone) {}
static unsigned ZNFMZoneBatchMalloc(malloc_zone_t *zone, size_t size, void **results, unsigned count) { return 0; }
static void ZNFMZoneBatchFree(malloc_zone_t *zone, void **pointers, unsigned count) {
    for (unsigned i = 0; i < count; i++) ZNFMBlockFree(pointers[i]);
}
static void *ZNFMZoneMemalign(malloc_zone_t *zone, size_t alignment, size_t size) {
    void *result = NULL;
    return ZNFMHookedPosixMemalign(&result, alignment, size) == 0 ? result : NULL;
}
static void ZNFMZoneFreeDefinite(malloc_zone_t *zone, void *p, size_t size) { ZNFMBlockFree(p); }
static kern_return_t ZNFMZoneEnumerate(task_t task, void *context, unsigned mask, vm_address_t address,
                                       memory_reader_t reader, vm_range_recorder_t recorder) { return KERN_SUCCESS; }
static size_t ZNFMZoneGoodSize(malloc_zone_t *zone, size_t size) { return size; }
static boolean_t ZNFMZoneCheck(malloc_zone_t *zone) { return true; }
static void ZNFMZonePrint(malloc_zone_t *zone, boolean_t verbose) {}
static void ZNFMZoneLog(malloc_zone_t *zone, void *address) {}
static void ZNFMZoneLock(malloc_zone_t *zone) { os_unfair_lock_lock(&znfmBlockLock); }
static void ZNFMZoneUnlock(malloc_zone_t *zone) { os_unfair_lock_unlock(&znfmBlockLock); }
static void ZNFMZoneStatistics(malloc_zone_t *zone, malloc_statistics_t *stats) { memset(stats, 0, sizeof(*stats)); }

static void ZNFMRegisterZone(void) {
    znfmIntrospection.enumerator = ZNFMZoneEnumerate;
    znfmIntrospection.good_size = ZNFMZoneGoodSize;
    znfmIntrospection.check = ZNFMZoneCheck;
    znfmIntrospection.print = ZNFMZonePrint;
    znfmIntrospection.log = ZNFMZoneLog;
    znfmIntrospection.force_lock = ZNFMZoneLock;
    znfmIntrospection.force_unlock = ZNFMZoneUnlock;
    znfmIntrospection.statistics = ZNFMZoneStatistics;
    znfmZone.size = ZNFMZoneSize;
    znfmZone.malloc = ZNFMZoneMalloc;
    znfmZone.calloc = ZNFMZoneCalloc;
    znfmZone.valloc = ZNFMZoneValloc;
    znfmZone.free = ZNFMZoneFree;
    znfmZone.realloc = ZNFMZoneRealloc;
    znfmZone.destroy = ZNFMZoneDestroy;
    znfmZone.zone_name = "ZNFileBacked";
    znfmZone.batch_malloc = ZNFMZoneBatchMalloc;
    znfmZone.batch_free = ZNFMZoneBatchFree;
    znfmZone.introspect = &znfmIntrospection;
    znfmZone.version = 6;
    znfmZone.memalign = ZNFMZoneMemalign;
    znfmZone.free_definite_size = ZNFMZoneFreeDefinite;
    malloc_zone_register(&znfmZone);
}

static kern_return_t ZNFMHookedVMAllocate(vm_map_t task, vm_address_t *address, vm_size_t size, int flags) {
    uint64_t previous = atomic_load(&znfmLargestVMAllocate);
    while (size > previous && !atomic_compare_exchange_weak(&znfmLargestVMAllocate, &previous, size)) {}
    // vm_deallocate() releases a file mapping the same way as anonymous memory.
    if (znfmMode == ZNFileMemoryReplaceAll && task == mach_task_self() && (flags & VM_FLAGS_ANYWHERE) &&
        size >= ZNFMMinimumBytes && size <= ZNFMMaximumBytes) {
        void *pointer = ZNFMMapBounded(size);
        if (pointer) { *address = (vm_address_t)pointer; return KERN_SUCCESS; }
    }
    kern_return_t result = vm_allocate(task, address, size, flags);
    if (result == KERN_SUCCESS && size >= ZNFMMinimumBytes) atomic_fetch_add(&znfmVMAllocateBytes, size);
    return result;
}

static void *ZNFMReplacementFor(const char *symbol) {
    if (!symbol) return NULL;
    if (!strcmp(symbol, "mmap")) return (void *)ZNFMHookedMmap;
    if (!strcmp(symbol, "mprotect")) return (void *)ZNFMHookedMprotect;
    if (!strcmp(symbol, "shm_open")) return (void *)ZNFMHookedShmOpen;
    if (!strcmp(symbol, "shm_unlink")) return (void *)ZNFMHookedShmUnlink;
    if (!strcmp(symbol, "vm_allocate")) return (void *)ZNFMHookedVMAllocate;
    if (!strcmp(symbol, "munmap")) return (void *)ZNFMHookedMunmap;
    if (!strcmp(symbol, "vm_deallocate")) return (void *)ZNFMHookedVMDeallocate;
    if (znfmMode == ZNFileMemoryReplaceAll) {
        if (!strcmp(symbol, "malloc")) return (void *)ZNFMHookedMalloc;
        if (!strcmp(symbol, "calloc")) return (void *)ZNFMHookedCalloc;
        if (!strcmp(symbol, "realloc")) return (void *)ZNFMHookedRealloc;
        if (!strcmp(symbol, "posix_memalign")) return (void *)ZNFMHookedPosixMemalign;
    }
    return NULL;
}

// Runtimes such as .NET look these up by name instead of linking them.
static void *ZNFMHookedDlsym(void *handle, const char *symbol) {
    void *replacement = ZNFMReplacementFor(symbol);
    if (replacement && hook_dlsym(handle, symbol)) return replacement;
    // Tail call keeps the real caller, which RTLD_NEXT and RTLD_SELF depend on.
    __attribute__((musttail)) return hook_dlsym(handle, symbol);
}

// Files left by a launch that was killed before it unlinked them.
static void ZNFMRemoveStaleFiles(void) {
    const char *tmp = getenv("TMPDIR");
    DIR *directory = tmp ? opendir(tmp) : NULL;
    if (!directory) return;
    struct dirent *entry;
    while ((entry = readdir(directory))) {
        if (strncmp(entry->d_name, "zn-shm-", 7) && strncmp(entry->d_name, "zn-fm-", 6)) continue;
        char path[1024];
        if (snprintf(path, sizeof(path), "%s/%s", tmp, entry->d_name) < (int)sizeof(path)) unlink(path);
    }
    closedir(directory);
}

// Only code shipped with the app is rebound; system libraries keep the real mmap.
static bool ZNFMShouldRebind(const struct mach_header_64 *header) {
    Dl_info info;
    if (!dladdr(header, &info) || !info.dli_fname) return false;
    return strncmp(info.dli_fname, "/System/", 8) != 0 && strncmp(info.dli_fname, "/usr/", 5) != 0;
}

static void ZNFMWriteReport(NSURL *url, NSString *guest) {
    task_vm_info_data_t vm = {0};
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    BOOL measured = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &count) == KERN_SUCCESS;
    NSDictionary *report = @{
        @"testName": @"ZN File-backed Memory", @"guest": guest, @"mode": @(znfmMode),
        @"timestamp": @(NSDate.date.timeIntervalSince1970), @"pid": @(getpid()),
        @"footprintBytes": @(measured ? vm.phys_footprint : 0),
        @"availableBytes": @(os_proc_available_memory()),
        @"internalBytes": @(measured ? vm.internal : 0),
        @"compressedBytes": @(measured ? vm.compressed : 0),
        @"externalFileBytes": @(measured ? vm.external : 0),
        @"graphicsBytes": @(measured && count >= TASK_VM_INFO_COUNT ? vm.ledger_tag_graphics_footprint : 0),
        @"reservedBytes": @(atomic_load(&znfmReservedBytes)),
        @"committedBytes": @(atomic_load(&znfmCommittedBytes)),
        @"shmOpens": @(atomic_load(&znfmShmOpens)),
        @"shmRedirects": @(atomic_load(&znfmShmRedirects)),
        @"sharedShmMappedBytes": @(atomic_load(&znfmSharedShmBytes)),
        @"sharedFileMappedBytes": @(atomic_load(&znfmSharedFileBytes)),
        @"mallocRedirects": @(atomic_load(&znfmMallocCalls)),
        @"largestVMAllocateBytes": @(atomic_load(&znfmLargestVMAllocate)),
        @"vmAllocateBytes": @(atomic_load(&znfmVMAllocateBytes)),
        @"nxNativeGuestFile": @(znfmMode == ZNFileMemoryNxNative),
        @"eligibleCalls": @(atomic_load(&znfmEligibleCalls)),
        @"eligibleBytes": @(atomic_load(&znfmEligibleBytes)),
        @"largestEligibleBytes": @(atomic_load(&znfmLargest)),
        @"reserveOnlyCalls": @(atomic_load(&znfmReservationCalls)),
        @"replacedCalls": @(atomic_load(&znfmReplacedCalls)),
        @"replacedBytes": @(atomic_load(&znfmReplacedBytes)),
        @"failures": @(atomic_load(&znfmFailures)),
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:nil];
    [data writeToURL:url options:NSDataWritingAtomic error:nil];
}

// NxNative has its own file-backed memory. MeloNX allocates its guest RAM in ways only
// Replace all reaches; every other app gets the lower-risk Replace.
static ZNFileMemoryMode ZNFileMemoryAutomaticMode(NSString *guest) {
    if ([guest hasPrefix:@"org.nxnative."]) return ZNFileMemoryNxNative;
    if ([guest rangeOfString:@"melonx" options:NSCaseInsensitiveSearch].location != NSNotFound) return ZNFileMemoryReplaceAll;
    return ZNFileMemoryReplace;
}

// Call once, before the guest executable is loaded.
static void ZNFileBackedMemoryStart(NSInteger mode, NSString *appGroupPath, NSString *guest) {
    if (mode <= ZNFileMemoryOff || mode > ZNFileMemoryReplaceAll) return;
    znfmMode = (ZNFileMemoryMode)mode;
    if (znfmMode == ZNFileMemoryNxNative) {
        setenv("DM_GUEST_FILE", "1", 1);
    } else {
        ZNFMRemoveStaleFiles();
        void *originals[] = {(void *)mmap, (void *)mprotect, (void *)shm_open, (void *)shm_unlink, (void *)vm_allocate,
                             (void *)munmap, (void *)vm_deallocate};
        void *replacements[] = {(void *)ZNFMHookedMmap, (void *)ZNFMHookedMprotect, (void *)ZNFMHookedShmOpen,
                                (void *)ZNFMHookedShmUnlink, (void *)ZNFMHookedVMAllocate,
                                (void *)ZNFMHookedMunmap, (void *)ZNFMHookedVMDeallocate};
        for (int i = 0; i < 7; i++)
            litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, originals[i], replacements[i], ZNFMShouldRebind);
        if (znfmMode == ZNFileMemoryReplaceAll) {
            ZNFMRegisterZone();
            void *mallocs[] = {(void *)malloc, (void *)calloc, (void *)realloc, (void *)posix_memalign};
            void *hooks[] = {(void *)ZNFMHookedMalloc, (void *)ZNFMHookedCalloc,
                             (void *)ZNFMHookedRealloc, (void *)ZNFMHookedPosixMemalign};
            for (int i = 0; i < 4; i++)
                litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, mallocs[i], hooks[i], ZNFMShouldRebind);
            // Looked up at runtime so this binary does not need to link libc++.
            znfmNew = (void *(*)(size_t))dlsym(RTLD_DEFAULT, "_Znwm");
            znfmNewArray = (void *(*)(size_t))dlsym(RTLD_DEFAULT, "_Znam");
            if (znfmNew) litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, (void *)znfmNew, (void *)ZNFMHookedNew, ZNFMShouldRebind);
            if (znfmNewArray) litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, (void *)znfmNewArray, (void *)ZNFMHookedNewArray, ZNFMShouldRebind);
        }
        // DyldHooksInit already pointed dlsym imports at hook_dlsym.
        litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, (void *)hook_dlsym, (void *)ZNFMHookedDlsym, ZNFMShouldRebind);
    }
    if (!appGroupPath.length) return;
    NSString *directory = [appGroupPath stringByAppendingPathComponent:@"Library/StrataDiagnostics"];
    [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *url = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:@"file-memory.json"]];
    NSString *name = [guest copy] ?: @"Unknown";
    static dispatch_source_t timer;
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
    dispatch_source_set_timer(timer, DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC, NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{ ZNFMWriteReport(url, name); });
    dispatch_resume(timer);
}
