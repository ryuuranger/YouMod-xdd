#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

static id get(id o, NSString *name) {
    SEL s=NSSelectorFromString(name);
    return o && [o respondsToSelector:s] ? ((id(*)(id,SEL))objc_msgSend)(o,s) : nil;
}
static BOOL flag(id o, NSString *name) {
    SEL s=NSSelectorFromString(name);
    return o && [o respondsToSelector:s] && ((BOOL(*)(id,SEL))objc_msgSend)(o,s);
}
static id iv(id o,const char *name) {
    Ivar i=o?class_getInstanceVariable([o class],name):NULL;
    return i?object_getIvar(o,i):nil;
}
static UIView *view(id o) { return [o isKindOfClass:[UIView class]]?o:nil; }
static NSMapTable *hiddenViews;
static void hide(UIView *v, NSMutableSet *keep) {
    if(!v)return;
    [keep addObject:v];
    if(![hiddenViews objectForKey:v]) [hiddenViews setObject:@(v.hidden) forKey:v];
    if(!v.hidden)v.hidden=YES;
}
static void restore(NSMutableSet *keep) {
    for(UIView *v in [[hiddenViews keyEnumerator] allObjects]) {
        if(![keep containsObject:v]) { v.hidden=[[hiddenViews objectForKey:v] boolValue]; [hiddenViews removeObjectForKey:v]; }
    }
}
static __weak UIView *moved;
static CGRect originalFrame, lastFrame;
static void restorePosition(void) {
    UIView *v=moved;
    if(v && CGRectEqualToRect(v.frame,lastFrame))v.frame=originalFrame;
    moved=nil;
}
static void apply(void) {
    NSMutableSet *keep=[NSMutableSet set];
    id manager=get(NSClassFromString(@"SBLockScreenManager"),@"sharedInstance");
    id controller=get(manager,@"lockScreenViewController");
    UIView *root=view(get(controller,@"lockScreenView"));
    UIView *controls=view(get(root,@"mediaControlsView"));
    UIView *container=view(iv(root,"_mediaControlsContainerView"));
    BOOL active=root.window && !root.hidden && root.bounds.size.width>root.bounds.size.height &&
        flag(controller,@"isShowingMediaControls") && !flag(controller,@"isPasscodeLockVisible") &&
        !flag(root,@"isScrolling") && !flag(root,@"mediaControlsHidden") && controls && !controls.hidden;
    if(!active){restorePosition();restore(keep);return;}
    UIView *target=container?:controls;
    if(target.superview && !target.hidden && target.bounds.size.height>0) {
        if(moved!=target){restorePosition();moved=target;originalFrame=target.frame;}
        else if(!CGRectEqualToRect(target.frame,lastFrame)) originalFrame=target.frame;
        CGRect current=[target convertRect:target.bounds toView:root];
        CGFloat dy=CGRectGetMaxY(root.bounds)-28-CGRectGetMaxY(current);
        if(fabs(dy)>0.5) {
            CGPoint p=[root convertPoint:CGPointZero toView:target.superview];
            CGPoint q=[root convertPoint:CGPointMake(0,dy) toView:target.superview];
            CGRect f=target.frame; f.origin.x+=q.x-p.x; f.origin.y+=q.y-p.y; target.frame=f;
        }
        lastFrame=target.frame;
    }
    id now=iv(controller,"_nowPlayingController");
    if(flag(now,@"isNowPlayingPluginActive")) {
        UIView *art=view(iv(root,"_pluginView"));
        UIView *bg=view(get(root,@"pluginBackgroundView"));
        if(art && art!=target && ![target isDescendantOfView:art]) hide(art,keep);
        if(bg && bg!=target && ![target isDescendantOfView:bg]) hide(bg,keep);
    }
    hide(view(iv(root,"_wallpaperBlurView")),keep);
    restore(keep);
}
__attribute__((constructor)) static void start(void) {
    if(![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.apple.springboard"] ||
       ![[UIDevice currentDevice].systemVersion hasPrefix:@"9."])return;
    dispatch_async(dispatch_get_main_queue(), ^{
        hiddenViews=[NSMapTable weakToStrongObjectsMapTable];
        static dispatch_source_t timer;
        timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
        dispatch_source_set_timer(timer,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/2),NSEC_PER_SEC/2,NSEC_PER_SEC/10);
        dispatch_source_set_event_handler(timer,^{ @autoreleasepool { apply(); } });
        dispatch_resume(timer);
    });
}
