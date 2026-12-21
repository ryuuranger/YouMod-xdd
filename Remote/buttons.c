#include <poll.h>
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
static unsigned char sendCommand(int c,void *unused){printf("%d\n",c);fflush(stdout);return 1;}
#else
#include <CoreFoundation/CoreFoundation.h>
static unsigned char (*sendCommand)(int,void *);
#endif
static char key[33],hostIP[64],hostLocal[64];
static unsigned port=49273;
static int openListener(unsigned requested){
 int s=socket(AF_INET,SOCK_STREAM,0),yes=1;if(s<0)return -1;
 setsockopt(s,SOL_SOCKET,SO_REUSEADDR,&yes,sizeof(yes));
 struct sockaddr_in a={0};a.sin_family=AF_INET;a.sin_port=htons(requested);a.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
 if(bind(s,(struct sockaddr*)&a,sizeof(a))||listen(s,8)){
  int error=errno;close(s);errno=error;return -1;
 }
 return s;
}
static void serve(int fd){
 struct timeval t={0,250000};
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
    strcmp(token,key)||strncmp(version,"HTTP/1.",7)||
    (!strcasestr(b,hostIP)&&!strcasestr(b,hostLocal)))return;
 if(!strcmp(act,"ping")){
  const char msg[]="HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n";
  write(fd,msg,sizeof(msg)-1);return;
 }
 int cmd=!strcmp(act,"nexttrack")?4:!strcmp(act,"prevtrack")?5:!strcmp(act,"playpause")?2:-1;
 if(cmd<0&&strcmp(act,"ready"))return;
#ifndef SIM
 // A read-only warm-up from the widget must never issue a media command.
 if(cmd<0)CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
   CFSTR("com.ryuuranger.harrymediaremote.refresh"),NULL,NULL,true);
#endif
 int ok=1;
 if(cmd>=0){
  // Both loopback routes use the same request ID on retry.
  static char recent[16][32];static int result[16];static unsigned pos;
  int i;for(i=0;i<16;i++)if(!strcmp(recent[i],nonce))break;
  if(i<16)ok=result[i];
  else{
   i=pos++%16;strcpy(recent[i],nonce);ok=result[i]=sendCommand(cmd,NULL);
#ifndef SIM
   if(ok)CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
    CFSTR("com.ryuuranger.harrymediaremote.refresh"),NULL,NULL,true);
#endif
  }
 }
 static const char reply[]="HTTP/1.1 200 OK\r\nContent-Type: image/gif\r\nCache-Control: no-store\r\nConnection: close\r\n\r\nGIF89a\1\0\1\0\200\0\0\0\0\0\377\377\377!\371\4\1\0\0\0\0,\0\0\0\0\1\0\1\0\0\2\2D\1\0;";
 if(ok||cmd<0)write(fd,reply,sizeof(reply)-1);
 else {char err[sizeof(reply)];memcpy(err,reply,sizeof(reply));char *gif=strstr(err,"GIF89a");gif[6]=2;write(fd,err,sizeof(err)-1);}
}
int main(int argc,char **argv){
 if(argc==2&&!strcmp(argv[1],"--port")){
  int fd=openListener(port);
  if(fd<0)fd=openListener(0);
  if(fd<0)return 8;
  struct sockaddr_in a={0};socklen_t len=sizeof(a);
  if(getsockname(fd,(struct sockaddr*)&a,&len))return 9;
  printf("%u",(unsigned)ntohs(a.sin_port));close(fd);return 0;
 }
 if(argc==2&&!strcmp(argv[1],"--key")){
  unsigned char data[16];arc4random_buf(data,sizeof(data));
  for(int i=0;i<16;i++) printf("%02x",data[i]);
  return 0;
 }
 if(argc!=2&&argc!=3)return 1;
 int probe=argc==3&&!strcmp(argv[2],"--check");
 FILE *f=fopen(argv[1],"r");if(!f)return 2;
 int count=fscanf(f,"var hmKey='%32[0-9a-f]',hmPort=%u",key,&port);fclose(f);
 if(count!=2||strlen(key)!=32||port<1024||port>65535)return 3;
 snprintf(hostIP,sizeof(hostIP),"\r\nHost: 127.0.0.1:%u\r\n",port);
 snprintf(hostLocal,sizeof(hostLocal),"\r\nHost: localhost:%u\r\n",port);
 if(probe){
  int fd=socket(AF_INET,SOCK_STREAM,0);
  struct sockaddr_in addr={0};addr.sin_family=AF_INET;addr.sin_port=htons(port);addr.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
  struct timeval limit={2,0};setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&limit,sizeof(limit));
  if(connect(fd,(struct sockaddr*)&addr,sizeof(addr))){fprintf(stderr,"control connect errno %d\n",errno);return 10;}
  char buf[256];int n=snprintf(buf,sizeof(buf),"GET /%s/ping?t=1 HTTP/1.1\r\nHost: 127.0.0.1:%u\r\n\r\n",key,port);
  if(write(fd,buf,n)!=n)return 11;
  return recv(fd,buf,12,MSG_WAITALL)==12&&!memcmp(buf,"HTTP/1.1 204",12)?0:12;
 }
#ifndef SIM
 if(getuid()!=501)return 4;
 void *lib=dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",RTLD_LAZY);
 if(!lib)return 5;
 sendCommand=dlsym(lib,"MRMediaRemoteSendCommand");
 if(!sendCommand)return 6;
#endif
 signal(SIGPIPE,SIG_IGN);
 int s=openListener(port);if(s<0)return 8;
 // A speculative web connection may be idle. Service the sockets with data first.
 enum {slots=12};
 struct pollfd waiters[slots+1];
 for(int i=0;i<=slots;i++){waiters[i].fd=i?-1:s;waiters[i].events=POLLIN;}
 int next=1;
 for(;;){
  if(poll(waiters,slots+1,-1)<0){if(errno==EINTR)continue;return 13;}
  for(int i=1;i<=slots;i++){
   if(waiters[i].fd<0||!waiters[i].revents)continue;
   if(waiters[i].revents&POLLIN)serve(waiters[i].fd);
   close(waiters[i].fd);waiters[i].fd=-1;
  }
  if(waiters[0].revents&POLLIN){
   int fd=accept(s,NULL,NULL);
   if(fd<0){if(errno==EINTR||errno==ECONNABORTED)continue;return 14;}
   int index=next;
   for(int i=1;i<=slots;i++)if(waiters[i].fd<0){index=i;break;}
   if(waiters[index].fd>=0)close(waiters[index].fd);
   waiters[index].fd=fd;
   next=index%slots+1;
  }else if(waiters[0].revents)return 15;
 }
}
