#import <Foundation/Foundation.h>
#import "SurfaceViewController.h"

#include <dlfcn.h>
#include <stdatomic.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

extern void amethystRecordRenderedFrame(void);
#include "environ.h"
#include "utils.h"

#include "bridge_tbl.h"
#include "osm_bridge.h"
#include "osmesa_internal.h"

static osmesa_library handle;
static void *osm_renderer_handle;
static __thread bool osm_current_bound;
static _Atomic bool osm_frame_pending;
static _Atomic int osm_swap_interval_value;
static pthread_mutex_t osm_context_lock = PTHREAD_MUTEX_INITIALIZER;

typedef struct osm_context_node {
    osm_render_window_t *window;
    struct osm_context_node *next;
} osm_context_node;

static osm_context_node *osm_contexts;

static void release_frame_data(void *info, const void *data, size_t size) {
    free(info);
}

static bool dlsym_OSMesa(void) {
    if (osm_renderer_handle) return true;
    const char *renderer = getenv("AME_RENDERER");
    NSString *path = [NSString stringWithFormat:@"@rpath/%s", renderer ?: ""];
    void *dl_handle = dlopen(path.UTF8String, RTLD_NOW | RTLD_GLOBAL);
    if (!dl_handle) {
        NSLog(@"OSMBridge: failed to load %@: %s", path, dlerror() ?: "unknown error");
        return false;
    }

    handle.OSMesaMakeCurrent = dlsym(dl_handle, "OSMesaMakeCurrent");
    handle.OSMesaGetCurrentContext = dlsym(dl_handle, "OSMesaGetCurrentContext");
    handle.OSMesaCreateContext = dlsym(dl_handle, "OSMesaCreateContext");
    handle.OSMesaDestroyContext = dlsym(dl_handle, "OSMesaDestroyContext");
    handle.OSMesaPixelStore = dlsym(dl_handle, "OSMesaPixelStore");
    handle.glGetString = dlsym(dl_handle, "glGetString");
    handle.glClearColor = dlsym(dl_handle, "glClearColor");
    handle.glClear = dlsym(dl_handle, "glClear");
    handle.glFinish = dlsym(dl_handle, "glFinish");

    if (!handle.OSMesaMakeCurrent || !handle.OSMesaCreateContext ||
        !handle.OSMesaDestroyContext || !handle.OSMesaPixelStore ||
        !handle.glFinish) {
        NSLog(@"OSMBridge: renderer %@ is missing required OSMesa entry points", path);
        dlclose(dl_handle);
        memset(&handle, 0, sizeof(handle));
        return false;
    }

    osm_renderer_handle = dl_handle;
    return true;
}

bool osm_init(void) {
    return dlsym_OSMesa();
}

osm_render_window_t *osm_init_context(osm_render_window_t *share) {
    osm_render_window_t *window = calloc(1, sizeof(osm_render_window_t));
    if (!window) {
        NSLog(@"OSMBridge: failed to allocate render context");
        return NULL;
    }

    window->context = handle.OSMesaCreateContext(GL_RGBA, share ? share->context : NULL);
    if (!window->context) {
        NSLog(@"OSMBridge: failed to create OSMesa context");
        free(window);
        return NULL;
    }

    osm_context_node *node = calloc(1, sizeof(osm_context_node));
    if (!node) {
        handle.OSMesaDestroyContext(window->context);
        free(window);
        return NULL;
    }

    node->window = window;
    pthread_mutex_lock(&osm_context_lock);
    node->next = osm_contexts;
    osm_contexts = node;
    pthread_mutex_unlock(&osm_context_lock);

    return window;
}

static bool osm_apply_current_ll(void) {
    if (!currentBundle) return false;
    if (windowWidth <= 0 || windowHeight <= 0) return false;

    size_t width = (size_t)windowWidth;
    size_t height = (size_t)windowHeight;
    if (width > SIZE_MAX / height || width * height > SIZE_MAX / 4) {
        NSLog(@"OSMBridge: framebuffer dimensions are too large");
        return false;
    }

    size_t bufferSize = width * height * 4;
    if (currentBundle->osm.buffer &&
        currentBundle->osm.width == width &&
        currentBundle->osm.height == height) {
        if (osm_current_bound) return true;
        if (!handle.OSMesaMakeCurrent(currentBundle->osm.context, currentBundle->osm.buffer,
                                      GL_UNSIGNED_BYTE, (GLsizei)width, (GLsizei)height)) {
            NSLog(@"OSMBridge: failed to bind the OSMesa context");
            return false;
        }
        handle.OSMesaPixelStore(OSMESA_ROW_LENGTH, (GLint)width);
        handle.OSMesaPixelStore(OSMESA_Y_UP, 0);
        osm_current_bound = true;
        return true;
    }

    void *buffer = malloc(bufferSize);
    if (!buffer) {
        NSLog(@"OSMBridge: failed to allocate %zu-byte framebuffer", bufferSize);
        return false;
    }

    if (!handle.OSMesaMakeCurrent(currentBundle->osm.context, buffer, GL_UNSIGNED_BYTE,
                                  (GLsizei)width, (GLsizei)height)) {
        NSLog(@"OSMBridge: OSMesaMakeCurrent failed for %zux%zu framebuffer", width, height);
        free(buffer);
        return false;
    }

    handle.OSMesaPixelStore(OSMESA_ROW_LENGTH, (GLint)width);
    handle.OSMesaPixelStore(OSMESA_Y_UP, 0);

    free(currentBundle->osm.buffer);
    currentBundle->osm.buffer = buffer;
    currentBundle->osm.width = (uint32_t)width;
    currentBundle->osm.height = (uint32_t)height;
    osm_current_bound = true;
    return true;
}

void osm_make_current(osm_render_window_t *bundle) {
    if (!bundle) {
        if (currentBundle && handle.OSMesaMakeCurrent) {
            handle.OSMesaMakeCurrent(NULL, NULL, 0, 0, 0);
        }
        osm_current_bound = false;
        currentBundle = NULL;
        return;
    }

    currentBundle = (basic_render_window_t *)bundle;
    if (!currentBundle->osm.color_space) {
        currentBundle->osm.color_space = CGColorSpaceCreateDeviceRGB();
    }

    if (currentBundle->osm.buffer &&
        currentBundle->osm.width == (uint32_t)windowWidth &&
        currentBundle->osm.height == (uint32_t)windowHeight) {
        if (!handle.OSMesaMakeCurrent(currentBundle->osm.context, currentBundle->osm.buffer,
                                      GL_UNSIGNED_BYTE, (GLsizei)currentBundle->osm.width,
                                      (GLsizei)currentBundle->osm.height)) {
            NSLog(@"OSMBridge: failed to restore the current OSMesa context");
            osm_current_bound = false;
        } else {
            handle.OSMesaPixelStore(OSMESA_ROW_LENGTH, (GLint)currentBundle->osm.width);
            handle.OSMesaPixelStore(OSMESA_Y_UP, 0);
            osm_current_bound = true;
        }
        return;
    }

    osm_apply_current_ll();
}

void osm_swap_buffers(void) {
    pojavWaitForAppForeground();
    if (!currentBundle || !osm_apply_current_ll()) return;
    int interval = atomic_load(&osm_swap_interval_value);
    if (atomic_exchange(&osm_frame_pending, true)) {
        amethystWaitForDisplayRefresh(interval);
        return;
    }

    handle.glFinish();

    size_t width = currentBundle->osm.width;
    size_t height = currentBundle->osm.height;
    size_t byteCount = width * height * 4;
    void *frameData = malloc(byteCount);
    if (!frameData) {
        atomic_store(&osm_frame_pending, false);
        amethystWaitForDisplayRefresh(interval);
        return;
    }

    memcpy(frameData, currentBundle->osm.buffer, byteCount);
    CGColorSpaceRef colorSpace = currentBundle->osm.color_space
        ? CGColorSpaceRetain(currentBundle->osm.color_space)
        : NULL;
    if (!colorSpace) {
        free(frameData);
        atomic_store(&osm_frame_pending, false);
        amethystWaitForDisplayRefresh(interval);
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        CGDataProviderRef provider = CGDataProviderCreateWithData(frameData, frameData, byteCount,
                                                                  release_frame_data);
        if (!provider) {
            free(frameData);
            CGColorSpaceRelease(colorSpace);
            atomic_store(&osm_frame_pending, false);
            return;
        }

        CGImageRef bitmap = CGImageCreate(width, height, 8, 32, 4 * width, colorSpace,
                                          kCGImageAlphaNoneSkipLast | kCGBitmapByteOrderDefault,
                                          provider, NULL, FALSE, kCGRenderingIntentDefault);
        CGColorSpaceRelease(colorSpace);

        if (bitmap) {
            CALayer *layer = SurfaceViewController.surface.layer;
            if (layer) {
                layer.contents = (__bridge id)bitmap;
                amethystRecordRenderedFrame();
            }
            CGImageRelease(bitmap);
        }

        CGDataProviderRelease(provider);
        atomic_store(&osm_frame_pending, false);
    });
    amethystWaitForDisplayRefresh(interval);
}

void osm_swap_interval(int swapInterval) {
    atomic_store(&osm_swap_interval_value, MAX(0, swapInterval));
}

void osm_terminate(void) {
    if (currentBundle && handle.OSMesaMakeCurrent) {
        handle.OSMesaMakeCurrent(NULL, NULL, 0, 0, 0);
    }
    osm_current_bound = false;
    currentBundle = NULL;

    pthread_mutex_lock(&osm_context_lock);
    osm_context_node *node = osm_contexts;
    osm_contexts = NULL;
    while (node) {
        osm_context_node *next = node->next;
        osm_render_window_t *window = node->window;
        if (window->context && handle.OSMesaDestroyContext) {
            handle.OSMesaDestroyContext(window->context);
        }
        if (window->buffer) free(window->buffer);
        if (window->color_space) CGColorSpaceRelease(window->color_space);
        free(window);
        free(node);
        node = next;
    }
    pthread_mutex_unlock(&osm_context_lock);
}

void set_osm_bridge_tbl(void) {
    const char *vsyncPreference = getenv("AME_VSYNC");
    int defaultSwapInterval = (!vsyncPreference || (strcmp(vsyncPreference, "0") != 0 && strcmp(vsyncPreference, "false") != 0)) ? 1 : 0;
    atomic_store(&osm_swap_interval_value, defaultSwapInterval);
    NSLog(@"OSMesaBridge: default Minecraft VSync interval %d", defaultSwapInterval);
    br_init = osm_init;
    br_init_context = (br_init_context_t)osm_init_context;
    br_make_current = (br_make_current_t)osm_make_current;
    br_swap_buffers = osm_swap_buffers;
    br_swap_interval = osm_swap_interval;
    br_terminate = osm_terminate;
}
