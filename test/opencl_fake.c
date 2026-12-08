#include <string.h>
#include <stdint.h>
#ifdef MS
#define ABI __attribute__((ms_abi))
#else
#define ABI
#endif
typedef long long ll;
ll log_n; ll log_[512]; char last_src[256]; int force_no_gpu=0;
static unsigned char mem[4][4096]; 
static ll bufsz[4]; static ll nbuf=0;
static ll karg[8]; static int ksz[8];
#define LOG(id,...) do{ ll a[]={id,__VA_ARGS__}; for(unsigned i=0;i<sizeof a/sizeof a[0];i++) log_[log_n++]=a[i]; log_[log_n++]=-7777; }while(0)
ABI int clGetPlatformIDs(unsigned n, ll *p, unsigned *np){ LOG(1,n,(ll)(p!=0),(ll)np); if(p) *p=0x1111; return 0; }
ABI int clGetDeviceIDs(ll plat, ll type, unsigned n, ll *d, unsigned *nd){ LOG(2,plat,type,n,(ll)nd); if(type==4 && force_no_gpu) return -1; *d=0x2222; return 0; }
ABI ll clCreateContext(ll props, unsigned n, ll *devs, ll cb, ll ud, int *err){ LOG(3,props,n,devs[0],cb,ud); *err=0; return 0x3333; }
ABI ll clCreateCommandQueue(ll ctx, ll dev, ll props, int *err){ LOG(4,ctx,dev,props); *err=0; return 0x4444; }
ABI ll clCreateProgramWithSource(ll ctx, unsigned cnt, const char **s, ll *len, int *err){ LOG(5,ctx,cnt,(ll)len); strncpy(last_src,s[0],255); *err=0; return 0x5555; }
ABI int clBuildProgram(ll prog, unsigned n, ll *devs, ll opt, ll cb, ll ud){ LOG(6,prog,n,devs[0],opt,cb,ud); return strstr(last_src,"BAD")?-11:0; }
ABI ll clCreateKernel(ll prog, const char *name, int *err){ LOG(7,prog); if(!strcmp(name,"nope")){*err=-46;return 0;} *err=0; return 0x6666; }
ABI ll clCreateBuffer(ll ctx, ll flags, ll size, ll host, int *err){ LOG(8,ctx,flags,size,host); *err=0; bufsz[nbuf]=size; return 0x7000+nbuf++; }
ABI int clEnqueueWriteBuffer(ll q, ll buf, unsigned blk, ll off, ll sz, const void *p, unsigned nw, ll wl, ll ev){ LOG(9,q,buf,blk,off,sz,nw,wl,ev); memcpy(mem[buf-0x7000]+off,p,sz); return 0; }
ABI int clEnqueueReadBuffer(ll q, ll buf, unsigned blk, ll off, ll sz, void *p, unsigned nw, ll wl, ll ev){ LOG(10,q,buf,blk,off,sz,nw,wl,ev); memcpy(p,mem[buf-0x7000]+off,sz); return 0; }
ABI int clSetKernelArg(ll k, unsigned idx, ll sz, const void *v){ LOG(11,k,idx,sz); if(sz==8) karg[idx]=*(const ll*)v; else karg[idx]=*(const int*)v; ksz[idx]=(int)sz; return 0; }
ABI int clEnqueueNDRangeKernel(ll q, ll k, unsigned dim, const ll *off, const ll *gws, const ll *lws, unsigned nw, ll wl, ll ev){ LOG(12,q,k,dim,(ll)off,gws[0],(ll)lws,nw,wl,ev);
  int *in=(int*)mem[karg[0]-0x7000], *out=(int*)mem[karg[1]-0x7000]; int add=(int)karg[2]; for(ll i=0;i<gws[0];i++) out[i]=in[i]*2+add; return 0; }
ABI int clFinish(ll q){ LOG(13,q); return 0; }

ABI void *GetProc(void *h, const char *n);
ll load_calls; char load_name[64]; int missing_fn=-1; int dll_missing=0;
ABI void *fake_load(const char *name){ load_calls++; strncpy(load_name,name,63); return dll_missing?0:(void*)0xABC0; }
static void *tab[]={clGetPlatformIDs,clGetDeviceIDs,clCreateContext,clCreateCommandQueue,clCreateProgramWithSource,clBuildProgram,clCreateKernel,clCreateBuffer,clEnqueueWriteBuffer,clEnqueueReadBuffer,clSetKernelArg,clEnqueueNDRangeKernel,clFinish};
static const char *nm[]={"clGetPlatformIDs","clGetDeviceIDs","clCreateContext","clCreateCommandQueue","clCreateProgramWithSource","clBuildProgram","clCreateKernel","clCreateBuffer","clEnqueueWriteBuffer","clEnqueueReadBuffer","clSetKernelArg","clEnqueueNDRangeKernel","clFinish"};
ABI void *fake_getproc(void *h, const char *n){ if(h!=(void*)0xABC0) return 0; for(int i=0;i<13;i++) if(!strcmp(n,nm[i])) return i==missing_fn?0:tab[i]; return 0; }
