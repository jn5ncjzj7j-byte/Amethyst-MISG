#import "FrameGenerationSupport.h"
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>
#import <objc/message.h>
#import <objc/runtime.h>

@implementation FrameGenerationSupport

+ (BOOL)isSupported {
    if (@available(iOS 18.0, *)) {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        Class descriptorClass = NSClassFromString(@"MTLFXFrameInterpolatorDescriptor");
        SEL selector = NSSelectorFromString(@"supportsDevice:");
        if (!device || !descriptorClass || ![descriptorClass respondsToSelector:selector]) return NO;
        BOOL (*supportsDevice)(id, SEL, id) = (BOOL (*)(id, SEL, id))objc_msgSend;
        return supportsDevice(descriptorClass, selector, device);
    }
    return NO;
}

+ (void)logDeviceSupport {
    if (@available(iOS 18.0, *)) {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device) {
            NSLog(@"[FrameGen] No default Metal device is available");
            return;
        }
        BOOL supported = [self isSupported];
        NSLog(@"[FrameGen] Metal device: %@", device.name);
        NSLog(@"[FrameGen] MetalFX frame interpolation API available: %@", NSClassFromString(@"MTLFXFrameInterpolatorDescriptor") ? @"YES" : @"NO");
        NSLog(@"[FrameGen] MetalFX frame interpolation support: %@", supported ? @"YES" : @"NO");
        return;
    }
    NSLog(@"[FrameGen] MetalFX frame interpolation requires iOS 18.0 or later");
}

@end
