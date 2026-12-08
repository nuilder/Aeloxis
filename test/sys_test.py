# in:sys on Linux: every command runs for real (process, args, env, folders, file size/append/rename, time)
import subprocess,os,sys,tempfile,shutil
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
env=dict(os.environ,INCLUDE=R+'/tc/include',AXTEST_VAR='hello-env'); d=tempfile.mkdtemp(); w=d+'/w'
src='''in:os
in:sys
in:io
in:mem
pub buf = alloc(256)
print(sys_pid() > 0, unix_time() > 1700000000, sys_yield())
print(cwd_get(buf, 256) > 0)
print(arg_count())
arg_get(2, buf, 256)
prints(buf)
print("")
print(arg_get(9, buf, 256))
print(env_get("AXTEST_VAR", buf, 256))
prints(buf)
print("")
print(env_get("AXTEST_VAR", buf, 4))
prints(buf)
print("")
print(env_get("AXTEST_NO_SUCH", buf, 256))
print(dir_make("%s"), dir_make("%s"))
print(file_write("%s/a.txt", "hello", 5), file_append("%s/a.txt", " world", 6), file_size("%s/a.txt"), file_size("%s/none"))
print(file_rename("%s/a.txt", "%s/b.txt"), file_exists("%s/b.txt"), file_exists("%s/a.txt"))
print(file_delete("%s/b.txt"))
'''%((w,)*2+(w,)*3+(w,)*1+(w,)*2+(w,)*2+(w,)*1)
open(d+'/t.axis','w').write(src)
a=subprocess.run([R+'/aeloxisc','-S',d+'/t.axis'],capture_output=True,text=True); assert a.returncode==0,a.stderr
open(d+'/t.asm','w').write(a.stdout)
q=subprocess.run([R+'/tc/fasmg.x64','-i','TARGET=2','-i','ARCH=0',d+'/t.asm',d+'/t'],capture_output=True,text=True,env=env); assert q.returncode==0,q.stdout[-300:]
os.chmod(d+'/t',0o755)
r=subprocess.run([d+'/t','arg one','arg two'],capture_output=True,text=True,env=env)
want='1 1 0\n1\n3\narg two\n-1\n9\nhello-env\n3\nhel\n-1\n0 -1\n5 6 11 -1\n0 1 0\n0\n'
ok=(r.stdout==want and r.returncode==0)
print('OK  ' if ok else 'FAIL','in:sys on Linux (11 commands)')
if not ok: print(repr(r.stdout),repr(want),r.stderr)
# the Windows branch must at least assemble
q=subprocess.run([R+'/tc/fasmg.x64','-i','TARGET=1','-i','ARCH=0',d+'/t.asm',d+'/t.exe'],capture_output=True,text=True,env=env)
print('OK  ' if q.returncode==0 else 'FAIL','in:sys Windows branch assembles')
shutil.rmtree(d,ignore_errors=True); sys.exit(0 if ok and q.returncode==0 else 1)
