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
        if([value isKindOfClass:[NSData class]]) { UIImage *im=[UIImage imageWithData:value]; if(im)return im; }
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
static __weak UIView *moved;
static CGRect originalFrame, lastFrame;
static void restorePosition(void) {
    UIView *v=moved;
    if(v && CGRectEqualToRect(v.frame,lastFrame))v.frame=originalFrame;
    moved=nil;
}
static BOOL failed;
static BOOL enabled(void) {
    return [[NSFileManager defaultManager] fileExistsAtPath:@"/var/mobile/Media/HarryMusicFix.enable"];
}
static void apply(void) {
    NSMutableSet *keep=[NSMutableSet set];
    id manager=get(NSClassFromString(@"SBLockScreenManager"),@"sharedInstance");
    id controller=get(manager,@"lockScreenViewController");
    UIView *root=view(get(controller,@"lockScreenView"));
    UIView *controls=view(get(root,@"mediaControlsView"));
    UIView *container=view(iv(root,"_mediaControlsContainerView"));
    BOOL active=enabled() && root.window && !root.hidden && root.bounds.size.width>root.bounds.size.height &&
        flag(controller,@"isShowingMediaControls") && !flag(controller,@"isPasscodeLockVisible") &&
        !flag(root,@"isScrolling") && !flag(root,@"mediaControlsHidden") && controls && !controls.hidden;
    if(!active){restorePosition();[thumbnail removeFromSuperview];thumbnail=nil;restore(keep);return;}
    refreshArtwork();
    id now=iv(controller,"_nowPlayingController");
    id media=get(NSClassFromString(@"SBMediaController"),@"sharedInstance");
    UIImage *artwork=artFromInfo(get(media,@"_nowPlayingInfo"))?:currentArtwork;
    if(!artwork && flag(now,@"isNowPlayingPluginActive"))artwork=findArtwork(view(iv(root,"_pluginView")),0);
    UIView *target=container?:controls;
    if(target.superview && !target.hidden && target.bounds.size.height>0) {
        if(moved!=target){restorePosition();moved=target;originalFrame=target.frame;}
        else if(!CGRectEqualToRect(target.frame,lastFrame)) originalFrame=target.frame;
        CGRect current=[target convertRect:target.bounds toView:root];
        CGRect visible=[controls convertRect:controls.bounds toView:root];
        CGFloat size=90, gap=20;
        if(visible.size.width>root.bounds.size.width*0.75) {
            CGFloat w=MIN(400.0,root.bounds.size.width*0.48);
            visible.origin.x+=(visible.size.width-w)/2;visible.size.width=w;
        }
        BOOL show=artwork && visible.size.width>0 && visible.size.width+size+gap<=root.bounds.size.width-24;
        CGFloat desiredX=(root.bounds.origin.x+root.bounds.size.width/2)+(show?(size+gap)/2:0);
        CGFloat dx=desiredX-(visible.origin.x+visible.size.width/2);
        CGFloat dy=CGRectGetMaxY(root.bounds)-28-CGRectGetMaxY(current);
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
            CGRect player=[controls convertRect:controls.bounds toView:root];
            if(player.size.width>root.bounds.size.width*0.75) {
                CGFloat w=MIN(400.0,root.bounds.size.width*0.48);
                player.origin.x+=(player.size.width-w)/2;player.size.width=w;
            }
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
    // Do not call private setters or install hooks. Only hide known wallpaper overlay views.
    hide(view(iv(root,"_zoomDownOverlayTopBackgroundView")),keep);
    hide(view(iv(root,"_zoomDownOverlayBottomBackgroundView")),keep);
    restore(keep);
}
__attribute__((constructor)) static void start(void) {
    if(![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.apple.springboard"] ||
       ![[UIDevice currentDevice].systemVersion hasPrefix:@"9."])return;
    dispatch_async(dispatch_get_main_queue(), ^{
        hiddenViews=[NSMapTable weakToStrongObjectsMapTable];
        void *handle=dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",RTLD_LAZY);
        if(handle)nowPlayingInfo=(NowPlayingInfoFn)dlsym(handle,"MRMediaRemoteGetNowPlayingInfo");
        static dispatch_source_t timer;
        timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
        dispatch_source_set_timer(timer,dispatch_time(DISPATCH_TIME_NOW,15*NSEC_PER_SEC),NSEC_PER_SEC/2,NSEC_PER_SEC/10);
        dispatch_source_set_event_handler(timer,^{ @autoreleasepool {
            if(failed)return;
            @try { apply(); } @catch(NSException *e) {
                failed=YES;
                [[NSFileManager defaultManager] removeItemAtPath:@"/var/mobile/Media/HarryMusicFix.enable" error:nil];
                @try { restorePosition(); [thumbnail removeFromSuperview]; thumbnail=nil; restore([NSMutableSet set]); } @catch(NSException *ignored) {}
                NSLog(@"HarryMusicFix disabled after exception: %@",e);
            }
        } });
        dispatch_resume(timer);
    });
}
