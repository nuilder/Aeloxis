#!/usr/bin/env python3
# ธีมเทศกาล: แพ็กเกจที่มีแต่บรรทัด  alias ชื่อธีม ชื่อจริง  -> ชื่อธีมถูกแปลงเป็นคำสั่งจริงก่อนคอมไพล์ (ผลลัพธ์เหมือนเดิมทุกไบต์)
import os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMMON=['pub','scr','con','if','elif','else','while','for','function','return','print','break','cpu','core','do.all']
T={
 'helloween':('Halloween words: ghosts, witches and vampires','coffin ghost tombstone trick orelse treat haunt carve spell vanish scream flee boss vampire suck.all'),
 'christmas':('Christmas words: gifts, snow and Santa','gift snow star santa mistletoe grinch sleigh carol present unwrap jingle melt north pole ho.all'),
 'holy_week':('Holy Week words: palms, vigils and hymns','palm dust stone vigil psalm amen pray pilgrim hymn rise proclaim rest shepherd flock gather.all'),
 'easter':('Easter words: eggs, chicks and bunnies','egg chick lily hunt seek hop bounce dye basket bloom chirp nap bunny burrow dig.all'),
}
for n,(d,ws) in T.items():
    ws=ws.split(); assert len(ws)==len(COMMON),n
    os.makedirs(R+'/inc_src/'+n,exist_ok=True)
    t='name: %s\ndesc: %s (the same program, only the command names look different)\n'%(n,d)
    t+='hint: a word theme: the words below mean the normal commands, so  hardware:%s:%s:%s  is  hardware:cpu:core:do.all . Words of a theme cannot be used as variable names. Themes can be mixed.\n'%(ws[12],ws[13],ws[14])
    for w,c in zip(ws,COMMON): t+='doc %-14s same as  %s\n'%(w,c)
    for w,c in zip(ws,COMMON): t+='alias %s %s\n'%(w,c)
    open(R+'/inc_src/%s/inc.txt'%n,'w').write(t)
print('themes',len(T))
