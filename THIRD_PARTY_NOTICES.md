# Third-Party Notices

This file records the upstream projects and license information identified in the `codex/universal-ram-donor-codemagic` source branch. It is an attribution and license index, not a statement that every upstream project is owned by Zn's Library.

## Main project lineage

- **Strata** — https://github.com/huzaifahshahid71-ops/Strata. Zn's Library is an independent modified fork in the Strata lineage. Preserve the original authorship and copyright notices.
- **LiveContainer** — https://github.com/LiveContainer/LiveContainer. The source branch identifies the retained base as **GNU Affero General Public License v3.0 (AGPL-3.0)** and records source base revision `bdc07ed9d0fce19f79db78a4a1015d67d4312597`.
- **SideStore** — https://github.com/SideStore/SideStore. The source branch describes the bundled SideStore executable/extensions as retained upstream components. SideStore's own license and notices apply to those components; do not imply that SideStore branding or trademarks are transferred to Zn's Library.

## Identified components and licenses

| Component | Upstream / provenance | License or notice |
|---|---|---|
| StikJIT | https://github.com/StikDebug/StikJIT · pinned revision `32287268fa5824f9edce4cb359f5833ce0cf7b00` | MPL-2.0; retain its license and notices |
| LiveExec32 | https://github.com/LiveContainer/LiveExec32 · pinned revision `c94c040018bab39aaceee71786c5b452f3e9f5b6` | Apache-2.0 |
| MetalFG | https://github.com/dnullptr/MetalFG · pinned revision `c6e5f49cb4eb1a466eca1c66e3bf200ebbdab9e9` | MIT |
| ryC0 | https://github.com/Sami-Wali/ryC0 | GNU AGPL-3.0; source branch identifies adapted app-switcher layout/gesture model |
| ZSign | https://github.com/zhlynn/zsign | MIT |
| fishhook, litehook, OpenSSL | Retained Git submodules in the source branch | Each component's own license applies |
| idevice | https://github.com/jkcoxson/idevice; distributed via pinned StikJIT upstream | Retain upstream license and dependency notices |
| CydiaSubstrate framework | Included in source branch under Resources/Frameworks | Refer to the framework's included LICENSE |
| StosSign | https://github.com/stossy11/StosSign · revision `f8075577623707bd7899a884f31f2c4674af18d4` | Source branch says no standalone upstream license was present at that revision. It records a project-specific redistribution permission statement from the Strata maintainer dated 2026-10-29; this is not a blanket upstream license or a new permission to other projects. Verify permission before separate redistribution. |

## Artwork and trademarks

The source branch identifies the Zn mark as custom fork branding and Zelda-inspired artwork as fan branding. Apple Music artwork, where present, remains the property of Apple Inc. Nintendo, Apple, Sony, Valve, SideStore, and other names/logos remain the property of their respective owners. No endorsement or affiliation is claimed.

## License scope

The root [LICENSE](LICENSE) is the GNU Affero General Public License version 3.0, as carried by the inspected source branch. It must not be interpreted as replacing a separate license that applies to a bundled dependency, framework, artwork, or other third-party asset. Review the relevant upstream license and source-tree notices before copying or redistributing any such component.

The source branch contains additional component-specific license files and dependency notices alongside the implementation. This documentation repository does not reproduce all source files or vendor license texts; consult the [source branch](https://github.com/Zarn17521/Zn-s-Library-/tree/codex/universal-ram-donor-codemagic) for those files.
