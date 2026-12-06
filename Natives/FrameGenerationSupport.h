#pragma once

#import <Foundation/Foundation.h>

@interface FrameGenerationSupport : NSObject

+ (BOOL)isSupported;
+ (void)logDeviceSupport;

@end
