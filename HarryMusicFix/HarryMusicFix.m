#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <dlfcn.h>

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
static UIImageView *thumbnail;
static UIImage *currentArtwork;
static BOOL requestPending;
static CFTimeInterval lastRequest;
typedef void (*NowPlayingInfoFn)(dispatch_queue_t, void (^)(CFDictionaryRef));
static NowPlayingInfoFn nowPlayingInfo;
static UIImage *artFromInfo(id info) {
    if(![info isKindOfClass:[NSDictionary class]])return nil;
    for(id key in info) {
        if(![key isKindOfClass:[NSString class]] || [key rangeOfString:@"artwork" options:NSCaseInsensitiveSearch].location==NSNotFound)continue;
        id value=info[key];
        if([value isKindOfClass:[NSData class]]) { UIImage *im=[UIImage imageWithData:value];if(im)return im; }
        if([value isKindOfClass:[UIImage class]])return value;
    }
    return nil;
}
static void refreshArtwork(void) {
    if(!nowPlayingInfo || requestPending || CFAbsoluteTimeGetCurrent()-lastRequest<2.0)return;
    lastRequest=CFAbsoluteTimeGetCurrent(); requestPending=YES;
    nowPlayingInfo(dispatch_get_main_queue(), ^(CFDictionaryRef info) {
        requestPending=NO;
        NSDictionary *d=(__bridge NSDictionary *)info;
        currentArtwork=artFromInfo(d);
    });
}
static UIImage *findArtwork(UIView *v, NSUInteger depth) {
    if(!v || depth>12)return nil;
    if([v isKindOfClass:[UIImageView class]]) {
        UIImage *im=((UIImageView *)v).image;
        if(im && im.size.width>=100 && im.size.height>=100 &&
           fabs(im.size.width/im.size.height-1)<0.2)return im;
    }
    for(UIView *child in v.subviews){UIImage *im=findArtwork(child,depth+1);if(im)return im;}
    return nil;
}
static __weak UIView *dimRoot;
static void setDimRoot(UIView *root) {
    SEL sel=NSSelectorFromString(@"setDimmingOverlaysHiddenForZoomDown:forRequestor:");
    if(dimRoot!=root && [dimRoot respondsToSelector:sel])((void(*)(id,SEL,BOOL,id))objc_msgSend)(dimRoot,sel,NO,@"HarryMusicFix");
    dimRoot=root;
    if([root respondsToSelector:sel])((void(*)(id,SEL,BOOL,id))objc_msgSend)(root,sel,YES,@"HarryMusicFix");
}
static CGRect playerRect(UIView *controls, UIView *root) {
    CGRect f=[controls convertRect:controls.bounds toView:root];
    // On iPad the media view often spans the whole screen although its content is narrow.
    if(f.size.width>root.bounds.size.width*0.75) {
        CGFloat w=MIN(400.0,root.bounds.size.width*0.48);
        f.origin.x+=(f.size.width-w)/2;f.size.width=w;
    }
    return f;
}
static __weak UIView *moved;
static CGRect originalFrame, lastFrame;
static void restorePosition(void) {
    UIView *v=moved;
    if(v && CGRectEqualToRect(v.frame,lastFrame))v.frame=originalFrame;
    moved=nil;
}
static BOOL applying;
static void apply(void);
static void (*originalLayout)(id,SEL);
static void layoutHook(id obj,SEL sel) {
    originalLayout(obj,sel);
    if(!applying && [NSThread isMainThread])apply();
}
static BOOL activeWallpaper;
static void (*originalAlpha)(id,SEL,double);
static void alphaHook(id obj,SEL sel,double alpha) {
    id manager=get(NSClassFromString(@"SBLockScreenManager"),@"sharedInstance");
    id c=get(manager,@"lockScreenViewController");
    UIView *v=view(get(c,@"lockScreenView"));
    BOOL scope=activeWallpaper && v.window && v.bounds.size.width>v.bounds.size.height && flag(c,@"isShowingMediaControls") && !flag(c,@"isPasscodeLockVisible") && !flag(v,@"isScrolling");
    originalAlpha(obj,sel,scope?1.0:alpha);
}
static void applyInner(void) {
    NSMutableSet *keep=[NSMutableSet set];
    id manager=get(NSClassFromString(@"SBLockScreenManager"),@"sharedInstance");
    id controller=get(manager,@"lockScreenViewController");
    UIView *root=view(get(controller,@"lockScreenView"));
    UIView *controls=view(get(root,@"mediaControlsView"));
    UIView *container=view(iv(root,"_mediaControlsContainerView"));
    BOOL active=root.window && !root.hidden && root.bounds.size.width>root.bounds.size.height &&
        flag(controller,@"isShowingMediaControls") && !flag(controller,@"isPasscodeLockVisible") &&
        !flag(root,@"isScrolling") && !flag(root,@"mediaControlsHidden") && controls && !controls.hidden;
    activeWallpaper=active;
    if(!active){restorePosition();[thumbnail removeFromSuperview];thumbnail=nil;restore(keep);return;}
    refreshArtwork();
    id media=get(NSClassFromString(@"SBMediaController"),@"sharedInstance");
    UIImage *nativeArtwork=artFromInfo(get(media,@"_nowPlayingInfo"));
    id now=iv(controller,"_nowPlayingController");
    UIImage *artwork=nativeArtwork?:currentArtwork;
    if(!artwork && flag(now,@"isNowPlayingPluginActive"))artwork=findArtwork(view(iv(root,"_pluginView")),0);
    id wallpaper=get(NSClassFromString(@"SBWallpaperController"),@"sharedInstance");
    SEL alphaSel=NSSelectorFromString(@"setLockscreenOnlyWallpaperAlpha:");
    if([wallpaper respondsToSelector:alphaSel])((void(*)(id,SEL,double))objc_msgSend)(wallpaper,alphaSel,1.0);
    UIView *target=controls;
    if(target.superview && !target.hidden && target.bounds.size.height>0) {
        if(moved!=target){restorePosition();moved=target;originalFrame=target.frame;}
        else if(!CGRectEqualToRect(target.frame,lastFrame)) originalFrame=target.frame;
        CGRect current=[target convertRect:target.bounds toView:root];
        CGRect visible=playerRect(controls,root);
        CGFloat size=90, gap=20;
        BOOL show=artwork && visible.size.width>0 && visible.size.width+size+gap<=root.bounds.size.width-24;
        CGFloat desiredX=(root.bounds.origin.x+root.bounds.size.width/2)+(show?(size+gap)/2:0);
        CGFloat dx=desiredX-(visible.origin.x+visible.size.width/2);
        CGFloat dy=CGRectGetMaxY(root.bounds)-28-CGRectGetMaxY(visible);
        if(show && visible.size.height<size)dy-= (size-visible.size.height)/2;
        if(fabs(dx)>0.5 || fabs(dy)>0.5) {
            CGPoint p=[root convertPoint:CGPointZero toView:target.superview];
            CGPoint q=[root convertPoint:CGPointMake(dx,dy) toView:target.superview];
            CGRect f=target.frame; f.origin.x+=q.x-p.x; f.origin.y+=q.y-p.y; target.frame=f;
        }
        lastFrame=target.frame;
        if(show) {
            if(!thumbnail){thumbnail=[[UIImageView alloc] init];thumbnail.contentMode=UIViewContentModeScaleAspectFill;thumbnail.clipsToBounds=YES;thumbnail.userInteractionEnabled=NO;
                // Use KVC to avoid linking the legacy QuartzCore stub.
                [[thumbnail valueForKey:@"layer"] setValue:@6 forKey:@"cornerRadius"];
            }
            if(thumbnail.superview!=target.superview)[target.superview addSubview:thumbnail];
            CGRect player=playerRect(controls,root);
            CGRect picture=CGRectMake(player.origin.x-gap-size,(player.origin.y+player.size.height/2)-size/2,size,size);
            thumbnail.frame=[root convertRect:picture toView:target.superview];
            thumbnail.image=artwork; thumbnail.hidden=NO;
        } else { [thumbnail removeFromSuperview];thumbnail=nil; }
    } else { [thumbnail removeFromSuperview];thumbnail=nil; }
    if(flag(now,@"isNowPlayingPluginActive")) {
        UIView *art=view(iv(root,"_pluginView"));
        UIView *bg=view(get(root,@"pluginBackgroundView"));
        if(art && art!=target && ![target isDescendantOfView:art]) hide(art,keep);
        if(bg && bg!=target && ![target isDescendantOfView:bg]) hide(bg,keep);
    }
    hide(view(iv(root,"_wallpaperBlurView")),keep);
    restore(keep);
}
static void apply(void) {
    if(applying)return;
    applying=YES; applyInner(); applying=NO;
}
__attribute__((constructor)) static void start(void) {
    if(![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.apple.springboard"] ||
       ![[UIDevice currentDevice].systemVersion hasPrefix:@"9."])return;
    dispatch_async(dispatch_get_main_queue(), ^{
        hiddenViews=[NSMapTable weakToStrongObjectsMapTable];
        Class cls=NSClassFromString(@"SBLockScreenView");
        Method m=class_getInstanceMethod(cls,NSSelectorFromString(@"_layoutMediaControlsView"));
        if(m)originalLayout=(void(*)(id,SEL))method_setImplementation(m,(IMP)layoutHook);
        Class wc=NSClassFromString(@"SBWallpaperController");
        Method am=class_getInstanceMethod(wc,NSSelectorFromString(@"setLockscreenOnlyWallpaperAlpha:"));
        if(am)originalAlpha=(void(*)(id,SEL,double))method_setImplementation(am,(IMP)alphaHook);
        void *handle=dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",RTLD_LAZY);
        if(handle)nowPlayingInfo=(NowPlayingInfoFn)dlsym(handle,"MRMediaRemoteGetNowPlayingInfo");
        static dispatch_source_t timer;
        timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
        dispatch_source_set_timer(timer,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/2),NSEC_PER_SEC/2,NSEC_PER_SEC/10);
        dispatch_source_set_event_handler(timer,^{ @autoreleasepool { apply(); } });
        dispatch_resume(timer);
    });
}
