## Local account creation update — December 24, 2026
- Updated local account creation to collect a Minecraft username and a separate display gamertag, storing both fields in the account JSON.
- Local accounts retain the zero UUID marker and do not use Microsoft OAuth, Xbox token exchange, Minecraft access tokens, or the Microsoft token keychain.
- Added username/gamertag validation and prevented a local account from overwriting an existing account file.
- Microsoft sign-in remains on its existing authentication flow. Source change is awaiting CI and device verification.

## Source reliability and modpack transaction fixes — December 20, 2026
- Removed automatic application of the recommended render resolution during settings migration. The Resolution setting continues to show the device recommendation without silently changing the user's saved percentage.
- Added generation guards to Fabric/Quilt metadata callbacks, restored Forge snapshot sorting, and hardened dynamic JVM argument allocation.
- Hardened local modpack imports and archive extraction with coordinated file access, safe cleanup, path validation, and extraction limits.
- Added unique temporary download files, SHA verification before replacement, collision-safe modpack destinations, staging directories, and a queue-completion barrier that is enforced again before finalization. Fixed Modrinth download-list/progress-row alignment and made the progress screen Cancel action stop active downloads and clean staging data.
- Preserved user-selected modpack archives while cleaning up only downloaded temporary package files after processing.
- Updated release artifact paths to match the Makefile's Amethyst package names.
- Source commits: `aa44246`, `4f072e3d`, `865c5220`, `8835900`, `75b3f21`, `80089ed`, `68c9016`, `83524f1`, `9b9d2f8`, `7b2e2b1`, `dcc36d1`, `d396273`, `8f797d3`, `e919bb8`, `2897543`, `55bf1c7`, `9a440cf`, `0ceaafc6`, `194c503d`, `eb220b3`, `40ebe0a`, `8ca52b5`, and `025b9d8`.
- These changes are source-level fixes awaiting current CI and device verification; they are not claims of end-to-end testing.

## Loader-specific Minecraft profile directories — 2026-12-12
- New automatically managed profiles now use separate directories for Vanilla, Fabric, Quilt, Forge, and NeoForge instead of placing every profile under `vanilla/`.
- Existing profiles whose directory exactly matches the launcher's old automatically generated `vanilla/<profile-name>` path are migrated to the loader-specific path.
- Existing profile data is copied to the new location before the profile path is changed. If a destination already exists or the copy fails, the old profile path is retained to avoid hiding or overwriting existing data.
- User-customized game directories are preserved.
- Source changes are committed; CI and physical iPad installation/testing are still required.

## VSync frame-pacing and presentation latency — 2026-12-12
- Limit native Vulkan's in-flight Metal drawables to two when the layer exposes a larger queue, reducing the number of older frames that can wait ahead of the newest frame.
- Set the input/FPS display link from the actual screen refresh capability instead of requesting 120 Hz on a 60 Hz iPad.
- This improves queue depth and refresh-rate alignment; it does not create 120 Hz capability or guarantee perfectly even frame times on every backend.
- CI and physical iPad verification are required, including motion smoothness and input latency.

## Hidden touch-control input fix — 2026-12-12
- Release active joystick movement keys when a touch control becomes hidden, preventing movement from remaining active after opening an inventory or menu.
- Cancel active button interactions when controls are hidden, including drawer child buttons.
- Reset joystick touch tracking and visual state when its control is hidden.
- CI and physical iPad verification are required.

## First-toggle VSync reliability — 2026-12-12
- Made Minecraft's in-game VSync interval authoritative in the native OpenGL bridge instead of clamping it through the retired launcher-level preference.
- Keep interval changes pending until EGL confirms that the driver accepted them.
- Retry a failed interval update from the render loop so a missed first call does not require toggling VSync a second time.
- CI and physical iPad verification are required; first-toggle behavior is not yet confirmed on-device.

## Automatic MISG Rendering and Legacy Java Compatibility — 2026-12-12
- Removed renderer selection from global Video settings and individual profile editing.
- Force the MISG Rendered identity during launch, ignoring older saved renderer selections while retaining internal rendering backends for automatic compatibility.
- Automatically use Java 8 for Minecraft 1.12.x and older legacy versions, rather than allowing a newer profile Java preference to override the legacy runtime.
- Minecraft 1.12.2 Vanilla startup and Vulkan VSync still require physical-device verification; this change does not claim either issue is fully resolved.

## Vulkan VSync loader wiring — 2026-12-11
- Fixed the missing connection between LWJGL and the Amethyst Vulkan presentation shim. The shim was built and packaged as `libame_vulkan.dylib`, but LWJGL was not explicitly told to load it.
- Native Vulkan sessions now pass the absolute shim path through LWJGL's `org.lwjgl.vulkan.libname` configuration before Minecraft initializes Vulkan.
- Added CI validation for the shim's Vulkan exports and the launcher's LWJGL loader configuration.
- The shim reads Minecraft's `enableVsync` preference and selects FIFO when enabled, subject to the present modes exposed by MoltenVK.
- CI build and physical iPad verification are pending. Actual VSync behavior must be tested on-device before this is considered fixed.

## Legacy Minecraft iPad Display Sizing — 2026-12-11
- Added legacy-version detection for Minecraft 1.12.x and older supported 1.x releases.
- Uses a full-size framebuffer and native display scale for these versions instead of applying the launcher render-resolution percentage to the EGL surface dimensions.
- Prevents the reduced-resolution GL4ES framebuffer from appearing as a small image in the lower-left corner rather than filling the iPad display.
- This compatibility path intentionally prioritizes correct full-screen presentation; the normal resolution preference remains unchanged for modern Minecraft versions.
- CI build and physical iPad verification are pending.

## SDL3 JNI class-loader fix (December 11, 2026)
- Load `AngelAuraAmethyst` from `AmethystSDLNative`'s static initializer so the JNI library is associated with the exact class loader that defines the native methods.
- Removed the earlier load from `PojavLauncher`, which could load the library in a parent class loader while Fabric's Knot class loader defined `AmethystSDLNative`.
- Keep the SDL3 Java API as wrappers and pass the SDL3 callback class explicitly to native input registration.
- Keep IPA checks for every exported SDL JNI method and add a bytecode check that the bridge performs its class-local library load.
- CI build and iPad runtime verification are pending.

## Legacy Minecraft Compatibility (December 11, 2026)
- Route Minecraft 1.12.x and older to the GL4ES compatibility renderer when using MISG Rendered, instead of starting the Zink/MoltenVK translation path.
- Limit Java 8 compiler concurrency and tiering for legacy versions to reduce native-memory pressure during startup.
- Build and device verification are pending.

## Version Profile Editing and Automatic Paths (December 11, 2026)
- Fixed profile editing so changing an existing profile updates its existing entry instead of creating a second profile.
- Automatically names a profile after the selected Minecraft version.
- Automatically assigns the profile directory as `vanilla/<profile-name>`, preserving version dots in folder names.
- Updates the automatic directory when the selected version changes while leaving manually customized directories intact.
- Build and iPad profile-editing verification are pending.

## Device-based recommended render resolution (December 11, 2026)
- Detect the Apple device model and choose a default render resolution based on its chip family.
- Added recommended defaults: A13 37%, A14 45%, A15 55%, A16 60%, A17 70%, M1–M2 75%, and M3 or newer 100%.
- Display the recommended percentage in the existing Resolution setting; users can still adjust the slider manually.
- Show the device-recommended percentage in the Resolution setting without automatically applying it during preference migration; the user's saved resolution remains unchanged.
- CI and physical-device verification are pending.

## Use Minecraft's in-game VSync setting (December 11, 2026)
- Removed the duplicate launcher-level VSync toggle from Video settings.
- Stopped forcing Vulkan swapchain present mode from the launcher preference so Minecraft's own VSync option controls presentation.
- Vulkan now receives the present mode requested by the game; FIFO remains the synchronized mode when Minecraft enables VSync.
- Build and on-device verification are pending.

## App icon packaging fix (December 9, 2026)
- Confirmed the uploaded planet artwork is present in the primary AppIcon-Light asset catalog.
- Found that the pre-rendered AppIcon-Light PNGs in Natives/resources still contained the previous cube logo.
- Compile the asset catalog into a separate build directory and explicitly regenerate the iPhone and iPad icon PNGs from the current light and dark artwork.
- Copy the freshly compiled catalog and icon files into the app bundle after static resources, preventing stale icon files from replacing them.
- Added build-time checks for the compiled asset catalog and primary iPhone/iPad icons.
- CI and physical iPad installation verification are pending.

## Reliable Java runtime auto-selection (December 9, 2026)
- Register a successfully extracted runtime synchronously in the shared runtime manager before looking it up in the installed-runtime list.
- Avoid a timing race where the archive is valid but the UI/runtime registry has not refreshed yet, which could prevent Java 8, 17, or 21 from being selected after installation.
- Save the runtime against its actual Java major version and refresh the runtime list/checkmark state.
- Reject runtimes whose release metadata does not identify Darwin ARM64 before selecting them.
- CI and physical iPad verification are pending.

## Background Game-Version Downloads (December 9, 2026)
- Kept the profile selector visible during Vanilla, Fabric, Forge, and other game-version downloads.
- The selected profile name remains visible instead of being replaced by the generic download label.
- Kept the download task alive when the progress popover is dismissed; the progress details can be reopened while downloading.
- Profile selection remains available while the download continues.
- Kept Java runtime downloads on their separate full-screen requirement page.
- CI and physical iPad verification are pending.

## Dedicated Java Download Page (December 9, 2026)
- Routed Java runtime downloads through a dedicated full-screen **Downloading Requirement** page matching the supplied two-column layout.
- Added separate Java runtime rows with active download status, queued status, and downloaded-size progress.
- Kept non-Java downloads on the normal launcher download UI.
- Automatically selects and saves the Java runtime required by the selected Minecraft profile after installation succeeds.
- The Java requirement page closes after the automatic runtime queue finishes.
- CI and physical iPad verification are pending.

## Automatic Java runtime setup and Play availability (December 9, 2026)
- Automatically check the MISG-Resources catalog at startup and whenever the app returns to the foreground; install missing or incomplete runtimes without asking the user to open Manage Runtimes.
- Validate existing runtime folders before treating them as installed, and replace incomplete or invalid folders with a fresh verified download.
- Keep Play grey and disabled until the selected profile's required Java major version or a newer compatible runtime is installed.
- During runtime downloads, hide the version/profile selector and show the Java download status in its place, with progress displayed in the Play control.
- Keep Play disabled during downloads and refresh its availability after each runtime installation finishes.
- Preserve archive size, SHA-256, Java version, Darwin, and ARM64 validation.

## Java 8 external runtime candidate (December 9, 2026)
- Removed the legacy Java 8 runtime download and copy step from the app build; Java 8 is now installed from the MISG-Resources pre-release catalog.
- Kept Java 8 as the compatibility runtime for Minecraft 1.16.5 and older.
- Kept the Java 8 build-tool dependency required to compile the launcher; it is not included as a game runtime in the IPA.
- Java 8 build and archive validation passed. Physical iPad installation and Minecraft launch testing are still required.

## More flexible Modrinth modpack imports (December 9, 2026)

## Java runtime availability
- Preferred Java version buttons are greyed out and disabled when no compatible runtime is installed.

## Download and progress fixes
- Validate HTTP response status for shared downloads and report server errors clearly.
- Compare SHA-1 hashes without case sensitivity to avoid rejecting valid files.
- Hide the selected profile name while a download is active and show download progress in its version selector area; restore the selector when the operation finishes.
- Find `modrinth.index.json` inside nested folders instead of requiring it at the archive root.
- Detect the matching archive root and import `overrides` and `client-overrides` from that location.
- Select a usable HTTPS download URL from the file's listed mirrors instead of blindly trusting the first entry.
- Skip entries without a usable download URL and preserve path-traversal protection when writing files.
- Validate the modpack index before creating the profile and handle missing optional icons safely.

## More reliable individual mod downloads (December 9, 2026)
- Prefer a valid HTTPS file with a valid SHA-1 and file size when selecting a Modrinth JAR or ZIP.
- If the primary file entry is incomplete, fall back to another valid downloadable file for that version instead of failing immediately.
- Keep checksum verification and safe filename checks before installing the file.

## Faster Forge and NeoForge version lists (December 9, 2026)
- Cache parsed Forge and NeoForge version lists locally and display cached entries immediately while checking for updates.
- Show the current NeoForge version list before requesting the legacy Forge-coordinate metadata feed.
- Merge legacy NeoForge entries when that secondary metadata request finishes.
- Keep Fabric and Quilt metadata loading unchanged.

## Java 21 default for installer JARs (December 9, 2026)
- Changed the default Java runtime for Execute .jar from Java 8 to Java 21.
- Updated the preferred Java picker so Execute .jar only offers Java 21 and newer.
- Updated the label and help text to mention Forge, NeoForge, Fabric, and Quilt installers and to follow each installer's stated Java requirement.
- Existing Java 8 Execute .jar defaults are migrated to Java 21 once; other saved selections are preserved.

## Move Java 17 out of the app bundle (December 9, 2026)
- Removed the bundled Java 17 download and copy steps from the app's Makefile.
- Keep Java 8 bundled while Java 17, Java 21, and Java 25 are delivered through MISG-Resources.
- Java 17 remains the default compatibility runtime for Minecraft 1.17 and newer and is installed from the runtime catalog when required.
- Updated the runtime catalog's Java 17 asset URL to the published MISG-Resources release.
- Java 8 is the next iOS ARM64 runtime build in java-ios-Runtime; it will be added to the catalog only after the build and package validation pass.

## Java 17 external runtime candidate (December 8, 2026)
- Set default Java compatibility mappings to Java 8 for Minecraft 1.16.5 and older and Execute .jar, Java 17 for 1.17 and newer, and Java 25 for 26.1 and newer. Existing user selections are preserved.
- Added the Java 17 iOS ARM64 runtime package to the MISG-Resources catalog.
- The launcher can discover Java 17 from the same live catalog used for Java 21 and Java 25, verify its archive size and SHA-256, and install it on demand.
- Java 17 passed the build's Darwin/arm64 release metadata and Mach-O ARM64 checks.
- Physical iPad installation and Minecraft launch testing are still required.

# MISG LAUNCHER — Changelog

## Preferred Java selector alignment (December 8, 2026)
- Order profile Java choices consistently: default, Java 8, Java 17, Java 21, and Java 25 when installed.
- Replace uneven trailing text values with equal-width Java selection buttons aligned at the right edge of each Preferred Java row.
- Keep the Minecraft compatibility groups in this order: 1.16.5 and older, 1.17 and newer, 26.1 and newer, and Execute .jar at the bottom.
- Capture the chosen Java major version in each menu action so later runtime-list changes cannot redirect a selection.
- Remove stale context-menu interactions before attaching a new one.
- CI and iPad layout verification are pending.

## Automatic Java runtime setup (December 8, 2026)
- Added a shared runtime manager that works without opening Manage Runtimes.
- Check the MISG-Resources catalog automatically when the launcher opens and download missing catalog runtimes sequentially.
- Keep navigation available during automatic downloads and show progress in the launcher toolbar.
- Verify the selected profile's Java requirement before launching Minecraft; wait for a compatible installed runtime or download one from the catalog.
- Deduplicate concurrent requests so startup prefetch and the Play flow do not download the same runtime twice.
- Sort the profile editor's Java version choices numerically, keeping `(default)` first instead of lexicographically mixing version numbers.
- Preserve archive-size, SHA-256, Darwin/arm64, and Java-major-version validation.
- Java 8 and Java 17 remain bundled. Java 21 and Java 25 remain catalog test candidates; physical iPad installation and launch testing are still required.

## Split bundled and downloadable Java runtimes (December 8, 2026)
- Keep Java 8 and Java 17 bundled in the app while their external resource builds remain unfinished.
- Move Java 21 and Java 25 to the MISG-Resources runtime catalog for on-demand installation.
- Add the Java 21 iOS arm64 release URL, archive size, and SHA-256 to the catalog alongside Java 25.
- Stop downloading and copying Java 21 and Java 25 during the app build, reducing runtime packaging work and the installed IPA size.
- Keep the existing runtime manager's HTTPS, archive-size, SHA-256, and Darwin/arm64 validation checks.
- Physical iPad installation and Minecraft launch tests are still required for both downloadable runtimes.

## In-app Java runtime catalog (December 8, 2026)
- Connect the runtime manager to the MISG Resources manifest for downloadable iOS arm64 runtime packages.
- Replace the one-at-a-time catalog picker with a missing-runtime check and sequential Install Missing flow.
- Skip catalog package IDs that are already installed, show the missing package list and combined download size, and report the final installed/failed counts.
- Verify downloaded archive size and SHA-256 before extraction, then validate the Darwin/arm64 runtime metadata.
- Automatically select a newly installed Java runtime only when no runtime has already been selected for that Java major version.
- Published Java 25 iOS arm64 as a clearly labelled test candidate in MISG-Resources, with the exact release URL, archive size, and SHA-256 recorded in the manifest.
- Automated packaging and catalog validation passed. Physical iPad installation and a Minecraft launch test are still required before general verification.

## Touch joystick input improvements (December 8, 2026)
- Track the active joystick touch so extra fingers do not interrupt the controlling finger.
- Process coalesced touch samples for smoother movement updates.
- Correct eight-way direction mapping, including straight north, south, east, and west movement.
- Keep direction state per joystick instance instead of sharing one static state.
- Release movement reliably when the active touch is cancelled.
- Device testing is still required; no 4000 Hz touchscreen sampling claim is made.

## Mod downloader and Forge investigation
- Modrinth dependency/download failures and slow Forge/NeoForge metadata loading remain open issues pending reproducible device logs.

## Branding and confirmed device-log milestone (December 8, 2026)
- Renamed the displayed iOS/iPadOS app name from MISG Amethyst to MISG LAUNCHER.
- Updated README branding and the current project progress notes.
- Recorded the user-supplied Minecraft 26.3 log milestone: Fabric Loader 0.20.1, 113 mods, Java 25, Apple A14/MoltenVK Vulkan, and successful entry into a single-player world.
- Recorded the Vulkan presentation-mode limitation: the iPad log reports FIFO only; VSync OFF is not confirmed to provide unsynchronized presentation.
- Documented outstanding Modrinth dependency/download errors, slow Forge loading, and intermittent touch joystick freezing.
- The app bundle identifier and internal executable name remain unchanged.

- Renamed the renderer-selection diagnostic to `[MISG RENDERER]` so logs clearly identify when the MISG renderer option is selected and show the backend chosen for that Minecraft version.
- This changes diagnostic labeling only; it does not alter renderer selection or claim that renderer initialization succeeded.

## Vulkan Swapchain VSync Selection (December 8, 2026)
- Added Vulkan present-mode inspection to the iOS Vulkan loader shim.
- VSync ON now requests FIFO; VSync OFF prefers IMMEDIATE, then MAILBOX when the driver reports support.
- If the driver has no unsynchronized mode, the shim retains synchronized presentation and records the fallback. If the selected mode fails swapchain creation, it retries the game's original requested mode.
- Added logs for supported modes, swapchain mode selection, swapchain creation results, and the first five queue-present results.
- The existing OpenGL EGL swap-interval path and FPS limiter remain unchanged.
- CI and physical iPad testing are required to verify the mode list, actual VSync behavior, tearing, and stability.

## SDL3 Window Recreation and Shutdown Watchdog (December 8, 2026)
- Fixed a stale SDL3 shutdown watchdog that could remain armed after a window was recreated or SDL was initialized again.
- The watchdog is now cancelled when SDL initialization succeeds or a window is created/reused, so a delayed forced exit only remains active when shutdown is still underway.
- Added direct diagnostic messages when the watchdog is armed, cancelled, or reaches its forced-exit timeout.
- CI and physical iPad verification are required.

## Automatic per-profile game directories (December 6, 2026)
- Added loader-aware default directories: `vanilla/<profile-name>`, `fabric/<profile-name>`, `quilt/<profile-name>`, `forge/<profile-name>`, and `neoforge/<profile-name>`.
- The Game Directory field remains editable. If a profile still uses its generated default, renaming the profile or changing its Minecraft/loader version updates the generated folder; manually customized paths are preserved.
- New Modrinth and CurseForge modpack instances are stored under `modpack/<profile-name>`.
- Existing custom paths are preserved; profiles using an empty path or `.` are moved to the appropriate generated default when edited.

## Modpack Installed Directory Resolution (December 6, 2026)
- Fixed selected profiles whose `gameDir` points to an absolute modpack instance directory. Absolute paths are now used directly, while relative paths are resolved against the Minecraft instance root.
- Applied the same directory resolution to Installed content browsing, local content importing, and Modrinth content installation.
- CI and physical iPad verification are required to confirm Installed-tab listing and file operations for imported modpacks.

## CI Build #239 Fix (December 6, 2026)
- Fixed the iOS compile error in `ModrinthModsViewController.m`: Objective-C `UTType` does not expose the Swift-style `UTType.data` property in the Xcode 16.4 / iOS 18.5 SDK.
- The local content picker now resolves the supported `public.data` identifier directly while keeping multi-file selection and the existing `.jar` / `.zip` validation.
- A fresh CI build and physical iPad import test are required to verify the correction.

## CurseForge Provider Availability (December 6, 2026)
- CurseForge is no longer displayed in the mod, resource-pack, shader, or modpack provider selector until its saved API credential successfully passes a live Minecraft game-endpoint check.
- Missing, invalid, expired, or unavailable CurseForge credentials cause the provider option to stay hidden; the content browser falls back to Modrinth if a CurseForge request fails.
- The Installed tab remains available when CurseForge is hidden, and local CurseForge ZIP modpack importing remains separate from online CurseForge browsing.
- A valid API key with no matches for a particular search is treated as an empty search result, not proof that the API integration is unavailable.
- CI build and physical iPad verification are pending.

## Persistent Home Label and Responsive Modpack Artwork (December 6, 2026)
- Kept the Home navigation title visible regardless of whether the sidebar is shown or hidden, and explicitly keeps the Home sidebar row label visible.
- Replaced variable-size modpack result artwork with a fixed 72 × 72 point image area using aspect-fit scaling, so 720p, 1080p, and 4K source images cannot expand a result row to fill the screen.
- Rebuilt modpack results as consistent MISG dark cards with bounded title and description text and a fixed row height.
- Build and physical iPad verification are pending.

## MISG Custom Launcher Selection and Download UI (December 6, 2026)
- Replaced the profile editor's visible system version wheel with a custom searchable Minecraft version browser using MISG-styled search, category filters, and selectable version cards.
- Replaced the home profile selector's native search bar with a custom MISG search field while retaining searchable profile/version names and selected-profile feedback.
- Redesigned account browsing with custom search, dark account cards, selected actions, and a custom Microsoft/local account chooser. Microsoft authentication still uses the platform's secure web authentication session.
- Redesigned download progress with MISG-styled overall progress and individual file progress cards, retaining the existing download task and progress observers.
- Build and iPad interaction testing are pending; verify version filtering, profile editing, account sign-in/removal, and live download progress before release.

## Sidebar Shortcuts and Java 25 Preference (December 6, 2026)
- Moved the GitHub, Discord-server, and Changelog shortcut buttons slightly right and down to improve visibility in the iPad sidebar.
- Changed the Discord shortcut to a game-controller-style icon and identified it to accessibility as the MISG Discord server.
- Added `26.1 and newer` to Preferred Java Version, mapped to Java 25, with Java 25 as the default selection for that range.
- Kept the Manage Runtimes screen organized with preferred-version rows above the installed Java 8, 17, 21, and 25 sections.
- CI and physical iPad verification are pending.

## Mod Import Picker and Recent Import Highlight (December 6, 2026)
- Changed the local content picker to accept general Files-provider documents so selecting multiple `.jar` mods is not restricted by a narrow file-type declaration.
- Kept extension validation in the importer, so only `.jar` files are accepted for mods and `.zip` files for resource packs and shaders.
- Newly imported mods move to the top of Installed and use a gold title for five seconds, then return to the normal alphabetical list and standard text color.
- Build and physical iPad verification are pending.

## Newly imported mod feedback (December 6, 2026)
- Kept multi-select enabled for local `.jar` imports so multiple mods can be selected in one Files picker session.
- Tracks the exact filenames copied successfully, including collision-renamed files.
- Temporarily sorts newly imported mods to the top of the Installed list and colors their titles gold for five seconds.
- Automatically restores the normal list order and label color after the highlight expires.
- CI and physical iPad verification are pending.

## Sidebar Footer Positioning Fix (December 6, 2026)
- Rebased the sidebar footer layout on the actual sidebar view bounds instead of the navigation controller's full view width.
- Attached the footer to the sidebar view and dynamically sized/centered its three shortcut buttons for narrower sidebar widths.
- Kept the clock, date, and optional JIT indicator within the same sidebar footer region.
- CI and physical iPad layout verification are pending.

## Modpack Browser UI Fix (December 6, 2026)
- Added a visible **Import** toolbar action for local Modrinth `.mrpack` and CurseForge `.zip` archives.
- Added an explicit Modrinth / CurseForge provider selector; CurseForge still requires an API key configured in Settings.
- Improved modpack result readability with adaptive high-contrast title and description colors, multiline text, dynamic type, and clearer row backgrounds.
- Build and physical iPad verification are still required.

## Renderer Compatibility Diagnostics (December 6, 2026)
- Added launch-time detection for GGTU/NeoGGTU JARs in the selected profile's mods folder.
- When a native Vulkan renderer is selected, Amethyst now logs that the current GGTU/NeoGGTU Minecraft 26.3 GPU hooks target OpenGL and that frame generation/upscaling will not initialize in that Vulkan session.
- OpenGL launches receive a separate diagnostic noting that successful initialization still depends on the selected renderer's context and GPU capabilities.
- This is a non-invasive diagnostic only. It does not change the selected renderer, claim GGTU works on OpenGL, or add Vulkan frame generation.

## CI Build Fix (December 6, 2026)
- Fixed the Frame Generation capability probe failing to compile with the CI Xcode 16.4 / iOS 18.5 SDK because `MTLFXFrameInterpolatorDescriptor` is not declared in that SDK.
- Changed the probe to resolve the optional MetalFX descriptor at runtime and call `supportsDevice:` only when the class and selector are available.
- The probe reports API availability separately from device support. This remains a capability check only; it does not implement frame interpolation or generated-frame presentation.

# Angel Aura Amethyst (iOS)

## Development Build Follow-up (December 6, 2026)
- Fixed the missing `LauncherPreferences.h` import in `egl_bridge.m` that caused build #134 to fail at `getPrefBool`.
- Corrected the modpack browser's shared provider property to use `ModpackAPI`, added document-picker delegate conformance, and switched to the modern Uniform Type Identifiers document picker initializer.
- Added explicit abstract provider method implementations to the shared modpack API base class.
- Fixed `MinecraftOptionUtils` assigning immutable arrays to mutable storage, passing numeric objects where strings are required, and the missing `loadFromPath:` implementation.
- Corrected JNI clipboard byte-array pointer types and modernized modal dismissal, horizontal scroll indicator insets, and guarded the iOS 15 toolbar appearance API.
- These source corrections still require a successful fresh CI build and on-device verification.

## Build Fixes (December 6, 2026)
- Fixed the EGL bridge compile error by importing the launcher preferences declarations used by the OpenGL VSync setting.
- Build #134 exposed this missing header after the earlier Vulkan bridge fix; a new CI run is needed to verify the correction and identify any remaining compiler issues.

## Frame Generation Research (December 6, 2026)
- Added a MetalFX frame-interpolation runtime capability probe that logs the current Metal device and whether `MTLFXFrameInterpolatorDescriptor` reports support.
- A14 is Apple GPU family 7; Apple's feature table lists MetalFX frame interpolation at Apple family 5, so the hardware family meets the documented minimum. Runtime support still needs on-device confirmation.
- This is a capability check only. No generated frames are being inserted into Minecraft's presentation path yet; color, motion, depth inputs, synchronization, and frame pacing still need implementation.

## 1.2 (Development)

### Version Picker
- Added a visible search field for filtering Minecraft profiles by profile name or installed version.
- Redesigned version entries as individual MISG-styled cards with clearer profile/version labels and selected-profile indication.

### Home Per-Profile Configuration
- Added a Home shortcut to edit the currently selected Minecraft profile.
- The profile editor exposes that profile's Java version, renderer, and allocated memory settings.
- Kept these settings attached to the selected profile instead of applying global values.


### MISG Visual Redesign
- Rebuilt the Home dashboard around a dark cosmic theme with a glowing ring-free planet, starfield, and purple horizon.
- Replaced translucent Liquid Glass styling in the launcher navigation and version toolbar with opaque, flat surfaces.
- Moved Minecraft installation selection into its own control beside Play.
- Removed the dropdown arrow from Play so version selection and launching are separate actions.
- Reworked Java, renderer, and memory status cards.
- Rebuilt Mods, Resource Packs, Shaders, and News & Updates cards with consistent spacing.
- Refined the sidebar orb, account control, and icon-only footer shortcuts.
- Return to the Home layout after confirming a version selection.

### Restored Installed Content and Settings
- Added Modrinth and CurseForge provider switching to the modpack browser, including CurseForge version detail loading and download routing.
- Added local `.mrpack` and CurseForge `.zip` import through the iOS Files picker.
- Added CurseForge manifest processing, required mod file downloads, override extraction, and profile creation.
- Added archive path validation to prevent modpack ZIP path traversal and corrected download progress accounting for cached files.
- CurseForge browsing and import use the API key stored through the existing Settings control. Forge/NeoForge loader automation still requires implementation and all modpack paths need device testing.
- Restored the Installed tab for resource packs and shaders with selected-profile file listing, search, refresh, and removal.
- Restored long-press editing, duplicate/delete actions, FPS text formats, and reverse-scroll settings for custom controls.
- Restored launcher font import/reset, including font registration and refreshing existing launcher views, while preserving the MISG settings UI.
- Linked CoreText in the iOS native target so the launcher font registration APIs resolve during linking.
- Fixed a Modrinth version-details array crash and safely handled incomplete version-file metadata.
- Restored advanced MobileGL and MoltenVK options and cursor outline roundness.
- Restored legacy NeoForge metadata fallback and 1.20.1 installer compatibility while retaining Minecraft 26+ version parsing.
- Restored the FPS and scroll-control key identifiers required by the custom-control editor.
- Restored the A14-and-older Zink GL-thread stability default while keeping the setting user-overridable.
- Restored duplicate-account cleanup and safe account-file renaming when an account username changes.

### Restored Mouse, Touch and FPS Controls
- Restored the reference SurfaceViewController input implementation, including external mouse handling and virtual cursor behavior.
- Restored the custom scroll-control button and reverse-scroll support.
- The FPS counter has been confirmed working on-device with both Vulkan and OpenGL.
- Restored cursor preference defaults and aligned renderer selector labels with their saved renderer keys.

### Restored Game-Side Compatibility
- Added native frame accounting used by the FPS counter.
- Restored renderer preference validation and fallback handling before launch.
- Restored Vulkan driver environment setup and the bundled Vulkan shim library path.
- Restored the separate MobileGL renderer option in renderer settings.
- Restored custom cursor outline rendering and the cursor corner-radius control.

### Home Launch Bar and Profile Icons
- Reused the compact bottom version selector and Play control on Home as well as Versions.
- Updated the selected profile icon whenever the active profile changes, including Base64 data-URI profile icons.
- Constrained the toolbar profile icon to a small aspect-fit image so it no longer expands beyond the version selector.
- Displayed friendly renderer names alongside the selected Java runtime and memory allocation on Home.
- Added the native MoltenVK and Misg Rendered (Vulkan/Kosmic Krisp) choices to renderer settings.

### Stability and Layout Fixes
- Replaced system action-sheet option lists with a searchable MISG selection panel.
- Forced preference screens and profile editors to use an opaque dark theme with readable text, values, and controls.
- Displayed friendly option names instead of internal renderer and control keys.
- Kept the frame-rate option available on 60 Hz devices and added a separate VSync switch.
- Replaced the Home version action sheet with a searchable, scrollable profile picker.
- Cached profile search results so large profile lists are not rescanned for every table row.
- Kept Home profile selection independent from the legacy toolbar text-field picker.
- Forced a tiled iPad split layout so the dashboard receives the width remaining beside the visible sidebar.
- Adapted launch controls, metadata cards, and feature cards to the available iPad content width.
- Scaled the sidebar width to the current window size.
- Avoided repeated hero-art layout work when the dashboard size has not changed.
- Guarded version-picker rows against profile-list changes and missing icon URLs.
- Validated the selected profile before starting a Minecraft launch.
- Corrected the iPad split layout so the sidebar no longer covers the Home dashboard.
- Prevented repeated account refresh and queued layout work during navigation.
- Fixed account switcher sizing and text clipping.
- Restored the MISG header mark when the sidebar is collapsed.
- Standardized touch handling for the redesigned launcher controls.
### Build correction — 2026-12-06
- Fixed the Vulkan bridge compile failure by importing the launcher preference declarations and removing an unavailable `CAMetalLayer.displaySyncEnabled` property access.
- Clarified that the OpenGL VSync preference is configurable, while native iOS Vulkan presentation remains synchronized by the Metal display pipeline.


### Build correction — 2026-12-06 (follow-up)
- Fixed missing CurseForge provider declarations in `ModpackInstallViewController.m` by importing `CurseForgeAPI.h` and declaring the provider-selection property.
- A new iOS build is required to confirm the fix; no IPA is available from the preceding failed run.

## 1.1 (Development)

### MISG Launcher Interface
- Introduced the first MISG launcher interface while keeping the existing app identity and Minecraft launch systems.
- Reorganized the main navigation into Home, Versions, and Settings.
- Added a Home dashboard with Minecraft branding, profile information, and a prominent Play action.
- Added separate status cards for the selected Minecraft version, Java runtime, renderer, and allocated RAM.
- Added quick access to Mods, Resource Packs, Shaders, and News & Updates.
- Added a sidebar footer with the live clock, date, GitHub, Discord, and Changelog shortcuts.
- Kept the account and profile switcher in the upper-right corner.
- Applied a dark navy theme with restrained purple accents and a simple glowing orb mark.

### Improvements
- Improved News content positioning alongside the sidebar.
- Preserved resource-pack and shader-pack import actions in the navigation.
- Kept the JIT status toolbar visible alongside the sidebar footer.
- Improved sidebar navigation state when switching between Home and feature pages.

## 1.0

You're helping to shape our future while we work to build a release.

### Changes
- Added customizable touch controls and an FPS display control.
- Added custom mouse cursor styles, shapes, colors, and cursor image support.
- Added local importing for mods, resource packs, and shader packs.
- Added Misg Rendered renderer selection for supported Minecraft versions.
- Added installed Resource Packs and Shader Packs views with search, refresh, and removal.
- Added an in-app changelog that reads this file from the app bundle.
- Improved two-finger scrolling so each gesture update sends its movement delta.

### Fixes
- Improved Fabric and derived-profile library handling.
- Improved skin profile loading for Minecraft 26.3 and newer.
- Improved Modrinth installation and manual update checks.
- Added a fallback for invalid renderer preferences to prevent startup from continuing with an uninitialized renderer.
- Added a VSync toggle that applies to OpenGL swap intervals and the Vulkan Metal presentation layer.

### Known Issues
- Native Vulkan FPS reporting still needs on-device verification.
- MetalFX frame generation is currently at the capability-probe stage; frame interpolation and x2–x4 controls are not implemented yet.
- MobileGlues and Sodium can still freeze the displayed frame on some devices.
- Zink shader stability remains under investigation.


### Local import reliability — 2026-12-06
- Changed mod, resource-pack, and shader-pack importing to open document-provider URLs without making an extra picker-managed copy.
- Added security-scoped and coordinated file access for provider-backed files.
- Moved file copying off the main thread and processes each selected file in an autorelease pool to reduce peak memory pressure on low-memory devices.
- Refreshes the installed content list after the import finishes and reports partial failures.
- Physical low-memory iPad testing is still required.


### Persistent GGTU crash diagnostics — 2026-12-06
- Added an on-disk `ggtu_diagnostics.txt` report with immediate synchronized writes.
- Records game version, renderer, GGTU/ResolutionScaler detection, game directory, and JVM launch checkpoints.
- Detects a previous game session that did not record a normal Java exit callback and labels it as a possible unexpected termination.
- Added a share action in the in-game log viewer to export the diagnostic report.
- This first pass does not instrument GGTU's internal settings screen or prove the native crash location; device testing and deeper instrumentation remain required.


### MISG sidebar footer — 2026-12-06
- Adjusted the sidebar footer to respect the bottom safe area and keep all three shortcut buttons inside the sidebar.
- Centered the GitHub, Discord, and Changelog shortcuts with a more compact layout.
- Added a `JIT ON` indicator above the shortcuts that remains hidden when JIT is off.
- Refreshes JIT status when the sidebar appears and after successful AltKit enablement.


### Mod import navigation — 2026-12-06
- After a successful local `.jar` mod import, Amethyst automatically switches to the Installed tab and refreshes the list for the selected profile.
- Users no longer need to leave the mod browser and manually open Installed to see imported mods.


### Offhand hotbar gesture setting — 2026-12-06
- Added a separate switch for double-tapping the selected hotbar slot to swap the held item with the offhand.
- Turning the switch off disables only the offhand double-tap action; the existing hotbar gesture controls remain separate.
- Existing profiles default to enabled to preserve the previous behavior.


## MISG Resource Catalog Integration — 2026-12-08

- Added the first in-app connection to the separate MISG-Resources manifest.
- Added a runtime catalog action alongside the existing local runtime import action.
- Catalog entries are accepted only when they declare iOS, arm64, an available status, a valid Java version, an HTTPS package URL, a positive archive size, and a 64-character SHA-256 checksum.
- Runtime archives are checked against their declared size and SHA-256 before extraction.
- Reused the launcher's existing runtime extraction and Darwin/arm64 validation path.
- Kept local `.tar.xz` runtime importing available.
- No runtime archives are published in the catalog yet. A compatible package still needs to be built and tested on the target iOS environment.
- CI and physical iPad verification are pending.

- Fixed runtime catalog loading so the download list waits for the manifest response instead of incorrectly reporting an empty catalog while it is still loading.
- Reject catalog and runtime download redirects that leave HTTPS.
- Clear the runtime manager's installing state after successful downloads and remove incomplete runtime entries after failures.

- Hardened runtime release metadata parsing and reject archives with missing or unsupported Java version information.
- Verify that the installed archive's Java major version matches the version declared in the resource catalog before keeping it installed.


### Vulkan VSync preference bridge — 2026-12-11
- Restored the connection between Minecraft's saved `enableVsync` option and the Vulkan swapchain shim.
- The shim reads the current `options.txt` value when a swapchain is created, selecting FIFO when VSync is enabled and an unsynchronized mode when disabled and supported.
- Preserves the game's requested present mode when the preference cannot be read.
- Build and on-device verification are pending.