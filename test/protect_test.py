#!/usr/bin/env python3
# protect({ ... }) : run-time errors inside the block are caught ; errcode() / the value of protect(...) is 0 or the error code
import subprocess,os,tempfile
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE=R+'/aeloxisc'; FG=R+'/tc/fasmg.x64'; env=dict(os.environ,INCLUDE=R+'/tc/include'); fails=0
def run(src):
    d=tempfile.mkdtemp(); open(d+'/a.axis','w').write(src)
    c=subprocess.run([CORE,'-S',d+'/a.axis'],capture_output=True,text=True)
    if c.returncode: return 'COMPILE: '+c.stderr.strip(),None
    open(d+'/a.asm','w').write(c.stdout)
    q=subprocess.run([FG,'-i','TARGET=2','-i','ARCH=0',d+'/a.asm',d+'/a'],capture_output=True,text=True,env=env)
    if q.returncode: return 'ASM: '+q.stdout[-200:],None
    os.chmod(d+'/a',0o755); r=subprocess.run([d+'/a'],capture_output=True,text=True,timeout=30)
    return r.stdout.split(), r.returncode
def t(n,body,exp,rc=0,head='in:os\n'):
    global fails
    out,code=run(head+body)
    ok=(out==exp if isinstance(exp,list) else (isinstance(out,str) and out==exp)) and code==rc
    print(('OK   ' if ok else 'FAIL ')+n+('' if ok else '  '+repr((out,code))))
    if not ok: fails+=1
BOOM='function boom(a): {\n  scr z = 0\n  return a / z\n}\n'
t('no error: code 0',BOOM+'scr e = protect({\n  print(10)\n})\nprint(e)\nprint(errcode())\n',['10','0','0'])
t('division by zero = 1, the rest of the block is skipped',BOOM+'scr e = protect({\n  print(boom(3))\n  print(99)\n})\nprint(e)\nprint(errcode())\nprint(5)\n',['1','1','5'])
t('statement form + errcode()',BOOM+'protect({\n  print(boom(3))\n})\nprint(errcode())\n',['1'])
t('nested: inner error does not stop the outer block, outer ends clean',BOOM+'scr o = protect({\n  scr i = protect({\n    print(boom(1))\n  })\n  print(i)\n  print(7)\n})\nprint(o)\n',['1','7','0'])
t('error in the outer block after a clean inner one',BOOM+'scr o = protect({\n  scr i = protect({\n    print(1)\n  })\n  print(boom(1))\n})\nprint(i)\nprint(o)\n'.replace('print(i)\n','') ,['1','1'])
t('in a loop, only the bad iteration fails',BOOM+'scr i = 0\nwhile i < 4: {\n  scr e = protect({\n    if i == 2: {\n      print(boom(i))\n    }\n    print(i)\n  })\n  print(e)\n  i = i + 1\n}\n',['0','0','1','0','1','3','0'])
t('return from inside protect inside a function',BOOM+'function f(x): {\n  protect({\n    if x > 0: {\n      return x * 2\n    }\n    print(boom(x))\n  })\n  return 0 - 1\n}\nprint(f(4))\nprint(f(0))\nprint(f(5))\n',['8','-1','10'])
t('break / continue out of protect',BOOM+'scr i = 0\nwhile i < 10: {\n  i = i + 1\n  protect({\n    if i == 2: {\n      continue\n    }\n    if i == 4: {\n      break\n    }\n    print(i)\n  })\n}\nprint(i)\nprint(errcode())\n',['1','3','4','0'])
t('uncaught error after a protect block still ends the program',BOOM+'protect({\n  print(1)\n})\nprint(boom(1))\nprint(2)\n',['1'],rc=1)
t('crash (bad memory access) = 2',  'scr a = protect({\n  asm64x: {\n    xor eax, eax\n    mov rax, [rax]\n  }\n})\nprint(a)\nprint(8)\n',['2','8'],head='in:os\nin:cpu\n')
t('two crashes in a row (the signal is not left blocked)','scr n = 0\nwhile n < 3: {\n  scr a = protect({\n    asm64x: {\n      xor eax, eax\n      mov rax, [rax]\n    }\n  })\n  print(a)\n  n = n + 1\n}\n',['2','2','2'],head='in:os\nin:cpu\n')
t('stack overflow = 7','function deep(n): {\n  scr r = deep(n + 1)\n  return r + 1\n}\nscr b = protect({\n  print(deep(0))\n})\nprint(b)\nprint(1)\n',['7','1'])
t('float variable declared inside the block','scr r = protect({\n  scr h float = 1.5\n  scr k float = h * 2.0\n  print(k)\n})\nprint(r)\n',['3.0','0'],head='in:os\nin:math\n')
t('needs in:os','scr e = protect({\n  print(1)\n})\n','COMPILE: error line 1: protect( ) needs the line  in:os  (it catches run-time errors with the OS crash handler)',head='',rc=None)
raise SystemExit(1 if fails else 0)
