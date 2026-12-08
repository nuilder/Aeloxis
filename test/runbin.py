# usage: runbin.py file.bin nread [total]  -> prints the first nread variable slots (total = all slots in the image)
import ctypes, mmap, struct, sys
b = bytearray(open(sys.argv[1],'rb').read()); n=int(sys.argv[2]); tot=int(sys.argv[3]) if len(sys.argv)>3 else n
end = len(b)-64*tot
hl = end-1
if b[hl]!=0xf4 and b[end-8:end]==bytes(8): hl = end-9      # program with functions: the 8-byte stack-floor cell sits between hlt and the slots
assert b[hl]==0xf4, 'no hlt before slots'
b[hl]=0xc3
m = mmap.mmap(-1, len(b)+4096, prot=7); m.write(bytes(b))
a = ctypes.addressof(ctypes.c_char.from_buffer(m))
ctypes.CFUNCTYPE(None)(a)()
print(' '.join(str(struct.unpack_from('<q',m,end+64*i)[0]) for i in range(n)))
