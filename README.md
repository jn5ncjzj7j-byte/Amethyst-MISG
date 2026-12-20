<div align="center">
  <img src="Natives/Assets.xcassets/AppIcon-Light.appiconset/1024x1024.png" alt="MISG LAUNCHER app icon" width="120" style="border-radius: 24px;">
</div>
<h1 align="center">MISG LAUNCHER</h1>
<p align="center"><sub>MISG LAUNCHER is an unofficial Minecraft: Java Edition launcher for iOS and iPadOS.</sub></p>
<div align="center">
  <img alt="Build Status" src="https://github.com/jn5ncjzj7j-byte/Amethyst-MISG/actions/workflows/development.yml/badge.svg?branch=nexa%2Fmigrate-launcher-redesign-fixes">
  <img alt="Downloads" src="https://img.shields.io/github/downloads/jn5ncjzj7j-byte/Amethyst-MISG/total?label=Downloads&style=flat">
  <img alt="Release" src="https://img.shields.io/github/v/release/jn5ncjzj7j-byte/Amethyst-MISG?style=flat">
  <img alt="License" src="https://img.shields.io/github/license/jn5ncjzj7j-byte/Amethyst-MISG?style=flat">
</div>

<details>
<summary>🛠️ Recent fixes — December 10, 2026</summary>

- **Launcher download-state crash:** Fixed the recursive `gameVersionDownloadInProgress` setter. The supplied crash report showed 5,787 recursive calls to `-[LauncherNavigationController setGameVersionDownloadInProgress:]`; the setter now writes directly to its backing instance variable. Source commit: `13195216a00ca13a97bb4f92f921d2f542ac5cc1`.
- **Manual Java runtime installation UI:** Fixed the manual runtime-install flow so it creates and presents the Java requirement progress screen. Source commit: `aff53adc56e5a12ea5303adea22c730e1184955a`.
- **Minecraft 26.4 FreeType startup crash:** The LWJGL 3.4.3 fat-JAR build was explicitly excluding `lwjgl-freetype`, which removed `org.lwjgl.util.freetype.FreeType` from the runtime classpath. The exclusion is removed so the FreeType classes are packaged with the 3.4.3 runtime. Source commit: `3d4cf3533383bd69cbbc63318fb6479c0bcedfc2`. A fresh IPA and iPad retest are required.
- **LWJGL 3.4.3 SDL compatibility:** Removed an obsolete single-struct validation call from `SDLVideo.java`; LWJGL 3.4.3 exposes array validation with a different signature. Source commit: `cb217c5c6752d4d82cfa0987d0b0cf63aa6564ab`. A fresh CI build is required to confirm this compiler fix and expose any subsequent errors.
- **LWJGL 3.4.3 native ABI matching:** The development workflow now takes VMA and NanoVG JNI libraries from the matching 3.4.3 runtime archive instead of copying 3.4.1 binaries into the 3.4.3 folder. The runtime builder now compiles and checks the 3.4.3 VMA/NanoVG JNI exports. CI compilation and iPad gameplay verification are pending.
- These are source-code fixes. A new IPA still needs to be built and tested on the iPad; neither fix should be described as device-verified until that test succeeds.

### Forge and NeoForge version loading
Forge and NeoForge version lists are cached locally after a successful metadata load. On later opens, the cached list appears immediately while the launcher checks for updates in the background. NeoForge's current metadata list is displayed before its older compatibility metadata is fetched; older entries are merged in when available.

<details>
<summary>🧰 Source-level reliability fixes — December 20, 2026</summary>

- **Resolution recommendation:** Removed automatic application of the device-recommended render percentage during preference migration. The Resolution setting can still display the recommended value, but the user's saved resolution is not silently changed. Commit: `aa44246`.
- **Fabric and Quilt metadata requests:** Added generation checks so stale asynchronous metadata responses cannot overwrite the currently selected loader/version state. Commit: `4f072e3d`.
- **Forge snapshot sorting:** Restored numeric-aware descending sorting for snapshot versions while keeping release versions ahead of snapshots. Commit: `865c5220`.
- **JVM argument allocation:** Replaced the fixed-size argument buffer with guarded dynamic allocation and null termination. Commit: `8835900`.
- **Modpack file imports and extraction:** Added coordinated document access, safer failed-copy cleanup, archive path checks, and extraction limits for entry count and expanded file sizes. Commits include `75b3f21`, `80089ed`, `68c9016`, `83524f1`, and `9b9d2f8`.
- **Modpack download/install transactions:** Added unique temporary downloads, SHA verification before replacement, collision-safe destination names, staging directories, and a completion barrier that is also enforced at finalization. Fixed Modrinth progress rows so each displayed file maps to one progress task. The progress screen's Cancel action now cancels active session tasks and removes staging data without showing a false error; completed downloads are not cancelled. Commits include `7b2e2b1`, `dcc36d1`, `d396273`, `8f797d3`, `e919bb8`, `2897543`, `55bf1c7`, `9a440cf`, `eb220b3`, `40ebe0a`, `8ca52b5`, and `025b9d8`.
- **Original archive preservation:** User-selected modpack archives are retained; only downloaded temporary package files are cleaned up after processing. Commit: `0ceaafc6`.
- **Release artifact naming:** Updated release workflow paths to match the package names produced by the Makefile. Commit: `194c503d`.

These are source-level changes. They remain **awaiting verification** until the current CI build, IPA artifact checks, and relevant physical-device tests succeed. They do not establish that every modpack loader or renderer works.

</details>

</details>
<details>
<summary>📦 Split resource architecture</summary>

MISG is moving toward a two-repository layout:

- **App source:** this repository contains the iOS launcher, native Java integration, runtime manager, Minecraft version/profile management, and game launch code.
- **Downloadable resources:** [MISG-Resources](https://github.com/jn5ncjzj7j-byte/MISG-Resources) hosts the versioned catalog at [manifest.json](https://raw.githubusercontent.com/jn5ncjzj7j-byte/MISG-Resources/main/manifest.json), including metadata and SHA-256 checksums for compatible runtime packages.

Java 8, Java 17, Java 21, and Java 25 are downloaded through the MISG-Resources catalog instead of being bundled in the app. At launcher startup and whenever the app becomes active, MISG checks the catalog and automatically downloads missing or incomplete runtime packages without requiring a manual install action. During a runtime download, the version/profile selector is replaced by a download status label and progress bar. The Play button stays grey and disabled until the selected profile's required Java version is installed; it becomes active only when a compatible runtime is ready. Concurrent requests for the same runtime share one download. The manager verifies each archive's declared size and SHA-256 before extraction, then validates Java version, Darwin, and ARM64 metadata. The profile editor lists Java choices numerically, with the default option first. A newly installed runtime is selected for its Java major version only when the user has not already chosen one. Java 8, Java 17, Java 21, and Java 25 are pre-release test candidates; physical iPad installation and Minecraft launch testing are still required.

This split allows catalog metadata and package links to change without rebuilding the app. Native launcher changes still require a new app build. Downloading a package does not make an arbitrary desktop Java distribution compatible with iOS; each package must be validated for the target iOS execution and signing environment.

</details>
## Project Progress — MISG Development

> **Estimated project completion: 66% · Estimated remaining work: 34%**
>
> **Progress reviewed: December 20, 2026. The 66% estimate is retained provisionally; the full audit and current verification are not complete.** This is a weighted engineering estimate for the currently documented MISG development scope, not an official release-readiness score. Recent source fixes improve reliability, but they do not automatically increase the overall percentage: the launcher still needs a new IPA build and physical iPad regression testing. Features that compile or are committed but have not been verified on-device are not counted as fully complete.

<details>
<summary>📊 Progress by system</summary>

| System | Estimated completion | Remaining | Current state |
|---|---:|---:|---|
| MISG interface and navigation | 90% | 10% | Main redesign implemented; final layout and accessibility checks remain |
| Versions, profiles, and accounts | 85% | 15% | Search, profile-specific settings, account handling; broader regression testing remains |
| Java runtime and Minecraft launching | 78% | 22% | Runtime catalog and installer flow have received fixes, including manual installer presentation; post-fix IPA and device verification remain |
| Renderer integration and frame pacing | 60% | 40% | OpenGL/Vulkan paths and VSync controls; renderer-specific stability and integration remain |
| Mods, resource packs, and shaders | 75% | 25% | Browsing, installed-content management, and import paths exist; device validation remains |
| Modpack browser and installation | 60% | 40% | Modrinth/CurseForge flows and archive handling added; loader automation and testing remain |
| Touch, keyboard, mouse, and controller input | 80% | 20% | Custom controls and input features restored; outstanding input bugs remain |
| File import and low-memory handling | 65% | 35% | Coordinated background copy implemented; low-memory device testing remains |
| Compatibility and stability | 48% | 52% | Recursive download-state crash fix committed; renderer, Vulkan, shader, and input issues plus regression testing remain |
| MetalFX Frame Generation | 10% | 90% | Runtime capability probe only; no generated frames yet |
| CI, device testing, and release readiness | 35% | 65% | Repeated build fixes and some device checks; clean build and full regression pass remain |
| Documentation and project tracking | 70% | 30% | README sections are now collapsible and recent fixes are documented; progress and release details still need ongoing updates |

The weighted estimate uses the work areas above as the current project scope. It is a planning aid, not a claim that 66% of every source file or every possible feature is complete.

</details>

<details>
<summary>✅ Completed and implemented</summary>

#### MISG interface
- Rebuilt the launcher Home dashboard with the MISG dark cosmic visual style and opaque, flat surfaces instead of Liquid Glass.
- Reorganized primary navigation into Home, Versions, and Settings.
- Added the Minecraft banner, selected profile information, Java/runtime/renderer/RAM status, Play action, and Mods/Resource Packs/Shaders/News cards.
- Added the account/profile switcher in the main content header and sidebar footer shortcuts for GitHub, Discord, and Changelog.
- Added responsive iPad split-layout handling, sidebar sizing, and content-width adaptation.
- Added searchable profile/version selection and MISG-styled version cards.
- Added profile-specific Java version, renderer, and memory settings through the Home shortcut.
- Replaced system action sheets with a searchable MISG selection panel and improved contrast/readability.

#### Accounts, profiles, and launching
- Restored account duplicate detection using Minecraft profile identifiers and safe account-file renaming when usernames change.
- Added validation of the selected profile before launching.
- Restored renderer preference validation and fallback handling before launch.
- Restored runtime classpath merging for Fabric, Quilt, Forge, and derived profiles.
- Added the missing Minecraft `text2speech` runtime dependency to the launch classpath.
- Restored the Java runtime management and profile editing paths.

#### Renderer and performance controls
- Restored OpenGL and Vulkan renderer paths and Vulkan driver environment setup.
- Added/retained renderer options for MobileGL, MoltenVK, and the Misg Rendered/Kosmic Krisp choice in settings.
- Added VSync and frame-rate settings, including OpenGL swap-interval handling and Vulkan-side presentation configuration.
- Confirmed the FPS counter works on-device with both Vulkan and OpenGL.
- Restored conservative A14-and-older Zink threading defaults, while keeping the preference user-overridable.
- Documented that iOS/Metal presentation synchronization cannot be disabled through the unavailable macOS-only `CAMetalLayer.displaySyncEnabled` property.

#### Mods, resource packs, shaders, and modpacks
- Improved the modpack browser with a visible local **Import** action for `.mrpack` and `.zip` archives, an explicit Modrinth/CurseForge selector, and higher-contrast multiline result text. CurseForge still requires an API key in Settings; CI and device verification are pending.
- Restored Modrinth mod browsing, filters, downloads, and installed-mod handling.
- Fixed first-open profile filter initialization and made optional installed-version inspection failures non-fatal.
- Fixed a Modrinth version-details crash caused by an invalid mutable-array index and added handling for missing optional file metadata.
- Restored Installed views for resource packs and shaders, including listing, search, refresh, and removal for the selected profile.
- Added local `.jar` mod import and `.zip` resource-pack/shader-pack import.
- Added Modrinth and CurseForge provider switching for modpacks.
- Added CurseForge modpack version lookup and archive download routing.
- Added local `.mrpack` and CurseForge `.zip` modpack archive import.
- Added manifest processing, required-file downloads, override extraction, profile creation, and download-progress handling.
- Added archive path validation to prevent unsafe ZIP extraction paths.
- Moved modpack archive parsing and CurseForge lookups off the main thread.
- Added sanitization for imported instance folder names and corrected profile directory mapping.

#### Touch and external input
- Restored custom-control editing, long-press actions, duplicate/delete controls, and control layout handling.
- Restored FPS and scroll-control button identifiers and FPS text formatting.
- Restored reverse-scroll configuration and two-finger scroll delta handling.
- Restored external mouse handling and virtual cursor behavior.
- Restored cursor styling, color/image options, outline rendering, and outline corner-roundness preference.
- Restored keyboard, controller, and gyroscope input integration paths.

#### File handling and low-memory improvements
- Changed local content importing to use security-scoped document-provider URLs without an additional picker-managed copy.
- Added coordinated file access for provider-backed documents.
- Moved file copying to a utility background queue and processes selected files one at a time inside autorelease pools.
- Added import progress/button-state handling, installed-content refresh, and partial-failure reporting.
- This approach is intended to reduce peak memory use and UI blocking; it has not yet been confirmed by a dedicated low-memory iPad test.

#### Build and source corrections
- Fixed the missing custom-control editor property declaration.
- Restored launcher font import state, font registration, and refreshing of existing launcher views; linked CoreText.
- Fixed the Vulkan bridge's iOS SDK compile errors and removed the unavailable macOS-only Metal layer property.
- Fixed the EGL bridge's missing launcher-preference declaration.
- Corrected modpack provider declarations, abstract provider method implementations, and document-picker type handling.
- Fixed Minecraft options mutability/string handling, a missing `loadFromPath:` implementation, JNI clipboard pointer types, and several UIKit API availability issues.
- Added the MetalFX runtime capability probe and linked Metal/MetalFX frameworks.

</details>

<details>
<summary>🚧 In progress / partially complete</summary>

- **Build verification:** Recent compiler errors have been addressed in source, but each correction needs a clean CI build. A successful compile does not replace an install-and-launch test.
- **Preferred Java selection:** The runtime manager presents aligned, fixed-width Java selection buttons. Minecraft compatibility groups are ordered as 1.16.5 and older, 1.17 and newer, 26.1 and newer, then Execute .jar. Profile Java choices remain in ascending supported-major order (default, 8, 17, 21, 25). The picker captures the selected runtime version directly so list changes cannot redirect a selection.
- **Modpack completion:** Modrinth and CurseForge archive flows have substantial implementation, but Forge/NeoForge loader automation and full installation testing are not complete.
- **Local importing:** Background, coordinated, security-scoped copying is implemented; large-file and low-memory tests on the target iPad remain.
- **Renderer integration:** Renderer choices and launch setup exist, but the Misg Rendered option must not be treated as a completed, independently implemented renderer unless its actual rendering backend is present and validated.
- **Frame Generation:** Only MetalFX runtime capability detection and logging are implemented. No interpolated frames are currently generated or presented.
- **Compatibility:** Newer Minecraft/LWJGL combinations, renderer-specific behavior, and device-specific input need more coverage.
- **Release preparation:** A clean build, IPA artifact verification, install test, and end-to-end regression pass are still required.

</details>

<details>
<summary>🐛 Known issues and remaining work</summary>

| Area | Remaining issue or work |
|---|---|
| Minecraft 26.3+ / LWJGL | Newer LWJGL 3.4.3 support has source/build-workflow integration, but runtime-manifest coverage and real-device compatibility across Minecraft versions still need verification |
| MobileGlues + Sodium | Some combinations can freeze the displayed frame after entering a world while audio continues |
| Vulkan | Chunk-loading crash/lag has been reported (exit code 8); root cause and fix are not confirmed |
| Shader settings | A previous shader-settings crash was reported with exit code 6; needs a reproducible test and diagnosis |
| Misg Rendered | A renderer selection exists, but a complete dedicated renderer implementation must not be claimed until the actual backend is integrated and tested |
| Frame Generation | No frame interpolation pipeline, renderer texture handoff, motion/depth input, generated-frame presentation, or x2–x4 mode |
| External mouse | Pointer movement can occasionally stop responding |
| External keyboard | Left Shift can remain logically pressed after leaving inventory/chest interactions |
| Low-memory imports | Must be tested with large files and memory pressure on the iPad 10th generation |
| Font import | OTF import and font registration need further device verification |
| Light mode | Import button contrast/appearance needs verification and correction |
| CurseForge | API-key configuration and provider requests need end-to-end verification; earlier API access failures mean this must not be assumed to work for every key/account |
| Forge / NeoForge modpacks | Automated loader installation and complete launch verification remain unfinished |
| Modpack management | Installed modpack listing, update/removal, and profile lifecycle need end-to-end review |
| iPadOS versions | UIKit availability and layout behavior need testing across supported iOS/iPadOS versions |
| Release | No release should be considered ready until CI succeeds, an IPA artifact is present, and the IPA launches on a physical device |

</details>

<details>
<summary>⚡ MetalFX Frame Generation details</summary>

**Estimated completion: 10% · Remaining: 90%**

Implemented:
- Linked Metal and MetalFX frameworks in the native target.
- Added `FrameGenerationSupport.h/.m`.
- Added an iOS 18+ runtime check using `MTLFXFrameInterpolatorDescriptor supportsDevice:`.
- Added startup logging for the Metal device name and runtime support result.

Not implemented:
- Capturing or sharing Minecraft renderer output with MetalFX.
- Supplying compatible color, motion, and depth inputs.
- Creating and configuring interpolation resources for the actual render dimensions and formats.
- Synchronizing Vulkan/MoltenVK or OpenGL work with Metal without costly CPU readbacks.
- Presenting generated frames in the game display path.
- Frame pacing, latency handling, resize handling, and fallback behavior.
- User-facing settings and x2, x3, or x4 modes.
- Real-device quality, FPS, latency, memory, and thermal testing.

The A14 GPU family information makes this worth testing, but the runtime capability result on the iPad is authoritative. The capability probe alone does not increase Minecraft FPS.

</details>

<details>
<summary>🧪 CI and device verification</summary>

- A fresh workflow for the latest branch revision is required; no build result is claimed by this documentation update.
- A CI success only confirms the configured build workflow. It does not prove Minecraft launches, a renderer works, or Frame Generation functions.
- Device testing should record the complete `latestlog.txt`, Minecraft version, loader/mod list, selected renderer, and the exact action that caused a failure.

</details>

<details>
<summary>🎯 Definition of done / release checklist</summary>

The project should not be marked release-ready until all of these are true:

1. The development workflow completes successfully on the current branch.
2. The workflow produces a downloadable IPA artifact and the artifact is verified.
3. The IPA installs and opens on the iPad 10th generation.
4. Microsoft sign-in, profile selection, Java runtime selection, and Minecraft launch are tested.
5. Vanilla and supported Fabric/Forge/NeoForge paths are tested separately.
6. Mod, resource-pack, shader-pack, and modpack import/install flows are tested, including large files and low-memory conditions.
7. OpenGL, Vulkan, VSync, FPS reporting, touch controls, external keyboard, and external mouse are regression-tested.
8. Known crashes and freezes are either fixed or clearly documented with reproducible conditions.
9. README and Changelog match the actual state of the code and tested build.

</details>

### Latest device-log milestone — December 8, 2026

- A user-supplied Minecraft 26.3 test log records a successful Fabric 0.20.1 session with 113 mods and entry into a single-player world on the iPad 10th generation (Apple A14, Java 25, MoltenVK/Vulkan).
- This confirms that at least this specific configuration can reach and enter a world. It does not establish that all mods, Forge/NeoForge, or every renderer configuration works.
- The same test showed Vulkan reporting FIFO as the only supported surface presentation mode. VSync ON selected FIFO and `vkQueuePresentKHR` returned success; true unsynchronized VSync OFF remains unavailable/unconfirmed on this device.
- The user reports that the VSync control still does not behave as expected. Further device testing is required before calling VSync fixed.
- Remaining reported issues: Modrinth dependency resolution/download failures, occasionally slow Forge loading, and intermittent touch-joystick freezing/rough movement.
- Renderer identification logging now uses the `[MISG RENDERER]` prefix for the selected backend. The log should distinguish backend selection from successful initialization.
- Branding work in this revision changes the displayed app name to **MISG LAUNCHER**. The bundle identifier and internal executable name are intentionally unchanged to preserve installation identity.

### Input and installer work — December 8, 2026

- Reworked the touch joystick to track one active touch rather than dropping movement when additional fingers are present.
- Added coalesced-touch sampling, per-joystick direction state, correct eight-way/cardinal direction mapping, and touch-cancellation recovery to prevent stuck movement.
- These joystick changes are source-level work only and still require an iPad build and gameplay test.
- Modrinth dependency resolution and download failures remain under investigation. The current resolver performs provider/API lookups and filters dependency versions against the selected Minecraft version and loader; a reproducible failure log is still needed before changing its resolution rules safely.
- Forge/NeoForge metadata loading remains under investigation. The current implementation loads metadata asynchronously, but real-device timing and request/parse logs are needed to isolate the slow cases.

## Recent fixes and improvements

<details>
<summary>🛠️ View recent fixes and improvements</summary>

- **MISG preference UI:** Replaced system option action sheets with a searchable selection panel, applied an opaque dark theme with readable text, and aligned displayed option names with their saved values.
- **Frame pacing:** Added a VSync preference for OpenGL swap intervals and the Vulkan Metal presentation layer. The frame-rate option is now available on 60 Hz devices; actual refresh remains limited by the device display.
- **FPS reporting:** The FPS counter has been confirmed working on-device with both Vulkan and OpenGL.
The following fixes and improvements have been made in this repository:

- **Minecraft 26.3+ skin profiles:** Updated skin-profile networking so 26.3 and newer versions bypass the Cosmetica DNS injector. Older Minecraft versions keep the existing Cosmetica behavior.
- **Fabric and mod-loader libraries:** Fixed inherited library replacement and merging so Fabric, Quilt, Forge, and derived profiles retain the required loader dependencies when the Minecraft runtime classpath is assembled.
- **Minecraft startup audio dependency:** Added Mojang's missing `text2speech` library to the runtime classpath to prevent the related missing-class startup failure.
- **Modrinth mod installation:** Fixed first-open profile filter initialization and allowed mod downloads to continue when optional installed-version inspection fails.
- **Modpack support:** Added Modrinth/CurseForge provider switching in the modpack browser, CurseForge modpack version lookup and downloads, and a Files picker for local `.mrpack` and CurseForge `.zip` archives. Archive extraction now rejects unsafe paths and CurseForge manifest JARs are placed in the instance `mods` folder. CurseForge browsing/import requires the API key configured in Settings. Forge/NeoForge loader automation and device testing remain outstanding.
- **Modrinth version details:** Fixed an out-of-range mutable-array write that could crash when loading a project's available versions; missing optional file metadata is now handled safely.
- **Installed mods and update checks:** Avoided unnecessary remote version lookups for unrelated local JAR files and made update checks manual instead of running automatically when opening the installed-mods page.
- **Local content importing:** Added an import action for local `.jar` mods and `.zip` resource packs and shader packs, targeting the selected profile's content folders. This change is awaiting build and on-device verification.
- **Installed content management:** Restored the Installed tab for resource packs and shaders, including installed-file listing, search, refresh, and removal for the selected profile.
- **Advanced touch controls:** Restored long-press editing, control duplication and deletion, FPS display formatting, reverse-scroll configuration, and the FPS/scroll-control button entries.
- **Launcher and renderer settings:** Restored custom launcher-font import/reset, MobileGL and MoltenVK tuning options, and the cursor outline-roundness setting.
- **NeoForge compatibility:** Restored legacy 1.20.1 installer handling and metadata fallback while retaining Minecraft 26+ version parsing. Build verification is pending.
- **A14 Zink stability:** Restored the conservative default that disables Mesa GL threading on A14 and older devices unless the user explicitly overrides the setting.
- **Account handling:** Restored duplicate-account detection by Minecraft profile ID/XUID and safe account-file renaming when usernames change.
- **Build failure fixes:** Restored the missing `parentEditor` declaration used by the custom-control editor. The next build then exposed missing launcher-font import state and refresh helpers; restored the font registration, application-wide font refresh, and import-state property from the old implementation while preserving the MISG settings screen. A new build is required to verify both fixes. The following linker failure was caused by `CoreText` not being linked; added `-framework CoreText` to the native target.
- **iPad interface and Thai localization:** Improved iPad interface-idiom detection and updated Thai localization.

</details>

## Introduction
MISG LAUNCHER is an unofficial iOS and iPadOS continuation/fork of the Amethyst Minecraft: Java Edition launcher, based on zhuowei's [Boardwalk](https://github.com/zhuowei/Boardwalk) project.
* Supports most versions of Minecraft: Java Edition, from the very first beta to the newest snapshots.
* Supports Forge, Fabric, OptiFine, and Quilt for you to customize the experience with supported mods.
* Includes customizable on-screen controls, keyboard and mouse support, and game controller support.
* Optimized for jailbroken and TrollStore devices to enable better capabilities.
* Microsoft account and demo mode support for logging into Minecraft.
* ...and much more!

This repository contains the code for our iOS and iPadOS port of Amethyst. Looking for [Android?](https://github.com/AngelAuraMC/Amethyst-Android)

## Getting started with Amethyst
The [Amethyst wiki](https://wiki.angelauramc.dev/wiki/getting_started/INSTALL.html#ios) has extensive documentation on how to install, set up, and play! For those who wish to install quickly, here's the basics:

### Requirements
At the minimum, you'll need one of the following devices on **iOS 14.0** and later:
- iPhone 6s and later
- iPad (5th generation) and later
- iPad Air (2nd generation) and later
- iPad mini (4th generation) and later
- iPad Pro (all models)
- iPod touch (7th generation)

However, we recommend one of the following devices on **iOS 14.0** and later:
- iPhone XS and later, excluding iPhone XR and iPhone SE (2nd generation)
- iPad (10th generation) and later
- iPad Air (4th generation) and later
- iPad mini (6th generation) and later
- iPad Pro (all models, except for 9.7-inch)

Recommended devices provide a smoother and more enjoyable gameplay experience compared to other supported devices.
- iOS 17.x and iOS 18.x is supported. However, a computer is required. For more information, please check out [the official wiki](https://wiki.angelauramc.dev/wiki/faq/ios/JIT.html#what-are-the-methods-to-enable-jit)

### Setting up to sideload
Amethyst can be sideloaded in many ways. Our recommended solution is to install [TrollStore](https://github.com/opa334/TrollStore) if your iOS version supports it. Installing with TrollStore allows you to permanently sign the application, automatically enable JIT, and increase memory limits.

If you cannot, [AltStore](https://altstore.io) and [SideStore](https://sidestore.io) are your next best options.
- Signing services that do not use your UDID (and use distribution certificates) are not supported, as Amethyst requires capabilities they do not allow. However, if you do managed to gain access to a Development certificate, due to it having the necessary entitlement (being com.apple.security.get-task-allow) to attach a debugger to the running process (enabling JIT), you may use a Development certificate.
  
- Only install sideloading software and Amethyst from trusted sources. We are not responsible for any harm caused by using unofficial software.
- Jailbreaks also benefit from permenant signing, autoJIT, and increased memory limits. However, we do not recommend them on devices intended for regular use.

### Installing Amethyst
#### Release build (TrollStore)
1. Download an IPA of Amethyst in [Releases](https://github.com/jn5ncjzj7j-byte/Amethyst-MISG/releases).
2. Open the package in TrollStore using the share menu.

#### Release build (AltStore/SideStore trusted source)
These builds will be available soon, stay tuned.

#### Nightly builds
*These builds can contain game-breaking bugs. Use with caution.*
1. Download an IPA build of Amethyst in the [Actions tab](https://github.com/jn5ncjzj7j-byte/Amethyst-MISG/actions).
2. Open the downloaded IPA in your sideloading app to install.

#### Nightly builds (AltStore/SideStore trusted sources)
These builds will be available soon, stay tuned.

### Enabling JIT
Amethyst makes use of **just-in-time compilation**, or JIT, to provide usable speeds for the end user. JIT is not supported on iOS without the application being debugged, so workarounds are required to enable it. You can use this chart to determine the best solution for you and your setup.
| Application         | AltStore | SideStore | StikDebug | TrollStore | Jitterbug          | Jailbroken |
|---------------------|----------|-----------|-----------|------------|--------------------|------------|
| Requires ext-device | Yes      | Yes (#)   | Yes (#)   | No         | If VPN unavailable | No         |
| Requires Wi-Fi      | Yes      | Yes (#)   | Yes (#)   | No         | Yes                | No         |
| Auto enabled        | Yes (*)  | No        | Yes       | Yes        | No                 | Yes        |

(*) AltServer running on the local network is required.
(#) Only the first time.


### Current development build status

The latest branch has new source changes; its next development workflow must complete before this revision can be called build-verified. The latest source includes fixes for the provider declarations, EGL/Vulkan bridge issues, UIKit availability, Minecraft option handling, and file-picker types. Wait for the current workflow result before treating the branch as build-verified.

### Local content import and low-memory handling

The local mod, resource-pack, and shader-pack picker uses security-scoped document URLs and coordinated file access. Selected files are copied directly into the active profile's content folder on a utility queue, one file at a time, rather than being loaded into memory or staged through an extra document-picker copy. This reduces peak memory use for large files and avoids blocking the launcher interface during imports. The change still needs testing on a physical low-memory iPad.

## Known compatibility issues

### VSync behavior

The VSync preference controls OpenGL through the EGL swap interval and Vulkan through the swapchain's supported presentation modes. Vulkan VSync ON selects `VK_PRESENT_MODE_FIFO_KHR`. VSync OFF prefers `VK_PRESENT_MODE_IMMEDIATE_KHR`, then `VK_PRESENT_MODE_MAILBOX_KHR`; if neither is reported by the driver, the shim keeps synchronized presentation and logs the fallback. If a selected mode fails to create a swapchain, the original requested mode is retried.

MoltenVK maps `VK_PRESENT_MODE_IMMEDIATE_KHR` to its Metal-layer display-sync control, so the launcher does not directly access Apple's macOS-only public `CAMetalLayer.displaySyncEnabled` property. The selected and supported modes are recorded in the game log. Physical iPad testing is still required to confirm the actual presentation behavior and whether tearing is visible.

### MobileGlues and Sodium

On some iOS/iPadOS devices, Minecraft may stop updating the displayed frame after entering a world when Sodium is used with the MobileGlues renderer. Game audio may continue even while the picture is frozen.

This issue has been observed across multiple Minecraft versions supported by the current MobileGlues setup. It is still under investigation; it should not be assumed to be a Fabric-only problem or a confirmed fix in any particular Sodium version.

For troubleshooting, compare the same Minecraft version and mod set with Sodium disabled. This helps determine whether the freeze is specific to the Sodium and MobileGlues combination.

## Contributors
Amethyst is amazing, and surprisingly stable, and it wouldn't be this way without the commmunity that helped and contribute to the project! Some notable names:

@crystall1nedev - Project manager, iOS port developer  
@khanhduytran0 - iOS port developer  
@artdeell  
@Mathius-Boulay  
@zhuowei  
@jkcoxson   
@Diatrus 

## Third party components and their licenses
- [Caciocavallo](https://github.com/PojavLauncherTeam/caciocavallo): [GNU GPLv2 License](https://github.com/PojavLauncherTeam/caciocavallo/blob/master/LICENSE).
- [jsr305](https://code.google.com/p/jsr-305): [3-Clause BSD License](http://opensource.org/licenses/BSD-3-Clause).
- [Boardwalk](https://github.com/zhuowei/Boardwalk): [Apache 2.0 License](https://github.com/zhuowei/Boardwalk/blob/master/LICENSE) 
- [GL4ES](https://github.com/ptitSeb/gl4es) by @lunixbochs @ptitSeb: [MIT License](https://github.com/ptitSeb/gl4es/blob/master/LICENSE).
- [Mesa 3D Graphics Library](https://gitlab.freedesktop.org/mesa/mesa): [MIT License](https://docs.mesa3d.org/license.html).
- [MetalANGLE](https://github.com/khanhduytran0/metalangle) by @kakashidinho and ANGLE team: [BSD 2.0 License](https://github.com/kakashidinho/metalangle/blob/master/LICENSE).
- [MoltenVK](https://github.com/KhronosGroup/MoltenVK): [Apache 2.0 License](https://github.com/KhronosGroup/MoltenVK/blob/master/LICENSE).
- [openal-soft](https://github.com/kcat/openal-soft): [LGPLv2 License](https://github.com/kcat/openal-soft/blob/master/COPYING).
- [Azul Zulu JDK](https://www.azul.com/downloads/?package=jdk): [GNU GPLv2 License](https://openjdk.java.net/legal/gplv2+ce.html).
- [LWJGL3](https://github.com/PojavLauncherTeam/lwjgl3): [BSD-3 License](https://github.com/LWJGL/lwjgl3/blob/master/LICENSE.md).
- [LWJGLX](https://github.com/PojavLauncherTeam/lwjglx) (LWJGL2 API compatibility layer for LWJGL3): unknown license.
- [DBNumberedSlider](https://github.com/khanhduytran0/DBNumberedSlider): [Apache 2.0 License](https://github.com/immago/DBNumberedSlider/blob/master/LICENSE)
- [fishhook](https://github.com/khanhduytran0/fishhook): [BSD-3 License](https://github.com/facebook/fishhook/blob/main/LICENSE).
- [shaderc](https://github.com/khanhduytran0/shaderc) (used by Vulkan rendering mods): [Apache 2.0 License](https://github.com/google/shaderc/blob/main/LICENSE).
- [NRFileManager](https://github.com/mozilla-mobile/firefox-ios/tree/b2f89ac40835c5988a1a3eb642982544e00f0f90/ThirdParty/NRFileManager): [MPL-2.0 License](https://www.mozilla.org/en-US/MPL/2.0)
- [AltKit](https://github.com/rileytestut/AltKit)
- [UnzipKit](https://github.com/abbeycode/UnzipKit): [BSD-2 License](https://github.com/abbeycode/UnzipKit/blob/master/LICENSE).
- [DyldDeNeuralyzer](https://github.com/xpn/DyldDeNeuralyzer): bypasses Library Validation for loading external runtime
- Thanks to [MCHeads](https://mc-heads.net) for providing Minecraft avatars.


<details>
<summary>🧪 Persistent GGTU crash diagnostics</summary>

- Added `ggtu_diagnostics.txt` under Amethyst's `AME_HOME` directory.
- Diagnostic events are appended and synchronized to disk immediately, rather than relying only on the live log view.
- Records the Minecraft version, selected renderer, GGTU/ResolutionScaler JAR detection, game directory, and JVM launch request.
- Tracks game-session begin and normal Java exit callbacks. On the next launch, an unfinished previous session is marked as an unexpected termination; this is a clue, not proof of a native crash.
- Added a share/export action to the in-game log viewer for the diagnostic report.
- The current instrumentation does not run inside GGTU's own settings screen and cannot identify the exact Java method or native instruction that crashes. That requires mod-side instrumentation or a usable native crash trace.
- Device testing and confirmation of the exported report are still pending.

</details>


<details>
<summary>🧭 MISG sidebar footer and JIT indicator</summary>

- Shifted the GitHub, Discord-server, and Changelog shortcut group slightly right and down to keep the buttons comfortably visible.
- Replaced the generic Discord chat bubble with a game-controller-style Discord server shortcut icon and clarified its accessibility label as `MISG Discord Server`.
- Added the `26.1 and newer` preferred Java mapping, defaulting to Java 25 and requiring an installed Java 25 runtime when selected.
- The Manage Runtimes screen retains its preferred-version rows followed by separate installed Java runtime sections; iPad visual verification remains pending.


- Rebased the sidebar footer on the actual sidebar view bounds, with responsive centered shortcut buttons so GitHub, Discord, and Changelog remain inside the sidebar.
- Reduced shortcut button width and centered the complete GitHub, Discord, and Changelog group within the sidebar.
- Added a compact `JIT ON` indicator above the three shortcut buttons. It is hidden when JIT is not enabled.
- Refreshes the indicator when the sidebar reappears and after the AltKit JIT-enable callback succeeds.
- Device layout verification remains pending.

</details>


<details>
<summary>📦 Automatic installed-mod refresh after import</summary>

- After one or more `.jar` mods are imported successfully, the launcher automatically selects the **Installed** tab and refreshes its contents for the active profile.
- Failed imports do not force a tab change; the installed list is still refreshed so the view stays current.
- This avoids manually leaving the page and opening Installed to see newly imported mods.
- Device testing remains pending.

</details>


<details>
<summary>🎒 Offhand hotbar gesture toggle</summary>

- Added a separate **Double-tap hotbar to swap offhand** switch under touch/control settings.
- When enabled, double-tapping the currently selected hotbar slot sends Minecraft's offhand swap key (`F`).
- When disabled, double-tapping the hotbar does not trigger the offhand swap.
- Existing installations default this setting to enabled to preserve the previous gesture behavior.
- The existing hotbar gesture setting still controls hotbar touch detection; the new switch independently controls the offhand action.
- Device testing remains pending.

</details>


<details>
<summary>✨ Newly imported mod feedback</summary>

- The local mod document picker supports selecting multiple `.jar` files in one import.
- Successfully imported mods are moved to the top of the Installed list for five seconds.
- Their titles use a gold highlight during that period, then the normal installed-file ordering and label color are restored.
- The temporary highlight is limited to the files imported in that operation.
- Build and physical iPad verification are pending.

</details>


<details>
<summary>📦 Multi-select mod import and recent-import feedback</summary>

- The local Files picker accepts multiple documents; the importer validates file extensions before copying, accepting `.jar` for mods and `.zip` for resource packs and shaders.
- Newly imported mods are temporarily promoted to the top of the Installed list and shown with a gold title for five seconds.
- After five seconds, imported mods return to the normal alphabetical order and standard title color.
- Physical iPad testing and a successful CI build are still pending.

</details>


<details>
<summary>🎮 MISG custom selectors, accounts, and downloader</summary>

- Added a custom searchable Minecraft version browser with Installed, Release, Snapshot, Old Beta, and Old Alpha filters.
- Replaced the profile selector search bar with a MISG-styled search field and retained search across profile names and Minecraft versions.
- Added custom searchable account cards and a MISG Microsoft/local account chooser. Microsoft sign-in continues through Apple's secure authentication session.
- Rebuilt the download progress screen with custom overall and per-file progress cards while keeping the existing download engine.
- Build and device verification remain pending.

</details>


<details>
<summary>Home label and modpack artwork layout</summary>

- The Home navigation title remains visible in both sidebar-visible and sidebar-hidden layouts.
- Modpack thumbnails use a fixed 72 × 72 point aspect-fit frame. Large source artwork is contained rather than determining the row height.
- Modpack results use consistent dark MISG cards with bounded text and fixed-height rows.
- CI and physical iPad verification are pending.

</details>


## Dedicated Java Runtime Download Screen
- Java runtime downloads use a dedicated full-screen requirement page instead of the normal launcher download toolbar.
- The page lists catalog Java versions in descending order, shows the active download and queued runtimes, and displays downloaded MB progress.
- The page closes when the automatic Java runtime queue finishes. The selected Java runtime is saved after a profile's required runtime finishes installing.
- Minecraft versions, modpacks, and other non-Java downloads continue using the normal launcher download UI.
- CI and physical iPad verification are pending.

## Background Game-Version Downloads
- Vanilla, Fabric, Forge, and other Minecraft game-version installs keep the profile selector visible with the selected profile name.
- The game-version download runs in the retained download task, so dismissing the optional progress popover does not cancel the download.
- The Play control indicates **Downloading** while the task is active; tapping it again can reopen the progress details.
- Selecting another profile remains available while the current game-version download continues.
- Java runtime downloads remain separate and continue using the dedicated **Downloading Requirement** page.
- CI and physical iPad verification are pending.

### Java runtime registration and automatic selection

- Register each downloaded runtime in the live runtime manager immediately after archive validation, before checking its installed entry. This avoids depending on an asynchronous filesystem refresh to discover Java 8, 17, 21, or 25.
- Save the newly installed runtime under its actual Java major version and refresh the runtime list so the selection checkmark and launcher compatibility state use the same registered entry.
- Validate Darwin and ARM64 metadata before making a runtime selectable.
- CI and physical iPad verification are still required.
