#!/usr/bin/env python3
# สร้าง src/codegen/xl_data.asm : ตารางแม่แบบของแมโคร IR (x86-64) ให้ตัวแปลขยายเป็นคำสั่ง x86 ตรง ๆ (aeloxisc -X)
#   fasmg ไม่ต้องขยายแมโครเอง -> ประกอบเร็วขึ้นราว 2 เท่า ; ผลไบนารีเหมือนเดิมทุกไบต์ (เทสต์ ir_equiv / xl_test ตรวจ)
import re,os,sys
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src=open(R+'/src/ir/ir.inc',encoding='utf8').read()
i=src.index('if ARCH = 0\n'); j=src.index('\nend if\n',i)
blk=src[i+len('if ARCH = 0\n'):j]
macros=[]
for m in re.finditer(r'^macro (ir_\w+)[ \t]*([^\n]*)\n(.*?)^end macro',blk,re.S|re.M):
    name=m.group(1); args=[a.strip().rstrip('*') for a in m.group(2).split(',') if a.strip()]
    body=[b.strip() for b in m.group(3).split('\n') if b.strip()]
    if name in ('ir_mcverify', 'ir_need64'): continue          # long macro with directives : fasmg expands it (rarely used)
    if any(b.startswith(('if ','end if','err ','repeat','match','irp','iterate','rept')) for b in body): sys.exit('macro %s has directives: %s'%(name,body))
    loc=[]
    out=[]
    for b in body:
        if b.startswith('local '): loc+= [x.strip() for x in b[6:].split(',')]; continue
        out.append(b)
    lines=[]
    for b in out:
        for k,a in enumerate(args): b=re.sub(r'\b%s\b'%re.escape(a),'\x01'+chr(0x30+k)+'\x02',b)   # placeholder: \x01 + index + \x02 (does not collide with text)
        for k,x in enumerate(loc): b=re.sub(r'\b%s\b'%re.escape(x),'\x05'+chr(0x30+k),b)
        lines.append(b)
    macros.append((name,len(args),lines))
# assembly data: db with escapes
def dbs(s):
    out=[]
    for ch in s:
        out.append(str(ord(ch)))
    return ','.join(out)
o=['; สร้างโดย tools/gen_xl.py - อย่าแก้มือ\n','xl_table:\n']
for name,n,lines in macros:
    o.append(' dq xlm_%s\n'%name)
o.append(' dq 0\n')
for name,n,lines in macros:
    body='\n'.join('  '+l for l in lines)+('\n' if lines else '')
    o.append('xlm_%s: db %s,0\n'%(name,dbs(name)))
    o.append(' db %d,%s,0\n'%(n, dbs(body) if body else '0'))   # nargs, template (ว่าง = 0 ตัวเดียว), 0
open(R+'/src/codegen/xl_data.asm','w').write(''.join(o))
print(len(macros),'macros;',sum(1 for _,n,l in macros if not l),'empty')
