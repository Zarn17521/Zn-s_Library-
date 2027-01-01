# Zn’s Library

<p align="center">
  <strong>Universal iOS App & Game Library</strong><br>
  <em>မြန်မာ Community အတွက် ဖန်တီးထားသော အခမဲ့၊ open-source project</em>
</p>

<p align="center">
  <a href="https://github.com/Zarn17521/Zn-s_Library-">GitHub Repository</a> ·
  <a href="https://github.com/Zarn17521/Zn-s_Library-/actions">Builds & CI</a> ·
  <a href="THIRD_PARTY_NOTICES.md">Third-party Notices</a> ·
  <a href="LICENSE">License</a>
</p>

**App version:** 1.0.0  
**Platform:** iOS / iPadOS  
**Project maintainer:** [Zarn17521](https://github.com/Zarn17521)

---

## 🇲🇲 မြန်မာဘာသာ

### Zn’s Library ဆိုတာဘာလဲ?

**Zn’s Library** ဟာ iPhone နဲ့ iPad ပေါ်မှာ ကိုယ်ပိုင် IPA App နဲ့ Game တွေကို စုစည်း၊ စီမံခန့်ခွဲပြီး အသုံးပြုနိုင်ဖို့ ဖန်တီးထားတဲ့ community-focused project တစ်ခုဖြစ်ပါတယ်။

LiveContainer ကို အခြေခံထားပြီး Strata project မှ ဆက်လက်ပြုပြင်ဖန်တီးထားတဲ့ independent fork ဖြစ်ပါတယ်။ ရည်ရွယ်ချက်က မြန်မာ iOS sideloading community အတွက် အခမဲ့အသုံးပြုနိုင်တဲ့ App/Game Library တစ်ခု တည်ဆောက်ပေးဖို့ ဖြစ်ပါတယ်။

### အဓိကလုပ်ဆောင်ချက်များ

- **App & Game Library** — ထည့်သွင်းထားတဲ့ IPA App/Game များကို Library ထဲမှာ စုစည်းစီမံနိုင်ခြင်း။
- **Guest App Runtime** — LiveContainer အခြေခံ runtime မှတစ်ဆင့် ထောက်ပံ့နိုင်တဲ့ App များကို သီးခြား guest environment အဖြစ် ဖွင့်နိုင်ခြင်း။
- **JIT Support** — သက်ဆိုင်ရာ pairing, Developer Mode, signing နှင့် device configuration လိုအပ်ချက်များ ပြည့်မီပါက JIT အသုံးပြုနိုင်ခြင်း။
- **Multitasking / App Switcher** — ထောက်ပံ့ထားတဲ့ guest များအကြား ပြောင်းလဲအသုံးပြုနိုင်ခြင်း။ Guest တစ်ခုချင်းစီရဲ့ lifecycle နဲ့ compatibility ကွာခြားနိုင်ပါတယ်။
- **Memory Telemetry** — Process footprint, available memory, memory entitlement နဲ့ အခြား diagnostic အချက်အလက်များကို စောင့်ကြည့်နိုင်ခြင်း။
- **Per-App Controls** — ထောက်ပံ့ထားတဲ့ App များအတွက် orientation နှင့် launch option များကို စီမံနိုင်ခြင်း။
- **Controller Support** — သင့်တော်တဲ့ Game Controller များနှင့် controller navigation ကို အသုံးပြုနိုင်ခြင်း။
- **Optional Guest HUD** — ဖွင့်ထားတဲ့အခါ guest process ရဲ့ memory ဆိုင်ရာ အချက်အလက်များကို ပြသနိုင်ခြင်း။

လုပ်ဆောင်ချက်အားလုံးဟာ iOS version၊ device၊ signing entitlement၊ guest App နဲ့ runtime compatibility အပေါ် မူတည်ပါတယ်။

### Universal RAM Donor — Development Status

Zn’s Library မှာ Universal RAM Donor architecture ကို စမ်းသပ်ဖွံ့ဖြိုးနေပါတယ်။ ရည်ရွယ်ထားတဲ့ architecture က—

1. **SideStore / Donor Provider** — Donor memory region ပေးနိုင်မယ့် provider အပိုင်း။
2. **Zn’s Library / Donor Manager** — App တစ်ခုချင်းစီအတွက် quota, ownership, accounting နဲ့ memory pressure ကို စီမံမယ့်အပိုင်း။
3. **Per-App Allocator** — Guest App တစ်ခုချင်းစီအတွက် သီးခြား memory arena နဲ့ runtime adapter interface။
4. **Telemetry & Verification** — Host/Guest process identity, heap usage, memory residency နဲ့ lifecycle အခြေအနေများကို သက်သေပြနိုင်ဖို့ ရည်ရွယ်ထားတဲ့ စစ်ဆေးမှုများ။

**အရေးကြီးသော ကန့်သတ်ချက်:** Shared-memory mapping သို့မဟုတ် virtual memory mapping အောင်မြင်တာတစ်ခုတည်းနဲ့ Guest App က အဲဒီ memory ကို heap အဖြစ် တကယ်အသုံးပြုနေတယ်၊ physical RAM ထဲမှာ resident ဖြစ်နေတယ်လို့ မသတ်မှတ်နိုင်ပါ။ လက်ရှိအခြေအနေမှာ real guest-heap backing, physical residency နဲ့ Jetsam survival ကို device ပေါ်မှာ အပြည့်အဝ အတည်ပြုထားတဲ့ feature အဖြစ် မကြေညာသေးပါ။ Donor ကို experimental / not verified အဖြစ်သာ သတ်မှတ်ပါ။

### Build & Install

- Source code ကို repository မှ ရယူနိုင်ပါတယ်။
- Repository ရဲ့ .github/workflows/build.yml workflow ကို အသုံးပြုပြီး CI build နဲ့ package validation လုပ်နိုင်ပါတယ်။
- Build ထွက်လာတဲ့ IPA ဟာ unsigned ဖြစ်နိုင်ပါတယ်။ ကိုယ့် Apple Developer signing setup သို့မဟုတ် အသုံးပြုမယ့် sideloading tool နဲ့ ကိုက်ညီအောင် sign လုပ်ပြီးမှ install လုပ်ပါ။
- JIT, increased-memory entitlement နဲ့ အခြား capability များဟာ Apple signing profile နဲ့ iOS က ခွင့်ပြုထားမှုအပေါ် မူတည်ပါတယ်။
- Update မလုပ်ခင် guest App data ကို backup လုပ်ထားပါ။

### လက်ရှိကန့်သတ်ချက်များ

- IPA အားလုံးဟာ runtime, JIT သို့မဟုတ် multitasking နဲ့ အပြည့်အဝ ကိုက်ညီမယ်လို့ အာမမခံနိုင်ပါ။
- JIT အသုံးပြုမှုအတွက် pairing record, Developer Mode, LocalDevVPN သို့မဟုတ် သက်ဆိုင်ရာ setup လိုအပ်နိုင်ပါတယ်။
- Game Mode ကို iOS က ထိန်းချုပ်တာဖြစ်ပြီး App က အခြေအနေတိုင်းမှာ အတင်းဖွင့်ပေးနိုင်တာ မဟုတ်ပါ။
- Memory entitlement တောင်းဆိုမှုဟာ Apple က ခွင့်ပြုမယ်လို့ အာမခံချက်မဟုတ်ပါ။
- Universal RAM Donor ရဲ့ real heap allocation, physical memory residency နဲ့ Jetsam survival ကို သီးခြား device testing ဖြင့် အတည်ပြုရန် လိုအပ်နေပါသေးတယ်။

### ပါဝင်ကူညီရန်

Bug report, compatibility result နဲ့ အကြံပြုချက်များကို GitHub Issues မှာ တင်ပြနိုင်ပါတယ်။ စမ်းသပ်မှုရလဒ်တင်ပြတဲ့အခါ device/iOS version၊ guest App၊ လုပ်ဆောင်ခဲ့တဲ့အဆင့်များနဲ့ diagnostic log များကို ကိုယ်ရေးကိုယ်တာအချက်အလက် မပါဝင်စေဘဲ ထည့်ပေးပါ။

---

## 🇬🇧 English

### What is Zn’s Library?

**Zn’s Library** is an iOS/iPadOS app and game library project for organizing and running compatible IPA packages through a LiveContainer-based guest runtime.

It is an independently maintained fork derived from Strata and built on the LiveContainer project. Its goal is to provide a free, community-focused tool for the Myanmar iOS sideloading community.

### Key Capabilities

- **App & Game Library** — Organize and manage installed IPA apps and games.
- **Guest Runtime** — Run compatible apps through the LiveContainer-based guest environment.
- **JIT Support** — Use JIT when the required pairing, Developer Mode, signing and device configuration are available.
- **Multitasking / App Switcher** — Switch between supported guest apps, subject to runtime and lifecycle constraints.
- **Memory Telemetry** — Inspect process footprint, available memory, entitlement state and diagnostic data.
- **Per-App Controls** — Configure supported app-specific orientation and launch options.
- **Controller Support** — Controller navigation for compatible devices and games.
- **Optional Guest HUD** — Display guest-process memory diagnostics when enabled.

Availability depends on the iOS version, device, signing entitlements and guest-app compatibility.

### Universal RAM Donor — Development Status

Universal RAM Donor is an experimental development effort. The intended design separates the donor provider, the Zn’s Library manager, per-app allocation and runtime verification.

A successful shared-memory or virtual-memory mapping does **not** prove that a guest heap is backed by that region or that the pages are physically resident. Real guest-heap backing, physical residency and Jetsam survival have not yet been fully verified on-device. These capabilities are therefore **not advertised as production-ready or verified**.

### Build & Install

- Get the source from this repository.
- Use the repository's .github/workflows/build.yml workflow for CI builds and package validation.
- Build artifacts may be unsigned. Sign the IPA with a compatible signing setup before installation.
- JIT and increased-memory capabilities depend on Apple's signing profiles and iOS restrictions.
- Back up guest-app data before updating.

### Known Limitations

- Compatibility varies between IPA packages; not every app supports JIT or multitasking.
- JIT may require a pairing record, Developer Mode, LocalDevVPN or other device-specific setup.
- Game Mode is controlled by iOS and cannot be forced in every guest configuration.
- Requesting a memory entitlement does not guarantee that Apple grants it.
- Universal RAM Donor still requires on-device proof of real guest-heap allocation, physical residency and Jetsam survival.

### Contributing

Please use GitHub Issues to report bugs, compatibility findings and suggestions. Include relevant device/iOS details and diagnostic logs, but remove personal or sensitive information first.

---

## Credits & Licensing

Zn’s Library is an independent community fork. It is not an official LiveContainer, Strata, SideStore, Apple or Nintendo product, and it is not endorsed by those projects or companies.

Original authorship, copyright notices and component-specific license obligations remain in force. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for upstream attribution, dependency details and license information.
