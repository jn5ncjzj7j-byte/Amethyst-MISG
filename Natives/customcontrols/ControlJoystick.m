#import "ControlJoystick.h"
#import "CustomControlsUtils.h"
#import "../input/ControllerInput.h"
#import "../UIKit+hook.h"
#import "../utils.h"
#include "../glfw_keycodes.h"

#define DIRECTION_EAST 0
#define DIRECTION_NORTH_EAST 1
#define DIRECTION_NORTH 2
#define DIRECTION_NORTH_WEST 3
#define DIRECTION_WEST 4
#define DIRECTION_SOUTH_WEST 5
#define DIRECTION_SOUTH 6
#define DIRECTION_SOUTH_EAST 7

extern BOOL leftShiftHeld;
extern CGFloat lastXValue;
extern CGFloat lastYValue;

NSMutableDictionary* createButton(NSString* name, int* keycodes, NSString* dynamicX, NSString* dynamicY, CGFloat width, CGFloat height);

@interface ControlJoystick()
@property(nonatomic) UIView *background, *thumb;
@property(nonatomic) UIButton *fwdLockView;
@property(nonatomic) CGPoint mCenter;
@property(nonatomic, weak) UITouch *activeTouch;
@property(nonatomic) NSInteger lastDirection;
@end

@implementation ControlJoystick

+ (id)buttonWithProperties:(NSMutableDictionary *)propArray {
    ControlJoystick *instance = [super buttonWithProperties:propArray];
    instance.clipsToBounds = NO;
    instance.background = [UIView new];
    instance.thumb = [UIView new];
    instance.thumb.backgroundColor = UIColor.blackColor;
    instance.lastDirection = -2;
    [instance addSubview:instance.background];
    [instance addSubview:instance.thumb];

    if (!isControlModifiable && [propArray[@"forwardLock"] boolValue]) {
        instance.fwdLockView = [UIButton buttonWithType:UIButtonTypeCustom];
        instance.fwdLockView.hidden = YES;
        instance.fwdLockView.imageEdgeInsets = UIEdgeInsetsMake(4, 4, 4, 4);
        instance.fwdLockView.tintColor = UIColor.whiteColor;
        instance.fwdLockView.userInteractionEnabled = NO;
        [instance addSubview:instance.fwdLockView];
    }

    return instance;
}

- (void)cancelActiveInput {
    self.activeTouch = nil;
    lastXValue = 0;
    lastYValue = 0;
    self.thumb.center = self.mCenter;
    self.fwdLockView.hidden = YES;
    CallbackBridge_nativeSendKey(GLFW_KEY_W, 0, 0, 0);
    CallbackBridge_nativeSendKey(GLFW_KEY_A, 0, 0, 0);
    CallbackBridge_nativeSendKey(GLFW_KEY_S, 0, 0, 0);
    CallbackBridge_nativeSendKey(GLFW_KEY_D, 0, 0, 0);
    self.lastDirection = -2;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (isControlModifiable || self.activeTouch) return;
    UITouch *touch = touches.anyObject;
    if (!touch) return;
    self.activeTouch = touch;
    if (touch.view == self) self.thumb.center = [touch locationInView:self];
    if (isGrabbing && self.fwdLockView) self.fwdLockView.center = CGPointMake(self.mCenter.x, -self.mCenter.y);
    [self processTouch:touch];
}

- (void)processTouch:(UITouch *)touch {
    CGPoint center = [touch locationInView:self];
    CGFloat dirX = center.x - self.mCenter.x;
    CGFloat dirY = center.y - self.mCenter.y;
    CGFloat radius = hypot(dirX, dirY);
    CGFloat maxRadius = MAX(1.0, MIN(self.mCenter.x, self.mCenter.y) - self.thumb.frame.size.width / 2.0);
    if (radius > maxRadius) {
        center.x = dirX * maxRadius / radius + self.mCenter.x;
        center.y = dirY * maxRadius / radius + self.mCenter.y;
    }
    self.thumb.center = center;
    CGFloat deadzone = 0.35;
    if (!isGrabbing || radius >= maxRadius * deadzone) {
        [self callbackMoveX:((center.x / MAX(1.0, self.frame.size.width)) * 2.0 - 1.0)
                          Y:((-center.y / MAX(1.0, self.frame.size.height)) * 2.0 + 1.0)];
    } else {
        [self callbackMoveX:0 Y:0];
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (isControlModifiable || !self.activeTouch) return;
    UITouch *active = nil;
    for (UITouch *touch in touches) if (touch == self.activeTouch) { active = touch; break; }
    if (!active) return;
    NSArray<UITouch *> *samples = [event coalescedTouchesForTouch:active];
    if (samples.count) {
        for (UITouch *sample in samples) [self processTouch:sample];
    } else {
        [self processTouch:active];
    }
}

- (void)finishActiveTouch:(NSSet<UITouch *> *)touches {
    if (!self.activeTouch) return;
    BOOL ended = NO;
    CGPoint location = CGPointZero;
    for (UITouch *touch in touches) {
        if (touch == self.activeTouch) {
            ended = YES;
            location = [touch locationInView:self];
            break;
        }
    }
    if (!ended) return;
    self.activeTouch = nil;
    lastXValue = lastYValue = 0;
    if (isGrabbing && self.fwdLockView && CGRectContainsPoint(self.fwdLockView.frame, location)) {
        self.fwdLockView.center = self.thumb.center;
    } else {
        self.thumb.center = self.mCenter;
        [self callbackMoveX:0 Y:0];
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (isControlModifiable) return;
    [self finishActiveTouch:touches];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (isControlModifiable || ![touches containsObject:self.activeTouch]) return;
    [self finishActiveTouch:touches];
    self.thumb.center = self.mCenter;
    self.fwdLockView.hidden = YES;
}

- (void)callbackMoveX:(CGFloat)xValue Y:(CGFloat)yValue {
    if (!isGrabbing) {
        lastXValue = xValue;
        lastYValue = yValue;
        return;
    }

    NSInteger direction = -1;
    if (fabs(xValue) > 0.001 || fabs(yValue) > 0.001) {
        CGFloat degree = atan2(yValue, xValue) * (180.0 / M_PI);
        if (degree < 0) degree += 360.0;
        direction = (NSInteger)floor((degree + 22.5) / 45.0) % 8;
    }
    if (self.lastDirection == direction) return;

    int mod = leftShiftHeld ? GLFW_MOD_SHIFT : 0;
    BOOL north = direction == DIRECTION_NORTH || direction == DIRECTION_NORTH_EAST || direction == DIRECTION_NORTH_WEST;
    BOOL west = direction == DIRECTION_NORTH_WEST || direction == DIRECTION_WEST || direction == DIRECTION_SOUTH_WEST;
    BOOL south = direction == DIRECTION_SOUTH_WEST || direction == DIRECTION_SOUTH || direction == DIRECTION_SOUTH_EAST;
    BOOL east = direction == DIRECTION_SOUTH_EAST || direction == DIRECTION_EAST || direction == DIRECTION_NORTH_EAST;

    CallbackBridge_nativeSendKey(GLFW_KEY_W, 0, north, mod);
    CallbackBridge_nativeSendKey(GLFW_KEY_A, 0, west, mod);
    CallbackBridge_nativeSendKey(GLFW_KEY_S, 0, south, mod);
    CallbackBridge_nativeSendKey(GLFW_KEY_D, 0, east, mod);

    self.fwdLockView.hidden = direction != DIRECTION_NORTH;
    self.lastDirection = direction;
}

- (void)setFrame:(CGRect)frame {
    if (self.frame.size.width != frame.size.width) {
        frame.size.height = frame.size.width;
    } else if (self.frame.size.height != frame.size.height) {
        frame.size.width = frame.size.height;
    }

    [super setFrame:frame];
    self.mCenter = CGPointMake(frame.size.width / 2.0, frame.size.height / 2.0);
    CGFloat minSize = MIN(frame.size.width, frame.size.height);

    self.fwdLockView.frame = CGRectMake(0, 0, minSize / 4.0, minSize / 4.0);
    [self.fwdLockView setImage:[UIImage systemImageNamed:@"lock"] forState:UIControlStateNormal];
    self.fwdLockView.layer.cornerRadius = self.fwdLockView.frame.size.width / 2.0;

    self.thumb.frame = CGRectMake(0, 0, minSize / 4.0, minSize / 4.0);
    self.thumb.center = self.mCenter;
    self.thumb.layer.cornerRadius = self.thumb.frame.size.width / 2.0;

    CGFloat bgSize = minSize - self.thumb.frame.size.width + self.background.layer.borderWidth / 2.0;
    self.background.frame = CGRectMake(0, 0, bgSize, bgSize);
    self.background.layer.cornerRadius = bgSize / 2.0;
    self.background.center = self.mCenter;
}

- (void)update {
    NSAssert(self.superview != nil, @"should not be nil");

    self.displayInGame = [self.properties[@"displayInGame"] boolValue];
    self.displayInMenu = [self.properties[@"displayInMenu"] boolValue];
    [self preProcessProperties];

    NSString *propDynamicX = (NSString *)self.properties[@"dynamicX"];
    NSString *propDynamicY = (NSString *)self.properties[@"dynamicY"];
    CGFloat propW = [self.properties[@"width"] floatValue];
    CGFloat propH = [self.properties[@"height"] floatValue];
    float propStrokeWidth = [self.properties[@"strokeWidth"] floatValue];
    int propBackgroundColor = [self.properties[@"bgColor"] intValue];
    int propStrokeColor = [self.properties[@"strokeColor"] intValue];

    self.background.backgroundColor = self.fwdLockView.backgroundColor = convertARGB2UIColor(propBackgroundColor);
    self.background.layer.borderColor = [convertARGB2UIColor(propStrokeColor) CGColor];
    self.background.layer.borderWidth = propStrokeWidth + 1;

    CGFloat propX = [self calculateDynamicPos:propDynamicX];
    CGFloat propY = [self calculateDynamicPos:propDynamicY];

    self.frame = CGRectMake(propX, propY, propW, propH);
    self.alpha = [self.properties[@"opacity"] floatValue];
    self.alpha = MAX(self.alpha, isControlModifiable ? 0.1 : 0.01);
    self.layer.cornerRadius = MIN(self.frame.size.width, self.frame.size.height) / 2.0;
}

@end
