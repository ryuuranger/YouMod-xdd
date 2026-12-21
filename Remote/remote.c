#include <sys/stat.h>
#include <time.h>
#include <errno.h>
#include <strings.h>
#include <arpa/inet.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <signal.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dlfcn.h>
#ifdef SIM

#else
#include <CoreFoundation/CoreFoundation.h>

#endif
#include <math.h>
static void timingReply(int fd,int bar,double elapsed,double length,double rate){
 char buf[640];
 if(!isfinite(length)||!isfinite(elapsed)||length<=0||length>604800||elapsed<0){length=elapsed=0;}
 if(!isfinite(rate)||rate<0||rate>8)rate=0;
 if(elapsed>length)elapsed=length;

 static int wasEmpty=0; if(length<=0&&wasEmpty)return;
 char tmp[]=".clock.XXXXXX";
 int out=mkstemp(tmp);if(out<0)return;
 struct timeval stamp;gettimeofday(&stamp,NULL);
 int n=snprintf(buf,sizeof(buf),"window.hmClockData=[%ld.%03ld,%.3f,%.3f,%.3f];",(long)stamp.tv_sec,(long)(stamp.tv_usec/1000),elapsed,length,rate);
 int ok=n>0&&n<(int)sizeof(buf)&&write(out,buf,n)==n;
 if(close(out)||!ok||rename(tmp,"clock.js"))unlink(tmp);else wasEmpty=(length<=0);
}
#ifndef SIM
#include <dispatch/dispatch.h>
static void (*getInfo)(dispatch_queue_t,void (^)(CFDictionaryRef));
static double numeric(CFDictionaryRef info,CFStringRef key,double fallback){
 CFTypeRef val=CFDictionaryGetValue(info,key);double d;
 if(val&&CFGetTypeID(val)==CFNumberGetTypeID()&&CFNumberGetValue(val,kCFNumberDoubleType,&d))return d;
 return fallback;
}
#endif
static void readTime(int fd,int bar){
#ifdef SIM
 timingReply(fd,bar,43,205,1);
#else
 if(!getInfo){timingReply(fd,bar,0,0,0);return;}
 // A slow first reply is useful until a newer valid sample has arrived.
 static unsigned request,lastValid;
 static int pending;
 static CFAbsoluteTime started;
 CFAbsoluteTime now=CFAbsoluteTimeGetCurrent();
 if(pending&&now>=started&&now-started<1.5)return;
 pending=1;started=now;
 unsigned token=++request;
 
 getInfo(dispatch_get_main_queue(),^(CFDictionaryRef info){
  if(token==request)pending=0;
  if(token<=lastValid)return;
  double e=-1,d=0,r=0;
  if(info&&CFGetTypeID(info)==CFDictionaryGetTypeID()){
   e=numeric(info,CFSTR("kMRMediaRemoteNowPlayingInfoElapsedTime"),-1);
   d=numeric(info,CFSTR("kMRMediaRemoteNowPlayingInfoDuration"),0);
   r=numeric(info,CFSTR("kMRMediaRemoteNowPlayingInfoPlaybackRate"),0);
   CFTypeRef stamp=CFDictionaryGetValue(info,CFSTR("kMRMediaRemoteNowPlayingInfoTimestamp"));
   if(e>=0&&stamp&&CFGetTypeID(stamp)==CFDateGetTypeID()){
    double delta=CFAbsoluteTimeGetCurrent()-CFDateGetAbsoluteTime((CFDateRef)stamp);
    if(delta>0&&delta<d&&r>0&&r<=8)e+=delta*r;
   }
  }
  if(token!=request&&(e<0||d<=0||CFAbsoluteTimeGetCurrent()-now>6))return;
  if(e>=0&&d>0)lastValid=token;
  timingReply(fd,bar,e,d,r);
 });
#endif
}


#ifndef SIM
static void refresh(CFNotificationCenterRef center,void *observer,CFStringRef name,const void *object,CFDictionaryRef info){
 dispatch_async(dispatch_get_main_queue(),^{
 static unsigned generation;
 unsigned current=++generation;
 readTime(0,0);
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,180*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  if(current==generation)readTime(0,0);
 });
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,650*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  if(current==generation)readTime(0,0);
 });
 });
}
static void noop(CFRunLoopTimerRef timer,void *unused){}
static void tick(void *unused){
 // The artwork file is refreshed even while the lock-screen web view is asleep.
 static time_t modified;
 static ino_t inode;
 static off_t bytes;
 static long nanos;
 static unsigned burst,quiet;
 static int initialized;
 struct stat st;
 if(!stat("/var/mobile/Documents/Artwork.jpg",&st)){
  if(st.st_mtime!=modified||st.st_mtimespec.tv_nsec!=nanos||st.st_ino!=inode||st.st_size!=bytes){
   modified=st.st_mtime;nanos=st.st_mtimespec.tv_nsec;inode=st.st_ino;bytes=st.st_size;
   burst=5;
  }
 }
 if(!initialized||burst||++quiet>=8){
  initialized=1;quiet=0;
  if(burst)burst--;
  readTime(0,0);
 }
 dispatch_after_f(dispatch_time(DISPATCH_TIME_NOW,500*NSEC_PER_MSEC),dispatch_get_main_queue(),NULL,tick);
}
#endif
int main(int argc,char **argv){
 if(argc!=2)return 1;
 char path[1024];
 if(snprintf(path,sizeof(path),"%s",argv[1])>=(int)sizeof(path))return 2;
 char *end=strrchr(path,'/');if(!end)return 2;
 *end=0;
 if(chdir(path)||chdir("session"))return 3;
#ifndef SIM
 if(getuid()!=501)return 4;
 void *lib=dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",RTLD_LAZY);
 if(!lib)return 5;
 getInfo=dlsym(lib,"MRMediaRemoteGetNowPlayingInfo");
 static int observer;
 CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),&observer,refresh,
  CFSTR("com.ryuuranger.harrymediaremote.refresh"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
 dispatch_async_f(dispatch_get_main_queue(),NULL,tick);
 CFRunLoopTimerContext ctx={0};
 CFRunLoopTimerRef timer=CFRunLoopTimerCreate(NULL,CFAbsoluteTimeGetCurrent()+3600,3600,0,0,noop,&ctx);
 CFRunLoopAddTimer(CFRunLoopGetMain(),timer,kCFRunLoopDefaultMode);
 CFRunLoopRun();
#else
 for(;;){readTime(0,0);sleep(4);}
#endif
 return 0;
}
