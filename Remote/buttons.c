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
    strcmp(token,key)||strncmp(version,"HTTP/1.",7)||
    (!strcasestr(b,"\r\nHost: 127.0.0.1:49273\r\n")&&!strcasestr(b,"\r\nHost: localhost:49273\r\n")))return;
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
 static const char fail[]="HTTP/1.1 503 Unavailable\r\nConnection: close\r\nContent-Length: 0\r\n\r\n";
 if(ok||cmd<0)write(fd,reply,sizeof(reply)-1);
 else {char err[sizeof(reply)];memcpy(err,reply,sizeof(reply));char *gif=strstr(err,"GIF89a");gif[6]=2;write(fd,err,sizeof(err)-1);}
}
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
  struct sockaddr_in addr={0};addr.sin_family=AF_INET;addr.sin_port=htons(49273);addr.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
  struct timeval limit={2,0};setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&limit,sizeof(limit));
  if(connect(fd,(struct sockaddr*)&addr,sizeof(addr)))return 10;
  char buf[256];int n=snprintf(buf,sizeof(buf),"GET /%s/ping?t=1 HTTP/1.1\r\nHost: 127.0.0.1:49273\r\n\r\n",key);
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
 int s=socket(AF_INET,SOCK_STREAM,0),yes=1;if(s<0)return 7;
 setsockopt(s,SOL_SOCKET,SO_REUSEADDR,&yes,sizeof(yes));
 struct sockaddr_in a={0};a.sin_family=AF_INET;a.sin_port=htons(49273);a.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
 if(bind(s,(struct sockaddr*)&a,sizeof(a))||listen(s,4))return 8;
 for(;;){int fd=accept(s,NULL,NULL);if(fd<0){if(errno==EINTR||errno==ECONNABORTED)continue;break;}serve(fd);close(fd);}
 return 0;
}

