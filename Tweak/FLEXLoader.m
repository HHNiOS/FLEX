// language: Objective-C, file: Tweak/FLEXLoader.m, target: iOS 12+ (arm64, Rootful & Rootless)
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <objc/message.h>

static const void *kFLEXGestureKey = &kFLEXGestureKey;

@interface FLEXGestureTarget : NSObject
+ (instancetype)sharedTarget;
- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture;
@end

@implementation FLEXGestureTarget

+ (instancetype)sharedTarget {
    static FLEXGestureTarget *target = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        target = [FLEXGestureTarget new];
    });
    return target;
}

+ (BOOL)ensureFLEXLoaded {
    static BOOL loaded = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (NSClassFromString(@"FLEXManager") != Nil) {
            loaded = YES;
            return;
        }
        const char *paths[] = {
            "/var/jb/Library/Frameworks/FLEX.framework/FLEX",
            "/Library/Frameworks/FLEX.framework/FLEX"
        };
        for (size_t i = 0; i < sizeof(paths) / sizeof(paths[0]); i++) {
            if (dlopen(paths[i], RTLD_NOW | RTLD_GLOBAL) != NULL) {
                loaded = (NSClassFromString(@"FLEXManager") != Nil);
                if (loaded) break;
            }
        }
    });
    return loaded;
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) {
        return;
    }
    if (![FLEXGestureTarget ensureFLEXLoaded]) {
        return;
    }
    Class flexManagerCls = NSClassFromString(@"FLEXManager");
    SEL sharedSel = NSSelectorFromString(@"sharedManager");
    SEL toggleSel = NSSelectorFromString(@"toggleExplorer");
    if (flexManagerCls && [flexManagerCls respondsToSelector:sharedSel]) {
        id manager = ((id (*)(id, SEL))objc_msgSend)(flexManagerCls, sharedSel);
        if (manager && [manager respondsToSelector:toggleSel]) {
            ((void (*)(id, SEL))objc_msgSend)(manager, toggleSel);
        }
    }
}

@end

static UIWindow *FLEXActiveKeyWindow(void) {
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (scene.activationState != UISceneActivationStateForegroundActive) {
                continue;
            }
            if (![scene isKindOfClass:[UIWindowScene class]]) {
                continue;
            }
            UIWindowScene *windowScene = (UIWindowScene *)scene;
            for (UIWindow *window in windowScene.windows) {
                if (window.isKeyWindow) {
                    return window;
                }
            }
            if (windowScene.windows.firstObject) {
                return windowScene.windows.firstObject;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return UIApplication.sharedApplication.keyWindow ?: UIApplication.sharedApplication.windows.firstObject;
#pragma clang diagnostic pop
}

static void FLEXAttachGestureIfNeeded(void) {
    UIWindow *window = FLEXActiveKeyWindow();
    if (!window) {
        return;
    }
    if (objc_getAssociatedObject(window, kFLEXGestureKey) != nil) {
        return;
    }
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc]
        initWithTarget:[FLEXGestureTarget sharedTarget]
                action:@selector(handleLongPress:)];
    press.numberOfTouchesRequired = 3;
    press.minimumPressDuration = 0.5;
    press.cancelsTouchesInView = NO;
    [window addGestureRecognizer:press];
    objc_setAssociatedObject(window, kFLEXGestureKey, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

__attribute__((constructor))
static void FLEXLoaderInit(void) {
    @autoreleasepool {
        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
            FLEXAttachGestureIfNeeded();
        }];
    }
}
