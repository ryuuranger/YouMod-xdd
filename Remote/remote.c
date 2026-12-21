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
static void timingReply(int fd,double elapsed,double length,double rate){
 char buf[640];
 if(!isfinite(length)||!isfinite(elapsed)||length<=0||length>604800||elapsed<0){length=elapsed=0;}
 if(!isfinite(rate)||rate<0||rate>8)rate=0;
 if(elapsed>length)elapsed=length;
 int n=snprintf(buf,sizeof(buf),"HTTP/1.1 200 OK\r\nAccess-Control-Allow-Origin: *\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n{\"elapsed\":%.3f,\"length\":%.3f,\"rate\":%.3f}",elapsed,length,rate);
 if(n>0&&n<(int)sizeof(buf))write(fd,buf,n);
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
static void readTime(int fd){
#ifdef SIM
 timingReply(fd,43,205,1);
#else
 if(!getInfo){timingReply(fd,0,0,0);return;}
 static volatile int busy; if(!__sync_bool_compare_and_swap(&busy,0,1))return;
 int sock=dup(fd);if(sock<0){__sync_lock_release(&busy);return;}
 getInfo(dispatch_get_main_queue(),^(CFDictionaryRef info){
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
  timingReply(sock,e,d,r);close(sock);__sync_lock_release(&busy);
 });
#endif
}

static char key[33];
static void serve(int fd){
 struct timeval t={1,0};
 setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof(t));
 setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&t,sizeof(t));
 char b[4096]={0};size_t n=0;
 while(!strstr(b,"\r\n\r\n")){
  ssize_t r=read(fd,b+n,sizeof(b)-1-n);
  if(r<=0)return;
  n+=r;
 }
 char token[33]={0},act[16]={0},nonce[32]={0},version[10]={0};
 if(sscanf(b,"GET /%32[0-9a-f]/%15[a-z]?t=%31[0-9] %9s",token,act,nonce,version)!=4||
    strcmp(token,key)||strncmp(version,"HTTP/1.",7)||!strstr(b,"\r\nHost: 127.0.0.1:49274\r\n"))return;
 if(!strcmp(act,"timing")){readTime(fd);return;}
 }
#ifndef SIM
static void worker(void *arg){
 int s=*(int *)arg;
 for(;;){int fd=accept(s,NULL,NULL);if(fd<0)break;serve(fd);close(fd);}
}
#endif
int main(int argc,char **argv){
 if(argc==2&&!strcmp(argv[1],"--key")){
  unsigned char data[16];arc4random_buf(data,sizeof(data));
  for(int i=0;i<16;i++) printf("%02x",data[i]);
  return 0;
 }
 if(argc!=2)return 1;
 FILE *f=fopen(argv[1],"r");if(!f)return 2;
 int count=fscanf(f,"var hmKey='%32[0-9a-f]",key);fclose(f);
 if(count!=1||strlen(key)!=32)return 3;
#ifndef SIM
 if(getuid()!=501)return 4;
 void *lib=dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",RTLD_LAZY);
 if(!lib)return 5;

 getInfo=dlsym(lib,"MRMediaRemoteGetNowPlayingInfo");
#endif
 signal(SIGPIPE,SIG_IGN);
 static int s; s=socket(AF_INET,SOCK_STREAM,0);int yes=1;if(s<0)return 7;
 setsockopt(s,SOL_SOCKET,SO_REUSEADDR,&yes,sizeof(yes));
 struct sockaddr_in a={0};a.sin_family=AF_INET;a.sin_port=htons(49274);a.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
 if(bind(s,(struct sockaddr*)&a,sizeof(a))||listen(s,4))return 8;
#ifndef SIM
 dispatch_async_f(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0), &s,worker);
 dispatch_main();
#else
 for(;;){int fd=accept(s,NULL,NULL);if(fd<0)break;serve(fd);close(fd);}
 return 0;
#endif
}
