#import <Foundation/Foundation.h>

// Writes Library/StrataDiagnostics/donor-shmem-probe.json in the App Group.
// Guest-only: dirties a file-backed MAP_SHARED region in 256 MiB steps up to 1 GiB.
void ZNRunDonorFileStress(NSString *appGroupID);
void ZNRunDonorShmemProbe(NSXPCListenerEndpoint *endpoint, NSString *appGroupID);
