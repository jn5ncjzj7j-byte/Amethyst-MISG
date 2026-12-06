#import "FrameGenerationSupport.h"
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>

@implementation FrameGenerationSupport

+ (BOOL)isSupported {
    if (@available(iOS 18.0, *)) {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device) return NO;
        return [MTLFXFrameInterpolatorDescriptor supportsDevice:device];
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
        BOOL supported = [MTLFXFrameInterpolatorDescriptor supportsDevice:device];
        NSLog(@"[FrameGen] Metal device: %@", device.name);
        NSLog(@"[FrameGen] MetalFX frame interpolation support: %@", supported ? @"YES" : @"NO");
        return;
    }
    NSLog(@"[FrameGen] MetalFX frame interpolation requires iOS 18.0 or later");
}

@end
