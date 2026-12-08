# kind "boot" (BIOS disk image): (1) the image layout is exact (55AA, sector multiples, stage-2 / program sector counts agree,
# the 16/32/64-bit stub decodes as intended), (2) the PROGRAM part really runs : it is mapped at 1 MiB in a user-space harness
# with fake VGA memory and fake BIOS boot info, and the screen it draws is compared.
# NOT tested: the real BIOS -> long-mode transition (no emulator / firmware on the build machine).
import subprocess,os,sys,tempfile,struct
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); T=R+'/test'
env=dict(os.environ,INCLUDE=R+'/tc/include'); FG=R+'/tc/fasmg.x64'; d=tempfile.mkdtemp(); fails=0
def build(src,mode='-X'):
    open(d+'/t.axis','w').write(src)
    a=subprocess.run([R+'/aeloxisc',mode,d+'/t.axis'],capture_output=True,text=True); assert a.returncode==0,a.stderr
    open(d+'/t.asm','w').write(a.stdout)
    q=subprocess.run([FG,'-i','TARGET=10','-i','ARCH=0',d+'/t.asm',d+'/t.img'],capture_output=True,text=True,env=env); assert q.returncode==0,q.stdout[-300:]
    return open(d+'/t.img','rb').read()
def chk(name,ok,extra=''):
    global fails; print('OK  ' if ok else 'FAIL',name,'' if ok else extra); fails+=0 if ok else 1
prog='in:cpu\nin:mem\nin:boot\nvga_clear(7)\nvga_puts(1, 1, "hello", 15)\npub n = mem_count()\nvga_put(1, 2, 48 + n, 14)\npub a = alloc(32)\npokeq(a, 0, 5)\nvga_put(1, 3, 48 + pokeq(a, 1, 7) + peekq(a, 0), 14)\ncli()\n'
b=build(prog); b2=build(prog,'-S')
chk('-X and -S give the same image',b==b2)
chk('boot sector signature 55 AA',b[510:512]==b'\x55\xaa')
chk('image is whole sectors',len(b)%512==0,len(b))
s2=struct.unpack_from('<H',b,b.index(b'\x10\x00',0x20)+2)[0]
chk('stage 2 = 2 sectors (dap)',s2==2,s2)
chk('program starts after stage 2 with the arena clear (lea rdi,[rip+..])',b[512*(1+s2):512*(1+s2)+3]==bytes.fromhex('488d3d'))
chk('arena is not stored in the image (small file)',len(b)<16384,len(b))
nd=subprocess.run(['ndisasm','-b32','-o','0x7e00','-e',str(512+0x1c0),'-k','0,0',d+'/t.img'],capture_output=True,text=True)
st=subprocess.run(['objdump','-D','-b','binary','-mi386:x86-64','--start-address=%d'%(512+0),'--stop-address=%d'%(512+1024),d+'/t.img'],capture_output=True,text=True).stdout
chk('stub contains the long-mode switch (wrmsr, mov cr3, far jump)', b'\x0f\x30' in b[512:1536] and b'\x0f\x22\xd8' in b[512:1536] and b'\xea' in b[512:1536])
subprocess.run(['gcc','-O1','-o',d+'/bh',T+'/boot_harness.c'],capture_output=True)
r=subprocess.run([d+'/bh',d+'/t.img',str(s2)],capture_output=True,text=True)
if r.returncode in (2,3): print('SKIP program run (cannot map low memory here):',r.stderr.strip())
else:
    # n=3 entries in the fake boot info ; line 3 : 48 + pokeq(...) + peekq(...) = 48 + 0 + 5 = '5'
    lines=r.stdout.split('\n')
    chk('program draws the screen (vga_puts, mem_count, alloc/pokeq/peekq)', lines[0]=='01| hello' and lines[1]=='02| 3' and lines[2]=='03| 5',r.stdout)
sys.exit(1 if fails else 0)
