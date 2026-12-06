- **Development build #134 follow-up:** Fixed the missing `LauncherPreferences.h` import in `egl_bridge.m`, corrected the generic Modrinth/CurseForge API property type and document-picker delegate conformance, and switched to the current document-picker initializer. Also fixed mutable `options.txt` storage, string formatting for window dimensions, the declared `loadFromPath:` method, JNI clipboard pointer types, and several deprecated/availability-sensitive UIKit calls. A fresh CI build is required to confirm the complete set.
- **EGL bridge build fix:** Imported `LauncherPreferences.h` so the EGL swap-interval bridge has a declaration for `getPrefBool`; this fixes the undeclared-function compiler error found in development build #134. The next CI build is required to reveal any subsequent errors.
## Frame Generation (MetalFX) — Development Progress

**Overall estimated progress: 10% complete · 90% remaining**

This is an engineering estimate for the Frame Generation feature only, not a measurement of FPS improvement or overall Amethyst development. The percentages are planning estimates and will change as implementation and device tests are completed.

### What is implemented

- **MetalFX framework integration — initial setup:** linked the Metal and MetalFX frameworks in the native target.
- **Runtime capability probe:** added `FrameGenerationSupport.h/.m`. On iOS 18 or later it obtains the default Metal device and calls `[MTLFXFrameInterpolatorDescriptor supportsDevice:]`.
- **Startup diagnostics:** the game surface logs the Metal device name and whether MetalFX frame interpolation is reported as supported. It logs a clear message when no Metal device is available or the OS version is too old.
- **A14 investigation:** the iPad 10th generation uses an A14 GPU. Its Apple GPU family information makes MetalFX worth testing, but the runtime probe on the actual iPad is the deciding check.

### What is not implemented yet

- **Connect the Minecraft renderer to MetalFX:** the game currently renders through the existing Vulkan/MoltenVK or OpenGL paths. The probe does not intercept or copy the game's rendered frames.
- **Provide frame-interpolation inputs:** acquire compatible color frames and the required motion/depth information, or determine a supported fallback if the current renderer cannot provide them.
- **Create and configure the interpolator:** build the MetalFX frame-interpolator descriptor and resources using dimensions, pixel formats, timing, and device capabilities supported by the target.
- **GPU synchronization and resource lifetime:** coordinate Vulkan/OpenGL and Metal work safely, avoid CPU readbacks where possible, manage textures and command buffers, and handle resize/background/device-loss cases.
- **Present generated frames:** integrate generated output into the display path without breaking the existing renderer, VSync, touch input, or frame pacing.
- **Frame multiplier controls:** no working x2, x3, or x4 mode exists yet. These modes require separate design and testing; they are not guaranteed to be supported or beneficial.
- **Performance and quality validation:** measure real FPS, frame time, latency, memory use, heat, visual artifacts, and stability on the A14 iPad. A generated-frame counter must be distinguished from the game's real render FPS.
- **User settings and fallback:** no Frame Generation settings UI, automatic capability fallback, or safe enable/disable switch has been added yet.

### Progress breakdown

| Work area | Status | Estimated share of total work |
|---|---|---:|
| Metal / MetalFX framework setup | Implemented | 3% |
| Runtime support probe and startup logging | Implemented | 7% |
| Capture and connect Minecraft renderer frames | Not started | 20% |
| Motion/depth data and interpolation inputs | Not started | 15% |
| Interpolator resources and GPU synchronization | Not started | 15% |
| Generated-frame presentation and frame pacing | Not started | 15% |
| x2 mode, settings, and safe fallback | Not started | 10% |
| FPS/latency/memory/thermal testing and tuning | Not started | 15% |
| **Total** | **10% implemented · 90% remaining** | **100%** |

The percentages are approximate work estimates, not test results. The implemented 10% means only the framework setup and capability probe are present; it does **not** mean Frame Generation is already producing extra frames.

### Current test status and next steps

1. Build the current branch and fix any compile/link errors.
2. Install the resulting IPA on the iPad 10th generation.
3. Open Minecraft and inspect `latestlog.txt` for `[FrameGen]` lines. Record the Metal device name and the runtime support result.
4. If the device reports support, prototype a standalone MetalFX interpolation path before connecting it to Minecraft.
5. Investigate how to obtain compatible renderer textures and motion/depth inputs from the active Vulkan/MoltenVK or OpenGL path.
6. Integrate presentation behind an experimental setting, with the original rendering path available as a fallback.
7. Test x2 first and only investigate x3/x4 if the hardware, API, latency, and performance results justify it.

**Current limitation:** no generated frames are being inserted into Minecraft's presentation path. Do not expect an FPS increase from Frame Generation in the current build.

**Latest CI check at the time of this README update:** [Development build #157](https://github.com/jn5ncjzj7j-byte/Amethyst-Nexa/actions/runs/47613127450) — in_progress (result not yet available). A successful CI build still needs an on-device support check and does not by itself prove Frame Generation works.
 
## Recent fixes and improvements

- **NEXA preference UI:** Replaced system option action sheets with a searchable selection panel, applied an opaque dark theme with readable text, and aligned displayed option names with their saved values.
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
- **Build failure fixes:** Restored the missing `parentEditor` declaration used by the custom-control editor. The next build then exposed missing launcher-font import state and refresh helpers; restored the font registration, application-wide font refresh, and import-state property from the old implementation while preserving the NEXA settings screen. A new build is required to verify both fixes. The following linker failure was caused by `CoreText` not being linked; added `-framework CoreText` to the native target.
- **iPad interface and Thai localization:** Improved iPad interface-idiom detection and updated Thai localization.

# Angel Aura Amethyst (iOS)
[![Development build](https://github.com/jn5ncjzj7j-byte/Amethyst-Nexa/actions/workflows/development.yml/badge.svg?branch=main)](https://github.com/jn5ncjzj7j-byte/Amethyst-Nexa/actions/workflows/development.yml)
[![Crowdin](https://badges.crowdin.net/angelauramc/localized.svg)](https://crowdin.com/project/angelauramc)
[![Discord](https://img.shields.io/discord/724163890803638273.svg?label=&logo=discord&logoColor=ffffff&color=7389D8&labelColor=6A7EC2)](https://discord.gg/5ptqkyZxEy)



## Introduction
Amethyst is a Minecraft: Java Edition launcher for Android, iOS, and iPadOS, based off of zhuowei's [Boardwalk](https://github.com/zhuowei/Boardwalk) project.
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
1. Download an IPA of Amethyst in [Releases](https://github.com/jn5ncjzj7j-byte/Amethyst-Nexa/releases).
2. Open the package in TrollStore using the share menu.

#### Release build (AltStore/SideStore trusted source)
These builds will be available soon, stay tuned.

#### Nightly builds
*These builds can contain game-breaking bugs. Use with caution.*
1. Download an IPA build of Amethyst in the [Actions tab](https://github.com/jn5ncjzj7j-byte/Amethyst-Nexa/actions).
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

The latest iOS build attempt exposed missing declarations in the modpack provider switcher. The `CurseForgeAPI` header import and the `curseForgeSelected` property declaration have been added; a fresh GitHub Actions build is required to verify the correction.

### Local content import and low-memory handling

The local mod, resource-pack, and shader-pack picker uses security-scoped document URLs and coordinated file access. Selected files are copied directly into the active profile's content folder on a utility queue, one file at a time, rather than being loaded into memory or staged through an extra document-picker copy. This reduces peak memory use for large files and avoids blocking the launcher interface during imports. The change still needs testing on a physical low-memory iPad.

## Known compatibility issues

### VSync behavior

The VSync preference controls the OpenGL swap interval. On iOS, `CAMetalLayer` does not expose the macOS `displaySyncEnabled` property, so native Vulkan presentation remains synchronized by the iOS/Metal display pipeline; the launcher cannot reliably disable that synchronization through this layer. The Vulkan bridge intentionally avoids using the unavailable property.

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
