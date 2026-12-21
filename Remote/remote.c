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
 if(bar){
  unsigned width=length>0?2+(unsigned)(1000*elapsed/length):1;
  unsigned char gif[]="GIF89a\1\0\1\0\200\0\0\0\0\0\377\377\377,\0\0\0\0\1\0\1\0\0\2\2D\1\0;";
  gif[6]=width&255;gif[7]=width>>8;
  int h=snprintf(buf,sizeof(buf),"HTTP/1.1 200 OK\r\nContent-Type: image/gif\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",(int)sizeof(gif)-1);
  memcpy(buf+h,gif,sizeof(gif)-1);write(fd,buf,h+sizeof(gif)-1);return;
 }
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
static void readTime(int fd,int bar){
#ifdef SIM
 timingReply(fd,bar,43,205,1);
#else
 if(!getInfo){timingReply(fd,bar,0,0,0);return;}
 static volatile int busy; if(!__sync_bool_compare_and_swap(&busy,0,1)){timingReply(fd,bar,0,0,0);return;}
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
  timingReply(sock,bar,e,d,r);close(sock);__sync_lock_release(&busy);
 });
#endif
}

static char key[33];
static void serve(int fd){
 struct timeval t={1,0};
 setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof(t));
 setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&t,sizeof(t));
 char b[4096]={0};size_t n=0;
 while(!strcasestr(b,"\r\n\r\n")){
  ssize_t r=read(fd,b+n,sizeof(b)-1-n);
  if(r<=0)return;
  n+=r;
 }
 char token[33]={0},act[16]={0},nonce[32]={0},version[10]={0};
 if(sscanf(b,"GET /%32[0-9a-f]/%15[a-z]?t=%31[0-9] %9s",token,act,nonce,version)!=4||
    strcmp(token,key)||strncmp(version,"HTTP/1.",7)||!strcasestr(b,"\r\nHost: 127.0.0.1:49374\r\n"))return;
 if(!strcmp(act,"ping")){
  const char msg[]="HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n";
  write(fd,msg,sizeof(msg)-1);return;
 }
 if(!strcmp(act,"bar")){readTime(fd,1);return;}
 if(!strcmp(act,"timing")){readTime(fd,0);return;}
 }
#ifndef SIM
static void worker(void *arg){
 int s=*(int *)arg;
 for(;;){int fd=accept(s,NULL,NULL);if(fd<0){if(errno==EINTR||errno==ECONNABORTED)continue;break;}serve(fd);close(fd);}
}
#endif
int main(int argc,char **argv){
 if(argc==2&&!strcmp(argv[1],"--key")){
  unsigned char data[16];arc4random_buf(data,sizeof(data));
  for(int i=0;i<16;i++) printf("%02x",data[i]);
  return 0;
 }
 if(argc!=2&&argc!=3)return 1;
 int probe=argc==3&&!strcmp(argv[2],"--check");
 FILE *f=fopen(argv[1],"r");if(!f)return 2;
 int count=fscanf(f,"var hmKey='%32[0-9a-f]",key);fclose(f);
 if(count!=1||strlen(key)!=32)return 3;
 if(probe){
  int fd=socket(AF_INET,SOCK_STREAM,0);
  struct sockaddr_in addr={0};addr.sin_family=AF_INET;addr.sin_port=htons(49374);addr.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
  struct timeval limit={2,0};setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&limit,sizeof(limit));
  if(connect(fd,(struct sockaddr*)&addr,sizeof(addr)))return 10;
  char buf[256];int n=snprintf(buf,sizeof(buf),"GET /%s/ping?t=1 HTTP/1.1\r\nHost: 127.0.0.1:49374\r\n\r\n",key);
  if(write(fd,buf,n)!=n)return 11;
  return recv(fd,buf,12,MSG_WAITALL)==12&&!memcmp(buf,"HTTP/1.1 204",12)?0:12;
 }
#ifndef SIM
 if(getuid()!=501)return 4;
 void *lib=dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",RTLD_LAZY);
 if(!lib)return 5;

 getInfo=dlsym(lib,"MRMediaRemoteGetNowPlayingInfo");
#endif
 signal(SIGPIPE,SIG_IGN);
 static int s; s=socket(AF_INET,SOCK_STREAM,0);int yes=1;if(s<0)return 7;
 setsockopt(s,SOL_SOCKET,SO_REUSEADDR,&yes,sizeof(yes));
 struct sockaddr_in a={0};a.sin_family=AF_INET;a.sin_port=htons(49374);a.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
 if(bind(s,(struct sockaddr*)&a,sizeof(a))||listen(s,4))return 8;
#ifndef SIM
 dispatch_async_f(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0), &s,worker);
 dispatch_main();
#else
 for(;;){int fd=accept(s,NULL,NULL);if(fd<0){if(errno==EINTR||errno==ECONNABORTED)continue;break;}serve(fd);close(fd);}
 return 0;
#endif
}
