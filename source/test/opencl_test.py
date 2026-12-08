# in:opencl : drives the whole dispatch sequence against a FAKE OpenCL library (C, built here) through Python ctypes.
# Both calling conventions are checked: System V (Linux/Mac) and Microsoft x64 (what OpenCL.dll uses on Windows).
# The fake "runs" the kernel as  out[i] = in[i]*2 + add  so the data really travels  host -> buffer -> kernel -> buffer -> host.
import subprocess,os,sys,tempfile,ctypes,textwrap
H=os.path.dirname(os.path.abspath(__file__));R=os.path.dirname(H)
env=dict(os.environ,INCLUDE=R+'/tc/include'); FG=R+'/tc/fasmg.x64'; ENG=R+'/aeloxisc'
d=tempfile.mkdtemp()
FAKE=open(H+'/opencl_fake.c').read()
AX=''.join("function t_%s(%s): {\n  return cl_%s(%s)\n}\n"%(n,a,n,a) for n,a in (('bind','g, t'),('start','g'),('program','g, s'),('kernel','g, n'),('buffer','g, n'),('write','g, b, h, n'),('read','g, b, h, n'),('arg','g, k, i, v'),('arg32','g, k, i, v'),('run','g, k, n'),('open','g')))
open(d+'/cl.axis','w').write('in:py\nin:opencl\n'+AX)
a=subprocess.run([ENG,'-S',d+'/cl.axis'],capture_output=True,text=True)
# test hook: the Windows imports LoadLibraryA / GetProcAddress become two data cells that Python fills with fake functions
open(d+'/cl.asm','w').write(a.stdout+"\nsection '.data' writeable\npublic LoadLibraryA as 'LoadLibraryA'\npublic GetProcAddress as 'GetProcAddress'\nLoadLibraryA dq 0\nGetProcAddress dq 0\n")
bad=0
def chk(name,ok,info=''):
    global bad; bad+=not ok; print('OK  ' if ok else 'FAIL',name,'' if ok else info)
chk('in:opencl package compiles',a.returncode==0,a.stderr)
FNS=['clGetPlatformIDs','clGetDeviceIDs','clCreateContext','clCreateCommandQueue','clCreateProgramWithSource','clBuildProgram','clCreateKernel','clCreateBuffer','clEnqueueWriteBuffer','clEnqueueReadBuffer','clSetKernelArg','clEnqueueNDRangeKernel','clFinish']
for abi in ('sysv','ms'):
    open(d+'/fake.c','w').write(FAKE)
    r=subprocess.run(['gcc','-shared','-fPIC','-O1']+(['-DMS'] if abi=='ms' else [])+['-o',d+'/fake_%s.so'%abi,d+'/fake.c'],capture_output=True,text=True); chk('fake OpenCL (%s) builds'%abi,r.returncode==0,r.stderr)
    q=subprocess.run([FG,'-i','TARGET=5']+(['-i','FFI_MS=1'] if abi=='ms' else [])+['-i','FFI_TESTOPEN=1',d+'/cl.asm',d+'/cl_%s.o'%abi],capture_output=True,text=True,env=env); chk('library (%s) assembles'%abi,q.returncode==0,q.stdout[-300:])
    q=subprocess.run(['ld','-shared','-o',d+'/cl_%s.so'%abi,d+'/cl_%s.o'%abi],capture_output=True,text=True); chk('library (%s) links'%abi,q.returncode==0,q.stderr)
    if bad: break
    F=ctypes.CDLL(d+'/fake_%s.so'%abi); L=ctypes.CDLL(d+'/cl_%s.so'%abi); I=ctypes.c_int64; vp=lambda x:ctypes.c_void_p(x if isinstance(x,int) else ctypes.addressof(x))
    for n in ('bind','start','program','kernel','buffer','write','read','arg','arg32','run','open'): getattr(L,'t_'+n).restype=I
    g=(ctypes.c_uint64*32)(); tab=(ctypes.c_uint64*13)(*[ctypes.cast(getattr(F,n),ctypes.c_void_p).value for n in FNS])
    ln=ctypes.c_longlong.in_dll(F,'log_n')
    def log():
        a=(ctypes.c_longlong*512).in_dll(F,'log_'); out=[];cur=[]
        for i in range(ln.value):
            if a[i]==-7777: out.append(cur);cur=[]
            else: cur.append(a[i])
        return out
    if abi=='ms':                                                    # cl_open (the Windows loader) : Microsoft calling convention, like kernel32
        ctypes.c_uint64.in_dll(L,'LoadLibraryA').value=ctypes.cast(F.fake_load,ctypes.c_void_p).value
        ctypes.c_uint64.in_dll(L,'GetProcAddress').value=ctypes.cast(F.fake_getproc,ctypes.c_void_p).value
        go=(ctypes.c_uint64*32)()
        chk('cl_open: loads OpenCL.dll and fills all 13 function slots',L.t_open(vp(go))==0 and ctypes.string_at(ctypes.addressof(ctypes.c_char.in_dll(F,'load_name')))==b'OpenCL.dll' and list(go[:13])==list(tab),[hex(x) for x in go[:14]])
        ctypes.c_int.in_dll(F,'dll_missing').value=1; go2=(ctypes.c_uint64*32)(); chk('cl_open: no OpenCL.dll -> -1',L.t_open(vp(go2))==-1); ctypes.c_int.in_dll(F,'dll_missing').value=0
        for mf in (0,5,12):
            ctypes.c_int.in_dll(F,'missing_fn').value=mf; go3=(ctypes.c_uint64*32)(); chk('cl_open: function %d missing -> -2'%mf,L.t_open(vp(go3))==-2)
        ctypes.c_int.in_dll(F,'missing_fn').value=-1
    chk('%s: cl_bind copies 13 addresses'%abi,L.t_bind(vp(g),vp(tab))==0 and list(g[:13])==list(tab))
    chk('%s: cl_start -> platform, GPU, context, queue'%abi,L.t_start(vp(g))==0 and g[16]==0x1111 and g[17]==0x2222 and g[18]==0x3333 and g[19]==0x4444)
    lg=log(); chk('%s: cl_start arguments reach the driver intact'%abi,lg[0][:2]==[1,1] and lg[1][:4]==[2,0x1111,4,1] and lg[2][:6]==[3,0,1,0x2222,0,0] and lg[3][:4]==[4,0x3333,0x2222,0],lg)
    src=b'__kernel void twice(__global int*a,__global int*b,int add){int i=get_global_id(0);b[i]=a[i]*2+add;}'
    sb=ctypes.create_string_buffer(src)
    chk('%s: cl_program builds the text'%abi,L.t_program(vp(g),vp(sb))==0 and g[20]==0x5555 and bytes(ctypes.string_at(F.last_src if False else ctypes.addressof(ctypes.c_char.in_dll(F,'last_src')),len(src)))==src)
    chk('%s: a build error comes back as the OpenCL code'%abi,L.t_program(vp(g),vp(ctypes.create_string_buffer(b'BAD')))==-11)
    L.t_program(vp(g),vp(sb))
    nm=ctypes.create_string_buffer(b'twice'); k=L.t_kernel(vp(g),vp(nm)); chk('%s: cl_kernel returns the handle'%abi,k==0x6666,k)
    chk('%s: unknown kernel -> 0'%abi,L.t_kernel(vp(g),vp(ctypes.create_string_buffer(b'nope')))==0)
    bi=L.t_buffer(vp(g),I(64)); bo=L.t_buffer(vp(g),I(64)); chk('%s: cl_buffer handles'%abi,bi>=0x7000 and bo==bi+1,(bi,bo))
    data=(ctypes.c_int32*16)(*range(16)); res=(ctypes.c_int32*16)()
    chk('%s: cl_write'%abi,L.t_write(vp(g),I(bi),vp(data),I(64))==0)
    chk('%s: cl_arg / cl_arg32'%abi,L.t_arg(vp(g),I(k),I(0),I(bi))==0 and L.t_arg(vp(g),I(k),I(1),I(bo))==0 and L.t_arg32(vp(g),I(k),I(2),I(5))==0)
    chk('%s: cl_run (9 arguments incl. stack ones) + cl_finish'%abi,L.t_run(vp(g),I(k),I(16))==0)
    chk('%s: cl_read gets the kernel result back'%abi,L.t_read(vp(g),I(bo),vp(res),I(64))==0 and list(res)==[i*2+5 for i in range(16)],list(res))
    lg=log(); w=[x for x in lg if x[0]==9][0]; r_=[x for x in lg if x[0]==12][0]
    chk('%s: stack-passed arguments are right (write/NDRange)'%abi,w[1:9]==[0x4444,bi,1,0,64,0,0,0] and r_[1:4]==[0x4444,k,1] and r_[5]==16 and r_[6:9]==[0,0,0],(w,r_))
    ids=[x[0] for x in lg]; chk('%s: cl_finish right after the run'%abi,ids.index(13)==ids.index(12)+1 and lg[ids.index(13)]==[13,0x4444],ids)
    ctypes.c_int.in_dll(F,'force_no_gpu').value=1; g2=(ctypes.c_uint64*32)(); L.t_bind(vp(g2),vp(tab))
    chk('%s: no GPU -> falls back to any device'%abi,L.t_start(vp(g2))==0 and g2[17]==0x2222 and any(x[0]==2 and x[2]==0xFFFFFFFF for x in log()))
    ctypes.c_int.in_dll(F,'force_no_gpu').value=0
print('failures',bad); sys.exit(1 if bad else 0)
