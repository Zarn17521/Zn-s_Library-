# Zn's Library

**An iOS game and app library built on the LiveContainer / Strata project lineage.**

[Source implementation branch](https://github.com/Zarn17521/Zn-s-Library-/tree/codex/universal-ram-donor-codemagic) · [Issues](https://github.com/Zarn17521/Zn-s_Library-/issues)

## မြန်မာဘာသာ

**Zn's Library** သည် iPhone ပေါ်တွင် ထည့်သွင်းထားသော App နှင့် Game များကို စုစည်းစီမံရန် ရည်ရွယ်ထားသည့် community project ဖြစ်သည်။ LiveContainer နှင့် Strata project များ၏ codebase နှင့် upstream component များကို အခြေခံထားသော modified fork ဖြစ်ပြီး မူရင်းရေးသားသူများ၏ copyright နှင့် သက်ဆိုင်ရာ license များကို ဆက်လက်လေးစားထားသည်။

### လက်ရှိ Source Branch တွင် ဖော်ပြထားသော လုပ်ဆောင်ချက်များ

- Switchboard ပုံစံ Game Library နှင့် App Management
- Pearl Light နှင့် AMOLED Dark NxNative controller skins
- Classic, Wide နှင့် Full Screen display presets
- Per-app orientation setting
- ရှိပြီးသား JIT၊ memory capability နှင့် multitasking support
- iOS signing profile၊ entitlement နှင့် system limitation များအပေါ် မူတည်သော runtime လုပ်ဆောင်ချက်များ

**သတိပြုရန် —** JIT၊ memory capability၊ RAM donor၊ physical memory residency နှင့် Jetsam survival တို့ကို iOS device အားလုံးတွင် အောင်မြင်ကြောင်း အာမခံမထားပါ။ RAM Donor ၏ source/build အဆင့်အောင်မြင်မှုကို real guest-heap allocation သို့မဟုတ် physical RAM အသုံးပြုမှုအတည်ပြုချက်အဖြစ် မယူဆရပါ။ Device ပေါ်တွင် သက်ဆိုင်ရာ runtime evidence မရမချင်း ထိုအချက်များကို **NOT VERIFIED** အဖြစ်သာ သတ်မှတ်ရမည်။

### Build နှင့် Install

Source code နှင့် workflow များကို [universal-ram-donor-codemagic branch](https://github.com/Zarn17521/Zn-s-Library-/tree/codex/universal-ram-donor-codemagic) တွင် ကြည့်ရှုနိုင်သည်။ Build လုပ်ခြင်း၊ signing လုပ်ခြင်းနှင့် install လုပ်ခြင်းတို့သည် Xcode/Codemagic configuration၊ Apple signing identity၊ provisioning profile၊ entitlements နှင့် device/iOS version များအပေါ် မူတည်သည်။

Unsigned IPA သည် signing မလုပ်ဘဲ iPhone တွင် တိုက်ရိုက် install လုပ်နိုင်သည်ဟု မဆိုလိုပါ။ Install မလုပ်မီ အရေးကြီးသော app data ကို backup လုပ်ထားပါ။

### Project ရည်ရွယ်ချက်

မြန်မာ sideloading community အပါအဝင် အသုံးပြုသူများအတွက် အခမဲ့အသုံးပြုနိုင်သော community project အဖြစ် တိုးတက်စေရန် ရည်ရွယ်သည်။ Donation သို့မဟုတ် paid access များကို ဤ repository က မကြေညာထားပါ။

## English

**Zn's Library** is an iOS app and game library project intended to organize and manage apps running through its LiveContainer / Strata-based architecture. It is an independent modified fork; upstream authorship, copyright notices, and applicable component licenses remain acknowledged.

### Features documented by the source branch

- Switchboard-style game library and app management
- Pearl Light and AMOLED Dark NxNative controller skins
- Classic, Wide, and Full Screen display presets
- Per-app orientation settings
- Existing JIT, memory-capability, and multitasking support

Availability depends on iOS version, device behavior, signing profile, entitlements, and the individual app. These feature descriptions are not a guarantee that every app or device supports every capability.

### Experimental memory features and verification

RAM Donor and memory-related work must be evaluated using on-device runtime evidence. A successful source build, CI job, virtual mapping, or mapped region alone does **not** prove that a guest heap is backed by donor memory, that pages are physically resident, or that the process survives memory pressure. Until the required device-side evidence is available, those results must be described as **NOT VERIFIED**.

### Build and installation

The implementation and build configuration are maintained in the [universal-ram-donor-codemagic branch](https://github.com/Zarn17521/Zn-s-Library-/tree/codex/universal-ram-donor-codemagic). Building and installing depend on the relevant toolchain, signing identity, provisioning profile, entitlements, and target iOS device. An unsigned IPA is not directly installable without a compatible signing and installation process. Back up app data before updating.

## Project lineage and acknowledgements

- [Strata](https://github.com/huzaifahshahid71-ops/Strata)
- [LiveContainer](https://github.com/LiveContainer/LiveContainer)
- [SideStore](https://github.com/SideStore/SideStore)
- [StikJIT](https://github.com/StikDebug/StikJIT)
- [LiveExec32](https://github.com/LiveContainer/LiveExec32)
- [MetalFG](https://github.com/dnullptr/MetalFG)
- [ryC0](https://github.com/Sami-Wali/ryC0)
- [ZSign](https://github.com/zhlynn/zsign)

See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for licensing and attribution information.

## Legal and trademark notice

Zn's Library is an independent community project. It is not affiliated with, endorsed by, or an official product of Apple, Nintendo, Sony, Valve, SideStore, or the upstream projects listed above. Product names and trademarks belong to their respective owners. The Zn branding does not transfer ownership of upstream code, artwork, or trademarks.

---

*Maintained by [Zarn17521](https://github.com/Zarn17521).*
