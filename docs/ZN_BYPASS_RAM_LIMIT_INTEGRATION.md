# Zn's Library — Bypass RAM Limit integration audit

Status: Phase 1 architecture correction and integration plan. This work does not claim that iOS memory limits are bypassed.

## Repositories reviewed

- Upstream experiment: `Zarn17521/LiveContainer`, branch `bypass-mem-poc`, HEAD `3d4c313d75a2da0e38f4cf1a47f97b047ea88e46`.
- Zn target: `Zarn17521/Zn-s-Library-`, branch `codex/universal-ram-donor-codemagic`.
- This document is an integration correction; it does not import the upstream framework or change the runtime behavior by itself.

## Upstream POC findings

1. The upstream project builds a separate `BypassRAMLimit.framework` and loads its payload from LiveContainer.
2. The payload reserves 16 MiB Mach VM regions, with a 64 MiB aggregate experiment cap (also bounded by a fraction of reported physical memory).
3. It passes those regions to `xpc_shmem_create`, then maps them with `xpc_shmem_map` in the LiveProcess completion path.
4. The mapped pointer is not installed into a production guest allocator. The POC does not demonstrate allocator allocations/frees, physical residency under workload, or jetsam survival.
5. The POC does not provide a complete allocator-owned release lifecycle.

### Critical transport correction

Apple's documented `xpc_shmem_create` contract expects a region created using `mmap()` with `MAP_SHARED`; the POC's `vm_allocate()` input does not satisfy that documented input contract. A successful-looking local mapping in a test is not a reason to rely on this mismatch.

The POC's `xpc_shmem_map` result must also be unmapped with `munmap()`. Any implementation that uses this API must pair every successful map with an exact-size unmap and must not release the backing object while the Guest still owns the mapping.

**Decision:** do not copy the upstream `xpc_shmem_create/xpc_shmem_map` transport into Zn and do not add the upstream `BypassRAMLimit.framework` as a second memory authority. Zn already has a native App Group file-backed `mmap(MAP_SHARED)` Donor path. Reuse that path and implement the missing guest allocator adapter at the real runtime boundary.

## Existing Zn implementation verified in source

### Host / Donor Manager

- `MultitaskSupport/ZNDonorManager.m` creates unique region files under the verified App Group container, opens them with `O_CREAT | O_EXCL | O_NOFOLLOW`, sizes them with `ftruncate()`, and maps them with `mmap(PROT_READ | PROT_WRITE, MAP_SHARED)`.
- Region records bind the region to session token, scene owner, connection owner, Guest bundle ID, Guest PID, process generation, size, purpose, and lifecycle state.
- `allocateLocalRegionForSession` checks the negotiated capacity, minimum/preferred size, alignment, purpose, and active-region accounting.
- `confirmLocalRegionMappedForSession` accepts only the exact session/region/scene/connection owner and exact mapped size.
- `releaseLocalRegionForSession` requires Guest unmap confirmation and a lifecycle transition that permits release. A disconnected Guest is quarantined rather than treated as proof that its mapping disappeared.
- `MultitaskSupport/AppSceneViewController.m` exposes the scene-scoped Guest Bridge methods and delegates region ownership to `ZNDonorManager`.

### Guest / telemetry

- `LiveProcess/StrataGuestMemory.h/.m` defines `ZNDonorGuestHeapDidAttach`, allocator-hook readiness, allocation/free event recording, and telemetry publication.
- Those functions are instrumentation contracts, not an allocator implementation. Source presence alone does not prove that an allocator calls them.
- The current Host status path distinguishes a Guest map acknowledgement from verified allocator use. A MAP acknowledgement must remain `MAP_ACK_ONLY_UNVERIFIED`; it must never be reported as a heap attachment.
- `LiveProcess/main.m` supports a custom payload entry point, but that generic loading facility is not proof that a compatible allocator adapter is present for every IPA.

### Current architecture conclusion

The current branch already contains the correct file-backed shared-region transport and Donor Manager ownership layer. The missing part is not another shared-memory framework: it is a Guest-side adapter that obtains the approved region descriptor, safely opens/maps it, and integrates it into a specific allocator with correct allocation, free, concurrency, and shutdown semantics.

This is not universal injection into arbitrary third-party IPAs. Each runtime must expose a compatible allocator integration point or include a compatible adapter. Existing game IPAs remain unchanged unless the selected runtime technically requires an embedded Guest-side adapter; disclose that requirement before changing any IPA.

## Required implementation sequence

### Phase 1 — preserve and harden the existing bridge

1. Keep the current App Group `MAP_SHARED` region transport; do not introduce `vm_allocate` + `xpc_shmem_create`.
2. Keep the Donor Manager as the sole quota and ownership authority.
3. Validate Guest identity, PID, bundle ID, process generation, session token, region ID, exact file size, alignment, and App Group path before mapping.
4. On Guest mapping failure, release only after proving no Guest mapping was installed. On Guest disconnect without unmap proof, quarantine the region.
5. Pair each successful Guest `mmap` with exact-size `munmap`; send release acknowledgement only after unmap succeeds.

### Phase 2 — real allocator adapter (first runtime only)

1. Choose one supported runtime allocator boundary first; do not claim all Games/Emu/Ports/IPAs are supported by a generic hook.
2. Implement a separate donor-backed pool/arena owned by that allocator. Do not replace the ordinary heap base, alias mapping, guest file backing, GPU allocations, or unrelated malloc calls.
3. The allocator must return pointers only from its donor arena for requests explicitly routed to that pool. It must track allocation size, alignment, ownership, free, and outstanding allocations.
4. Call `ZNDonorGuestHeapDidAttach` only after the allocator has installed the donor arena and completed a write/read validation through the actual arena.
5. Call `ZNDonorGuestHeapSetAllocatorHooksReady(YES)` only after real allocator allocation/free hooks are connected. Record only actual events from those hooks.
6. On shutdown, stop new allocations, drain/free outstanding objects, unmap the arena, and only then acknowledge release. If draining or unmap cannot be proven, quarantine rather than force-release.
7. Keep the feature opt-in and OFF by default. Unsupported runtimes must follow the normal launch path unchanged.

### Phase 3 — tests and evidence

Required negative and lifecycle tests:

- entitlement/App Group access missing;
- invalid or stale session token / process generation;
- wrong Guest PID, bundle ID, scene owner, or connection owner;
- quota exhausted, overflow, invalid alignment, short/oversized file;
- symlink/path substitution and duplicate region ID;
- map failure and read/write mismatch;
- interrupted XPC and Guest crash before unmap acknowledgement;
- duplicate release and stale release acknowledgement;
- memory pressure while allocations are live;
- repeated launch/map/allocate/free/unmap/exit cycles;
- allocator exhaustion and fragmentation without corrupting the ordinary heap.

Required proof before claiming usable donor heap:

- exact Host PID and Guest PID, Guest bundle ID, process generation, timestamp, OS version, and physical-memory metadata;
- `guestHeapBackingAttached=true`;
- `guestHeapBackingBytes>0`;
- `guestHeapBackingEvidence=GUEST_HEAP_WRITE_READ_VERIFIED`;
- nonzero actual allocator allocation and free events, with consistent live/peak accounting;
- no out-of-range allocation or invalid free events;
- repeated in-runtime workload and pressure tests.

A write/read test demonstrates that the mapped pages can be accessed; it does not by itself guarantee permanent physical residency or survival under iOS jetsam. Report those as separate device-test outcomes.

## Apple Increased Memory entitlement

The upstream fork also requests Apple's Increased Memory Limit entitlement on its LiveProcess target. This is a separate signing capability from shared-memory transport and allocator integration. It is not unlimited RAM and is not a kernel/Jetsam bypass.

Zn's capability UI and target entitlements must be audited independently. A source entitlement or unsigned archive is not proof that the installed app received the entitlement. Inspect the final signed host and LiveProcess entitlements and provisioning profile on the actual installation route before claiming it is active.

## Increased Debugging Memory Limit source integration

The experimental Settings action already requests Apple's `INCREASED_MEMORY_LIMIT_DEBUGGING` capability for the explicitly selected Host and LiveProcess App IDs. The source signing requests now also include:

- `com.apple.developer.kernel.increased-debugging-memory-limit = true` in the Host `entitlements.xml`.
- The same entitlement in `LiveProcess/LiveProcess.entitlements`.
- A source-audit assertion requiring the key in both targets.

This is a development/internal-testing capability, not a general-purpose or permanent RAM bypass. Apple documents it for development, ad hoc, and internal TestFlight distribution; remove it before preparing an App Store release candidate. A source request does not prove Apple authorized it: both App IDs' refreshed provisioning profiles and the final signed Host/LiveProcess binaries must carry the entitlement. Keep normal memory-headroom checks and fallback behavior.

## Current status

- Upstream POC source reviewed: YES.
- Upstream `vm_allocate` / `xpc_shmem_create` contract mismatch identified: YES.
- Zn App Group file-backed `MAP_SHARED` transport exists: YES.
- Zn Donor Manager session/quota/owner checks exist: YES.
- Guest Bridge map/release acknowledgement path exists: YES.
- Guest heap telemetry API exists: YES.
- Production allocator adapter actually attached to donor region: NOT VERIFIED.
- Actual allocator allocation/free hooks wired: NOT VERIFIED.
- Physical residency under workload: NOT VERIFIED.
- Jetsam survival: NOT VERIFIED.
- Host and LiveProcess source request for Increased Debugging Memory Limit: ADDED; source audit assertion: ADDED.
- Final signed Host/LiveProcess debugging entitlement and provisioning-profile authorization: NOT VERIFIED.
- Final installed Increased Memory entitlement: NOT VERIFIED.
- Codemagic build: NOT RUN.

Do not start a Codemagic build without the user's explicit build approval.

## Update: opt-in transport port (2026-12-28)

At the owner's request the `bypass-mem-poc` transport is now ported, superseding the earlier "do not copy" decision above:

- `LiveContainer/LCBootstrap.m`: helper payload and host-side mapping; regions use `mmap(MAP_ANON | MAP_SHARED)` instead of `vm_allocate`, capped at 64 MiB.
- `LiveProcess/main.m`: handles the `znBypassRAMBytes` request before any guest or donor setup.
- Settings > Memory & Signing: toggle (default OFF), size, last result.
- Normal and JIT launches only, not Multitask.

No guest allocator uses the mappings, so no extra guest RAM or Jetsam headroom is claimed. Xcode compile and device behaviour: NOT VERIFIED.
