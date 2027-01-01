# Zn's Library — Bypass RAM Limit source audit

Audit date: 2026-12-28
Target: `Zarn17521/Zn-s-Library-` branch `codex/universal-ram-donor-codemagic`
Reference: `Zarn17521/LiveContainer` branch `bypass-mem-poc`

## Result

**Source integration status: NOT INTEGRATED / NOT VERIFIED.** The target contains a donor shared-memory transport and diagnostic telemetry, but the inspected source does not show the LiveContainer BypassRAMLimit payload wired into Zn's launch path or a production allocator using the donor region.

No Codemagic build was started.

## Evidence in the LiveContainer POC

- `LiveContainer/LCBootstrap.m` checks `LCEnableBypassRAMLimit` and calls `dlopen("@rpath/BypassRAMLimit.framework/BypassRAMLimit", ...)` (around line 366).
- `BypassRAMLimit/BypassRAMLimit.m` reserves regions using `vm_allocate()`, passes them to `xpc_shmem_create()`, and maps them using `xpc_shmem_map()`.
- `LiveProcess/LiveProcess.entitlements` requests `com.apple.developer.kernel.increased-memory-limit`.
- The POC transport is not copied into Zn: the existing Zn App Group file-backed `mmap(MAP_SHARED)` path is the selected transport. The POC's `vm_allocate()` input does not meet the documented `xpc_shmem_create()` mmap/MAP_SHARED input contract.

## Evidence in Zn's target branch

- `LiveProcess/StrataGuestMemory.h/.m` defines `ZNDonorGuestHeapDidAttach`, allocator-hook readiness, and allocation/free telemetry.
- In the inspected source, those functions are instrumentation contracts; no production allocator call site was found. The telemetry implementation itself does not allocate from the donor region.
- `LiveProcess/StrataRAMDonorTest.m` performs file-backed `mmap(MAP_SHARED)` read/write and lifecycle tests. The `allocator-smoke-test` purpose label does not make it a production allocator integration.
- `LiveProcess/main.m` imports the donor bootstrap/probe interfaces, but the inspected entry-point matches did not show the BypassRAMLimit payload loader or calls to the Guest Heap telemetry hooks.
- `LiveContainerSwiftUI/Views/Settings/LCSettingsView.swift` contains the normal settings and memory status rows; no BypassRAMLimit user toggle was found in the inspected settings view.

## Required work before claiming Bypass integration

1. Keep the feature opt-in and OFF by default.
2. Reuse Zn's existing Donor Manager and App Group file-backed `MAP_SHARED` region. Do not add a second independent quota/ownership manager or copy the POC's `vm_allocate() + xpc_shmem_create()` transport.
3. Select a concrete supported NxNative allocator boundary and implement a donor-backed pool/arena there. Do not globally replace malloc or claim compatibility with arbitrary third-party IPAs.
4. Validate region identity, size, alignment, bounds, ownership, allocation/free, concurrency, and shutdown/unmap lifecycle.
5. Call `ZNDonorGuestHeapDidAttach` only after the allocator has installed the donor arena and completed a write/read check through that arena. Enable allocator telemetry only after real allocator hooks are connected.
6. Audit final signed Host and LiveProcess entitlements plus provisioning-profile authorization. A source entitlement or unsigned IPA is not proof.
7. Separately test physical residency, memory pressure, repeated workloads, and Jetsam behavior on device.

## Acceptance criteria

- Bypass toggle defaults OFF; unsupported runtimes keep the normal launch path.
- Runtime report identifies Host PID, Guest PID, Guest bundle ID, process generation, OS version, physical memory, and timestamp.
- `guestHeapBackingAttached=true` and `guestHeapBackingBytes>0` only after real allocator attachment and in-arena read/write verification.
- Allocation/free event counts and live/peak byte accounting come from actual allocator hooks, with no invalid frees or out-of-range allocations.
- Signed entitlement and provisioning profile are verified on the installed app.
- Physical residency and Jetsam survival are reported as separate outcomes, never inferred from process footprint or mapping acknowledgement.

## Build gate

Codemagic build: **NOT RUN**. Do not start a build without the user's separate explicit build approval.
