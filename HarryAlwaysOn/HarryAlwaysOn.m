#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dispatch/dispatch.h>

static dispatch_source_t timer;
static BOOL useCancel, reportedMissing, reportedActive;
static SEL Selector(const char *name) { return sel_registerName(name); }
static BOOL Has(id object, SEL selector) { return object && [object respondsToSelector:selector]; }
static id SendObject(id object, SEL selector) { return ((id (*)(id, SEL))objc_msgSend)(object, selector); }
static BOOL SendBool(id object, SEL selector) { return ((BOOL (*)(id, SEL))objc_msgSend)(object, selector); }
static void SendVoid(id object, SEL selector) { ((void (*)(id, SEL))objc_msgSend)(object, selector); }

static BOOL ScreenIsOn(id controller) {
    SEL on = Selector("screenIsOn"), off = Selector("screenIsOff");
    if (Has(controller, on)) return SendBool(controller, on);
    if (Has(controller, off)) return !SendBool(controller, off);
    return NO;
}

static void Tick(void) {
    @autoreleasepool {
        id springBoard = [UIApplication sharedApplication];
        SEL locked = Selector("isLocked");
        Class cls = NSClassFromString(@"SBBacklightController");
        SEL shared = Selector("sharedInstance");
        if (!Has(springBoard, locked) || !Has(cls, shared)) {
            if (!reportedMissing) { NSLog(@"[HarryAlwaysOn] Lock state selectors unavailable"); reportedMissing = YES; }
            return;
        }
        if (!SendBool(springBoard, locked)) return;
        id controller = SendObject(cls, shared);
        if (!controller) return;
        SEL reset = Selector("resetLockScreenIdleTimer");
        SEL cancel = Selector("cancelLockScreenIdleTimer");
        if ((!Has(controller, Selector("screenIsOn")) && !Has(controller, Selector("screenIsOff"))) ||
            (!Has(controller, reset) && !Has(controller, cancel))) {
            if (!reportedMissing) { NSLog(@"[HarryAlwaysOn] Required backlight selectors unavailable"); reportedMissing = YES; }
            return;
        }
        if (!ScreenIsOn(controller)) return;
        SEL operation = ((useCancel || !Has(controller, reset)) && Has(controller, cancel)) ? cancel : reset;
        if (!Has(controller, operation)) return;
        SendVoid(controller, operation);
        if (!reportedActive) { NSLog(@"[HarryAlwaysOn] Active: %@", NSStringFromSelector(operation)); reportedActive = YES; }
    }
}

__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        if (![[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@"com.apple.springboard"]) return;
        if (![[[UIDevice currentDevice] systemVersion] hasPrefix:@"9."]) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.ryuuranger.harryalwayson.plist"];
            if (prefs[@"Enabled"] && ![prefs[@"Enabled"] boolValue]) return;
            useCancel = [prefs[@"UseCancel"] boolValue];
            timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
            if (!timer) return;
            dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), 2 * NSEC_PER_SEC, NSEC_PER_SEC / 5);
            dispatch_source_set_event_handler(timer, ^{ Tick(); });
            dispatch_resume(timer);
            NSLog(@"[HarryAlwaysOn] Loaded (experimental iOS 9)");
        });
    }
}
