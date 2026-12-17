// rocketctl: talk UVC to a DJI Osmo Pocket 4 through IOKit, without opening the device,
// so it works while Ecamm is using the camera.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/usb/IOUSBLib.h>
#include <CoreFoundation/CoreFoundation.h>
#define VID 0x2ca3
#define PID 0x0023
#define UNIT 1
#define ZOOM 0x0B
#define PANTILT 0x0D
#define ROLL 0x0F
static IOUSBInterfaceInterface190 **intf; static int ifnum=0, opened=0;
static int xfer(int in,int req,int sel,void*buf,int len){
  IOUSBDevRequest r; memset(&r,0,sizeof r);
  r.bmRequestType=in?0xA1:0x21; r.bRequest=req; r.wValue=sel<<8; r.wIndex=(UNIT<<8)|ifnum; r.wLength=len; r.pData=buf;
  IOReturn k=(*intf)->ControlRequest(intf,0,&r);
  if(k){ (*intf)->ClearPipeStallBothEnds(intf,0); }
  return k;
}
static int setup(void){
  CFMutableDictionaryRef m=IOServiceMatching(kIOUSBDeviceClassName); int v=VID,p=PID;
  CFDictionarySetValue(m,CFSTR(kUSBVendorID),CFNumberCreate(0,kCFNumberIntType,&v));
  CFDictionarySetValue(m,CFSTR(kUSBProductID),CFNumberCreate(0,kCFNumberIntType,&p));
  io_service_t dev=IOServiceGetMatchingService(kIOMainPortDefault,m);
  if(!dev){fprintf(stderr,"camera not found\n");return 1;}
  IOCFPlugInInterface **pl; SInt32 sc; IOReturn k=IOCreatePlugInInterfaceForService(dev,kIOUSBDeviceUserClientTypeID,kIOCFPlugInInterfaceID,&pl,&sc);
  if(k){fprintf(stderr,"dev plugin %x\n",k);return 1;}
  IOUSBDeviceInterface **d; (*pl)->QueryInterface(pl,CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID),(LPVOID*)&d);
  IOUSBFindInterfaceRequest q={14,1,kIOUSBFindInterfaceDontCare,kIOUSBFindInterfaceDontCare};
  io_iterator_t it; k=(*d)->CreateInterfaceIterator(d,&q,&it); if(k){fprintf(stderr,"iter %x\n",k);return 1;}
  io_service_t s=IOIteratorNext(it); if(!s){fprintf(stderr,"no control interface\n");return 1;}
  k=IOCreatePlugInInterfaceForService(s,kIOUSBInterfaceUserClientTypeID,kIOCFPlugInInterfaceID,&pl,&sc);
  if(k){fprintf(stderr,"if plugin %x\n",k);return 1;}
  (*pl)->QueryInterface(pl,CFUUIDGetUUIDBytes(kIOUSBInterfaceInterfaceID190),(LPVOID*)&intf);
  UInt8 n=0;(*intf)->GetInterfaceNumber(intf,&n);ifnum=n;
  return 0;
}
static void show(const char*nm,int sel,int len,int sgn){
  int reqs[]={0x81,0x82,0x83,0x84,0x87}; const char*l[]={"cur","min","max","res","def"};
  printf("%s",nm);
  for(int i=0;i<5;i++){unsigned char b[8]={0}; int k=xfer(1,reqs[i],sel,b,len);
    if(k) printf(" %s=ERR(%x)",l[i],k);
    else if(len==2) printf(" %s=%d",l[i],b[0]|b[1]<<8);
    else {int a,c;memcpy(&a,b,4);memcpy(&c,b+4,4);printf(" %s=%d,%d",l[i],a,c);}
  } printf("\n");
}
int main(int c,char**a){
  if(setup())return 2;
  if(c<2||!strcmp(a[1],"get")){show("zoom",ZOOM,2,0);show("pantilt",PANTILT,8,1);show("roll",ROLL,2,1);return 0;}
  if(!strcmp(a[1],"zoom")&&c==3){unsigned short z=atoi(a[2]);int k=xfer(0,1,ZOOM,&z,2);printf("zoom set %d -> %x\n",z,k);return k?1:0;}
  if(!strcmp(a[1],"pantilt")&&c==4){int b[2]={atoi(a[2]),atoi(a[3])};int k=xfer(0,1,PANTILT,b,8);printf("pantilt %d,%d -> %x\n",b[0],b[1],k);return k?1:0;}
  fprintf(stderr,"usage: rocketctl get | zoom N | pantilt P T\n");return 2;
}
