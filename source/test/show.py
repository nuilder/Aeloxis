import sys
d=open(sys.argv[1],'rb').read().decode('latin1').replace('\x00','\n')
parts=d.split('[api] ')
out=[]
skip=('WriteFile','CloseHandle','CreateDirectory')
nfile=0
for p in parts:
    p=p.replace('\\n','\n')
    name=p.split('\n')[0].strip()
    if name in skip: continue
    if name=='CreateFile' and 'Aeloxis\\' in p and 'log' not in p:
        nfile+=1
        if nfile>4: continue
    out.append(p.rstrip())
print('\n'.join(out))
print('[total api calls:',len(parts)-1,']')
