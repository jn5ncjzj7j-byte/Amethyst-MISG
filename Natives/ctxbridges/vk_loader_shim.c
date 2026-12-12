#define _GNU_SOURCE
#define VK_NO_PROTOTYPES
#include "../external/mesa/vulkan/vulkan.h"
#include <dlfcn.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define VK_EXPORT __attribute__((visibility("default")))

static pthread_once_t driverOnce = PTHREAD_ONCE_INIT;
static void *driverLib;
static PFN_vkCreateInstance realCreateInstance;
static PFN_vkEnumerateInstanceVersion realEnumerateVersion;
static PFN_vkEnumerateInstanceExtensionProperties realEnumerateExtensions;
static PFN_vkGetInstanceProcAddr realGetInstanceProcAddr;
static PFN_vkGetDeviceProcAddr realGetDeviceProcAddr;
static PFN_vkQueuePresentKHR realQueuePresent;
static PFN_vkCreateSwapchainKHR realCreateSwapchain;
static PFN_vkGetPhysicalDeviceSurfacePresentModesKHR realGetPresentModes;
static uint32_t supportedPresentModes;
static uint32_t surfaceMinImageCount;
static uint32_t surfaceMaxImageCount;
static int presentResultLogs;
static uint64_t presentTimingSamples;
static uint64_t presentTimingTotalNs;
static uint64_t presentTimingMaxNs;
static uint64_t presentTimingOver8Ms;
static uint64_t presentTimingOver16Ms;

typedef void (*PFN_recordRenderedFrame)(void);

static pthread_once_t frameCounterOnce = PTHREAD_ONCE_INIT;
static PFN_recordRenderedFrame recordRenderedFrame;

static void ensureDriver(void);

static void resolveFrameCounter(void) {
    void *symbol = NULL;
#ifdef RTLD_MAIN_ONLY
    symbol = dlsym(RTLD_MAIN_ONLY, "amethystRecordRenderedFrame");
#endif
    if (!symbol) {
        symbol = dlsym(RTLD_DEFAULT, "amethystRecordRenderedFrame");
    }
    recordRenderedFrame = (PFN_recordRenderedFrame)(uintptr_t)symbol;
}

static VkResult VKAPI_CALL wrappedQueuePresent(VkQueue queue, const VkPresentInfoKHR *presentInfo) {
    PFN_vkQueuePresentKHR present = __atomic_load_n(&realQueuePresent, __ATOMIC_ACQUIRE);
    if (!present) return VK_ERROR_INITIALIZATION_FAILED;
    struct timespec startTime;
    struct timespec endTime;
    clock_gettime(CLOCK_MONOTONIC, &startTime);
    VkResult result = present(queue, presentInfo);
    clock_gettime(CLOCK_MONOTONIC, &endTime);
    uint64_t elapsedNs = (uint64_t)(endTime.tv_sec - startTime.tv_sec) * 1000000000ULL;
    if (endTime.tv_nsec >= startTime.tv_nsec) {
        elapsedNs += (uint64_t)(endTime.tv_nsec - startTime.tv_nsec);
    } else {
        elapsedNs -= (uint64_t)(startTime.tv_nsec - endTime.tv_nsec);
    }
    __atomic_add_fetch(&presentTimingTotalNs, elapsedNs, __ATOMIC_RELAXED);
    if (elapsedNs > 8000000ULL) __atomic_add_fetch(&presentTimingOver8Ms, 1, __ATOMIC_RELAXED);
    if (elapsedNs > 16000000ULL) __atomic_add_fetch(&presentTimingOver16Ms, 1, __ATOMIC_RELAXED);
    uint64_t previousMax = __atomic_load_n(&presentTimingMaxNs, __ATOMIC_RELAXED);
    while (elapsedNs > previousMax && !__atomic_compare_exchange_n(&presentTimingMaxNs, &previousMax, elapsedNs, 1, __ATOMIC_RELAXED, __ATOMIC_RELAXED)) {}
    uint64_t sample = __atomic_add_fetch(&presentTimingSamples, 1, __ATOMIC_RELAXED);
    if (sample % 120 == 0) {
        uint64_t totalNs = __atomic_exchange_n(&presentTimingTotalNs, 0, __ATOMIC_RELAXED);
        uint64_t maxNs = __atomic_exchange_n(&presentTimingMaxNs, 0, __ATOMIC_RELAXED);
        uint64_t over8Ms = __atomic_exchange_n(&presentTimingOver8Ms, 0, __ATOMIC_RELAXED);
        uint64_t over16Ms = __atomic_exchange_n(&presentTimingOver16Ms, 0, __ATOMIC_RELAXED);
        fprintf(stderr, "[AmethystVulkan] Present timing last120 avg=%.2fms max=%.2fms over8ms=%llu over16ms=%llu\n",
                totalNs / 120000000.0, maxNs / 1000000.0,
                (unsigned long long)over8Ms, (unsigned long long)over16Ms);
    }
    int logIndex = __atomic_add_fetch(&presentResultLogs, 1, __ATOMIC_RELAXED);
    if (logIndex <= 5) {
        fprintf(stderr, "[AmethystVulkan] vkQueuePresentKHR result=%d\n", result);
    }
    if (result == VK_SUCCESS || result == VK_SUBOPTIMAL_KHR) {
        static int logged;
        if (!__atomic_exchange_n(&logged, 1, __ATOMIC_RELAXED)) {
            fputs("[AmethystVulkan] vkQueuePresentKHR hook is active\n", stderr);
        }
        pthread_once(&frameCounterOnce, resolveFrameCounter);
        PFN_recordRenderedFrame callback = recordRenderedFrame;
        if (callback) {
            callback();
        } else {
            static int warned;
            if (!__atomic_exchange_n(&warned, 1, __ATOMIC_RELAXED)) {
                fputs("[AmethystVulkan] Frame counter callback is not exported by the host executable\n", stderr);
            }
        }
    }
    return result;
}

static VkResult VKAPI_CALL wrappedGetPresentModes(VkPhysicalDevice physicalDevice, VkSurfaceKHR surface, uint32_t *count, VkPresentModeKHR *modes) {
    PFN_vkGetPhysicalDeviceSurfacePresentModesKHR query = __atomic_load_n(&realGetPresentModes, __ATOMIC_ACQUIRE);
    if (!query) return VK_ERROR_INITIALIZATION_FAILED;
    VkResult result = query(physicalDevice, surface, count, modes);
    if ((result == VK_SUCCESS || result == VK_INCOMPLETE) && count && modes) {
        uint32_t mask = 0;
        for (uint32_t i = 0; i < *count; i++) {
            uint32_t mode = (uint32_t)modes[i];
            if (mode < 32) mask |= 1u << mode;
        }
        __atomic_store_n(&supportedPresentModes, mask, __ATOMIC_RELEASE);
        fprintf(stderr, "[AmethystVulkan] Surface present modes:");
        if (mask & (1u << VK_PRESENT_MODE_FIFO_KHR)) fputs(" FIFO", stderr);
        if (mask & (1u << VK_PRESENT_MODE_IMMEDIATE_KHR)) fputs(" IMMEDIATE", stderr);
        if (mask & (1u << VK_PRESENT_MODE_MAILBOX_KHR)) fputs(" MAILBOX", stderr);
        if (mask & (1u << VK_PRESENT_MODE_FIFO_RELAXED_KHR)) fputs(" FIFO_RELAXED", stderr);
        fputc('\n', stderr);
    }
    return result;
}

static VkPresentModeKHR choosePresentMode(VkPresentModeKHR requested, int vsyncEnabled) {
    uint32_t modes = __atomic_load_n(&supportedPresentModes, __ATOMIC_ACQUIRE);
    if (vsyncEnabled) {
        if (modes & (1u << VK_PRESENT_MODE_FIFO_KHR)) return VK_PRESENT_MODE_FIFO_KHR;
        fprintf(stderr, "[AmethystVulkan] FIFO is unavailable; keeping requested present mode %d\n", requested);
        return requested;
    }
    if (modes & (1u << VK_PRESENT_MODE_IMMEDIATE_KHR)) return VK_PRESENT_MODE_IMMEDIATE_KHR;
    if (modes & (1u << VK_PRESENT_MODE_MAILBOX_KHR)) return VK_PRESENT_MODE_MAILBOX_KHR;
    if (modes & (1u << VK_PRESENT_MODE_FIFO_RELAXED_KHR)) {
        fputs("[AmethystVulkan] VSync off requested; using FIFO_RELAXED when supported\n", stderr);
        return VK_PRESENT_MODE_FIFO_RELAXED_KHR;
    }
    if (modes & (1u << VK_PRESENT_MODE_FIFO_KHR)) {
        fputs("[AmethystVulkan] VSync off is unavailable on this surface; FIFO remains synchronized to display refresh\n", stderr);
        return VK_PRESENT_MODE_FIFO_KHR;
    }
    fprintf(stderr, "[AmethystVulkan] Present modes were not available to the shim; keeping requested mode %d\n", requested);
    return requested;
}

static int readVsyncPreference(void) {
    const char *gameDir = getenv("AME_GAME_DIR");
    if (gameDir && *gameDir) {
        char path[4096];
        int pathLength = snprintf(path, sizeof(path), "%s/options.txt", gameDir);
        if (pathLength > 0 && (size_t)pathLength < sizeof(path)) {
            FILE *file = fopen(path, "r");
            if (file) {
                char line[256];
                int preference = -1;
                while (fgets(line, sizeof(line), file)) {
                    if (strncmp(line, "enableVsync:", 12) == 0) {
                        const char *value = line + 12;
                        if (strncmp(value, "false", 5) == 0 || value[0] == '0') preference = 0;
                        if (strncmp(value, "true", 4) == 0 || value[0] == '1') preference = 1;
                        break;
                    }
                }
                fclose(file);
                if (preference >= 0) return preference;
            }
        }
    }
    const char *vsyncValue = getenv("AME_VSYNC");
    if (!vsyncValue || !*vsyncValue) return -1;
    return strcmp(vsyncValue, "0") != 0 && strcmp(vsyncValue, "false") != 0;
}

static VkResult VKAPI_CALL wrappedCreateSwapchain(VkDevice device, const VkSwapchainCreateInfoKHR *createInfo, const VkAllocationCallbacks *allocator, VkSwapchainKHR *swapchain) {
    PFN_vkCreateSwapchainKHR create = __atomic_load_n(&realCreateSwapchain, __ATOMIC_ACQUIRE);
    if (!create) return VK_ERROR_INITIALIZATION_FAILED;
    if (!createInfo) return create(device, createInfo, allocator, swapchain);
    int vsyncEnabled = readVsyncPreference();
    if (vsyncEnabled < 0) {
        fprintf(stderr, "[AmethystVulkan] VSync preference unavailable; preserving requested present mode %d\n", createInfo->presentMode);
        return create(device, createInfo, allocator, swapchain);
    }
    VkPresentModeKHR selected = choosePresentMode(createInfo->presentMode, vsyncEnabled);
    VkSwapchainCreateInfoKHR adjusted;
    const VkSwapchainCreateInfoKHR *effectiveInfo = createInfo;
    uint32_t surfaceMinimum = __atomic_load_n(&surfaceMinImageCount, __ATOMIC_ACQUIRE);
    uint32_t desiredImageCount = createInfo->minImageCount;
    uint32_t surfaceMaximum = __atomic_load_n(&surfaceMaxImageCount, __ATOMIC_ACQUIRE);
    const char *lowMemoryValue = getenv("AME_LOW_MEMORY_DEVICE");
    int lowMemoryDevice = lowMemoryValue && (!strcmp(lowMemoryValue, "1") || !strcmp(lowMemoryValue, "true"));
    if (!lowMemoryDevice && selected == VK_PRESENT_MODE_FIFO_KHR && surfaceMinimum > 0 && surfaceMinimum <= 3 &&
        desiredImageCount < 3 && (surfaceMaximum == 0 || surfaceMaximum >= 3)) {
        desiredImageCount = 3;
    } else if (lowMemoryDevice && selected == VK_PRESENT_MODE_FIFO_KHR) {
        fprintf(stderr, "[AmethystVulkan] Low-memory device; preserving requested swapchain image count=%u\\n", desiredImageCount);
    }
    int adjustImageCount = desiredImageCount != createInfo->minImageCount;
    int adjustedSwapchain = selected != createInfo->presentMode || adjustImageCount;
    if (adjustedSwapchain) {
        adjusted = *createInfo;
        adjusted.presentMode = selected;
        adjusted.minImageCount = desiredImageCount;
        effectiveInfo = &adjusted;
        if (adjustImageCount) {
            fprintf(stderr, "[AmethystVulkan] Smooth FIFO buffering: requesting 3 swapchain images instead of %u (surface min=%u max=%u)\n",
                    createInfo->minImageCount, surfaceMinimum, surfaceMaximum);
        }
    }
    VkResult result = create(device, effectiveInfo, allocator, swapchain);
    if (result != VK_SUCCESS && adjustedSwapchain) {
        fprintf(stderr, "[AmethystVulkan] Adjusted swapchain failed with %d; retrying original mode=%d imageCount=%u\n", result, createInfo->presentMode, createInfo->minImageCount);
        result = create(device, createInfo, allocator, swapchain);
    }
    fprintf(stderr, "[AmethystVulkan] Swapchain requestedVSync=%s effectivePresentMode=%d requestedImages=%u effectiveImages=%u result=%d\n",
            vsyncEnabled ? "on" : "off", selected, createInfo->minImageCount, desiredImageCount, result);
    return result;
}

static PFN_vkVoidFunction wrapDeviceProc(PFN_vkVoidFunction fn, const char *name) {
    if (!fn || !name) return fn;
    if (!strcmp(name, "vkQueuePresentKHR")) {
        __atomic_store_n(&realQueuePresent, (PFN_vkQueuePresentKHR)(uintptr_t)fn, __ATOMIC_RELEASE);
        return (PFN_vkVoidFunction)wrappedQueuePresent;
    }
    if (!strcmp(name, "vkCreateSwapchainKHR")) {
        __atomic_store_n(&realCreateSwapchain, (PFN_vkCreateSwapchainKHR)(uintptr_t)fn, __ATOMIC_RELEASE);
        return (PFN_vkVoidFunction)wrappedCreateSwapchain;
    }
    return fn;
}

static PFN_vkGetPhysicalDeviceSurfaceCapabilitiesKHR realGetSurfaceCapabilities;

static VkResult VKAPI_CALL wrappedGetSurfaceCapabilities(VkPhysicalDevice physicalDevice, VkSurfaceKHR surface, VkSurfaceCapabilitiesKHR *capabilities) {
    PFN_vkGetPhysicalDeviceSurfaceCapabilitiesKHR query = __atomic_load_n(&realGetSurfaceCapabilities, __ATOMIC_ACQUIRE);
    if (!query) return VK_ERROR_INITIALIZATION_FAILED;
    VkResult result = query(physicalDevice, surface, capabilities);
    if (result == VK_SUCCESS && capabilities) {
        __atomic_store_n(&surfaceMinImageCount, capabilities->minImageCount, __ATOMIC_RELEASE);
        __atomic_store_n(&surfaceMaxImageCount, capabilities->maxImageCount, __ATOMIC_RELEASE);
        fprintf(stderr, "[AmethystVulkan] Surface image limits min=%u max=%u\n", capabilities->minImageCount, capabilities->maxImageCount);
    }
    return result;
}

static PFN_vkVoidFunction wrapInstanceProc(PFN_vkVoidFunction fn, const char *name) {
    if (fn && name && !strcmp(name, "vkGetPhysicalDeviceSurfacePresentModesKHR")) {
        __atomic_store_n(&realGetPresentModes, (PFN_vkGetPhysicalDeviceSurfacePresentModesKHR)(uintptr_t)fn, __ATOMIC_RELEASE);
        return (PFN_vkVoidFunction)wrappedGetPresentModes;
    }
    if (fn && name && !strcmp(name, "vkGetPhysicalDeviceSurfaceCapabilitiesKHR")) {
        __atomic_store_n(&realGetSurfaceCapabilities, (PFN_vkGetPhysicalDeviceSurfaceCapabilitiesKHR)(uintptr_t)fn, __ATOMIC_RELEASE);
        return (PFN_vkVoidFunction)wrappedGetSurfaceCapabilities;
    }
    return wrapDeviceProc(fn, name);
}

VK_EXPORT PFN_vkVoidFunction VKAPI_CALL vkGetDeviceProcAddr(VkDevice device, const char *name) {
    ensureDriver();
    if (!realGetDeviceProcAddr) return NULL;
    return wrapDeviceProc(realGetDeviceProcAddr(device, name), name);
}

static void *driverSymbol(const char *name) {
    return driverLib ? dlsym(driverLib, name) : NULL;
}

static char loaderAnchor;

static void loadDriver(void) {
    const char *path = getenv("AME_VULKAN_DRIVER");
    char buf[1024];

    if (!path || !*path) {
        Dl_info info;
        if (!dladdr(&loaderAnchor, &info) || !info.dli_fname) return;
        const char *slash = strrchr(info.dli_fname, '/');
        size_t dirLen = slash ? (size_t)(slash - info.dli_fname) + 1 : 0;
        const char *name = "libvulkan.dylib";
        if (dirLen + strlen(name) + 1 > sizeof(buf)) return;
        memcpy(buf, info.dli_fname, dirLen);
        strcpy(buf + dirLen, name);
        path = buf;
    }

    driverLib = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!driverLib) return;

    realCreateInstance = (PFN_vkCreateInstance)(uintptr_t)driverSymbol("vkCreateInstance");
    realEnumerateVersion = (PFN_vkEnumerateInstanceVersion)(uintptr_t)driverSymbol("vkEnumerateInstanceVersion");
    realEnumerateExtensions = (PFN_vkEnumerateInstanceExtensionProperties)(uintptr_t)driverSymbol("vkEnumerateInstanceExtensionProperties");
    realGetInstanceProcAddr = (PFN_vkGetInstanceProcAddr)(uintptr_t)driverSymbol("vkGetInstanceProcAddr");
}

static void ensureDriver(void) {
    pthread_once(&driverOnce, loadDriver);
}

VK_EXPORT VkResult VKAPI_CALL vkCreateInstance(const VkInstanceCreateInfo *createInfo, const VkAllocationCallbacks *allocator, VkInstance *instance) {
    ensureDriver();
    if (!realCreateInstance) return VK_ERROR_INITIALIZATION_FAILED;
    VkResult result = realCreateInstance(createInfo, allocator, instance);
    if (result == VK_SUCCESS && instance && *instance && realGetInstanceProcAddr) {
        realGetDeviceProcAddr = (PFN_vkGetDeviceProcAddr)(uintptr_t)realGetInstanceProcAddr(*instance, "vkGetDeviceProcAddr");
    }
    return result;
}

VK_EXPORT VkResult VKAPI_CALL vkEnumerateInstanceVersion(uint32_t *apiVersion) {
    ensureDriver();
    if (!realEnumerateVersion) return VK_ERROR_INITIALIZATION_FAILED;
    return realEnumerateVersion(apiVersion);
}

VK_EXPORT VkResult VKAPI_CALL vkEnumerateInstanceExtensionProperties(const char *layerName, uint32_t *count, VkExtensionProperties *properties) {
    ensureDriver();
    if (!realEnumerateExtensions) return VK_ERROR_INITIALIZATION_FAILED;
    return realEnumerateExtensions(layerName, count, properties);
}

VK_EXPORT VkResult VKAPI_CALL vkEnumerateInstanceLayerProperties(uint32_t *count, VkLayerProperties *properties) {
    (void)properties;
    if (!count) return VK_ERROR_INITIALIZATION_FAILED;
    *count = 0;
    return VK_SUCCESS;
}

VK_EXPORT VkResult VKAPI_CALL vkEnumerateDeviceLayerProperties(VkPhysicalDevice physicalDevice, uint32_t *count, VkLayerProperties *properties) {
    (void)physicalDevice;
    (void)properties;
    if (!count) return VK_ERROR_INITIALIZATION_FAILED;
    *count = 0;
    return VK_SUCCESS;
}

VK_EXPORT PFN_vkVoidFunction VKAPI_CALL vkGetInstanceProcAddr(VkInstance instance, const char *name) {
    ensureDriver();
    if (!name) return NULL;
    if (!strcmp(name, "vkGetDeviceProcAddr")) {
        if (realGetInstanceProcAddr) {
            realGetDeviceProcAddr = (PFN_vkGetDeviceProcAddr)(uintptr_t)realGetInstanceProcAddr(instance, name);
        }
        return (PFN_vkVoidFunction)vkGetDeviceProcAddr;
    }
    if (!strcmp(name, "vkEnumerateInstanceLayerProperties"))
        return (PFN_vkVoidFunction)vkEnumerateInstanceLayerProperties;
    if (!strcmp(name, "vkEnumerateDeviceLayerProperties"))
        return (PFN_vkVoidFunction)vkEnumerateDeviceLayerProperties;
    if (!realGetInstanceProcAddr) return NULL;
    return wrapInstanceProc(realGetInstanceProcAddr(instance, name), name);
}
